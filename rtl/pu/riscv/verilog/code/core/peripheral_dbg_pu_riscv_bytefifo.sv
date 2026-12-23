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
module peripheral_dbg_pu_riscv_bytefifo (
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

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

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

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  // Combinatorial assignments
  assign bytes_avail = counter;
  assign bytes_free  = 4'h8 - bytes_avail;
  assign push_ok     = !(counter == 4'h8);
  assign pop_ok      = !(counter == 4'h0);

  // FIFO memory / shift registers

  // Reg 0 - takes input from DATA_IN
  always @(posedge clk or posedge rst) begin : p_reg0
    if (rst) begin
      reg0 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg0 <= data_in;
    end
  end

  // Reg 1 - takes input from reg0
  always @(posedge clk or posedge rst) begin : p_reg1
    if (rst) begin
      reg1 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg1 <= reg0;
    end
  end

  // Reg 2 - takes input from reg1
  always @(posedge clk or posedge rst) begin : p_reg2
    if (rst) begin
      reg2 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg2 <= reg1;
    end
  end

  // Reg 3 - takes input from reg2
  always @(posedge clk or posedge rst) begin : p_reg3
    if (rst) begin
      reg3 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg3 <= reg2;
    end
  end

  // Reg 4 - takes input from reg3
  always @(posedge clk or posedge rst) begin : p_reg4
    if (rst) begin
      reg4 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg4 <= reg3;
    end
  end

  // Reg 5 - takes input from reg4
  always @(posedge clk or posedge rst) begin : p_reg5
    if (rst) begin
      reg5 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg5 <= reg4;
    end
  end

  // Reg 6 - takes input from reg5
  always @(posedge clk or posedge rst) begin : p_reg6
    if (rst) begin
      reg6 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg6 <= reg5;
    end
  end

  // Reg 7 - takes input from reg6
  always @(posedge clk or posedge rst) begin : p_reg7
    if (rst) begin
      reg7 <= 8'h0;
    end else if (en & push_pop_n & push_ok) begin
      reg7 <= reg6;
    end
  end

  // Read counter
  // This is a 4-bit saturating up/down counter
  // The 'saturating' is done via push_ok and pop_ok
  always @(posedge clk or posedge rst) begin : p_counter
    if (rst) begin
      counter <= 4'h0;
    end else if (en & push_pop_n & push_ok) begin
      counter <= counter + 4'h1;
    end else if (en & ~push_pop_n & pop_ok) begin
      counter <= counter - 4'h1;
    end
  end

  // Output decoder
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
