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
//              AHB4 Bus Interface                                            //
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

module peripheral_dbg_pu_or1k_ahb4_verilog (
  // Common and peripheral signals
  input  wire         tck_i,
  input  wire         tdi_i,
  output wire         tdo_o,
  input  wire         rst_i,
  input  wire         shift_dr_i,
  input  wire         pause_dr_i,
  input  wire         update_dr_i,
  input  wire         capture_dr_i,
  input  wire         debug_select_i,
  input  wire         ahb4_clk_i,
  input  wire         ahb4_rstn_i,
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
  output wire         int_o,

  // AHB4 master interface
  output wire         m_ahb4_hsel,
  output wire [ 31:0] m_ahb4_haddr,
  output wire [ 31:0] m_ahb4_hwdata,
  input  wire [ 31:0] m_ahb4_hrdata,
  output wire         m_ahb4_hwrite,
  output wire [  2:0] m_ahb4_hsize,
  output wire [  2:0] m_ahb4_hburst,
  output wire [  3:0] m_ahb4_hprot,
  output wire [  1:0] m_ahb4_htrans,
  output wire         m_ahb4_hmastlock,
  input  wire         m_ahb4_hready,
  input  wire         m_ahb4_hresp,

  // AHB4 slave interface
  input  wire         s_ahb4_hsel,
  input  wire [ 31:0] s_ahb4_haddr,
  input  wire [ 31:0] s_ahb4_hwdata,
  output wire [ 31:0] s_ahb4_hrdata,
  input  wire         s_ahb4_hwrite,
  input  wire [  2:0] s_ahb4_hsize,
  input  wire [  2:0] s_ahb4_hburst,
  input  wire [  3:0] s_ahb4_hprot,
  input  wire [  1:0] s_ahb4_htrans,
  input  wire         s_ahb4_hmastlock,
  input  wire         s_ahb4_hready,
  output wire         s_ahb4_hreadyout,
  output wire         s_ahb4_hresp
);

  peripheral_dbg_pu_or1k_top u_peripheral (
    .tck_i                  (tck_i),
    .tdi_i                  (tdi_i),
    .tdo_o                  (tdo_o),
    .rst_i                  (rst_i),
    .shift_dr_i             (shift_dr_i),
    .pause_dr_i             (pause_dr_i),
    .update_dr_i            (update_dr_i),
    .capture_dr_i           (capture_dr_i),
    .debug_select_i         (debug_select_i),
    .ahb4_clk_i             (ahb4_clk_i),
    .ahb4_rstn_i            (ahb4_rstn_i),
    .ahb4_hsel_o            (m_ahb4_hsel),
    .ahb4_haddr_o           (m_ahb4_haddr),
    .ahb4_hwdata_o          (m_ahb4_hwdata),
    .ahb4_hrdata_i          (m_ahb4_hrdata),
    .ahb4_hwrite_o          (m_ahb4_hwrite),
    .ahb4_hsize_o           (m_ahb4_hsize),
    .ahb4_hburst_o          (m_ahb4_hburst),
    .ahb4_hprot_o           (m_ahb4_hprot),
    .ahb4_htrans_o          (m_ahb4_htrans),
    .ahb4_hmastlock_o       (m_ahb4_hmastlock),
    .ahb4_hready_i          (m_ahb4_hready),
    .ahb4_hresp_i           (m_ahb4_hresp),
    .cpu0_clk_i             (cpu0_clk_i),
    .cpu0_addr_o            (cpu0_addr_o),
    .cpu0_data_i            (cpu0_data_i),
    .cpu0_data_o            (cpu0_data_o),
    .cpu0_bp_i              (cpu0_bp_i),
    .cpu0_stall_o           (cpu0_stall_o),
    .cpu0_stb_o             (cpu0_stb_o),
    .cpu0_we_o              (cpu0_we_o),
    .cpu0_ack_i             (cpu0_ack_i),
    .cpu0_rst_o             (cpu0_rst_o),
    .cpu1_clk_i             (cpu1_clk_i),
    .cpu1_addr_o            (cpu1_addr_o),
    .cpu1_data_i            (cpu1_data_i),
    .cpu1_data_o            (cpu1_data_o),
    .cpu1_bp_i              (cpu1_bp_i),
    .cpu1_stall_o           (cpu1_stall_o),
    .cpu1_stb_o             (cpu1_stb_o),
    .cpu1_we_o              (cpu1_we_o),
    .cpu1_ack_i             (cpu1_ack_i),
    .cpu1_rst_o             (cpu1_rst_o),
    .ahb4_jsp_hsel_i        (s_ahb4_hsel),
    .ahb4_jsp_haddr_i       (s_ahb4_haddr),
    .ahb4_jsp_hwdata_i      (s_ahb4_hwdata),
    .ahb4_jsp_hrdata_o      (s_ahb4_hrdata),
    .ahb4_jsp_hwrite_i      (s_ahb4_hwrite),
    .ahb4_jsp_hsize_i       (s_ahb4_hsize),
    .ahb4_jsp_hburst_i      (s_ahb4_hburst),
    .ahb4_jsp_hprot_i       (s_ahb4_hprot),
    .ahb4_jsp_htrans_i      (s_ahb4_htrans),
    .ahb4_jsp_hmastlock_i   (s_ahb4_hmastlock),
    .ahb4_jsp_hready_i      (s_ahb4_hready),
    .ahb4_jsp_hready_o      (s_ahb4_hreadyout),
    .ahb4_jsp_hresp_o       (s_ahb4_hresp),
    .int_o                  (int_o)
  );

endmodule
