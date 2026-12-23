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

module peripheral_dbg_soc_osd_mam_if_wb #(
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

  // Interface connections for stb_o through sel_o.
  output reg                    stb_o,
  output                        cyc_o,
  input                         ack_i,
  output reg                    we_o,
  output reg [ADDR_WIDTH  -1:0] addr_o,
  output reg [DATA_WIDTH  -1:0] dat_o,
  input      [DATA_WIDTH  -1:0] dat_i,
  output reg [             2:0] cti_o,
  output reg [             1:0] bte_o,
  output reg [SW          -1:0] sel_o
);

  // Data representation for state.
  typedef enum logic [2:0] {
    STATE_IDLE,
    STATE_WRITE_LAST,
    STATE_WRITE_LAST_WAIT,
    STATE_WRITE,
    STATE_WRITE_WAIT,
    STATE_READ,
    STATE_READ_WAIT
  } state_t;

  // Track progress through the transfer sequence.
  state_t                  state;
  state_t                  nxt_state;
  // Working values for nxt_we_o through nxt_beats.
  logic                    nxt_we_o;
  logic   [           2:0] nxt_cti_o;
  logic   [           1:0] nxt_bte_o;
  logic   [DATA_WIDTH-1:0] read_data_reg;
  logic   [DATA_WIDTH-1:0] nxt_read_data_reg;
  logic   [DATA_WIDTH-1:0] dat_o_reg;
  logic   [DATA_WIDTH-1:0] nxt_dat_o_reg;
  logic   [SW        -1:0] sel_o_reg;
  logic   [SW        -1:0] nxt_sel_o_reg;
  logic   [ADDR_WIDTH-1:0] nxt_addr_o;
  logic   [          12:0] beats;
  logic   [          12:0] nxt_beats;

  // Update state, we_o on the rising edge of clk_i.
  always_ff @(posedge clk_i) begin : p_state
    if (rst_i) begin
      state         <= STATE_IDLE;
      we_o          <= 1'b0;
      cti_o         <= 3'b000;
      bte_o         <= 2'b00;
      read_data_reg <= {DATA_WIDTH{1'b0}};
      dat_o_reg     <= {DATA_WIDTH{1'b0}};
      sel_o_reg     <= {SW{1'b1}};
      addr_o        <= {ADDR_WIDTH{1'b0}};
      beats         <= 13'd0;
    end else begin
      state         <= nxt_state;
      we_o          <= nxt_we_o;
      cti_o         <= nxt_cti_o;
      bte_o         <= nxt_bte_o;
      read_data_reg <= nxt_read_data_reg;
      dat_o_reg     <= nxt_dat_o_reg;
      sel_o_reg     <= nxt_sel_o_reg;
      addr_o        <= nxt_addr_o;
      beats         <= nxt_beats;
    end
  end

  assign cyc_o = stb_o;

  // Compute nxt_state, nxt_we_o from the current inputs.
  always_comb begin : p_nxt_state
    nxt_state         = state;
    nxt_we_o          = we_o;
    nxt_cti_o         = cti_o;
    nxt_bte_o         = 2'b00;
    nxt_read_data_reg = read_data_reg;
    nxt_dat_o_reg     = dat_o_reg;
    nxt_sel_o_reg     = sel_o_reg;
    nxt_addr_o        = addr_o;
    nxt_beats         = beats;

    sel_o       = sel_o_reg;
    stb_o       = 1'b0;
    req_ready   = 1'b0;
    write_ready = 1'b0;
    read_valid  = 1'b0;
    dat_o       = dat_o_reg;
    read_data   = read_data_reg;

    case (state)
      STATE_IDLE: begin
        req_ready     = 1'b1;
        nxt_beats     = req_burst ? req_beats : 13'd1;
        nxt_addr_o    = req_addr;
        nxt_sel_o_reg = {SW{1'b1}};
        if (req_valid) begin
          if (req_we) begin
            nxt_we_o = 1'b1;
            if (req_burst && (req_beats > 13'd1)) begin
              nxt_cti_o = 3'b010;
              if (write_valid) begin
                write_ready   = 1'b1;
                nxt_state     = STATE_WRITE;
                nxt_dat_o_reg = write_data;
                nxt_beats     = req_beats - 13'd1;
              end else begin
                nxt_state = STATE_WRITE_WAIT;
              end
            end else begin
              nxt_cti_o     = 3'b111;
              nxt_sel_o_reg = req_burst ? {SW{1'b1}} : write_strb;
              if (write_valid) begin
                write_ready   = 1'b1;
                nxt_state     = STATE_WRITE_LAST;
                nxt_dat_o_reg = write_data;
              end else begin
                nxt_state = STATE_WRITE_LAST_WAIT;
              end
            end
          end else begin
            nxt_we_o  = 1'b0;
            nxt_state = STATE_READ;
            nxt_cti_o = (req_burst && (req_beats > 13'd1)) ? 3'b010 : 3'b111;
          end
        end
      end
      STATE_WRITE_LAST_WAIT: begin
        write_ready = 1'b1;
        if (write_valid) begin
          nxt_state     = STATE_WRITE_LAST;
          nxt_dat_o_reg = write_data;
          nxt_sel_o_reg = write_strb;
        end
      end
      STATE_WRITE_LAST: begin
        stb_o = 1'b1;
        if (ack_i) begin
          nxt_state = STATE_IDLE;
          nxt_cti_o = 3'b000;
        end
      end
      STATE_WRITE_WAIT: begin
        write_ready = 1'b1;
        if (write_valid) begin
          nxt_state     = STATE_WRITE;
          nxt_dat_o_reg = write_data;
          nxt_beats     = beats - 13'd1;
        end
      end
      STATE_WRITE: begin
        stb_o = 1'b1;
        if (ack_i) begin
          nxt_addr_o = addr_o + SW;
          if (beats == 13'd1) begin
            nxt_cti_o = 3'b111;
            if (write_valid) begin
              write_ready   = 1'b1;
              nxt_state     = STATE_WRITE_LAST;
              nxt_dat_o_reg = write_data;
            end else begin
              nxt_state = STATE_WRITE_LAST_WAIT;
            end
          end else begin
            if (write_valid) begin
              write_ready   = 1'b1;
              nxt_state     = STATE_WRITE;
              nxt_dat_o_reg = write_data;
              nxt_beats     = beats - 13'd1;
            end else begin
              nxt_state = STATE_WRITE_WAIT;
            end
          end
        end
      end
      STATE_READ: begin
        stb_o = 1'b1;
        if (ack_i) begin
          nxt_read_data_reg = dat_i;
          nxt_beats         = beats - 13'd1;
          nxt_addr_o        = addr_o + SW;
          nxt_state         = STATE_READ_WAIT;
        end
      end
      STATE_READ_WAIT: begin
        read_valid = 1'b1;
        if (read_ready) begin
          if (beats == 13'd1) nxt_cti_o = 3'b111;
          if (beats == 13'd0) nxt_state = STATE_IDLE;
          else nxt_state = STATE_READ;
        end
      end
      default: nxt_state = STATE_IDLE;
    endcase
  end
endmodule
