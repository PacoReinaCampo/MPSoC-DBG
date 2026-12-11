// Memory-mapped on-chip debugger reference model for TileLink UL.
// The debug target port uses the bus clock and shares its reset.

module peripheral_dbg_tl #(
    parameter int SOURCE_WIDTH       = 4,
    parameter logic [31:0] BASE_ADDR = 32'h00000000
) (
    input logic clk,
    input logic rst,

    // Level interrupt from enabled completion, error, or breakpoint flags.
    output logic irq,

    // TileLink request channel (A).
    input logic a_valid,
    output logic a_ready,
    input logic [2:0] a_opcode,
    input logic [2:0] a_param,
    input logic [2:0] a_size,
    input logic [SOURCE_WIDTH - 1:0] a_source,
    input logic [31:0] a_address,
    input logic [3:0] a_mask,
    input logic [31:0] a_data,
    input logic a_corrupt,

    // TileLink response channel (D).
    output logic d_valid,
    input logic d_ready,
    output logic [2:0] d_opcode,
    output logic [1:0] d_param,
    output logic [2:0] d_size,
    output logic [SOURCE_WIDTH - 1:0] d_source,
    output logic d_sink,
    output logic d_denied,
    output logic [31:0] d_data,
    output logic d_corrupt,

    // Synchronous core state and instruction-address observation.
    input  logic core_halted,
    input  logic core_pc_valid,
    input  logic [31:0] core_pc,

    // Hold responses valid until ready. Respond after the requested operation
    // finishes and update core_halted before or with a successful response.
    // Reset the peer with the bus interface to discard an outstanding command.
    output logic dbg_req_valid,
    input  logic dbg_req_ready,
    output logic [2:0] dbg_req_op,
    output logic [31:0] dbg_req_addr,
    output logic [31:0] dbg_req_wdata,
    input  logic dbg_rsp_valid,
    output logic dbg_rsp_ready,
    input  logic [31:0] dbg_rsp_rdata,
    input  logic dbg_rsp_error
);
    typedef logic [31:0] word_t;
    localparam int WINDOW_SIZE = 36;

    // Byte offsets from BASE_ADDR. COMMAND reads as zero and accepts an opcode in byte 0.
    // STATUS bits 0 and 1 report busy and halted; bits 2 through 4 are sticky and W1C.
    localparam int REG_COMMAND    =  0;
    localparam int REG_STATUS     =  4;  // Busy, halted, done, error, breakpoint hit.
    localparam int REG_ADDR       =  8;  // Target-defined debug register address.
    localparam int REG_WDATA      = 12;
    localparam int REG_RDATA      = 16;  // Last successful read result.
    localparam int REG_IRQ_ENABLE = 20;  // Bits 0 through 2 enable done, error, breakpoint.
    localparam int REG_BREAK_ADDR = 24;
    localparam int REG_BREAK_CTRL = 28;  // Bit 0 enables the instruction-address comparator.
    localparam int REG_PC         = 32;  // Last valid instruction address observed.

    // Opcode values also appear on dbg_req_op. Zero is a no-op in COMMAND.
    localparam logic [2:0] OP_HALT   = 3'd1;
    localparam logic [2:0] OP_RESUME = 3'd2;
    localparam logic [2:0] OP_STEP   = 3'd3;
    localparam logic [2:0] OP_READ   = 3'd4;
    localparam logic [2:0] OP_WRITE  = 3'd5;

    localparam int RESP_OKAY   = 0;
    localparam int RESP_SLVERR = 2;
    localparam int RESP_DECERR = 3;

    typedef enum logic [1:0] {IDLE, REQUEST, RESPONSE} phase_t;

    typedef struct packed {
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
        // Buffered TileLink D-channel response.
        logic signed [31:0] d_pending;
        logic signed [31:0] d_op;
        logic signed [31:0] d_sz;
        logic signed [31:0] d_src;
        logic signed [31:0] d_error;
        word_t d_value;
        logic signed [31:0] d_bad;
    } state_t;

    typedef struct packed {
        word_t data;
        int err;
    } result_t;

    // Bus protocol encodings.
    localparam int TL_PUT_FULL        = 0;
    localparam int TL_PUT_PARTIAL     = 1;
    localparam int TL_GET             = 4;
    localparam int TL_ACCESS_ACK      = 0;
    localparam int TL_ACCESS_ACK_DATA = 1;

    function automatic word_t word(input int n);
        return word_t'(n);
    endfunction

    function automatic word_t shl(input word_t v, input int n);
        return v << n;
    endfunction

    function automatic int pow2(input int n);
        return 32'd1 << n;
    endfunction

    function automatic int field(input word_t v, input int lo, input int width);
        return int'((v >> lo) & ((32'h1 << width) - 1));
    endfunction

    function automatic int bitval(input int n, input int k);
        return (n >> k) & 1;
    endfunction

    function automatic bit has(input int n, input int k);
        return bitval(n, k) == 1;
    endfunction

    function automatic word_t byte_mask(input int m);
        word_t v;
        v = word(0);
        for (int k = 0; k < 4; k++) begin
            if (has(m, k)) begin
                v = (v | shl(word(255), (8 * k)));
            end
        end
        return v;
    endfunction

    function automatic int iand(input int a, b);
        return a & b;
    endfunction

    function automatic int lanes(input word_t addr, input int size);
        int lo;
        int n;
        if (((size < 0) || (size > 2))) begin
            return 0;
        end
        lo = field(addr, 0, 2);
        n = pow2(size);
        if ((iand(lo, (n - 1)) != 0)) begin
            return 0;
        end
        return ((pow2(n) - 1) * pow2(lo));
    endfunction

    // Decode byte addresses inside the entire register window.
    function automatic int decode(input word_t addr);
        word_t delta;
        delta = addr - BASE_ADDR;
        if (delta >= word(WINDOW_SIZE))
            return -1;
        return int'(delta & 32'hFFFFFFFC);
    endfunction

    function automatic bit irq_active(input state_t s);
        return |({s.break_hit, s.failed, s.done} & s.irq_enable);
    endfunction

    function automatic word_t peek_reg(input state_t s, input bit halted, input int offset);
        case (offset)
            REG_STATUS:     return {27'b0, s.break_hit, s.failed, s.done, halted, (s.phase != IDLE)};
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
    task automatic start_command(inout state_t s, input logic [2:0] opcode);
        s.phase = REQUEST;
        s.opcode = opcode;
        s.done = 1'b0;
        s.failed = 1'b0;
        s.request_addr = (opcode == OP_READ || opcode == OP_WRITE) ? s.address_stage : '0;
        s.request_data = (opcode == OP_WRITE) ? s.data_stage : '0;
    endtask

    // Merge the selected byte lanes. Commands that cannot execute return an access error.
    task automatic access_reg(
        inout state_t s,
        input bit halted,
        input word_t addr,
        input int wr,
        input word_t data,
        input int mask,
        output result_t result
    );
        int offset;
        word_t enabled, value;
        logic [7:0] command;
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
        if (mask == 0)
            return;

        value = (peek_reg(s, halted, offset) & ~enabled) | (data & enabled);
        case (offset)
            REG_COMMAND: begin
                command = value[7:0];
                if (command != 0) begin
                    if (s.phase != IDLE || command > 8'(OP_WRITE) ||
                        (halted == (command == 8'(OP_HALT))))
                        result.err = RESP_SLVERR;
                    else
                        start_command(s, command[2:0]);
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
                    s.break_seen = 1'b0;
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
    task automatic tick_debugger(
        inout state_t s,
        input state_t current,
        input bit halted,
        input bit pc_valid,
        input word_t pc,
        input bit req_ready,
        input bit rsp_valid,
        input bit rsp_error,
        input word_t rsp_data
    );
        bit pc_match;
        if (pc_valid)
            s.last_pc = pc;

        case (current.phase)
            REQUEST: if (req_ready) s.phase = RESPONSE;
            RESPONSE: if (rsp_valid) begin
                s.phase = IDLE;
                s.failed = rsp_error;
                s.done = !rsp_error;
                if (!rsp_error && current.opcode == OP_READ)
                    s.read_data = rsp_data;
            end
            default: begin end
        endcase

        // Latch a new match while the core runs. A match held high does not retrigger.
        // A queued halt waits for the active command; a new host command has priority.
        pc_match = s.break_enabled && pc_valid && (pc == s.break_addr);
        if (!halted && pc_match && !s.break_seen) begin
            s.break_hit = 1'b1;
            s.break_pending = 1'b1;
        end
        s.break_seen = pc_match;
        if (halted || !s.break_enabled)
            s.break_pending = 1'b0;
        else if (current.phase == IDLE && s.phase == IDLE && s.break_pending) begin
            s.break_pending = 1'b0;
            start_command(s, OP_HALT);
        end
    endtask

    function automatic state_t reset_state();
        return '0;
    endfunction

    state_t q, next_state;

    // Validate the complete debug register window.
    initial begin
        assert (BASE_ADDR[1:0] == 2'b00)
            else $fatal(1, "BASE_ADDR must be word aligned");
        assert (33'(BASE_ADDR) + 33'(WINDOW_SIZE) <= 33'h100000000)
            else $fatal(1, "debug register window exceeds the address space");
        assert (SOURCE_WIDTH >= 1 && SOURCE_WIDTH <= 16)
            else $fatal(1, "SOURCE_WIDTH must be between 1 and 16");
    end

    // Drive the processor handshake from registered state. The request remains
    // stable under backpressure and there can be only one outstanding command.
    always_comb begin : debug_port
        dbg_req_valid = 1'b0;
        dbg_req_op    = '0;
        dbg_req_addr  = '0;
        dbg_req_wdata = '0;
        dbg_rsp_ready = 1'b0;
        if (rst == 1'b0) begin
            if (q.phase == REQUEST) begin
                dbg_req_valid = 1'b1;
                dbg_req_op    = q.opcode;
                dbg_req_addr  = q.request_addr;
                dbg_req_wdata = q.request_data;
            end else if (q.phase == RESPONSE) begin
                dbg_rsp_ready = 1'b1;
            end
        end
    end

    // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
    always_comb begin : next_logic
        state_t s;
        result_t res;
        int mask;
        bit valid;
        int p_rst;
        int p_irq;
        int p_a_valid;
        int p_a_ready;
        int p_a_opcode;
        int p_a_param;
        int p_a_size;
        int p_a_source;
        word_t p_a_address;
        int p_a_mask;
        word_t p_a_data;
        int p_a_corrupt;
        int p_d_valid;
        int p_d_ready;
        int p_d_opcode;
        int p_d_param;
        int p_d_size;
        int p_d_source;
        int p_d_sink;
        int p_d_denied;
        word_t p_d_data;
        int p_d_corrupt;

        p_rst = int'(rst);
        p_irq = 0;
        p_a_valid = int'(a_valid);
        p_a_ready = 0;
        p_a_opcode = int'(a_opcode);
        p_a_param = int'(a_param);
        p_a_size = int'(a_size);
        p_a_source = int'(a_source);
        p_a_address = a_address;
        p_a_mask = int'(a_mask);
        p_a_data = a_data;
        p_a_corrupt = int'(a_corrupt);
        p_d_valid = 0;
        p_d_ready = int'(d_ready);
        p_d_opcode = 0;
        p_d_param = 0;
        p_d_size = 0;
        p_d_source = 0;
        p_d_sink = 0;
        p_d_denied = 0;
        p_d_data = word(0);
        p_d_corrupt = 0;
        s = q;
        res.data = word(0);
        res.err = RESP_OKAY;
        if ((p_rst == 1)) begin
            s = reset_state();
        end else begin
            p_irq = int'(irq_active(s));

            // Buffer one D-channel response and keep it stable under backpressure.
            if ((s.d_pending == 0)) begin
                p_a_ready = 1;
            end
            p_d_valid = s.d_pending;
            p_d_opcode = s.d_op;
            p_d_size = s.d_sz;
            p_d_source = s.d_src;
            p_d_denied = s.d_error;
            p_d_data = s.d_value;
            p_d_corrupt = s.d_bad;
            if (((p_d_valid == 1) && (p_d_ready == 1))) begin
                s.d_pending = 0;
            end

            // Check request opcode, size, alignment, byte mask, and integrity before access.
            if (((p_a_valid == 1) && (p_a_ready == 1))) begin
                mask = lanes(p_a_address, p_a_size);
                valid = ((mask != 0) && (p_a_param == 0) && (p_a_corrupt == 0));
                s.d_op = TL_ACCESS_ACK;
                if ((p_a_opcode == TL_GET)) begin
                    s.d_op = TL_ACCESS_ACK_DATA;
                end
                if (((p_a_opcode == TL_GET) || (p_a_opcode == TL_PUT_FULL))) begin
                    if ((p_a_mask != mask)) begin
                        valid = 1'b0;
                    end
                end else begin
                    if ((p_a_opcode == TL_PUT_PARTIAL)) begin
                        if ((iand(p_a_mask, (15 - mask)) != 0)) begin
                            valid = 1'b0;
                        end
                    end else begin
                        valid = 1'b0;
                    end
                end
                res.err = RESP_SLVERR;
                res.data = word(0);
                if (valid) begin
                    if ((p_a_opcode == TL_GET)) begin
                        access_reg(s, core_halted, p_a_address, 0, word(0), mask, res);
                    end else begin
                        access_reg(s, core_halted, p_a_address, 1, p_a_data, p_a_mask, res);
                    end
                end

                // Save the response and mark failed GET data as corrupt.
                s.d_pending = 1;
                s.d_sz = p_a_size;
                s.d_src = p_a_source;
                s.d_value = res.data;
                s.d_error = 0;
                s.d_bad = 0;
                if ((res.err != RESP_OKAY)) begin
                    s.d_error = 1;
                    if ((p_a_opcode == TL_GET)) begin
                        s.d_bad = 1;
                    end
                end
            end

            // Advance the debug target handshake and sample the instruction address.
            tick_debugger(s, q, core_halted, core_pc_valid, core_pc,
                          dbg_req_ready, dbg_rsp_valid, dbg_rsp_error, dbg_rsp_rdata);
        end

        // Publish the updated state and interface outputs.
        next_state = s;
        irq = (p_irq != 0);
        a_ready = (p_a_ready != 0);
        d_valid = (p_d_valid != 0);
        d_opcode = p_d_opcode[3 - 1:0];
        d_param = p_d_param[2 - 1:0];
        d_size = p_d_size[3 - 1:0];
        d_source = p_d_source[SOURCE_WIDTH - 1:0];
        d_sink = (p_d_sink != 0);
        d_denied = (p_d_denied != 0);
        d_data = p_d_data;
        d_corrupt = (p_d_corrupt != 0);
    end

    // Commit the next state on the clock edge and apply the interface reset.
    always_ff @(posedge clk or posedge rst) begin
        if (rst == 1'b1)
            q <= reset_state();
        else
            q <= next_state;
    end
endmodule
