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

module peripheral_dbg_soc_mam_adapter_apb4 #(
  // Bus dimensions and selection of the debug access path.
  parameter  PLEN      = 32,
  parameter  XLEN      = 32,
  parameter  USE_DEBUG = 1,
  // Define sw.
  localparam SW        = XLEN / 8
) (
  // APB4 SLAVE interface: input side (from CPU)
  input             apb4_in_clk_i,
  input             apb4_in_rst_i,
  input             apb4_in_psel_i,
  input             apb4_in_penable_i,
  input  [PLEN-1:0] apb4_in_paddr_i,
  input             apb4_in_pwrite_i,
  input  [XLEN-1:0] apb4_in_pwdata_i,
  input  [SW  -1:0] apb4_in_pstrb_i,
  input  [     2:0] apb4_in_pprot_i,
  output [XLEN-1:0] apb4_in_prdata_o,
  output            apb4_in_pready_o,
  output            apb4_in_pslverr_o,

  // APB4 MASTER interface: output side (to memory)
  output            apb4_out_clk_i,
  output            apb4_out_rst_i,
  output            apb4_out_psel_i,
  output            apb4_out_penable_i,
  output [PLEN-1:0] apb4_out_paddr_i,
  output            apb4_out_pwrite_i,
  output [XLEN-1:0] apb4_out_pwdata_i,
  output [SW  -1:0] apb4_out_pstrb_i,
  output [     2:0] apb4_out_pprot_i,
  input  [XLEN-1:0] apb4_out_prdata_o,
  input             apb4_out_pready_o,
  input             apb4_out_pslverr_o,

  // MAM APB4 MASTER interface (incoming)
  input             apb4_mam_psel_o,
  input             apb4_mam_penable_o,
  input  [PLEN-1:0] apb4_mam_paddr_o,
  input             apb4_mam_pwrite_o,
  input  [XLEN-1:0] apb4_mam_pwdata_o,
  input  [SW  -1:0] apb4_mam_pstrb_o,
  input  [     2:0] apb4_mam_pprot_o,
  output [XLEN-1:0] apb4_mam_prdata_i,
  output            apb4_mam_pready_i,
  output            apb4_mam_pslverr_i
);

  assign apb4_out_clk_i = apb4_in_clk_i;
  assign apb4_out_rst_i = apb4_in_rst_i;

  generate
    // Elaborate the DBG hardware for this configuration.
    if (USE_DEBUG == 1) begin : gen_dbg
      // State encodings for the transfer sequencer.
      localparam [1:0] STATE_IDLE = 2'd0;
      localparam [1:0] STATE_MAM = 2'd1;
      localparam [1:0] STATE_CPU = 2'd2;

      // Track ownership of the shared bus.
      reg  [1:0] arb_state;
      // Grant the processor access to the shared bus.
      wire       access_cpu = (arb_state == STATE_CPU) || ((arb_state == STATE_IDLE) && !apb4_mam_psel_o);

      // Update arb_state on the rising edge of apb4_in_clk_i.
      always @(posedge apb4_in_clk_i) begin : p_arb_state
        if (apb4_in_rst_i) begin
          arb_state <= STATE_IDLE;
        end else begin
          case (arb_state)
            STATE_IDLE: begin
              if (apb4_mam_psel_o) arb_state <= STATE_MAM;
              else if (apb4_in_psel_i) arb_state <= STATE_CPU;
            end
            STATE_MAM: begin
              if (!apb4_mam_psel_o) arb_state <= apb4_in_psel_i ? STATE_CPU : STATE_IDLE;
            end
            STATE_CPU: begin
              if (!apb4_in_psel_i) arb_state <= apb4_mam_psel_o ? STATE_MAM : STATE_IDLE;
            end
            default: arb_state <= STATE_IDLE;
          endcase
        end
      end

      assign apb4_out_psel_i    = access_cpu ? apb4_in_psel_i : apb4_mam_psel_o;
      assign apb4_out_penable_i = access_cpu ? apb4_in_penable_i : apb4_mam_penable_o;
      assign apb4_out_paddr_i   = access_cpu ? apb4_in_paddr_i : apb4_mam_paddr_o;
      assign apb4_out_pwrite_i  = access_cpu ? apb4_in_pwrite_i : apb4_mam_pwrite_o;
      assign apb4_out_pwdata_i  = access_cpu ? apb4_in_pwdata_i : apb4_mam_pwdata_o;
      assign apb4_out_pstrb_i   = access_cpu ? apb4_in_pstrb_i : apb4_mam_pstrb_o;
      assign apb4_out_pprot_i   = access_cpu ? apb4_in_pprot_i : apb4_mam_pprot_o;

      assign apb4_in_prdata_o  = access_cpu ? apb4_out_prdata_o : {XLEN{1'b0}};
      assign apb4_in_pready_o  = access_cpu ? apb4_out_pready_o : 1'b0;
      assign apb4_in_pslverr_o = access_cpu ? apb4_out_pslverr_o : 1'b0;

      assign apb4_mam_prdata_i  = ~access_cpu ? apb4_out_prdata_o : {XLEN{1'b0}};
      assign apb4_mam_pready_i  = ~access_cpu ? apb4_out_pready_o : 1'b0;
      assign apb4_mam_pslverr_i = ~access_cpu ? apb4_out_pslverr_o : 1'b0;
    end else begin : gen_bypass  // Select the bypass hardware path.
      assign apb4_out_psel_i    = apb4_in_psel_i;
      assign apb4_out_penable_i = apb4_in_penable_i;
      assign apb4_out_paddr_i   = apb4_in_paddr_i;
      assign apb4_out_pwrite_i  = apb4_in_pwrite_i;
      assign apb4_out_pwdata_i  = apb4_in_pwdata_i;
      assign apb4_out_pstrb_i   = apb4_in_pstrb_i;
      assign apb4_out_pprot_i   = apb4_in_pprot_i;

      assign apb4_in_prdata_o  = apb4_out_prdata_o;
      assign apb4_in_pready_o  = apb4_out_pready_o;
      assign apb4_in_pslverr_o = apb4_out_pslverr_o;

      assign apb4_mam_prdata_i  = {XLEN{1'b0}};
      assign apb4_mam_pready_i  = 1'b0;
      assign apb4_mam_pslverr_i = 1'b0;
    end
  endgenerate
endmodule
