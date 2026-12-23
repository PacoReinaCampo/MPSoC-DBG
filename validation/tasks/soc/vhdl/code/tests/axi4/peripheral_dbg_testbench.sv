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

import peripheral_dbg_soc_dii_channel_pkg::dii_flit_t;

// Exercise the AXI4 memory path through the debug interconnect.
module peripheral_dbg_testbench;
  // System timing and reset.
  reg clk = 1'b0;
  reg rst = 1'b1;

  // Memory access debug packets.
  dii_flit_t mam_in;
  dii_flit_t mam_out;
  // Memory access channel backpressure.
  logic      mam_in_ready;
  logic      mam_out_ready;

  // UART debug packets.
  dii_flit_t uart_in;
  dii_flit_t uart_out;
  // UART channel backpressure.
  logic      uart_in_ready;
  logic      uart_out_ready;

  // Response flits and packet boundary status.
  reg [15:0] r0;
  reg [15:0] r1;
  reg [15:0] r2;
  reg [15:0] r3;
  reg [15:0] r4;
  reg [15:0] r5;
  reg [15:0] r6;
  reg        l0;

  // Memory access channel between the debug module and its adapter.
  logic [ 3:0] m_awid;
  logic [ 3:0] m_awcache;
  logic [ 3:0] m_awqos;
  logic [ 3:0] m_wstrb;
  logic [ 3:0] m_bid;
  logic [ 3:0] m_arid;
  logic [ 3:0] m_arcache;
  logic [ 3:0] m_arqos;
  logic [ 3:0] m_rid;
  logic [31:0] m_awaddr;
  logic [31:0] m_wdata;
  logic [31:0] m_araddr;
  logic [31:0] m_rdata;
  logic [ 7:0] m_awlen;
  logic [ 7:0] m_arlen;
  logic [ 2:0] m_awsize;
  logic [ 2:0] m_awprot;
  logic [ 2:0] m_arsize;
  logic [ 2:0] m_arprot;
  logic [ 1:0] m_awburst;
  logic [ 1:0] m_bresp;
  logic [ 1:0] m_arburst;
  logic [ 1:0] m_rresp;
  logic        m_awlock;
  logic        m_awvalid;
  logic        m_awready;
  logic        m_wlast;
  logic        m_wvalid;
  logic        m_wready;
  logic        m_bvalid;
  logic        m_bready;
  logic        m_arlock;
  logic        m_arvalid;
  logic        m_arready;
  logic        m_rlast;
  logic        m_rvalid;
  logic        m_rready;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic [ 3:0] o_awid;
  logic [ 3:0] o_awcache;
  logic [ 3:0] o_awqos;
  logic [ 3:0] o_wstrb;
  logic [ 3:0] o_bid;
  logic [ 3:0] o_arid;
  logic [ 3:0] o_arcache;
  logic [ 3:0] o_arqos;
  logic [ 3:0] o_rid;
  logic [31:0] o_awaddr;
  logic [31:0] o_wdata;
  logic [31:0] o_araddr;
  logic [31:0] o_rdata;
  logic [ 7:0] o_awlen;
  logic [ 7:0] o_arlen;
  logic [ 2:0] o_awsize;
  logic [ 2:0] o_awprot;
  logic [ 2:0] o_arsize;
  logic [ 2:0] o_arprot;
  logic [ 1:0] o_awburst;
  logic [ 1:0] o_bresp;
  logic [ 1:0] o_arburst;
  logic [ 1:0] o_rresp;
  logic        o_awlock;
  logic        o_awvalid;
  logic        o_awready;
  logic        o_wlast;
  logic        o_wvalid;
  logic        o_wready;
  logic        o_bvalid;
  logic        o_bready;
  logic        o_arlock;
  logic        o_arvalid;
  logic        o_arready;
  logic        o_rlast;
  logic        o_rvalid;
  logic        o_rready;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_axi4 #(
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
    .axi4_awid_o    (m_awid),
    .axi4_awaddr_o  (m_awaddr),
    .axi4_awlen_o   (m_awlen),
    .axi4_awsize_o  (m_awsize),
    .axi4_awburst_o (m_awburst),
    .axi4_awlock_o  (m_awlock),
    .axi4_awcache_o (m_awcache),
    .axi4_awprot_o  (m_awprot),
    .axi4_awqos_o   (m_awqos),
    .axi4_awvalid_o (m_awvalid),
    .axi4_awready_i (m_awready),
    .axi4_wdata_o   (m_wdata),
    .axi4_wstrb_o   (m_wstrb),
    .axi4_wlast_o   (m_wlast),
    .axi4_wvalid_o  (m_wvalid),
    .axi4_wready_i  (m_wready),
    .axi4_bid_i     (m_bid),
    .axi4_bresp_i   (m_bresp),
    .axi4_bvalid_i  (m_bvalid),
    .axi4_bready_o  (m_bready),
    .axi4_arid_o    (m_arid),
    .axi4_araddr_o  (m_araddr),
    .axi4_arlen_o   (m_arlen),
    .axi4_arsize_o  (m_arsize),
    .axi4_arburst_o (m_arburst),
    .axi4_arlock_o  (m_arlock),
    .axi4_arcache_o (m_arcache),
    .axi4_arprot_o  (m_arprot),
    .axi4_arqos_o   (m_arqos),
    .axi4_arvalid_o (m_arvalid),
    .axi4_arready_i (m_arready),
    .axi4_rid_i     (m_rid),
    .axi4_rdata_i   (m_rdata),
    .axi4_rresp_i   (m_rresp),
    .axi4_rlast_i   (m_rlast),
    .axi4_rvalid_i  (m_rvalid),
    .axi4_rready_o  (m_rready)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_axi4 #(
    .PLEN     (32),
    .XLEN     (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .axi4_in_clk_i     (clk),
    .axi4_in_rst_i     (rst),
    .axi4_in_awid_i    (4'h0),
    .axi4_in_awaddr_i  (32'h0),
    .axi4_in_awlen_i   (8'h0),
    .axi4_in_awsize_i  (3'h0),
    .axi4_in_awburst_i (2'h0),
    .axi4_in_awlock_i  (1'b0),
    .axi4_in_awcache_i (4'h0),
    .axi4_in_awprot_i  (3'h0),
    .axi4_in_awqos_i   (4'h0),
    .axi4_in_awvalid_i (1'b0),
    .axi4_in_awready_o (),
    .axi4_in_wdata_i   (32'h0),
    .axi4_in_wstrb_i   (4'h0),
    .axi4_in_wlast_i   (1'b0),
    .axi4_in_wvalid_i  (1'b0),
    .axi4_in_wready_o  (),
    .axi4_in_bid_o     (),
    .axi4_in_bresp_o   (),
    .axi4_in_bvalid_o  (),
    .axi4_in_bready_i  (1'b0),
    .axi4_in_arid_i    (4'h0),
    .axi4_in_araddr_i  (32'h0),
    .axi4_in_arlen_i   (8'h0),
    .axi4_in_arsize_i  (3'h0),
    .axi4_in_arburst_i (2'h0),
    .axi4_in_arlock_i  (1'b0),
    .axi4_in_arcache_i (4'h0),
    .axi4_in_arprot_i  (3'h0),
    .axi4_in_arqos_i   (4'h0),
    .axi4_in_arvalid_i (1'b0),
    .axi4_in_arready_o (),
    .axi4_in_rid_o     (),
    .axi4_in_rdata_o   (),
    .axi4_in_rresp_o   (),
    .axi4_in_rlast_o   (),
    .axi4_in_rvalid_o  (),
    .axi4_in_rready_i  (1'b0),
    .axi4_out_clk_i    (out_clk),
    .axi4_out_rst_i    (out_rst),
    .axi4_out_awid_i   (o_awid),
    .axi4_out_awaddr_i (o_awaddr),
    .axi4_out_awlen_i  (o_awlen),
    .axi4_out_awsize_i (o_awsize),
    .axi4_out_awburst_i(o_awburst),
    .axi4_out_awlock_i (o_awlock),
    .axi4_out_awcache_i(o_awcache),
    .axi4_out_awprot_i (o_awprot),
    .axi4_out_awqos_i  (o_awqos),
    .axi4_out_awvalid_i(o_awvalid),
    .axi4_out_awready_o(o_awready),
    .axi4_out_wdata_i  (o_wdata),
    .axi4_out_wstrb_i  (o_wstrb),
    .axi4_out_wlast_i  (o_wlast),
    .axi4_out_wvalid_i (o_wvalid),
    .axi4_out_wready_o (o_wready),
    .axi4_out_bid_o    (o_bid),
    .axi4_out_bresp_o  (o_bresp),
    .axi4_out_bvalid_o (o_bvalid),
    .axi4_out_bready_i (o_bready),
    .axi4_out_arid_i   (o_arid),
    .axi4_out_araddr_i (o_araddr),
    .axi4_out_arlen_i  (o_arlen),
    .axi4_out_arsize_i (o_arsize),
    .axi4_out_arburst_i(o_arburst),
    .axi4_out_arlock_i (o_arlock),
    .axi4_out_arcache_i(o_arcache),
    .axi4_out_arprot_i (o_arprot),
    .axi4_out_arqos_i  (o_arqos),
    .axi4_out_arvalid_i(o_arvalid),
    .axi4_out_arready_o(o_arready),
    .axi4_out_rid_o    (o_rid),
    .axi4_out_rdata_o  (o_rdata),
    .axi4_out_rresp_o  (o_rresp),
    .axi4_out_rlast_o  (o_rlast),
    .axi4_out_rvalid_o (o_rvalid),
    .axi4_out_rready_i (o_rready),
    .axi4_mam_awid_o   (m_awid),
    .axi4_mam_awaddr_o (m_awaddr),
    .axi4_mam_awlen_o  (m_awlen),
    .axi4_mam_awsize_o (m_awsize),
    .axi4_mam_awburst_o(m_awburst),
    .axi4_mam_awlock_o (m_awlock),
    .axi4_mam_awcache_o(m_awcache),
    .axi4_mam_awprot_o (m_awprot),
    .axi4_mam_awqos_o  (m_awqos),
    .axi4_mam_awvalid_o(m_awvalid),
    .axi4_mam_awready_i(m_awready),
    .axi4_mam_wdata_o  (m_wdata),
    .axi4_mam_wstrb_o  (m_wstrb),
    .axi4_mam_wlast_o  (m_wlast),
    .axi4_mam_wvalid_o (m_wvalid),
    .axi4_mam_wready_i (m_wready),
    .axi4_mam_bid_i    (m_bid),
    .axi4_mam_bresp_i  (m_bresp),
    .axi4_mam_bvalid_i (m_bvalid),
    .axi4_mam_bready_o (m_bready),
    .axi4_mam_arid_o   (m_arid),
    .axi4_mam_araddr_o (m_araddr),
    .axi4_mam_arlen_o  (m_arlen),
    .axi4_mam_arsize_o (m_arsize),
    .axi4_mam_arburst_o(m_arburst),
    .axi4_mam_arlock_o (m_arlock),
    .axi4_mam_arcache_o(m_arcache),
    .axi4_mam_arprot_o (m_arprot),
    .axi4_mam_arqos_o  (m_arqos),
    .axi4_mam_arvalid_o(m_arvalid),
    .axi4_mam_arready_i(m_arready),
    .axi4_mam_rid_i    (m_rid),
    .axi4_mam_rdata_i  (m_rdata),
    .axi4_mam_rresp_i  (m_rresp),
    .axi4_mam_rlast_i  (m_rlast),
    .axi4_mam_rvalid_i (m_rvalid),
    .axi4_mam_rready_o (m_rready)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_axi4 u_ram (
    .axi4_aclk_i   (out_clk),
    .axi4_aresetn_i(~out_rst),
    .axi4_awid_i   (o_awid),
    .axi4_awaddr_i (o_awaddr),
    .axi4_awlen_i  (o_awlen),
    .axi4_awsize_i (o_awsize),
    .axi4_awburst_i(o_awburst),
    .axi4_awlock_i (o_awlock),
    .axi4_awcache_i(o_awcache),
    .axi4_awprot_i (o_awprot),
    .axi4_awqos_i  (o_awqos),
    .axi4_awvalid_i(o_awvalid),
    .axi4_awready_o(o_awready),
    .axi4_wdata_i  (o_wdata),
    .axi4_wstrb_i  (o_wstrb),
    .axi4_wlast_i  (o_wlast),
    .axi4_wvalid_i (o_wvalid),
    .axi4_wready_o (o_wready),
    .axi4_bid_o    (o_bid),
    .axi4_bresp_o  (o_bresp),
    .axi4_bvalid_o (o_bvalid),
    .axi4_bready_i (o_bready),
    .axi4_arid_i   (o_arid),
    .axi4_araddr_i (o_araddr),
    .axi4_arlen_i  (o_arlen),
    .axi4_arsize_i (o_arsize),
    .axi4_arburst_i(o_arburst),
    .axi4_arlock_i (o_arlock),
    .axi4_arcache_i(o_arcache),
    .axi4_arprot_i (o_arprot),
    .axi4_arqos_i  (o_arqos),
    .axi4_arvalid_i(o_arvalid),
    .axi4_arready_o(o_arready),
    .axi4_rid_o    (o_rid),
    .axi4_rdata_o  (o_rdata),
    .axi4_rresp_o  (o_rresp),
    .axi4_rlast_o  (o_rlast),
    .axi4_rvalid_o (o_rvalid),
    .axi4_rready_i (o_rready)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_axi4 #(
    .DW (32),
    .AW (16),
    .IDW(4)
  ) u_uart (
    .clk            (clk),
    .rst            (rst),
    .debug_in       (uart_in),
    .debug_out      (uart_out),
    .debug_in_ready (uart_in_ready),
    .debug_out_ready(uart_out_ready),
    .id             (16'h0002),
    .irq            (),
    .axi4_awid_i    (4'h0),
    .axi4_awaddr_i  (16'h0),
    .axi4_awlen_i   (8'h0),
    .axi4_awsize_i  (3'h0),
    .axi4_awburst_i (2'h0),
    .axi4_awlock_i  (1'b0),
    .axi4_awcache_i (4'h0),
    .axi4_awprot_i  (3'h0),
    .axi4_awqos_i   (4'h0),
    .axi4_awvalid_i (1'b0),
    .axi4_awready_o (),
    .axi4_wdata_i   (32'h0),
    .axi4_wstrb_i   (4'h0),
    .axi4_wlast_i   (1'b0),
    .axi4_wvalid_i  (1'b0),
    .axi4_wready_o  (),
    .axi4_bid_o     (),
    .axi4_bresp_o   (),
    .axi4_bvalid_o  (),
    .axi4_bready_i  (1'b0),
    .axi4_arid_i    (4'h0),
    .axi4_araddr_i  (16'h0),
    .axi4_arlen_i   (8'h0),
    .axi4_arsize_i  (3'h0),
    .axi4_arburst_i (2'h0),
    .axi4_arlock_i  (1'b0),
    .axi4_arcache_i (4'h0),
    .axi4_arprot_i  (3'h0),
    .axi4_arqos_i   (4'h0),
    .axi4_arvalid_i (1'b0),
    .axi4_arready_o (),
    .axi4_rid_o     (),
    .axi4_rdata_o   (),
    .axi4_rresp_o   (),
    .axi4_rlast_o   (),
    .axi4_rvalid_o  (),
    .axi4_rready_i  (1'b0)
  );

  // Hold the memory access flit until the receiver is ready.
  task send_mam_flit(input [15:0] d,  // Flit payload.
                     input l  // End of packet.
                       );
    begin
      mam_in.data  = d;
      mam_in.last  = l;
      mam_in.valid = 1'b1;
      #10;
      while (!mam_in_ready) #10;
      mam_in.valid = 1'b0;
    end
  endtask

  // Capture the memory access response when valid is asserted.
  task recv_mam_flit(output [15:0] d,  // Flit payload.
                     output l  // End of packet.
                       );
    // Limit the wait for the memory access response.
    integer guard;
    begin
      mam_out_ready = 1'b1;
      guard         = 0;
      while (!mam_out.valid && guard < 200) begin
        #10;
        guard = guard + 1;
      end
      if (!mam_out.valid) $fatal(1, "FAIL [soc/axi4]: MAM DII timeout");
      d = mam_out.data;
      l = mam_out.last;
      #10;
      mam_out_ready = 1'b0;
    end
  endtask

  // Hold the UART flit until the receiver is ready.
  task send_uart_flit(input [15:0] d,  // Flit payload.
                      input l  // End of packet.
                        );
    begin
      uart_in.data  = d;
      uart_in.last  = l;
      uart_in.valid = 1'b1;
      #10;
      while (!uart_in_ready) #10;
      uart_in.valid = 1'b0;
    end
  endtask

  // Capture the UART response when valid is asserted.
  task recv_uart_flit(output [15:0] d,  // Flit payload.
                      output l  // End of packet.
                        );
    // Limit the wait for the UART response.
    integer guard;
    begin
      uart_out_ready = 1'b1;
      guard          = 0;
      while (!uart_out.valid && guard < 200) begin
        #10;
        guard = guard + 1;
      end
      if (!uart_out.valid) $fatal(1, "FAIL [soc/axi4]: UART DII timeout");
      d = uart_out.data;
      l = uart_out.last;
      #10;
      uart_out_ready = 1'b0;
    end
  endtask

  // Check register access and burst readback over the debug channels.
  initial begin : p_debug_packets
    mam_in         = '0;
    mam_out_ready  = 1'b0;
    uart_in        = '0;
    uart_out_ready = 1'b0;
    rst            = 1'b1;
    #50;
    rst = 1'b0;
    #20;

    // 1. MAM RegAccess read DATA_WIDTH (0x0200 -> 0x0020)
    send_mam_flit(16'h0001, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h0200, 1'b1);
    recv_mam_flit(r0, l0);
    recv_mam_flit(r1, l0);
    recv_mam_flit(r2, l0);
    recv_mam_flit(r3, l0);
    if (r3 !== 16'h0020) $fatal(1, "FAIL [soc/axi4]: MAM DATA_WIDTH got 0x%04x exp 0x0020", r3);

    // 2. MAM 2-word burst write (sync=1) to 0x00000010
    send_mam_flit(16'h0001, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h8000, 1'b0);
    send_mam_flit(16'hE002, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h0010, 1'b0);
    send_mam_flit(16'h1234, 1'b0);
    send_mam_flit(16'h5678, 1'b0);
    send_mam_flit(16'h9ABC, 1'b0);
    send_mam_flit(16'hDEF0, 1'b1);
    recv_mam_flit(r0, l0);
    recv_mam_flit(r1, l0);
    recv_mam_flit(r2, l0);

    // 3. MAM 2-word burst read from 0x00000010
    send_mam_flit(16'h0001, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h8000, 1'b0);
    send_mam_flit(16'h4002, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h0010, 1'b1);
    recv_mam_flit(r0, l0);
    recv_mam_flit(r1, l0);
    recv_mam_flit(r2, l0);
    recv_mam_flit(r3, l0);
    recv_mam_flit(r4, l0);
    recv_mam_flit(r5, l0);
    recv_mam_flit(r6, l0);
    if ({r3, r4} !== 32'h1234_5678 || {r5, r6} !== 32'h9ABC_DEF0)
      $fatal(1, "FAIL [soc/axi4]: MAM burst read mismatch 0x%04x%04x 0x%04x%04x", r3, r4, r5, r6);

    // 4. DEM-UART RegAccess read MOD_TYPE (0x0001 -> 0x0002)
    send_uart_flit(16'h0002, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0001, 1'b1);
    recv_uart_flit(r0, l0);
    recv_uart_flit(r1, l0);
    recv_uart_flit(r2, l0);
    recv_uart_flit(r3, l0);
    if (r3 !== 16'h0002) $fatal(1, "FAIL [soc/axi4]: DEM-UART MOD_TYPE got 0x%04x exp 0x0002", r3);

    $display("PASS [tasks/soc/axi4]: OSD MAM + Adapter + RAM + DEM-UART verified");
    $finish;
  end
endmodule
