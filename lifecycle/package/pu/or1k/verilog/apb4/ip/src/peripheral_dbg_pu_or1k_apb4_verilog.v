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
//              APB4 Bus Interface                                            //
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

module peripheral_dbg_pu_or1k_apb4_verilog (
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
  input  wire         apb4_pclk_i,
  input  wire         apb4_presetn_i,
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

  // APB4 master interface
  output wire         m_apb4_psel,
  output wire         m_apb4_penable,
  output wire [ 31:0] m_apb4_paddr,
  output wire         m_apb4_pwrite,
  output wire [ 31:0] m_apb4_pwdata,
  output wire [  3:0] m_apb4_pstrb,
  output wire [  2:0] m_apb4_pprot,
  input  wire [ 31:0] m_apb4_prdata,
  input  wire         m_apb4_pready,
  input  wire         m_apb4_pslverr,

  // APB4 slave interface
  input  wire         s_apb4_psel,
  input  wire         s_apb4_penable,
  input  wire [ 31:0] s_apb4_paddr,
  input  wire         s_apb4_pwrite,
  input  wire [ 31:0] s_apb4_pwdata,
  input  wire [  3:0] s_apb4_pstrb,
  input  wire [  2:0] s_apb4_pprot,
  output wire [ 31:0] s_apb4_prdata,
  output wire         s_apb4_pready,
  output wire         s_apb4_pslverr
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
    .apb4_pclk_i            (apb4_pclk_i),
    .apb4_presetn_i         (apb4_presetn_i),
    .apb4_psel_o            (m_apb4_psel),
    .apb4_penable_o         (m_apb4_penable),
    .apb4_paddr_o           (m_apb4_paddr),
    .apb4_pwrite_o          (m_apb4_pwrite),
    .apb4_pwdata_o          (m_apb4_pwdata),
    .apb4_pstrb_o           (m_apb4_pstrb),
    .apb4_pprot_o           (m_apb4_pprot),
    .apb4_prdata_i          (m_apb4_prdata),
    .apb4_pready_i          (m_apb4_pready),
    .apb4_pslverr_i         (m_apb4_pslverr),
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
    .apb4_jsp_psel_i        (s_apb4_psel),
    .apb4_jsp_penable_i     (s_apb4_penable),
    .apb4_jsp_paddr_i       (s_apb4_paddr),
    .apb4_jsp_pwrite_i      (s_apb4_pwrite),
    .apb4_jsp_pwdata_i      (s_apb4_pwdata),
    .apb4_jsp_pstrb_i       (s_apb4_pstrb),
    .apb4_jsp_pprot_i       (s_apb4_pprot),
    .apb4_jsp_prdata_o      (s_apb4_prdata),
    .apb4_jsp_pready_o      (s_apb4_pready),
    .apb4_jsp_pslverr_o     (s_apb4_pslverr),
    .int_o                  (int_o)
  );

endmodule
