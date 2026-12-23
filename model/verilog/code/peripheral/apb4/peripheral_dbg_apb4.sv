// Memory-mapped on-chip debugger reference model for APB4.
// The debug target port uses the bus clock and shares its reset.

module peripheral_dbg_apb4 #(
  // Base address and extent of the memory-mapped debug window.
  parameter logic [31:0] BASE_ADDR = 32'h00000000
) (
  // Clock and reset connections for the transfer logic.
  input logic pclk,
  input logic presetn,

  // Level interrupt from enabled completion, error, or breakpoint flags.
  output logic irq,

  // APB4 bus interface.
  input  logic        psel,
  input  logic        penable,
  input  logic [31:0] paddr,
  input  logic        pwrite,
  input  logic [ 2:0] pprot,
  input  logic [31:0] pwdata,
  input  logic [ 3:0] pstrb,
  output logic [31:0] prdata,
  output logic        pready,
  output logic        pslverr,

  // Synchronous core state and instruction-address observation.
  input logic        core_halted,
  input logic        core_pc_valid,
  input logic [31:0] core_pc,

  // Hold responses valid until ready. Respond after the requested operation
  // finishes and update core_halted before or with a successful response.
  // Reset the peer with the bus interface to discard an outstanding command.
  output logic        dbg_req_valid,
  input  logic        dbg_req_ready,
  output logic [ 2:0] dbg_req_op,
  output logic [31:0] dbg_req_addr,
  output logic [31:0] dbg_req_wdata,
  input  logic        dbg_rsp_valid,
  output logic        dbg_rsp_ready,
  input  logic [31:0] dbg_rsp_rdata,
  input  logic        dbg_rsp_error
);
  // Memory window length in bytes.
  localparam int WINDOW_SIZE = 36;
  // Byte offsets from BASE_ADDR. COMMAND reads as zero and accepts an opcode in byte 0.
  // STATUS bits 0 and 1 report busy and halted; bits 2 through 4 are sticky and W1C.
  localparam int REG_COMMAND = 0;
  localparam int REG_STATUS = 4;  // Busy, halted, done, error, breakpoint hit.
  localparam int REG_ADDR = 8;  // Target-defined debug register address.
  localparam int REG_WDATA = 12;
  localparam int REG_RDATA = 16;  // Last successful read result.
  localparam int REG_IRQ_ENABLE = 20;  // Bits 0 through 2 enable done, error, breakpoint.
  localparam int REG_BREAK_ADDR = 24;
  localparam int REG_BREAK_CTRL = 28;  // Bit 0 enables the instruction-address comparator.
  localparam int REG_PC = 32;  // Last valid instruction address observed.
  // Opcode values also appear on dbg_req_op. Zero is a no-op in COMMAND.
  localparam logic [2:0] OPCODE_HALT = 3'd1;
  localparam logic [2:0] OPCODE_RESUME = 3'd2;
  localparam logic [2:0] OPCODE_STEP = 3'd3;
  localparam logic [2:0] OPCODE_READ = 3'd4;
  localparam logic [2:0] OPCODE_WRITE = 3'd5;
  localparam int RESP_OKAY = 0;
  localparam int RESP_SLVERR = 2;
  localparam int RESP_DECERR = 3;

  // Data representation for word.
  typedef logic [31:0] word_t;




  // Data representation for phase.
  typedef enum logic [1:0] {
    STATE_IDLE,
    STATE_REQUEST,
    STATE_RESPONSE
  } phase_t;

  // Data representation for state.
  typedef struct packed {
    // Record fields for address stage and associated status.
    word_t address_stage;
    word_t data_stage;
    word_t read_data;
    word_t break_addr;
    word_t last_pc;
    logic [2:0] irq_enable;
    logic break_enabled;
    logic break_seen;
    logic break_pending;
    logic break_hit;
    logic done;
    logic failed;
    phase_t phase;
    logic [2:0] opcode;
    word_t request_addr;
    word_t request_data;

    // Transaction state for the bus interface.
    // Saved APB4 setup phase and byte strobes.
    logic signed [31:0] setup;
    word_t address;
    logic signed [31:0] wr;
    word_t value;
    logic signed [31:0] mask;
  } state_t;

  // Data representation for result.
  typedef struct packed {
    // Record fields for data and associated status.
    word_t data;
    int err;
  } result_t;

  // Convert the input to the bus word representation.
  function automatic word_t word(input int n);  // Numeric operand.
    return word_t'(n);
  endfunction

  // Shift a word left by the requested count.
  function automatic word_t shl(input word_t v,  // Value to be shifted or decoded.
                                input int n  // Numeric operand.
                                  );
    return v << n;
  endfunction

  // Raise two to the specified exponent.
  function automatic int pow2(input int n);  // Numeric operand.
    return 32'd1 << n;
  endfunction

  // Extract a contiguous bit field.
  function automatic int field(input word_t v,  // Value to be shifted or decoded.
                               input int lo,  // Least significant bit position.
                               input int width  // Number of bits to extract.
                                 );
    return int'((v >> lo) & ((32'h1 << width) - 1));
  endfunction

  // Extract one bit as an integer.
  function automatic int bitval(input int n,  // Numeric operand.
                                input int k  // Bit position to test.
                                  );
    return (n >> k) & 1;
  endfunction

  // Test the selected bit.
  function automatic bit has(input int n,  // Numeric operand.
                             input int k  // Bit position to test.
                               );
    return bitval(n, k) == 1;
  endfunction

  // Expand lane enables into a word mask.
  function automatic word_t byte_mask(input int m);  // Byte lane selection.
    // Accumulate the expanded mask.
    word_t v;
    v = word(0);
    for (int k = 0; k < 4; k++) begin
      if (has(m, k)) begin
        v = (v | shl(word(255), (8 * k)));
      end
    end
    return v;
  endfunction

  // Apply a bitwise AND to two integer operands.
  function automatic int iand(input int a,  // First operand.
                              input int b  // Second operand.
                                );
    return a & b;
  endfunction

  // Decode the active byte lanes.
  function automatic int lanes(input word_t addr,  // Byte address of the transfer.
                               input int size  // Encoded transfer size.
                                 );
    // First active byte and number of selected lanes.
    int lo;
    int n;
    if (((size < 0) || (size > 2))) begin
      return 0;
    end
    lo = field(addr, 0, 2);
    n  = pow2(size);
    if ((iand(lo, (n - 1)) != 0)) begin
      return 0;
    end
    return ((pow2(n) - 1) * pow2(lo));
  endfunction

  // Decode byte addresses inside the entire register window.
  function automatic int decode(input word_t addr);  // Byte address of the transfer.
    // Byte offset relative to the configured base address.
    word_t delta;
    delta = addr - BASE_ADDR;
    if (delta >= word(WINDOW_SIZE)) return -1;
    return int'(delta & 32'hFFFFFFFC);
  endfunction

  // Compute the IRQ active result.
  function automatic bit irq_active(input state_t s);  // State updated by this operation.
    return |({s.break_hit, s.failed, s.done} & s.irq_enable);
  endfunction

  // Read the addressed debug register without staging a write.
  function automatic word_t peek_reg(input state_t s,  // State updated by this operation.
                                     input bit halted,  // Current processor halt status.
                                     input int offset  // Byte offset into the register window.
                                       );
    case (offset)
      REG_STATUS:     return {27'b0, s.break_hit, s.failed, s.done, halted, (s.phase != STATE_IDLE)};
      REG_ADDR:       return s.address_stage;
      REG_WDATA:      return s.data_stage;
      REG_RDATA:      return s.read_data;
      REG_IRQ_ENABLE: return word(int'(s.irq_enable));
      REG_BREAK_ADDR: return s.break_addr;
      REG_BREAK_CTRL: return word(int'(s.break_enabled));
      REG_PC:         return s.last_pc;
      default:        return '0;
    endcase
  endfunction

  // Capture the request payload so later writes to the staging registers cannot change it.
  task automatic start_command(inout state_t s,  // State updated by this operation.
                               input logic [2:0] opcode  // Operation to issue to the processor.
                                 );
    s.phase        = STATE_REQUEST;
    s.opcode       = opcode;
    s.done         = 1'b0;
    s.failed       = 1'b0;
    s.request_addr = (opcode == OPCODE_READ || opcode == OPCODE_WRITE) ? s.address_stage : '0;
    s.request_data = (opcode == OPCODE_WRITE) ? s.data_stage : '0;
  endtask

  // Merge the selected byte lanes. Commands that cannot execute return an access error.
  task automatic access_reg(inout state_t s,  // State updated by this operation.
                            input bit halted,  // Current processor halt status.
                            input word_t addr,  // Byte address of the transfer.
                            input int wr,  // Write when asserted.
                            input word_t data,  // Payload for the transfer.
                            input int mask,  // Enabled byte lanes.
                            output result_t result  // Returned data and status.
                              );
    // Working values for offset through command.
    int          offset;
    word_t       enabled;
    word_t       value;
    logic  [7:0] command;
    result = '{data: '0, err: RESP_OKAY};
    offset = decode(addr);
    if (offset < 0) begin
      result.err = RESP_DECERR;
      return;
    end
    enabled = byte_mask(mask);
    if (wr == 0) begin
      result.data = peek_reg(s, halted, offset) & enabled;
      return;
    end
    if (mask == 0) return;

    value = (peek_reg(s, halted, offset) & ~enabled) | (data & enabled);
    case (offset)
      REG_COMMAND: begin
        command = value[7:0];
        if (command != 0) begin
          if (s.phase != STATE_IDLE || command > 8'(OPCODE_WRITE) || (halted == (command == 8'(OPCODE_HALT))))
            result.err = RESP_SLVERR;
          else start_command(s, command[2:0]);
        end
      end
      REG_STATUS: begin
        if ((mask & 1) != 0) begin
          if (data[2]) s.done = 1'b0;
          if (data[3]) s.failed = 1'b0;
          if (data[4]) s.break_hit = 1'b0;
        end
      end
      REG_ADDR:       s.address_stage = value;
      REG_WDATA:      s.data_stage = value;
      REG_IRQ_ENABLE: s.irq_enable = value[2:0];
      REG_BREAK_ADDR: begin
        if (s.break_addr != value) begin
          s.break_seen    = 1'b0;
          s.break_pending = 1'b0;
        end
        s.break_addr = value;
      end
      REG_BREAK_CTRL: s.break_enabled = value[0];
      default:        result.err = RESP_SLVERR;
    endcase
  endtask

  // Advance only on handshakes driven by the current state. A newly accepted
  // host command cannot consume a request handshake until the following cycle.
  task automatic tick_debugger(inout state_t s,  // State updated by this operation.
                               input state_t current,  // Registered state at the start of this cycle.
                               input bit halted,  // Current processor halt status.
                               input bit pc_valid,  // Indicate a valid program counter sample.
                               input word_t pc,  // Program counter sample.
                               input bit req_ready,  // Processor accepts the outstanding request.
                               input bit rsp_valid,  // Processor response is available.
                               input bit rsp_error,  // Response indicates a failed operation.
                               input word_t rsp_data  // Readback from the processor.
                                 );
    bit pc_match;
    if (pc_valid) s.last_pc = pc;

    case (current.phase)
      STATE_REQUEST: if (req_ready) s.phase = STATE_RESPONSE;
      STATE_RESPONSE:
      if (rsp_valid) begin
        s.phase  = STATE_IDLE;
        s.failed = rsp_error;
        s.done   = !rsp_error;
        if (!rsp_error && current.opcode == OPCODE_READ) s.read_data = rsp_data;
      end
      default: begin
      end
    endcase

    // Latch a new match while the core runs. A match held high does not retrigger.
    // A queued halt waits for the active command; a new host command has priority.
    pc_match = s.break_enabled && pc_valid && (pc == s.break_addr);
    if (!halted && pc_match && !s.break_seen) begin
      s.break_hit     = 1'b1;
      s.break_pending = 1'b1;
    end
    s.break_seen = pc_match;
    if (halted || !s.break_enabled) s.break_pending = 1'b0;
    else if (current.phase == STATE_IDLE && s.phase == STATE_IDLE && s.break_pending) begin
      s.break_pending = 1'b0;
      start_command(s, OPCODE_HALT);
    end
  endtask

  // Clear all pending bus transactions and debug requests.
  function automatic state_t reset_state();
    return '0;
  endfunction

  // Registered state and its combinational successor.
  state_t q;
  state_t next_state;

  // Validate the complete debug register window.
  initial begin : p_check_parameters
    a_base_alignment :
    assert (BASE_ADDR[1:0] == 2'b00)
    else $fatal(1, "BASE_ADDR must be word aligned");
    a_address_range :
    assert (33'(BASE_ADDR) + 33'(WINDOW_SIZE) <= 33'h100000000)
    else $fatal(1, "debug register window exceeds the address space");
  end

  // Drive the processor handshake from registered state. The request remains
  // stable under backpressure and there can be only one outstanding command.
  always_comb begin : p_debug_port
    dbg_req_valid = 1'b0;
    dbg_req_op    = '0;
    dbg_req_addr  = '0;
    dbg_req_wdata = '0;
    dbg_rsp_ready = 1'b0;
    if (presetn == 1'b1) begin
      if (q.phase == STATE_REQUEST) begin
        dbg_req_valid = 1'b1;
        dbg_req_op    = q.opcode;
        dbg_req_addr  = q.request_addr;
        dbg_req_wdata = q.request_data;
      end else if (q.phase == STATE_RESPONSE) begin
        dbg_rsp_ready = 1'b1;
      end
    end
  end

  // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  always_comb begin : p_next_logic
    state_t  s;
    result_t res;
    int      mask;
    int      p_presetn;
    int      p_irq;
    int      p_psel;
    int      p_penable;
    word_t   p_paddr;
    int      p_pwrite;
    int      p_pprot;
    word_t   p_pwdata;
    int      p_pstrb;
    word_t   p_prdata;
    int      p_pready;
    int      p_pslverr;

    p_presetn = int'(presetn);
    p_irq     = 0;
    p_psel    = int'(psel);
    p_penable = int'(penable);
    p_paddr   = paddr;
    p_pwrite  = int'(pwrite);
    p_pprot   = int'(pprot);
    p_pwdata  = pwdata;
    p_pstrb   = int'(pstrb);
    p_prdata  = word(0);
    p_pready  = 0;
    p_pslverr = 0;
    s         = q;
    res.data  = word(0);
    res.err   = RESP_OKAY;
    if ((p_presetn == 0)) begin
      s = reset_state();
    end else begin
      p_irq = int'(irq_active(s));

      // Capture SETUP and commit only in the ACCESS phase.
      // PPROT is accepted without enforcing an access policy.
      if ((p_psel == 0)) begin
        s.setup = 0;
      end else begin
        if ((p_penable == 0)) begin
          s.setup   = 1;
          s.address = p_paddr;
          s.wr      = p_pwrite;
          s.value   = p_pwdata;
          s.mask    = p_pstrb;
        end else begin
          // Complete ACCESS from the saved SETUP values and return any access error.
          p_pready = 1;
          if (((s.setup == 0) || (lanes(s.address, 2) == 0))) begin
            p_pslverr = 1;
          end else begin
            mask = s.mask;
            if ((s.wr == 0)) begin
              mask = 15;
            end
            access_reg(s, core_halted, s.address, s.wr, s.value, mask, res);
            p_prdata = res.data;
            if ((res.err != RESP_OKAY)) begin
              p_pslverr = 1;
            end
          end
          s.setup = 0;
        end
      end

      // Advance the debug target handshake and sample the instruction address.
      tick_debugger(s, q, core_halted, core_pc_valid, core_pc, dbg_req_ready, dbg_rsp_valid, dbg_rsp_error,
                    dbg_rsp_rdata);
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    irq        = (p_irq != 0);
    prdata     = p_prdata;
    pready     = (p_pready != 0);
    pslverr    = (p_pslverr != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge pclk or negedge presetn) begin : p_q
    if (presetn == 1'b0) q <= reset_state();
    else q <= next_state;
  end
endmodule
