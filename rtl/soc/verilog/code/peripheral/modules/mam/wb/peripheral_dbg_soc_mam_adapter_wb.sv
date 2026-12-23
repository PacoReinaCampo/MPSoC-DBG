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

module peripheral_dbg_soc_mam_adapter_wb #(
  // Bus dimensions and selection of the debug access path.
  parameter  AW        = 32,
  parameter  DW        = 32,
  parameter  USE_DEBUG = 1,
  // Define sw.
  localparam SW        = DW / 8
) (
  // WishBone SLAVE interface: input side (to the CPU etc.)
  input  [AW-1:0] wb_in_adr_i,
  input  [   1:0] wb_in_bte_i,
  input  [   2:0] wb_in_cti_i,
  input           wb_in_cyc_i,
  input  [DW-1:0] wb_in_dat_i,
  input  [SW-1:0] wb_in_sel_i,
  input           wb_in_stb_i,
  input           wb_in_we_i,
  output          wb_in_ack_o,
  output          wb_in_err_o,
  output          wb_in_rty_o,
  output [DW-1:0] wb_in_dat_o,
  input           wb_in_clk_i,
  input           wb_in_rst_i,

  // WishBone MASTER interface: output side (to the memory)
  output [AW-1:0] wb_out_adr_i,
  output [   1:0] wb_out_bte_i,
  output [   2:0] wb_out_cti_i,
  output          wb_out_cyc_i,
  output [DW-1:0] wb_out_dat_i,
  output [SW-1:0] wb_out_sel_i,
  output          wb_out_stb_i,
  output          wb_out_we_i,
  input           wb_out_ack_o,
  input           wb_out_err_o,
  input           wb_out_rty_o,
  input  [DW-1:0] wb_out_dat_o,
  output          wb_out_clk_i,
  output          wb_out_rst_i,

  // MAM WishBone MASTER interface (incoming)
  input  [AW-1:0] wb_mam_adr_o,
  input           wb_mam_cyc_o,
  input  [DW-1:0] wb_mam_dat_o,
  input  [SW-1:0] wb_mam_sel_o,
  input           wb_mam_stb_o,
  input           wb_mam_we_o,
  input           wb_mam_cab_o,
  input  [   2:0] wb_mam_cti_o,
  input  [   1:0] wb_mam_bte_o,
  output          wb_mam_ack_i,
  output          wb_mam_rty_i,
  output          wb_mam_err_i,
  output [DW-1:0] wb_mam_dat_i
);

  assign wb_out_clk_i = wb_in_clk_i;
  assign wb_out_rst_i = wb_in_rst_i;

  generate
    // Elaborate the DBG hardware for this configuration.
    if (USE_DEBUG == 1) begin : gen_dbg
      // State encodings for the transfer sequencer.
      localparam [1:0] STATE_ARB_IDLE = 2'd0;
      localparam [1:0] STATE_ARB_ACCESS_MAM = 2'd1;
      localparam [1:0] STATE_ARB_ACCESS_CPU = 2'd2;

      // Current state and decoded transition.
      reg [1:0] fsm_arb_state;
      reg [1:0] fsm_arb_state_next;
      reg       grant_access_cpu;
      reg       grant_access_mam;
      reg       access_cpu;

      // Update fsm_arb_state, access_cpu on the rising edge of wb_in_clk_i.
      always @(posedge wb_in_clk_i) begin : p_fsm_arb_state
        if (wb_in_rst_i) begin
          fsm_arb_state <= STATE_ARB_IDLE;
          access_cpu    <= 1'b1;
        end else begin
          fsm_arb_state <= fsm_arb_state_next;
          if (grant_access_cpu) access_cpu <= 1'b1;
          else if (grant_access_mam) access_cpu <= 1'b0;
        end
      end

      // Compute grant_access_cpu, grant_access_mam from the current inputs.
      always @(*) begin : p_grant_access_cpu
        grant_access_cpu   = 1'b0;
        grant_access_mam   = 1'b0;
        fsm_arb_state_next = STATE_ARB_IDLE;
        case (fsm_arb_state)
          STATE_ARB_IDLE: begin
            if (wb_mam_cyc_o) fsm_arb_state_next = STATE_ARB_ACCESS_MAM;
            else if (wb_in_cyc_i) fsm_arb_state_next = STATE_ARB_ACCESS_CPU;
            else fsm_arb_state_next = STATE_ARB_IDLE;
          end
          STATE_ARB_ACCESS_MAM: begin
            grant_access_mam   = 1'b1;
            fsm_arb_state_next = wb_mam_cyc_o ? STATE_ARB_ACCESS_MAM : STATE_ARB_IDLE;
          end
          STATE_ARB_ACCESS_CPU: begin
            grant_access_cpu = 1'b1;
            if (wb_in_cyc_i) fsm_arb_state_next = STATE_ARB_ACCESS_CPU;
            else if (wb_mam_cyc_o) fsm_arb_state_next = STATE_ARB_ACCESS_MAM;
            else fsm_arb_state_next = STATE_ARB_IDLE;
          end
          default: fsm_arb_state_next = STATE_ARB_IDLE;
        endcase
      end

      assign wb_out_adr_i = access_cpu ? wb_in_adr_i : wb_mam_adr_o;
      assign wb_out_bte_i = access_cpu ? wb_in_bte_i : wb_mam_bte_o;
      assign wb_out_cti_i = access_cpu ? wb_in_cti_i : wb_mam_cti_o;
      assign wb_out_cyc_i = access_cpu ? wb_in_cyc_i : wb_mam_cyc_o;
      assign wb_out_dat_i = access_cpu ? wb_in_dat_i : wb_mam_dat_o;
      assign wb_out_sel_i = access_cpu ? wb_in_sel_i : wb_mam_sel_o;
      assign wb_out_stb_i = access_cpu ? wb_in_stb_i : wb_mam_stb_o;
      assign wb_out_we_i  = access_cpu ? wb_in_we_i : wb_mam_we_o;

      assign wb_in_ack_o = access_cpu ? wb_out_ack_o : 1'b0;
      assign wb_in_err_o = access_cpu ? wb_out_err_o : 1'b0;
      assign wb_in_rty_o = access_cpu ? wb_out_rty_o : 1'b0;
      assign wb_in_dat_o = access_cpu ? wb_out_dat_o : {DW{1'b0}};

      assign wb_mam_ack_i = ~access_cpu ? wb_out_ack_o : 1'b0;
      assign wb_mam_err_i = ~access_cpu ? wb_out_err_o : 1'b0;
      assign wb_mam_rty_i = ~access_cpu ? wb_out_rty_o : 1'b0;
      assign wb_mam_dat_i = ~access_cpu ? wb_out_dat_o : {DW{1'b0}};
    end else begin : gen_bypass  // Select the bypass hardware path.
      assign wb_out_adr_i = wb_in_adr_i;
      assign wb_out_bte_i = wb_in_bte_i;
      assign wb_out_cti_i = wb_in_cti_i;
      assign wb_out_cyc_i = wb_in_cyc_i;
      assign wb_out_dat_i = wb_in_dat_i;
      assign wb_out_sel_i = wb_in_sel_i;
      assign wb_out_stb_i = wb_in_stb_i;
      assign wb_out_we_i  = wb_in_we_i;

      assign wb_in_ack_o = wb_out_ack_o;
      assign wb_in_err_o = wb_out_err_o;
      assign wb_in_rty_o = wb_out_rty_o;
      assign wb_in_dat_o = wb_out_dat_o;

      assign wb_mam_ack_i = 1'b0;
      assign wb_mam_err_i = 1'b0;
      assign wb_mam_rty_i = 1'b0;
      assign wb_mam_dat_i = {DW{1'b0}};
    end
  endgenerate
endmodule
