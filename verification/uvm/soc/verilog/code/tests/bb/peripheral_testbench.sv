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

// Exercise the BB memory path through the debug interconnect.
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

  // Debug memory address and data.
  logic [31:0] mam_addr;
  logic [31:0] mam_din;
  logic [31:0] mam_dout;
  // Downstream memory address and data.
  logic [31:0] out_addr;
  logic [31:0] out_din;
  logic [31:0] out_dout;
  // Memory access channel between the debug module and its adapter.
  logic        mam_en;
  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic        out_en;
  // Byte write enables for debug access.
  logic [ 3:0] mam_we;
  // Byte write enables at the memory.
  logic [ 3:0] out_we;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_bb #(
    .DATA_WIDTH(32),
    .ADDR_WIDTH(32),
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
    .addr_o         (mam_addr),
    .din_o          (mam_din),
    .en_o           (mam_en),
    .we_o           (mam_we),
    .dout_i         (mam_dout)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_bb #(
    .AW       (32),
    .DW       (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .bb_in_clk_i  (clk),
    .bb_in_rst_i  (rst),
    .bb_in_addr_i (32'h0),
    .bb_in_din_i  (32'h0),
    .bb_in_en_i   (1'b0),
    .bb_in_we_i   (4'h0),
    .bb_in_dout_o (),
    .bb_out_clk_i (out_clk),
    .bb_out_rst_i (out_rst),
    .bb_out_addr_i(out_addr),
    .bb_out_din_i (out_din),
    .bb_out_en_i  (out_en),
    .bb_out_we_i  (out_we),
    .bb_out_dout_o(out_dout),
    .bb_mam_addr_o(mam_addr),
    .bb_mam_din_o (mam_din),
    .bb_mam_en_o  (mam_en),
    .bb_mam_we_o  (mam_we),
    .bb_mam_dout_i(mam_dout)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_bb u_ram (
    .bb_clk_i (out_clk),
    .bb_rst_i (out_rst),
    .bb_addr_i(out_addr),
    .bb_din_i (out_din),
    .bb_en_i  (out_en),
    .bb_we_i  (out_we),
    .bb_dout_o(out_dout)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_bb #(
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
    .bb_addr_i      (4'h0),
    .bb_din_i       (32'h0),
    .bb_en_i        (1'b0),
    .bb_we_i        (4'h0),
    .bb_dout_o      ()
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
