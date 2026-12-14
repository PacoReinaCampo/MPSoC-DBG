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

module peripheral_uvm_testbench;
  localparam X = 1, Y = 1, Z = 1, CORES_PER_TILE = 1;
  localparam ADDR_WIDTH = 32, DATA_WIDTH = 32, CPU_ADDR_WIDTH = 32, CPU_DATA_WIDTH = 32, DATAREG_LEN = 64;

  bit sys_clock;
  always #10 sys_clock = ~sys_clock;

  peripheral_design_if vif (sys_clock);

  wire sys_reset = vif.sys_reset;
  wire jtag_tap_tdo, jtag_tap_shift_dr, jtag_tap_pause_dr, jtag_tap_update_dr, jtag_tap_capture_dr;
  wire dbg_if_tdo, dbg_if_select;
  wire        dbg_PSEL, dbg_PENABLE, dbg_PWRITE, dbg_PREADY, dbg_PSLVERR;
  wire [31:0] dbg_PADDR, dbg_PWDATA, dbg_PRDATA;
  wire [ 3:0] dbg_PSTRB;
  wire [ 2:0] dbg_PPROT;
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

  peripheral_dbg_pu_riscv_top_apb4 #(
    .X(X), .Y(Y), .Z(Z), .CORES_PER_TILE(CORES_PER_TILE),
    .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH),
    .CPU_ADDR_WIDTH(CPU_ADDR_WIDTH), .CPU_DATA_WIDTH(CPU_DATA_WIDTH),
    .DATAREG_LEN(DATAREG_LEN)
  ) u_dut (
    .tck_i(vif.tck_pad_i), .tdi_i(jtag_tap_tdo), .tdo_o(dbg_if_tdo),
    .tlr_i(sys_reset), .shift_dr_i(jtag_tap_shift_dr), .pause_dr_i(jtag_tap_pause_dr),
    .update_dr_i(jtag_tap_update_dr), .capture_dr_i(jtag_tap_capture_dr),
    .debug_select_i(dbg_if_select),
    .PCLK       (sys_clock),
    .PRESETn    (~sys_reset),
    .dbg_PSEL   (dbg_PSEL),
    .dbg_PENABLE(dbg_PENABLE),
    .dbg_PADDR  (dbg_PADDR),
    .dbg_PWRITE (dbg_PWRITE),
    .dbg_PWDATA (dbg_PWDATA),
    .dbg_PSTRB  (dbg_PSTRB),
    .dbg_PPROT  (dbg_PPROT),
    .dbg_PRDATA (dbg_PRDATA),
    .dbg_PREADY (dbg_PREADY),
    .dbg_PSLVERR(dbg_PSLVERR),
    .jsp_PRESETn(~sys_reset),
    .jsp_PCLK   (sys_clock),
    .jsp_PSEL   (1'b0),
    .jsp_PENABLE(1'b0),
    .jsp_PWRITE (1'b0),
    .jsp_PADDR  (3'h0),
    .jsp_PWDATA (8'h0),
    .jsp_PRDATA (),
    .jsp_PREADY (),
    .jsp_PSLVERR(),
    .int_o      (),
    .cpu_clk_i(sys_clock), .cpu_rstn_i(~sys_reset),
    .cpu_addr_o(cpu_addr_o), .cpu_data_i(cpu_data_i), .cpu_data_o(cpu_data_o),
    .cpu_bp_i(cpu_bp_i), .cpu_stall_o(cpu_stall_o), .cpu_stb_o(cpu_stb_o),
    .cpu_we_o(cpu_we_o), .cpu_ack_i(cpu_ack_i)
  );

  peripheral_dbg_ram_b3_apb4 ram (
    .apb4_pclk_i   (sys_clock),
    .apb4_presetn_i(~sys_reset),
    .apb4_psel_i   (dbg_PSEL),
    .apb4_penable_i(dbg_PENABLE),
    .apb4_paddr_i  (dbg_PADDR),
    .apb4_pwrite_i (dbg_PWRITE),
    .apb4_pwdata_i (dbg_PWDATA),
    .apb4_pstrb_i  (dbg_PSTRB),
    .apb4_pprot_i  (dbg_PPROT),
    .apb4_prdata_o (dbg_PRDATA),
    .apb4_pready_o (dbg_PREADY),
    .apb4_pslverr_o(dbg_PSLVERR)
  );

  initial begin
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", vif);
    run_test("peripheral_uvm_test");
  end
endmodule
