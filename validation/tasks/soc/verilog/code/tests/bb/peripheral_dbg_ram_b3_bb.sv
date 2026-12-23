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
//              BackBone Bus Interface                                        //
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

// Model a word-addressed BB memory for debug transactions.
module peripheral_dbg_ram_b3_bb #(
  // Word width, address width and memory depth.
  parameter  DW        = 32,
  parameter  AW        = 32,
  parameter  MEM_WORDS = 256,
  // Number of byte lanes in a data word.
  localparam SW        = DW / 8
) (
  // Clock, reset and memory bus signals.
  input           bb_clk_i,
  input           bb_rst_i,
  input  [AW-1:0] bb_addr_i,
  input  [DW-1:0] bb_din_i,
  input           bb_en_i,
  input  [SW-1:0] bb_we_i,
  output [DW-1:0] bb_dout_o
);
  // Memory words and access state.
  reg     [DW-1:0] mem                  [0:MEM_WORDS-1];
  // Use byte address bits 9 through 2 as the word index.
  wire    [   7:0] idx = bb_addr_i[9:2];
  // Word index for reset initialization.
  integer          i;

  // Apply byte enables and return data from the selected word.
  always @(posedge bb_clk_i) begin : p_memory_access
    if (bb_rst_i) begin
      for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = {DW{1'b0}};
    end else if (bb_en_i) begin
      if (bb_we_i[0]) mem[idx][7:0] <= bb_din_i[7:0];
      if (bb_we_i[1]) mem[idx][15:8] <= bb_din_i[15:8];
      if (bb_we_i[2]) mem[idx][23:16] <= bb_din_i[23:16];
      if (bb_we_i[3]) mem[idx][31:24] <= bb_din_i[31:24];
    end
  end

  assign bb_dout_o = (bb_en_i && (bb_we_i == {SW{1'b0}})) ? mem[idx] : {DW{1'b0}};
endmodule
