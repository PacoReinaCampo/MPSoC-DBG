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
//              TileLink Bus Interface                                        //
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

module peripheral_dbg_pu_or1k_tl_verilog (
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
  input  wire         tl_clk_i,
  input  wire         tl_rst_i,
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

  // TileLink master interface
  output wire [  2:0] m_tl_a_opcode,
  output wire [  2:0] m_tl_a_param,
  output wire [  1:0] m_tl_a_size,
  output wire [  3:0] m_tl_a_source,
  output wire [ 31:0] m_tl_a_address,
  output wire [  3:0] m_tl_a_mask,
  output wire [ 31:0] m_tl_a_data,
  output wire         m_tl_a_corrupt,
  output wire         m_tl_a_valid,
  input  wire         m_tl_a_ready,
  input  wire [  2:0] m_tl_d_opcode,
  input  wire [  1:0] m_tl_d_param,
  input  wire [  1:0] m_tl_d_size,
  input  wire [  3:0] m_tl_d_source,
  input  wire         m_tl_d_sink,
  input  wire         m_tl_d_denied,
  input  wire [ 31:0] m_tl_d_data,
  input  wire         m_tl_d_corrupt,
  input  wire         m_tl_d_valid,
  output wire         m_tl_d_ready,

  // TileLink slave interface
  input  wire [  2:0] s_tl_a_opcode,
  input  wire [  2:0] s_tl_a_param,
  input  wire [  1:0] s_tl_a_size,
  input  wire [  3:0] s_tl_a_source,
  input  wire [ 31:0] s_tl_a_address,
  input  wire [  3:0] s_tl_a_mask,
  input  wire [ 31:0] s_tl_a_data,
  input  wire         s_tl_a_corrupt,
  input  wire         s_tl_a_valid,
  output wire         s_tl_a_ready,
  output wire [  2:0] s_tl_d_opcode,
  output wire [  1:0] s_tl_d_param,
  output wire [  1:0] s_tl_d_size,
  output wire [  3:0] s_tl_d_source,
  output wire         s_tl_d_sink,
  output wire         s_tl_d_denied,
  output wire [ 31:0] s_tl_d_data,
  output wire         s_tl_d_corrupt,
  output wire         s_tl_d_valid,
  input  wire         s_tl_d_ready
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
    .tl_clk_i               (tl_clk_i),
    .tl_rst_i               (tl_rst_i),
    .tl_a_opcode_o          (m_tl_a_opcode),
    .tl_a_param_o           (m_tl_a_param),
    .tl_a_size_o            (m_tl_a_size),
    .tl_a_source_o          (m_tl_a_source),
    .tl_a_address_o         (m_tl_a_address),
    .tl_a_mask_o            (m_tl_a_mask),
    .tl_a_data_o            (m_tl_a_data),
    .tl_a_corrupt_o         (m_tl_a_corrupt),
    .tl_a_valid_o           (m_tl_a_valid),
    .tl_a_ready_i           (m_tl_a_ready),
    .tl_d_opcode_i          (m_tl_d_opcode),
    .tl_d_param_i           (m_tl_d_param),
    .tl_d_size_i            (m_tl_d_size),
    .tl_d_source_i          (m_tl_d_source),
    .tl_d_sink_i            (m_tl_d_sink),
    .tl_d_denied_i          (m_tl_d_denied),
    .tl_d_data_i            (m_tl_d_data),
    .tl_d_corrupt_i         (m_tl_d_corrupt),
    .tl_d_valid_i           (m_tl_d_valid),
    .tl_d_ready_o           (m_tl_d_ready),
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
    .tl_jsp_a_opcode_i      (s_tl_a_opcode),
    .tl_jsp_a_param_i       (s_tl_a_param),
    .tl_jsp_a_size_i        (s_tl_a_size),
    .tl_jsp_a_source_i      (s_tl_a_source),
    .tl_jsp_a_address_i     (s_tl_a_address),
    .tl_jsp_a_mask_i        (s_tl_a_mask),
    .tl_jsp_a_data_i        (s_tl_a_data),
    .tl_jsp_a_corrupt_i     (s_tl_a_corrupt),
    .tl_jsp_a_valid_i       (s_tl_a_valid),
    .tl_jsp_a_ready_o       (s_tl_a_ready),
    .tl_jsp_d_opcode_o      (s_tl_d_opcode),
    .tl_jsp_d_param_o       (s_tl_d_param),
    .tl_jsp_d_size_o        (s_tl_d_size),
    .tl_jsp_d_source_o      (s_tl_d_source),
    .tl_jsp_d_sink_o        (s_tl_d_sink),
    .tl_jsp_d_denied_o      (s_tl_d_denied),
    .tl_jsp_d_data_o        (s_tl_d_data),
    .tl_jsp_d_corrupt_o     (s_tl_d_corrupt),
    .tl_jsp_d_valid_o       (s_tl_d_valid),
    .tl_jsp_d_ready_i       (s_tl_d_ready),
    .int_o                  (int_o)
  );

endmodule
