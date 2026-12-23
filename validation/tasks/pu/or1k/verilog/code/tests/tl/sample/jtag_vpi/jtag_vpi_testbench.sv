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
  wire [ 2:0] tl_a_opcode;
  wire [ 2:0] tl_a_param;
  wire [ 2:0] tl_d_opcode;
  wire [ 1:0] tl_a_size;
  wire [ 1:0] tl_d_param;
  wire [ 1:0] tl_d_size;
  wire [ 3:0] tl_a_source;
  wire [ 3:0] tl_a_mask;
  wire [ 3:0] tl_d_source;
  wire [31:0] tl_a_address;
  wire [31:0] tl_a_data;
  wire [31:0] tl_d_data;
  wire        tl_a_corrupt;
  wire        tl_a_valid;
  wire        tl_a_ready;
  wire        tl_d_sink;
  wire        tl_d_denied;
  wire        tl_d_corrupt;
  wire        tl_d_valid;
  wire        tl_d_ready;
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
    .cpu0_clk_i        (sys_clock),
    .cpu0_rst_o        (),
    .cpu0_addr_o       (),
    .cpu0_data_o       (),
    .cpu0_stb_o        (),
    .cpu0_we_o         (),
    .cpu0_data_i       (32'b0),
    .cpu0_ack_i        (1'b1),
    .cpu0_stall_o      (),
    .cpu0_bp_i         (1'b0),
    .cpu1_clk_i        (sys_clock),
    .cpu1_rst_o        (),
    .cpu1_addr_o       (),
    .cpu1_data_o       (),
    .cpu1_stb_o        (),
    .cpu1_we_o         (),
    .cpu1_data_i       (32'b0),
    .cpu1_ack_i        (1'b1),
    .cpu1_stall_o      (),
    .cpu1_bp_i         (1'b0),
    .tck_i             (tck_pad_i),
    .tdi_i             (jtag_tap_tdo),
    .tdo_o             (dbg_if_tdo),
    .rst_i             (sys_reset),
    .capture_dr_i      (jtag_tap_capture_dr),
    .shift_dr_i        (jtag_tap_shift_dr),
    .pause_dr_i        (jtag_tap_pause_dr),
    .update_dr_i       (jtag_tap_update_dr),
    .debug_select_i    (dbg_if_select),
    .tl_clk_i          (sys_clock),
    .tl_rst_i          (sys_reset),
    .tl_a_opcode_o     (tl_a_opcode),
    .tl_a_param_o      (tl_a_param),
    .tl_a_size_o       (tl_a_size),
    .tl_a_source_o     (tl_a_source),
    .tl_a_address_o    (tl_a_address),
    .tl_a_mask_o       (tl_a_mask),
    .tl_a_data_o       (tl_a_data),
    .tl_a_corrupt_o    (tl_a_corrupt),
    .tl_a_valid_o      (tl_a_valid),
    .tl_a_ready_i      (tl_a_ready),
    .tl_d_opcode_i     (tl_d_opcode),
    .tl_d_param_i      (tl_d_param),
    .tl_d_size_i       (tl_d_size),
    .tl_d_source_i     (tl_d_source),
    .tl_d_sink_i       (tl_d_sink),
    .tl_d_denied_i     (tl_d_denied),
    .tl_d_data_i       (tl_d_data),
    .tl_d_corrupt_i    (tl_d_corrupt),
    .tl_d_valid_i      (tl_d_valid),
    .tl_d_ready_o      (tl_d_ready),
    .tl_jsp_a_opcode_i (3'd0),
    .tl_jsp_a_param_i  (3'd0),
    .tl_jsp_a_size_i   (2'd0),
    .tl_jsp_a_source_i (4'd0),
    .tl_jsp_a_address_i(32'h0),
    .tl_jsp_a_mask_i   (4'd0),
    .tl_jsp_a_data_i   (32'h0),
    .tl_jsp_a_corrupt_i(1'b0),
    .tl_jsp_a_valid_i  (1'b0),
    .tl_jsp_a_ready_o  (),
    .tl_jsp_d_opcode_o (),
    .tl_jsp_d_param_o  (),
    .tl_jsp_d_size_o   (),
    .tl_jsp_d_source_o (),
    .tl_jsp_d_sink_o   (),
    .tl_jsp_d_denied_o (),
    .tl_jsp_d_data_o   (),
    .tl_jsp_d_corrupt_o(),
    .tl_jsp_d_valid_o  (),
    .tl_jsp_d_ready_i  (1'b0),
    .int_o             ()
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_tl u_ram (
    .tl_clk_i      (sys_clock),
    .tl_rst_i      (sys_reset),
    .tl_a_opcode_i (tl_a_opcode),
    .tl_a_param_i  (tl_a_param),
    .tl_a_size_i   (tl_a_size),
    .tl_a_source_i (tl_a_source),
    .tl_a_address_i(tl_a_address),
    .tl_a_mask_i   (tl_a_mask),
    .tl_a_data_i   (tl_a_data),
    .tl_a_corrupt_i(tl_a_corrupt),
    .tl_a_valid_i  (tl_a_valid),
    .tl_a_ready_o  (tl_a_ready),
    .tl_d_opcode_o (tl_d_opcode),
    .tl_d_param_o  (tl_d_param),
    .tl_d_size_o   (tl_d_size),
    .tl_d_source_o (tl_d_source),
    .tl_d_sink_o   (tl_d_sink),
    .tl_d_denied_o (tl_d_denied),
    .tl_d_data_o   (tl_d_data),
    .tl_d_corrupt_o(tl_d_corrupt),
    .tl_d_valid_o  (tl_d_valid),
    .tl_d_ready_i  (tl_d_ready)
  );
endmodule
