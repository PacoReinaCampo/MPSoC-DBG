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

module peripheral_dbg_soc_osd_mam_if_bb #(
  // Data width and related transfer limits.
  parameter  DATA_WIDTH = 32,
  parameter  ADDR_WIDTH = 32,
  // Define sw.
  localparam SW         = DATA_WIDTH / 8
) (
  // Clock and reset connections for the transfer logic.
  input clk_i,
  input rst_i,

  // Flow control and payload for the transfer handshake.
  input                         req_valid,
  output reg                    req_ready,
  input                         req_we,
  input      [ADDR_WIDTH  -1:0] req_addr,
  input                         req_burst,
  input      [            12:0] req_beats,

  // Flow control and payload for the transfer handshake.
  input                         write_valid,
  input      [DATA_WIDTH  -1:0] write_data,
  input      [SW          -1:0] write_strb,
  output reg                    write_ready,

  // Flow control and payload for the transfer handshake.
  output reg                    read_valid,
  output reg [DATA_WIDTH  -1:0] read_data,
  input                         read_ready,

  // Interface connections for addr_o through dout_i.
  output [ADDR_WIDTH  -1:0] addr_o,
  output [DATA_WIDTH  -1:0] din_o,
  output                    en_o,
  output [SW          -1:0] we_o,
  input  [DATA_WIDTH  -1:0] dout_i
);

  // Data representation for state.
  typedef enum logic [2:0] {
    STATE_IDLE,
    STATE_WWAIT,
    STATE_WRITE,
    STATE_READ_REQ,
    STATE_READ_WAIT
  } state_t;

  // Track progress through the transfer sequence.
  state_t                    state;
  // Latch the request address and associated transfer fields.
  reg     [ADDR_WIDTH  -1:0] addr_reg;
  reg     [DATA_WIDTH  -1:0] wdata_reg;
  reg     [SW          -1:0] wstrb_reg;
  reg                        burst_reg;
  reg     [DATA_WIDTH  -1:0] rdata_reg;
  reg     [            12:0] beats_reg;

  // Update state, addr_reg on the rising edge of clk_i.
  always_ff @(posedge clk_i) begin : p_state
    if (rst_i) begin
      state     <= STATE_IDLE;
      addr_reg  <= {ADDR_WIDTH{1'b0}};
      wdata_reg <= {DATA_WIDTH{1'b0}};
      wstrb_reg <= {SW{1'b0}};
      burst_reg <= 1'b0;
      rdata_reg <= {DATA_WIDTH{1'b0}};
      beats_reg <= 13'd0;
    end else begin
      case (state)
        STATE_IDLE: begin
          if (req_valid) begin
            addr_reg  <= req_addr;
            burst_reg <= req_burst;
            beats_reg <= req_burst ? req_beats : 13'd1;
            if (req_we) begin
              if (write_valid) begin
                wdata_reg <= write_data;
                wstrb_reg <= req_burst ? {SW{1'b1}} : write_strb;
                state     <= STATE_WRITE;
              end else begin
                state <= STATE_WWAIT;
              end
            end else begin
              state <= STATE_READ_REQ;
            end
          end
        end
        STATE_WWAIT: begin
          if (write_valid) begin
            wdata_reg <= write_data;
            wstrb_reg <= burst_reg ? {SW{1'b1}} : write_strb;
            state     <= STATE_WRITE;
          end
        end
        STATE_WRITE: begin
          if (beats_reg <= 13'd1) begin
            state <= STATE_IDLE;
          end else begin
            addr_reg  <= addr_reg + SW;
            beats_reg <= beats_reg - 13'd1;
            if (write_valid) begin
              wdata_reg <= write_data;
              wstrb_reg <= burst_reg ? {SW{1'b1}} : write_strb;
              state     <= STATE_WRITE;
            end else begin
              state <= STATE_WWAIT;
            end
          end
        end
        STATE_READ_REQ: begin
          rdata_reg <= dout_i;
          state     <= STATE_READ_WAIT;
        end
        STATE_READ_WAIT: begin
          if (read_ready) begin
            if (beats_reg <= 13'd1) begin
              state <= STATE_IDLE;
            end else begin
              addr_reg  <= addr_reg + SW;
              beats_reg <= beats_reg - 13'd1;
              state     <= STATE_READ_REQ;
            end
          end
        end
        default: state <= STATE_IDLE;
      endcase
    end
  end

  assign req_ready = (state == STATE_IDLE);
  assign write_ready = ((state == STATE_IDLE) && req_valid && req_we) || (state == STATE_WWAIT) ||
    ((state == STATE_WRITE) && (beats_reg > 13'd1));
  assign read_valid = (state == STATE_READ_WAIT);
  assign read_data = rdata_reg;

  assign addr_o = addr_reg;
  assign din_o  = wdata_reg;
  assign en_o   = (state == STATE_WRITE) || (state == STATE_READ_REQ);
  assign we_o   = (state == STATE_WRITE) ? wstrb_reg : {SW{1'b0}};
endmodule
