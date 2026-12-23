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

// Route debug packets through the ring.
module peripheral_dbg_soc_ring_router_mux_rr (
  // Clock and reset connections for the transfer logic.
  input clk,
  input rst,

  // Interface connections for in0 through in1.
  input dii_flit_t in0,
  input dii_flit_t in1,

  // Interface connections for out_mux.
  output dii_flit_t out_mux,

  // Interface connections for in0_ready through in1_ready.
  output logic in0_ready,
  output logic in1_ready,

  // Downstream readiness for the selected packet.
  input out_mux_ready
);

  // Data representation for transfer state.
  typedef enum {
    STATE_NOWORM0,
    STATE_NOWORM1,
    STATE_WORM0,
    STATE_WORM1
  } transfer_state_t;
  // Track progress through the transfer sequence.
  transfer_state_t state;
  transfer_state_t nxt_state;

  // Update state on the rising edge of clk.
  always_ff @(posedge clk) begin : p_state
    if (rst) begin
      state <= STATE_NOWORM0;
    end else begin
      state <= nxt_state;
    end
  end

  // Compute nxt_state, out_mux from the current inputs.
  always_comb begin : p_nxt_state
    nxt_state     = state;
    out_mux.valid = 0;
    out_mux.data  = 'x;
    out_mux.last  = 'x;
    in0_ready     = 0;
    in1_ready     = 0;

    case (state)
      STATE_NOWORM0: begin
        if (in0.valid) begin
          in0_ready     = out_mux_ready;
          out_mux       = in0;
          out_mux.valid = 1;

          if (!in0.last) begin
            nxt_state = STATE_WORM0;
          end
        end else if (in1.valid) begin
          in1_ready     = out_mux_ready;
          out_mux       = in1;
          out_mux.valid = 1;

          if (!in1.last) begin
            nxt_state = STATE_WORM1;
          end
        end
      end
      STATE_NOWORM1: begin
        if (in1.valid) begin
          in1_ready     = out_mux_ready;
          out_mux       = in1;
          out_mux.valid = 1;

          if (!in1.last) begin
            nxt_state = STATE_WORM1;
          end
        end else if (in0.valid) begin
          in0_ready     = out_mux_ready;
          out_mux       = in0;
          out_mux.valid = 1;

          if (!in0.last) begin
            nxt_state = STATE_WORM0;
          end
        end
      end
      STATE_WORM0: begin
        in0_ready = out_mux_ready;
        out_mux   = in0;

        if (out_mux.last & out_mux.valid & out_mux_ready) begin
          nxt_state = STATE_NOWORM1;
        end
      end
      STATE_WORM1: begin
        in1_ready = out_mux_ready;
        out_mux   = in1;

        if (out_mux.last & out_mux.valid & out_mux_ready) begin
          nxt_state = STATE_NOWORM0;
        end
      end
    endcase
  end
endmodule
