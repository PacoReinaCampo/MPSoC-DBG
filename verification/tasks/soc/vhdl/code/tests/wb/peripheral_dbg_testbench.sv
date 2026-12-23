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

import peripheral_dbg_soc_dii_channel_pkg::dii_flit_t;

// Exercise the WB memory path through the debug interconnect.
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
  logic        mam_stb;
  logic        mam_cyc;
  logic        mam_ack;
  logic        mam_we;
  logic        mam_err;
  logic        mam_rty;
  logic [31:0] mam_addr;
  logic [31:0] mam_dat_o;
  logic [31:0] mam_dat_i;
  logic [ 2:0] mam_cti;
  logic [ 1:0] mam_bte;
  logic [ 3:0] mam_sel;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic        out_stb;
  logic        out_cyc;
  logic        out_ack;
  logic        out_we;
  logic        out_err;
  logic        out_rty;
  logic [31:0] out_addr;
  logic [31:0] out_dat_o;
  logic [31:0] out_dat_i;
  logic [ 2:0] out_cti;
  logic [ 1:0] out_bte;
  logic [ 3:0] out_sel;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_wb #(
    .DATA_WIDTH(32),
    .ADDR_WIDTH(32),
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
    .stb_o          (mam_stb),
    .cyc_o          (mam_cyc),
    .ack_i          (mam_ack),
    .we_o           (mam_we),
    .addr_o         (mam_addr),
    .dat_o          (mam_dat_o),
    .dat_i          (mam_dat_i),
    .cti_o          (mam_cti),
    .bte_o          (mam_bte),
    .sel_o          (mam_sel)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_wb #(
    .AW       (32),
    .DW       (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .wb_in_clk_i (clk),
    .wb_in_rst_i (rst),
    .wb_in_adr_i (32'h0),
    .wb_in_bte_i (2'b00),
    .wb_in_cti_i (3'b000),
    .wb_in_cyc_i (1'b0),
    .wb_in_dat_i (32'h0),
    .wb_in_sel_i (4'h0),
    .wb_in_stb_i (1'b0),
    .wb_in_we_i  (1'b0),
    .wb_in_ack_o (),
    .wb_in_err_o (),
    .wb_in_rty_o (),
    .wb_in_dat_o (),
    .wb_out_clk_i(out_clk),
    .wb_out_rst_i(out_rst),
    .wb_out_adr_i(out_addr),
    .wb_out_bte_i(out_bte),
    .wb_out_cti_i(out_cti),
    .wb_out_cyc_i(out_cyc),
    .wb_out_dat_i(out_dat_o),
    .wb_out_sel_i(out_sel),
    .wb_out_stb_i(out_stb),
    .wb_out_we_i (out_we),
    .wb_out_ack_o(out_ack),
    .wb_out_err_o(out_err),
    .wb_out_rty_o(out_rty),
    .wb_out_dat_o(out_dat_i),
    .wb_mam_adr_o(mam_addr),
    .wb_mam_cyc_o(mam_cyc),
    .wb_mam_dat_o(mam_dat_o),
    .wb_mam_sel_o(mam_sel),
    .wb_mam_stb_o(mam_stb),
    .wb_mam_we_o (mam_we),
    .wb_mam_cab_o(1'b0),
    .wb_mam_cti_o(mam_cti),
    .wb_mam_bte_o(mam_bte),
    .wb_mam_ack_i(mam_ack),
    .wb_mam_rty_i(mam_rty),
    .wb_mam_err_i(mam_err),
    .wb_mam_dat_i(mam_dat_i)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_wb u_ram (
    .wb_clk_i(out_clk),
    .wb_rst_i(out_rst),
    .wb_adr_i(out_addr),
    .wb_dat_i(out_dat_o),
    .wb_sel_i(out_sel),
    .wb_we_i (out_we),
    .wb_bte_i(out_bte),
    .wb_cti_i(out_cti),
    .wb_cyc_i(out_cyc),
    .wb_stb_i(out_stb),
    .wb_ack_o(out_ack),
    .wb_err_o(out_err),
    .wb_rty_o(out_rty),
    .wb_dat_o(out_dat_i)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_wb #(
    .DW(32)
  ) u_uart (
    .clk            (clk),
    .rst            (rst),
    .debug_in       (uart_in),
    .debug_out      (uart_out),
    .debug_in_ready (uart_in_ready),
    .debug_out_ready(uart_out_ready),
    .id             (16'h0002),
    .irq            (),
    .wb_adr_i       (4'h0),
    .wb_cyc_i       (1'b0),
    .wb_dat_i       (32'h0),
    .wb_sel_i       (4'h0),
    .wb_stb_i       (1'b0),
    .wb_we_i        (1'b0),
    .wb_cti_i       (3'h0),
    .wb_bte_i       (2'h0),
    .wb_ack_o       (),
    .wb_rty_o       (),
    .wb_err_o       (),
    .wb_dat_o       ()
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
      if (!mam_out.valid) $fatal(1, "FAIL [soc/wb]: MAM DII timeout");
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
      if (!uart_out.valid) $fatal(1, "FAIL [soc/wb]: UART DII timeout");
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
    if (r3 !== 16'h0020) $fatal(1, "FAIL [soc/wb]: MAM DATA_WIDTH got 0x%04x exp 0x0020", r3);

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
      $fatal(1, "FAIL [soc/wb]: MAM burst read mismatch 0x%04x%04x 0x%04x%04x", r3, r4, r5, r6);

    // 4. DEM-UART RegAccess read MOD_TYPE (0x0001 -> 0x0002)
    send_uart_flit(16'h0002, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0001, 1'b1);
    recv_uart_flit(r0, l0);
    recv_uart_flit(r1, l0);
    recv_uart_flit(r2, l0);
    recv_uart_flit(r3, l0);
    if (r3 !== 16'h0002) $fatal(1, "FAIL [soc/wb]: DEM-UART MOD_TYPE got 0x%04x exp 0x0002", r3);

    $display("PASS [tasks/soc/wb]: OSD MAM + Adapter + RAM + DEM-UART verified");
    $finish;
  end
endmodule
