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

module peripheral_dbg_soc_osd_mam_if_tl #(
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

  // Flow control and payload for the transfer handshake.
  output [       2:0] tl_a_opcode_o,
  output [       2:0] tl_a_param_o,
  output [       2:0] tl_a_size_o,
  output [       3:0] tl_a_source_o,
  output [PLEN  -1:0] tl_a_address_o,
  output [SW    -1:0] tl_a_mask_o,
  output [XLEN  -1:0] tl_a_data_o,
  output              tl_a_corrupt_o,
  output              tl_a_valid_o,
  input               tl_a_ready_i,

  // Flow control and payload for the transfer handshake.
  input  [       2:0] tl_d_opcode_i,
  input  [       1:0] tl_d_param_i,
  input  [       2:0] tl_d_size_i,
  input  [       3:0] tl_d_source_i,
  input               tl_d_sink_i,
  input               tl_d_denied_i,
  input  [XLEN  -1:0] tl_d_data_i,
  input               tl_d_corrupt_i,
  input               tl_d_valid_i,
  output              tl_d_ready_o
);

  // Data representation for state.
  typedef enum logic [2:0] {
    STATE_IDLE,
    STATE_WWAIT,
    STATE_REQ,
    STATE_RESP,
    STATE_RWAIT
  } state_t;

  // Track progress through the transfer sequence.
  state_t              state;
  // Latch the request address and associated transfer fields.
  reg                  we_reg;
  reg                  burst_reg;
  reg     [PLEN  -1:0] addr_reg;
  reg     [XLEN  -1:0] wdata_reg;
  reg     [SW    -1:0] wstrb_reg;
  reg     [XLEN  -1:0] rdata_reg;
  reg     [      12:0] beats_reg;

  // Update state, we_reg on the rising edge of clk_i.
  always_ff @(posedge clk_i) begin : p_state
    if (rst_i) begin
      state     <= STATE_IDLE;
      we_reg    <= 1'b0;
      burst_reg <= 1'b0;
      addr_reg  <= {PLEN{1'b0}};
      wdata_reg <= {XLEN{1'b0}};
      wstrb_reg <= {SW{1'b1}};
      rdata_reg <= {XLEN{1'b0}};
      beats_reg <= 13'd0;
    end else begin
      case (state)
        STATE_IDLE: begin
          if (req_valid) begin
            we_reg    <= req_we;
            burst_reg <= req_burst;
            addr_reg  <= req_addr;
            beats_reg <= req_burst ? req_beats : 13'd1;
            if (req_we) begin
              if (write_valid) begin
                wdata_reg <= write_data;
                wstrb_reg <= req_burst ? {SW{1'b1}} : write_strb;
                state     <= STATE_REQ;
              end else begin
                state <= STATE_WWAIT;
              end
            end else begin
              wstrb_reg <= {SW{1'b1}};
              state     <= STATE_REQ;
            end
          end
        end
        STATE_WWAIT: begin
          if (write_valid) begin
            wdata_reg <= write_data;
            wstrb_reg <= burst_reg ? {SW{1'b1}} : write_strb;
            state     <= STATE_REQ;
          end
        end
        STATE_REQ: begin
          if (tl_a_ready_i) state <= STATE_RESP;
        end
        STATE_RESP: begin
          if (tl_d_valid_i) begin
            if (we_reg) begin
              if (beats_reg <= 13'd1) begin
                state <= STATE_IDLE;
              end else begin
                addr_reg  <= addr_reg + SW;
                beats_reg <= beats_reg - 13'd1;
                if (write_valid) begin
                  wdata_reg <= write_data;
                  wstrb_reg <= {SW{1'b1}};
                  state     <= STATE_REQ;
                end else begin
                  state <= STATE_WWAIT;
                end
              end
            end else begin
              rdata_reg <= tl_d_data_i;
              state     <= STATE_RWAIT;
            end
          end
        end
        STATE_RWAIT: begin
          if (read_ready) begin
            if (beats_reg <= 13'd1) begin
              state <= STATE_IDLE;
            end else begin
              addr_reg  <= addr_reg + SW;
              beats_reg <= beats_reg - 13'd1;
              state     <= STATE_REQ;
            end
          end
        end
        default: state <= STATE_IDLE;
      endcase
    end
  end

  assign req_ready = (state == STATE_IDLE);
  assign write_ready = ((state == STATE_IDLE) && req_valid && req_we) || (state == STATE_WWAIT) ||
    ((state == STATE_RESP) && tl_d_valid_i && we_reg && (beats_reg > 13'd1));
  assign read_valid = (state == STATE_RWAIT);
  assign read_data = rdata_reg;

  assign tl_a_opcode_o  = we_reg ? ((&wstrb_reg) ? 3'd0 : 3'd1) : 3'd4;
  assign tl_a_param_o   = 3'b000;
  assign tl_a_size_o    = (XLEN == 64) ? 3'd3 : (XLEN == 32) ? 3'd2 : (XLEN == 16) ? 3'd1 : 3'd0;
  assign tl_a_source_o  = 4'h0;
  assign tl_a_address_o = addr_reg;
  assign tl_a_mask_o    = wstrb_reg;
  assign tl_a_data_o    = wdata_reg;
  assign tl_a_corrupt_o = 1'b0;
  assign tl_a_valid_o   = (state == STATE_REQ);
  assign tl_d_ready_o   = (state == STATE_RESP);
endmodule
