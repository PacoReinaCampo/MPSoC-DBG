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

module peripheral_dbg_pu_riscv_ahb4_verilog (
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
  input  wire         HCLK,
  input  wire         HRESETn,
  input  wire         PRESETn,
  input  wire         PCLK,
  output wire         int_o,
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

  // APB4 slave interface
  input  wire         s_apb4_psel,
  input  wire         s_apb4_penable,
  input  wire         s_apb4_pwrite,
  input  wire [ 31:0] s_apb4_paddr,
  input  wire [ 31:0] s_apb4_pwdata,
  output wire [ 31:0] s_apb4_prdata,
  output wire         s_apb4_pready,
  output wire         s_apb4_pslverr
);

  assign s_apb4_prdata[31:8] = 24'b0;
  peripheral_dbg_pu_riscv_top_ahb4 u_peripheral (
    .tck_i                  (tck_i),
    .tdi_i                  (tdi_i),
    .tdo_o                  (tdo_o),
    .tlr_i                  (tlr_i),
    .shift_dr_i             (shift_dr_i),
    .pause_dr_i             (pause_dr_i),
    .update_dr_i            (update_dr_i),
    .capture_dr_i           (capture_dr_i),
    .debug_select_i         (debug_select_i),
    .HCLK                   (HCLK),
    .HRESETn                (HRESETn),
    .dbg_HSEL               (m_ahb4_hsel),
    .dbg_HADDR              (m_ahb4_haddr),
    .dbg_HWDATA             (m_ahb4_hwdata),
    .dbg_HRDATA             (m_ahb4_hrdata),
    .dbg_HWRITE             (m_ahb4_hwrite),
    .dbg_HSIZE              (m_ahb4_hsize),
    .dbg_HBURST             (m_ahb4_hburst),
    .dbg_HPROT              (m_ahb4_hprot),
    .dbg_HTRANS             (m_ahb4_htrans),
    .dbg_HMASTLOCK          (m_ahb4_hmastlock),
    .dbg_HREADY             (m_ahb4_hready),
    .dbg_HRESP              (m_ahb4_hresp),
    .PRESETn                (PRESETn),
    .PCLK                   (PCLK),
    .jsp_PSEL               (s_apb4_psel),
    .jsp_PENABLE            (s_apb4_penable),
    .jsp_PWRITE             (s_apb4_pwrite),
    .jsp_PADDR              (s_apb4_paddr[4:2]),
    .jsp_PWDATA             (s_apb4_pwdata[7:0]),
    .jsp_PRDATA             (s_apb4_prdata[7:0]),
    .jsp_PREADY             (s_apb4_pready),
    .jsp_PSLVERR            (s_apb4_pslverr),
    .int_o                  (int_o),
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
