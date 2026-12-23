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
//              AMBA4 APB4 Bus Interface                                      //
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

// Model a word-addressed APB4 memory for debug transactions.
module peripheral_dbg_ram_b3_apb4 #(
  // Word width, address width and memory depth.
  parameter DW        = 32,
  parameter AW        = 32,
  parameter MEM_WORDS = 256
) (
  // Clock, reset and memory bus signals.
  input               apb4_pclk_i,
  input               apb4_presetn_i,
  input               apb4_psel_i,
  input               apb4_penable_i,
  input      [AW-1:0] apb4_paddr_i,
  input               apb4_pwrite_i,
  input      [DW-1:0] apb4_pwdata_i,
  input      [   3:0] apb4_pstrb_i,
  input      [   2:0] apb4_pprot_i,
  output reg [DW-1:0] apb4_prdata_o,
  output              apb4_pready_o,
  output              apb4_pslverr_o
);
  // Memory words and access state.
  reg     [DW-1:0] mem                     [0:MEM_WORDS-1];
  // Use byte address bits 9 through 2 as the word index.
  wire    [   7:0] idx = apb4_paddr_i[9:2];
  // Word index for reset initialization.
  integer          i;

  assign apb4_pready_o  = 1'b1;
  assign apb4_pslverr_o = 1'b0;

  // Service selected transfers and clear memory on active-low reset.
  always @(posedge apb4_pclk_i or negedge apb4_presetn_i) begin : p_memory_access
    if (!apb4_presetn_i) begin
      apb4_prdata_o <= 32'h0;
      for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'h0;
    end else if (apb4_psel_i) begin
      if (apb4_pwrite_i && apb4_penable_i) begin
        if (apb4_pstrb_i[0]) mem[idx][7:0] <= apb4_pwdata_i[7:0];
        if (apb4_pstrb_i[1]) mem[idx][15:8] <= apb4_pwdata_i[15:8];
        if (apb4_pstrb_i[2]) mem[idx][23:16] <= apb4_pwdata_i[23:16];
        if (apb4_pstrb_i[3]) mem[idx][31:24] <= apb4_pwdata_i[31:24];
      end else if (!apb4_pwrite_i) begin
        apb4_prdata_o <= mem[idx];
      end
    end
  end
endmodule
