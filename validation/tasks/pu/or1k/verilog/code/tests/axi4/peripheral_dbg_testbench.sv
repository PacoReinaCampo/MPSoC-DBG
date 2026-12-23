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
//              AMBA4 AXI4 Bus Interface                                      //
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

// Exercise the AXI4 memory path through the processor JTAG interface.
module peripheral_dbg_testbench;
  // Scan instructions, module selection, CRC and test clock timing.
  localparam [3:0] OPCODE_IR_DEBUG = 4'b1000;
  localparam [1:0] DC_BUS = 2'd0;
  localparam [1:0] DC_CPU0 = 2'd1;
  localparam [3:0] OPCODE_BWRITE32 = 4'h3;
  localparam [3:0] OPCODE_BREAD32 = 4'h7;
  localparam [31:0] ADBG_CRC_POLY = 32'hedb88320;
  localparam TCK_HALF = 50;

  // System timing and reset.
  reg  sys_clock = 1'b0;
  reg  sys_reset = 1'b1;
  // Test clock, mode and serial data driven by the scan tasks.
  reg  tck_pad_i = 1'b0;
  reg  tms_pad_i = 1'b1;
  reg  tdi_pad_i = 1'b0;
  // Serial response sampled by the scan tasks.
  wire tdo_pad_o;

  // TAP pins, scan control and debug data path.
  wire jtag_tap_tdo;
  wire jtag_tap_shift_dr;
  wire jtag_tap_pause_dr;
  wire jtag_tap_update_dr;
  wire jtag_tap_capture_dr;
  wire dbg_if_tdo;
  wire dbg_if_select;
  // Processor debug connections and response signals.
  wire cpu0_stall_o;
  wire cpu0_rst_o;

  // Memory bus signals between the debug unit and the test RAM.
  wire [ 3:0] axi4_awid;
  wire [ 3:0] axi4_awcache;
  wire [ 3:0] axi4_awqos;
  wire [ 3:0] axi4_wstrb;
  wire [ 3:0] axi4_bid;
  wire [ 3:0] axi4_arid;
  wire [ 3:0] axi4_arcache;
  wire [ 3:0] axi4_arqos;
  wire [ 3:0] axi4_rid;
  wire [31:0] axi4_awaddr;
  wire [31:0] axi4_wdata;
  wire [31:0] axi4_araddr;
  wire [31:0] axi4_rdata;
  wire [ 7:0] axi4_awlen;
  wire [ 7:0] axi4_arlen;
  wire [ 2:0] axi4_awsize;
  wire [ 2:0] axi4_awprot;
  wire [ 2:0] axi4_arsize;
  wire [ 2:0] axi4_arprot;
  wire [ 1:0] axi4_awburst;
  wire [ 1:0] axi4_bresp;
  wire [ 1:0] axi4_arburst;
  wire [ 1:0] axi4_rresp;
  wire        axi4_awlock;
  wire        axi4_awvalid;
  wire        axi4_awready;
  wire        axi4_wlast;
  wire        axi4_wvalid;
  wire        axi4_wready;
  wire        axi4_bvalid;
  wire        axi4_bready;
  wire        axi4_arlock;
  wire        axi4_arvalid;
  wire        axi4_arready;
  wire        axi4_rlast;
  wire        axi4_rvalid;
  wire        axi4_rready;

  // Burst payload, readback buffer and comparison index.
  reg     [31:0] wr_buf[0:3];
  reg     [31:0] rd_buf[0:3];
  integer        idx;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #10 sys_clock = ~sys_clock;
  end

  // Decode JTAG scans and route the selected data register to TDO.
  tap_top u_tap (
    .tdo_pad_o              (tdo_pad_o),
    .tms_pad_i              (tms_pad_i),
    .tck_pad_i              (tck_pad_i),
    .trst_pad_i             (sys_reset),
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
    .cpu0_rst_o        (cpu0_rst_o),
    .cpu0_addr_o       (),
    .cpu0_data_o       (),
    .cpu0_stb_o        (),
    .cpu0_we_o         (),
    .cpu0_data_i       (32'hCAFE_BABE),
    .cpu0_ack_i        (1'b1),
    .cpu0_stall_o      (cpu0_stall_o),
    .cpu0_bp_i         (1'b0),
    .cpu1_clk_i        (sys_clock),
    .cpu1_rst_o        (),
    .cpu1_addr_o       (),
    .cpu1_data_o       (),
    .cpu1_stb_o        (),
    .cpu1_we_o         (),
    .cpu1_data_i       (32'h0),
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
    .axi4_aclk_i       (sys_clock),
    .axi4_aresetn_i    (~sys_reset),
    .axi4_awid_o       (axi4_awid),
    .axi4_awaddr_o     (axi4_awaddr),
    .axi4_awlen_o      (axi4_awlen),
    .axi4_awsize_o     (axi4_awsize),
    .axi4_awburst_o    (axi4_awburst),
    .axi4_awlock_o     (axi4_awlock),
    .axi4_awcache_o    (axi4_awcache),
    .axi4_awprot_o     (axi4_awprot),
    .axi4_awqos_o      (axi4_awqos),
    .axi4_awvalid_o    (axi4_awvalid),
    .axi4_awready_i    (axi4_awready),
    .axi4_wdata_o      (axi4_wdata),
    .axi4_wstrb_o      (axi4_wstrb),
    .axi4_wlast_o      (axi4_wlast),
    .axi4_wvalid_o     (axi4_wvalid),
    .axi4_wready_i     (axi4_wready),
    .axi4_bid_i        (axi4_bid),
    .axi4_bresp_i      (axi4_bresp),
    .axi4_bvalid_i     (axi4_bvalid),
    .axi4_bready_o     (axi4_bready),
    .axi4_arid_o       (axi4_arid),
    .axi4_araddr_o     (axi4_araddr),
    .axi4_arlen_o      (axi4_arlen),
    .axi4_arsize_o     (axi4_arsize),
    .axi4_arburst_o    (axi4_arburst),
    .axi4_arlock_o     (axi4_arlock),
    .axi4_arcache_o    (axi4_arcache),
    .axi4_arprot_o     (axi4_arprot),
    .axi4_arqos_o      (axi4_arqos),
    .axi4_arvalid_o    (axi4_arvalid),
    .axi4_arready_i    (axi4_arready),
    .axi4_rid_i        (axi4_rid),
    .axi4_rdata_i      (axi4_rdata),
    .axi4_rresp_i      (axi4_rresp),
    .axi4_rlast_i      (axi4_rlast),
    .axi4_rvalid_i     (axi4_rvalid),
    .axi4_rready_o     (axi4_rready),
    .axi4_jsp_awid_i   (4'h0),
    .axi4_jsp_awaddr_i (32'h0),
    .axi4_jsp_awlen_i  (8'h0),
    .axi4_jsp_awsize_i (3'h0),
    .axi4_jsp_awburst_i(2'h0),
    .axi4_jsp_awlock_i (1'b0),
    .axi4_jsp_awcache_i(4'h0),
    .axi4_jsp_awprot_i (3'h0),
    .axi4_jsp_awqos_i  (4'h0),
    .axi4_jsp_awvalid_i(1'b0),
    .axi4_jsp_awready_o(),
    .axi4_jsp_wdata_i  (32'h0),
    .axi4_jsp_wstrb_i  (4'h0),
    .axi4_jsp_wlast_i  (1'b0),
    .axi4_jsp_wvalid_i (1'b0),
    .axi4_jsp_wready_o (),
    .axi4_jsp_bid_o    (),
    .axi4_jsp_bresp_o  (),
    .axi4_jsp_bvalid_o (),
    .axi4_jsp_bready_i (1'b0),
    .axi4_jsp_arid_i   (4'h0),
    .axi4_jsp_araddr_i (32'h0),
    .axi4_jsp_arlen_i  (8'h0),
    .axi4_jsp_arsize_i (3'h0),
    .axi4_jsp_arburst_i(2'h0),
    .axi4_jsp_arlock_i (1'b0),
    .axi4_jsp_arcache_i(4'h0),
    .axi4_jsp_arprot_i (3'h0),
    .axi4_jsp_arqos_i  (4'h0),
    .axi4_jsp_arvalid_i(1'b0),
    .axi4_jsp_arready_o(),
    .axi4_jsp_rid_o    (),
    .axi4_jsp_rdata_o  (),
    .axi4_jsp_rresp_o  (),
    .axi4_jsp_rlast_o  (),
    .axi4_jsp_rvalid_o (),
    .axi4_jsp_rready_i (1'b0),
    .int_o             ()
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_axi4 u_ram (
    .axi4_aclk_i   (sys_clock),
    .axi4_aresetn_i(~sys_reset),
    .axi4_awid_i   (axi4_awid),
    .axi4_awaddr_i (axi4_awaddr),
    .axi4_awlen_i  (axi4_awlen),
    .axi4_awsize_i (axi4_awsize),
    .axi4_awburst_i(axi4_awburst),
    .axi4_awlock_i (axi4_awlock),
    .axi4_awcache_i(axi4_awcache),
    .axi4_awprot_i (axi4_awprot),
    .axi4_awqos_i  (axi4_awqos),
    .axi4_awvalid_i(axi4_awvalid),
    .axi4_awready_o(axi4_awready),
    .axi4_wdata_i  (axi4_wdata),
    .axi4_wstrb_i  (axi4_wstrb),
    .axi4_wlast_i  (axi4_wlast),
    .axi4_wvalid_i (axi4_wvalid),
    .axi4_wready_o (axi4_wready),
    .axi4_bid_o    (axi4_bid),
    .axi4_bresp_o  (axi4_bresp),
    .axi4_bvalid_o (axi4_bvalid),
    .axi4_bready_i (axi4_bready),
    .axi4_arid_i   (axi4_arid),
    .axi4_araddr_i (axi4_araddr),
    .axi4_arlen_i  (axi4_arlen),
    .axi4_arsize_i (axi4_arsize),
    .axi4_arburst_i(axi4_arburst),
    .axi4_arlock_i (axi4_arlock),
    .axi4_arcache_i(axi4_arcache),
    .axi4_arprot_i (axi4_arprot),
    .axi4_arqos_i  (axi4_arqos),
    .axi4_arvalid_i(axi4_arvalid),
    .axi4_arready_o(axi4_arready),
    .axi4_rid_o    (axi4_rid),
    .axi4_rdata_o  (axi4_rdata),
    .axi4_rresp_o  (axi4_rresp),
    .axi4_rlast_o  (axi4_rlast),
    .axi4_rvalid_o (axi4_rvalid),
    .axi4_rready_i (axi4_rready)
  );

  // Advance the reflected CRC from the least significant data bit.
  function [31:0] adbg_crc32;
    // CRC seed, data and number of bits to process.
    input [31:0] crc_in;
    input [31:0] data_in;
    input integer nbits;
    // Bit position and running CRC feedback.
    integer        i;
    reg     [31:0] c;
    reg            d;
    // Feed the incoming bit into the reflected CRC.
    reg            fb;
    begin
      c = crc_in;
      for (i = 0; i < nbits; i = i + 1) begin
        d  = data_in[i];
        fb = d ^ c[0];
        c  = c >> 1;
        if (fb) c = c ^ ADBG_CRC_POLY;
      end
      adbg_crc32 = c;
    end
  endfunction

  // Drive TMS and TDI before the rising TCK edge and sample TDO.
  task jtag_tick;
    // Mode and data inputs with serial readback.
    input tms_v;
    input tdi_v;
    output tdo_v;
    begin
      tms_pad_i = tms_v;
      tdi_pad_i = tdi_v;
      #TCK_HALF tck_pad_i = 1'b1;
      tdo_v = tdo_pad_o;
      #TCK_HALF tck_pad_i = 1'b0;
    end
  endtask

  // Force a TAP reset with TMS high before entering Run-Test/Idle.
  task jtag_reset_to_rti;
    // Unused TDO sample during TAP reset.
    integer k;
    reg     dummy;
    begin
      for (k = 0; k < 6; k = k + 1) jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
    end
  endtask

  // Shift the instruction into the TAP and return to idle.
  task jtag_ir_scan;
    // Instruction to load into the TAP.
    input [3:0] ir_val;
    // Instruction bit position and unused TDO sample.
    integer k;
    reg     dummy;
    begin
      jtag_tick(1'b1, 1'b0, dummy);  // Select-DR
      jtag_tick(1'b1, 1'b0, dummy);  // Select-IR
      jtag_tick(1'b0, 1'b0, dummy);  // Capture-IR
      jtag_tick(1'b0, 1'b0, dummy);  // Shift-IR
      for (k = 0; k < 4; k = k + 1) jtag_tick((k == 3), ir_val[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy);  // Update-IR
      jtag_tick(1'b0, 1'b0, dummy);  // Run-Test-Idle
    end
  endtask

  // Select the debug module through the TAP data register.
  task adbg_select_module;
    // Destination debug module identifier.
    input [1:0] mod_id;
    // Module selection bits and scan progress.
    reg     [2:0] bits;
    integer       k;
    reg           dummy;
    begin
      bits = {1'b1, mod_id};
      jtag_tick(1'b1, 1'b0, dummy);  // Select-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Capture-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Shift-DR
      for (k = 0; k < 3; k = k + 1) jtag_tick((k == 2), bits[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy);  // Update-DR
      jtag_tick(1'b0, 1'b0, dummy);  // RTI
    end
  endtask

  // Shift the word count, address and opcode into the bus module.
  task adbg_burst_cmd;
    // Burst opcode, byte address and word count.
    input [3:0] opcode;
    input [31:0] addr;
    input [15:0] wcnt;
    // Packed serial command and scan progress.
    reg     [52:0] cmd_bits;
    integer        k;
    reg            dummy;
    begin
      cmd_bits = {1'b0, opcode, addr, wcnt};
      jtag_tick(1'b1, 1'b0, dummy);  // Select-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Capture-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Shift-DR
      for (k = 0; k < 53; k = k + 1) jtag_tick((k == 52), cmd_bits[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy);  // Update-DR
      jtag_tick(1'b0, 1'b0, dummy);  // RTI
    end
  endtask

  // Shift data words and their CRC, then check the target acknowledgement.
  task adbg_burst_write32;
    // Write address and burst length in words.
    input [31:0] addr;
    input integer nwords;
    // Word and bit positions in the write burst.
    integer        w;
    integer        b;
    // Seed the write CRC with all bits set.
    reg     [31:0] crc;
    // Discarded TDO sample and CRC acknowledgement.
    reg            dummy;
    reg            crc_ok;
    begin
      // Send the write command before the start bit and data.
      adbg_burst_cmd(OPCODE_BWRITE32, addr, nwords[15:0]);
      jtag_tick(1'b1, 1'b0, dummy);  // Select-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Capture-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Shift-DR
      jtag_tick(1'b0, 1'b1, dummy);  // Start bit = 1
      crc = 32'hffff_ffff;
      for (w = 0; w < nwords; w = w + 1) begin
        crc = adbg_crc32(crc, wr_buf[w], 32);
        for (b = 0; b < 32; b = b + 1) jtag_tick(1'b0, wr_buf[w][b], dummy);
      end
      for (b = 0; b < 32; b = b + 1) jtag_tick(1'b0, crc[b], dummy);
      // Sample CRC match status bit on Exit1-DR transition
      jtag_tick(1'b1, 1'b0, crc_ok);
      jtag_tick(1'b1, 1'b0, dummy);  // Update-DR
      jtag_tick(1'b0, 1'b0, dummy);  // RTI
      if (crc_ok !== 1'b1) begin
        $display("FAIL [or1k/axi4]: Write CRC mismatch at 0x%08x (crc_ok=%b)", addr, crc_ok);
        $fatal(1);
      end
      repeat (20) @(posedge sys_clock);
    end
  endtask

  // Wait for read status, collect the words and verify the returned CRC.
  task adbg_burst_read32;
    // Read address and burst length in words.
    input [31:0] addr;
    input integer nwords;
    // Word, bit and status timeout counters.
    integer        w;
    integer        b;
    integer        wait_cnt;
    // Accumulate the expected CRC separately from the received bits.
    reg     [31:0] crc_calc;
    reg     [31:0] crc_read;
    // Readback word and serial samples.
    reg     [31:0] word_tmp;
    reg            dummy;
    reg            tdo_bit;
    begin
      // Issue the read command before polling target status.
      adbg_burst_cmd(OPCODE_BREAD32, addr, nwords[15:0]);
      jtag_tick(1'b1, 1'b0, dummy);  // Select-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Capture-DR
      jtag_tick(1'b0, 1'b0, dummy);  // Shift-DR
      // Wait for status '1' bit
      tdo_bit  = 1'b0;
      wait_cnt = 0;
      while (tdo_bit !== 1'b1 && wait_cnt < 128) begin
        // Poll the target until the first read word is ready.
        jtag_tick(1'b0, 1'b0, tdo_bit);
        wait_cnt = wait_cnt + 1;
      end
      if (tdo_bit !== 1'b1) begin
        $display("FAIL [or1k/axi4]: Timeout waiting for read status bit at 0x%08x", addr);
        $fatal(1);
      end
      crc_calc = 32'hffff_ffff;
      for (w = 0; w < nwords; w = w + 1) begin
        word_tmp = 32'h0;
        for (b = 0; b < 32; b = b + 1) begin
          // Shift one bit into the current read word.
          jtag_tick(1'b0, 1'b0, tdo_bit);
          word_tmp[b] = tdo_bit;
        end
        rd_buf[w] = word_tmp;
        crc_calc  = adbg_crc32(crc_calc, word_tmp, 32);
      end
      crc_read = 32'h0;
      for (b = 0; b < 32; b = b + 1) begin
        // Leave Shift-DR as the final CRC bit is sampled.
        jtag_tick((b == 31), 1'b0, tdo_bit);
        crc_read[b] = tdo_bit;
      end
      jtag_tick(1'b1, 1'b0, dummy);  // Update-DR
      jtag_tick(1'b0, 1'b0, dummy);  // RTI
      if (crc_read !== crc_calc) begin
        $display("FAIL [or1k/axi4]: Read CRC mismatch calc=0x%08x read=0x%08x", crc_calc, crc_read);
        $fatal(1);
      end
    end
  endtask

  // Release reset and check burst and single-word debug transfers.
  initial begin : p_debug_bursts
    sys_reset = 1'b1;
    repeat (10) @(posedge sys_clock);
    sys_reset = 1'b0;
    repeat (10) @(posedge sys_clock);

    jtag_reset_to_rti();
    jtag_ir_scan(OPCODE_IR_DEBUG);
    adbg_select_module(DC_BUS);

    // Test 1: 4-word 32-bit burst write & readback
    wr_buf[0] = 32'h1234_5678;
    wr_buf[1] = 32'h9ABC_DEF0;
    wr_buf[2] = 32'hA5A5_5A5A;
    wr_buf[3] = 32'hDEAD_BEEF;
    adbg_burst_write32(32'h0000_0010, 4);
    adbg_burst_read32(32'h0000_0010, 4);
    for (idx = 0; idx < 4; idx = idx + 1) begin
      if (rd_buf[idx] !== wr_buf[idx]) begin
        $display("FAIL [or1k/axi4]: Burst word %0d mismatch exp=0x%08x got=0x%08x", idx, wr_buf[idx], rd_buf[idx]);
        $fatal(1);
      end
    end

    // Test 2: Single-word write & readback at different address
    wr_buf[0] = 32'hCAFE_1234;
    adbg_burst_write32(32'h0000_0040, 1);
    adbg_burst_read32(32'h0000_0040, 1);
    if (rd_buf[0] !== wr_buf[0]) begin
      $display("FAIL [or1k/axi4]: Single word mismatch exp=0x%08x got=0x%08x", wr_buf[0], rd_buf[0]);
      $fatal(1);
    end

    $display("PASS [tasks/pu/or1k/axi4]: 4-word burst + single R/W + CRC32 verified");
    $finish;
  end
endmodule
