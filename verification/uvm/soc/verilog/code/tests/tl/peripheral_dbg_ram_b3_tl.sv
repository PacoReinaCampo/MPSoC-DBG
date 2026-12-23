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
//              TileLink Bus Interface                                        //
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

// Model a word-addressed TL memory for debug transactions.
module peripheral_dbg_ram_b3_tl #(
  // Word width, address width and memory depth.
  parameter DW        = 32,
  parameter AW        = 32,
  parameter MEM_WORDS = 256
) (
  // Clock, reset and memory bus signals.
  input               tl_clk_i,
  input               tl_rst_i,
  input      [   2:0] tl_a_opcode_i,
  input      [   2:0] tl_a_param_i,
  input      [   2:0] tl_a_size_i,
  input      [   3:0] tl_a_source_i,
  input      [AW-1:0] tl_a_address_i,
  input      [   3:0] tl_a_mask_i,
  input      [DW-1:0] tl_a_data_i,
  input               tl_a_corrupt_i,
  input               tl_a_valid_i,
  output              tl_a_ready_o,
  output reg [   2:0] tl_d_opcode_o,
  output reg [   1:0] tl_d_param_o,
  output reg [   2:0] tl_d_size_o,
  output reg [   3:0] tl_d_source_o,
  output reg          tl_d_sink_o,
  output reg          tl_d_denied_o,
  output reg [DW-1:0] tl_d_data_o,
  output reg          tl_d_corrupt_o,
  output reg          tl_d_valid_o,
  input               tl_d_ready_i
);
  // Memory words and access state.
  reg     [DW-1:0] mem                       [0:MEM_WORDS-1];
  // Use byte address bits 9 through 2 as the word index.
  wire    [   7:0] idx = tl_a_address_i[9:2];
  // Word index for reset initialization.
  integer          i;

  assign tl_a_ready_o = !tl_d_valid_o;

  // Latch the request metadata and return the memory response.
  always @(posedge tl_clk_i) begin : p_memory_access
    if (tl_rst_i) begin
      tl_d_opcode_o  <= 3'd0;
      tl_d_param_o   <= 2'd0;
      tl_d_size_o    <= 3'd2;
      tl_d_source_o  <= 4'd0;
      tl_d_sink_o    <= 1'b0;
      tl_d_denied_o  <= 1'b0;
      tl_d_data_o    <= 32'h0;
      tl_d_corrupt_o <= 1'b0;
      tl_d_valid_o   <= 1'b0;
      for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'h0;
    end else begin
      if (tl_d_valid_o && tl_d_ready_i) begin
        tl_d_valid_o <= 1'b0;
      end else if (tl_a_valid_i && tl_a_ready_o) begin
        tl_d_param_o   <= 2'd0;
        tl_d_size_o    <= tl_a_size_i;
        tl_d_source_o  <= tl_a_source_i;
        tl_d_sink_o    <= 1'b0;
        tl_d_denied_o  <= 1'b0;
        tl_d_corrupt_o <= 1'b0;
        tl_d_valid_o   <= 1'b1;
        if (tl_a_opcode_i == 3'd0 || tl_a_opcode_i == 3'd1) begin
          if (tl_a_mask_i[0]) mem[idx][7:0] <= tl_a_data_i[7:0];
          if (tl_a_mask_i[1]) mem[idx][15:8] <= tl_a_data_i[15:8];
          if (tl_a_mask_i[2]) mem[idx][23:16] <= tl_a_data_i[23:16];
          if (tl_a_mask_i[3]) mem[idx][31:24] <= tl_a_data_i[31:24];
          tl_d_opcode_o <= 3'd0;  // AccessAck
          tl_d_data_o   <= 32'h0;
        end else begin
          tl_d_opcode_o <= 3'd1;  // AccessAckData
          tl_d_data_o   <= mem[idx];
        end
      end
    end
  end
endmodule
