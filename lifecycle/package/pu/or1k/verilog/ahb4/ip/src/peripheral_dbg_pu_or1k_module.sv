////////////////////////////////////////////////////////////////////////////////
//                                            __ _      _     _               //
//                                           / _(_)    | |   | |              //
//                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |              //
//               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |              //
//              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |              //
//               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|              //
//                  | |                                                       //
//                  |_|                                                       //
//                                                                            //
//                                                                            //
//              MPSoC-RISCV CPU                                               //
//              Debug Interface                                               //
//              PU-OR1K                                                       //
//              AMBA4 AHB-Lite Bus Interface                    //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2019 by the author(s)
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
//
////////////////////////////////////////////////////////////////////////////////
// Author(s):
//   Nathan Yawn <nathan.yawn@opencores.org>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

`include "peripheral_dbg_pu_or1k_defines.sv"

// Decode serial commands and control debug transfers.
module peripheral_dbg_pu_or1k_module #(
  // Select high-speed or standard serial transfer timing.
  parameter ADBG_USE_HISPEED = "ENABLED"
) (
  // JTAG signals
  input      tck_i,
  output reg module_tdo_o,
  input      tdi_i,

  // TAP states
  input capture_dr_i,
  input shift_dr_i,
  input update_dr_i,

  // Shared scan data and control for the selected debug chain.
  input      [52:0] data_register_i,
  input             module_select_i,
  output reg        top_inhibit_o,
  input             rst_i,

  // Interface to OR1200 debug unit
  input         cpu_clk_i,
  output [31:0] cpu_addr_o,
  input  [31:0] cpu_data_i,
  output [31:0] cpu_data_o,
  output        cpu_stb_o,
  output        cpu_we_o,
  input         cpu_ack_i,
  output        cpu_rst_o,
  input         cpu_bp_i,
  output        cpu_stall_o
);

  // State encodings for the transfer sequencer.
  localparam [3:0] STATE_IDLE = 4'h0;
  localparam [3:0] STATE_R_BEGIN = 4'h1;
  localparam [3:0] STATE_R_READY = 4'h2;
  localparam [3:0] STATE_R_STATUS = 4'h3;
  localparam [3:0] STATE_R_BURST = 4'h4;
  localparam [3:0] STATE_W_READY = 4'h5;
  localparam [3:0] STATE_W_WAIT = 4'h6;
  localparam [3:0] STATE_W_BURST = 4'h7;
  localparam [3:0] STATE_W_STATUS = 4'h8;
  localparam [3:0] STATE_R_CRC = 4'h9;
  localparam [3:0] STATE_W_CRC = 4'ha;
  localparam [3:0] STATE_W_MATCH = 4'hb;

  // Shift outgoing data toward the serial output.
  reg  [                        31:0] address_counter;
  reg  [                         5:0] bit_count;
  reg  [                        15:0] word_count;
  reg  [                         3:0] operation;
  reg  [                        31:0] data_out_shift_reg;
  // Status bits returned through the internal register interface.
  wire [                         1:0] internal_reg_status;
  // Index of the internal debug register selected for access.
  reg  [`DBG_OR1K_REGSELECT_SIZE-1:0] internal_register_select;

  // Serial CRC inputs and comparison results.
  reg       addr_sel;
  reg       addr_ct_en;
  reg       op_reg_en;
  reg       bit_ct_en;
  reg       bit_ct_rst;
  reg       word_ct_sel;
  reg       word_ct_en;
  reg       out_reg_ld_en;
  reg       out_reg_shift_en;
  reg       out_reg_data_sel;
  reg [1:0] tdo_output_sel;
  reg       biu_strobe;
  reg       crc_clr;
  reg       crc_en;
  reg       crc_in_sel;
  reg       crc_shift_en;
  reg       regsel_ld_en;
  reg       intreg_ld_en;

  // Serial CRC inputs and comparison results.
  wire word_count_zero;
  wire bit_count_max;
  wire module_cmd;
  wire biu_ready;
  wire burst_instruction;
  wire intreg_instruction;
  wire intreg_write;
  wire rd_op;
  wire crc_match;
  wire bit_count_32;

  // Serial CRC inputs and comparison results.
  wire [                         5:0] word_size_bits;
  wire [                         2:0] address_increment;
  wire [                        32:0] incremented_address;
  wire [                        31:0] data_to_addr_counter;
  wire [                        15:0] data_to_word_counter;
  wire [                        15:0] decremented_word_count;
  wire [                        31:0] address_data_in;
  wire [                        15:0] count_data_in;
  wire [                         3:0] operation_in;
  wire [                        31:0] data_to_biu;
  wire [                        31:0] data_from_biu;
  wire [                        31:0] crc_data_out;
  wire                                crc_data_in;
  wire                                crc_serial_out;
  wire [                        31:0] out_reg_data;
  // Readback data selected from the internal registers.
  reg  [                        31:0] data_from_internal_reg;
  // Internal register access strobes and selection data.
  wire                                status_reg_wr;
  wire [`DBG_OR1K_REGSELECT_SIZE-1:0] reg_select_data;

  // Current state and decoded transition.
  reg [3:0] module_state;
  reg [3:0] module_next_state;

  assign module_cmd      = ~(data_register_i[52]);
  assign operation_in    = data_register_i[51:48];
  assign address_data_in = data_register_i[47:16];
  assign count_data_in   = data_register_i[15:0];
  assign reg_select_data = data_register_i[47:(47-(`DBG_OR1K_REGSELECT_SIZE-1))];

  generate
    // Elaborate the hispeed hardware for this configuration.
    if (ADBG_USE_HISPEED != "NONE") begin : gen_hispeed
      assign data_to_biu = {tdi_i, data_register_i[52:22]};
    end else begin : gen_stdspeed  // Select the stdspeed hardware path.
      assign data_to_biu = data_register_i[52:21];
    end
  endgenerate

  assign burst_instruction  = (operation_in == `DBG_OR1K_CMD_BWRITE32) | (operation_in == `DBG_OR1K_CMD_BREAD32);
  assign intreg_instruction = (operation_in == `DBG_OR1K_CMD_IREG_WR) | (operation_in == `DBG_OR1K_CMD_IREG_SEL);
  assign intreg_write       = (operation_in == `DBG_OR1K_CMD_IREG_WR);

  assign word_size_bits    = 6'd31;
  assign address_increment = 3'd1;
  assign rd_op             = operation[2];

  // Update internal_register_select on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_internal_register_select
    if (rst_i) begin
      internal_register_select <= 1'h0;
    end else if (regsel_ld_en) begin
      internal_register_select <= reg_select_data;
    end
  end

  // Evaluate the data from internal reg logic.
  always @(*) begin : p_data_from_internal_reg
    case (internal_register_select)
      `DBG_OR1K_INTREG_STATUS: data_from_internal_reg = {30'h0, internal_reg_status};
      default:                 data_from_internal_reg = {30'h0, internal_reg_status};
    endcase
  end

  assign status_reg_wr = intreg_ld_en & (reg_select_data == `DBG_OR1K_INTREG_STATUS);

  // Connect the processor status register interface.
  peripheral_dbg_pu_or1k_status_reg u_or1k_statusreg (
    .data_i     (data_register_i[(47-`DBG_OR1K_REGSELECT_SIZE):(47-(`DBG_OR1K_REGSELECT_SIZE+1))]),
    .we_i       (status_reg_wr),
    .tck_i      (tck_i),
    .bp_i       (cpu_bp_i),
    .rst_i      (rst_i),
    .cpu_clk_i  (cpu_clk_i),
    .ctrl_reg_o (internal_reg_status),
    .cpu_stall_o(cpu_stall_o),
    .cpu_rst_o  (cpu_rst_o)
  );

  assign data_to_addr_counter = (addr_sel) ? incremented_address[31:0] : address_data_in;
  assign incremented_address  = {1'b0, address_counter} + {30'h0, address_increment};

  // Update address_counter on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_address_counter
    if (rst_i) begin
      address_counter <= 32'h0;
    end else if (addr_ct_en) begin
      address_counter <= data_to_addr_counter;
    end
  end

  // Update operation on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_operation
    if (rst_i) begin
      operation <= 4'h0;
    end else if (op_reg_en) begin
      operation <= operation_in;
    end
  end

  // Update bit_count on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_bit_count
    if (rst_i) begin
      bit_count <= 6'h0;
    end else if (bit_ct_rst) begin
      bit_count <= 6'h0;
    end else if (bit_ct_en) begin
      bit_count <= bit_count + 6'h1;
    end
  end

  assign bit_count_max = (bit_count == word_size_bits);
  assign bit_count_32  = (bit_count == 6'h20);

  assign data_to_word_counter   = (word_ct_sel) ? decremented_word_count : count_data_in;
  assign decremented_word_count = word_count - 16'h1;

  // Update word_count on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_word_count
    if (rst_i) begin
      word_count <= 16'h0;
    end else if (word_ct_en) begin
      word_count <= data_to_word_counter;
    end
  end

  assign word_count_zero = (word_count == 16'h0);

  assign out_reg_data = (out_reg_data_sel) ? data_from_internal_reg : data_from_biu;

  // Update data_out_shift_reg on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_data_out_shift_reg
    if (rst_i) begin
      data_out_shift_reg <= 32'h0;
    end else if (out_reg_ld_en) begin
      data_out_shift_reg <= out_reg_data;
    end else if (out_reg_shift_en) begin
      data_out_shift_reg <= {1'b0, data_out_shift_reg[31:1]};
    end
  end

  // Compute module_tdo_o from the current inputs.
  always @(*) begin : p_module_tdo_o
    if (tdo_output_sel == 2'h0) begin
      module_tdo_o = biu_ready;
    end else if (tdo_output_sel == 2'h1) begin
      module_tdo_o = data_out_shift_reg[0];
    end else if (tdo_output_sel == 2'h2) begin
      module_tdo_o = crc_match;
    end else begin
      module_tdo_o = crc_serial_out;
    end
  end

  // Connect the processor bus interface.
  peripheral_dbg_pu_or1k_biu u_or1k_biu (
    .tck_i   (tck_i),
    .rst_i   (rst_i),
    .data_i  (data_to_biu),
    .data_o  (data_from_biu),
    .addr_i  (address_counter),
    .strobe_i(biu_strobe),
    .rd_wrn_i(rd_op),
    .rdy_o   (biu_ready),

    .cpu_clk_i (cpu_clk_i),
    .cpu_addr_o(cpu_addr_o),
    .cpu_data_i(cpu_data_i),
    .cpu_data_o(cpu_data_o),
    .cpu_stb_o (cpu_stb_o),
    .cpu_we_o  (cpu_we_o),
    .cpu_ack_i (cpu_ack_i)
  );

  assign crc_data_in = (crc_in_sel) ? tdi_i : data_out_shift_reg[0];

  // Connect the processor CRC interface.
  peripheral_dbg_pu_or1k_crc32 u_or1k_crc (
    .clk       (tck_i),
    .data      (crc_data_in),
    .enable    (crc_en),
    .shift     (crc_shift_en),
    .clr       (crc_clr),
    .rst       (rst_i),
    .crc_out   (crc_data_out),
    .serial_out(crc_serial_out)
  );

  assign crc_match = (data_register_i[52:21] == crc_data_out);

  // Update module_state on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_module_state
    if (rst_i) begin
      module_state <= STATE_IDLE;
    end else begin
      module_state <= module_next_state;
    end
  end

  // Compute module_next_state from the current inputs.
  always @(*) begin : p_module_next_state
    case (module_state)
      STATE_IDLE: begin
        if (module_cmd && module_select_i && update_dr_i && burst_instruction && operation_in[2]) begin
          module_next_state = STATE_R_BEGIN;
        end else if (module_cmd && module_select_i && update_dr_i && burst_instruction) begin
          module_next_state = STATE_W_READY;
        end else begin
          module_next_state = STATE_IDLE;
        end
      end
      STATE_R_BEGIN: begin
        if (word_count_zero) begin
          module_next_state = STATE_IDLE;
        end else begin
          module_next_state = STATE_R_READY;
        end
      end
      STATE_R_READY: begin
        if (module_select_i && capture_dr_i) begin
          module_next_state = STATE_R_STATUS;
        end else begin
          module_next_state = STATE_R_READY;
        end
      end
      STATE_R_STATUS: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else if (biu_ready) begin
          module_next_state = STATE_R_BURST;
        end else begin
          module_next_state = STATE_R_STATUS;
        end
      end
      STATE_R_BURST: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else if (bit_count_max && word_count_zero) begin
          module_next_state = STATE_R_CRC;
        end else if (bit_count_max && (ADBG_USE_HISPEED == "NONE")) begin
          module_next_state = STATE_R_STATUS;
        end else begin
          module_next_state = STATE_R_BURST;
        end
      end
      STATE_R_CRC: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else begin
          module_next_state = STATE_R_CRC;
        end
      end
      STATE_W_READY: begin
        if (word_count_zero) begin
          module_next_state = STATE_IDLE;
        end else if (module_select_i && capture_dr_i) begin
          module_next_state = STATE_W_WAIT;
        end else begin
          module_next_state = STATE_W_READY;
        end
      end
      STATE_W_WAIT: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else if (module_select_i && data_register_i[52]) begin
          module_next_state = STATE_W_BURST;
        end else begin
          module_next_state = STATE_W_WAIT;
        end
      end
      STATE_W_BURST: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else if (bit_count_max) begin
          if (ADBG_USE_HISPEED != "NONE") begin
            if (word_count_zero) begin
              module_next_state = STATE_W_CRC;
            end else begin
              module_next_state = STATE_W_BURST;
            end
          end else begin
            module_next_state = STATE_W_STATUS;
          end
        end else begin
          module_next_state = STATE_W_BURST;
        end
      end
      STATE_W_STATUS: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else if (word_count_zero) begin
          module_next_state = STATE_W_CRC;
        end else begin
          module_next_state = STATE_W_BURST;
        end
      end
      STATE_W_CRC: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else if (bit_count_32) begin
          module_next_state = STATE_W_MATCH;
        end else begin
          module_next_state = STATE_W_CRC;
        end
      end
      STATE_W_MATCH: begin
        if (update_dr_i) begin
          module_next_state = STATE_IDLE;
        end else begin
          module_next_state = STATE_W_MATCH;
        end
      end
      default: begin
        module_next_state = STATE_IDLE;
      end
    endcase
  end

  // Compute addr_sel, addr_ct_en from the current inputs.
  always @(*) begin : p_addr_sel
    addr_sel         = 1'b1;
    addr_ct_en       = 1'b0;
    op_reg_en        = 1'b0;
    bit_ct_en        = 1'b0;
    bit_ct_rst       = 1'b0;
    word_ct_sel      = 1'b1;
    word_ct_en       = 1'b0;
    out_reg_ld_en    = 1'b0;
    out_reg_shift_en = 1'b0;
    tdo_output_sel   = 2'b01;
    biu_strobe       = 1'b0;
    crc_clr          = 1'b0;
    crc_en           = 1'b0;
    crc_in_sel       = 1'b0;
    crc_shift_en     = 1'b0;
    out_reg_data_sel = 1'b1;
    regsel_ld_en     = 1'b0;
    intreg_ld_en     = 1'b0;
    top_inhibit_o    = 1'b0;

    case (module_state)
      STATE_IDLE: begin
        addr_sel    = 1'b0;
        word_ct_sel = 1'b0;
        if (module_select_i & shift_dr_i) begin
          out_reg_shift_en = 1'b1;
        end
        if (module_select_i & capture_dr_i) begin
          out_reg_data_sel = 1'b1;
          out_reg_ld_en    = 1'b1;
        end
        if (module_select_i & module_cmd & update_dr_i) begin
          if (intreg_instruction) begin
            regsel_ld_en = 1'b1;
          end
          if (intreg_write) begin
            intreg_ld_en = 1'b1;
          end
        end
        if (module_next_state != STATE_IDLE) begin
          addr_ct_en = 1'b1;
          op_reg_en  = 1'b1;
          bit_ct_rst = 1'b1;
          word_ct_en = 1'b1;
          crc_clr    = 1'b1;
        end
      end
      STATE_R_BEGIN: begin
        if (!word_count_zero) begin
          biu_strobe = 1'b1;
          addr_sel   = 1'b1;
          addr_ct_en = 1'b1;
        end
      end
      STATE_R_READY: begin
      end
      STATE_R_STATUS: begin
        tdo_output_sel = 2'h0;
        top_inhibit_o  = 1'b1;
        if (module_next_state == STATE_R_BURST) begin
          out_reg_data_sel = 1'b0;
          out_reg_ld_en    = 1'b1;
          bit_ct_rst       = 1'b1;
          word_ct_sel      = 1'b1;
          word_ct_en       = 1'b1;
          if (!(decremented_word_count == 16'h0) && !word_count_zero) begin
            biu_strobe = 1'b1;
            addr_sel   = 1'b1;
            addr_ct_en = 1'b1;
          end
        end
      end
      STATE_R_BURST: begin
        tdo_output_sel   = 2'h1;
        out_reg_shift_en = 1'b1;
        bit_ct_en        = 1'b1;
        crc_en           = 1'b1;
        crc_in_sel       = 1'b0;
        top_inhibit_o    = 1'b1;

        if (bit_count_max && (ADBG_USE_HISPEED != "NONE")) begin
          out_reg_data_sel = 1'b0;
          out_reg_ld_en    = 1'b1;
          bit_ct_rst       = 1'b1;
          word_ct_sel      = 1'b1;
          word_ct_en       = 1'b1;
          if (!(decremented_word_count == 16'h0) && !word_count_zero) begin
            biu_strobe = 1'b1;
            addr_sel   = 1'b1;
            addr_ct_en = 1'b1;
          end
        end
      end
      STATE_R_CRC: begin
        tdo_output_sel = 2'h3;
        crc_shift_en   = 1'b1;
        top_inhibit_o  = 1'b1;
      end
      STATE_W_READY: begin
      end
      STATE_W_WAIT: begin
        tdo_output_sel = 2'h1;
        top_inhibit_o  = 1'b1;
        if (module_next_state == STATE_W_BURST) begin
          bit_ct_en   = 1'b1;
          word_ct_sel = 1'b1;
          word_ct_en  = 1'b1;
          crc_en      = 1'b1;
          crc_in_sel  = 1'b1;
        end
      end
      STATE_W_BURST: begin
        bit_ct_en      = 1'b1;
        tdo_output_sel = 2'h1;
        crc_en         = 1'b1;
        crc_in_sel     = 1'b1;
        top_inhibit_o  = 1'b1;

        if (bit_count_max && (ADBG_USE_HISPEED != "NONE")) begin
          bit_ct_rst  = 1'b1;
          biu_strobe  = 1'b1;
          addr_ct_en  = 1'b1;
          word_ct_sel = 1'b1;
          word_ct_en  = 1'b1;
        end
      end
      STATE_W_STATUS: begin
        tdo_output_sel = 2'h0;
        biu_strobe     = 1'b1;
        word_ct_sel    = 1'b1;
        word_ct_en     = 1'b1;
        bit_ct_rst     = 1'b1;
        addr_ct_en     = 1'b1;
        top_inhibit_o  = 1'b1;
      end
      STATE_W_CRC: begin
        bit_ct_en     = 1'b1;
        top_inhibit_o = 1'b1;
        if (module_next_state == STATE_W_MATCH) begin
          tdo_output_sel = 2'h2;
        end
      end
      STATE_W_MATCH: begin
        tdo_output_sel = 2'h2;
        top_inhibit_o  = 1'b1;
      end
      default: begin
      end
    endcase
  end
endmodule
