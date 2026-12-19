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

module peripheral_dbg_pu_riscv_axi4_verilog (
  // JTAG Signals
  input  wire         tck_i,
  input  wire         tdi_i,
  output wire         tdo_o,
  input  wire         tlr_i,
  input  wire         shift_dr_i,
  input  wire         pause_dr_i,
  input  wire         update_dr_i,
  input  wire         capture_dr_i,
  input  wire         debug_select_i,

  // AXI4 Master Interface
  input  wire         m_axi_aclk,
  input  wire         m_axi_aresetn,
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

  // AXI4 JSP Slave Interface
  input  wire         s_axi_aclk,
  input  wire         s_axi_aresetn,
  input  wire [  3:0] s_axi_awid,
  input  wire [ 11:0] s_axi_awaddr,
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
  input  wire         s_axi_arvalid,
  output wire         s_axi_arready,
  output wire [  3:0] s_axi_rid,
  output wire [ 31:0] s_axi_rdata,
  output wire [  1:0] s_axi_rresp,
  output wire         s_axi_rlast,
  output wire         s_axi_rvalid,
  input  wire         s_axi_rready,

  // Interrupt
  output wire         int_o,

  // CPU Signals
  input  wire         cpu_clk_i,
  input  wire         cpu_rstn_i,
  output wire [255:0] cpu_addr_o,
  input  wire [255:0] cpu_data_i,
  output wire [255:0] cpu_data_o,
  input  wire [  7:0] cpu_bp_i,
  output wire [  7:0] cpu_stall_o,
  output wire [  7:0] cpu_stb_o,
  output wire [  7:0] cpu_we_o,
  input  wire [  7:0] cpu_ack_i
);

  // The JSP occupies the low byte of each 32-bit register.
  assign s_axi_rdata[31:8] = 24'b0;

  peripheral_dbg_pu_riscv_top_axi4 u_dbg (
    .tck_i               (tck_i),
    .tdi_i               (tdi_i),
    .tdo_o               (tdo_o),
    .tlr_i               (tlr_i),
    .shift_dr_i          (shift_dr_i),
    .pause_dr_i          (pause_dr_i),
    .update_dr_i         (update_dr_i),
    .capture_dr_i        (capture_dr_i),
    .debug_select_i      (debug_select_i),
    .ACLK                (m_axi_aclk),
    .ARESETn             (m_axi_aresetn),
    .dbg_AWID            (m_axi_awid),
    .dbg_AWADDR          (m_axi_awaddr),
    .dbg_AWLEN           (m_axi_awlen),
    .dbg_AWSIZE          (m_axi_awsize),
    .dbg_AWBURST         (m_axi_awburst),
    .dbg_AWLOCK          (m_axi_awlock),
    .dbg_AWCACHE         (m_axi_awcache),
    .dbg_AWPROT          (m_axi_awprot),
    .dbg_AWQOS           (m_axi_awqos),
    .dbg_AWVALID         (m_axi_awvalid),
    .dbg_AWREADY         (m_axi_awready),
    .dbg_WDATA           (m_axi_wdata),
    .dbg_WSTRB           (m_axi_wstrb),
    .dbg_WLAST           (m_axi_wlast),
    .dbg_WVALID          (m_axi_wvalid),
    .dbg_WREADY          (m_axi_wready),
    .dbg_BID             (m_axi_bid),
    .dbg_BRESP           (m_axi_bresp),
    .dbg_BVALID          (m_axi_bvalid),
    .dbg_BREADY          (m_axi_bready),
    .dbg_ARID            (m_axi_arid),
    .dbg_ARADDR          (m_axi_araddr),
    .dbg_ARLEN           (m_axi_arlen),
    .dbg_ARSIZE          (m_axi_arsize),
    .dbg_ARBURST         (m_axi_arburst),
    .dbg_ARLOCK          (m_axi_arlock),
    .dbg_ARCACHE         (m_axi_arcache),
    .dbg_ARPROT          (m_axi_arprot),
    .dbg_ARQOS           (m_axi_arqos),
    .dbg_ARVALID         (m_axi_arvalid),
    .dbg_ARREADY         (m_axi_arready),
    .dbg_RID             (m_axi_rid),
    .dbg_RDATA           (m_axi_rdata),
    .dbg_RRESP           (m_axi_rresp),
    .dbg_RLAST           (m_axi_rlast),
    .dbg_RVALID          (m_axi_rvalid),
    .dbg_RREADY          (m_axi_rready),
    .jsp_ACLK            (s_axi_aclk),
    .jsp_ARESETn         (s_axi_aresetn),
    .jsp_AWID            (s_axi_awid),
    .jsp_AWADDR          (s_axi_awaddr[4:2]),
    .jsp_AWVALID         (s_axi_awvalid),
    .jsp_AWREADY         (s_axi_awready),
    .jsp_WDATA           (s_axi_wdata[7:0]),
    .jsp_WSTRB           (s_axi_wstrb[0]),
    .jsp_WLAST           (s_axi_wlast),
    .jsp_WVALID          (s_axi_wvalid),
    .jsp_WREADY          (s_axi_wready),
    .jsp_BID             (s_axi_bid),
    .jsp_BRESP           (s_axi_bresp),
    .jsp_BVALID          (s_axi_bvalid),
    .jsp_BREADY          (s_axi_bready),
    .jsp_ARID            (s_axi_arid),
    .jsp_ARADDR          (s_axi_araddr[4:2]),
    .jsp_ARVALID         (s_axi_arvalid),
    .jsp_ARREADY         (s_axi_arready),
    .jsp_RID             (s_axi_rid),
    .jsp_RDATA           (s_axi_rdata[7:0]),
    .jsp_RRESP           (s_axi_rresp),
    .jsp_RLAST           (s_axi_rlast),
    .jsp_RVALID          (s_axi_rvalid),
    .jsp_RREADY          (s_axi_rready),
    .int_o               (int_o),
    .cpu_clk_i           (cpu_clk_i),
    .cpu_rstn_i          (cpu_rstn_i),
    .cpu_addr_o          (cpu_addr_o),
    .cpu_data_i          (cpu_data_i),
    .cpu_data_o          (cpu_data_o),
    .cpu_bp_i            (cpu_bp_i),
    .cpu_stall_o         (cpu_stall_o),
    .cpu_stb_o           (cpu_stb_o),
    .cpu_we_o            (cpu_we_o),
    .cpu_ack_i           (cpu_ack_i)
  );

endmodule
