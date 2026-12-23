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

// Exercise the AXI4 memory path through the processor JTAG interface.
module peripheral_uvm_testbench;
  // Processor grid dimensions and interface widths.
  localparam X = 1;
  localparam Y = 1;
  localparam Z = 1;
  localparam CORES_PER_TILE = 1;
  localparam ADDR_WIDTH = 32;
  localparam DATA_WIDTH = 32;
  localparam CPU_ADDR_WIDTH = 32;
  localparam CPU_DATA_WIDTH = 32;
  localparam DATAREG_LEN = 64;

  // Clock shared by the test and the design.
  bit sys_clock;

  // Expose the clock and test pins through the shared interface.
  peripheral_design_if u_vif (sys_clock);

  // Reset driven through the shared interface.
  wire                                                                sys_reset = u_vif.sys_reset;
  // TAP pins, scan control and debug data path.
  wire                                                                jtag_tap_tdo;
  wire                                                                jtag_tap_shift_dr;
  wire                                                                jtag_tap_pause_dr;
  wire                                                                jtag_tap_update_dr;
  wire                                                                jtag_tap_capture_dr;
  wire                                                                dbg_if_tdo;
  wire                                                                dbg_if_select;
  // Memory bus signals between the debug unit and the test RAM.
  wire  [  3:0]                                                       dbg_awid;
  wire  [  3:0]                                                       dbg_awcache;
  wire  [  3:0]                                                       dbg_awqos;
  wire  [  3:0]                                                       dbg_wstrb;
  wire  [  3:0]                                                       dbg_bid;
  wire  [  3:0]                                                       dbg_arid;
  wire  [  3:0]                                                       dbg_arcache;
  wire  [  3:0]                                                       dbg_arqos;
  wire  [  3:0]                                                       dbg_rid;
  wire  [ 31:0]                                                       dbg_awaddr;
  wire  [ 31:0]                                                       dbg_wdata;
  wire  [ 31:0]                                                       dbg_araddr;
  wire  [ 31:0]                                                       dbg_rdata;
  wire  [  7:0]                                                       dbg_awlen;
  wire  [  7:0]                                                       dbg_arlen;
  wire  [  2:0]                                                       dbg_awsize;
  wire  [  2:0]                                                       dbg_awprot;
  wire  [  2:0]                                                       dbg_arsize;
  wire  [  2:0]                                                       dbg_arprot;
  wire  [  1:0]                                                       dbg_awburst;
  wire  [  1:0]                                                       dbg_bresp;
  wire  [  1:0]                                                       dbg_arburst;
  wire  [  1:0]                                                       dbg_rresp;
  wire                                                                dbg_awlock;
  wire                                                                dbg_awvalid;
  wire                                                                dbg_awready;
  wire                                                                dbg_wlast;
  wire                                                                dbg_wvalid;
  wire                                                                dbg_wready;
  wire                                                                dbg_bvalid;
  wire                                                                dbg_bready;
  wire                                                                dbg_arlock;
  wire                                                                dbg_arvalid;
  wire                                                                dbg_arready;
  wire                                                                dbg_rlast;
  wire                                                                dbg_rvalid;
  wire                                                                dbg_rready;
  // Processor debug connections and response signals.
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_ADDR_WIDTH-1:0] cpu_addr_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_i;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_bp_i;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_stall_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_stb_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_we_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_ack_i;
  assign cpu_data_i = '0;
  assign cpu_bp_i   = '0;
  assign cpu_ack_i  = '1;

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
  peripheral_dbg_pu_riscv_top_axi4 #(
    .X             (X),
    .Y             (Y),
    .Z             (Z),
    .CORES_PER_TILE(CORES_PER_TILE),
    .ADDR_WIDTH    (ADDR_WIDTH),
    .DATA_WIDTH    (DATA_WIDTH),
    .CPU_ADDR_WIDTH(CPU_ADDR_WIDTH),
    .CPU_DATA_WIDTH(CPU_DATA_WIDTH),
    .DATAREG_LEN   (DATAREG_LEN)
  ) u_dut (
    .tck_i         (u_vif.tck_pad_i),
    .tdi_i         (jtag_tap_tdo),
    .tdo_o         (dbg_if_tdo),
    .tlr_i         (sys_reset),
    .shift_dr_i    (jtag_tap_shift_dr),
    .pause_dr_i    (jtag_tap_pause_dr),
    .update_dr_i   (jtag_tap_update_dr),
    .capture_dr_i  (jtag_tap_capture_dr),
    .debug_select_i(dbg_if_select),
    .aclk          (sys_clock),
    .areset_n      (~sys_reset),
    .dbg_awid      (dbg_awid),
    .dbg_awaddr    (dbg_awaddr),
    .dbg_awlen     (dbg_awlen),
    .dbg_awsize    (dbg_awsize),
    .dbg_awburst   (dbg_awburst),
    .dbg_awlock    (dbg_awlock),
    .dbg_awcache   (dbg_awcache),
    .dbg_awprot    (dbg_awprot),
    .dbg_awqos     (dbg_awqos),
    .dbg_awvalid   (dbg_awvalid),
    .dbg_awready   (dbg_awready),
    .dbg_wdata     (dbg_wdata),
    .dbg_wstrb     (dbg_wstrb),
    .dbg_wlast     (dbg_wlast),
    .dbg_wvalid    (dbg_wvalid),
    .dbg_wready    (dbg_wready),
    .dbg_bid       (dbg_bid),
    .dbg_bresp     (dbg_bresp),
    .dbg_bvalid    (dbg_bvalid),
    .dbg_bready    (dbg_bready),
    .dbg_arid      (dbg_arid),
    .dbg_araddr    (dbg_araddr),
    .dbg_arlen     (dbg_arlen),
    .dbg_arsize    (dbg_arsize),
    .dbg_arburst   (dbg_arburst),
    .dbg_arlock    (dbg_arlock),
    .dbg_arcache   (dbg_arcache),
    .dbg_arprot    (dbg_arprot),
    .dbg_arqos     (dbg_arqos),
    .dbg_arvalid   (dbg_arvalid),
    .dbg_arready   (dbg_arready),
    .dbg_rid       (dbg_rid),
    .dbg_rdata     (dbg_rdata),
    .dbg_rresp     (dbg_rresp),
    .dbg_rlast     (dbg_rlast),
    .dbg_rvalid    (dbg_rvalid),
    .dbg_rready    (dbg_rready),
    .jsp_aclk      (sys_clock),
    .jsp_areset_n  (~sys_reset),
    .jsp_awid      (4'h0),
    .jsp_awaddr    (3'h0),
    .jsp_awvalid   (1'b0),
    .jsp_awready   (),
    .jsp_wdata     (8'h0),
    .jsp_wstrb     (1'b0),
    .jsp_wlast     (1'b0),
    .jsp_wvalid    (1'b0),
    .jsp_wready    (),
    .jsp_bid       (),
    .jsp_bresp     (),
    .jsp_bvalid    (),
    .jsp_bready    (1'b0),
    .jsp_arid      (4'h0),
    .jsp_araddr    (3'h0),
    .jsp_arvalid   (1'b0),
    .jsp_arready   (),
    .jsp_rid       (),
    .jsp_rdata     (),
    .jsp_rresp     (),
    .jsp_rlast     (),
    .jsp_rvalid    (),
    .jsp_rready    (1'b0),
    .int_o         (),
    .cpu_clk_i     (sys_clock),
    .cpu_rstn_i    (~sys_reset),
    .cpu_addr_o    (cpu_addr_o),
    .cpu_data_i    (cpu_data_i),
    .cpu_data_o    (cpu_data_o),
    .cpu_bp_i      (cpu_bp_i),
    .cpu_stall_o   (cpu_stall_o),
    .cpu_stb_o     (cpu_stb_o),
    .cpu_we_o      (cpu_we_o),
    .cpu_ack_i     (cpu_ack_i)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_axi4 u_ram (
    .axi4_aclk_i   (sys_clock),
    .axi4_aresetn_i(~sys_reset),
    .axi4_awid_i   (dbg_awid),
    .axi4_awaddr_i (dbg_awaddr),
    .axi4_awlen_i  (dbg_awlen),
    .axi4_awsize_i (dbg_awsize),
    .axi4_awburst_i(dbg_awburst),
    .axi4_awlock_i (dbg_awlock),
    .axi4_awcache_i(dbg_awcache),
    .axi4_awprot_i (dbg_awprot),
    .axi4_awqos_i  (dbg_awqos),
    .axi4_awvalid_i(dbg_awvalid),
    .axi4_awready_o(dbg_awready),
    .axi4_wdata_i  (dbg_wdata),
    .axi4_wstrb_i  (dbg_wstrb),
    .axi4_wlast_i  (dbg_wlast),
    .axi4_wvalid_i (dbg_wvalid),
    .axi4_wready_o (dbg_wready),
    .axi4_bid_o    (dbg_bid),
    .axi4_bresp_o  (dbg_bresp),
    .axi4_bvalid_o (dbg_bvalid),
    .axi4_bready_i (dbg_bready),
    .axi4_arid_i   (dbg_arid),
    .axi4_araddr_i (dbg_araddr),
    .axi4_arlen_i  (dbg_arlen),
    .axi4_arsize_i (dbg_arsize),
    .axi4_arburst_i(dbg_arburst),
    .axi4_arlock_i (dbg_arlock),
    .axi4_arcache_i(dbg_arcache),
    .axi4_arprot_i (dbg_arprot),
    .axi4_arqos_i  (dbg_arqos),
    .axi4_arvalid_i(dbg_arvalid),
    .axi4_arready_o(dbg_arready),
    .axi4_rid_o    (dbg_rid),
    .axi4_rdata_o  (dbg_rdata),
    .axi4_rresp_o  (dbg_rresp),
    .axi4_rlast_o  (dbg_rlast),
    .axi4_rvalid_o (dbg_rvalid),
    .axi4_rready_i (dbg_rready)
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
