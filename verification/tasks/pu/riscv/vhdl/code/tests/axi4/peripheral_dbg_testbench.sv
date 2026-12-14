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

module peripheral_dbg_testbench;
  localparam X              = 1;
  localparam Y              = 1;
  localparam Z              = 1;
  localparam CORES_PER_TILE = 1;
  localparam ADDR_WIDTH     = 32;
  localparam DATA_WIDTH     = 32;
  localparam CPU_ADDR_WIDTH = 32;
  localparam CPU_DATA_WIDTH = 32;
  localparam DATAREG_LEN    = 64;

  localparam [3:0]  IR_DEBUG      = 4'b1000;
  localparam [1:0]  DC_BUS        = 2'd0;
  localparam [3:0]  CMD_BWRITE32  = 4'h3;
  localparam [3:0]  CMD_BREAD32   = 4'h7;
  localparam [31:0] ADBG_CRC_POLY = 32'hedb88320;
  localparam        TCK_HALF      = 50;

  reg  sys_clock = 1'b0;
  reg  sys_reset = 1'b1;
  reg  tck_pad_i = 1'b0;
  reg  tms_pad_i = 1'b1;
  reg  tdi_pad_i = 1'b0;
  wire tdo_pad_o;

  wire jtag_tap_tdo, jtag_tap_shift_dr, jtag_tap_pause_dr, jtag_tap_update_dr, jtag_tap_capture_dr;
  wire dbg_if_tdo, dbg_if_select;
  wire [ 3:0] dbg_AWID, dbg_AWCACHE, dbg_AWQOS, dbg_WSTRB, dbg_BID;
  wire [ 3:0] dbg_ARID, dbg_ARCACHE, dbg_ARQOS, dbg_RID;
  wire [31:0] dbg_AWADDR, dbg_WDATA, dbg_ARADDR, dbg_RDATA;
  wire [ 7:0] dbg_AWLEN, dbg_ARLEN;
  wire [ 2:0] dbg_AWSIZE, dbg_AWPROT, dbg_ARSIZE, dbg_ARPROT;
  wire [ 1:0] dbg_AWBURST, dbg_BRESP, dbg_ARBURST, dbg_RRESP;
  wire        dbg_AWLOCK, dbg_AWVALID, dbg_AWREADY, dbg_WLAST, dbg_WVALID, dbg_WREADY;
  wire        dbg_BVALID, dbg_BREADY, dbg_ARLOCK, dbg_ARVALID, dbg_ARREADY;
  wire        dbg_RLAST, dbg_RVALID, dbg_RREADY;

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

  always #10 sys_clock = ~sys_clock;

  tap_top u_tap (
    .tdo_pad_o(tdo_pad_o), .tms_pad_i(tms_pad_i), .tck_pad_i(tck_pad_i),
    .trst_pad_i(sys_reset), .tdi_pad_i(tdi_pad_i), .tdo_padoe_o(),
    .tdo_o(jtag_tap_tdo),
    .shift_dr_o(jtag_tap_shift_dr), .pause_dr_o(jtag_tap_pause_dr),
    .update_dr_o(jtag_tap_update_dr), .capture_dr_o(jtag_tap_capture_dr),
    .extest_select_o(), .sample_preload_select_o(), .mbist_select_o(),
    .debug_select_o(dbg_if_select),
    .bs_chain_tdi_i(1'b0), .mbist_tdi_i(1'b0), .debug_tdi_i(dbg_if_tdo)
  );

  peripheral_dbg_pu_riscv_top_axi4 #(
    .X(X), .Y(Y), .Z(Z), .CORES_PER_TILE(CORES_PER_TILE),
    .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH),
    .CPU_ADDR_WIDTH(CPU_ADDR_WIDTH), .CPU_DATA_WIDTH(CPU_DATA_WIDTH),
    .DATAREG_LEN(DATAREG_LEN)
  ) u_dut (
    .tck_i(tck_pad_i), .tdi_i(jtag_tap_tdo), .tdo_o(dbg_if_tdo),
    .tlr_i(sys_reset), .shift_dr_i(jtag_tap_shift_dr), .pause_dr_i(jtag_tap_pause_dr),
    .update_dr_i(jtag_tap_update_dr), .capture_dr_i(jtag_tap_capture_dr),
    .debug_select_i(dbg_if_select),
    .ACLK       (sys_clock),
    .ARESETn    (~sys_reset),
    .dbg_AWID   (dbg_AWID),
    .dbg_AWADDR (dbg_AWADDR),
    .dbg_AWLEN  (dbg_AWLEN),
    .dbg_AWSIZE (dbg_AWSIZE),
    .dbg_AWBURST(dbg_AWBURST),
    .dbg_AWLOCK (dbg_AWLOCK),
    .dbg_AWCACHE(dbg_AWCACHE),
    .dbg_AWPROT (dbg_AWPROT),
    .dbg_AWQOS  (dbg_AWQOS),
    .dbg_AWVALID(dbg_AWVALID),
    .dbg_AWREADY(dbg_AWREADY),
    .dbg_WDATA  (dbg_WDATA),
    .dbg_WSTRB  (dbg_WSTRB),
    .dbg_WLAST  (dbg_WLAST),
    .dbg_WVALID (dbg_WVALID),
    .dbg_WREADY (dbg_WREADY),
    .dbg_BID    (dbg_BID),
    .dbg_BRESP  (dbg_BRESP),
    .dbg_BVALID (dbg_BVALID),
    .dbg_BREADY (dbg_BREADY),
    .dbg_ARID   (dbg_ARID),
    .dbg_ARADDR (dbg_ARADDR),
    .dbg_ARLEN  (dbg_ARLEN),
    .dbg_ARSIZE (dbg_ARSIZE),
    .dbg_ARBURST(dbg_ARBURST),
    .dbg_ARLOCK (dbg_ARLOCK),
    .dbg_ARCACHE(dbg_ARCACHE),
    .dbg_ARPROT (dbg_ARPROT),
    .dbg_ARQOS  (dbg_ARQOS),
    .dbg_ARVALID(dbg_ARVALID),
    .dbg_ARREADY(dbg_ARREADY),
    .dbg_RID    (dbg_RID),
    .dbg_RDATA  (dbg_RDATA),
    .dbg_RRESP  (dbg_RRESP),
    .dbg_RLAST  (dbg_RLAST),
    .dbg_RVALID (dbg_RVALID),
    .dbg_RREADY (dbg_RREADY),
    .jsp_ACLK   (sys_clock),
    .jsp_ARESETn(~sys_reset),
    .jsp_AWID   (4'h0),
    .jsp_AWADDR (3'h0),
    .jsp_AWVALID(1'b0),
    .jsp_AWREADY(),
    .jsp_WDATA  (8'h0),
    .jsp_WSTRB  (1'b0),
    .jsp_WLAST  (1'b0),
    .jsp_WVALID (1'b0),
    .jsp_WREADY (),
    .jsp_BID    (),
    .jsp_BRESP  (),
    .jsp_BVALID (),
    .jsp_BREADY (1'b0),
    .jsp_ARID   (4'h0),
    .jsp_ARADDR (3'h0),
    .jsp_ARVALID(1'b0),
    .jsp_ARREADY(),
    .jsp_RID    (),
    .jsp_RDATA  (),
    .jsp_RRESP  (),
    .jsp_RLAST  (),
    .jsp_RVALID (),
    .jsp_RREADY (1'b0),
    .int_o      (),
    .cpu_clk_i(sys_clock), .cpu_rstn_i(~sys_reset),
    .cpu_addr_o(cpu_addr_o), .cpu_data_i(cpu_data_i), .cpu_data_o(cpu_data_o),
    .cpu_bp_i(cpu_bp_i), .cpu_stall_o(cpu_stall_o), .cpu_stb_o(cpu_stb_o),
    .cpu_we_o(cpu_we_o), .cpu_ack_i(cpu_ack_i)
  );

  peripheral_dbg_ram_b3_axi4 ram (
    .axi4_aclk_i   (sys_clock),
    .axi4_aresetn_i(~sys_reset),
    .axi4_awid_i   (dbg_AWID),
    .axi4_awaddr_i (dbg_AWADDR),
    .axi4_awlen_i  (dbg_AWLEN),
    .axi4_awsize_i (dbg_AWSIZE),
    .axi4_awburst_i(dbg_AWBURST),
    .axi4_awlock_i (dbg_AWLOCK),
    .axi4_awcache_i(dbg_AWCACHE),
    .axi4_awprot_i (dbg_AWPROT),
    .axi4_awqos_i  (dbg_AWQOS),
    .axi4_awvalid_i(dbg_AWVALID),
    .axi4_awready_o(dbg_AWREADY),
    .axi4_wdata_i  (dbg_WDATA),
    .axi4_wstrb_i  (dbg_WSTRB),
    .axi4_wlast_i  (dbg_WLAST),
    .axi4_wvalid_i (dbg_WVALID),
    .axi4_wready_o (dbg_WREADY),
    .axi4_bid_o    (dbg_BID),
    .axi4_bresp_o  (dbg_BRESP),
    .axi4_bvalid_o (dbg_BVALID),
    .axi4_bready_i (dbg_BREADY),
    .axi4_arid_i   (dbg_ARID),
    .axi4_araddr_i (dbg_ARADDR),
    .axi4_arlen_i  (dbg_ARLEN),
    .axi4_arsize_i (dbg_ARSIZE),
    .axi4_arburst_i(dbg_ARBURST),
    .axi4_arlock_i (dbg_ARLOCK),
    .axi4_arcache_i(dbg_ARCACHE),
    .axi4_arprot_i (dbg_ARPROT),
    .axi4_arqos_i  (dbg_ARQOS),
    .axi4_arvalid_i(dbg_ARVALID),
    .axi4_arready_o(dbg_ARREADY),
    .axi4_rid_o    (dbg_RID),
    .axi4_rdata_o  (dbg_RDATA),
    .axi4_rresp_o  (dbg_RRESP),
    .axi4_rlast_o  (dbg_RLAST),
    .axi4_rvalid_o (dbg_RVALID),
    .axi4_rready_i (dbg_RREADY)
  );

  function [31:0] adbg_crc32;
    input [31:0] crc_in;
    input [31:0] data_in;
    input integer nbits;
    integer i;
    reg [31:0] c;
    reg d, fb;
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

  task jtag_tick;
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

  task jtag_init_debug;
    integer k;
    reg dummy;
    reg [2:0] sel;
    begin
      for (k = 0; k < 6; k = k + 1) jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy);
      // IR scan DEBUG = 4'b1000
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b1, 1'b0, dummy);
      jtag_tick(1'b0, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      for (k = 0; k < 4; k = k + 1) jtag_tick((k == 3), IR_DEBUG[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      // DR select DC_BUS = 2'b00
      sel = {1'b1, DC_BUS};
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      for (k = 0; k < 3; k = k + 1) jtag_tick((k == 2), sel[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
    end
  endtask

  task adbg_burst_cmd;
    input [3:0]  opcode;
    input [31:0] addr;
    input [15:0] wcnt;
    reg [52:0] cmd_bits;
    integer k;
    reg dummy;
    begin
      cmd_bits = {1'b0, opcode, addr, wcnt};
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      for (k = 0; k < 53; k = k + 1) jtag_tick((k == 52), cmd_bits[k], dummy);
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
    end
  endtask

  reg [31:0] wr_buf [0:3];
  reg [31:0] rd_buf [0:3];

  task adbg_burst_write32;
    input [31:0] addr;
    input integer nwords;
    integer w, b;
    reg [31:0] crc;
    reg dummy, crc_ok;
    begin
      adbg_burst_cmd(CMD_BWRITE32, addr, nwords[15:0]);
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      jtag_tick(1'b0, 1'b1, dummy);
      crc = 32'hffff_ffff;
      for (w = 0; w < nwords; w = w + 1) begin
        crc = adbg_crc32(crc, wr_buf[w], 32);
        for (b = 0; b < 32; b = b + 1) jtag_tick(1'b0, wr_buf[w][b], dummy);
      end
      for (b = 0; b < 32; b = b + 1) jtag_tick(1'b0, crc[b], dummy);
      jtag_tick(1'b1, 1'b0, crc_ok);
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      if (crc_ok !== 1'b1) begin
        $display("FAIL [riscv/axi4]: Write CRC mismatch at 0x%08x", addr);
        $fatal(1);
      end
      #400;
    end
  endtask

  task adbg_burst_read32;
    input [31:0] addr;
    input integer nwords;
    integer w, b, wait_cnt;
    reg [31:0] crc_calc, crc_read, word_tmp;
    reg dummy, tdo_bit;
    begin
      adbg_burst_cmd(CMD_BREAD32, addr, nwords[15:0]);
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      tdo_bit  = 1'b0;
      wait_cnt = 0;
      while (tdo_bit !== 1'b1 && wait_cnt < 128) begin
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
          jtag_tick(1'b0, 1'b0, tdo_bit);
          word_tmp[b] = tdo_bit;
        end
        rd_buf[w] = word_tmp;
        crc_calc  = adbg_crc32(crc_calc, word_tmp, 32);
      end
      crc_read = 32'h0;
      for (b = 0; b < 32; b = b + 1) begin
        jtag_tick((b == 31), 1'b0, tdo_bit);
        crc_read[b] = tdo_bit;
      end
      jtag_tick(1'b1, 1'b0, dummy); jtag_tick(1'b0, 1'b0, dummy);
      if (crc_read !== crc_calc) begin
        $display("FAIL [riscv/axi4]: Read CRC mismatch calc=0x%08x read=0x%08x", crc_calc, crc_read);
        $fatal(1);
      end
    end
  endtask

  integer idx;

  initial begin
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
