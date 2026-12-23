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
//              Degub Interface                                               //
//              AMBA4 AHB-Lite Bus Interface                                  //
//              WishBone Bus Interface                                        //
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

// Top module
module peripheral_dbg_pu_riscv_syncreg (
  // Clock and reset connections for the transfer logic.
  input        clk_a,
  input        clk_b,
  input        rst,
  input  [3:0] data_in,
  output [3:0] data_out
);

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Samples held on the source and destination sides of the transfer.
  reg [3:0] reg_a;
  reg [3:0] reg_b;
  reg       strobe_toggle;
  reg       ack_toggle;

  // Allow another sample after the destination acknowledges the previous update.
  wire a_not_equal;
  wire a_enable;
  wire strobe_sff_out;
  wire ack_sff_out;

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  // Combinatorial assignments
  assign a_enable    = a_not_equal & ack_sff_out;
  assign a_not_equal = !(data_in == reg_a);
  assign data_out    = reg_b;

  // register A (latches input any time it changes)
  always @(posedge clk_a or posedge rst) begin : p_reg_a
    if (rst) begin
      reg_a <= 4'b0;
    end else if (a_enable) begin
      reg_a <= data_in;
    end
  end

  // register B (latches data from regA when enabled by the strobe SFF)
  always @(posedge clk_b or posedge rst) begin : p_reg_b
    if (rst) begin
      reg_b <= 4'b0;
    end else if (strobe_sff_out) begin
      reg_b <= reg_a;
    end
  end

  // 'strobe' toggle FF
  always @(posedge clk_a or posedge rst) begin : p_strobe_toggle
    if (rst) begin
      strobe_toggle <= 1'b0;
    end else if (a_enable) begin
      strobe_toggle <= ~strobe_toggle;
    end
  end

  // 'ack' toggle FF
  // This is set to '1' at reset, to initialize the unit.
  always @(posedge clk_b or posedge rst) begin : p_ack_toggle
    if (rst) begin
      ack_toggle <= 1'b1;
    end else if (strobe_sff_out) begin
      ack_toggle <= ~ack_toggle;
    end
  end

  // 'strobe' sync element
  peripheral_dbg_pu_riscv_syncflop u_strobe_sff (
    .dest_clk (clk_b),
    .d_set    (1'b0),
    .d_rst    (strobe_sff_out),
    .reset    (rst),
    .toggle_in(strobe_toggle),
    .d_out    (strobe_sff_out)
  );

  // 'ack' sync element
  peripheral_dbg_pu_riscv_syncflop u_ack_sff (
    .dest_clk (clk_a),
    .d_set    (1'b0),
    .d_rst    (a_enable),
    .reset    (rst),
    .toggle_in(ack_toggle),
    .d_out    (ack_sff_out)
  );
endmodule
