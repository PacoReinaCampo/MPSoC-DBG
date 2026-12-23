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
//              AMBA4 AHB-Lite Bus Interface                                  //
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

// Model a word-addressed AHB4 memory for debug transactions.
module peripheral_dbg_ram_b3_ahb4 #(
  // Word width, address width and memory depth.
  parameter DW        = 32,
  parameter AW        = 32,
  parameter MEM_WORDS = 256
) (
  // Clock, reset and memory bus signals.
  input               ahb4_clk_i,
  input               ahb4_rstn_i,
  input               ahb4_hsel_i,
  input      [AW-1:0] ahb4_haddr_i,
  input      [DW-1:0] ahb4_hwdata_i,
  output reg [DW-1:0] ahb4_hrdata_o,
  input               ahb4_hwrite_i,
  input      [   2:0] ahb4_hsize_i,
  input      [   2:0] ahb4_hburst_i,
  input      [   3:0] ahb4_hprot_i,
  input      [   1:0] ahb4_htrans_i,
  input               ahb4_hmastlock_i,
  output              ahb4_hready_o,
  output              ahb4_hresp_o
);
  // Memory words and access state.
  reg     [DW-1:0] mem      [0:MEM_WORDS-1];
  reg              wr_phase;
  reg     [   7:0] wr_idx;
  reg     [   1:0] wr_off;
  reg     [   2:0] wr_size;
  integer          i;

  assign ahb4_hready_o = 1'b1;
  assign ahb4_hresp_o  = 1'b0;

  // Track the address phase for writes and return read data from the selected word.
  always @(posedge ahb4_clk_i or negedge ahb4_rstn_i) begin : p_memory_access
    if (!ahb4_rstn_i) begin
      wr_phase      <= 1'b0;
      wr_idx        <= 8'h0;
      wr_off        <= 2'b00;
      wr_size       <= 3'b010;
      ahb4_hrdata_o <= 32'h0;
      for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'h0;
    end else begin
      if (wr_phase) begin
        if (wr_size == 3'b000) begin
          case (wr_off)
            2'b00: mem[wr_idx][7:0] <= ahb4_hwdata_i[7:0];
            2'b01: mem[wr_idx][15:8] <= ahb4_hwdata_i[15:8];
            2'b10: mem[wr_idx][23:16] <= ahb4_hwdata_i[23:16];
            2'b11: mem[wr_idx][31:24] <= ahb4_hwdata_i[31:24];
          endcase
        end else if (wr_size == 3'b001) begin
          if (wr_off[1]) mem[wr_idx][31:16] <= ahb4_hwdata_i[31:16];
          else mem[wr_idx][15:0] <= ahb4_hwdata_i[15:0];
        end else begin
          mem[wr_idx] <= ahb4_hwdata_i;
        end
      end

      wr_phase <= 1'b0;
      if (ahb4_hsel_i && ahb4_htrans_i[1]) begin
        if (ahb4_hwrite_i) begin
          wr_phase <= 1'b1;
          wr_idx   <= ahb4_haddr_i[9:2];
          wr_off   <= ahb4_haddr_i[1:0];
          wr_size  <= ahb4_hsize_i;
        end else begin
          ahb4_hrdata_o <= mem[ahb4_haddr_i[9:2]];
        end
      end
    end
  end
endmodule
