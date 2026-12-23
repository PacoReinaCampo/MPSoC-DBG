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
//              TileLink Bus Interface                          //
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

// Decode serial commands and control debug transfers.
module peripheral_dbg_pu_riscv_module_tl #(
  // Address width and transfer field sizes in bits.
  parameter ADDR_WIDTH      = 32,
  parameter DATA_WIDTH      = 32,
  parameter DBG_DATAREG_LEN = 64
) (
  // JTAG signals
  input  tck_i,
  output module_tdo_o,
  input  tdi_i,

  // TAP states
  input tlr_i,
  input capture_dr_i,
  input shift_dr_i,
  input update_dr_i,

  // Shared scan data and control for the selected debug chain.
  input  [DBG_DATAREG_LEN-1:0] data_register_i,
  input                        module_select_i,
  output                       top_inhibit_o,

  // TileLink Bus Interface master
  input                     tl_clk_i,
  input                     tl_rst_i,
  output [             2:0] tl_a_opcode_o,
  output [             2:0] tl_a_param_o,
  output [             2:0] tl_a_size_o,
  output [             3:0] tl_a_source_o,
  output [  ADDR_WIDTH-1:0] tl_a_address_o,
  output [DATA_WIDTH/8-1:0] tl_a_mask_o,
  output [  DATA_WIDTH-1:0] tl_a_data_o,
  output                    tl_a_corrupt_o,
  output                    tl_a_valid_o,
  input                     tl_a_ready_i,
  input  [             2:0] tl_d_opcode_i,
  input  [             1:0] tl_d_param_i,
  input  [             2:0] tl_d_size_i,
  input  [             3:0] tl_d_source_i,
  input                     tl_d_sink_i,
  input                     tl_d_denied_i,
  input  [  DATA_WIDTH-1:0] tl_d_data_i,
  input                     tl_d_corrupt_i,
  input                     tl_d_valid_i,
  output                    tl_d_ready_o
);

  // Clock and reset connections for the transfer logic.
  logic                  biu_clk;
  logic                  biu_rst;
  logic [DATA_WIDTH-1:0] biu_do;
  logic [DATA_WIDTH-1:0] biu_di;
  logic [ADDR_WIDTH-1:0] biu_addr;
  logic                  biu_strb;
  logic                  biu_rw;
  logic                  biu_rdy;
  logic                  biu_err;
  logic [           3:0] biu_word_size;

  // Connect the bus module core interface.
  peripheral_dbg_pu_riscv_bus_module_core #(
    .ADDR_WIDTH (ADDR_WIDTH),
    .DATA_WIDTH (DATA_WIDTH),
    .DATAREG_LEN(DBG_DATAREG_LEN)
  ) u_bus_module_core (
    .dbg_rst      (tlr_i),
    .dbg_clk      (tck_i),
    .dbg_tdi      (tdi_i),
    .dbg_tdo      (module_tdo_o),
    .capture_dr_i (capture_dr_i),
    .shift_dr_i   (shift_dr_i),
    .update_dr_i  (update_dr_i),
    .data_register(data_register_i),
    .module_select(module_select_i),
    .inhibit      (top_inhibit_o),
    .biu_clk      (biu_clk),
    .biu_rst      (biu_rst),
    .biu_di       (biu_di),
    .biu_do       (biu_do),
    .biu_addr     (biu_addr),
    .biu_strb     (biu_strb),
    .biu_rw       (biu_rw),
    .biu_rdy      (biu_rdy),
    .biu_err      (biu_err),
    .biu_word_size(biu_word_size)
  );

  // Connect the TL BIU interface.
  peripheral_dbg_pu_riscv_tl_biu #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH)
  ) u_tl_biu (
    .biu_clk       (biu_clk),
    .biu_rst       (biu_rst),
    .biu_di        (biu_di),
    .biu_do        (biu_do),
    .biu_addr      (biu_addr),
    .biu_strb      (biu_strb),
    .biu_rw        (biu_rw),
    .biu_rdy       (biu_rdy),
    .biu_err       (biu_err),
    .biu_word_size (biu_word_size),
    .tl_clk_i      (tl_clk_i),
    .tl_rst_i      (tl_rst_i),
    .tl_a_opcode_o (tl_a_opcode_o),
    .tl_a_param_o  (tl_a_param_o),
    .tl_a_size_o   (tl_a_size_o),
    .tl_a_source_o (tl_a_source_o),
    .tl_a_address_o(tl_a_address_o),
    .tl_a_mask_o   (tl_a_mask_o),
    .tl_a_data_o   (tl_a_data_o),
    .tl_a_corrupt_o(tl_a_corrupt_o),
    .tl_a_valid_o  (tl_a_valid_o),
    .tl_a_ready_i  (tl_a_ready_i),
    .tl_d_opcode_i (tl_d_opcode_i),
    .tl_d_param_i  (tl_d_param_i),
    .tl_d_size_i   (tl_d_size_i),
    .tl_d_source_i (tl_d_source_i),
    .tl_d_sink_i   (tl_d_sink_i),
    .tl_d_denied_i (tl_d_denied_i),
    .tl_d_data_i   (tl_d_data_i),
    .tl_d_corrupt_i(tl_d_corrupt_i),
    .tl_d_valid_i  (tl_d_valid_i),
    .tl_d_ready_o  (tl_d_ready_o)
  );
endmodule
