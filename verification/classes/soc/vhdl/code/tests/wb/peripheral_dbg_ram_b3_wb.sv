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
//              SoC OpenSoCDebug                                                       //
//              WishBone Bus Interface                                        //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2025 by the author(s)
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
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

// Model a word-addressed WB memory for debug transactions.
module peripheral_dbg_ram_b3_wb #(
  // Word width, address width and memory depth.
  parameter DW        = 32,
  parameter AW        = 32,
  parameter MEM_WORDS = 256
) (
  // Clock, reset and memory bus signals.
  input               wb_clk_i,
  input               wb_rst_i,
  input      [AW-1:0] wb_adr_i,
  input      [DW-1:0] wb_dat_i,
  input      [   3:0] wb_sel_i,
  input               wb_we_i,
  input      [   1:0] wb_bte_i,
  input      [   2:0] wb_cti_i,
  input               wb_cyc_i,
  input               wb_stb_i,
  output reg          wb_ack_o,
  output              wb_err_o,
  output              wb_rty_o,
  output reg [DW-1:0] wb_dat_o
);
  // Memory words and access state.
  reg     [DW-1:0] mem                 [0:MEM_WORDS-1];
  // Use byte address bits 9 through 2 as the word index.
  wire    [   7:0] idx = wb_adr_i[9:2];
  // Word index for reset initialization.
  integer          i;

  assign wb_err_o = 1'b0;
  assign wb_rty_o = 1'b0;

  // Acknowledge bus requests and update the selected byte lanes.
  always @(posedge wb_clk_i) begin : p_memory_access
    if (wb_rst_i) begin
      wb_ack_o <= 1'b0;
      wb_dat_o <= 32'h0;
      for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'h0;
    end else begin
      wb_ack_o <= 1'b0;
      if (wb_cyc_i && wb_stb_i && !wb_ack_o) begin
        wb_ack_o <= 1'b1;
        if (wb_we_i) begin
          if (wb_sel_i[0]) mem[idx][7:0] <= wb_dat_i[7:0];
          if (wb_sel_i[1]) mem[idx][15:8] <= wb_dat_i[15:8];
          if (wb_sel_i[2]) mem[idx][23:16] <= wb_dat_i[23:16];
          if (wb_sel_i[3]) mem[idx][31:24] <= wb_dat_i[31:24];
        end else begin
          wb_dat_o <= mem[idx];
        end
      end
    end
  end
endmodule
