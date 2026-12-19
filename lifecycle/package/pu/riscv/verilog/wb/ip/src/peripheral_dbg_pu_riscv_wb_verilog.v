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
//              Wishbone Bus Interface                                        //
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

module peripheral_dbg_pu_riscv_wb_verilog (
  // Common and peripheral signals
  input  wire         tck_i,
  input  wire         tdi_i,
  output wire         tdo_o,
  input  wire         tlr_i,
  input  wire         shift_dr_i,
  input  wire         pause_dr_i,
  input  wire         update_dr_i,
  input  wire         capture_dr_i,
  input  wire         debug_select_i,
  input  wire         wb_clk_i,
  input  wire         wb_jsp_clk_i,
  input  wire         wb_jsp_rst_i,
  output wire         jsp_int_o,
  input  wire         cpu_clk_i,
  input  wire         cpu_rstn_i,
  output wire [255:0] cpu_addr_o,
  input  wire [255:0] cpu_data_i,
  output wire [255:0] cpu_data_o,
  input  wire [  7:0] cpu_bp_i,
  output wire [  7:0] cpu_stall_o,
  output wire [  7:0] cpu_stb_o,
  output wire [  7:0] cpu_we_o,
  input  wire [  7:0] cpu_ack_i,

  // Wishbone master interface
  output wire         m_wb_cyc,
  output wire         m_wb_stb,
  output wire [  2:0] m_wb_cti,
  output wire [  1:0] m_wb_bte,
  output wire         m_wb_we,
  output wire [ 31:0] m_wb_adr,
  output wire [  3:0] m_wb_sel,
  output wire [ 31:0] m_wb_dat_mosi,
  input  wire [ 31:0] m_wb_dat_miso,
  input  wire         m_wb_ack,
  input  wire         m_wb_err,

  // Wishbone slave interface
  input  wire         s_wb_cyc,
  input  wire         s_wb_stb,
  input  wire         s_wb_we,
  input  wire [  2:0] s_wb_adr,
  output wire [  7:0] s_wb_dat_miso,
  input  wire [  7:0] s_wb_dat_mosi,
  output wire         s_wb_ack,
  output wire         s_wb_err
);

  peripheral_dbg_pu_riscv_top_wb u_peripheral (
    .tck_i                  (tck_i),
    .tdi_i                  (tdi_i),
    .tdo_o                  (tdo_o),
    .tlr_i                  (tlr_i),
    .shift_dr_i             (shift_dr_i),
    .pause_dr_i             (pause_dr_i),
    .update_dr_i            (update_dr_i),
    .capture_dr_i           (capture_dr_i),
    .debug_select_i         (debug_select_i),
    .wb_clk_i               (wb_clk_i),
    .wb_cyc_o               (m_wb_cyc),
    .wb_stb_o               (m_wb_stb),
    .wb_cti_o               (m_wb_cti),
    .wb_bte_o               (m_wb_bte),
    .wb_we_o                (m_wb_we),
    .wb_adr_o               (m_wb_adr),
    .wb_sel_o               (m_wb_sel),
    .wb_dat_o               (m_wb_dat_mosi),
    .wb_dat_i               (m_wb_dat_miso),
    .wb_ack_i               (m_wb_ack),
    .wb_err_i               (m_wb_err),
    .wb_jsp_clk_i           (wb_jsp_clk_i),
    .wb_jsp_rst_i           (wb_jsp_rst_i),
    .wb_jsp_cyc_i           (s_wb_cyc),
    .wb_jsp_stb_i           (s_wb_stb),
    .wb_jsp_we_i            (s_wb_we),
    .wb_jsp_adr_i           (s_wb_adr),
    .wb_jsp_dat_o           (s_wb_dat_miso),
    .wb_jsp_dat_i           (s_wb_dat_mosi),
    .wb_jsp_ack_o           (s_wb_ack),
    .wb_jsp_err_o           (s_wb_err),
    .jsp_int_o              (jsp_int_o),
    .cpu_clk_i              (cpu_clk_i),
    .cpu_rstn_i             (cpu_rstn_i),
    .cpu_addr_o             (cpu_addr_o),
    .cpu_data_i             (cpu_data_i),
    .cpu_data_o             (cpu_data_o),
    .cpu_bp_i               (cpu_bp_i),
    .cpu_stall_o            (cpu_stall_o),
    .cpu_stb_o              (cpu_stb_o),
    .cpu_we_o               (cpu_we_o),
    .cpu_ack_i              (cpu_ack_i)
  );

endmodule
