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
module peripheral_dbg_soc_osd_dem_uart_axi4 #(
  // Number of data bits per bus word.
  parameter  DW  = 32,
  parameter  AW  = 16,
  parameter  IDW = 4,
  // Define sw.
  localparam SW  = DW / 8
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

  // AXI4 Write Address Channel
  input  [IDW-1:0] axi4_awid_i,
  input  [ AW-1:0] axi4_awaddr_i,
  input  [    7:0] axi4_awlen_i,
  input  [    2:0] axi4_awsize_i,
  input  [    1:0] axi4_awburst_i,
  input            axi4_awlock_i,
  input  [    3:0] axi4_awcache_i,
  input  [    2:0] axi4_awprot_i,
  input  [    3:0] axi4_awqos_i,
  input            axi4_awvalid_i,
  output           axi4_awready_o,

  // AXI4 Write Data Channel
  input  [DW-1:0] axi4_wdata_i,
  input  [SW-1:0] axi4_wstrb_i,
  input           axi4_wlast_i,
  input           axi4_wvalid_i,
  output          axi4_wready_o,

  // AXI4 Write Response Channel
  output [IDW-1:0] axi4_bid_o,
  output [    1:0] axi4_bresp_o,
  output           axi4_bvalid_o,
  input            axi4_bready_i,

  // AXI4 Read Address Channel
  input  [IDW-1:0] axi4_arid_i,
  input  [ AW-1:0] axi4_araddr_i,
  input  [    7:0] axi4_arlen_i,
  input  [    2:0] axi4_arsize_i,
  input  [    1:0] axi4_arburst_i,
  input            axi4_arlock_i,
  input  [    3:0] axi4_arcache_i,
  input  [    2:0] axi4_arprot_i,
  input  [    3:0] axi4_arqos_i,
  input            axi4_arvalid_i,
  output           axi4_arready_o,

  // AXI4 Read Data Channel
  output [IDW-1:0] axi4_rid_o,
  output [ DW-1:0] axi4_rdata_o,
  output [    1:0] axi4_rresp_o,
  output           axi4_rlast_o,
  output           axi4_rvalid_o,
  input            axi4_rready_i
);

  // Data representation for AXI state.
  typedef enum logic [1:0] {
    STATE_AXI_IDLE,
    STATE_AXI_WDATA,
    STATE_AXI_WRESP,
    STATE_AXI_RDATA
  } axi_state_t;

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


  // Interconnect for state_q.
  axi_state_t           state_q;
  // Capture the transaction identity and selected byte.
  logic       [IDW-1:0] id_q;
  logic       [    2:0] addr_q;
  logic       [    7:0] rdata_q;
  logic       [    7:0] wdata_byte;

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

  // Compute wdata_byte from the current inputs.
  always_comb begin : p_wdata_byte
    // Index the elements in the transfer loop.
    integer i;
    wdata_byte = axi4_wdata_i[7:0];
    for (i = 0; i < SW; i = i + 1) begin
      if (axi4_wstrb_i[i]) begin
        wdata_byte = axi4_wdata_i[i*8+:8];
      end
    end
  end

  assign axi4_awready_o = (state_q == STATE_AXI_IDLE);
  assign axi4_arready_o = (state_q == STATE_AXI_IDLE) && !axi4_awvalid_i;
  assign axi4_wready_o  = (state_q == STATE_AXI_WDATA) || ((state_q == STATE_AXI_IDLE) && axi4_awvalid_i);

  // Compute bus_req, bus_addr from the current inputs.
  always_comb begin : p_bus_req
    bus_req   = 1'b0;
    bus_addr  = addr_q;
    bus_write = 1'b0;
    bus_wdata = wdata_byte;

    if (state_q == STATE_AXI_IDLE) begin
      if (axi4_awvalid_i && axi4_wvalid_i) begin
        bus_req   = 1'b1;
        bus_addr  = axi4_awaddr_i[2:0];
        bus_write = |axi4_wstrb_i;
      end else if (!axi4_awvalid_i && axi4_arvalid_i) begin
        bus_req   = 1'b1;
        bus_addr  = axi4_araddr_i[2:0];
        bus_write = 1'b0;
      end
    end else if (state_q == STATE_AXI_WDATA) begin
      if (axi4_wvalid_i) begin
        bus_req   = 1'b1;
        bus_addr  = addr_q;
        bus_write = |axi4_wstrb_i;
      end
    end
  end

  // Update state_q, id_q on the rising edge of clk.
  always_ff @(posedge clk) begin : p_state_q
    if (rst) begin
      state_q <= STATE_AXI_IDLE;
      id_q    <= {IDW{1'b0}};
      addr_q  <= 3'b000;
      rdata_q <= 8'h00;
    end else begin
      case (state_q)
        STATE_AXI_IDLE: begin
          if (axi4_awvalid_i) begin
            id_q   <= axi4_awid_i;
            addr_q <= axi4_awaddr_i[2:0];
            if (axi4_wvalid_i) begin
              state_q <= STATE_AXI_WRESP;
            end else begin
              state_q <= STATE_AXI_WDATA;
            end
          end else if (axi4_arvalid_i) begin
            id_q    <= axi4_arid_i;
            addr_q  <= axi4_araddr_i[2:0];
            rdata_q <= bus_rdata;
            state_q <= STATE_AXI_RDATA;
          end
        end
        STATE_AXI_WDATA: begin
          if (axi4_wvalid_i) begin
            state_q <= STATE_AXI_WRESP;
          end
        end
        STATE_AXI_WRESP: begin
          if (axi4_bready_i) begin
            state_q <= STATE_AXI_IDLE;
          end
        end
        STATE_AXI_RDATA: begin
          if (axi4_rready_i) begin
            state_q <= STATE_AXI_IDLE;
          end
        end
      endcase
    end
  end

  assign axi4_bid_o    = id_q;
  assign axi4_bresp_o  = 2'b00;
  assign axi4_bvalid_o = (state_q == STATE_AXI_WRESP);

  assign axi4_rid_o    = id_q;
  assign axi4_rdata_o  = {SW{rdata_q}};
  assign axi4_rresp_o  = 2'b00;
  assign axi4_rlast_o  = 1'b1;
  assign axi4_rvalid_o = (state_q == STATE_AXI_RDATA);
endmodule
