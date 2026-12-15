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
//              SoC OpenSoCDebug                                              //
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

`timescale 1ns / 10ps
`include "uvm_macros.svh"
import uvm_pkg::*;

`include "peripheral_interface.sv"
`include "peripheral_uvm_sequence_item.sv"
`include "peripheral_uvm_sequencer.sv"
`include "peripheral_uvm_sequence.sv"
`include "peripheral_uvm_driver.sv"
`include "peripheral_uvm_monitor.sv"
`include "peripheral_uvm_scoreboard.sv"
`include "peripheral_uvm_agent.sv"
`include "peripheral_uvm_environment.sv"
`include "peripheral_uvm_test.sv"

module peripheral_uvm_testbench;
  bit clk;
  always #5 clk = ~clk;

  peripheral_design_if vif (clk);
  wire rst = vif.rst;
  wire dii_flit mam_in  = vif.mam_in;
  dii_flit mam_out;
  wire mam_in_ready, mam_out_ready = vif.mam_out_ready;
  assign vif.mam_out      = mam_out;
  assign vif.mam_in_ready = mam_in_ready;

  wire dii_flit uart_in = vif.uart_in;
  dii_flit uart_out;
  wire uart_in_ready, uart_out_ready = vif.uart_out_ready;
  assign vif.uart_out      = uart_out;
  assign vif.uart_in_ready = uart_in_ready;

  logic [31:0] mam_addr, mam_din, mam_dout, out_addr, out_din, out_dout;
  logic        mam_en, out_clk, out_rst, out_en;
  logic [ 3:0] mam_we, out_we;

  peripheral_dbg_soc_osd_mam_bb #(
    .DATA_WIDTH(32), .ADDR_WIDTH(32), .REGIONS(1), .BASE_ADDR0(0), .MEM_SIZE0(1024)
  ) u_mam (
    .clk_i(clk), .rst_i(rst),
    .debug_in(mam_in), .debug_out(mam_out),
    .debug_in_ready(mam_in_ready), .debug_out_ready(mam_out_ready),
    .id(16'h0001),
    .addr_o(mam_addr), .din_o(mam_din), .en_o(mam_en), .we_o(mam_we), .dout_i(mam_dout)
  );

  peripheral_dbg_soc_mam_adapter_bb #(.AW(32), .DW(32), .USE_DEBUG(1)) u_adapter (
    .bb_in_clk_i(clk), .bb_in_rst_i(rst),
    .bb_in_addr_i(32'h0), .bb_in_din_i(32'h0), .bb_in_en_i(1'b0), .bb_in_we_i(4'h0), .bb_in_dout_o(),
    .bb_out_clk_i(out_clk), .bb_out_rst_i(out_rst),
    .bb_out_addr_i(out_addr), .bb_out_din_i(out_din), .bb_out_en_i(out_en), .bb_out_we_i(out_we), .bb_out_dout_o(out_dout),
    .bb_mam_addr_o(mam_addr), .bb_mam_din_o(mam_din), .bb_mam_en_o(mam_en), .bb_mam_we_o(mam_we), .bb_mam_dout_i(mam_dout)
  );

  peripheral_dbg_ram_b3_bb u_ram (
    .bb_clk_i(out_clk), .bb_rst_i(out_rst),
    .bb_addr_i(out_addr), .bb_din_i(out_din), .bb_en_i(out_en), .bb_we_i(out_we), .bb_dout_o(out_dout)
  );

  peripheral_dbg_soc_osd_dem_uart_bb #(.DW(32)) u_uart (
    .clk(clk), .rst(rst),
    .debug_in(uart_in), .debug_out(uart_out),
    .debug_in_ready(uart_in_ready), .debug_out_ready(uart_out_ready),
    .id(16'h0002), .irq(),
    .bb_addr_i(4'h0), .bb_din_i(32'h0), .bb_en_i(1'b0), .bb_we_i(4'h0), .bb_dout_o()
  );

  initial begin
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", vif);
    run_test("peripheral_uvm_test");
  end
endmodule
