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
//              Debug Interface                                               //
//              SoC OpenSoCDebug                                                       //
//              AMBA4 AXI4 Bus Interface                                      //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2025 by the author(s)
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
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

// Model a word-addressed AXI4 memory for debug transactions.
module peripheral_dbg_ram_b3_axi4 #(
  // Word width, address width and memory depth.
  parameter DW        = 32,
  parameter AW        = 32,
  parameter MEM_WORDS = 256
) (
  // Clock, reset and memory bus signals.
  input               axi4_aclk_i,
  input               axi4_aresetn_i,
  input      [   3:0] axi4_awid_i,
  input      [AW-1:0] axi4_awaddr_i,
  input      [   7:0] axi4_awlen_i,
  input      [   2:0] axi4_awsize_i,
  input      [   1:0] axi4_awburst_i,
  input               axi4_awlock_i,
  input      [   3:0] axi4_awcache_i,
  input      [   2:0] axi4_awprot_i,
  input      [   3:0] axi4_awqos_i,
  input               axi4_awvalid_i,
  output reg          axi4_awready_o,
  input      [DW-1:0] axi4_wdata_i,
  input      [   3:0] axi4_wstrb_i,
  input               axi4_wlast_i,
  input               axi4_wvalid_i,
  output reg          axi4_wready_o,
  output reg [   3:0] axi4_bid_o,
  output reg [   1:0] axi4_bresp_o,
  output reg          axi4_bvalid_o,
  input               axi4_bready_i,
  input      [   3:0] axi4_arid_i,
  input      [AW-1:0] axi4_araddr_i,
  input      [   7:0] axi4_arlen_i,
  input      [   2:0] axi4_arsize_i,
  input      [   1:0] axi4_arburst_i,
  input               axi4_arlock_i,
  input      [   3:0] axi4_arcache_i,
  input      [   2:0] axi4_arprot_i,
  input      [   3:0] axi4_arqos_i,
  input               axi4_arvalid_i,
  output reg          axi4_arready_o,
  output reg [   3:0] axi4_rid_o,
  output reg [DW-1:0] axi4_rdata_o,
  output reg [   1:0] axi4_rresp_o,
  output reg          axi4_rlast_o,
  output reg          axi4_rvalid_o,
  input               axi4_rready_i
);
  // Memory words and access state.
  reg     [DW-1:0] mem     [0:MEM_WORDS-1];
  reg              aw_seen;
  reg              w_seen;
  reg     [   7:0] w_idx;
  reg     [   3:0] w_id;
  reg     [DW-1:0] w_dat;
  reg     [   3:0] w_strb;
  integer          i;

  // Accept write addresses and data independently and hold responses until ready.
  always @(posedge axi4_aclk_i or negedge axi4_aresetn_i) begin : p_memory_access
    if (!axi4_aresetn_i) begin
      axi4_awready_o <= 1'b1;
      axi4_wready_o  <= 1'b1;
      axi4_bid_o     <= 4'h0;
      axi4_bresp_o   <= 2'b00;
      axi4_bvalid_o  <= 1'b0;
      axi4_arready_o <= 1'b1;
      axi4_rid_o     <= 4'h0;
      axi4_rdata_o   <= 32'h0;
      axi4_rresp_o   <= 2'b00;
      axi4_rlast_o   <= 1'b0;
      axi4_rvalid_o  <= 1'b0;
      aw_seen        <= 1'b0;
      w_seen         <= 1'b0;
      w_idx          <= 8'h0;
      w_id           <= 4'h0;
      w_dat          <= 32'h0;
      w_strb         <= 4'h0;
      for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'h0;
    end else begin
      if (axi4_bvalid_o && axi4_bready_i) axi4_bvalid_o <= 1'b0;

      if (axi4_awvalid_i && axi4_awready_o && axi4_wvalid_i && axi4_wready_o) begin
        if (axi4_wstrb_i[0]) mem[axi4_awaddr_i[9:2]][7:0] <= axi4_wdata_i[7:0];
        if (axi4_wstrb_i[1]) mem[axi4_awaddr_i[9:2]][15:8] <= axi4_wdata_i[15:8];
        if (axi4_wstrb_i[2]) mem[axi4_awaddr_i[9:2]][23:16] <= axi4_wdata_i[23:16];
        if (axi4_wstrb_i[3]) mem[axi4_awaddr_i[9:2]][31:24] <= axi4_wdata_i[31:24];
        axi4_bid_o    <= axi4_awid_i;
        axi4_bresp_o  <= 2'b00;
        axi4_bvalid_o <= 1'b1;
      end else begin
        if (axi4_awvalid_i && axi4_awready_o) begin
          aw_seen <= 1'b1;
          w_idx   <= axi4_awaddr_i[9:2];
          w_id    <= axi4_awid_i;
        end
        if (axi4_wvalid_i && axi4_wready_o) begin
          w_seen <= 1'b1;
          w_dat  <= axi4_wdata_i;
          w_strb <= axi4_wstrb_i;
        end
        if ((aw_seen || (axi4_awvalid_i && axi4_awready_o)) && (w_seen || (axi4_wvalid_i && axi4_wready_o))) begin
          if ((w_seen ? w_strb[0] : axi4_wstrb_i[0]))
            mem[aw_seen?w_idx : axi4_awaddr_i[9:2]][7:0] <= w_seen ? w_dat[7:0] : axi4_wdata_i[7:0];
          if ((w_seen ? w_strb[1] : axi4_wstrb_i[1]))
            mem[aw_seen?w_idx : axi4_awaddr_i[9:2]][15:8] <= w_seen ? w_dat[15:8] : axi4_wdata_i[15:8];
          if ((w_seen ? w_strb[2] : axi4_wstrb_i[2]))
            mem[aw_seen?w_idx : axi4_awaddr_i[9:2]][23:16] <= w_seen ? w_dat[23:16] : axi4_wdata_i[23:16];
          if ((w_seen ? w_strb[3] : axi4_wstrb_i[3]))
            mem[aw_seen?w_idx : axi4_awaddr_i[9:2]][31:24] <= w_seen ? w_dat[31:24] : axi4_wdata_i[31:24];
          axi4_bid_o    <= aw_seen ? w_id : axi4_awid_i;
          axi4_bresp_o  <= 2'b00;
          axi4_bvalid_o <= 1'b1;
          aw_seen       <= 1'b0;
          w_seen        <= 1'b0;
        end
      end

      if (axi4_rvalid_o && axi4_rready_i) begin
        axi4_rvalid_o <= 1'b0;
        axi4_rlast_o  <= 1'b0;
      end else if (axi4_arvalid_i && axi4_arready_o) begin
        axi4_rid_o    <= axi4_arid_i;
        axi4_rdata_o  <= mem[axi4_araddr_i[9:2]];
        axi4_rresp_o  <= 2'b00;
        axi4_rlast_o  <= 1'b1;
        axi4_rvalid_o <= 1'b1;
      end
    end
  end
endmodule
