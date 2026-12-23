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
//              TileLink Bus Interface                          //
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

`include "peripheral_dbg_pu_or1k_defines.sv"

// Bridge processor stall and reset controls to the debug interface.
module peripheral_dbg_pu_or1k_status_reg (
  // Clock and reset connections for the serial debug path.
  input [`DBG_OR1K_STATUS_LEN-1:0] data_i,
  input                            we_i,
  input                            tck_i,
  input                            bp_i,
  input                            rst_i,
  input                            cpu_clk_i,

  // Processor debug connections.
  output     cpu_stall_o,
  output reg cpu_rst_o,

  // Expose the debug control register.
  output [`DBG_OR1K_STATUS_LEN-1:0] ctrl_reg_o
);

  // Track breakpoint and stall requests between the processor and debug clocks.
  reg cpu_reset;
  reg stall_bp;
  reg stall_bp_csff;
  reg stall_bp_tck;
  reg stall_reg;
  reg stall_reg_csff;
  reg stall_reg_cpu;
  reg cpu_reset_csff;

  // Update stall_bp on the rising edge of cpu_clk_i.
  always @(posedge cpu_clk_i or posedge rst_i) begin : p_stall_bp
    if (rst_i) begin
      stall_bp <= 1'b0;
    end else if (bp_i) begin
      stall_bp <= 1'b1;
    end else if (stall_reg_cpu) begin
      stall_bp <= 1'b0;
    end
  end

  // Update stall_bp_csff, stall_bp_tck on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_stall_bp_csff
    if (rst_i) begin
      stall_bp_csff <= 1'b0;
      stall_bp_tck  <= 1'b0;
    end else begin
      stall_bp_csff <= stall_bp;
      stall_bp_tck  <= stall_bp_csff;
    end
  end

  // Update stall_reg_csff, stall_reg_cpu on the rising edge of cpu_clk_i.
  always @(posedge cpu_clk_i or posedge rst_i) begin : p_stall_reg_csff
    if (rst_i) begin
      stall_reg_csff <= 1'b0;
      stall_reg_cpu  <= 1'b0;
    end else begin
      stall_reg_csff <= stall_reg;
      stall_reg_cpu  <= stall_reg_csff;
    end
  end

  assign cpu_stall_o = bp_i | stall_bp | stall_reg_cpu;

  // Update stall_reg on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_stall_reg
    if (rst_i) begin
      stall_reg <= 1'b0;
    end else if (stall_bp_tck) begin
      stall_reg <= 1'b1;
    end else if (we_i) begin
      stall_reg <= data_i[0];
    end
  end

  // Update cpu_reset on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_cpu_reset
    if (rst_i) begin
      cpu_reset <= 1'b0;
    end else if (we_i) begin
      cpu_reset <= data_i[1];
    end
  end

  // Update cpu_reset_csff, cpu_rst_o on the rising edge of cpu_clk_i.
  always @(posedge cpu_clk_i or posedge rst_i) begin : p_cpu_reset_csff
    if (rst_i) begin
      cpu_reset_csff <= 1'b0;
      cpu_rst_o      <= 1'b0;
    end else begin
      cpu_reset_csff <= cpu_reset;
      cpu_rst_o      <= cpu_reset_csff;
    end
  end

  assign ctrl_reg_o = {cpu_reset, stall_reg};
endmodule
