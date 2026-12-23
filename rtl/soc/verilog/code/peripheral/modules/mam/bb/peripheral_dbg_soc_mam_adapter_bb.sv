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
//              Debug on Chip Interface                                       //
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
//   Philipp Wagner <philipp.wagner@tum.de>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

module peripheral_dbg_soc_mam_adapter_bb #(
  // Bus dimensions and selection of the debug access path.
  parameter  AW        = 32,
  parameter  DW        = 32,
  parameter  USE_DEBUG = 1,
  // Define sw.
  localparam SW        = DW / 8
) (
  // Clock and reset connections for the transfer logic.
  input           bb_in_clk_i,
  input           bb_in_rst_i,
  input  [AW-1:0] bb_in_addr_i,
  input  [DW-1:0] bb_in_din_i,
  input           bb_in_en_i,
  input  [SW-1:0] bb_in_we_i,
  output [DW-1:0] bb_in_dout_o,

  // Clock and reset connections for the transfer logic.
  output          bb_out_clk_i,
  output          bb_out_rst_i,
  output [AW-1:0] bb_out_addr_i,
  output [DW-1:0] bb_out_din_i,
  output          bb_out_en_i,
  output [SW-1:0] bb_out_we_i,
  input  [DW-1:0] bb_out_dout_o,

  // Interface connections for bb_mam_addr_o through bb_mam_dout_i.
  input  [AW-1:0] bb_mam_addr_o,
  input  [DW-1:0] bb_mam_din_o,
  input           bb_mam_en_o,
  input  [SW-1:0] bb_mam_we_o,
  output [DW-1:0] bb_mam_dout_i
);

  assign bb_out_clk_i = bb_in_clk_i;
  assign bb_out_rst_i = bb_in_rst_i;

  generate
    // Elaborate the DBG hardware for this configuration.
    if (USE_DEBUG == 1) begin : gen_dbg
      // Indicate that the current address belongs to the processor.
      wire addr_is_cpu = !bb_mam_en_o;

      assign bb_out_addr_i = addr_is_cpu ? bb_in_addr_i : bb_mam_addr_o;
      assign bb_out_din_i  = addr_is_cpu ? bb_in_din_i : bb_mam_din_o;
      assign bb_out_en_i   = addr_is_cpu ? bb_in_en_i : bb_mam_en_o;
      assign bb_out_we_i   = addr_is_cpu ? bb_in_we_i : bb_mam_we_o;

      assign bb_in_dout_o  = addr_is_cpu ? bb_out_dout_o : {DW{1'b0}};
      assign bb_mam_dout_i = ~addr_is_cpu ? bb_out_dout_o : {DW{1'b0}};
    end else begin : gen_bypass  // Select the bypass hardware path.
      assign bb_out_addr_i = bb_in_addr_i;
      assign bb_out_din_i  = bb_in_din_i;
      assign bb_out_en_i   = bb_in_en_i;
      assign bb_out_we_i   = bb_in_we_i;

      assign bb_in_dout_o  = bb_out_dout_o;
      assign bb_mam_dout_i = {DW{1'b0}};
    end
  endgenerate
endmodule
