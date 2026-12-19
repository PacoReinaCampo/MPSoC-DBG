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
//              BB Bus Interface                                              //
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

module peripheral_dbg_pu_or1k_bb_verilog (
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
  input  wire         bb_clk_i,
  input  wire         bb_rst_i,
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

  // BB master interface
  output wire [ 31:0] m_bb_addr,
  output wire [ 31:0] m_bb_din,
  output wire         m_bb_en,
  output wire [  3:0] m_bb_we,
  input  wire [ 31:0] m_bb_dout,

  // BB slave interface
  input  wire [ 31:0] s_bb_addr,
  input  wire [ 31:0] s_bb_din,
  input  wire         s_bb_en,
  input  wire [  3:0] s_bb_we,
  output wire [ 31:0] s_bb_dout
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
    .bb_clk_i               (bb_clk_i),
    .bb_rst_i               (bb_rst_i),
    .bb_addr_o              (m_bb_addr),
    .bb_din_o               (m_bb_din),
    .bb_en_o                (m_bb_en),
    .bb_we_o                (m_bb_we),
    .bb_dout_i              (m_bb_dout),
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
    .bb_jsp_addr_i          (s_bb_addr),
    .bb_jsp_din_i           (s_bb_din),
    .bb_jsp_en_i            (s_bb_en),
    .bb_jsp_we_i            (s_bb_we),
    .bb_jsp_dout_o          (s_bb_dout),
    .int_o                  (int_o)
  );

endmodule
