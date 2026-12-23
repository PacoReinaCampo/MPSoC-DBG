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

// Connect the VPI-driven TAP to the OpenRISC debug unit and memory.
module jtag_vpi_testbench;
  // TAP pins, scan control and debug data path.
  wire        tdo_pad_o;
  wire        tck_pad_i;
  wire        tms_pad_i;
  wire        tdi_pad_i;
  wire        jtag_tap_tdo;
  wire        jtag_tap_shift_dr;
  wire        jtag_tap_pause_dr;
  wire        jtag_tap_update_dr;
  wire        jtag_tap_capture_dr;
  wire        dbg_if_tdo;
  wire        dbg_if_select;
  // Memory bus signals between the debug unit and the test RAM.
  wire [31:0] wb_adr;
  wire [31:0] wb_dat;
  wire [31:0] wb_sdt;
  wire [ 3:0] wb_sel;
  wire [ 2:0] wb_cti;
  wire [ 1:0] wb_bte;
  wire        wb_we;
  wire        wb_cyc;
  wire        wb_stb;
  wire        wb_ack;
  wire        wb_err;
  wire        wb_cab;
  // System timing and reset.
  reg         sys_clock = 0;
  reg         sys_reset = 0;

  // Record the VPI testbench hierarchy in the waveform file.
  initial begin : p_wave_dump
    $dumpfile("jtag_vpi.vcd");
    $dumpvars(0);
  end

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #20 sys_clock <= ~sys_clock;
  end

  // Pulse system reset after clock startup.
  initial begin : p_reset
    #100 sys_reset <= 1;
    #200 sys_reset <= 0;
  end

  // Drive the scan pins from the VPI server.
  jtag_vpi #(
    .DEBUG_INFO(0)
  ) u_jtag_vpi (
    .tms      (tms_pad_i),
    .tck      (tck_pad_i),
    .tdi      (tdi_pad_i),
    .tdo      (tdo_pad_o),
    .enable   (1'b1),
    .init_done(1'b1)
  );

  // Decode JTAG scans and route the selected data register to TDO.
  tap_top u_tap (
    .tdo_pad_o              (tdo_pad_o),
    .tms_pad_i              (tms_pad_i),
    .tck_pad_i              (tck_pad_i),
    .trst_pad_i             (1'b0),
    .tdi_pad_i              (tdi_pad_i),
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
  peripheral_dbg_pu_or1k_top u_dut (
    .cpu0_clk_i    (sys_clock),
    .cpu0_rst_o    (),
    .cpu0_addr_o   (),
    .cpu0_data_o   (),
    .cpu0_stb_o    (),
    .cpu0_we_o     (),
    .cpu0_data_i   (32'b0),
    .cpu0_ack_i    (1'b1),
    .cpu0_stall_o  (),
    .cpu0_bp_i     (1'b0),
    .cpu1_clk_i    (sys_clock),
    .cpu1_rst_o    (),
    .cpu1_addr_o   (),
    .cpu1_data_o   (),
    .cpu1_stb_o    (),
    .cpu1_we_o     (),
    .cpu1_data_i   (32'b0),
    .cpu1_ack_i    (1'b1),
    .cpu1_stall_o  (),
    .cpu1_bp_i     (1'b0),
    .tck_i         (tck_pad_i),
    .tdi_i         (jtag_tap_tdo),
    .tdo_o         (dbg_if_tdo),
    .rst_i         (sys_reset),
    .capture_dr_i  (jtag_tap_capture_dr),
    .shift_dr_i    (jtag_tap_shift_dr),
    .pause_dr_i    (jtag_tap_pause_dr),
    .update_dr_i   (jtag_tap_update_dr),
    .debug_select_i(dbg_if_select),
    .wb_clk_i      (sys_clock),
    .wb_rst_i      (sys_reset),
    .wb_adr_o      (wb_adr),
    .wb_dat_o      (wb_dat),
    .wb_dat_i      (wb_sdt),
    .wb_cyc_o      (wb_cyc),
    .wb_stb_o      (wb_stb),
    .wb_sel_o      (wb_sel),
    .wb_we_o       (wb_we),
    .wb_ack_i      (wb_ack),
    .wb_cab_o      (wb_cab),
    .wb_err_i      (wb_err),
    .wb_cti_o      (wb_cti),
    .wb_bte_o      (wb_bte),
    .wb_jsp_adr_i  (32'h0),
    .wb_jsp_dat_o  (),
    .wb_jsp_dat_i  (32'h0),
    .wb_jsp_cyc_i  (1'b0),
    .wb_jsp_stb_i  (1'b0),
    .wb_jsp_sel_i  (4'h0),
    .wb_jsp_we_i   (1'b0),
    .wb_jsp_ack_o  (),
    .wb_jsp_cab_i  (1'b0),
    .wb_jsp_err_o  (),
    .wb_jsp_cti_i  (3'h0),
    .wb_jsp_bte_i  (2'h0),
    .int_o         ()
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_wb u_ram (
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
endmodule
