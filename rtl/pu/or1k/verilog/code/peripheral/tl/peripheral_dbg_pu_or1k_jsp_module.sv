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
//              TileLink Bus Interface                          //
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

// Decode JTAG serial port transfers.
module peripheral_dbg_pu_or1k_jsp_module #(
  // Enable serial transfers spanning multiple bytes.
  parameter ADBG_JSP_SUPPORT_MULTI = "ENABLED"
) (
  // JTAG signals
  input  tck_i,
  output module_tdo_o,
  input  tdi_i,

  // TAP states
  input capture_dr_i,
  input shift_dr_i,
  input update_dr_i,

  // Shared scan data and control for the selected debug chain.
  input  [52:0] data_register_i,
  input         debug_select_i,
  input         module_select_i,
  output        top_inhibit_o,
  input         rst_i,

  // TileLink Bus Interface slave
  input         tl_clk_i,
  input         tl_rst_i,
  input  [ 2:0] tl_a_opcode_i,
  input  [ 2:0] tl_a_param_i,
  input  [ 1:0] tl_a_size_i,
  input  [ 3:0] tl_a_source_i,
  input  [31:0] tl_a_address_i,
  input  [ 3:0] tl_a_mask_i,
  input  [31:0] tl_a_data_i,
  input         tl_a_corrupt_i,
  input         tl_a_valid_i,
  output        tl_a_ready_o,
  output [ 2:0] tl_d_opcode_o,
  output [ 1:0] tl_d_param_o,
  output [ 1:0] tl_d_size_o,
  output [ 3:0] tl_d_source_o,
  output        tl_d_sink_o,
  output        tl_d_denied_o,
  output [31:0] tl_d_data_o,
  output        tl_d_corrupt_o,
  output        tl_d_valid_o,
  input         tl_d_ready_i,
  output        int_o
);

  // State encodings for the transfer sequencer.
  localparam [2:0] STATE_RD_IDLE = 3'h0;
  localparam [2:0] STATE_RD_COUNTS = 3'h1;
  localparam [2:0] STATE_RD_RDACK = 3'h2;
  localparam [2:0] STATE_RD_XFER = 3'h3;

  // State encodings for the transfer sequencer.
  localparam [2:0] STATE_WR_IDLE = 3'h0;
  localparam [2:0] STATE_WR_WAIT = 3'h1;
  localparam [2:0] STATE_WR_COUNTS = 3'h2;
  localparam [2:0] STATE_WR_XFER = 3'h3;

  // Shift outgoing data toward the serial output.
  reg [3:0] read_bit_count;
  reg [3:0] write_bit_count;
  reg [3:0] input_word_count;
  reg [3:0] output_word_count;
  reg [3:0] user_word_count;
  reg [7:0] data_out_shift_reg;

  // Coordinate serial bit counting and bus transfer strobes.
  reg rd_bit_ct_en;
  reg rd_bit_ct_rst;
  reg wr_bit_ct_en;
  reg wr_bit_ct_rst;
  reg in_word_ct_sel;
  reg out_word_ct_sel;
  reg in_word_ct_en;
  reg out_word_ct_en;
  reg user_word_ct_en;
  reg user_word_ct_sel;
  reg out_reg_ld_en;
  reg out_reg_shift_en;
  reg out_reg_data_sel;
  reg biu_rd_strobe;
  reg biu_wr_strobe;

  // Track the bit position within each serial word.
  wire in_word_count_zero;
  wire out_word_count_zero;
  wire user_word_count_zero;
  wire rd_bit_count_max;
  wire wr_bit_count_max;

  // Byte counts for the serial transfer.
  wire [3:0] data_to_in_word_counter;
  wire [3:0] data_to_out_word_counter;
  wire [3:0] data_to_user_word_counter;
  wire [3:0] decremented_in_word_count;
  wire [3:0] decremented_out_word_count;
  wire [3:0] decremented_user_word_count;
  wire [3:0] count_data_in;
  wire [7:0] data_to_biu;
  wire [7:0] data_from_biu;
  wire [3:0] biu_space_available;
  wire [3:0] biu_bytes_available;
  wire [7:0] count_data_from_biu;
  wire [7:0] out_reg_data;

  // Current state and decoded transition.
  reg [2:0] wr_module_state;
  reg [2:0] wr_module_next_state;
  reg [2:0] rd_module_state;
  reg [2:0] rd_module_next_state;

  assign count_data_from_biu = {biu_bytes_available, biu_space_available};
  assign count_data_in       = {tdi_i, data_register_i[52:50]};
  assign data_to_biu         = {tdi_i, data_register_i[52:46]};
  assign top_inhibit_o       = 1'b0;

  // Update write_bit_count on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_write_bit_count
    if (rst_i) begin
      write_bit_count <= 4'h0;
    end else if (wr_bit_ct_rst) begin
      write_bit_count <= 4'h0;
    end else if (wr_bit_ct_en) begin
      write_bit_count <= write_bit_count + 4'h1;
    end
  end

  assign wr_bit_count_max = (write_bit_count == 4'h7);

  // Update read_bit_count on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_read_bit_count
    if (rst_i) begin
      read_bit_count <= 4'h0;
    end else if (rd_bit_ct_rst) begin
      read_bit_count <= 4'h0;
    end else if (rd_bit_ct_en) begin
      read_bit_count <= read_bit_count + 4'h1;
    end
  end

  assign rd_bit_count_max = (read_bit_count == 4'h7);

  assign data_to_in_word_counter   = (in_word_ct_sel) ? decremented_in_word_count : biu_space_available;
  assign decremented_in_word_count = input_word_count - 4'h1;

  // Update input_word_count on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_input_word_count
    if (rst_i) begin
      input_word_count <= 4'h0;
    end else if (in_word_ct_en) begin
      input_word_count <= data_to_in_word_counter;
    end
  end

  assign in_word_count_zero = (input_word_count == 4'h0);

  assign data_to_out_word_counter   = (out_word_ct_sel) ? decremented_out_word_count : biu_bytes_available;
  assign decremented_out_word_count = output_word_count - 4'h1;

  // Update output_word_count on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_output_word_count
    if (rst_i) begin
      output_word_count <= 4'h0;
    end else if (out_word_ct_en) begin
      output_word_count <= data_to_out_word_counter;
    end
  end

  assign out_word_count_zero = (output_word_count == 4'h0);

  assign data_to_user_word_counter   = (user_word_ct_sel) ? decremented_user_word_count : count_data_in;
  assign decremented_user_word_count = user_word_count - 4'h1;

  // Update user_word_count on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_user_word_count
    if (rst_i) begin
      user_word_count <= 4'h0;
    end else if (user_word_ct_en) begin
      user_word_count <= data_to_user_word_counter;
    end
  end

  assign user_word_count_zero = (user_word_count == 4'h0);
  assign out_reg_data         = (out_reg_data_sel) ? count_data_from_biu : data_from_biu;

  // Update data_out_shift_reg on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_data_out_shift_reg
    if (rst_i) begin
      data_out_shift_reg <= 8'h0;
    end else if (out_reg_ld_en) begin
      data_out_shift_reg <= out_reg_data;
    end else if (out_reg_shift_en) begin
      data_out_shift_reg <= {1'b0, data_out_shift_reg[7:1]};
    end
  end

  assign module_tdo_o = data_out_shift_reg[0];

  // Connect the JSP TL interface.
  peripheral_dbg_pu_or1k_jsp_biu u_jsp_tl (
    .tck_i            (tck_i),
    .rst_i            (rst_i),
    .data_i           (data_to_biu),
    .data_o           (data_from_biu),
    .bytes_available_o(biu_bytes_available),
    .bytes_free_o     (biu_space_available),
    .rd_strobe_i      (biu_rd_strobe),
    .wr_strobe_i      (biu_wr_strobe),
    .debug_select_i   (debug_select_i),
    .tl_clk_i         (tl_clk_i),
    .tl_rst_i         (tl_rst_i),
    .tl_a_opcode_i    (tl_a_opcode_i),
    .tl_a_param_i     (tl_a_param_i),
    .tl_a_size_i      (tl_a_size_i),
    .tl_a_source_i    (tl_a_source_i),
    .tl_a_address_i   (tl_a_address_i),
    .tl_a_mask_i      (tl_a_mask_i),
    .tl_a_data_i      (tl_a_data_i),
    .tl_a_corrupt_i   (tl_a_corrupt_i),
    .tl_a_valid_i     (tl_a_valid_i),
    .tl_a_ready_o     (tl_a_ready_o),
    .tl_d_opcode_o    (tl_d_opcode_o),
    .tl_d_param_o     (tl_d_param_o),
    .tl_d_size_o      (tl_d_size_o),
    .tl_d_source_o    (tl_d_source_o),
    .tl_d_sink_o      (tl_d_sink_o),
    .tl_d_denied_o    (tl_d_denied_o),
    .tl_d_data_o      (tl_d_data_o),
    .tl_d_corrupt_o   (tl_d_corrupt_o),
    .tl_d_valid_o     (tl_d_valid_o),
    .tl_d_ready_i     (tl_d_ready_i),
    .int_o            (int_o)
  );

  // Input Control FSM
  always @(posedge tck_i or posedge rst_i) begin : p_wr_module_state
    if (rst_i) begin
      wr_module_state <= STATE_WR_IDLE;
    end else begin
      wr_module_state <= wr_module_next_state;
    end
  end

  // Compute wr_module_next_state from the current inputs.
  always @(*) begin : p_wr_module_next_state
    case (wr_module_state)
      STATE_WR_IDLE: begin
        if (module_select_i && capture_dr_i) begin
          if (ADBG_JSP_SUPPORT_MULTI != "NONE") begin
            wr_module_next_state = STATE_WR_WAIT;
          end else begin
            wr_module_next_state = STATE_WR_COUNTS;
          end
        end else begin
          wr_module_next_state = STATE_WR_IDLE;
        end
      end
      STATE_WR_WAIT: begin
        if (update_dr_i) begin
          wr_module_next_state = STATE_WR_IDLE;
        end else if (module_select_i && tdi_i) begin
          wr_module_next_state = STATE_WR_COUNTS;
        end else begin
          wr_module_next_state = STATE_WR_WAIT;
        end
      end
      STATE_WR_COUNTS: begin
        if (update_dr_i) begin
          wr_module_next_state = STATE_WR_IDLE;
        end else if (wr_bit_count_max) begin
          wr_module_next_state = STATE_WR_XFER;
        end else begin
          wr_module_next_state = STATE_WR_COUNTS;
        end
      end
      STATE_WR_XFER: begin
        if (update_dr_i) begin
          wr_module_next_state = STATE_WR_IDLE;
        end else begin
          wr_module_next_state = STATE_WR_XFER;
        end
      end
      default: begin
        wr_module_next_state = STATE_WR_IDLE;
      end
    endcase
  end

  // Compute wr_bit_ct_en, wr_bit_ct_rst from the current inputs.
  always @(*) begin : p_wr_bit_ct_en
    wr_bit_ct_en     = 1'b0;
    wr_bit_ct_rst    = 1'b0;
    in_word_ct_sel   = 1'b0;
    user_word_ct_sel = 1'b0;
    in_word_ct_en    = 1'b0;
    user_word_ct_en  = 1'b0;
    biu_wr_strobe    = 1'b0;

    case (wr_module_state)
      STATE_WR_IDLE: begin
        in_word_ct_sel = 1'b0;
        if (wr_module_next_state != STATE_WR_IDLE) begin
          wr_bit_ct_rst = 1'b1;
          in_word_ct_en = 1'b1;
        end
      end
      STATE_WR_WAIT: begin
        wr_bit_ct_en = 1'b0;
      end
      STATE_WR_COUNTS: begin
        if (shift_dr_i) begin
          wr_bit_ct_en     = 1'b1;
          user_word_ct_sel = 1'b0;
          if (wr_bit_count_max) begin
            wr_bit_ct_rst   = 1'b1;
            user_word_ct_en = 1'b1;
          end
        end
      end
      STATE_WR_XFER: begin
        if (shift_dr_i) begin
          wr_bit_ct_en     = 1'b1;
          in_word_ct_sel   = 1'b1;
          user_word_ct_sel = 1'b1;
          if (wr_bit_count_max) begin
            wr_bit_ct_rst = 1'b1;
            if (!(in_word_count_zero || user_word_count_zero)) begin
              biu_wr_strobe   = 1'b1;
              in_word_ct_en   = 1'b1;
              user_word_ct_en = 1'b1;
            end
          end
        end
      end
      default: begin
      end
    endcase
  end

  // Output Control FSM
  always @(posedge tck_i or posedge rst_i) begin : p_rd_module_state
    if (rst_i) begin
      rd_module_state <= STATE_RD_IDLE;
    end else begin
      rd_module_state <= rd_module_next_state;
    end
  end

  // Compute rd_module_next_state from the current inputs.
  always @(*) begin : p_rd_module_next_state
    case (rd_module_state)
      STATE_RD_IDLE: begin
        if (module_select_i && capture_dr_i) begin
          rd_module_next_state = STATE_RD_COUNTS;
        end else begin
          rd_module_next_state = STATE_RD_IDLE;
        end
      end
      STATE_RD_COUNTS: begin
        if (update_dr_i) begin
          rd_module_next_state = STATE_RD_IDLE;
        end else if (rd_bit_count_max) begin
          rd_module_next_state = STATE_RD_RDACK;
        end else begin
          rd_module_next_state = STATE_RD_COUNTS;
        end
      end
      STATE_RD_RDACK: begin
        if (update_dr_i) begin
          rd_module_next_state = STATE_RD_IDLE;
        end else begin
          rd_module_next_state = STATE_RD_XFER;
        end
      end
      STATE_RD_XFER: begin
        if (update_dr_i) begin
          rd_module_next_state = STATE_RD_IDLE;
        end else if (rd_bit_count_max) begin
          rd_module_next_state = STATE_RD_RDACK;
        end else begin
          rd_module_next_state = STATE_RD_XFER;
        end
      end
      default: begin
        rd_module_next_state = STATE_RD_IDLE;
      end
    endcase
  end

  // Compute rd_bit_ct_en, rd_bit_ct_rst from the current inputs.
  always @(*) begin : p_rd_bit_ct_en
    rd_bit_ct_en     = 1'b0;
    rd_bit_ct_rst    = 1'b0;
    out_word_ct_sel  = 1'b0;
    out_word_ct_en   = 1'b0;
    out_reg_ld_en    = 1'b0;
    out_reg_shift_en = 1'b0;
    out_reg_data_sel = 1'b0;
    biu_rd_strobe    = 1'b0;

    case (rd_module_state)
      STATE_RD_IDLE: begin
        out_reg_data_sel = 1'b1;
        out_word_ct_sel  = 1'b0;
        if (rd_module_next_state != STATE_RD_IDLE) begin
          out_reg_ld_en  = 1'b1;
          rd_bit_ct_rst  = 1'b1;
          out_word_ct_en = 1'b1;
        end
      end
      STATE_RD_COUNTS: begin
        if (shift_dr_i) begin
          rd_bit_ct_en     = 1'b1;
          out_reg_shift_en = 1'b1;
          if (rd_bit_count_max) begin
            rd_bit_ct_rst = 1'b1;
            if (!out_word_count_zero) begin
              out_reg_ld_en    = 1'b1;
              out_reg_shift_en = 1'b0;
            end
          end
        end
      end
      STATE_RD_RDACK: begin
        if (shift_dr_i) begin
          rd_bit_ct_en     = 1'b1;
          out_reg_shift_en = 1'b1;
          out_reg_data_sel = 1'b0;
          if (!out_word_count_zero) begin
            biu_rd_strobe = 1'b1;
          end
        end
      end
      STATE_RD_XFER: begin
        if (shift_dr_i) begin
          rd_bit_ct_en     = 1'b1;
          out_word_ct_sel  = 1'b1;
          out_reg_shift_en = 1'b1;
          out_reg_data_sel = 1'b0;
          if (rd_bit_count_max) begin
            rd_bit_ct_rst = 1'b1;
            if (!out_word_count_zero) begin
              out_reg_ld_en    = 1'b1;
              out_reg_shift_en = 1'b0;
              out_word_ct_en   = 1'b1;
            end
          end
        end
      end
      default: begin
      end
    endcase
  end
endmodule
