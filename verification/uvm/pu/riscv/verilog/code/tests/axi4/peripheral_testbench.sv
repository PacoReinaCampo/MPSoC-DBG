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
//              PU-RISCV                                                      //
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

module peripheral_uvm_testbench;
  localparam X = 1, Y = 1, Z = 1, CORES_PER_TILE = 1;
  localparam ADDR_WIDTH = 32, DATA_WIDTH = 32, CPU_ADDR_WIDTH = 32, CPU_DATA_WIDTH = 32, DATAREG_LEN = 64;

  bit sys_clock;
  always #10 sys_clock = ~sys_clock;

  peripheral_design_if vif (sys_clock);

  wire sys_reset = vif.sys_reset;
  wire jtag_tap_tdo, jtag_tap_shift_dr, jtag_tap_pause_dr, jtag_tap_update_dr, jtag_tap_capture_dr;
  wire dbg_if_tdo, dbg_if_select;
  wire [ 3:0] dbg_AWID, dbg_AWCACHE, dbg_AWQOS, dbg_WSTRB, dbg_BID;
  wire [ 3:0] dbg_ARID, dbg_ARCACHE, dbg_ARQOS, dbg_RID;
  wire [31:0] dbg_AWADDR, dbg_WDATA, dbg_ARADDR, dbg_RDATA;
  wire [ 7:0] dbg_AWLEN, dbg_ARLEN;
  wire [ 2:0] dbg_AWSIZE, dbg_AWPROT, dbg_ARSIZE, dbg_ARPROT;
  wire [ 1:0] dbg_AWBURST, dbg_BRESP, dbg_ARBURST, dbg_RRESP;
  wire        dbg_AWLOCK, dbg_AWVALID, dbg_AWREADY, dbg_WLAST, dbg_WVALID, dbg_WREADY;
  wire        dbg_BVALID, dbg_BREADY, dbg_ARLOCK, dbg_ARVALID, dbg_ARREADY;
  wire        dbg_RLAST, dbg_RVALID, dbg_RREADY;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_ADDR_WIDTH-1:0] cpu_addr_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_i;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_bp_i, cpu_stall_o, cpu_stb_o, cpu_we_o, cpu_ack_i;
  assign cpu_data_i = '0; assign cpu_bp_i = '0; assign cpu_ack_i = '1;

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

  peripheral_dbg_pu_riscv_top_axi4 #(
    .X(X), .Y(Y), .Z(Z), .CORES_PER_TILE(CORES_PER_TILE),
    .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH),
    .CPU_ADDR_WIDTH(CPU_ADDR_WIDTH), .CPU_DATA_WIDTH(CPU_DATA_WIDTH),
    .DATAREG_LEN(DATAREG_LEN)
  ) u_dut (
    .tck_i(vif.tck_pad_i), .tdi_i(jtag_tap_tdo), .tdo_o(dbg_if_tdo),
    .tlr_i(sys_reset), .shift_dr_i(jtag_tap_shift_dr), .pause_dr_i(jtag_tap_pause_dr),
    .update_dr_i(jtag_tap_update_dr), .capture_dr_i(jtag_tap_capture_dr),
    .debug_select_i(dbg_if_select),
    .ACLK       (sys_clock),
    .ARESETn    (~sys_reset),
    .dbg_AWID   (dbg_AWID),
    .dbg_AWADDR (dbg_AWADDR),
    .dbg_AWLEN  (dbg_AWLEN),
    .dbg_AWSIZE (dbg_AWSIZE),
    .dbg_AWBURST(dbg_AWBURST),
    .dbg_AWLOCK (dbg_AWLOCK),
    .dbg_AWCACHE(dbg_AWCACHE),
    .dbg_AWPROT (dbg_AWPROT),
    .dbg_AWQOS  (dbg_AWQOS),
    .dbg_AWVALID(dbg_AWVALID),
    .dbg_AWREADY(dbg_AWREADY),
    .dbg_WDATA  (dbg_WDATA),
    .dbg_WSTRB  (dbg_WSTRB),
    .dbg_WLAST  (dbg_WLAST),
    .dbg_WVALID (dbg_WVALID),
    .dbg_WREADY (dbg_WREADY),
    .dbg_BID    (dbg_BID),
    .dbg_BRESP  (dbg_BRESP),
    .dbg_BVALID (dbg_BVALID),
    .dbg_BREADY (dbg_BREADY),
    .dbg_ARID   (dbg_ARID),
    .dbg_ARADDR (dbg_ARADDR),
    .dbg_ARLEN  (dbg_ARLEN),
    .dbg_ARSIZE (dbg_ARSIZE),
    .dbg_ARBURST(dbg_ARBURST),
    .dbg_ARLOCK (dbg_ARLOCK),
    .dbg_ARCACHE(dbg_ARCACHE),
    .dbg_ARPROT (dbg_ARPROT),
    .dbg_ARQOS  (dbg_ARQOS),
    .dbg_ARVALID(dbg_ARVALID),
    .dbg_ARREADY(dbg_ARREADY),
    .dbg_RID    (dbg_RID),
    .dbg_RDATA  (dbg_RDATA),
    .dbg_RRESP  (dbg_RRESP),
    .dbg_RLAST  (dbg_RLAST),
    .dbg_RVALID (dbg_RVALID),
    .dbg_RREADY (dbg_RREADY),
    .jsp_ACLK   (sys_clock),
    .jsp_ARESETn(~sys_reset),
    .jsp_AWID   (4'h0),
    .jsp_AWADDR (3'h0),
    .jsp_AWVALID(1'b0),
    .jsp_AWREADY(),
    .jsp_WDATA  (8'h0),
    .jsp_WSTRB  (1'b0),
    .jsp_WLAST  (1'b0),
    .jsp_WVALID (1'b0),
    .jsp_WREADY (),
    .jsp_BID    (),
    .jsp_BRESP  (),
    .jsp_BVALID (),
    .jsp_BREADY (1'b0),
    .jsp_ARID   (4'h0),
    .jsp_ARADDR (3'h0),
    .jsp_ARVALID(1'b0),
    .jsp_ARREADY(),
    .jsp_RID    (),
    .jsp_RDATA  (),
    .jsp_RRESP  (),
    .jsp_RLAST  (),
    .jsp_RVALID (),
    .jsp_RREADY (1'b0),
    .int_o      (),
    .cpu_clk_i(sys_clock), .cpu_rstn_i(~sys_reset),
    .cpu_addr_o(cpu_addr_o), .cpu_data_i(cpu_data_i), .cpu_data_o(cpu_data_o),
    .cpu_bp_i(cpu_bp_i), .cpu_stall_o(cpu_stall_o), .cpu_stb_o(cpu_stb_o),
    .cpu_we_o(cpu_we_o), .cpu_ack_i(cpu_ack_i)
  );

  peripheral_dbg_ram_b3_axi4 ram (
    .axi4_aclk_i   (sys_clock),
    .axi4_aresetn_i(~sys_reset),
    .axi4_awid_i   (dbg_AWID),
    .axi4_awaddr_i (dbg_AWADDR),
    .axi4_awlen_i  (dbg_AWLEN),
    .axi4_awsize_i (dbg_AWSIZE),
    .axi4_awburst_i(dbg_AWBURST),
    .axi4_awlock_i (dbg_AWLOCK),
    .axi4_awcache_i(dbg_AWCACHE),
    .axi4_awprot_i (dbg_AWPROT),
    .axi4_awqos_i  (dbg_AWQOS),
    .axi4_awvalid_i(dbg_AWVALID),
    .axi4_awready_o(dbg_AWREADY),
    .axi4_wdata_i  (dbg_WDATA),
    .axi4_wstrb_i  (dbg_WSTRB),
    .axi4_wlast_i  (dbg_WLAST),
    .axi4_wvalid_i (dbg_WVALID),
    .axi4_wready_o (dbg_WREADY),
    .axi4_bid_o    (dbg_BID),
    .axi4_bresp_o  (dbg_BRESP),
    .axi4_bvalid_o (dbg_BVALID),
    .axi4_bready_i (dbg_BREADY),
    .axi4_arid_i   (dbg_ARID),
    .axi4_araddr_i (dbg_ARADDR),
    .axi4_arlen_i  (dbg_ARLEN),
    .axi4_arsize_i (dbg_ARSIZE),
    .axi4_arburst_i(dbg_ARBURST),
    .axi4_arlock_i (dbg_ARLOCK),
    .axi4_arcache_i(dbg_ARCACHE),
    .axi4_arprot_i (dbg_ARPROT),
    .axi4_arqos_i  (dbg_ARQOS),
    .axi4_arvalid_i(dbg_ARVALID),
    .axi4_arready_o(dbg_ARREADY),
    .axi4_rid_o    (dbg_RID),
    .axi4_rdata_o  (dbg_RDATA),
    .axi4_rresp_o  (dbg_RRESP),
    .axi4_rlast_o  (dbg_RLAST),
    .axi4_rvalid_o (dbg_RVALID),
    .axi4_rready_i (dbg_RREADY)
  );

  initial begin
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", vif);
    run_test("peripheral_uvm_test");
  end
endmodule
