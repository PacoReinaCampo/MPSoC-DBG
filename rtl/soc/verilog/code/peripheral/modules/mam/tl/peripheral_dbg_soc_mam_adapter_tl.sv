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
//   Philipp Wagner <philipp.wagner@tum.de>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

module peripheral_dbg_soc_mam_adapter_tl #(
  // Bus dimensions and selection of the debug access path.
  parameter  PLEN      = 32,
  parameter  XLEN      = 32,
  parameter  USE_DEBUG = 1,
  // Define sw.
  localparam SW        = XLEN / 8
) (
  // TileLink SLAVE interface: input side (from CPU)
  input             tl_in_clk_i,
  input             tl_in_rst_i,
  input  [     2:0] tl_in_a_opcode_i,
  input  [     2:0] tl_in_a_param_i,
  input  [     2:0] tl_in_a_size_i,
  input  [     3:0] tl_in_a_source_i,
  input  [PLEN-1:0] tl_in_a_address_i,
  input  [SW  -1:0] tl_in_a_mask_i,
  input  [XLEN-1:0] tl_in_a_data_i,
  input             tl_in_a_corrupt_i,
  input             tl_in_a_valid_i,
  output            tl_in_a_ready_o,
  output [     2:0] tl_in_d_opcode_o,
  output [     1:0] tl_in_d_param_o,
  output [     2:0] tl_in_d_size_o,
  output [     3:0] tl_in_d_source_o,
  output            tl_in_d_sink_o,
  output            tl_in_d_denied_o,
  output [XLEN-1:0] tl_in_d_data_o,
  output            tl_in_d_corrupt_o,
  output            tl_in_d_valid_o,
  input             tl_in_d_ready_i,

  // TileLink MASTER interface: output side (to memory)
  output            tl_out_clk_i,
  output            tl_out_rst_i,
  output [     2:0] tl_out_a_opcode_i,
  output [     2:0] tl_out_a_param_i,
  output [     2:0] tl_out_a_size_i,
  output [     3:0] tl_out_a_source_i,
  output [PLEN-1:0] tl_out_a_address_i,
  output [SW  -1:0] tl_out_a_mask_i,
  output [XLEN-1:0] tl_out_a_data_i,
  output            tl_out_a_corrupt_i,
  output            tl_out_a_valid_i,
  input             tl_out_a_ready_o,
  input  [     2:0] tl_out_d_opcode_o,
  input  [     1:0] tl_out_d_param_o,
  input  [     2:0] tl_out_d_size_o,
  input  [     3:0] tl_out_d_source_o,
  input             tl_out_d_sink_o,
  input             tl_out_d_denied_o,
  input  [XLEN-1:0] tl_out_d_data_o,
  input             tl_out_d_corrupt_o,
  input             tl_out_d_valid_o,
  output            tl_out_d_ready_i,

  // MAM TileLink MASTER interface (incoming)
  input  [     2:0] tl_mam_a_opcode_o,
  input  [     2:0] tl_mam_a_param_o,
  input  [     2:0] tl_mam_a_size_o,
  input  [     3:0] tl_mam_a_source_o,
  input  [PLEN-1:0] tl_mam_a_address_o,
  input  [SW  -1:0] tl_mam_a_mask_o,
  input  [XLEN-1:0] tl_mam_a_data_o,
  input             tl_mam_a_corrupt_o,
  input             tl_mam_a_valid_o,
  output            tl_mam_a_ready_i,
  output [     2:0] tl_mam_d_opcode_i,
  output [     1:0] tl_mam_d_param_i,
  output [     2:0] tl_mam_d_size_i,
  output [     3:0] tl_mam_d_source_i,
  output            tl_mam_d_sink_i,
  output            tl_mam_d_denied_i,
  output [XLEN-1:0] tl_mam_d_data_i,
  output            tl_mam_d_corrupt_i,
  output            tl_mam_d_valid_i,
  input             tl_mam_d_ready_o
);

  assign tl_out_clk_i = tl_in_clk_i;
  assign tl_out_rst_i = tl_in_rst_i;

  generate
    // Elaborate the DBG hardware for this configuration.
    if (USE_DEBUG == 1) begin : gen_dbg
      // State encodings for the transfer sequencer.
      localparam [1:0] STATE_IDLE = 2'd0;
      localparam [1:0] STATE_MAM = 2'd1;
      localparam [1:0] STATE_CPU = 2'd2;

      // Track ownership of the shared bus.
      reg  [1:0] arb_state;
      // Track memory access module ownership of the shared bus.
      wire       mam_active = tl_mam_a_valid_o || tl_mam_d_ready_o;
      wire       cpu_active = tl_in_a_valid_i || tl_in_d_ready_i;
      wire       access_cpu = (arb_state == STATE_CPU) || ((arb_state == STATE_IDLE) && !mam_active);

      // Update arb_state on the rising edge of tl_in_clk_i.
      always @(posedge tl_in_clk_i) begin : p_arb_state
        if (tl_in_rst_i) begin
          arb_state <= STATE_IDLE;
        end else begin
          case (arb_state)
            STATE_IDLE: begin
              if (mam_active) arb_state <= STATE_MAM;
              else if (cpu_active) arb_state <= STATE_CPU;
            end
            STATE_MAM: begin
              if (!mam_active) arb_state <= cpu_active ? STATE_CPU : STATE_IDLE;
            end
            STATE_CPU: begin
              if (!cpu_active) arb_state <= mam_active ? STATE_MAM : STATE_IDLE;
            end
            default: arb_state <= STATE_IDLE;
          endcase
        end
      end

      assign tl_out_a_opcode_i  = access_cpu ? tl_in_a_opcode_i : tl_mam_a_opcode_o;
      assign tl_out_a_param_i   = access_cpu ? tl_in_a_param_i : tl_mam_a_param_o;
      assign tl_out_a_size_i    = access_cpu ? tl_in_a_size_i : tl_mam_a_size_o;
      assign tl_out_a_source_i  = access_cpu ? tl_in_a_source_i : tl_mam_a_source_o;
      assign tl_out_a_address_i = access_cpu ? tl_in_a_address_i : tl_mam_a_address_o;
      assign tl_out_a_mask_i    = access_cpu ? tl_in_a_mask_i : tl_mam_a_mask_o;
      assign tl_out_a_data_i    = access_cpu ? tl_in_a_data_i : tl_mam_a_data_o;
      assign tl_out_a_corrupt_i = access_cpu ? tl_in_a_corrupt_i : tl_mam_a_corrupt_o;
      assign tl_out_a_valid_i   = access_cpu ? tl_in_a_valid_i : tl_mam_a_valid_o;
      assign tl_out_d_ready_i   = access_cpu ? tl_in_d_ready_i : tl_mam_d_ready_o;

      assign tl_in_a_ready_o   = access_cpu ? tl_out_a_ready_o : 1'b0;
      assign tl_in_d_opcode_o  = access_cpu ? tl_out_d_opcode_o : 3'd0;
      assign tl_in_d_param_o   = access_cpu ? tl_out_d_param_o : 2'd0;
      assign tl_in_d_size_o    = access_cpu ? tl_out_d_size_o : 3'd0;
      assign tl_in_d_source_o  = access_cpu ? tl_out_d_source_o : 4'd0;
      assign tl_in_d_sink_o    = access_cpu ? tl_out_d_sink_o : 1'b0;
      assign tl_in_d_denied_o  = access_cpu ? tl_out_d_denied_o : 1'b0;
      assign tl_in_d_data_o    = access_cpu ? tl_out_d_data_o : {XLEN{1'b0}};
      assign tl_in_d_corrupt_o = access_cpu ? tl_out_d_corrupt_o : 1'b0;
      assign tl_in_d_valid_o   = access_cpu ? tl_out_d_valid_o : 1'b0;

      assign tl_mam_a_ready_i   = ~access_cpu ? tl_out_a_ready_o : 1'b0;
      assign tl_mam_d_opcode_i  = ~access_cpu ? tl_out_d_opcode_o : 3'd0;
      assign tl_mam_d_param_i   = ~access_cpu ? tl_out_d_param_o : 2'd0;
      assign tl_mam_d_size_i    = ~access_cpu ? tl_out_d_size_o : 3'd0;
      assign tl_mam_d_source_i  = ~access_cpu ? tl_out_d_source_o : 4'd0;
      assign tl_mam_d_sink_i    = ~access_cpu ? tl_out_d_sink_o : 1'b0;
      assign tl_mam_d_denied_i  = ~access_cpu ? tl_out_d_denied_o : 1'b0;
      assign tl_mam_d_data_i    = ~access_cpu ? tl_out_d_data_o : {XLEN{1'b0}};
      assign tl_mam_d_corrupt_i = ~access_cpu ? tl_out_d_corrupt_o : 1'b0;
      assign tl_mam_d_valid_i   = ~access_cpu ? tl_out_d_valid_o : 1'b0;
    end else begin : gen_bypass  // Select the bypass hardware path.
      assign tl_out_a_opcode_i  = tl_in_a_opcode_i;
      assign tl_out_a_param_i   = tl_in_a_param_i;
      assign tl_out_a_size_i    = tl_in_a_size_i;
      assign tl_out_a_source_i  = tl_in_a_source_i;
      assign tl_out_a_address_i = tl_in_a_address_i;
      assign tl_out_a_mask_i    = tl_in_a_mask_i;
      assign tl_out_a_data_i    = tl_in_a_data_i;
      assign tl_out_a_corrupt_i = tl_in_a_corrupt_i;
      assign tl_out_a_valid_i   = tl_in_a_valid_i;
      assign tl_out_d_ready_i   = tl_in_d_ready_i;

      assign tl_in_a_ready_o   = tl_out_a_ready_o;
      assign tl_in_d_opcode_o  = tl_out_d_opcode_o;
      assign tl_in_d_param_o   = tl_out_d_param_o;
      assign tl_in_d_size_o    = tl_out_d_size_o;
      assign tl_in_d_source_o  = tl_out_d_source_o;
      assign tl_in_d_sink_o    = tl_out_d_sink_o;
      assign tl_in_d_denied_o  = tl_out_d_denied_o;
      assign tl_in_d_data_o    = tl_out_d_data_o;
      assign tl_in_d_corrupt_o = tl_out_d_corrupt_o;
      assign tl_in_d_valid_o   = tl_out_d_valid_o;

      assign tl_mam_a_ready_i   = 1'b0;
      assign tl_mam_d_opcode_i  = 3'd0;
      assign tl_mam_d_param_i   = 2'd0;
      assign tl_mam_d_size_i    = 3'd0;
      assign tl_mam_d_source_i  = 4'd0;
      assign tl_mam_d_sink_i    = 1'b0;
      assign tl_mam_d_denied_i  = 1'b0;
      assign tl_mam_d_data_i    = {XLEN{1'b0}};
      assign tl_mam_d_corrupt_i = 1'b0;
      assign tl_mam_d_valid_i   = 1'b0;
    end
  endgenerate
endmodule
