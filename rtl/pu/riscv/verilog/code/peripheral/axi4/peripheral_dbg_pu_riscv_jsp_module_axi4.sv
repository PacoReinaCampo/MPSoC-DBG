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
//              MPSoC-RISCV CPU                                               //
//              Debug Interface                                               //
//              AMBA4 AXI4 Bus Interface                        //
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

`include "peripheral_dbg_pu_riscv_pkg.sv"

// Decode JTAG serial port transfers.
module peripheral_dbg_pu_riscv_jsp_module_axi4 #(
  // Width of the JTAG serial port shift register in bits.
  parameter DBG_JSP_DATAREG_LEN = 64
) (
  // Reset the debug interface.
  input rst_i,

  // JTAG signals
  input  tck_i,
  input  tdi_i,
  output module_tdo_o,

  // TAP states
  input capture_dr_i,
  input shift_dr_i,
  input update_dr_i,

  // Shared scan data and control for the selected debug chain.
  input  [DBG_JSP_DATAREG_LEN-1:0] data_register_i,
  input                            module_select_i,
  output                           top_inhibit_o,

  // AMBA4 AXI4 Bus Interface JSP slave
  input        aclk,
  input        areset_n,
  input  [3:0] awid,
  input  [2:0] awaddr,
  input        awvalid,
  output       awready,
  input  [7:0] wdata,
  input  [0:0] wstrb,
  input        wlast,
  input        wvalid,
  output       wready,
  output [3:0] bid,
  output [1:0] bresp,
  output       bvalid,
  input        bready,
  input  [3:0] arid,
  input  [2:0] araddr,
  input        arvalid,
  output       arready,
  output [3:0] rid,
  output [7:0] rdata,
  output [1:0] rresp,
  output       rlast,
  output       rvalid,
  input        rready,
  output       int_o
);

  // A high push control writes a byte. A low level removes the oldest byte when enabled.
  logic       biu_clk;
  logic       biu_rst;
  logic [7:0] biu_di;
  logic [7:0] biu_do;
  logic [3:0] biu_bytes_available;
  logic [3:0] biu_space_available;
  logic       biu_rd_strobe;
  logic       biu_wr_strobe;

  // Connect the JSP core interface.
  peripheral_dbg_pu_riscv_jsp_module_core #(
    .DBG_JSP_DATAREG_LEN(DBG_JSP_DATAREG_LEN)
  ) u_jsp_core (
    .rst_i              (rst_i),
    .tck_i              (tck_i),
    .tdi_i              (tdi_i),
    .module_tdo_o       (module_tdo_o),
    .capture_dr_i       (capture_dr_i),
    .shift_dr_i         (shift_dr_i),
    .update_dr_i        (update_dr_i),
    .data_register_i    (data_register_i),
    .module_select_i    (module_select_i),
    .top_inhibit_o      (top_inhibit_o),
    .biu_clk            (biu_clk),
    .biu_rst            (biu_rst),
    .biu_di             (biu_di),
    .biu_do             (biu_do),
    .biu_space_available(biu_space_available),
    .biu_bytes_available(biu_bytes_available),
    .biu_rd_strobe      (biu_rd_strobe),
    .biu_wr_strobe      (biu_wr_strobe)
  );

  // Connect the JSP AXI4 BIU interface.
  peripheral_dbg_pu_riscv_jsp_axi4_biu u_jsp_axi4_biu (
    .tck_i            (biu_clk),
    .rst_i            (biu_rst),
    .data_i           (biu_di),
    .data_o           (biu_do),
    .bytes_available_o(biu_bytes_available),
    .bytes_free_o     (biu_space_available),
    .rd_strobe_i      (biu_rd_strobe),
    .wr_strobe_i      (biu_wr_strobe),
    .aclk             (aclk),
    .areset_n         (areset_n),
    .awid             (awid),
    .awaddr           (awaddr),
    .awvalid          (awvalid),
    .awready          (awready),
    .wdata            (wdata),
    .wstrb            (wstrb),
    .wlast            (wlast),
    .wvalid           (wvalid),
    .wready           (wready),
    .bid              (bid),
    .bresp            (bresp),
    .bvalid           (bvalid),
    .bready           (bready),
    .arid             (arid),
    .araddr           (araddr),
    .arvalid          (arvalid),
    .arready          (arready),
    .rid              (rid),
    .rdata            (rdata),
    .rresp            (rresp),
    .rlast            (rlast),
    .rvalid           (rvalid),
    .rready           (rready),
    .int_o            (int_o)
  );
endmodule
