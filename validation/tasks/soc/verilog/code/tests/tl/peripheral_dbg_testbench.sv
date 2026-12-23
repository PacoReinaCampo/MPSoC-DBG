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

import peripheral_dbg_soc_dii_channel_pkg::dii_flit_t;

// Exercise the TL memory path through the debug interconnect.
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
  logic [ 2:0] m_a_op;
  logic [ 2:0] m_a_par;
  logic [ 2:0] m_a_sz;
  logic [ 2:0] m_d_op;
  logic [ 2:0] m_d_sz;
  logic [ 1:0] m_d_par;
  logic [ 3:0] m_a_src;
  logic [ 3:0] m_a_msk;
  logic [ 3:0] m_d_src;
  logic [31:0] m_a_adr;
  logic [31:0] m_a_dat;
  logic [31:0] m_d_dat;
  logic        m_a_cor;
  logic        m_a_val;
  logic        m_a_rdy;
  logic        m_d_snk;
  logic        m_d_den;
  logic        m_d_cor;
  logic        m_d_val;
  logic        m_d_rdy;

  // Memory-side signals from the debug adapter.
  logic        out_clk;
  logic        out_rst;
  logic [ 2:0] o_a_op;
  logic [ 2:0] o_a_par;
  logic [ 2:0] o_a_sz;
  logic [ 2:0] o_d_op;
  logic [ 2:0] o_d_sz;
  logic [ 1:0] o_d_par;
  logic [ 3:0] o_a_src;
  logic [ 3:0] o_a_msk;
  logic [ 3:0] o_d_src;
  logic [31:0] o_a_adr;
  logic [31:0] o_a_dat;
  logic [31:0] o_d_dat;
  logic        o_a_cor;
  logic        o_a_val;
  logic        o_a_rdy;
  logic        o_d_snk;
  logic        o_d_den;
  logic        o_d_cor;
  logic        o_d_val;
  logic        o_d_rdy;

  // Generate the system clock with a fixed half period.
  always begin : p_system_clock
    #5 clk = ~clk;
  end

  // Convert debug flits into memory access requests.
  peripheral_dbg_soc_osd_mam_tl #(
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
    .tl_a_opcode_o  (m_a_op),
    .tl_a_param_o   (m_a_par),
    .tl_a_size_o    (m_a_sz),
    .tl_a_source_o  (m_a_src),
    .tl_a_address_o (m_a_adr),
    .tl_a_mask_o    (m_a_msk),
    .tl_a_data_o    (m_a_dat),
    .tl_a_corrupt_o (m_a_cor),
    .tl_a_valid_o   (m_a_val),
    .tl_a_ready_i   (m_a_rdy),
    .tl_d_opcode_i  (m_d_op),
    .tl_d_param_i   (m_d_par),
    .tl_d_size_i    (m_d_sz),
    .tl_d_source_i  (m_d_src),
    .tl_d_sink_i    (m_d_snk),
    .tl_d_denied_i  (m_d_den),
    .tl_d_data_i    (m_d_dat),
    .tl_d_corrupt_i (m_d_cor),
    .tl_d_valid_i   (m_d_val),
    .tl_d_ready_o   (m_d_rdy)
  );

  // Route memory access requests to the downstream bus.
  peripheral_dbg_soc_mam_adapter_tl #(
    .PLEN     (32),
    .XLEN     (32),
    .USE_DEBUG(1)
  ) u_adapter (
    .tl_in_clk_i       (clk),
    .tl_in_rst_i       (rst),
    .tl_in_a_opcode_i  (3'h0),
    .tl_in_a_param_i   (3'h0),
    .tl_in_a_size_i    (3'h0),
    .tl_in_a_source_i  (4'h0),
    .tl_in_a_address_i (32'h0),
    .tl_in_a_mask_i    (4'h0),
    .tl_in_a_data_i    (32'h0),
    .tl_in_a_corrupt_i (1'b0),
    .tl_in_a_valid_i   (1'b0),
    .tl_in_a_ready_o   (),
    .tl_in_d_opcode_o  (),
    .tl_in_d_param_o   (),
    .tl_in_d_size_o    (),
    .tl_in_d_source_o  (),
    .tl_in_d_sink_o    (),
    .tl_in_d_denied_o  (),
    .tl_in_d_data_o    (),
    .tl_in_d_corrupt_o (),
    .tl_in_d_valid_o   (),
    .tl_in_d_ready_i   (1'b0),
    .tl_out_clk_i      (out_clk),
    .tl_out_rst_i      (out_rst),
    .tl_out_a_opcode_i (o_a_op),
    .tl_out_a_param_i  (o_a_par),
    .tl_out_a_size_i   (o_a_sz),
    .tl_out_a_source_i (o_a_src),
    .tl_out_a_address_i(o_a_adr),
    .tl_out_a_mask_i   (o_a_msk),
    .tl_out_a_data_i   (o_a_dat),
    .tl_out_a_corrupt_i(o_a_cor),
    .tl_out_a_valid_i  (o_a_val),
    .tl_out_a_ready_o  (o_a_rdy),
    .tl_out_d_opcode_o (o_d_op),
    .tl_out_d_param_o  (o_d_par),
    .tl_out_d_size_o   (o_d_sz),
    .tl_out_d_source_o (o_d_src),
    .tl_out_d_sink_o   (o_d_snk),
    .tl_out_d_denied_o (o_d_den),
    .tl_out_d_data_o   (o_d_dat),
    .tl_out_d_corrupt_o(o_d_cor),
    .tl_out_d_valid_o  (o_d_val),
    .tl_out_d_ready_i  (o_d_rdy),
    .tl_mam_a_opcode_o (m_a_op),
    .tl_mam_a_param_o  (m_a_par),
    .tl_mam_a_size_o   (m_a_sz),
    .tl_mam_a_source_o (m_a_src),
    .tl_mam_a_address_o(m_a_adr),
    .tl_mam_a_mask_o   (m_a_msk),
    .tl_mam_a_data_o   (m_a_dat),
    .tl_mam_a_corrupt_o(m_a_cor),
    .tl_mam_a_valid_o  (m_a_val),
    .tl_mam_a_ready_i  (m_a_rdy),
    .tl_mam_d_opcode_i (m_d_op),
    .tl_mam_d_param_i  (m_d_par),
    .tl_mam_d_size_i   (m_d_sz),
    .tl_mam_d_source_i (m_d_src),
    .tl_mam_d_sink_i   (m_d_snk),
    .tl_mam_d_denied_i (m_d_den),
    .tl_mam_d_data_i   (m_d_dat),
    .tl_mam_d_corrupt_i(m_d_cor),
    .tl_mam_d_valid_i  (m_d_val),
    .tl_mam_d_ready_o  (m_d_rdy)
  );

  // Terminate bus transfers in the simulated memory.
  peripheral_dbg_ram_b3_tl u_ram (
    .tl_clk_i      (out_clk),
    .tl_rst_i      (out_rst),
    .tl_a_opcode_i (o_a_op),
    .tl_a_param_i  (o_a_par),
    .tl_a_size_i   (o_a_sz),
    .tl_a_source_i (o_a_src),
    .tl_a_address_i(o_a_adr),
    .tl_a_mask_i   (o_a_msk),
    .tl_a_data_i   (o_a_dat),
    .tl_a_corrupt_i(o_a_cor),
    .tl_a_valid_i  (o_a_val),
    .tl_a_ready_o  (o_a_rdy),
    .tl_d_opcode_o (o_d_op),
    .tl_d_param_o  (o_d_par),
    .tl_d_size_o   (o_d_sz),
    .tl_d_source_o (o_d_src),
    .tl_d_sink_o   (o_d_snk),
    .tl_d_denied_o (o_d_den),
    .tl_d_data_o   (o_d_dat),
    .tl_d_corrupt_o(o_d_cor),
    .tl_d_valid_o  (o_d_val),
    .tl_d_ready_i  (o_d_rdy)
  );

  // Connect the UART debug channel with its bus inputs tied off.
  peripheral_dbg_soc_osd_dem_uart_tl #(
    .DW(32),
    .AW(16)
  ) u_uart (
    .clk            (clk),
    .rst            (rst),
    .debug_in       (uart_in),
    .debug_out      (uart_out),
    .debug_in_ready (uart_in_ready),
    .debug_out_ready(uart_out_ready),
    .id             (16'h0002),
    .irq            (),
    .tl_a_opcode_i  (3'h0),
    .tl_a_param_i   (3'h0),
    .tl_a_size_i    (3'h0),
    .tl_a_source_i  (4'h0),
    .tl_a_address_i (16'h0),
    .tl_a_mask_i    (4'h0),
    .tl_a_data_i    (32'h0),
    .tl_a_corrupt_i (1'b0),
    .tl_a_valid_i   (1'b0),
    .tl_a_ready_o   (),
    .tl_d_opcode_o  (),
    .tl_d_param_o   (),
    .tl_d_size_o    (),
    .tl_d_source_o  (),
    .tl_d_sink_o    (),
    .tl_d_denied_o  (),
    .tl_d_data_o    (),
    .tl_d_corrupt_o (),
    .tl_d_valid_o   (),
    .tl_d_ready_i   (1'b0)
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
      if (!mam_out.valid) $fatal(1, "FAIL [soc/tl]: MAM DII timeout");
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
      if (!uart_out.valid) $fatal(1, "FAIL [soc/tl]: UART DII timeout");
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
    if (r3 !== 16'h0020) $fatal(1, "FAIL [soc/tl]: MAM DATA_WIDTH got 0x%04x exp 0x0020", r3);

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
      $fatal(1, "FAIL [soc/tl]: MAM burst read mismatch 0x%04x%04x 0x%04x%04x", r3, r4, r5, r6);

    // 4. DEM-UART RegAccess read MOD_TYPE (0x0001 -> 0x0002)
    send_uart_flit(16'h0002, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0000, 1'b0);
    send_uart_flit(16'h0001, 1'b1);
    recv_uart_flit(r0, l0);
    recv_uart_flit(r1, l0);
    recv_uart_flit(r2, l0);
    recv_uart_flit(r3, l0);
    if (r3 !== 16'h0002) $fatal(1, "FAIL [soc/tl]: DEM-UART MOD_TYPE got 0x%04x exp 0x0002", r3);

    $display("PASS [tasks/soc/tl]: OSD MAM + Adapter + RAM + DEM-UART verified");
    $finish;
  end
endmodule
