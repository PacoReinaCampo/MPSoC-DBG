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
//              AMBA4 APB4 Bus Interface                                      //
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

// Exercise the APB4 memory path through the debug interconnect.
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
  logic        mam_psel;
  logic        mam_penable;
  logic        mam_pwrite;
  logic        mam_pready;
  logic        mam_pslverr;
  logic [31:0] mam_paddr;
  logic [31:0] mam_pwdata;
  logic [31:0] mam_prdata;
  logic [ 3:0] mam_pstrb;
  logic [ 2:0] mam_pprot;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic        out_psel;
  logic        out_penable;
  logic        out_pwrite;
  logic        out_pready;
  logic        out_pslverr;
  logic [31:0] out_paddr;
  logic [31:0] out_pwdata;
  logic [31:0] out_prdata;
  logic [ 3:0] out_pstrb;
  logic [ 2:0] out_pprot;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_apb4 #(
    .XLEN      (32),
    .PLEN      (32),
    .REGIONS   (1),
    .BASE_ADDR0(0),
    .MEM_SIZE0 (1024)
  ) u_mam (
    .clk_i          (clk),
    .rst_i          (rst),
    .debug_in       (mam_in),
    .debug_out      (mam_out),
    .debug_in_ready (mam_in_ready),
    .debug_out_ready(mam_out_ready),
    .id             (16'h0001),
    .apb4_psel_o    (mam_psel),
    .apb4_penable_o (mam_penable),
    .apb4_paddr_o   (mam_paddr),
    .apb4_pwrite_o  (mam_pwrite),
    .apb4_pwdata_o  (mam_pwdata),
    .apb4_pstrb_o   (mam_pstrb),
    .apb4_pprot_o   (mam_pprot),
    .apb4_prdata_i  (mam_prdata),
    .apb4_pready_i  (mam_pready),
    .apb4_pslverr_i (mam_pslverr)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_apb4 #(
    .PLEN     (32),
    .XLEN     (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .apb4_in_clk_i     (clk),
    .apb4_in_rst_i     (rst),
    .apb4_in_psel_i    (1'b0),
    .apb4_in_penable_i (1'b0),
    .apb4_in_paddr_i   (32'h0),
    .apb4_in_pwrite_i  (1'b0),
    .apb4_in_pwdata_i  (32'h0),
    .apb4_in_pstrb_i   (4'h0),
    .apb4_in_pprot_i   (3'h0),
    .apb4_in_prdata_o  (),
    .apb4_in_pready_o  (),
    .apb4_in_pslverr_o (),
    .apb4_out_clk_i    (out_clk),
    .apb4_out_rst_i    (out_rst),
    .apb4_out_psel_i   (out_psel),
    .apb4_out_penable_i(out_penable),
    .apb4_out_paddr_i  (out_paddr),
    .apb4_out_pwrite_i (out_pwrite),
    .apb4_out_pwdata_i (out_pwdata),
    .apb4_out_pstrb_i  (out_pstrb),
    .apb4_out_pprot_i  (out_pprot),
    .apb4_out_prdata_o (out_prdata),
    .apb4_out_pready_o (out_pready),
    .apb4_out_pslverr_o(out_pslverr),
    .apb4_mam_psel_o   (mam_psel),
    .apb4_mam_penable_o(mam_penable),
    .apb4_mam_paddr_o  (mam_paddr),
    .apb4_mam_pwrite_o (mam_pwrite),
    .apb4_mam_pwdata_o (mam_pwdata),
    .apb4_mam_pstrb_o  (mam_pstrb),
    .apb4_mam_pprot_o  (mam_pprot),
    .apb4_mam_prdata_i (mam_prdata),
    .apb4_mam_pready_i (mam_pready),
    .apb4_mam_pslverr_i(mam_pslverr)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_apb4 u_ram (
    .apb4_pclk_i   (out_clk),
    .apb4_presetn_i(~out_rst),
    .apb4_psel_i   (out_psel),
    .apb4_penable_i(out_penable),
    .apb4_paddr_i  (out_paddr),
    .apb4_pwrite_i (out_pwrite),
    .apb4_pwdata_i (out_pwdata),
    .apb4_pstrb_i  (out_pstrb),
    .apb4_pprot_i  (out_pprot),
    .apb4_prdata_o (out_prdata),
    .apb4_pready_o (out_pready),
    .apb4_pslverr_o(out_pslverr)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_apb4 #(
    .DW(32)
  ) u_uart (
    .clk            (clk),
    .rst            (rst),
    .debug_in       (uart_in),
    .debug_out      (uart_out),
    .debug_in_ready (uart_in_ready),
    .debug_out_ready(uart_out_ready),
    .id             (16'h0002),
    .irq            (),
    .apb4_psel_i    (1'b0),
    .apb4_penable_i (1'b0),
    .apb4_paddr_i   (3'h0),
    .apb4_pwrite_i  (1'b0),
    .apb4_pwdata_i  (32'h0),
    .apb4_pstrb_i   (4'h0),
    .apb4_pprot_i   (3'h0),
    .apb4_prdata_o  (),
    .apb4_pready_o  (),
    .apb4_pslverr_o ()
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
