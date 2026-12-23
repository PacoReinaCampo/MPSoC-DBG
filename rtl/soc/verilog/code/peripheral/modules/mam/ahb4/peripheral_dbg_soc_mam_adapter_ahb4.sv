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

module peripheral_dbg_soc_mam_adapter_ahb4 #(
  // Bus dimensions and selection of the debug access path.
  parameter PLEN      = 32,
  parameter XLEN      = 32,
  parameter USE_DEBUG = 1
) (
  // AHB4 SLAVE interface: input side (from CPU)
  input             ahb4_in_clk_i,
  input             ahb4_in_rst_i,
  input             ahb4_in_hsel_i,
  input  [PLEN-1:0] ahb4_in_haddr_i,
  input  [XLEN-1:0] ahb4_in_hwdata_i,
  output [XLEN-1:0] ahb4_in_hrdata_o,
  input             ahb4_in_hwrite_i,
  input  [     2:0] ahb4_in_hsize_i,
  input  [     2:0] ahb4_in_hburst_i,
  input  [     3:0] ahb4_in_hprot_i,
  input  [     1:0] ahb4_in_htrans_i,
  input             ahb4_in_hmastlock_i,
  output            ahb4_in_hready_o,
  output            ahb4_in_hresp_o,

  // AHB4 MASTER interface: output side (to memory)
  output            ahb4_out_clk_i,
  output            ahb4_out_rst_i,
  output            ahb4_out_hsel_i,
  output [PLEN-1:0] ahb4_out_haddr_i,
  output [XLEN-1:0] ahb4_out_hwdata_i,
  input  [XLEN-1:0] ahb4_out_hrdata_o,
  output            ahb4_out_hwrite_i,
  output [     2:0] ahb4_out_hsize_i,
  output [     2:0] ahb4_out_hburst_i,
  output [     3:0] ahb4_out_hprot_i,
  output [     1:0] ahb4_out_htrans_i,
  output            ahb4_out_hmastlock_i,
  input             ahb4_out_hready_o,
  input             ahb4_out_hresp_o,

  // MAM AHB4 MASTER interface (incoming)
  input             ahb4_mam_hsel_o,
  input  [PLEN-1:0] ahb4_mam_haddr_o,
  input  [XLEN-1:0] ahb4_mam_hwdata_o,
  output [XLEN-1:0] ahb4_mam_hrdata_i,
  input             ahb4_mam_hwrite_o,
  input  [     2:0] ahb4_mam_hsize_o,
  input  [     2:0] ahb4_mam_hburst_o,
  input  [     3:0] ahb4_mam_hprot_o,
  input  [     1:0] ahb4_mam_htrans_o,
  input             ahb4_mam_hmastlock_o,
  output            ahb4_mam_hready_i,
  output            ahb4_mam_hresp_i
);

  assign ahb4_out_clk_i = ahb4_in_clk_i;
  assign ahb4_out_rst_i = ahb4_in_rst_i;

  generate
    // Elaborate the DBG hardware for this configuration.
    if (USE_DEBUG == 1) begin : gen_dbg
      // State encodings for the transfer sequencer.
      localparam [1:0] STATE_IDLE = 2'd0;
      localparam [1:0] STATE_MAM = 2'd1;
      localparam [1:0] STATE_CPU = 2'd2;

      // Track ownership of the shared bus.
      reg [1:0] arb_state;
      reg       data_is_cpu;

      // Arbitrate memory accesses between debug and processor requests.
      wire mam_req = ahb4_mam_hsel_o && ahb4_mam_htrans_o[1];
      wire cpu_req = ahb4_in_hsel_i && ahb4_in_htrans_i[1];
      wire addr_is_cpu = (arb_state == STATE_CPU) || ((arb_state == STATE_IDLE) && !mam_req);

      // Update arb_state, data_is_cpu on the rising edge of ahb4_in_clk_i.
      always @(posedge ahb4_in_clk_i) begin : p_arb_state
        if (ahb4_in_rst_i) begin
          arb_state   <= STATE_IDLE;
          data_is_cpu <= 1'b1;
        end else if (ahb4_out_hready_o) begin
          data_is_cpu <= addr_is_cpu;
          case (arb_state)
            STATE_IDLE: begin
              if (mam_req) arb_state <= STATE_MAM;
              else if (cpu_req) arb_state <= STATE_CPU;
            end
            STATE_MAM: begin
              if (!mam_req) arb_state <= cpu_req ? STATE_CPU : STATE_IDLE;
            end
            STATE_CPU: begin
              if (!cpu_req) arb_state <= mam_req ? STATE_MAM : STATE_IDLE;
            end
            default: arb_state <= STATE_IDLE;
          endcase
        end
      end

      assign ahb4_out_hsel_i      = addr_is_cpu ? ahb4_in_hsel_i : ahb4_mam_hsel_o;
      assign ahb4_out_haddr_i     = addr_is_cpu ? ahb4_in_haddr_i : ahb4_mam_haddr_o;
      assign ahb4_out_hwrite_i    = addr_is_cpu ? ahb4_in_hwrite_i : ahb4_mam_hwrite_o;
      assign ahb4_out_hsize_i     = addr_is_cpu ? ahb4_in_hsize_i : ahb4_mam_hsize_o;
      assign ahb4_out_hburst_i    = addr_is_cpu ? ahb4_in_hburst_i : ahb4_mam_hburst_o;
      assign ahb4_out_hprot_i     = addr_is_cpu ? ahb4_in_hprot_i : ahb4_mam_hprot_o;
      assign ahb4_out_htrans_i    = addr_is_cpu ? ahb4_in_htrans_i : ahb4_mam_htrans_o;
      assign ahb4_out_hmastlock_i = addr_is_cpu ? ahb4_in_hmastlock_i : ahb4_mam_hmastlock_o;
      assign ahb4_out_hwdata_i    = data_is_cpu ? ahb4_in_hwdata_i : ahb4_mam_hwdata_o;

      assign ahb4_in_hrdata_o = data_is_cpu ? ahb4_out_hrdata_o : {XLEN{1'b0}};
      assign ahb4_in_hready_o = addr_is_cpu ? ahb4_out_hready_o : 1'b0;
      assign ahb4_in_hresp_o  = data_is_cpu ? ahb4_out_hresp_o : 1'b0;

      assign ahb4_mam_hrdata_i = ~data_is_cpu ? ahb4_out_hrdata_o : {XLEN{1'b0}};
      assign ahb4_mam_hready_i = ~addr_is_cpu ? ahb4_out_hready_o : 1'b0;
      assign ahb4_mam_hresp_i  = ~data_is_cpu ? ahb4_out_hresp_o : 1'b0;
    end else begin : gen_bypass  // Select the bypass hardware path.
      assign ahb4_out_hsel_i      = ahb4_in_hsel_i;
      assign ahb4_out_haddr_i     = ahb4_in_haddr_i;
      assign ahb4_out_hwdata_i    = ahb4_in_hwdata_i;
      assign ahb4_out_hwrite_i    = ahb4_in_hwrite_i;
      assign ahb4_out_hsize_i     = ahb4_in_hsize_i;
      assign ahb4_out_hburst_i    = ahb4_in_hburst_i;
      assign ahb4_out_hprot_i     = ahb4_in_hprot_i;
      assign ahb4_out_htrans_i    = ahb4_in_htrans_i;
      assign ahb4_out_hmastlock_i = ahb4_in_hmastlock_i;

      assign ahb4_in_hrdata_o = ahb4_out_hrdata_o;
      assign ahb4_in_hready_o = ahb4_out_hready_o;
      assign ahb4_in_hresp_o  = ahb4_out_hresp_o;

      assign ahb4_mam_hrdata_i = {XLEN{1'b0}};
      assign ahb4_mam_hready_i = 1'b0;
      assign ahb4_mam_hresp_i  = 1'b0;
    end
  endgenerate
endmodule
