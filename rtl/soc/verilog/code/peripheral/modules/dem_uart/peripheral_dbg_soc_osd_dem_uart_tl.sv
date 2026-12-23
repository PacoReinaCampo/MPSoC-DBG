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
module peripheral_dbg_soc_osd_dem_uart_tl #(
  // Number of data bits per bus word.
  parameter  DW       = 32,
  parameter  AW       = 16,
  parameter  SZW      = 3,
  parameter  SOURCE_W = 4,
  // Define sw.
  localparam SW       = DW / 8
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

  // TileLink-UL Channel A (Request)
  input                 tl_a_valid_i,
  output                tl_a_ready_o,
  input  [         2:0] tl_a_opcode_i,
  input  [         2:0] tl_a_param_i,
  input  [     SZW-1:0] tl_a_size_i,
  input  [SOURCE_W-1:0] tl_a_source_i,
  input  [      AW-1:0] tl_a_address_i,
  input  [      SW-1:0] tl_a_mask_i,
  input  [      DW-1:0] tl_a_data_i,
  input                 tl_a_corrupt_i,

  // TileLink-UL Channel D (Response)
  output                tl_d_valid_o,
  input                 tl_d_ready_i,
  output [         2:0] tl_d_opcode_o,
  output [         1:0] tl_d_param_o,
  output [     SZW-1:0] tl_d_size_o,
  output [SOURCE_W-1:0] tl_d_source_o,
  output                tl_d_sink_o,
  output                tl_d_denied_o,
  output [      DW-1:0] tl_d_data_o,
  output                tl_d_corrupt_o
);

  // Define TL a put full and related encodings.
  localparam logic [2:0] TL_A_PUT_FULL = 3'd0;
  localparam logic [2:0] TL_A_PUT_PARTIAL = 3'd1;
  localparam logic [2:0] TL_A_GET = 3'd4;

  // Define TL d access ack and related encodings.
  localparam logic [2:0] TL_D_ACCESS_ACK = 3'd0;
  localparam logic [2:0] TL_D_ACCESS_ACK_DATA = 3'd1;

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

  // Hold the D-channel response until accepted.
  logic                d_valid_q;
  logic [         2:0] d_opcode_q;
  logic [     SZW-1:0] d_size_q;
  logic [SOURCE_W-1:0] d_source_q;
  logic [         7:0] d_rdata_q;
  logic                d_denied_q;

  // Capture TileLink requests on the A channel.
  logic a_fire;
  logic a_is_put;
  logic a_is_get;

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

  assign tl_a_ready_o = !d_valid_q || tl_d_ready_i;
  assign a_fire       = tl_a_valid_i && tl_a_ready_o;
  assign a_is_put     = (tl_a_opcode_i == TL_A_PUT_FULL) || (tl_a_opcode_i == TL_A_PUT_PARTIAL);
  assign a_is_get     = (tl_a_opcode_i == TL_A_GET);

  assign bus_req   = a_fire && (a_is_put || a_is_get);
  assign bus_addr  = tl_a_address_i[2:0];
  assign bus_write = a_is_put && (|tl_a_mask_i);

  // Compute bus_wdata from the current inputs.
  always_comb begin : p_bus_wdata
    // Index the elements in the transfer loop.
    integer i;
    bus_wdata = tl_a_data_i[7:0];
    for (i = 0; i < SW; i = i + 1) begin
      if (tl_a_mask_i[i]) begin
        bus_wdata = tl_a_data_i[i*8+:8];
      end
    end
  end

  // Update d_valid_q, d_opcode_q on the rising edge of clk.
  always_ff @(posedge clk) begin : p_d_valid_q
    if (rst) begin
      d_valid_q  <= 1'b0;
      d_opcode_q <= TL_D_ACCESS_ACK;
      d_size_q   <= {SZW{1'b0}};
      d_source_q <= {SOURCE_W{1'b0}};
      d_rdata_q  <= 8'h00;
      d_denied_q <= 1'b0;
    end else if (a_fire) begin
      d_valid_q  <= 1'b1;
      d_opcode_q <= a_is_get ? TL_D_ACCESS_ACK_DATA : TL_D_ACCESS_ACK;
      d_size_q   <= tl_a_size_i;
      d_source_q <= tl_a_source_i;
      d_rdata_q  <= bus_rdata;
      d_denied_q <= !(a_is_put || a_is_get);
    end else if (d_valid_q && tl_d_ready_i) begin
      d_valid_q <= 1'b0;
    end
  end

  assign tl_d_valid_o   = d_valid_q;
  assign tl_d_opcode_o  = d_opcode_q;
  assign tl_d_param_o   = 2'b00;
  assign tl_d_size_o    = d_size_q;
  assign tl_d_source_o  = d_source_q;
  assign tl_d_sink_o    = 1'b0;
  assign tl_d_denied_o  = d_denied_q;
  assign tl_d_data_o    = {SW{d_rdata_q}};
  assign tl_d_corrupt_o = 1'b0;
endmodule
