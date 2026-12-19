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
//              MPSoC-DBG CPU                                                 //
//              Debug Interface                                               //
//              PU-OR1K                                                       //
//              AMBA4 AXI4 Bus Interface                                      //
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
//   Nathan Yawn <nathan.yawn@opencores.org>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

module peripheral_dbg_pu_or1k_axi4_verilog (
  // JTAG Signals
  input  wire         tck_i,
  input  wire         tdi_i,
  output wire         tdo_o,
  input  wire         rst_i,
  input  wire         shift_dr_i,
  input  wire         pause_dr_i,
  input  wire         update_dr_i,
  input  wire         capture_dr_i,
  input  wire         debug_select_i,

  // AXI4 Master Interface
  input  wire         aclk,
  input  wire         aresetn,
  output wire [  3:0] m_axi_awid,
  output wire [ 31:0] m_axi_awaddr,
  output wire [  7:0] m_axi_awlen,
  output wire [  2:0] m_axi_awsize,
  output wire [  1:0] m_axi_awburst,
  output wire         m_axi_awlock,
  output wire [  3:0] m_axi_awcache,
  output wire [  2:0] m_axi_awprot,
  output wire [  3:0] m_axi_awqos,
  output wire         m_axi_awvalid,
  input  wire         m_axi_awready,
  output wire [ 31:0] m_axi_wdata,
  output wire [  3:0] m_axi_wstrb,
  output wire         m_axi_wlast,
  output wire         m_axi_wvalid,
  input  wire         m_axi_wready,
  input  wire [  3:0] m_axi_bid,
  input  wire [  1:0] m_axi_bresp,
  input  wire         m_axi_bvalid,
  output wire         m_axi_bready,
  output wire [  3:0] m_axi_arid,
  output wire [ 31:0] m_axi_araddr,
  output wire [  7:0] m_axi_arlen,
  output wire [  2:0] m_axi_arsize,
  output wire [  1:0] m_axi_arburst,
  output wire         m_axi_arlock,
  output wire [  3:0] m_axi_arcache,
  output wire [  2:0] m_axi_arprot,
  output wire [  3:0] m_axi_arqos,
  output wire         m_axi_arvalid,
  input  wire         m_axi_arready,
  input  wire [  3:0] m_axi_rid,
  input  wire [ 31:0] m_axi_rdata,
  input  wire [  1:0] m_axi_rresp,
  input  wire         m_axi_rlast,
  input  wire         m_axi_rvalid,
  output wire         m_axi_rready,

  // CPU Signals
  input  wire         cpu0_clk_i,
  output wire [ 31:0] cpu0_addr_o,
  input  wire [ 31:0] cpu0_data_i,
  output wire [ 31:0] cpu0_data_o,
  input  wire         cpu0_bp_i,
  output wire         cpu0_stall_o,
  output wire         cpu0_stb_o,
  output wire         cpu0_we_o,
  input  wire         cpu0_ack_i,
  output wire         cpu0_rst_o,
  input  wire         cpu1_clk_i,
  output wire [ 31:0] cpu1_addr_o,
  input  wire [ 31:0] cpu1_data_i,
  output wire [ 31:0] cpu1_data_o,
  input  wire         cpu1_bp_i,
  output wire         cpu1_stall_o,
  output wire         cpu1_stb_o,
  output wire         cpu1_we_o,
  input  wire         cpu1_ack_i,
  output wire         cpu1_rst_o,

  // AXI4 JSP Slave Interface
  input  wire [  3:0] s_axi_awid,
  input  wire [ 11:0] s_axi_awaddr,
  input  wire [  7:0] s_axi_awlen,
  input  wire [  2:0] s_axi_awsize,
  input  wire [  1:0] s_axi_awburst,
  input  wire         s_axi_awlock,
  input  wire [  3:0] s_axi_awcache,
  input  wire [  2:0] s_axi_awprot,
  input  wire [  3:0] s_axi_awqos,
  input  wire         s_axi_awvalid,
  output wire         s_axi_awready,
  input  wire [ 31:0] s_axi_wdata,
  input  wire [  3:0] s_axi_wstrb,
  input  wire         s_axi_wlast,
  input  wire         s_axi_wvalid,
  output wire         s_axi_wready,
  output wire [  3:0] s_axi_bid,
  output wire [  1:0] s_axi_bresp,
  output wire         s_axi_bvalid,
  input  wire         s_axi_bready,
  input  wire [  3:0] s_axi_arid,
  input  wire [ 11:0] s_axi_araddr,
  input  wire [  7:0] s_axi_arlen,
  input  wire [  2:0] s_axi_arsize,
  input  wire [  1:0] s_axi_arburst,
  input  wire         s_axi_arlock,
  input  wire [  3:0] s_axi_arcache,
  input  wire [  2:0] s_axi_arprot,
  input  wire [  3:0] s_axi_arqos,
  input  wire         s_axi_arvalid,
  output wire         s_axi_arready,
  output wire [  3:0] s_axi_rid,
  output wire [ 31:0] s_axi_rdata,
  output wire [  1:0] s_axi_rresp,
  output wire         s_axi_rlast,
  output wire         s_axi_rvalid,
  input  wire         s_axi_rready,

  // Interrupt
  output wire         int_o
);

  peripheral_dbg_pu_or1k_top u_dbg (
    .tck_i               (tck_i),
    .tdi_i               (tdi_i),
    .tdo_o               (tdo_o),
    .rst_i               (rst_i),
    .shift_dr_i          (shift_dr_i),
    .pause_dr_i          (pause_dr_i),
    .update_dr_i         (update_dr_i),
    .capture_dr_i        (capture_dr_i),
    .debug_select_i      (debug_select_i),
    .axi4_aclk_i         (aclk),
    .axi4_aresetn_i      (aresetn),
    .axi4_awid_o         (m_axi_awid),
    .axi4_awaddr_o       (m_axi_awaddr),
    .axi4_awlen_o        (m_axi_awlen),
    .axi4_awsize_o       (m_axi_awsize),
    .axi4_awburst_o      (m_axi_awburst),
    .axi4_awlock_o       (m_axi_awlock),
    .axi4_awcache_o      (m_axi_awcache),
    .axi4_awprot_o       (m_axi_awprot),
    .axi4_awqos_o        (m_axi_awqos),
    .axi4_awvalid_o      (m_axi_awvalid),
    .axi4_awready_i      (m_axi_awready),
    .axi4_wdata_o        (m_axi_wdata),
    .axi4_wstrb_o        (m_axi_wstrb),
    .axi4_wlast_o        (m_axi_wlast),
    .axi4_wvalid_o       (m_axi_wvalid),
    .axi4_wready_i       (m_axi_wready),
    .axi4_bid_i          (m_axi_bid),
    .axi4_bresp_i        (m_axi_bresp),
    .axi4_bvalid_i       (m_axi_bvalid),
    .axi4_bready_o       (m_axi_bready),
    .axi4_arid_o         (m_axi_arid),
    .axi4_araddr_o       (m_axi_araddr),
    .axi4_arlen_o        (m_axi_arlen),
    .axi4_arsize_o       (m_axi_arsize),
    .axi4_arburst_o      (m_axi_arburst),
    .axi4_arlock_o       (m_axi_arlock),
    .axi4_arcache_o      (m_axi_arcache),
    .axi4_arprot_o       (m_axi_arprot),
    .axi4_arqos_o        (m_axi_arqos),
    .axi4_arvalid_o      (m_axi_arvalid),
    .axi4_arready_i      (m_axi_arready),
    .axi4_rid_i          (m_axi_rid),
    .axi4_rdata_i        (m_axi_rdata),
    .axi4_rresp_i        (m_axi_rresp),
    .axi4_rlast_i        (m_axi_rlast),
    .axi4_rvalid_i       (m_axi_rvalid),
    .axi4_rready_o       (m_axi_rready),
    .cpu0_clk_i          (cpu0_clk_i),
    .cpu0_addr_o         (cpu0_addr_o),
    .cpu0_data_i         (cpu0_data_i),
    .cpu0_data_o         (cpu0_data_o),
    .cpu0_bp_i           (cpu0_bp_i),
    .cpu0_stall_o        (cpu0_stall_o),
    .cpu0_stb_o          (cpu0_stb_o),
    .cpu0_we_o           (cpu0_we_o),
    .cpu0_ack_i          (cpu0_ack_i),
    .cpu0_rst_o          (cpu0_rst_o),
    .cpu1_clk_i          (cpu1_clk_i),
    .cpu1_addr_o         (cpu1_addr_o),
    .cpu1_data_i         (cpu1_data_i),
    .cpu1_data_o         (cpu1_data_o),
    .cpu1_bp_i           (cpu1_bp_i),
    .cpu1_stall_o        (cpu1_stall_o),
    .cpu1_stb_o          (cpu1_stb_o),
    .cpu1_we_o           (cpu1_we_o),
    .cpu1_ack_i          (cpu1_ack_i),
    .cpu1_rst_o          (cpu1_rst_o),
    .axi4_jsp_awid_i     (s_axi_awid),
    .axi4_jsp_awaddr_i   ({20'b0, s_axi_awaddr}),
    .axi4_jsp_awlen_i    (s_axi_awlen),
    .axi4_jsp_awsize_i   (s_axi_awsize),
    .axi4_jsp_awburst_i  (s_axi_awburst),
    .axi4_jsp_awlock_i   (s_axi_awlock),
    .axi4_jsp_awcache_i  (s_axi_awcache),
    .axi4_jsp_awprot_i   (s_axi_awprot),
    .axi4_jsp_awqos_i    (s_axi_awqos),
    .axi4_jsp_awvalid_i  (s_axi_awvalid),
    .axi4_jsp_awready_o  (s_axi_awready),
    .axi4_jsp_wdata_i    (s_axi_wdata),
    .axi4_jsp_wstrb_i    (s_axi_wstrb),
    .axi4_jsp_wlast_i    (s_axi_wlast),
    .axi4_jsp_wvalid_i   (s_axi_wvalid),
    .axi4_jsp_wready_o   (s_axi_wready),
    .axi4_jsp_bid_o      (s_axi_bid),
    .axi4_jsp_bresp_o    (s_axi_bresp),
    .axi4_jsp_bvalid_o   (s_axi_bvalid),
    .axi4_jsp_bready_i   (s_axi_bready),
    .axi4_jsp_arid_i     (s_axi_arid),
    .axi4_jsp_araddr_i   ({20'b0, s_axi_araddr}),
    .axi4_jsp_arlen_i    (s_axi_arlen),
    .axi4_jsp_arsize_i   (s_axi_arsize),
    .axi4_jsp_arburst_i  (s_axi_arburst),
    .axi4_jsp_arlock_i   (s_axi_arlock),
    .axi4_jsp_arcache_i  (s_axi_arcache),
    .axi4_jsp_arprot_i   (s_axi_arprot),
    .axi4_jsp_arqos_i    (s_axi_arqos),
    .axi4_jsp_arvalid_i  (s_axi_arvalid),
    .axi4_jsp_arready_o  (s_axi_arready),
    .axi4_jsp_rid_o      (s_axi_rid),
    .axi4_jsp_rdata_o    (s_axi_rdata),
    .axi4_jsp_rresp_o    (s_axi_rresp),
    .axi4_jsp_rlast_o    (s_axi_rlast),
    .axi4_jsp_rvalid_o   (s_axi_rvalid),
    .axi4_jsp_rready_i   (s_axi_rready),
    .int_o               (int_o)
  );

endmodule
