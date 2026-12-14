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
  bit sys_clock;
  always #10 sys_clock = ~sys_clock;

  peripheral_design_if vif (sys_clock);

  wire sys_reset = vif.sys_reset;
  wire jtag_tap_tdo, jtag_tap_shift_dr, jtag_tap_pause_dr, jtag_tap_update_dr, jtag_tap_capture_dr;
  wire dbg_if_tdo, dbg_if_select;
  wire [31:0] bb_addr, bb_din, bb_dout;
  wire        bb_en, bb_we;
  wire [ 3:0] bb_be;

  tap_top u_tap (
    .tdo_pad_o(vif.tdo_pad_o), .tms_pad_i(vif.tms_pad_i), .tck_pad_i(vif.tck_pad_i),
    .trst_pad_i(sys_reset), .tdi_pad_i(vif.tdi_pad_i), .tdo_padoe_o(),
    .tdo_o(jtag_tap_tdo),
    .shift_dr_o(jtag_tap_shift_dr), .pause_dr_o(jtag_tap_pause_dr),
    .update_dr_o(jtag_tap_update_dr), .capture_dr_o(jtag_tap_capture_dr),
    .extest_select_o(), .sample_preload_select_o(), .mbist_select_o(),
    .debug_select_o(dbg_if_select),
    .bs_chain_tdi_i(1'b0), .mbist_tdi_i(1'b0), .debug_tdi_i(dbg_if_tdo)
  );

  peripheral_dbg_pu_or1k_top u_dut (
    .cpu0_clk_i(sys_clock), .cpu0_rst_o(), .cpu0_addr_o(), .cpu0_data_o(),
    .cpu0_stb_o(), .cpu0_we_o(), .cpu0_data_i(32'h0), .cpu0_ack_i(1'b1),
    .cpu0_stall_o(), .cpu0_bp_i(1'b0),
    .cpu1_clk_i(sys_clock), .cpu1_rst_o(), .cpu1_addr_o(), .cpu1_data_o(),
    .cpu1_stb_o(), .cpu1_we_o(), .cpu1_data_i(32'h0), .cpu1_ack_i(1'b1),
    .cpu1_stall_o(), .cpu1_bp_i(1'b0),
    .tck_i(vif.tck_pad_i), .tdi_i(jtag_tap_tdo), .tdo_o(dbg_if_tdo), .rst_i(sys_reset),
    .capture_dr_i(jtag_tap_capture_dr), .shift_dr_i(jtag_tap_shift_dr),
    .pause_dr_i(jtag_tap_pause_dr), .update_dr_i(jtag_tap_update_dr),
    .debug_select_i(dbg_if_select),
    .bb_clk_i (sys_clock),
    .bb_rst_i (sys_reset),
    .bb_addr_o(bb_addr),
    .bb_din_o (bb_din),
    .bb_en_o  (bb_en),
    .bb_we_o  (bb_we),
    .bb_be_o  (bb_be),
    .bb_dout_i(bb_dout),
    .bb_jsp_addr_i(32'h0),
    .bb_jsp_din_i (32'h0),
    .bb_jsp_en_i  (1'b0),
    .bb_jsp_we_i  (1'b0),
    .bb_jsp_be_i  (4'h0),
    .bb_jsp_dout_o(),
    .int_o        ()
  );

  peripheral_dbg_ram_b3_bb ram (
    .bb_clk_i (sys_clock),
    .bb_rst_i (sys_reset),
    .bb_addr_i(bb_addr),
    .bb_din_i (bb_din),
    .bb_en_i  (bb_en),
    .bb_we_i  (bb_we),
    .bb_be_i  (bb_be),
    .bb_dout_o(bb_dout)
  );

  initial begin
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", vif);
    run_test("peripheral_uvm_test");
  end
endmodule
