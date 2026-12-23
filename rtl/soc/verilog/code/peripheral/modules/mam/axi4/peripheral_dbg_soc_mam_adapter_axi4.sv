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

module peripheral_dbg_soc_mam_adapter_axi4 #(
  // Bus dimensions and selection of the debug access path.
  parameter  PLEN      = 32,
  parameter  XLEN      = 32,
  parameter  USE_DEBUG = 1,
  // Define sw.
  localparam SW        = XLEN / 8
) (
  // AXI4 SLAVE interface: input side (from CPU)
  input             axi4_in_clk_i,
  input             axi4_in_rst_i,
  input  [     3:0] axi4_in_awid_i,
  input  [PLEN-1:0] axi4_in_awaddr_i,
  input  [     7:0] axi4_in_awlen_i,
  input  [     2:0] axi4_in_awsize_i,
  input  [     1:0] axi4_in_awburst_i,
  input             axi4_in_awlock_i,
  input  [     3:0] axi4_in_awcache_i,
  input  [     2:0] axi4_in_awprot_i,
  input  [     3:0] axi4_in_awqos_i,
  input             axi4_in_awvalid_i,
  output            axi4_in_awready_o,
  input  [XLEN-1:0] axi4_in_wdata_i,
  input  [SW  -1:0] axi4_in_wstrb_i,
  input             axi4_in_wlast_i,
  input             axi4_in_wvalid_i,
  output            axi4_in_wready_o,
  output [     3:0] axi4_in_bid_o,
  output [     1:0] axi4_in_bresp_o,
  output            axi4_in_bvalid_o,
  input             axi4_in_bready_i,
  input  [     3:0] axi4_in_arid_i,
  input  [PLEN-1:0] axi4_in_araddr_i,
  input  [     7:0] axi4_in_arlen_i,
  input  [     2:0] axi4_in_arsize_i,
  input  [     1:0] axi4_in_arburst_i,
  input             axi4_in_arlock_i,
  input  [     3:0] axi4_in_arcache_i,
  input  [     2:0] axi4_in_arprot_i,
  input  [     3:0] axi4_in_arqos_i,
  input             axi4_in_arvalid_i,
  output            axi4_in_arready_o,
  output [     3:0] axi4_in_rid_o,
  output [XLEN-1:0] axi4_in_rdata_o,
  output [     1:0] axi4_in_rresp_o,
  output            axi4_in_rlast_o,
  output            axi4_in_rvalid_o,
  input             axi4_in_rready_i,

  // AXI4 MASTER interface: output side (to memory)
  output            axi4_out_clk_i,
  output            axi4_out_rst_i,
  output [     3:0] axi4_out_awid_i,
  output [PLEN-1:0] axi4_out_awaddr_i,
  output [     7:0] axi4_out_awlen_i,
  output [     2:0] axi4_out_awsize_i,
  output [     1:0] axi4_out_awburst_i,
  output            axi4_out_awlock_i,
  output [     3:0] axi4_out_awcache_i,
  output [     2:0] axi4_out_awprot_i,
  output [     3:0] axi4_out_awqos_i,
  output            axi4_out_awvalid_i,
  input             axi4_out_awready_o,
  output [XLEN-1:0] axi4_out_wdata_i,
  output [SW  -1:0] axi4_out_wstrb_i,
  output            axi4_out_wlast_i,
  output            axi4_out_wvalid_i,
  input             axi4_out_wready_o,
  input  [     3:0] axi4_out_bid_o,
  input  [     1:0] axi4_out_bresp_o,
  input             axi4_out_bvalid_o,
  output            axi4_out_bready_i,
  output [     3:0] axi4_out_arid_i,
  output [PLEN-1:0] axi4_out_araddr_i,
  output [     7:0] axi4_out_arlen_i,
  output [     2:0] axi4_out_arsize_i,
  output [     1:0] axi4_out_arburst_i,
  output            axi4_out_arlock_i,
  output [     3:0] axi4_out_arcache_i,
  output [     2:0] axi4_out_arprot_i,
  output [     3:0] axi4_out_arqos_i,
  output            axi4_out_arvalid_i,
  input             axi4_out_arready_o,
  input  [     3:0] axi4_out_rid_o,
  input  [XLEN-1:0] axi4_out_rdata_o,
  input  [     1:0] axi4_out_rresp_o,
  input             axi4_out_rlast_o,
  input             axi4_out_rvalid_o,
  output            axi4_out_rready_i,

  // MAM AXI4 MASTER interface (incoming)
  input  [     3:0] axi4_mam_awid_o,
  input  [PLEN-1:0] axi4_mam_awaddr_o,
  input  [     7:0] axi4_mam_awlen_o,
  input  [     2:0] axi4_mam_awsize_o,
  input  [     1:0] axi4_mam_awburst_o,
  input             axi4_mam_awlock_o,
  input  [     3:0] axi4_mam_awcache_o,
  input  [     2:0] axi4_mam_awprot_o,
  input  [     3:0] axi4_mam_awqos_o,
  input             axi4_mam_awvalid_o,
  output            axi4_mam_awready_i,
  input  [XLEN-1:0] axi4_mam_wdata_o,
  input  [SW  -1:0] axi4_mam_wstrb_o,
  input             axi4_mam_wlast_o,
  input             axi4_mam_wvalid_o,
  output            axi4_mam_wready_i,
  output [     3:0] axi4_mam_bid_i,
  output [     1:0] axi4_mam_bresp_i,
  output            axi4_mam_bvalid_i,
  input             axi4_mam_bready_o,
  input  [     3:0] axi4_mam_arid_o,
  input  [PLEN-1:0] axi4_mam_araddr_o,
  input  [     7:0] axi4_mam_arlen_o,
  input  [     2:0] axi4_mam_arsize_o,
  input  [     1:0] axi4_mam_arburst_o,
  input             axi4_mam_arlock_o,
  input  [     3:0] axi4_mam_arcache_o,
  input  [     2:0] axi4_mam_arprot_o,
  input  [     3:0] axi4_mam_arqos_o,
  input             axi4_mam_arvalid_o,
  output            axi4_mam_arready_i,
  output [     3:0] axi4_mam_rid_i,
  output [XLEN-1:0] axi4_mam_rdata_i,
  output [     1:0] axi4_mam_rresp_i,
  output            axi4_mam_rlast_i,
  output            axi4_mam_rvalid_i,
  input             axi4_mam_rready_o
);

  assign axi4_out_clk_i = axi4_in_clk_i;
  assign axi4_out_rst_i = axi4_in_rst_i;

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
      wire       mam_active;
      assign mam_active = axi4_mam_awvalid_o || axi4_mam_wvalid_o || axi4_mam_bready_o || axi4_mam_arvalid_o ||
        axi4_mam_rready_o;

      // The CPU retains the bus while requesting a transfer or accepting a response.
      wire cpu_active;
      assign
        cpu_active = axi4_in_awvalid_i || axi4_in_wvalid_i || axi4_in_bready_i || axi4_in_arvalid_i || axi4_in_rready_i;

      // Route the CPU by default when idle. A simultaneous MAM request has priority.
      wire access_cpu = (arb_state == STATE_CPU) || ((arb_state == STATE_IDLE) && !mam_active);

      // Update arb_state on the rising edge of axi4_in_clk_i.
      always @(posedge axi4_in_clk_i) begin : p_arb_state
        if (axi4_in_rst_i) begin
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

      assign axi4_out_awid_i    = access_cpu ? axi4_in_awid_i : axi4_mam_awid_o;
      assign axi4_out_awaddr_i  = access_cpu ? axi4_in_awaddr_i : axi4_mam_awaddr_o;
      assign axi4_out_awlen_i   = access_cpu ? axi4_in_awlen_i : axi4_mam_awlen_o;
      assign axi4_out_awsize_i  = access_cpu ? axi4_in_awsize_i : axi4_mam_awsize_o;
      assign axi4_out_awburst_i = access_cpu ? axi4_in_awburst_i : axi4_mam_awburst_o;
      assign axi4_out_awlock_i  = access_cpu ? axi4_in_awlock_i : axi4_mam_awlock_o;
      assign axi4_out_awcache_i = access_cpu ? axi4_in_awcache_i : axi4_mam_awcache_o;
      assign axi4_out_awprot_i  = access_cpu ? axi4_in_awprot_i : axi4_mam_awprot_o;
      assign axi4_out_awqos_i   = access_cpu ? axi4_in_awqos_i : axi4_mam_awqos_o;
      assign axi4_out_awvalid_i = access_cpu ? axi4_in_awvalid_i : axi4_mam_awvalid_o;
      assign axi4_out_wdata_i   = access_cpu ? axi4_in_wdata_i : axi4_mam_wdata_o;
      assign axi4_out_wstrb_i   = access_cpu ? axi4_in_wstrb_i : axi4_mam_wstrb_o;
      assign axi4_out_wlast_i   = access_cpu ? axi4_in_wlast_i : axi4_mam_wlast_o;
      assign axi4_out_wvalid_i  = access_cpu ? axi4_in_wvalid_i : axi4_mam_wvalid_o;
      assign axi4_out_bready_i  = access_cpu ? axi4_in_bready_i : axi4_mam_bready_o;
      assign axi4_out_arid_i    = access_cpu ? axi4_in_arid_i : axi4_mam_arid_o;
      assign axi4_out_araddr_i  = access_cpu ? axi4_in_araddr_i : axi4_mam_araddr_o;
      assign axi4_out_arlen_i   = access_cpu ? axi4_in_arlen_i : axi4_mam_arlen_o;
      assign axi4_out_arsize_i  = access_cpu ? axi4_in_arsize_i : axi4_mam_arsize_o;
      assign axi4_out_arburst_i = access_cpu ? axi4_in_arburst_i : axi4_mam_arburst_o;
      assign axi4_out_arlock_i  = access_cpu ? axi4_in_arlock_i : axi4_mam_arlock_o;
      assign axi4_out_arcache_i = access_cpu ? axi4_in_arcache_i : axi4_mam_arcache_o;
      assign axi4_out_arprot_i  = access_cpu ? axi4_in_arprot_i : axi4_mam_arprot_o;
      assign axi4_out_arqos_i   = access_cpu ? axi4_in_arqos_i : axi4_mam_arqos_o;
      assign axi4_out_arvalid_i = access_cpu ? axi4_in_arvalid_i : axi4_mam_arvalid_o;
      assign axi4_out_rready_i  = access_cpu ? axi4_in_rready_i : axi4_mam_rready_o;

      assign axi4_in_awready_o = access_cpu ? axi4_out_awready_o : 1'b0;
      assign axi4_in_wready_o  = access_cpu ? axi4_out_wready_o : 1'b0;
      assign axi4_in_bid_o     = access_cpu ? axi4_out_bid_o : 4'h0;
      assign axi4_in_bresp_o   = access_cpu ? axi4_out_bresp_o : 2'b00;
      assign axi4_in_bvalid_o  = access_cpu ? axi4_out_bvalid_o : 1'b0;
      assign axi4_in_arready_o = access_cpu ? axi4_out_arready_o : 1'b0;
      assign axi4_in_rid_o     = access_cpu ? axi4_out_rid_o : 4'h0;
      assign axi4_in_rdata_o   = access_cpu ? axi4_out_rdata_o : {XLEN{1'b0}};
      assign axi4_in_rresp_o   = access_cpu ? axi4_out_rresp_o : 2'b00;
      assign axi4_in_rlast_o   = access_cpu ? axi4_out_rlast_o : 1'b0;
      assign axi4_in_rvalid_o  = access_cpu ? axi4_out_rvalid_o : 1'b0;

      assign axi4_mam_awready_i = ~access_cpu ? axi4_out_awready_o : 1'b0;
      assign axi4_mam_wready_i  = ~access_cpu ? axi4_out_wready_o : 1'b0;
      assign axi4_mam_bid_i     = ~access_cpu ? axi4_out_bid_o : 4'h0;
      assign axi4_mam_bresp_i   = ~access_cpu ? axi4_out_bresp_o : 2'b00;
      assign axi4_mam_bvalid_i  = ~access_cpu ? axi4_out_bvalid_o : 1'b0;
      assign axi4_mam_arready_i = ~access_cpu ? axi4_out_arready_o : 1'b0;
      assign axi4_mam_rid_i     = ~access_cpu ? axi4_out_rid_o : 4'h0;
      assign axi4_mam_rdata_i   = ~access_cpu ? axi4_out_rdata_o : {XLEN{1'b0}};
      assign axi4_mam_rresp_i   = ~access_cpu ? axi4_out_rresp_o : 2'b00;
      assign axi4_mam_rlast_i   = ~access_cpu ? axi4_out_rlast_o : 1'b0;
      assign axi4_mam_rvalid_i  = ~access_cpu ? axi4_out_rvalid_o : 1'b0;
    end else begin : gen_bypass  // Select the bypass hardware path.
      assign axi4_out_awid_i    = axi4_in_awid_i;
      assign axi4_out_awaddr_i  = axi4_in_awaddr_i;
      assign axi4_out_awlen_i   = axi4_in_awlen_i;
      assign axi4_out_awsize_i  = axi4_in_awsize_i;
      assign axi4_out_awburst_i = axi4_in_awburst_i;
      assign axi4_out_awlock_i  = axi4_in_awlock_i;
      assign axi4_out_awcache_i = axi4_in_awcache_i;
      assign axi4_out_awprot_i  = axi4_in_awprot_i;
      assign axi4_out_awqos_i   = axi4_in_awqos_i;
      assign axi4_out_awvalid_i = axi4_in_awvalid_i;
      assign axi4_out_wdata_i   = axi4_in_wdata_i;
      assign axi4_out_wstrb_i   = axi4_in_wstrb_i;
      assign axi4_out_wlast_i   = axi4_in_wlast_i;
      assign axi4_out_wvalid_i  = axi4_in_wvalid_i;
      assign axi4_out_bready_i  = axi4_in_bready_i;
      assign axi4_out_arid_i    = axi4_in_arid_i;
      assign axi4_out_araddr_i  = axi4_in_araddr_i;
      assign axi4_out_arlen_i   = axi4_in_arlen_i;
      assign axi4_out_arsize_i  = axi4_in_arsize_i;
      assign axi4_out_arburst_i = axi4_in_arburst_i;
      assign axi4_out_arlock_i  = axi4_in_arlock_i;
      assign axi4_out_arcache_i = axi4_in_arcache_i;
      assign axi4_out_arprot_i  = axi4_in_arprot_i;
      assign axi4_out_arqos_i   = axi4_in_arqos_i;
      assign axi4_out_arvalid_i = axi4_in_arvalid_i;
      assign axi4_out_rready_i  = axi4_in_rready_i;

      assign axi4_in_awready_o = axi4_out_awready_o;
      assign axi4_in_wready_o  = axi4_out_wready_o;
      assign axi4_in_bid_o     = axi4_out_bid_o;
      assign axi4_in_bresp_o   = axi4_out_bresp_o;
      assign axi4_in_bvalid_o  = axi4_out_bvalid_o;
      assign axi4_in_arready_o = axi4_out_arready_o;
      assign axi4_in_rid_o     = axi4_out_rid_o;
      assign axi4_in_rdata_o   = axi4_out_rdata_o;
      assign axi4_in_rresp_o   = axi4_out_rresp_o;
      assign axi4_in_rlast_o   = axi4_out_rlast_o;
      assign axi4_in_rvalid_o  = axi4_out_rvalid_o;

      assign axi4_mam_awready_i = 1'b0;
      assign axi4_mam_wready_i  = 1'b0;
      assign axi4_mam_bid_i     = 4'h0;
      assign axi4_mam_bresp_i   = 2'b00;
      assign axi4_mam_bvalid_i  = 1'b0;
      assign axi4_mam_arready_i = 1'b0;
      assign axi4_mam_rid_i     = 4'h0;
      assign axi4_mam_rdata_i   = {XLEN{1'b0}};
      assign axi4_mam_rresp_i   = 2'b00;
      assign axi4_mam_rlast_i   = 1'b0;
      assign axi4_mam_rvalid_i  = 1'b0;
    end
  endgenerate
endmodule
