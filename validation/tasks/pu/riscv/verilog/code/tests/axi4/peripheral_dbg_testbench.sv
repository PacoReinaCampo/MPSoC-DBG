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
  // Processor grid dimensions and interface widths.
  localparam X = 1;
  localparam Y = 1;
  localparam Z = 1;
  localparam CORES_PER_TILE = 1;
  localparam ADDR_WIDTH = 32;
  localparam DATA_WIDTH = 32;
  localparam CPU_ADDR_WIDTH = 32;
  localparam CPU_DATA_WIDTH = 32;
  localparam DATAREG_LEN = 64;

  // Scan instructions, module selection, CRC and test clock timing.
  localparam [3:0] OPCODE_IR_DEBUG = 4'b1000;
  localparam [1:0] DC_BUS = 2'd0;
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
  wire        jtag_tap_tdo;
  wire        jtag_tap_shift_dr;
  wire        jtag_tap_pause_dr;
  wire        jtag_tap_update_dr;
  wire        jtag_tap_capture_dr;
  wire        dbg_if_tdo;
  wire        dbg_if_select;
  // Memory bus signals between the debug unit and the test RAM.
  wire [ 3:0] dbg_awid;
  wire [ 3:0] dbg_awcache;
  wire [ 3:0] dbg_awqos;
  wire [ 3:0] dbg_wstrb;
  wire [ 3:0] dbg_bid;
  wire [ 3:0] dbg_arid;
  wire [ 3:0] dbg_arcache;
  wire [ 3:0] dbg_arqos;
  wire [ 3:0] dbg_rid;
  wire [31:0] dbg_awaddr;
  wire [31:0] dbg_wdata;
  wire [31:0] dbg_araddr;
  wire [31:0] dbg_rdata;
  wire [ 7:0] dbg_awlen;
  wire [ 7:0] dbg_arlen;
  wire [ 2:0] dbg_awsize;
  wire [ 2:0] dbg_awprot;
  wire [ 2:0] dbg_arsize;
  wire [ 2:0] dbg_arprot;
  wire [ 1:0] dbg_awburst;
  wire [ 1:0] dbg_bresp;
  wire [ 1:0] dbg_arburst;
  wire [ 1:0] dbg_rresp;
  wire        dbg_awlock;
  wire        dbg_awvalid;
  wire        dbg_awready;
  wire        dbg_wlast;
  wire        dbg_wvalid;
  wire        dbg_wready;
  wire        dbg_bvalid;
  wire        dbg_bready;
  wire        dbg_arlock;
  wire        dbg_arvalid;
  wire        dbg_arready;
  wire        dbg_rlast;
  wire        dbg_rvalid;
  wire        dbg_rready;

  // Processor debug connections and response signals.
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_ADDR_WIDTH-1:0] cpu_addr_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_i;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_bp_i;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_stall_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_stb_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_we_o;
  logic [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_ack_i;

  assign cpu_data_i = '0;
  assign cpu_bp_i   = '0;
  assign cpu_ack_i  = '1;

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
  peripheral_dbg_pu_riscv_top_axi4 #(
    .X             (X),
    .Y             (Y),
    .Z             (Z),
    .CORES_PER_TILE(CORES_PER_TILE),
    .ADDR_WIDTH    (ADDR_WIDTH),
    .DATA_WIDTH    (DATA_WIDTH),
    .CPU_ADDR_WIDTH(CPU_ADDR_WIDTH),
    .CPU_DATA_WIDTH(CPU_DATA_WIDTH),
    .DATAREG_LEN   (DATAREG_LEN)
  ) u_dut (
    .tck_i         (tck_pad_i),
    .tdi_i         (jtag_tap_tdo),
    .tdo_o         (dbg_if_tdo),
    .tlr_i         (sys_reset),
    .shift_dr_i    (jtag_tap_shift_dr),
    .pause_dr_i    (jtag_tap_pause_dr),
    .update_dr_i   (jtag_tap_update_dr),
    .capture_dr_i  (jtag_tap_capture_dr),
    .debug_select_i(dbg_if_select),
    .aclk          (sys_clock),
    .areset_n      (~sys_reset),
    .dbg_awid      (dbg_awid),
    .dbg_awaddr    (dbg_awaddr),
    .dbg_awlen     (dbg_awlen),
    .dbg_awsize    (dbg_awsize),
    .dbg_awburst   (dbg_awburst),
    .dbg_awlock    (dbg_awlock),
    .dbg_awcache   (dbg_awcache),
    .dbg_awprot    (dbg_awprot),
    .dbg_awqos     (dbg_awqos),
    .dbg_awvalid   (dbg_awvalid),
    .dbg_awready   (dbg_awready),
    .dbg_wdata     (dbg_wdata),
    .dbg_wstrb     (dbg_wstrb),
    .dbg_wlast     (dbg_wlast),
    .dbg_wvalid    (dbg_wvalid),
    .dbg_wready    (dbg_wready),
    .dbg_bid       (dbg_bid),
    .dbg_bresp     (dbg_bresp),
    .dbg_bvalid    (dbg_bvalid),
    .dbg_bready    (dbg_bready),
    .dbg_arid      (dbg_arid),
    .dbg_araddr    (dbg_araddr),
    .dbg_arlen     (dbg_arlen),
    .dbg_arsize    (dbg_arsize),
    .dbg_arburst   (dbg_arburst),
    .dbg_arlock    (dbg_arlock),
    .dbg_arcache   (dbg_arcache),
    .dbg_arprot    (dbg_arprot),
    .dbg_arqos     (dbg_arqos),
    .dbg_arvalid   (dbg_arvalid),
    .dbg_arready   (dbg_arready),
    .dbg_rid       (dbg_rid),
    .dbg_rdata     (dbg_rdata),
    .dbg_rresp     (dbg_rresp),
    .dbg_rlast     (dbg_rlast),
    .dbg_rvalid    (dbg_rvalid),
    .dbg_rready    (dbg_rready),
    .jsp_aclk      (sys_clock),
    .jsp_areset_n  (~sys_reset),
    .jsp_awid      (4'h0),
    .jsp_awaddr    (3'h0),
    .jsp_awvalid   (1'b0),
    .jsp_awready   (),
    .jsp_wdata     (8'h0),
    .jsp_wstrb     (1'b0),
    .jsp_wlast     (1'b0),
    .jsp_wvalid    (1'b0),
    .jsp_wready    (),
    .jsp_bid       (),
    .jsp_bresp     (),
    .jsp_bvalid    (),
    .jsp_bready    (1'b0),
    .jsp_arid      (4'h0),
    .jsp_araddr    (3'h0),
    .jsp_arvalid   (1'b0),
    .jsp_arready   (),
    .jsp_rid       (),
    .jsp_rdata     (),
    .jsp_rresp     (),
    .jsp_rlast     (),
    .jsp_rvalid    (),
    .jsp_rready    (1'b0),
    .int_o         (),
    .cpu_clk_i     (sys_clock),
    .cpu_rstn_i    (~sys_reset),
    .cpu_addr_o    (cpu_addr_o),
    .cpu_data_i    (cpu_data_i),
    .cpu_data_o    (cpu_data_o),
    .cpu_bp_i      (cpu_bp_i),
    .cpu_stall_o   (cpu_stall_o),
    .cpu_stb_o     (cpu_stb_o),
    .cpu_we_o      (cpu_we_o),
    .cpu_ack_i     (cpu_ack_i)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_axi4 u_ram (
    .axi4_aclk_i   (sys_clock),
    .axi4_aresetn_i(~sys_reset),
    .axi4_awid_i   (dbg_awid),
    .axi4_awaddr_i (dbg_awaddr),
    .axi4_awlen_i  (dbg_awlen),
    .axi4_awsize_i (dbg_awsize),
    .axi4_awburst_i(dbg_awburst),
    .axi4_awlock_i (dbg_awlock),
    .axi4_awcache_i(dbg_awcache),
    .axi4_awprot_i (dbg_awprot),
    .axi4_awqos_i  (dbg_awqos),
    .axi4_awvalid_i(dbg_awvalid),
    .axi4_awready_o(dbg_awready),
    .axi4_wdata_i  (dbg_wdata),
    .axi4_wstrb_i  (dbg_wstrb),
    .axi4_wlast_i  (dbg_wlast),
    .axi4_wvalid_i (dbg_wvalid),
    .axi4_wready_o (dbg_wready),
    .axi4_bid_o    (dbg_bid),
    .axi4_bresp_o  (dbg_bresp),
    .axi4_bvalid_o (dbg_bvalid),
    .axi4_bready_i (dbg_bready),
    .axi4_arid_i   (dbg_arid),
    .axi4_araddr_i (dbg_araddr),
    .axi4_arlen_i  (dbg_arlen),
    .axi4_arsize_i (dbg_arsize),
    .axi4_arburst_i(dbg_arburst),
    .axi4_arlock_i (dbg_arlock),
    .axi4_arcache_i(dbg_arcache),
    .axi4_arprot_i (dbg_arprot),
    .axi4_arqos_i  (dbg_arqos),
    .axi4_arvalid_i(dbg_arvalid),
    .axi4_arready_o(dbg_arready),
    .axi4_rid_o    (dbg_rid),
    .axi4_rdata_o  (dbg_rdata),
    .axi4_rresp_o  (dbg_rresp),
    .axi4_rlast_o  (dbg_rlast),
    .axi4_rvalid_o (dbg_rvalid),
    .axi4_rready_i (dbg_rready)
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

  // Reset the TAP, load the debug instruction and select the bus module.
  task jtag_init_debug;
    // Scan index, discarded TDO bits and module selection.
    integer       k;
    reg           dummy;
    reg     [2:0] sel;
    begin
      for (k = 0; k < 6; k = k + 1) jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      // IR scan DEBUG = 4'b1000
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      for (k = 0; k < 4; k = k + 1) jtag_tick((k == 3), OPCODE_IR_DEBUG[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      // DR select DC_BUS = 2'b00
      sel = {1'b1, DC_BUS};
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      for (k = 0; k < 3; k = k + 1) jtag_tick((k == 2), sel[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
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
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      for (k = 0; k < 53; k = k + 1) jtag_tick((k == 52), cmd_bits[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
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
      // Enter Shift-DR to transmit the payload.
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      jtag_tick(1'b0, 1'b1, dummy);
      crc = 32'hffff_ffff;
      for (w = 0; w < nwords; w = w + 1) begin
        crc = adbg_crc32(crc, wr_buf[w], 32);
        for (b = 0; b < 32; b = b + 1) jtag_tick(1'b0, wr_buf[w][b], dummy);
      end
      for (b = 0; b < 32; b = b + 1) jtag_tick(1'b0, crc[b], dummy);
      // Check the target CRC response on exit from Shift-DR.
      jtag_tick(1'b1, 1'b0, crc_ok);
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      if (crc_ok !== 1'b1) begin
        $display("FAIL [riscv/axi4]: Write CRC mismatch at 0x%08x", addr);
        $fatal(1);
      end
      #400;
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
      // Enter Shift-DR to receive status and data.
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      tdo_bit  = 1'b0;
      wait_cnt = 0;
      while (tdo_bit !== 1'b1 && wait_cnt < 128) begin
        // Poll the target until the first read word is ready.
        jtag_tick(1'b0, 1'b0, tdo_bit);
        wait_cnt = wait_cnt + 1;
      end
      if (tdo_bit !== 1'b1) begin
        $display("FAIL [riscv/axi4]: Timeout waiting for read status bit");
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
      jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      if (crc_read !== crc_calc) begin
        $display("FAIL [riscv/axi4]: Read CRC mismatch calc=0x%08x read=0x%08x", crc_calc, crc_read);
        $fatal(1);
      end
    end
  endtask

  // Release reset and check burst and single-word debug transfers.
  initial begin : p_debug_bursts
    sys_reset = 1'b1;
    #200;
    sys_reset = 1'b0;
    #200;

    jtag_init_debug();

    wr_buf[0] = 32'h1234_5678;
    wr_buf[1] = 32'h9ABC_DEF0;
    wr_buf[2] = 32'hA5A5_5A5A;
    wr_buf[3] = 32'hDEAD_BEEF;
    adbg_burst_write32(32'h0000_0010, 4);
    adbg_burst_read32(32'h0000_0010, 4);
    for (idx = 0; idx < 4; idx = idx + 1) begin
      if (rd_buf[idx] !== wr_buf[idx]) begin
        $display("FAIL [riscv/axi4]: Burst word %0d mismatch exp=0x%08x got=0x%08x", idx, wr_buf[idx], rd_buf[idx]);
        $fatal(1);
      end
    end

    wr_buf[0] = 32'hCAFE_1234;
    adbg_burst_write32(32'h0000_0040, 1);
    adbg_burst_read32(32'h0000_0040, 1);
    if (rd_buf[0] !== wr_buf[0]) begin
      $display("FAIL [riscv/axi4]: Single word mismatch exp=0x%08x got=0x%08x", wr_buf[0], rd_buf[0]);
      $fatal(1);
    end

    $display("PASS [tasks/pu/riscv/axi4]: 4-word burst + single R/W + CRC32 verified");
    $finish;
  end
endmodule
