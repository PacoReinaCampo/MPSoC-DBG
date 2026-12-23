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
//              AMBA4 AHB-Lite Bus Interface                                  //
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

// Exercise the AHB4 memory path through the debug interconnect.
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
  logic        mam_hsel;
  logic        mam_hwrite;
  logic        mam_hmastlock;
  logic        mam_hready;
  logic        mam_hresp;
  logic [31:0] mam_haddr;
  logic [31:0] mam_hwdata;
  logic [31:0] mam_hrdata;
  logic [ 2:0] mam_hsize;
  logic [ 2:0] mam_hburst;
  logic [ 3:0] mam_hprot;
  logic [ 1:0] mam_htrans;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic        out_hsel;
  logic        out_hwrite;
  logic        out_hmastlock;
  logic        out_hready;
  logic        out_hresp;
  logic [31:0] out_haddr;
  logic [31:0] out_hwdata;
  logic [31:0] out_hrdata;
  logic [ 2:0] out_hsize;
  logic [ 2:0] out_hburst;
  logic [ 3:0] out_hprot;
  logic [ 1:0] out_htrans;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_ahb4 #(
    .XLEN      (32),
    .PLEN      (32),
    .REGIONS   (1),
    .BASE_ADDR0(0),
    .MEM_SIZE0 (1024)
  ) u_mam (
    .clk_i           (clk),
    .rst_i           (rst),
    .debug_in        (mam_in),
    .debug_out       (mam_out),
    .debug_in_ready  (mam_in_ready),
    .debug_out_ready (mam_out_ready),
    .id              (16'h0001),
    .ahb4_hsel_o     (mam_hsel),
    .ahb4_haddr_o    (mam_haddr),
    .ahb4_hwdata_o   (mam_hwdata),
    .ahb4_hrdata_i   (mam_hrdata),
    .ahb4_hwrite_o   (mam_hwrite),
    .ahb4_hsize_o    (mam_hsize),
    .ahb4_hburst_o   (mam_hburst),
    .ahb4_hprot_o    (mam_hprot),
    .ahb4_htrans_o   (mam_htrans),
    .ahb4_hmastlock_o(mam_hmastlock),
    .ahb4_hready_i   (mam_hready),
    .ahb4_hresp_i    (mam_hresp)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_ahb4 #(
    .PLEN     (32),
    .XLEN     (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .ahb4_in_clk_i       (clk),
    .ahb4_in_rst_i       (rst),
    .ahb4_in_hsel_i      (1'b0),
    .ahb4_in_haddr_i     (32'h0),
    .ahb4_in_hwdata_i    (32'h0),
    .ahb4_in_hrdata_o    (),
    .ahb4_in_hwrite_i    (1'b0),
    .ahb4_in_hsize_i     (3'h0),
    .ahb4_in_hburst_i    (3'h0),
    .ahb4_in_hprot_i     (4'h0),
    .ahb4_in_htrans_i    (2'h0),
    .ahb4_in_hmastlock_i (1'b0),
    .ahb4_in_hready_o    (),
    .ahb4_in_hresp_o     (),
    .ahb4_out_clk_i      (out_clk),
    .ahb4_out_rst_i      (out_rst),
    .ahb4_out_hsel_i     (out_hsel),
    .ahb4_out_haddr_i    (out_haddr),
    .ahb4_out_hwdata_i   (out_hwdata),
    .ahb4_out_hrdata_o   (out_hrdata),
    .ahb4_out_hwrite_i   (out_hwrite),
    .ahb4_out_hsize_i    (out_hsize),
    .ahb4_out_hburst_i   (out_hburst),
    .ahb4_out_hprot_i    (out_hprot),
    .ahb4_out_htrans_i   (out_htrans),
    .ahb4_out_hmastlock_i(out_hmastlock),
    .ahb4_out_hready_o   (out_hready),
    .ahb4_out_hresp_o    (out_hresp),
    .ahb4_mam_hsel_o     (mam_hsel),
    .ahb4_mam_haddr_o    (mam_haddr),
    .ahb4_mam_hwdata_o   (mam_hwdata),
    .ahb4_mam_hrdata_i   (mam_hrdata),
    .ahb4_mam_hwrite_o   (mam_hwrite),
    .ahb4_mam_hsize_o    (mam_hsize),
    .ahb4_mam_hburst_o   (mam_hburst),
    .ahb4_mam_hprot_o    (mam_hprot),
    .ahb4_mam_htrans_o   (mam_htrans),
    .ahb4_mam_hmastlock_o(mam_hmastlock),
    .ahb4_mam_hready_i   (mam_hready),
    .ahb4_mam_hresp_i    (mam_hresp)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_ahb4 u_ram (
    .ahb4_clk_i      (out_clk),
    .ahb4_rstn_i     (~out_rst),
    .ahb4_hsel_i     (out_hsel),
    .ahb4_haddr_i    (out_haddr),
    .ahb4_hwdata_i   (out_hwdata),
    .ahb4_hrdata_o   (out_hrdata),
    .ahb4_hwrite_i   (out_hwrite),
    .ahb4_hsize_i    (out_hsize),
    .ahb4_hburst_i   (out_hburst),
    .ahb4_hprot_i    (out_hprot),
    .ahb4_htrans_i   (out_htrans),
    .ahb4_hmastlock_i(out_hmastlock),
    .ahb4_hready_o   (out_hready),
    .ahb4_hresp_o    (out_hresp)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_ahb4 #(
    .XLEN(32)
  ) u_uart (
    .clk             (clk),
    .rst             (rst),
    .debug_in        (uart_in),
    .debug_out       (uart_out),
    .debug_in_ready  (uart_in_ready),
    .debug_out_ready (uart_out_ready),
    .id              (16'h0002),
    .irq             (),
    .ahb4_hsel_i     (1'b0),
    .ahb4_haddr_i    (16'h0),
    .ahb4_hwdata_i   (32'h0),
    .ahb4_hrdata_o   (),
    .ahb4_hwrite_i   (1'b0),
    .ahb4_hsize_i    (3'h0),
    .ahb4_hburst_i   (3'h0),
    .ahb4_hprot_i    (4'h0),
    .ahb4_htrans_i   (2'h0),
    .ahb4_hmastlock_i(1'b0),
    .ahb4_hready_i   (1'b1),
    .ahb4_hready_o   (),
    .ahb4_hresp_o    ()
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
      if (!mam_out.valid) $fatal(1, "FAIL [soc/ahb4]: MAM DII timeout");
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
      if (!uart_out.valid) $fatal(1, "FAIL [soc/ahb4]: UART DII timeout");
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
    if (r3 !== 16'h0020) $fatal(1, "FAIL [soc/ahb4]: MAM DATA_WIDTH got 0x%04x exp 0x0020", r3);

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
      $fatal(1, "FAIL [soc/ahb4]: MAM burst read mismatch 0x%04x%04x 0x%04x%04x", r3, r4, r5, r6);

    // 4. DEM-UART RegAccess read MOD_TYPE (0x0001 -> 0x0002)
    send_uart_flit(16'h0002, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0001, 1'b1);
    recv_uart_flit(r0, l0);
    recv_uart_flit(r1, l0);
    recv_uart_flit(r2, l0);
    recv_uart_flit(r3, l0);
    if (r3 !== 16'h0002) $fatal(1, "FAIL [soc/ahb4]: DEM-UART MOD_TYPE got 0x%04x exp 0x0002", r3);

    $display("PASS [tasks/soc/ahb4]: OSD MAM + Adapter + RAM + DEM-UART verified");
    $finish;
  end
endmodule
