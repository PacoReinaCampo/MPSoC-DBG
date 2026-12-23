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
//              BackBone Bus Interface                          //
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

module peripheral_dbg_pu_or1k_syncflop (
  // Sample the incoming toggle with the destination clock.
  input  dest_clk,
  input  d_set,
  input  d_rst,
  input  reset,
  input  toggle_in,
  output d_out
);

  // Successive clock samples for toggle detection.
  reg sync1;
  reg sync2;
  reg syncprev;
  reg srflop;

  // Detect a transition between successive synchronizer samples.
  wire syncxor;
  wire srinput;

  assign syncxor = sync2 ^ syncprev;
  assign srinput = syncxor | d_set;
  assign d_out   = srflop | syncxor;

  // Update sync1 on the rising edge of dest_clk.
  always @(posedge dest_clk or posedge reset) begin : p_sync1
    if (reset) begin
      sync1 <= 1'b0;
    end else begin
      sync1 <= toggle_in;
    end
  end

  // Update sync2 on the rising edge of dest_clk.
  always @(posedge dest_clk or posedge reset) begin : p_sync2
    if (reset) begin
      sync2 <= 1'b0;
    end else begin
      sync2 <= sync1;
    end
  end

  // Update syncprev on the rising edge of dest_clk.
  always @(posedge dest_clk or posedge reset) begin : p_syncprev
    if (reset) begin
      syncprev <= 1'b0;
    end else begin
      syncprev <= sync2;
    end
  end

  // Update srflop on the rising edge of dest_clk.
  always @(posedge dest_clk or posedge reset) begin : p_srflop
    if (reset) begin
      srflop <= 1'b0;
    end else if (d_rst) begin
      srflop <= 1'b0;
    end else if (srinput) begin
      srflop <= 1'b1;
    end
  end
endmodule
