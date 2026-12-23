// Memory-mapped on-chip debugger reference model for AXI4.
// The debug target port uses the bus clock and shares its reset.

module peripheral_dbg_axi4 #(
  // Number of bits in a transaction identifier.
  parameter int          ID_WIDTH  = 4,
  parameter logic [31:0] BASE_ADDR = 32'h00000000
) (
  // Clock and reset connections for the transfer logic.
  input logic aclk,
  input logic aresetn,

  // Level interrupt from enabled completion, error, or breakpoint flags.
  output logic irq,

  // AXI4 write address channel (AW).
  input  logic [ID_WIDTH - 1:0] awid,
  input  logic [          31:0] awaddr,
  input  logic [           7:0] awlen,
  input  logic [           2:0] awsize,
  input  logic [           1:0] awburst,
  input  logic                  awlock,
  input  logic [           3:0] awcache,
  input  logic [           2:0] awprot,
  input  logic [           3:0] awqos,
  input  logic [           3:0] awregion,
  input  logic                  awvalid,
  output logic                  awready,

  // AXI4 write data channel (W).
  input  logic [31:0] wdata,
  input  logic [ 3:0] wstrb,
  input  logic        wlast,
  input  logic        wvalid,
  output logic        wready,

  // AXI4 write response channel (B).
  output logic [ID_WIDTH - 1:0] bid,
  output logic [           1:0] bresp,
  output logic                  bvalid,
  input  logic                  bready,

  // AXI4 read address channel (AR).
  input  logic [ID_WIDTH - 1:0] arid,
  input  logic [          31:0] araddr,
  input  logic [           7:0] arlen,
  input  logic [           2:0] arsize,
  input  logic [           1:0] arburst,
  input  logic                  arlock,
  input  logic [           3:0] arcache,
  input  logic [           2:0] arprot,
  input  logic [           3:0] arqos,
  input  logic [           3:0] arregion,
  input  logic                  arvalid,
  output logic                  arready,

  // AXI4 read data channel (R).
  output logic [ID_WIDTH - 1:0] rid,
  output logic [          31:0] rdata,
  output logic [           1:0] rresp,
  output logic                  rlast,
  output logic                  rvalid,
  input  logic                  rready,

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
  // Bus protocol encodings.
  localparam int AXI_FIXED = 0;
  localparam int AXI_INCR = 1;
  localparam int AXI_WRAP = 2;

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
    // AXI4 write burst address, beat counters, ID, and accumulated response.
    logic signed [31:0] aw_active;
    word_t aw_address;
    logic signed [31:0] aw_count;
    logic signed [31:0] aw_left;
    logic signed [31:0] aw_size;
    logic signed [31:0] aw_burst;
    logic signed [31:0] aw_ident;
    logic signed [31:0] aw_error;
    logic signed [31:0] aw_bad;

    // Buffered AXI4 write-data beat and byte strobes.
    logic signed [31:0] w_pending;
    word_t w_value;
    logic signed [31:0] w_mask;
    logic signed [31:0] w_last;

    // Buffered AXI4 write response.
    logic signed [31:0] b_pending;
    logic signed [31:0] b_ident;
    logic signed [31:0] b_error;

    // AXI4 read burst address, beat counters, and ID.
    logic signed [31:0] ar_active;
    word_t ar_address;
    logic signed [31:0] ar_count;
    logic signed [31:0] ar_left;
    logic signed [31:0] ar_size;
    logic signed [31:0] ar_burst;
    logic signed [31:0] ar_ident;
    logic signed [31:0] ar_bad;

    // Buffered AXI4 read response beat.
    logic signed [31:0] r_pending;
    word_t r_value;
    logic signed [31:0] r_ident;
    logic signed [31:0] r_error;
    logic signed [31:0] r_last;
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

  // Check whether the requested burst is supported.
  function automatic bit burst_ok(input word_t addr,  // Byte address of the transfer.
                                  input int count,  // Beat count field.
                                  input int size,  // Encoded transfer size.
                                  input int burst,  // Burst address progression.
                                  input int lock_bit  // AXI exclusive access request.
                                    );
    // Working values for step through low.
    int step;
    int low;
    if (((lanes(addr, size) == 0) || (lock_bit != 0) || (burst > 2))) begin
      return 1'b0;
    end
    step = pow2(size);
    low  = field(addr, 0, 12);
    if ((burst == AXI_FIXED)) begin
      return ((count <= 16) && ((low + step) <= 4096));
    end
    if ((burst == AXI_INCR)) begin
      return ((low + (count * step)) <= 4096);
    end
    return ((count == 2) || (count == 4) || (count == 8) || (count == 16));
  endfunction

  // Compute the address for the next burst beat.
  function automatic word_t burst_next(input word_t addr,  // Byte address of the transfer.
                                       input int count,  // Beat count field.
                                       input int size,  // Encoded transfer size.
                                       input int burst  // Burst address progression.
                                         );
    // Working values for step through span.
    int step;
    int span;
    if (((burst == AXI_FIXED) || (size > 2))) begin
      return addr;
    end
    step = pow2(size);
    span = (count * step);
    if (((burst == AXI_WRAP) && (span > 0))) begin
      if ((iand(field(addr, 0, 12), (span - 1)) == (span - step))) begin
        return (addr - word((span - step)));
      end
    end
    return (addr + word(step));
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
    a_id_width_range :
    assert (ID_WIDTH >= 1 && ID_WIDTH <= 16)
    else $fatal(1, "ID_WIDTH must be between 1 and 16");
  end

  // Drive the processor handshake from registered state. The request remains
  // stable under backpressure and there can be only one outstanding command.
  always_comb begin : p_debug_port
    dbg_req_valid = 1'b0;
    dbg_req_op    = '0;
    dbg_req_addr  = '0;
    dbg_req_wdata = '0;
    dbg_rsp_ready = 1'b0;
    if (aresetn == 1'b1) begin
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
    int      expected;
    int      mask;
    int      p_aresetn;
    int      p_irq;
    int      p_awid;
    word_t   p_awaddr;
    int      p_awlen;
    int      p_awsize;
    int      p_awburst;
    int      p_awlock;
    int      p_awcache;
    int      p_awprot;
    int      p_awqos;
    int      p_awregion;
    int      p_awvalid;
    int      p_awready;
    word_t   p_wdata;
    int      p_wstrb;
    int      p_wlast;
    int      p_wvalid;
    int      p_wready;
    int      p_bid;
    int      p_bresp;
    int      p_bvalid;
    int      p_bready;
    int      p_arid;
    word_t   p_araddr;
    int      p_arlen;
    int      p_arsize;
    int      p_arburst;
    int      p_arlock;
    int      p_arcache;
    int      p_arprot;
    int      p_arqos;
    int      p_arregion;
    int      p_arvalid;
    int      p_arready;
    int      p_rid;
    word_t   p_rdata;
    int      p_rresp;
    int      p_rlast;
    int      p_rvalid;
    int      p_rready;

    p_aresetn  = int'(aresetn);
    p_irq      = 0;
    p_awid     = int'(awid);
    p_awaddr   = awaddr;
    p_awlen    = int'(awlen);
    p_awsize   = int'(awsize);
    p_awburst  = int'(awburst);
    p_awlock   = int'(awlock);
    p_awcache  = int'(awcache);
    p_awprot   = int'(awprot);
    p_awqos    = int'(awqos);
    p_awregion = int'(awregion);
    p_awvalid  = int'(awvalid);
    p_awready  = 0;
    p_wdata    = wdata;
    p_wstrb    = int'(wstrb);
    p_wlast    = int'(wlast);
    p_wvalid   = int'(wvalid);
    p_wready   = 0;
    p_bid      = 0;
    p_bresp    = 0;
    p_bvalid   = 0;
    p_bready   = int'(bready);
    p_arid     = int'(arid);
    p_araddr   = araddr;
    p_arlen    = int'(arlen);
    p_arsize   = int'(arsize);
    p_arburst  = int'(arburst);
    p_arlock   = int'(arlock);
    p_arcache  = int'(arcache);
    p_arprot   = int'(arprot);
    p_arqos    = int'(arqos);
    p_arregion = int'(arregion);
    p_arvalid  = int'(arvalid);
    p_arready  = 0;
    p_rid      = 0;
    p_rdata    = word(0);
    p_rresp    = 0;
    p_rlast    = 0;
    p_rvalid   = 0;
    p_rready   = int'(rready);
    s          = q;
    res.data   = word(0);
    res.err    = RESP_OKAY;
    if ((p_aresetn == 0)) begin
      s = reset_state();
    end else begin
      p_irq = int'(irq_active(s));

      // Independent address and data buffers feed a register port that gives writes priority.
      // The model accepts cache, protection, QoS, and region attributes as sideband inputs.
      if (((s.aw_active == 0) && (s.b_pending == 0))) begin
        p_awready = 1;
      end
      if (((s.w_pending == 0) && (s.b_pending == 0))) begin
        p_wready = 1;
      end
      if (((s.ar_active == 0) && (s.r_pending == 0))) begin
        p_arready = 1;
      end

      // Hold B and R responses until their respective handshakes.
      p_bvalid = s.b_pending;
      p_bid    = s.b_ident;
      p_bresp  = s.b_error;
      p_rvalid = s.r_pending;
      p_rid    = s.r_ident;
      p_rdata  = s.r_value;
      p_rresp  = s.r_error;
      p_rlast  = s.r_last;
      if (((p_bvalid == 1) && (p_bready == 1))) begin
        s.b_pending = 0;
      end
      if (((p_rvalid == 1) && (p_rready == 1))) begin
        s.r_pending = 0;
      end

      // Capture independent AW, W, and AR handshakes.
      if (((p_awready == 1) && (p_awvalid == 1))) begin
        s.aw_active  = 1;
        s.aw_address = p_awaddr;
        s.aw_count   = (p_awlen + 1);
        s.aw_left    = s.aw_count;
        s.aw_size    = p_awsize;
        s.aw_burst   = p_awburst;
        s.aw_ident   = p_awid;
        s.aw_error   = RESP_OKAY;
        s.aw_bad     = 0;
        if ((!burst_ok(p_awaddr, s.aw_count, p_awsize, p_awburst, p_awlock))) begin
          s.aw_bad   = 1;
          s.aw_error = RESP_SLVERR;
        end
      end
      if (((p_wready == 1) && (p_wvalid == 1))) begin
        s.w_pending = 1;
        s.w_value   = p_wdata;
        s.w_mask    = p_wstrb;
        s.w_last    = p_wlast;
      end
      if (((p_arready == 1) && (p_arvalid == 1))) begin
        s.ar_active  = 1;
        s.ar_address = p_araddr;
        s.ar_count   = (p_arlen + 1);
        s.ar_left    = s.ar_count;
        s.ar_size    = p_arsize;
        s.ar_burst   = p_arburst;
        s.ar_ident   = p_arid;
        s.ar_bad     = 0;
        if ((!burst_ok(p_araddr, s.ar_count, p_arsize, p_arburst, p_arlock))) begin
          s.ar_bad = 1;
        end
      end

      // Service one write beat, checking WLAST and byte strobes before register access.
      if (((s.aw_active == 1) && (s.w_pending == 1))) begin
        expected = 0;
        if ((s.aw_left == 1)) begin
          expected = 1;
        end
        mask = lanes(s.aw_address, s.aw_size);
        if (((s.w_last != expected) || (iand(s.w_mask, (15 - mask)) != 0))) begin
          if ((s.aw_error < RESP_SLVERR)) begin
            s.aw_error = RESP_SLVERR;
          end
        end else begin
          if ((s.aw_bad == 0)) begin
            access_reg(s, core_halted, s.aw_address, 1, s.w_value, s.w_mask, res);
            if ((res.err > s.aw_error)) begin
              s.aw_error = res.err;
            end
          end
        end
        s.w_pending = 0;
        s.aw_left   = (s.aw_left - 1);
        if (((expected == 1) || (s.w_last == 1))) begin
          s.b_pending = 1;
          s.b_ident   = s.aw_ident;
          s.b_error   = s.aw_error;
          s.aw_active = 0;
        end else begin
          s.aw_address = burst_next(s.aw_address, s.aw_count, s.aw_size, s.aw_burst);
        end
      end else begin
        // Fill a free R response slot when the register port is available.
        if (((s.ar_active == 1) && (s.r_pending == 0))) begin
          s.r_value = word(0);
          s.r_error = RESP_SLVERR;
          if ((s.ar_bad == 0)) begin
            access_reg(s, core_halted, s.ar_address, 0, word(0), lanes(s.ar_address, s.ar_size), res);
            s.r_value = res.data;
            s.r_error = res.err;
          end
          s.r_ident   = s.ar_ident;
          s.r_pending = 1;
          s.r_last    = 0;
          s.ar_left   = (s.ar_left - 1);
          if ((s.ar_left == 0)) begin
            s.r_last    = 1;
            s.ar_active = 0;
          end else begin
            s.ar_address = burst_next(s.ar_address, s.ar_count, s.ar_size, s.ar_burst);
          end
        end
      end

      // Advance the debug target handshake and sample the instruction address.
      tick_debugger(s, q, core_halted, core_pc_valid, core_pc, dbg_req_ready, dbg_rsp_valid, dbg_rsp_error,
                    dbg_rsp_rdata);
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    irq        = (p_irq != 0);
    awready    = (p_awready != 0);
    wready     = (p_wready != 0);
    bid        = p_bid[ID_WIDTH-1:0];
    bresp      = p_bresp[2-1:0];
    bvalid     = (p_bvalid != 0);
    arready    = (p_arready != 0);
    rid        = p_rid[ID_WIDTH-1:0];
    rdata      = p_rdata;
    rresp      = p_rresp[2-1:0];
    rlast      = (p_rlast != 0);
    rvalid     = (p_rvalid != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge aclk or negedge aresetn) begin : p_q
    if (aresetn == 1'b0) q <= reset_state();
    else q <= next_state;
  end
endmodule
