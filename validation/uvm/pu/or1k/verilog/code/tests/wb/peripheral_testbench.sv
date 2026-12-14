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

module peripheral_uvm_testbench;
  bit sys_clock;
  always #10 sys_clock = ~sys_clock;

  peripheral_design_if vif (sys_clock);

  wire sys_reset = vif.sys_reset;
  wire jtag_tap_tdo, jtag_tap_shift_dr, jtag_tap_pause_dr, jtag_tap_update_dr, jtag_tap_capture_dr;
  wire dbg_if_tdo, dbg_if_select;
  wire [31:0] wb_adr, wb_dat, wb_sdt;
  wire [ 3:0] wb_sel;
  wire [ 2:0] wb_cti;
  wire [ 1:0] wb_bte;
  wire        wb_we, wb_cyc, wb_stb, wb_ack, wb_err, wb_cab;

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

  peripheral_dbg_pu_or1k_top u_dut (
    .cpu0_clk_i(sys_clock), .cpu0_rst_o(), .cpu0_addr_o(), .cpu0_data_o(),
    .cpu0_stb_o(), .cpu0_we_o(), .cpu0_data_i(32'h0), .cpu0_ack_i(1'b1),
    .cpu0_stall_o(), .cpu0_bp_i(1'b0),
    .cpu1_clk_i(sys_clock), .cpu1_rst_o(), .cpu1_addr_o(), .cpu1_data_o(),
    .cpu1_stb_o(), .cpu1_we_o(), .cpu1_data_i(32'h0), .cpu1_ack_i(1'b1),
    .cpu1_stall_o(), .cpu1_bp_i(1'b0),
    .tck_i(vif.tck_pad_i), .tdi_i(jtag_tap_tdo), .tdo_o(dbg_if_tdo), .rst_i(sys_reset),
    .capture_dr_i(jtag_tap_capture_dr), .shift_dr_i(jtag_tap_shift_dr),
    .pause_dr_i(jtag_tap_pause_dr), .update_dr_i(jtag_tap_update_dr),
    .debug_select_i(dbg_if_select),
    .wb_clk_i(sys_clock),
    .wb_rst_i(sys_reset),
    .wb_adr_o(wb_adr),
    .wb_dat_o(wb_dat),
    .wb_dat_i(wb_sdt),
    .wb_cyc_o(wb_cyc),
    .wb_stb_o(wb_stb),
    .wb_sel_o(wb_sel),
    .wb_we_o (wb_we),
    .wb_ack_i(wb_ack),
    .wb_cab_o(wb_cab),
    .wb_err_i(wb_err),
    .wb_cti_o(wb_cti),
    .wb_bte_o(wb_bte),
    .wb_jsp_adr_i(32'h0),
    .wb_jsp_dat_o(),
    .wb_jsp_dat_i(32'h0),
    .wb_jsp_cyc_i(1'b0),
    .wb_jsp_stb_i(1'b0),
    .wb_jsp_sel_i(4'h0),
    .wb_jsp_we_i (1'b0),
    .wb_jsp_ack_o(),
    .wb_jsp_cab_i(1'b0),
    .wb_jsp_err_o(),
    .wb_jsp_cti_i(3'h0),
    .wb_jsp_bte_i(2'h0),
    .int_o       ()
  );

  peripheral_dbg_ram_b3_wb ram (
    .wb_clk_i(sys_clock),
    .wb_rst_i(sys_reset),
    .wb_adr_i(wb_adr),
    .wb_dat_i(wb_dat),
    .wb_sel_i(wb_sel),
    .wb_we_i (wb_we),
    .wb_bte_i(wb_bte),
    .wb_cti_i(wb_cti),
    .wb_cyc_i(wb_cyc),
    .wb_stb_i(wb_stb),
    .wb_ack_o(wb_ack),
    .wb_err_o(wb_err),
    .wb_rty_o(),
    .wb_dat_o(wb_sdt)
  );

  initial begin
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", vif);
    run_test("peripheral_uvm_test");
  end
endmodule
