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

// Exercise the AHB4 memory path through the processor JTAG interface.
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
  wire                                                                dbg_hsel;
  wire                                                                dbg_hwrite;
  wire                                                                dbg_hmastlock;
  wire                                                                dbg_hready;
  wire                                                                dbg_hresp;
  wire  [ 31:0]                                                       dbg_haddr;
  wire  [ 31:0]                                                       dbg_hwdata;
  wire  [ 31:0]                                                       dbg_hrdata;
  wire  [  2:0]                                                       dbg_hsize;
  wire  [  2:0]                                                       dbg_hburst;
  wire  [  3:0]                                                       dbg_hprot;
  wire  [  1:0]                                                       dbg_htrans;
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
  peripheral_dbg_pu_riscv_top_ahb4 #(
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
    .hclk          (sys_clock),
    .hreset_n      (~sys_reset),
    .dbg_hsel      (dbg_hsel),
    .dbg_haddr     (dbg_haddr),
    .dbg_hwdata    (dbg_hwdata),
    .dbg_hrdata    (dbg_hrdata),
    .dbg_hwrite    (dbg_hwrite),
    .dbg_hsize     (dbg_hsize),
    .dbg_hburst    (dbg_hburst),
    .dbg_hprot     (dbg_hprot),
    .dbg_htrans    (dbg_htrans),
    .dbg_hmastlock (dbg_hmastlock),
    .dbg_hready    (dbg_hready),
    .dbg_hresp     (dbg_hresp),
    .preset_n      (~sys_reset),
    .pclk          (sys_clock),
    .jsp_psel      (1'b0),
    .jsp_penable   (1'b0),
    .jsp_pwrite    (1'b0),
    .jsp_paddr     (3'h0),
    .jsp_pwdata    (8'h0),
    .jsp_prdata    (),
    .jsp_pready    (),
    .jsp_pslverr   (),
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
  peripheral_dbg_ram_b3_ahb4 u_ram (
    .ahb4_clk_i      (sys_clock),
    .ahb4_rstn_i     (~sys_reset),
    .ahb4_hsel_i     (dbg_hsel),
    .ahb4_haddr_i    (dbg_haddr),
    .ahb4_hwdata_i   (dbg_hwdata),
    .ahb4_hrdata_o   (dbg_hrdata),
    .ahb4_hwrite_i   (dbg_hwrite),
    .ahb4_hsize_i    (dbg_hsize),
    .ahb4_hburst_i   (dbg_hburst),
    .ahb4_hprot_i    (dbg_hprot),
    .ahb4_htrans_i   (dbg_htrans),
    .ahb4_hmastlock_i(dbg_hmastlock),
    .ahb4_hready_o   (dbg_hready),
    .ahb4_hresp_o    (dbg_hresp)
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
