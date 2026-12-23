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

module peripheral_dbg_soc_osd_mam_if_ahb4 #(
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

  // AHB address phase and data phase connections.
  output              ahb4_hsel_o,
  output [PLEN  -1:0] ahb4_haddr_o,
  output [XLEN  -1:0] ahb4_hwdata_o,
  input  [XLEN  -1:0] ahb4_hrdata_i,
  output              ahb4_hwrite_o,
  output [       2:0] ahb4_hsize_o,
  output [       2:0] ahb4_hburst_o,
  output [       3:0] ahb4_hprot_o,
  output [       1:0] ahb4_htrans_o,
  output              ahb4_hmastlock_o,
  input               ahb4_hready_i,
  input               ahb4_hresp_i
);

  // Data representation for state.
  typedef enum logic [2:0] {
    STATE_IDLE,
    STATE_WWAIT,
    STATE_WADDR,
    STATE_WDATA,
    STATE_RADDR,
    STATE_RDATA,
    STATE_RWAIT
  } state_t;

  // Track progress through the transfer sequence.
  state_t              state;
  // Latch the request address and associated transfer fields.
  reg     [PLEN  -1:0] addr_reg;
  reg     [XLEN  -1:0] wdata_reg;
  reg     [XLEN  -1:0] rdata_reg;
  reg     [      12:0] beats_reg;
  reg                  burst_reg;

  // Update state, addr_reg on the rising edge of clk_i.
  always_ff @(posedge clk_i) begin : p_state
    if (rst_i) begin
      state     <= STATE_IDLE;
      addr_reg  <= {PLEN{1'b0}};
      wdata_reg <= {XLEN{1'b0}};
      rdata_reg <= {XLEN{1'b0}};
      beats_reg <= 13'd0;
      burst_reg <= 1'b0;
    end else begin
      case (state)
        STATE_IDLE: begin
          if (req_valid) begin
            addr_reg  <= req_addr;
            beats_reg <= req_burst ? req_beats : 13'd1;
            burst_reg <= req_burst;
            if (req_we) begin
              if (write_valid) begin
                wdata_reg <= write_data;
                state     <= STATE_WADDR;
              end else begin
                state <= STATE_WWAIT;
              end
            end else begin
              state <= STATE_RADDR;
            end
          end
        end
        STATE_WWAIT: begin
          if (write_valid) begin
            wdata_reg <= write_data;
            state     <= STATE_WADDR;
          end
        end
        STATE_WADDR: begin
          if (ahb4_hready_i) begin
            state <= STATE_WDATA;
          end
        end
        STATE_WDATA: begin
          if (ahb4_hready_i) begin
            if (beats_reg <= 13'd1) begin
              state <= STATE_IDLE;
            end else begin
              addr_reg  <= addr_reg + SW;
              beats_reg <= beats_reg - 13'd1;
              if (write_valid) begin
                wdata_reg <= write_data;
                state     <= STATE_WADDR;
              end else begin
                state <= STATE_WWAIT;
              end
            end
          end
        end
        STATE_RADDR: begin
          if (ahb4_hready_i) begin
            state <= STATE_RDATA;
          end
        end
        STATE_RDATA: begin
          if (ahb4_hready_i) begin
            rdata_reg <= ahb4_hrdata_i;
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
              state     <= STATE_RADDR;
            end
          end
        end
        default: state <= STATE_IDLE;
      endcase
    end
  end

  assign req_ready = (state == STATE_IDLE);
  assign write_ready = ((state == STATE_IDLE) && req_valid && req_we) || (state == STATE_WWAIT) ||
    ((state == STATE_WDATA) && ahb4_hready_i && (beats_reg > 13'd1));
  assign read_valid = (state == STATE_RWAIT);
  assign read_data = rdata_reg;

  assign ahb4_hsel_o      = (state == STATE_WADDR) || (state == STATE_RADDR);
  assign ahb4_htrans_o    = ((state == STATE_WADDR) || (state == STATE_RADDR)) ? 2'b10 : 2'b00;
  assign ahb4_haddr_o     = addr_reg;
  assign ahb4_hwdata_o    = wdata_reg;
  assign ahb4_hwrite_o    = (state == STATE_WADDR) || (state == STATE_WDATA);
  assign ahb4_hsize_o     = (XLEN == 64) ? 3'b011 : (XLEN == 32) ? 3'b010 : (XLEN == 16) ? 3'b001 : 3'b000;
  assign ahb4_hburst_o    = 3'b000;
  assign ahb4_hprot_o     = 4'b0011;
  assign ahb4_hmastlock_o = 1'b0;
endmodule
