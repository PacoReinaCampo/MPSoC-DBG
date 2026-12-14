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

import peripheral_dbg_soc_dii_channel::dii_flit;

module peripheral_dbg_testbench;
  reg clk = 1'b0;
  reg rst = 1'b1;

  dii_flit mam_in, mam_out;
  logic    mam_in_ready, mam_out_ready;

  dii_flit uart_in, uart_out;
  logic    uart_in_ready, uart_out_ready;

  always #5 clk = ~clk;

  logic        mam_psel, mam_penable, mam_pwrite, mam_pready, mam_pslverr;
  logic [31:0] mam_paddr, mam_pwdata, mam_prdata;
  logic [ 3:0] mam_pstrb;
  logic [ 2:0] mam_pprot;

  logic        out_clk, out_rst, out_psel, out_penable, out_pwrite, out_pready, out_pslverr;
  logic [31:0] out_paddr, out_pwdata, out_prdata;
  logic [ 3:0] out_pstrb;
  logic [ 2:0] out_pprot;

  peripheral_dbg_soc_osd_mam_apb4 #(
    .XLEN(32), .PLEN(32), .REGIONS(1), .BASE_ADDR0(0), .MEM_SIZE0(1024)
  ) u_mam (
    .clk_i(clk), .rst_i(rst),
    .debug_in(mam_in), .debug_out(mam_out),
    .debug_in_ready(mam_in_ready), .debug_out_ready(mam_out_ready),
    .id(16'h0001),
    .apb4_psel_o(mam_psel), .apb4_penable_o(mam_penable), .apb4_paddr_o(mam_paddr),
    .apb4_pwrite_o(mam_pwrite), .apb4_pwdata_o(mam_pwdata), .apb4_pstrb_o(mam_pstrb),
    .apb4_pprot_o(mam_pprot), .apb4_prdata_i(mam_prdata),
    .apb4_pready_i(mam_pready), .apb4_pslverr_i(mam_pslverr)
  );

  peripheral_dbg_soc_mam_adapter_apb4 #(.PLEN(32), .XLEN(32), .USE_DEBUG(1)) u_adapter (
    .apb4_in_clk_i(clk), .apb4_in_rst_i(rst),
    .apb4_in_psel_i(1'b0), .apb4_in_penable_i(1'b0), .apb4_in_paddr_i(32'h0),
    .apb4_in_pwrite_i(1'b0), .apb4_in_pwdata_i(32'h0), .apb4_in_pstrb_i(4'h0), .apb4_in_pprot_i(3'h0),
    .apb4_in_prdata_o(), .apb4_in_pready_o(), .apb4_in_pslverr_o(),
    .apb4_out_clk_i(out_clk), .apb4_out_rst_i(out_rst),
    .apb4_out_psel_i(out_psel), .apb4_out_penable_i(out_penable), .apb4_out_paddr_i(out_paddr),
    .apb4_out_pwrite_i(out_pwrite), .apb4_out_pwdata_i(out_pwdata), .apb4_out_pstrb_i(out_pstrb), .apb4_out_pprot_i(out_pprot),
    .apb4_out_prdata_o(out_prdata), .apb4_out_pready_o(out_pready), .apb4_out_pslverr_o(out_pslverr),
    .apb4_mam_psel_o(mam_psel), .apb4_mam_penable_o(mam_penable), .apb4_mam_paddr_o(mam_paddr),
    .apb4_mam_pwrite_o(mam_pwrite), .apb4_mam_pwdata_o(mam_pwdata), .apb4_mam_pstrb_o(mam_pstrb), .apb4_mam_pprot_o(mam_pprot),
    .apb4_mam_prdata_i(mam_prdata), .apb4_mam_pready_i(mam_pready), .apb4_mam_pslverr_i(mam_pslverr)
  );

  peripheral_dbg_ram_b3_apb4 u_ram (
    .apb4_pclk_i(out_clk), .apb4_presetn_i(~out_rst),
    .apb4_psel_i(out_psel), .apb4_penable_i(out_penable), .apb4_paddr_i(out_paddr),
    .apb4_pwrite_i(out_pwrite), .apb4_pwdata_i(out_pwdata), .apb4_pstrb_i(out_pstrb),
    .apb4_pprot_i(out_pprot), .apb4_prdata_o(out_prdata),
    .apb4_pready_o(out_pready), .apb4_pslverr_o(out_pslverr)
  );

  peripheral_dbg_soc_osd_dem_uart_apb4 #(.DW(32)) u_uart (
    .clk(clk), .rst(rst),
    .debug_in(uart_in), .debug_out(uart_out),
    .debug_in_ready(uart_in_ready), .debug_out_ready(uart_out_ready),
    .id(16'h0002), .irq(),
    .apb4_psel_i(1'b0), .apb4_penable_i(1'b0), .apb4_paddr_i(3'h0),
    .apb4_pwrite_i(1'b0), .apb4_pwdata_i(32'h0), .apb4_pstrb_i(4'h0), .apb4_pprot_i(3'h0),
    .apb4_prdata_o(), .apb4_pready_o(), .apb4_pslverr_o()
  );

  task send_mam_flit(input [15:0] d, input l);
    begin
      mam_in.data  = d;
      mam_in.last  = l;
      mam_in.valid = 1'b1;
      #10;
      while (!mam_in_ready) #10;
      mam_in.valid = 1'b0;
    end
  endtask

  task recv_mam_flit(output [15:0] d, output l);
    integer guard;
    begin
      mam_out_ready = 1'b1;
      guard = 0;
      while (!mam_out.valid && guard < 200) begin #10; guard = guard + 1; end
      if (!mam_out.valid) $fatal(1, "FAIL [soc/apb4]: MAM DII timeout");
      d = mam_out.data;
      l = mam_out.last;
      #10;
      mam_out_ready = 1'b0;
    end
  endtask

  task send_uart_flit(input [15:0] d, input l);
    begin
      uart_in.data  = d;
      uart_in.last  = l;
      uart_in.valid = 1'b1;
      #10;
      while (!uart_in_ready) #10;
      uart_in.valid = 1'b0;
    end
  endtask

  task recv_uart_flit(output [15:0] d, output l);
    integer guard;
    begin
      uart_out_ready = 1'b1;
      guard = 0;
      while (!uart_out.valid && guard < 200) begin #10; guard = guard + 1; end
      if (!uart_out.valid) $fatal(1, "FAIL [soc/apb4]: UART DII timeout");
      d = uart_out.data;
      l = uart_out.last;
      #10;
      uart_out_ready = 1'b0;
    end
  endtask

  reg [15:0] r0, r1, r2, r3, r4, r5, r6;
  reg        l0;

  initial begin
    mam_in = '0; mam_out_ready = 1'b0;
    uart_in = '0; uart_out_ready = 1'b0;
    rst = 1'b1; #50; rst = 1'b0; #20;

    // 1. MAM RegAccess read DATA_WIDTH (0x0200 -> 0x0020)
    send_mam_flit(16'h0001, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h0200, 1'b1);
    recv_mam_flit(r0, l0); recv_mam_flit(r1, l0); recv_mam_flit(r2, l0); recv_mam_flit(r3, l0);
    if (r3 !== 16'h0020) $fatal(1, "FAIL [soc/apb4]: MAM DATA_WIDTH got 0x%04x exp 0x0020", r3);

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
    recv_mam_flit(r0, l0); recv_mam_flit(r1, l0); recv_mam_flit(r2, l0);

    // 3. MAM 2-word burst read from 0x00000010
    send_mam_flit(16'h0001, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h8000, 1'b0);
    send_mam_flit(16'h4002, 1'b0);
    send_mam_flit(16'h0000, 1'b0);
    send_mam_flit(16'h0010, 1'b1);
    recv_mam_flit(r0, l0); recv_mam_flit(r1, l0); recv_mam_flit(r2, l0);
    recv_mam_flit(r3, l0); recv_mam_flit(r4, l0); recv_mam_flit(r5, l0); recv_mam_flit(r6, l0);
    if ({r3, r4} !== 32'h1234_5678 || {r5, r6} !== 32'h9ABC_DEF0)
      $fatal(1, "FAIL [soc/apb4]: MAM burst read mismatch 0x%04x%04x 0x%04x%04x", r3, r4, r5, r6);

    // 4. DEM-UART RegAccess read MOD_TYPE (0x0001 -> 0x0002)
    send_uart_flit(16'h0002, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0001, 1'b1);
    recv_uart_flit(r0, l0); recv_uart_flit(r1, l0); recv_uart_flit(r2, l0); recv_uart_flit(r3, l0);
    if (r3 !== 16'h0002) $fatal(1, "FAIL [soc/apb4]: DEM-UART MOD_TYPE got 0x%04x exp 0x0002", r3);

    $display("PASS [tasks/soc/apb4]: OSD MAM + Adapter + RAM + DEM-UART verified");
    $finish;
  end
endmodule
