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

module peripheral_dbg_pu_riscv_apb4_verilog (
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
  input  wire         pclk,
  input  wire         preset_n,
  input  wire         jsp_preset_n,
  input  wire         jsp_pclk,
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

  // APB4 master interface
  output wire        m_apb4_psel,
  output wire        m_apb4_penable,
  output wire [31:0] m_apb4_paddr,
  output wire        m_apb4_pwrite,
  output wire [31:0] m_apb4_pwdata,
  output wire [ 3:0] m_apb4_pstrb,
  output wire [ 2:0] m_apb4_pprot,
  input  wire [31:0] m_apb4_prdata,
  input  wire        m_apb4_pready,
  input  wire        m_apb4_pslverr,

  // APB4 slave interface
  input  wire        s_apb4_psel,
  input  wire        s_apb4_penable,
  input  wire        s_apb4_pwrite,
  input  wire [31:0] s_apb4_paddr,
  input  wire [31:0] s_apb4_pwdata,
  output wire [31:0] s_apb4_prdata,
  output wire        s_apb4_pready,
  output wire        s_apb4_pslverr
);

  assign s_apb4_prdata[31:8] = 24'b0;
  // Connect the peripheral interface.
  peripheral_dbg_pu_riscv_top_apb4 u_peripheral (
    .tck_i         (tck_i),
    .tdi_i         (tdi_i),
    .tdo_o         (tdo_o),
    .tlr_i         (tlr_i),
    .shift_dr_i    (shift_dr_i),
    .pause_dr_i    (pause_dr_i),
    .update_dr_i   (update_dr_i),
    .capture_dr_i  (capture_dr_i),
    .debug_select_i(debug_select_i),
    .pclk          (pclk),
    .preset_n      (preset_n),
    .dbg_psel      (m_apb4_psel),
    .dbg_penable   (m_apb4_penable),
    .dbg_paddr     (m_apb4_paddr),
    .dbg_pwrite    (m_apb4_pwrite),
    .dbg_pwdata    (m_apb4_pwdata),
    .dbg_pstrb     (m_apb4_pstrb),
    .dbg_pprot     (m_apb4_pprot),
    .dbg_prdata    (m_apb4_prdata),
    .dbg_pready    (m_apb4_pready),
    .dbg_pslverr   (m_apb4_pslverr),
    .jsp_preset_n  (jsp_preset_n),
    .jsp_pclk      (jsp_pclk),
    .jsp_psel      (s_apb4_psel),
    .jsp_penable   (s_apb4_penable),
    .jsp_pwrite    (s_apb4_pwrite),
    .jsp_paddr     (s_apb4_paddr[4:2]),
    .jsp_pwdata    (s_apb4_pwdata[7:0]),
    .jsp_prdata    (s_apb4_prdata[7:0]),
    .jsp_pready    (s_apb4_pready),
    .jsp_pslverr   (s_apb4_pslverr),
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
