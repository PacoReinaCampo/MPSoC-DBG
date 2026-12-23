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

module peripheral_dbg_soc_osd_mam_if_apb4 #(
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

  // APB select, access and completion signals.
  output              apb4_psel_o,
  output              apb4_penable_o,
  output [PLEN  -1:0] apb4_paddr_o,
  output              apb4_pwrite_o,
  output [XLEN  -1:0] apb4_pwdata_o,
  output [SW    -1:0] apb4_pstrb_o,
  output [       2:0] apb4_pprot_o,
  input  [XLEN  -1:0] apb4_prdata_i,
  input               apb4_pready_i,
  input               apb4_pslverr_i
);

  // Data representation for state.
  typedef enum logic [2:0] {
    STATE_IDLE,
    STATE_WWAIT,
    STATE_SETUP,
    STATE_ACCESS,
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
                state     <= STATE_SETUP;
              end else begin
                state <= STATE_WWAIT;
              end
            end else begin
              wstrb_reg <= {SW{1'b0}};
              state     <= STATE_SETUP;
            end
          end
        end
        STATE_WWAIT: begin
          if (write_valid) begin
            wdata_reg <= write_data;
            wstrb_reg <= burst_reg ? {SW{1'b1}} : write_strb;
            state     <= STATE_SETUP;
          end
        end
        STATE_SETUP: begin
          state <= STATE_ACCESS;
        end
        STATE_ACCESS: begin
          if (apb4_pready_i) begin
            if (we_reg) begin
              if (beats_reg <= 13'd1) begin
                state <= STATE_IDLE;
              end else begin
                addr_reg  <= addr_reg + SW;
                beats_reg <= beats_reg - 13'd1;
                if (write_valid) begin
                  wdata_reg <= write_data;
                  wstrb_reg <= {SW{1'b1}};
                  state     <= STATE_SETUP;
                end else begin
                  state <= STATE_WWAIT;
                end
              end
            end else begin
              rdata_reg <= apb4_prdata_i;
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
              state     <= STATE_SETUP;
            end
          end
        end
        default: state <= STATE_IDLE;
      endcase
    end
  end

  assign req_ready = (state == STATE_IDLE);
  assign write_ready = ((state == STATE_IDLE) && req_valid && req_we) || (state == STATE_WWAIT) ||
    ((state == STATE_ACCESS) && apb4_pready_i && we_reg && (beats_reg > 13'd1));
  assign read_valid = (state == STATE_RWAIT);
  assign read_data = rdata_reg;

  assign apb4_psel_o    = (state == STATE_SETUP) || (state == STATE_ACCESS);
  assign apb4_penable_o = (state == STATE_ACCESS);
  assign apb4_paddr_o   = addr_reg;
  assign apb4_pwrite_o  = we_reg;
  assign apb4_pwdata_o  = wdata_reg;
  assign apb4_pstrb_o   = we_reg ? wstrb_reg : {SW{1'b0}};
  assign apb4_pprot_o   = 3'b000;
endmodule
