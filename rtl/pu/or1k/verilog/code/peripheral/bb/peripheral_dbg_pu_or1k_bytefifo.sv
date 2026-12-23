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

module peripheral_dbg_pu_or1k_bytefifo (
  // A high push control writes a byte. A low level removes the oldest byte when enabled.
  input            clk,
  input            rst,
  input      [7:0] data_in,
  output reg [7:0] data_out,
  input            push_pop_n,
  input            en,
  output     [3:0] bytes_avail,
  output     [3:0] bytes_free
);

  // Byte storage ordered from newest to oldest.
  reg [7:0] reg0;
  reg [7:0] reg1;
  reg [7:0] reg2;
  reg [7:0] reg3;
  reg [7:0] reg4;
  reg [7:0] reg5;
  reg [7:0] reg6;
  reg [7:0] reg7;
  reg [3:0] counter;

  // Block writes when full and reads when empty.
  wire push_ok;
  wire pop_ok;

  assign bytes_avail = counter;
  assign bytes_free  = 4'h8 - bytes_avail;
  assign push_ok     = !(counter == 4'h8);
  assign pop_ok      = !(counter == 4'h0);

  // Update reg0, reg1 on the rising edge of clk.
  always @(posedge clk or posedge rst) begin : p_reg0
    if (rst) begin
      reg0 <= 8'h0;
      reg1 <= 8'h0;
      reg2 <= 8'h0;
      reg3 <= 8'h0;
      reg4 <= 8'h0;
      reg5 <= 8'h0;
      reg6 <= 8'h0;
      reg7 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg0 <= data_in;
      reg1 <= reg0;
      reg2 <= reg1;
      reg3 <= reg2;
      reg4 <= reg3;
      reg5 <= reg4;
      reg6 <= reg5;
      reg7 <= reg6;
    end
  end

  // Update counter on the rising edge of clk.
  always @(posedge clk or posedge rst) begin : p_counter
    if (rst) begin
      counter <= 4'h0;
    end else if (en & push_pop_n & push_ok) begin
      counter <= counter + 4'h1;
    end else if (en & (~push_pop_n) & pop_ok) begin
      counter <= counter - 4'h1;
    end
  end

  // Read the oldest queued byte according to FIFO occupancy.
  always @(*) begin : p_data_out
    case (counter)
      4'h1:    data_out = reg0;
      4'h2:    data_out = reg1;
      4'h3:    data_out = reg2;
      4'h4:    data_out = reg3;
      4'h5:    data_out = reg4;
      4'h6:    data_out = reg5;
      4'h7:    data_out = reg6;
      4'h8:    data_out = reg7;
      default: data_out = 8'h00;
    endcase
  end
endmodule
