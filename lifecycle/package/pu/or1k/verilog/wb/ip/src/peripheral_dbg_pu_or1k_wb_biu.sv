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
//              WishBone Bus Interface                          //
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

`include "peripheral_dbg_pu_or1k_defines_wb.sv"

// Transfer debug requests and return responses across clock domains.
module peripheral_dbg_pu_or1k_wb_biu (
  // Debug interface signals
  input             tck_i,
  input             rst_i,
  input      [31:0] data_i,
  output     [31:0] data_o,
  input      [31:0] addr_i,
  input             strobe_i,
  input             rd_wrn_i,
  output reg        rdy_o,
  output            err_o,
  input      [ 2:0] word_size_i,

  // WishBone Bus Interface master signals
  input             wb_clk_i,
  output     [31:0] wb_adr_o,
  output     [31:0] wb_dat_o,
  input      [31:0] wb_dat_i,
  output reg        wb_cyc_o,
  output reg        wb_stb_o,
  output     [ 3:0] wb_sel_o,
  output            wb_we_o,
  input             wb_ack_i,
  output            wb_cab_o,
  input             wb_err_i,
  output     [ 2:0] wb_cti_o,
  output     [ 1:0] wb_bte_o
);

  // State encodings for the transfer sequencer.
  localparam STATE_IDLE = 1'h0;
  localparam STATE_TRANSFER = 1'h1;

  // Latch the request address and associated transfer fields.
  reg [ 3:0] sel_reg;
  reg [ 2:0] size_reg;
  reg [31:0] addr_reg;
  reg [31:0] data_in_reg;
  reg [31:0] data_out_reg;
  reg        wr_reg;
  reg        str_sync;
  reg        rdy_sync;
  reg        err_reg;

  // Synchronize request and completion events between clock domains.
  reg rdy_sync_tff1;
  reg rdy_sync_tff2;
  reg rdy_sync_tff2q;
  reg str_sync_bff1;
  reg str_sync_bff2;
  reg str_sync_bff2q;

  // Decode enabled byte lanes from transfer size and address.
  reg  [ 3:0] be_dec;
  // A change in the synchronized request launches a bus transaction.
  wire        start_toggle;
  // Adjust the bus byte order for reads and writes.
  reg  [31:0] swapped_data_i;
  reg  [31:0] swapped_data_out;

`ifdef DBG_WB_LITTLE_ENDIAN
  // Map size and byte address to enabled lanes in little-endian order.
  always @(*) begin : p_be_dec
    case (word_size_i)
      3'h1: begin
        case (addr_i[1:0])
          2'b00:   be_dec = 4'b0001;
          2'b01:   be_dec = 4'b0010;
          2'b10:   be_dec = 4'b0100;
          default: be_dec = 4'b1000;
        endcase
      end
      3'h2:    be_dec = addr_i[1] ? 4'b1100 : 4'b0011;
      default: be_dec = 4'b1111;
    endcase
  end
`else
  // Map size and byte address to enabled lanes in big-endian order.
  always @(*) begin : p_be_dec_big_endian
    case (word_size_i)
      3'h1: begin
        case (addr_i[1:0])
          2'b00:   be_dec = 4'b1000;
          2'b01:   be_dec = 4'b0100;
          2'b10:   be_dec = 4'b0010;
          default: be_dec = 4'b0001;
        endcase
      end
      3'h2:    be_dec = addr_i[1] ? 4'b0011 : 4'b1100;
      default: be_dec = 4'b1111;
    endcase
  end
`endif

  // Place the incoming data in the selected write lanes.
  always @(*) begin : p_swapped_data_i
    case (be_dec)
      4'b1111: swapped_data_i = data_i;
      4'b0011: swapped_data_i = {16'h0, data_i[31:16]};
      4'b1100: swapped_data_i = data_i;
      4'b0001: swapped_data_i = {24'h0, data_i[31:24]};
      4'b0010: swapped_data_i = {16'h0, data_i[31:24], 8'h0};
      4'b0100: swapped_data_i = {8'h0, data_i[31:24], 16'h0};
      4'b1000: swapped_data_i = {data_i[31:24], 24'h0};
      default: swapped_data_i = data_i;
    endcase
  end

  // Update sel_reg, size_reg on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_sel_reg
    if (rst_i) begin
      sel_reg     <= 4'h0;
      size_reg    <= 3'h4;
      addr_reg    <= 32'h0;
      data_in_reg <= 32'h0;
      wr_reg      <= 1'b0;
    end else if (strobe_i && rdy_o) begin
      sel_reg  <= be_dec;
      size_reg <= word_size_i;
      addr_reg <= addr_i;
      if (!rd_wrn_i) begin
        data_in_reg <= swapped_data_i;
      end
      wr_reg <= ~rd_wrn_i;
    end
  end

  // Update str_sync on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_str_sync
    if (rst_i) begin
      str_sync <= 1'b0;
    end else if (strobe_i && rdy_o) begin
      str_sync <= ~str_sync;
    end
  end

  // Update rdy_sync_tff1, rdy_sync_tff2 on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_rdy_sync_tff1
    if (rst_i) begin
      rdy_sync_tff1  <= 1'b0;
      rdy_sync_tff2  <= 1'b0;
      rdy_sync_tff2q <= 1'b0;
      rdy_o          <= 1'b1;
    end else begin
      rdy_sync_tff1  <= rdy_sync;
      rdy_sync_tff2  <= rdy_sync_tff1;
      rdy_sync_tff2q <= rdy_sync_tff2;

      if (strobe_i && rdy_o) begin
        rdy_o <= 1'b0;
      end else if (rdy_sync_tff2 != rdy_sync_tff2q) begin
        rdy_o <= 1'b1;
      end
    end
  end

  assign data_o = data_out_reg;
  assign err_o  = err_reg;
  // Extract the selected read lanes from the returned bus data.
  always @(*) begin : p_swapped_data_out
    case (sel_reg)
      4'b1111: swapped_data_out = wb_dat_i;
      4'b0011: swapped_data_out = wb_dat_i;
      4'b1100: swapped_data_out = {16'h0, wb_dat_i[31:16]};
      4'b0001: swapped_data_out = wb_dat_i;
      4'b0010: swapped_data_out = {24'h0, wb_dat_i[15:8]};
      4'b0100: swapped_data_out = {16'h0, wb_dat_i[31:16]};
      4'b1000: swapped_data_out = {24'h0, wb_dat_i[31:24]};
      default: swapped_data_out = wb_dat_i;
    endcase
  end


  // Synchronize request and completion events between clock domains.
  reg data_o_en;
  reg rdy_sync_en;
  reg err_en;
  reg wb_fsm_state;
  reg next_fsm_state;

  assign wb_dat_o = data_in_reg;
  assign wb_we_o  = wr_reg;
  assign wb_adr_o = addr_reg;
  assign wb_sel_o = sel_reg;
  assign wb_cti_o = 3'h0;
  assign wb_bte_o = 2'h0;
  assign wb_cab_o = 1'b0;

  // Update str_sync_bff1, str_sync_bff2 on the rising edge of wb_clk_i.
  always @(posedge wb_clk_i or posedge rst_i) begin : p_str_sync_bff1
    if (rst_i) begin
      str_sync_bff1  <= 1'b0;
      str_sync_bff2  <= 1'b0;
      str_sync_bff2q <= 1'b0;
    end else begin
      str_sync_bff1  <= str_sync;
      str_sync_bff2  <= str_sync_bff1;
      str_sync_bff2q <= str_sync_bff2;
    end
  end

  assign start_toggle = (str_sync_bff2 != str_sync_bff2q);

  // Update err_reg, data_out_reg on the rising edge of wb_clk_i.
  always @(posedge wb_clk_i or posedge rst_i) begin : p_err_reg
    if (rst_i) begin
      err_reg      <= 1'b0;
      data_out_reg <= 32'h0;
      rdy_sync     <= 1'b0;
      wb_fsm_state <= STATE_IDLE;
    end else begin
      if (err_en) err_reg <= wb_err_i;
      if (data_o_en) data_out_reg <= swapped_data_out;
      if (rdy_sync_en) rdy_sync <= ~rdy_sync;
      wb_fsm_state <= next_fsm_state;
    end
  end

  // Compute STATE_IDLE, STATE_TRANSFER from the current inputs.
  always @(*) begin : p_next_fsm_state
    case (wb_fsm_state)
      STATE_IDLE:     next_fsm_state = (start_toggle && !(wb_ack_i || wb_err_i)) ? STATE_TRANSFER : STATE_IDLE;
      STATE_TRANSFER: next_fsm_state = (wb_ack_i || wb_err_i) ? STATE_IDLE : STATE_TRANSFER;
      default:        next_fsm_state = STATE_IDLE;
    endcase
  end

  // Compute rdy_sync_en, err_en from the current inputs.
  always @(*) begin : p_rdy_sync_en
    rdy_sync_en = 1'b0;
    err_en      = 1'b0;
    data_o_en   = 1'b0;
    wb_cyc_o    = 1'b0;
    wb_stb_o    = 1'b0;

    case (wb_fsm_state)
      STATE_IDLE: begin
        if (start_toggle) begin
          wb_cyc_o = 1'b1;
          wb_stb_o = 1'b1;
          if (wb_ack_i || wb_err_i) begin
            err_en      = 1'b1;
            rdy_sync_en = 1'b1;
          end
          if (wb_ack_i && !wr_reg) begin
            data_o_en = 1'b1;
          end
        end
      end
      STATE_TRANSFER: begin
        wb_cyc_o = 1'b1;
        wb_stb_o = 1'b1;
        if (wb_ack_i) begin
          err_en      = 1'b1;
          data_o_en   = 1'b1;
          rdy_sync_en = 1'b1;
        end else if (wb_err_i) begin
          err_en      = 1'b1;
          rdy_sync_en = 1'b1;
        end
      end
      default: begin
      end
    endcase
  end

endmodule
