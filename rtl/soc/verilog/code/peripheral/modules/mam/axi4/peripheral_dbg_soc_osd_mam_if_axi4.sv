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
//   Nico Gutmann <nicolai.gutmann@gmail.com>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

module peripheral_dbg_soc_osd_mam_if_axi4 #(
  // Processor data width and associated bus dimensions in bits.
  parameter  XLEN = 32,
  parameter  PLEN = 32,
  // Define sw.
  localparam SW   = XLEN / 8
) (
  // Clock and reset connections for the transfer logic.
  input clk_i,
  input rst_i,

  // Flow control and payload for the transfer handshake.
  input                   req_valid,
  output reg              req_ready,
  input                   req_we,
  input      [PLEN  -1:0] req_addr,
  input                   req_burst,
  input      [      12:0] req_beats,

  // Flow control and payload for the transfer handshake.
  input                   write_valid,
  input      [XLEN  -1:0] write_data,
  input      [SW    -1:0] write_strb,
  output reg              write_ready,

  // Flow control and payload for the transfer handshake.
  output reg              read_valid,
  output reg [XLEN  -1:0] read_data,
  input                   read_ready,

  // AXI address, data and response handshakes.
  output [       3:0] axi4_awid_o,
  output [PLEN  -1:0] axi4_awaddr_o,
  output [       7:0] axi4_awlen_o,
  output [       2:0] axi4_awsize_o,
  output [       1:0] axi4_awburst_o,
  output              axi4_awlock_o,
  output [       3:0] axi4_awcache_o,
  output [       2:0] axi4_awprot_o,
  output [       3:0] axi4_awqos_o,
  output              axi4_awvalid_o,
  input               axi4_awready_i,

  // Flow control and payload for the transfer handshake.
  output [XLEN  -1:0] axi4_wdata_o,
  output [SW    -1:0] axi4_wstrb_o,
  output              axi4_wlast_o,
  output              axi4_wvalid_o,
  input               axi4_wready_i,

  // Flow control and payload for the transfer handshake.
  input  [3:0] axi4_bid_i,
  input  [1:0] axi4_bresp_i,
  input        axi4_bvalid_i,
  output       axi4_bready_o,

  // Flow control and payload for the transfer handshake.
  output [       3:0] axi4_arid_o,
  output [PLEN  -1:0] axi4_araddr_o,
  output [       7:0] axi4_arlen_o,
  output [       2:0] axi4_arsize_o,
  output [       1:0] axi4_arburst_o,
  output              axi4_arlock_o,
  output [       3:0] axi4_arcache_o,
  output [       2:0] axi4_arprot_o,
  output [       3:0] axi4_arqos_o,
  output              axi4_arvalid_o,
  input               axi4_arready_i,

  // Flow control and payload for the transfer handshake.
  input  [       3:0] axi4_rid_i,
  input  [XLEN  -1:0] axi4_rdata_i,
  input  [       1:0] axi4_rresp_i,
  input               axi4_rlast_i,
  input               axi4_rvalid_i,
  output              axi4_rready_o
);

  // Data representation for state.
  typedef enum logic [2:0] {
    STATE_IDLE,
    STATE_WWAIT,
    STATE_WREQ,
    STATE_WRESP,
    STATE_RREQ,
    STATE_RRESP,
    STATE_RWAIT
  } state_t;

  // Track progress through the transfer sequence.
  state_t              state;
  // Latch the request address and associated transfer fields.
  reg                  burst_reg;
  reg     [PLEN  -1:0] addr_reg;
  reg     [XLEN  -1:0] wdata_reg;
  reg     [SW    -1:0] wstrb_reg;
  reg     [XLEN  -1:0] rdata_reg;
  reg     [      12:0] beats_reg;
  reg                  aw_done;
  reg                  w_done;

  // Encode the number of bytes per AXI transfer.
  wire [2:0] axsize = (XLEN == 64) ? 3'b011 : (XLEN == 32) ? 3'b010 : (XLEN == 16) ? 3'b001 : 3'b000;

  // Update state, burst_reg on the rising edge of clk_i.
  always_ff @(posedge clk_i) begin : p_state
    if (rst_i) begin
      state     <= STATE_IDLE;
      burst_reg <= 1'b0;
      addr_reg  <= {PLEN{1'b0}};
      wdata_reg <= {XLEN{1'b0}};
      wstrb_reg <= {SW{1'b1}};
      rdata_reg <= {XLEN{1'b0}};
      beats_reg <= 13'd0;
      aw_done   <= 1'b0;
      w_done    <= 1'b0;
    end else begin
      case (state)
        STATE_IDLE: begin
          aw_done <= 1'b0;
          w_done  <= 1'b0;
          if (req_valid) begin
            burst_reg <= req_burst;
            addr_reg  <= req_addr;
            beats_reg <= req_burst ? req_beats : 13'd1;
            if (req_we) begin
              if (write_valid) begin
                wdata_reg <= write_data;
                wstrb_reg <= req_burst ? {SW{1'b1}} : write_strb;
                state     <= STATE_WREQ;
              end else begin
                state <= STATE_WWAIT;
              end
            end else begin
              state <= STATE_RREQ;
            end
          end
        end
        STATE_WWAIT: begin
          aw_done <= 1'b0;
          w_done  <= 1'b0;
          if (write_valid) begin
            wdata_reg <= write_data;
            wstrb_reg <= burst_reg ? {SW{1'b1}} : write_strb;
            state     <= STATE_WREQ;
          end
        end
        STATE_WREQ: begin
          if (axi4_awvalid_o && axi4_awready_i) aw_done <= 1'b1;
          if (axi4_wvalid_o && axi4_wready_i) w_done <= 1'b1;
          if ((aw_done || (axi4_awvalid_o && axi4_awready_i)) && (w_done || (axi4_wvalid_o && axi4_wready_i))) begin
            state <= STATE_WRESP;
          end
        end
        STATE_WRESP: begin
          if (axi4_bvalid_i) begin
            aw_done <= 1'b0;
            w_done  <= 1'b0;
            if (beats_reg <= 13'd1) begin
              state <= STATE_IDLE;
            end else begin
              addr_reg  <= addr_reg + SW;
              beats_reg <= beats_reg - 13'd1;
              if (write_valid) begin
                wdata_reg <= write_data;
                wstrb_reg <= {SW{1'b1}};
                state     <= STATE_WREQ;
              end else begin
                state <= STATE_WWAIT;
              end
            end
          end
        end
        STATE_RREQ: begin
          if (axi4_arready_i) state <= STATE_RRESP;
        end
        STATE_RRESP: begin
          if (axi4_rvalid_i) begin
            rdata_reg <= axi4_rdata_i;
            state     <= STATE_RWAIT;
          end
        end
        STATE_RWAIT: begin
          if (read_ready) begin
            if (beats_reg <= 13'd1) begin
              state <= STATE_IDLE;
            end else begin
              addr_reg  <= addr_reg + SW;
              beats_reg <= beats_reg - 13'd1;
              state     <= STATE_RREQ;
            end
          end
        end
        default: state <= STATE_IDLE;
      endcase
    end
  end

  assign req_ready = (state == STATE_IDLE);
  assign write_ready = ((state == STATE_IDLE) && req_valid && req_we) || (state == STATE_WWAIT) ||
    ((state == STATE_WRESP) && axi4_bvalid_i && (beats_reg > 13'd1));
  assign read_valid = (state == STATE_RWAIT);
  assign read_data = rdata_reg;

  assign axi4_awid_o    = 4'h0;
  assign axi4_awaddr_o  = addr_reg;
  assign axi4_awlen_o   = 8'h00;
  assign axi4_awsize_o  = axsize;
  assign axi4_awburst_o = 2'b01;
  assign axi4_awlock_o  = 1'b0;
  assign axi4_awcache_o = 4'b0000;
  assign axi4_awprot_o  = 3'b000;
  assign axi4_awqos_o   = 4'h0;
  assign axi4_awvalid_o = (state == STATE_WREQ) && !aw_done;

  assign axi4_wdata_o  = wdata_reg;
  assign axi4_wstrb_o  = wstrb_reg;
  assign axi4_wlast_o  = 1'b1;
  assign axi4_wvalid_o = (state == STATE_WREQ) && !w_done;
  assign axi4_bready_o = (state == STATE_WRESP);

  assign axi4_arid_o    = 4'h0;
  assign axi4_araddr_o  = addr_reg;
  assign axi4_arlen_o   = 8'h00;
  assign axi4_arsize_o  = axsize;
  assign axi4_arburst_o = 2'b01;
  assign axi4_arlock_o  = 1'b0;
  assign axi4_arcache_o = 4'b0000;
  assign axi4_arprot_o  = 3'b000;
  assign axi4_arqos_o   = 4'h0;
  assign axi4_arvalid_o = (state == STATE_RREQ);
  assign axi4_rready_o  = (state == STATE_RRESP);
endmodule
