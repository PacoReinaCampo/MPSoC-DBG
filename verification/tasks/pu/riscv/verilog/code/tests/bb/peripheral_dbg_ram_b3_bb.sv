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
//              PU-RISCV                                                       //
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

module peripheral_dbg_ram_b3_bb #(
  parameter DW        = 32,
  parameter AW        = 32,
  parameter MEM_WORDS = 256
) (
  input               bb_clk_i,
  input               bb_rst_i,
  input      [AW-1:0] bb_addr_i,
  input      [DW-1:0] bb_din_i,
  input               bb_en_i,
  input               bb_we_i,
  input      [   3:0] bb_be_i,
  output reg [DW-1:0] bb_dout_o
);
  reg [DW-1:0] mem [0:MEM_WORDS-1];
  wire [7:0] idx = bb_addr_i[9:2];
  integer i;

  always @(posedge bb_clk_i) begin
    if (bb_rst_i) begin
      bb_dout_o <= 32'h0;
      for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'h0;
    end else if (bb_en_i) begin
      if (bb_we_i) begin
        if (bb_be_i[0]) mem[idx][ 7: 0] <= bb_din_i[ 7: 0];
        if (bb_be_i[1]) mem[idx][15: 8] <= bb_din_i[15: 8];
        if (bb_be_i[2]) mem[idx][23:16] <= bb_din_i[23:16];
        if (bb_be_i[3]) mem[idx][31:24] <= bb_din_i[31:24];
      end else begin
        bb_dout_o <= mem[idx];
      end
    end
  end
endmodule
