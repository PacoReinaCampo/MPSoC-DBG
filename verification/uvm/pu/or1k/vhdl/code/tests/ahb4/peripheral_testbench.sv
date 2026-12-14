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
  wire        ahb4_hsel, ahb4_hwrite, ahb4_hmastlock, ahb4_hready, ahb4_hresp;
  wire [31:0] ahb4_haddr, ahb4_hwdata, ahb4_hrdata;
  wire [ 2:0] ahb4_hsize, ahb4_hburst;
  wire [ 3:0] ahb4_hprot;
  wire [ 1:0] ahb4_htrans;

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
    .ahb4_clk_i      (sys_clock),
    .ahb4_rstn_i     (~sys_reset),
    .ahb4_hsel_o     (ahb4_hsel),
    .ahb4_haddr_o    (ahb4_haddr),
    .ahb4_hwdata_o   (ahb4_hwdata),
    .ahb4_hrdata_i   (ahb4_hrdata),
    .ahb4_hwrite_o   (ahb4_hwrite),
    .ahb4_hsize_o    (ahb4_hsize),
    .ahb4_hburst_o   (ahb4_hburst),
    .ahb4_hprot_o    (ahb4_hprot),
    .ahb4_htrans_o   (ahb4_htrans),
    .ahb4_hmastlock_o(ahb4_hmastlock),
    .ahb4_hready_i   (ahb4_hready),
    .ahb4_hresp_i    (ahb4_hresp),
    .ahb4_jsp_hsel_i     (1'b0),
    .ahb4_jsp_haddr_i    (32'h0),
    .ahb4_jsp_hwdata_i   (32'h0),
    .ahb4_jsp_hrdata_o   (),
    .ahb4_jsp_hwrite_i   (1'b0),
    .ahb4_jsp_hsize_i    (3'h0),
    .ahb4_jsp_hburst_i   (3'h0),
    .ahb4_jsp_hprot_i    (4'h0),
    .ahb4_jsp_htrans_i   (2'h0),
    .ahb4_jsp_hmastlock_i(1'b0),
    .ahb4_jsp_hready_i   (1'b1),
    .ahb4_jsp_hready_o   (),
    .ahb4_jsp_hresp_o    (),
    .int_o               ()
  );

  peripheral_dbg_ram_b3_ahb4 ram (
    .ahb4_clk_i      (sys_clock),
    .ahb4_rstn_i     (~sys_reset),
    .ahb4_hsel_i     (ahb4_hsel),
    .ahb4_haddr_i    (ahb4_haddr),
    .ahb4_hwdata_i   (ahb4_hwdata),
    .ahb4_hrdata_o   (ahb4_hrdata),
    .ahb4_hwrite_i   (ahb4_hwrite),
    .ahb4_hsize_i    (ahb4_hsize),
    .ahb4_hburst_i   (ahb4_hburst),
    .ahb4_hprot_i    (ahb4_hprot),
    .ahb4_htrans_i   (ahb4_htrans),
    .ahb4_hmastlock_i(ahb4_hmastlock),
    .ahb4_hready_o   (ahb4_hready),
    .ahb4_hresp_o    (ahb4_hresp)
  );

  initial begin
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", vif);
    run_test("peripheral_uvm_test");
  end
endmodule
