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
//              WishBone Bus Interface                                        //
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

// Exercise the WB memory path through the debug interconnect.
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
  logic        mam_stb;
  logic        mam_cyc;
  logic        mam_ack;
  logic        mam_we;
  logic        mam_err;
  logic        mam_rty;
  logic [31:0] mam_addr;
  logic [31:0] mam_dat_o;
  logic [31:0] mam_dat_i;
  logic [ 2:0] mam_cti;
  logic [ 1:0] mam_bte;
  logic [ 3:0] mam_sel;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic        out_stb;
  logic        out_cyc;
  logic        out_ack;
  logic        out_we;
  logic        out_err;
  logic        out_rty;
  logic [31:0] out_addr;
  logic [31:0] out_dat_o;
  logic [31:0] out_dat_i;
  logic [ 2:0] out_cti;
  logic [ 1:0] out_bte;
  logic [ 3:0] out_sel;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_wb #(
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
    .stb_o          (mam_stb),
    .cyc_o          (mam_cyc),
    .ack_i          (mam_ack),
    .we_o           (mam_we),
    .addr_o         (mam_addr),
    .dat_o          (mam_dat_o),
    .dat_i          (mam_dat_i),
    .cti_o          (mam_cti),
    .bte_o          (mam_bte),
    .sel_o          (mam_sel)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_wb #(
    .AW       (32),
    .DW       (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .wb_in_clk_i (clk),
    .wb_in_rst_i (rst),
    .wb_in_adr_i (32'h0),
    .wb_in_bte_i (2'b00),
    .wb_in_cti_i (3'b000),
    .wb_in_cyc_i (1'b0),
    .wb_in_dat_i (32'h0),
    .wb_in_sel_i (4'h0),
    .wb_in_stb_i (1'b0),
    .wb_in_we_i  (1'b0),
    .wb_in_ack_o (),
    .wb_in_err_o (),
    .wb_in_rty_o (),
    .wb_in_dat_o (),
    .wb_out_clk_i(out_clk),
    .wb_out_rst_i(out_rst),
    .wb_out_adr_i(out_addr),
    .wb_out_bte_i(out_bte),
    .wb_out_cti_i(out_cti),
    .wb_out_cyc_i(out_cyc),
    .wb_out_dat_i(out_dat_o),
    .wb_out_sel_i(out_sel),
    .wb_out_stb_i(out_stb),
    .wb_out_we_i (out_we),
    .wb_out_ack_o(out_ack),
    .wb_out_err_o(out_err),
    .wb_out_rty_o(out_rty),
    .wb_out_dat_o(out_dat_i),
    .wb_mam_adr_o(mam_addr),
    .wb_mam_cyc_o(mam_cyc),
    .wb_mam_dat_o(mam_dat_o),
    .wb_mam_sel_o(mam_sel),
    .wb_mam_stb_o(mam_stb),
    .wb_mam_we_o (mam_we),
    .wb_mam_cab_o(1'b0),
    .wb_mam_cti_o(mam_cti),
    .wb_mam_bte_o(mam_bte),
    .wb_mam_ack_i(mam_ack),
    .wb_mam_rty_i(mam_rty),
    .wb_mam_err_i(mam_err),
    .wb_mam_dat_i(mam_dat_i)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_wb u_ram (
    .wb_clk_i(out_clk),
    .wb_rst_i(out_rst),
    .wb_adr_i(out_addr),
    .wb_dat_i(out_dat_o),
    .wb_sel_i(out_sel),
    .wb_we_i (out_we),
    .wb_bte_i(out_bte),
    .wb_cti_i(out_cti),
    .wb_cyc_i(out_cyc),
    .wb_stb_i(out_stb),
    .wb_ack_o(out_ack),
    .wb_err_o(out_err),
    .wb_rty_o(out_rty),
    .wb_dat_o(out_dat_i)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_wb #(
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
    .wb_adr_i       (4'h0),
    .wb_cyc_i       (1'b0),
    .wb_dat_i       (32'h0),
    .wb_sel_i       (4'h0),
    .wb_stb_i       (1'b0),
    .wb_we_i        (1'b0),
    .wb_cti_i       (3'h0),
    .wb_bte_i       (2'h0),
    .wb_ack_o       (),
    .wb_rty_o       (),
    .wb_err_o       (),
    .wb_dat_o       ()
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
