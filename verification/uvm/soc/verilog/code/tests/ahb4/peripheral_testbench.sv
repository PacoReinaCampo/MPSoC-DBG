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

// Exercise the AHB4 memory path through the debug interconnect.
module peripheral_uvm_testbench;
  // Clock shared by the test and the design.
  bit clk;

  // Expose the clock and test pins through the shared interface.
  peripheral_design_if u_vif (clk);
  // Reset driven through the shared interface.
  wire            rst = u_vif.rst;
  // Memory access debug packets.
  wire dii_flit_t mam_in = u_vif.mam_in;
  // Memory access response from the device.
  dii_flit_t      mam_out;
  // Memory access channel backpressure.
  wire            mam_in_ready;
  wire            mam_out_ready = u_vif.mam_out_ready;
  assign u_vif.mam_out      = mam_out;
  assign u_vif.mam_in_ready = mam_in_ready;

  // UART debug packets.
  wire dii_flit_t uart_in = u_vif.uart_in;
  // UART response from the device.
  dii_flit_t      uart_out;
  // UART channel backpressure.
  wire            uart_in_ready;
  wire            uart_out_ready = u_vif.uart_out_ready;
  assign u_vif.uart_out      = uart_out;
  assign u_vif.uart_in_ready = uart_in_ready;

  // Memory access channel between the debug module and its adapter.
  logic        mam_hsel;
  logic        mam_hwrite;
  logic        mam_hmastlock;
  logic        mam_hready;
  logic        mam_hresp;
  logic [31:0] mam_haddr;
  logic [31:0] mam_hwdata;
  logic [31:0] mam_hrdata;
  logic [ 2:0] mam_hsize;
  logic [ 2:0] mam_hburst;
  logic [ 3:0] mam_hprot;
  logic [ 1:0] mam_htrans;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic        out_hsel;
  logic        out_hwrite;
  logic        out_hmastlock;
  logic        out_hready;
  logic        out_hresp;
  logic [31:0] out_haddr;
  logic [31:0] out_hwdata;
  logic [31:0] out_hrdata;
  logic [ 2:0] out_hsize;
  logic [ 2:0] out_hburst;
  logic [ 3:0] out_hprot;
  logic [ 1:0] out_htrans;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_ahb4 #(
    .XLEN      (32),
    .PLEN      (32),
    .REGIONS   (1),
    .BASE_ADDR0(0),
    .MEM_SIZE0 (1024)
  ) u_mam (
    .clk_i           (clk),
    .rst_i           (rst),
    .debug_in        (mam_in),
    .debug_out       (mam_out),
    .debug_in_ready  (mam_in_ready),
    .debug_out_ready (mam_out_ready),
    .id              (16'h0001),
    .ahb4_hsel_o     (mam_hsel),
    .ahb4_haddr_o    (mam_haddr),
    .ahb4_hwdata_o   (mam_hwdata),
    .ahb4_hrdata_i   (mam_hrdata),
    .ahb4_hwrite_o   (mam_hwrite),
    .ahb4_hsize_o    (mam_hsize),
    .ahb4_hburst_o   (mam_hburst),
    .ahb4_hprot_o    (mam_hprot),
    .ahb4_htrans_o   (mam_htrans),
    .ahb4_hmastlock_o(mam_hmastlock),
    .ahb4_hready_i   (mam_hready),
    .ahb4_hresp_i    (mam_hresp)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_ahb4 #(
    .PLEN     (32),
    .XLEN     (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .ahb4_in_clk_i       (clk),
    .ahb4_in_rst_i       (rst),
    .ahb4_in_hsel_i      (1'b0),
    .ahb4_in_haddr_i     (32'h0),
    .ahb4_in_hwdata_i    (32'h0),
    .ahb4_in_hrdata_o    (),
    .ahb4_in_hwrite_i    (1'b0),
    .ahb4_in_hsize_i     (3'h0),
    .ahb4_in_hburst_i    (3'h0),
    .ahb4_in_hprot_i     (4'h0),
    .ahb4_in_htrans_i    (2'h0),
    .ahb4_in_hmastlock_i (1'b0),
    .ahb4_in_hready_o    (),
    .ahb4_in_hresp_o     (),
    .ahb4_out_clk_i      (out_clk),
    .ahb4_out_rst_i      (out_rst),
    .ahb4_out_hsel_i     (out_hsel),
    .ahb4_out_haddr_i    (out_haddr),
    .ahb4_out_hwdata_i   (out_hwdata),
    .ahb4_out_hrdata_o   (out_hrdata),
    .ahb4_out_hwrite_i   (out_hwrite),
    .ahb4_out_hsize_i    (out_hsize),
    .ahb4_out_hburst_i   (out_hburst),
    .ahb4_out_hprot_i    (out_hprot),
    .ahb4_out_htrans_i   (out_htrans),
    .ahb4_out_hmastlock_i(out_hmastlock),
    .ahb4_out_hready_o   (out_hready),
    .ahb4_out_hresp_o    (out_hresp),
    .ahb4_mam_hsel_o     (mam_hsel),
    .ahb4_mam_haddr_o    (mam_haddr),
    .ahb4_mam_hwdata_o   (mam_hwdata),
    .ahb4_mam_hrdata_i   (mam_hrdata),
    .ahb4_mam_hwrite_o   (mam_hwrite),
    .ahb4_mam_hsize_o    (mam_hsize),
    .ahb4_mam_hburst_o   (mam_hburst),
    .ahb4_mam_hprot_o    (mam_hprot),
    .ahb4_mam_htrans_o   (mam_htrans),
    .ahb4_mam_hmastlock_o(mam_hmastlock),
    .ahb4_mam_hready_i   (mam_hready),
    .ahb4_mam_hresp_i    (mam_hresp)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_ahb4 u_ram (
    .ahb4_clk_i      (out_clk),
    .ahb4_rstn_i     (~out_rst),
    .ahb4_hsel_i     (out_hsel),
    .ahb4_haddr_i    (out_haddr),
    .ahb4_hwdata_i   (out_hwdata),
    .ahb4_hrdata_o   (out_hrdata),
    .ahb4_hwrite_i   (out_hwrite),
    .ahb4_hsize_i    (out_hsize),
    .ahb4_hburst_i   (out_hburst),
    .ahb4_hprot_i    (out_hprot),
    .ahb4_htrans_i   (out_htrans),
    .ahb4_hmastlock_i(out_hmastlock),
    .ahb4_hready_o   (out_hready),
    .ahb4_hresp_o    (out_hresp)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_ahb4 #(
    .XLEN(32)
  ) u_uart (
    .clk             (clk),
    .rst             (rst),
    .debug_in        (uart_in),
    .debug_out       (uart_out),
    .debug_in_ready  (uart_in_ready),
    .debug_out_ready (uart_out_ready),
    .id              (16'h0002),
    .irq             (),
    .ahb4_hsel_i     (1'b0),
    .ahb4_haddr_i    (16'h0),
    .ahb4_hwdata_i   (32'h0),
    .ahb4_hrdata_o   (),
    .ahb4_hwrite_i   (1'b0),
    .ahb4_hsize_i    (3'h0),
    .ahb4_hburst_i   (3'h0),
    .ahb4_hprot_i    (4'h0),
    .ahb4_htrans_i   (2'h0),
    .ahb4_hmastlock_i(1'b0),
    .ahb4_hready_i   (1'b1),
    .ahb4_hready_o   (),
    .ahb4_hresp_o    ()
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
