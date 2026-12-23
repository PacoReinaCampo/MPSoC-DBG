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
//              AMBA4 AXI4 Bus Interface                                      //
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

// Exercise the AXI4 memory path through the processor JTAG interface.
module peripheral_uvm_testbench;
  // Clock shared by the test and the design.
  bit sys_clock;

  // Expose the clock and test pins through the shared interface.
  peripheral_design_if u_vif (sys_clock);

  // Reset driven through the shared interface.
  wire        sys_reset = u_vif.sys_reset;
  // TAP pins, scan control and debug data path.
  wire        jtag_tap_tdo;
  wire        jtag_tap_shift_dr;
  wire        jtag_tap_pause_dr;
  wire        jtag_tap_update_dr;
  wire        jtag_tap_capture_dr;
  wire        dbg_if_tdo;
  wire        dbg_if_select;
  // Memory bus signals between the debug unit and the test RAM.
  wire [ 3:0] axi4_awid;
  wire [ 3:0] axi4_awcache;
  wire [ 3:0] axi4_awqos;
  wire [ 3:0] axi4_wstrb;
  wire [ 3:0] axi4_bid;
  wire [ 3:0] axi4_arid;
  wire [ 3:0] axi4_arcache;
  wire [ 3:0] axi4_arqos;
  wire [ 3:0] axi4_rid;
  wire [31:0] axi4_awaddr;
  wire [31:0] axi4_wdata;
  wire [31:0] axi4_araddr;
  wire [31:0] axi4_rdata;
  wire [ 7:0] axi4_awlen;
  wire [ 7:0] axi4_arlen;
  wire [ 2:0] axi4_awsize;
  wire [ 2:0] axi4_awprot;
  wire [ 2:0] axi4_arsize;
  wire [ 2:0] axi4_arprot;
  wire [ 1:0] axi4_awburst;
  wire [ 1:0] axi4_bresp;
  wire [ 1:0] axi4_arburst;
  wire [ 1:0] axi4_rresp;
  wire        axi4_awlock;
  wire        axi4_awvalid;
  wire        axi4_awready;
  wire        axi4_wlast;
  wire        axi4_wvalid;
  wire        axi4_wready;
  wire        axi4_bvalid;
  wire        axi4_bready;
  wire        axi4_arlock;
  wire        axi4_arvalid;
  wire        axi4_arready;
  wire        axi4_rlast;
  wire        axi4_rvalid;
  wire        axi4_rready;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #10 sys_clock = ~sys_clock;
  end

  // Decode JTAG scans and route the selected data register to TDO.
  tap_top u_tap (
    .tdo_pad_o              (u_vif.tdo_pad_o),
    .tms_pad_i              (u_vif.tms_pad_i),
    .tck_pad_i              (u_vif.tck_pad_i),
    .trst_pad_i             (sys_reset),
    .tdi_pad_i              (u_vif.tdi_pad_i),
    .tdo_padoe_o            (),
    .tdo_o                  (jtag_tap_tdo),
    .shift_dr_o             (jtag_tap_shift_dr),
    .pause_dr_o             (jtag_tap_pause_dr),
    .update_dr_o            (jtag_tap_update_dr),
    .capture_dr_o           (jtag_tap_capture_dr),
    .extest_select_o        (),
    .sample_preload_select_o(),
    .mbist_select_o         (),
    .debug_select_o         (dbg_if_select),
    .bs_chain_tdi_i         (1'b0),
    .mbist_tdi_i            (1'b0),
    .debug_tdi_i            (dbg_if_tdo)
  );

  // Route TAP traffic to the processor debug unit.
  peripheral_dbg_pu_or1k_top u_dut (
    .cpu0_clk_i        (sys_clock),
    .cpu0_rst_o        (),
    .cpu0_addr_o       (),
    .cpu0_data_o       (),
    .cpu0_stb_o        (),
    .cpu0_we_o         (),
    .cpu0_data_i       (32'h0),
    .cpu0_ack_i        (1'b1),
    .cpu0_stall_o      (),
    .cpu0_bp_i         (1'b0),
    .cpu1_clk_i        (sys_clock),
    .cpu1_rst_o        (),
    .cpu1_addr_o       (),
    .cpu1_data_o       (),
    .cpu1_stb_o        (),
    .cpu1_we_o         (),
    .cpu1_data_i       (32'h0),
    .cpu1_ack_i        (1'b1),
    .cpu1_stall_o      (),
    .cpu1_bp_i         (1'b0),
    .tck_i             (u_vif.tck_pad_i),
    .tdi_i             (jtag_tap_tdo),
    .tdo_o             (dbg_if_tdo),
    .rst_i             (sys_reset),
    .capture_dr_i      (jtag_tap_capture_dr),
    .shift_dr_i        (jtag_tap_shift_dr),
    .pause_dr_i        (jtag_tap_pause_dr),
    .update_dr_i       (jtag_tap_update_dr),
    .debug_select_i    (dbg_if_select),
    .axi4_aclk_i       (sys_clock),
    .axi4_aresetn_i    (~sys_reset),
    .axi4_awid_o       (axi4_awid),
    .axi4_awaddr_o     (axi4_awaddr),
    .axi4_awlen_o      (axi4_awlen),
    .axi4_awsize_o     (axi4_awsize),
    .axi4_awburst_o    (axi4_awburst),
    .axi4_awlock_o     (axi4_awlock),
    .axi4_awcache_o    (axi4_awcache),
    .axi4_awprot_o     (axi4_awprot),
    .axi4_awqos_o      (axi4_awqos),
    .axi4_awvalid_o    (axi4_awvalid),
    .axi4_awready_i    (axi4_awready),
    .axi4_wdata_o      (axi4_wdata),
    .axi4_wstrb_o      (axi4_wstrb),
    .axi4_wlast_o      (axi4_wlast),
    .axi4_wvalid_o     (axi4_wvalid),
    .axi4_wready_i     (axi4_wready),
    .axi4_bid_i        (axi4_bid),
    .axi4_bresp_i      (axi4_bresp),
    .axi4_bvalid_i     (axi4_bvalid),
    .axi4_bready_o     (axi4_bready),
    .axi4_arid_o       (axi4_arid),
    .axi4_araddr_o     (axi4_araddr),
    .axi4_arlen_o      (axi4_arlen),
    .axi4_arsize_o     (axi4_arsize),
    .axi4_arburst_o    (axi4_arburst),
    .axi4_arlock_o     (axi4_arlock),
    .axi4_arcache_o    (axi4_arcache),
    .axi4_arprot_o     (axi4_arprot),
    .axi4_arqos_o      (axi4_arqos),
    .axi4_arvalid_o    (axi4_arvalid),
    .axi4_arready_i    (axi4_arready),
    .axi4_rid_i        (axi4_rid),
    .axi4_rdata_i      (axi4_rdata),
    .axi4_rresp_i      (axi4_rresp),
    .axi4_rlast_i      (axi4_rlast),
    .axi4_rvalid_i     (axi4_rvalid),
    .axi4_rready_o     (axi4_rready),
    .axi4_jsp_awid_i   (4'h0),
    .axi4_jsp_awaddr_i (32'h0),
    .axi4_jsp_awlen_i  (8'h0),
    .axi4_jsp_awsize_i (3'h0),
    .axi4_jsp_awburst_i(2'h0),
    .axi4_jsp_awlock_i (1'b0),
    .axi4_jsp_awcache_i(4'h0),
    .axi4_jsp_awprot_i (3'h0),
    .axi4_jsp_awqos_i  (4'h0),
    .axi4_jsp_awvalid_i(1'b0),
    .axi4_jsp_awready_o(),
    .axi4_jsp_wdata_i  (32'h0),
    .axi4_jsp_wstrb_i  (4'h0),
    .axi4_jsp_wlast_i  (1'b0),
    .axi4_jsp_wvalid_i (1'b0),
    .axi4_jsp_wready_o (),
    .axi4_jsp_bid_o    (),
    .axi4_jsp_bresp_o  (),
    .axi4_jsp_bvalid_o (),
    .axi4_jsp_bready_i (1'b0),
    .axi4_jsp_arid_i   (4'h0),
    .axi4_jsp_araddr_i (32'h0),
    .axi4_jsp_arlen_i  (8'h0),
    .axi4_jsp_arsize_i (3'h0),
    .axi4_jsp_arburst_i(2'h0),
    .axi4_jsp_arlock_i (1'b0),
    .axi4_jsp_arcache_i(4'h0),
    .axi4_jsp_arprot_i (3'h0),
    .axi4_jsp_arqos_i  (4'h0),
    .axi4_jsp_arvalid_i(1'b0),
    .axi4_jsp_arready_o(),
    .axi4_jsp_rid_o    (),
    .axi4_jsp_rdata_o  (),
    .axi4_jsp_rresp_o  (),
    .axi4_jsp_rlast_o  (),
    .axi4_jsp_rvalid_o (),
    .axi4_jsp_rready_i (1'b0),
    .int_o             ()
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_axi4 u_ram (
    .axi4_aclk_i   (sys_clock),
    .axi4_aresetn_i(~sys_reset),
    .axi4_awid_i   (axi4_awid),
    .axi4_awaddr_i (axi4_awaddr),
    .axi4_awlen_i  (axi4_awlen),
    .axi4_awsize_i (axi4_awsize),
    .axi4_awburst_i(axi4_awburst),
    .axi4_awlock_i (axi4_awlock),
    .axi4_awcache_i(axi4_awcache),
    .axi4_awprot_i (axi4_awprot),
    .axi4_awqos_i  (axi4_awqos),
    .axi4_awvalid_i(axi4_awvalid),
    .axi4_awready_o(axi4_awready),
    .axi4_wdata_i  (axi4_wdata),
    .axi4_wstrb_i  (axi4_wstrb),
    .axi4_wlast_i  (axi4_wlast),
    .axi4_wvalid_i (axi4_wvalid),
    .axi4_wready_o (axi4_wready),
    .axi4_bid_o    (axi4_bid),
    .axi4_bresp_o  (axi4_bresp),
    .axi4_bvalid_o (axi4_bvalid),
    .axi4_bready_i (axi4_bready),
    .axi4_arid_i   (axi4_arid),
    .axi4_araddr_i (axi4_araddr),
    .axi4_arlen_i  (axi4_arlen),
    .axi4_arsize_i (axi4_arsize),
    .axi4_arburst_i(axi4_arburst),
    .axi4_arlock_i (axi4_arlock),
    .axi4_arcache_i(axi4_arcache),
    .axi4_arprot_i (axi4_arprot),
    .axi4_arqos_i  (axi4_arqos),
    .axi4_arvalid_i(axi4_arvalid),
    .axi4_arready_o(axi4_arready),
    .axi4_rid_o    (axi4_rid),
    .axi4_rdata_o  (axi4_rdata),
    .axi4_rresp_o  (axi4_rresp),
    .axi4_rlast_o  (axi4_rlast),
    .axi4_rvalid_o (axi4_rvalid),
    .axi4_rready_i (axi4_rready)
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
