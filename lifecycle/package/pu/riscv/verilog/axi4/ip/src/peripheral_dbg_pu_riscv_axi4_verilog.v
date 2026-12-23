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
  input  wire tck_i,
  input  wire tdi_i,
  output wire tdo_o,
  input  wire tlr_i,
  input  wire shift_dr_i,
  input  wire pause_dr_i,
  input  wire update_dr_i,
  input  wire capture_dr_i,
  input  wire debug_select_i,

  // AXI4 Master Interface
  input  wire        m_axi_aclk,
  input  wire        m_axi_aresetn,
  output wire [ 3:0] m_axi_awid,
  output wire [31:0] m_axi_awaddr,
  output wire [ 7:0] m_axi_awlen,
  output wire [ 2:0] m_axi_awsize,
  output wire [ 1:0] m_axi_awburst,
  output wire        m_axi_awlock,
  output wire [ 3:0] m_axi_awcache,
  output wire [ 2:0] m_axi_awprot,
  output wire [ 3:0] m_axi_awqos,
  output wire        m_axi_awvalid,
  input  wire        m_axi_awready,
  output wire [31:0] m_axi_wdata,
  output wire [ 3:0] m_axi_wstrb,
  output wire        m_axi_wlast,
  output wire        m_axi_wvalid,
  input  wire        m_axi_wready,
  input  wire [ 3:0] m_axi_bid,
  input  wire [ 1:0] m_axi_bresp,
  input  wire        m_axi_bvalid,
  output wire        m_axi_bready,
  output wire [ 3:0] m_axi_arid,
  output wire [31:0] m_axi_araddr,
  output wire [ 7:0] m_axi_arlen,
  output wire [ 2:0] m_axi_arsize,
  output wire [ 1:0] m_axi_arburst,
  output wire        m_axi_arlock,
  output wire [ 3:0] m_axi_arcache,
  output wire [ 2:0] m_axi_arprot,
  output wire [ 3:0] m_axi_arqos,
  output wire        m_axi_arvalid,
  input  wire        m_axi_arready,
  input  wire [ 3:0] m_axi_rid,
  input  wire [31:0] m_axi_rdata,
  input  wire [ 1:0] m_axi_rresp,
  input  wire        m_axi_rlast,
  input  wire        m_axi_rvalid,
  output wire        m_axi_rready,

  // AXI4 JSP Slave Interface
  input  wire        s_axi_aclk,
  input  wire        s_axi_aresetn,
  input  wire [ 3:0] s_axi_awid,
  input  wire [11:0] s_axi_awaddr,
  input  wire        s_axi_awvalid,
  output wire        s_axi_awready,
  input  wire [31:0] s_axi_wdata,
  input  wire [ 3:0] s_axi_wstrb,
  input  wire        s_axi_wlast,
  input  wire        s_axi_wvalid,
  output wire        s_axi_wready,
  output wire [ 3:0] s_axi_bid,
  output wire [ 1:0] s_axi_bresp,
  output wire        s_axi_bvalid,
  input  wire        s_axi_bready,
  input  wire [ 3:0] s_axi_arid,
  input  wire [11:0] s_axi_araddr,
  input  wire        s_axi_arvalid,
  output wire        s_axi_arready,
  output wire [ 3:0] s_axi_rid,
  output wire [31:0] s_axi_rdata,
  output wire [ 1:0] s_axi_rresp,
  output wire        s_axi_rlast,
  output wire        s_axi_rvalid,
  input  wire        s_axi_rready,

  // Interrupt
  // Interface connections for int_o.
  output wire int_o,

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

  // Connect the DBG interface.
  peripheral_dbg_pu_riscv_top_axi4 u_dbg (
    .tck_i         (tck_i),
    .tdi_i         (tdi_i),
    .tdo_o         (tdo_o),
    .tlr_i         (tlr_i),
    .shift_dr_i    (shift_dr_i),
    .pause_dr_i    (pause_dr_i),
    .update_dr_i   (update_dr_i),
    .capture_dr_i  (capture_dr_i),
    .debug_select_i(debug_select_i),
    .aclk          (m_axi_aclk),
    .areset_n      (m_axi_aresetn),
    .dbg_awid      (m_axi_awid),
    .dbg_awaddr    (m_axi_awaddr),
    .dbg_awlen     (m_axi_awlen),
    .dbg_awsize    (m_axi_awsize),
    .dbg_awburst   (m_axi_awburst),
    .dbg_awlock    (m_axi_awlock),
    .dbg_awcache   (m_axi_awcache),
    .dbg_awprot    (m_axi_awprot),
    .dbg_awqos     (m_axi_awqos),
    .dbg_awvalid   (m_axi_awvalid),
    .dbg_awready   (m_axi_awready),
    .dbg_wdata     (m_axi_wdata),
    .dbg_wstrb     (m_axi_wstrb),
    .dbg_wlast     (m_axi_wlast),
    .dbg_wvalid    (m_axi_wvalid),
    .dbg_wready    (m_axi_wready),
    .dbg_bid       (m_axi_bid),
    .dbg_bresp     (m_axi_bresp),
    .dbg_bvalid    (m_axi_bvalid),
    .dbg_bready    (m_axi_bready),
    .dbg_arid      (m_axi_arid),
    .dbg_araddr    (m_axi_araddr),
    .dbg_arlen     (m_axi_arlen),
    .dbg_arsize    (m_axi_arsize),
    .dbg_arburst   (m_axi_arburst),
    .dbg_arlock    (m_axi_arlock),
    .dbg_arcache   (m_axi_arcache),
    .dbg_arprot    (m_axi_arprot),
    .dbg_arqos     (m_axi_arqos),
    .dbg_arvalid   (m_axi_arvalid),
    .dbg_arready   (m_axi_arready),
    .dbg_rid       (m_axi_rid),
    .dbg_rdata     (m_axi_rdata),
    .dbg_rresp     (m_axi_rresp),
    .dbg_rlast     (m_axi_rlast),
    .dbg_rvalid    (m_axi_rvalid),
    .dbg_rready    (m_axi_rready),
    .jsp_aclk      (s_axi_aclk),
    .jsp_areset_n  (s_axi_aresetn),
    .jsp_awid      (s_axi_awid),
    .jsp_awaddr    (s_axi_awaddr[4:2]),
    .jsp_awvalid   (s_axi_awvalid),
    .jsp_awready   (s_axi_awready),
    .jsp_wdata     (s_axi_wdata[7:0]),
    .jsp_wstrb     (s_axi_wstrb[0]),
    .jsp_wlast     (s_axi_wlast),
    .jsp_wvalid    (s_axi_wvalid),
    .jsp_wready    (s_axi_wready),
    .jsp_bid       (s_axi_bid),
    .jsp_bresp     (s_axi_bresp),
    .jsp_bvalid    (s_axi_bvalid),
    .jsp_bready    (s_axi_bready),
    .jsp_arid      (s_axi_arid),
    .jsp_araddr    (s_axi_araddr[4:2]),
    .jsp_arvalid   (s_axi_arvalid),
    .jsp_arready   (s_axi_arready),
    .jsp_rid       (s_axi_rid),
    .jsp_rdata     (s_axi_rdata[7:0]),
    .jsp_rresp     (s_axi_rresp),
    .jsp_rlast     (s_axi_rlast),
    .jsp_rvalid    (s_axi_rvalid),
    .jsp_rready    (s_axi_rready),
    .int_o         (int_o),
    .cpu_clk_i     (cpu_clk_i),
    .cpu_rstn_i    (cpu_rstn_i),
    .cpu_addr_o    (cpu_addr_o),
    .cpu_data_i    (cpu_data_i),
    .cpu_data_o    (cpu_data_o),
    .cpu_bp_i      (cpu_bp_i),
    .cpu_stall_o   (cpu_stall_o),
    .cpu_stb_o     (cpu_stb_o),
    .cpu_we_o      (cpu_we_o),
    .cpu_ack_i     (cpu_ack_i)
  );

endmodule
