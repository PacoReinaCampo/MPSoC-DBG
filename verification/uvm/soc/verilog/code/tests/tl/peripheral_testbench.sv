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
//              TileLink Bus Interface                                        //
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

// Exercise the TL memory path through the debug interconnect.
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
  logic [ 2:0] m_a_op;
  logic [ 2:0] m_a_par;
  logic [ 2:0] m_a_sz;
  logic [ 2:0] m_d_op;
  logic [ 2:0] m_d_sz;
  logic [ 1:0] m_d_par;
  logic [ 3:0] m_a_src;
  logic [ 3:0] m_a_msk;
  logic [ 3:0] m_d_src;
  logic [31:0] m_a_adr;
  logic [31:0] m_a_dat;
  logic [31:0] m_d_dat;
  logic        m_a_cor;
  logic        m_a_val;
  logic        m_a_rdy;
  logic        m_d_snk;
  logic        m_d_den;
  logic        m_d_cor;
  logic        m_d_val;
  logic        m_d_rdy;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic [ 2:0] o_a_op;
  logic [ 2:0] o_a_par;
  logic [ 2:0] o_a_sz;
  logic [ 2:0] o_d_op;
  logic [ 2:0] o_d_sz;
  logic [ 1:0] o_d_par;
  logic [ 3:0] o_a_src;
  logic [ 3:0] o_a_msk;
  logic [ 3:0] o_d_src;
  logic [31:0] o_a_adr;
  logic [31:0] o_a_dat;
  logic [31:0] o_d_dat;
  logic        o_a_cor;
  logic        o_a_val;
  logic        o_a_rdy;
  logic        o_d_snk;
  logic        o_d_den;
  logic        o_d_cor;
  logic        o_d_val;
  logic        o_d_rdy;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_tl #(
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
    .tl_a_opcode_o  (m_a_op),
    .tl_a_param_o   (m_a_par),
    .tl_a_size_o    (m_a_sz),
    .tl_a_source_o  (m_a_src),
    .tl_a_address_o (m_a_adr),
    .tl_a_mask_o    (m_a_msk),
    .tl_a_data_o    (m_a_dat),
    .tl_a_corrupt_o (m_a_cor),
    .tl_a_valid_o   (m_a_val),
    .tl_a_ready_i   (m_a_rdy),
    .tl_d_opcode_i  (m_d_op),
    .tl_d_param_i   (m_d_par),
    .tl_d_size_i    (m_d_sz),
    .tl_d_source_i  (m_d_src),
    .tl_d_sink_i    (m_d_snk),
    .tl_d_denied_i  (m_d_den),
    .tl_d_data_i    (m_d_dat),
    .tl_d_corrupt_i (m_d_cor),
    .tl_d_valid_i   (m_d_val),
    .tl_d_ready_o   (m_d_rdy)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_tl #(
    .PLEN     (32),
    .XLEN     (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .tl_in_clk_i       (clk),
    .tl_in_rst_i       (rst),
    .tl_in_a_opcode_i  (3'h0),
    .tl_in_a_param_i   (3'h0),
    .tl_in_a_size_i    (3'h0),
    .tl_in_a_source_i  (4'h0),
    .tl_in_a_address_i (32'h0),
    .tl_in_a_mask_i    (4'h0),
    .tl_in_a_data_i    (32'h0),
    .tl_in_a_corrupt_i (1'b0),
    .tl_in_a_valid_i   (1'b0),
    .tl_in_a_ready_o   (),
    .tl_in_d_opcode_o  (),
    .tl_in_d_param_o   (),
    .tl_in_d_size_o    (),
    .tl_in_d_source_o  (),
    .tl_in_d_sink_o    (),
    .tl_in_d_denied_o  (),
    .tl_in_d_data_o    (),
    .tl_in_d_corrupt_o (),
    .tl_in_d_valid_o   (),
    .tl_in_d_ready_i   (1'b0),
    .tl_out_clk_i      (out_clk),
    .tl_out_rst_i      (out_rst),
    .tl_out_a_opcode_i (o_a_op),
    .tl_out_a_param_i  (o_a_par),
    .tl_out_a_size_i   (o_a_sz),
    .tl_out_a_source_i (o_a_src),
    .tl_out_a_address_i(o_a_adr),
    .tl_out_a_mask_i   (o_a_msk),
    .tl_out_a_data_i   (o_a_dat),
    .tl_out_a_corrupt_i(o_a_cor),
    .tl_out_a_valid_i  (o_a_val),
    .tl_out_a_ready_o  (o_a_rdy),
    .tl_out_d_opcode_o (o_d_op),
    .tl_out_d_param_o  (o_d_par),
    .tl_out_d_size_o   (o_d_sz),
    .tl_out_d_source_o (o_d_src),
    .tl_out_d_sink_o   (o_d_snk),
    .tl_out_d_denied_o (o_d_den),
    .tl_out_d_data_o   (o_d_dat),
    .tl_out_d_corrupt_o(o_d_cor),
    .tl_out_d_valid_o  (o_d_val),
    .tl_out_d_ready_i  (o_d_rdy),
    .tl_mam_a_opcode_o (m_a_op),
    .tl_mam_a_param_o  (m_a_par),
    .tl_mam_a_size_o   (m_a_sz),
    .tl_mam_a_source_o (m_a_src),
    .tl_mam_a_address_o(m_a_adr),
    .tl_mam_a_mask_o   (m_a_msk),
    .tl_mam_a_data_o   (m_a_dat),
    .tl_mam_a_corrupt_o(m_a_cor),
    .tl_mam_a_valid_o  (m_a_val),
    .tl_mam_a_ready_i  (m_a_rdy),
    .tl_mam_d_opcode_i (m_d_op),
    .tl_mam_d_param_i  (m_d_par),
    .tl_mam_d_size_i   (m_d_sz),
    .tl_mam_d_source_i (m_d_src),
    .tl_mam_d_sink_i   (m_d_snk),
    .tl_mam_d_denied_i (m_d_den),
    .tl_mam_d_data_i   (m_d_dat),
    .tl_mam_d_corrupt_i(m_d_cor),
    .tl_mam_d_valid_i  (m_d_val),
    .tl_mam_d_ready_o  (m_d_rdy)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_tl u_ram (
    .tl_clk_i      (out_clk),
    .tl_rst_i      (out_rst),
    .tl_a_opcode_i (o_a_op),
    .tl_a_param_i  (o_a_par),
    .tl_a_size_i   (o_a_sz),
    .tl_a_source_i (o_a_src),
    .tl_a_address_i(o_a_adr),
    .tl_a_mask_i   (o_a_msk),
    .tl_a_data_i   (o_a_dat),
    .tl_a_corrupt_i(o_a_cor),
    .tl_a_valid_i  (o_a_val),
    .tl_a_ready_o  (o_a_rdy),
    .tl_d_opcode_o (o_d_op),
    .tl_d_param_o  (o_d_par),
    .tl_d_size_o   (o_d_sz),
    .tl_d_source_o (o_d_src),
    .tl_d_sink_o   (o_d_snk),
    .tl_d_denied_o (o_d_den),
    .tl_d_data_o   (o_d_dat),
    .tl_d_corrupt_o(o_d_cor),
    .tl_d_valid_o  (o_d_val),
    .tl_d_ready_i  (o_d_rdy)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_tl #(
    .DW(32),
    .AW(16)
  ) u_uart (
    .clk            (clk),
    .rst            (rst),
    .debug_in       (uart_in),
    .debug_out      (uart_out),
    .debug_in_ready (uart_in_ready),
    .debug_out_ready(uart_out_ready),
    .id             (16'h0002),
    .irq            (),
    .tl_a_opcode_i  (3'h0),
    .tl_a_param_i   (3'h0),
    .tl_a_size_i    (3'h0),
    .tl_a_source_i  (4'h0),
    .tl_a_address_i (16'h0),
    .tl_a_mask_i    (4'h0),
    .tl_a_data_i    (32'h0),
    .tl_a_corrupt_i (1'b0),
    .tl_a_valid_i   (1'b0),
    .tl_a_ready_o   (),
    .tl_d_opcode_o  (),
    .tl_d_param_o   (),
    .tl_d_size_o    (),
    .tl_d_source_o  (),
    .tl_d_sink_o    (),
    .tl_d_denied_o  (),
    .tl_d_data_o    (),
    .tl_d_corrupt_o (),
    .tl_d_valid_o   (),
    .tl_d_ready_i   (1'b0)
  );

  // Start the selected UVM test.
  initial begin : p_start_uvm
    // Make the interface available to all UVM components.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_vif);
    run_test("peripheral_uvm_test");
  end
endmodule
