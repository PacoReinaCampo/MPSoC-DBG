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

`include "peripheral_dbg_pu_or1k_defines_ahb4.sv"

module peripheral_dbg_pu_or1k_ahb4_biu (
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

  // AMBA4 AHB-Lite Bus Interface master signals
  input ahb4_clk_i,
  input ahb4_rstn_i,
  output ahb4_hsel_o,
  output [31:0] ahb4_haddr_o,
  output [31:0] ahb4_hwdata_o,
  input [31:0] ahb4_hrdata_i,
  output ahb4_hwrite_o,
  output [2:0] ahb4_hsize_o,
  output [2:0] ahb4_hburst_o,
  output [3:0] ahb4_hprot_o,
  output [1:0] ahb4_htrans_o,
  output ahb4_hmastlock_o,
  input ahb4_hready_i,
  input ahb4_hresp_i
);

  reg  [ 3:0] sel_reg;
  reg  [ 2:0] size_reg;
  reg  [31:0] addr_reg;
  reg  [31:0] data_in_reg;
  reg  [31:0] data_out_reg;
  reg         wr_reg;
  reg         str_sync;
  reg         rdy_sync;
  reg         err_reg;

  reg         rdy_sync_tff1;
  reg         rdy_sync_tff2;
  reg         rdy_sync_tff2q;
  reg         str_sync_bff1;
  reg         str_sync_bff2;
  reg         str_sync_bff2q;

  reg  [ 3:0] be_dec;
  wire        start_toggle;
  reg  [31:0] swapped_data_i;
  reg  [31:0] swapped_data_out;

`ifdef DBG_AHB4_LITTLE_ENDIAN
  always @(*) begin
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
  always @(*) begin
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

  always @(*) begin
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

  always @(posedge tck_i or posedge rst_i) begin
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

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      str_sync <= 1'b0;
    end else if (strobe_i && rdy_o) begin
      str_sync <= ~str_sync;
    end
  end

  always @(posedge tck_i or posedge rst_i) begin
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
  always @(*) begin
    case (sel_reg)
      4'b1111: swapped_data_out = ahb4_hrdata_i;
      4'b0011: swapped_data_out = ahb4_hrdata_i;
      4'b1100: swapped_data_out = {16'h0, ahb4_hrdata_i[31:16]};
      4'b0001: swapped_data_out = ahb4_hrdata_i;
      4'b0010: swapped_data_out = {24'h0, ahb4_hrdata_i[15:8]};
      4'b0100: swapped_data_out = {16'h0, ahb4_hrdata_i[31:16]};
      4'b1000: swapped_data_out = {24'h0, ahb4_hrdata_i[31:24]};
      default: swapped_data_out = ahb4_hrdata_i;
    endcase
  end

  localparam [1:0] STATE_IDLE = 2'd0;
  localparam [1:0] STATE_ADDR = 2'd1;
  localparam [1:0] STATE_DATA = 2'd2;

  reg [1:0] ahb_state;
  wire      bus_rst = rst_i | (~ahb4_rstn_i);

  always @(posedge ahb4_clk_i or posedge bus_rst) begin
    if (bus_rst) begin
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

  always @(posedge ahb4_clk_i or posedge bus_rst) begin
    if (bus_rst) begin
      ahb_state    <= STATE_IDLE;
      err_reg      <= 1'b0;
      data_out_reg <= 32'h0;
      rdy_sync     <= 1'b0;
    end else begin
      case (ahb_state)
        STATE_IDLE: begin
          if (start_toggle) begin
            ahb_state <= STATE_ADDR;
          end
        end
        STATE_ADDR: begin
          if (ahb4_hready_i) begin
            ahb_state <= STATE_DATA;
          end
        end
        STATE_DATA: begin
          if (ahb4_hready_i) begin
            err_reg <= ahb4_hresp_i;
            if (!wr_reg && !ahb4_hresp_i) begin
              data_out_reg <= swapped_data_out;
            end
            rdy_sync  <= ~rdy_sync;
            ahb_state <= STATE_IDLE;
          end
        end
        default: ahb_state <= STATE_IDLE;
      endcase
    end
  end

  assign ahb4_hsel_o      = (ahb_state == STATE_ADDR);
  assign ahb4_htrans_o    = (ahb_state == STATE_ADDR) ? 2'b10 : 2'b00;
  assign ahb4_haddr_o     = addr_reg;
  assign ahb4_hwdata_o    = data_in_reg;
  assign ahb4_hwrite_o    = wr_reg;
  assign ahb4_hsize_o     = (size_reg == 3'd1) ? 3'b000 : (size_reg == 3'd2) ? 3'b001 : 3'b010;
  assign ahb4_hburst_o    = 3'b000;
  assign ahb4_hprot_o     = 4'b0011;
  assign ahb4_hmastlock_o = 1'b0;

endmodule
