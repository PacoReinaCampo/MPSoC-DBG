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
//              Debug on Chip Interface                                       //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2019 by the author(s)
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
//   Stefan Wallentowitz <stefan@wallentowitz.de>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

import peripheral_dbg_soc_dii_channel_pkg::dii_flit_t;

// Exchange debug packets with the UART.
module peripheral_dbg_soc_osd_dem_uart_apb4 #(
  // Number of data bits per bus word.
  parameter  DW = 32,
  // Define sw.
  localparam SW = DW / 8
) (
  // Clock and reset connections for the transfer logic.
  input clk,
  input rst,

  // Debug interconnect flits and backpressure.
  input  dii_flit_t debug_in,
  output dii_flit_t debug_out,
  output            debug_in_ready,
  input             debug_out_ready,

  // Module identifier used to address debug packets.
  input [15:0] id,

  // Interrupt request to the processor.
  output irq,

  // APB select, access and completion signals.
  input          apb4_psel_i,
  input          apb4_penable_i,
  input [   2:0] apb4_paddr_i,
  input          apb4_pwrite_i,
  input [DW-1:0] apb4_pwdata_i,
  input [SW-1:0] apb4_pstrb_i,
  input [   2:0] apb4_pprot_i,

  // Interface connections for apb4_prdata_o through apb4_pslverr_o.
  output [DW-1:0] apb4_prdata_o,
  output          apb4_pready_o,
  output          apb4_pslverr_o
);

  // Bus request control, addressing and transfer data.
  logic       bus_req;
  logic [2:0] bus_addr;
  logic       bus_write;
  logic [7:0] bus_wdata;
  logic       bus_ack;
  logic [7:0] bus_rdata;

  // Suppress delivery of a discarded packet.
  logic drop;

  // Flow control and payload for the transfer handshake.
  logic       out_valid;
  logic [7:0] out_char;
  logic       out_ready;

  // Flow control and payload for the transfer handshake.
  logic       in_valid;
  logic [7:0] in_char;
  logic       in_ready;

  // Connect the UART emul interface.
  peripheral_dbg_soc_osd_dem_uart u_uart_emul (
    .clk(clk),
    .rst(rst),

    .id(id),

    .debug_in       (debug_in),
    .debug_in_ready (debug_in_ready),
    .debug_out      (debug_out),
    .debug_out_ready(debug_out_ready),

    .out_valid(out_valid),
    .out_char (out_char),
    .out_ready(out_ready),

    .in_valid(in_valid),
    .in_char (in_char),
    .in_ready(in_ready),

    .drop(drop)
  );

  // Connect the 16550 interface.
  peripheral_dbg_soc_osd_dem_uart_16550 u_16550 (
    .clk(clk),
    .rst(rst),

    .out_valid(out_valid),
    .out_char (out_char),
    .out_ready(out_ready),

    .in_valid(in_valid),
    .in_char (in_char),
    .in_ready(in_ready),

    .bus_req  (bus_req),
    .bus_addr (bus_addr),
    .bus_write(bus_write),
    .bus_wdata(bus_wdata),
    .bus_ack  (bus_ack),
    .bus_rdata(bus_rdata),

    .drop(drop),

    .irq(irq)
  );

  assign bus_req   = apb4_psel_i & apb4_penable_i;
  assign bus_addr  = apb4_paddr_i;
  assign bus_write = apb4_pwrite_i & (|apb4_pstrb_i);

  // Compute bus_wdata from the current inputs.
  always_comb begin : p_bus_wdata
    // Index the elements in the transfer loop.
    integer i;
    bus_wdata = apb4_pwdata_i[7:0];
    for (i = 0; i < SW; i = i + 1) begin
      if (apb4_pstrb_i[i]) begin
        bus_wdata = apb4_pwdata_i[i*8+:8];
      end
    end
  end

  assign apb4_prdata_o  = {SW{bus_rdata}};
  assign apb4_pready_o  = bus_req ? bus_ack : 1'b1;
  assign apb4_pslverr_o = 1'b0;
endmodule
