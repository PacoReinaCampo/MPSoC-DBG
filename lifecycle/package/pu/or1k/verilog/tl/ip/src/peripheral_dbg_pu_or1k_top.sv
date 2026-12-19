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
//              PU-OR1K                                                       //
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

`include "peripheral_dbg_pu_or1k_defines.sv"

module peripheral_dbg_pu_or1k_top #(
  parameter DBG_TL_SUPPORTED = "ENABLED",
  parameter DBG_CPU0_SUPPORTED     = "ENABLED",
  parameter DBG_CPU1_SUPPORTED     = "NONE",
  parameter DBG_JSP_SUPPORTED      = "ENABLED",
  parameter ADBG_JSP_SUPPORT_MULTI = "ENABLED",
  parameter ADBG_USE_HISPEED       = "ENABLED"
) (
  // JTAG signals
  input      tck_i,
  input      tdi_i,
  output reg tdo_o,
  input      rst_i,

  // TAP states
  input      shift_dr_i,
  input      pause_dr_i,
  input      update_dr_i,
  input      capture_dr_i,

  // Module select from TAP
  input      debug_select_i,

  // TileLink Bus Interface master
  input tl_clk_i,
  input tl_rst_i,
  output [2:0] tl_a_opcode_o,
  output [2:0] tl_a_param_o,
  output [1:0] tl_a_size_o,
  output [3:0] tl_a_source_o,
  output [31:0] tl_a_address_o,
  output [3:0] tl_a_mask_o,
  output [31:0] tl_a_data_o,
  output tl_a_corrupt_o,
  output tl_a_valid_o,
  input tl_a_ready_i,
  input [2:0] tl_d_opcode_i,
  input [1:0] tl_d_param_i,
  input [1:0] tl_d_size_i,
  input [3:0] tl_d_source_i,
  input tl_d_sink_i,
  input tl_d_denied_i,
  input [31:0] tl_d_data_i,
  input tl_d_corrupt_i,
  input tl_d_valid_i,
  output tl_d_ready_o,

  // CPU signals
  input         cpu0_clk_i,
  output [31:0] cpu0_addr_o,
  input  [31:0] cpu0_data_i,
  output [31:0] cpu0_data_o,
  input         cpu0_bp_i,
  output        cpu0_stall_o,
  output        cpu0_stb_o,
  output        cpu0_we_o,
  input         cpu0_ack_i,
  output        cpu0_rst_o,

  input         cpu1_clk_i,
  output [31:0] cpu1_addr_o,
  input  [31:0] cpu1_data_i,
  output [31:0] cpu1_data_o,
  input         cpu1_bp_i,
  output        cpu1_stall_o,
  output        cpu1_stb_o,
  output        cpu1_we_o,
  input         cpu1_ack_i,
  output        cpu1_rst_o,

  // TileLink Bus Interface JSP slave
  input [2:0] tl_jsp_a_opcode_i,
  input [2:0] tl_jsp_a_param_i,
  input [1:0] tl_jsp_a_size_i,
  input [3:0] tl_jsp_a_source_i,
  input [31:0] tl_jsp_a_address_i,
  input [3:0] tl_jsp_a_mask_i,
  input [31:0] tl_jsp_a_data_i,
  input tl_jsp_a_corrupt_i,
  input tl_jsp_a_valid_i,
  output tl_jsp_a_ready_o,
  output [2:0] tl_jsp_d_opcode_o,
  output [1:0] tl_jsp_d_param_o,
  output [1:0] tl_jsp_d_size_o,
  output [3:0] tl_jsp_d_source_o,
  output tl_jsp_d_sink_o,
  output tl_jsp_d_denied_o,
  output [31:0] tl_jsp_d_data_o,
  output tl_jsp_d_corrupt_o,
  output tl_jsp_d_valid_o,
  input tl_jsp_d_ready_i,
  output int_o
);

  wire                                  tdo_tl;
  wire                                  tdo_cpu0;
  wire                                  tdo_cpu1;
  wire                                  tdo_jsp;

  reg  [`DBG_TOP_MODULE_DATA_LEN  -1:0] input_shift_reg;
  reg  [`DBG_TOP_MODULE_ID_LENGTH -1:0] module_id_reg;

  wire                                  select_cmd;
  wire [`DBG_TOP_MODULE_ID_LENGTH -1:0] module_id_in;
  reg  [`DBG_TOP_MAX_MODULES      -1:0] module_selects;
  wire                                  select_inhibit;
  wire [                           3:0] module_inhibit;

  assign select_cmd   = input_shift_reg[52];
  assign module_id_in = input_shift_reg[51:50];

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      module_id_reg <= 2'b00;
    end else if (debug_select_i && select_cmd && update_dr_i && !select_inhibit) begin
      module_id_reg <= module_id_in;
    end
  end

  always @(*) begin
    module_selects                = {`DBG_TOP_MAX_MODULES{1'b0}};
    module_selects[module_id_reg] = 1'b1;
  end

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      input_shift_reg <= 53'h0;
    end else if (debug_select_i && shift_dr_i) begin
      input_shift_reg <= {tdi_i, input_shift_reg[52:1]};
    end
  end

  generate
    if (DBG_TL_SUPPORTED != "NONE") begin : gen_tl
      peripheral_dbg_pu_or1k_module_tl #(
        .ADBG_USE_HISPEED(ADBG_USE_HISPEED)
      ) i_dbg_tl (
        .tck_i          (tck_i),
        .module_tdo_o   (tdo_tl),
        .tdi_i          (tdi_i),
        .capture_dr_i   (capture_dr_i),
        .shift_dr_i     (shift_dr_i),
        .update_dr_i    (update_dr_i),
        .data_register_i(input_shift_reg),
        .module_select_i(module_selects[`DBG_TOP_TL_DEBUG_MODULE]),
        .top_inhibit_o  (module_inhibit[`DBG_TOP_TL_DEBUG_MODULE]),
        .rst_i          (rst_i),
        .tl_clk_i(tl_clk_i),
        .tl_rst_i(tl_rst_i),
        .tl_a_opcode_o(tl_a_opcode_o),
        .tl_a_param_o(tl_a_param_o),
        .tl_a_size_o(tl_a_size_o),
        .tl_a_source_o(tl_a_source_o),
        .tl_a_address_o(tl_a_address_o),
        .tl_a_mask_o(tl_a_mask_o),
        .tl_a_data_o(tl_a_data_o),
        .tl_a_corrupt_o(tl_a_corrupt_o),
        .tl_a_valid_o(tl_a_valid_o),
        .tl_a_ready_i(tl_a_ready_i),
        .tl_d_opcode_i(tl_d_opcode_i),
        .tl_d_param_i(tl_d_param_i),
        .tl_d_size_i(tl_d_size_i),
        .tl_d_source_i(tl_d_source_i),
        .tl_d_sink_i(tl_d_sink_i),
        .tl_d_denied_i(tl_d_denied_i),
        .tl_d_data_i(tl_d_data_i),
        .tl_d_corrupt_i(tl_d_corrupt_i),
        .tl_d_valid_i(tl_d_valid_i),
        .tl_d_ready_o(tl_d_ready_o)
      );
    end else begin : gen_no_tl
      assign tdo_tl                        = 1'b0;
      assign module_inhibit[`DBG_TOP_TL_DEBUG_MODULE] = 1'b0;
    end

    if (DBG_CPU0_SUPPORTED != "NONE") begin : gen_cpu0
      peripheral_dbg_pu_or1k_module #(
        .ADBG_USE_HISPEED(ADBG_USE_HISPEED)
      ) i_dbg_cpu_or1k (
        .tck_i          (tck_i),
        .module_tdo_o   (tdo_cpu0),
        .tdi_i          (tdi_i),
        .capture_dr_i   (capture_dr_i),
        .shift_dr_i     (shift_dr_i),
        .update_dr_i    (update_dr_i),
        .data_register_i(input_shift_reg),
        .module_select_i(module_selects[`DBG_TOP_CPU0_DEBUG_MODULE]),
        .top_inhibit_o  (module_inhibit[`DBG_TOP_CPU0_DEBUG_MODULE]),
        .rst_i          (rst_i),
        .cpu_clk_i      (cpu0_clk_i),
        .cpu_addr_o     (cpu0_addr_o),
        .cpu_data_i     (cpu0_data_i),
        .cpu_data_o     (cpu0_data_o),
        .cpu_bp_i       (cpu0_bp_i),
        .cpu_stall_o    (cpu0_stall_o),
        .cpu_stb_o      (cpu0_stb_o),
        .cpu_we_o       (cpu0_we_o),
        .cpu_ack_i      (cpu0_ack_i),
        .cpu_rst_o      (cpu0_rst_o)
      );
    end else begin : gen_no_cpu0
      assign tdo_cpu0                                   = 1'b0;
      assign module_inhibit[`DBG_TOP_CPU0_DEBUG_MODULE] = 1'b0;
      assign cpu0_addr_o                                = 32'h0;
      assign cpu0_data_o                                = 32'h0;
      assign cpu0_stall_o                               = 1'b0;
      assign cpu0_stb_o                                 = 1'b0;
      assign cpu0_we_o                                  = 1'b0;
      assign cpu0_rst_o                                 = 1'b0;
    end

    if (DBG_CPU1_SUPPORTED != "NONE") begin : gen_cpu1
      peripheral_dbg_pu_or1k_module #(
        .ADBG_USE_HISPEED(ADBG_USE_HISPEED)
      ) i_dbg_cpu_2 (
        .tck_i          (tck_i),
        .module_tdo_o   (tdo_cpu1),
        .tdi_i          (tdi_i),
        .capture_dr_i   (capture_dr_i),
        .shift_dr_i     (shift_dr_i),
        .update_dr_i    (update_dr_i),
        .data_register_i(input_shift_reg),
        .module_select_i(module_selects[`DBG_TOP_CPU1_DEBUG_MODULE]),
        .top_inhibit_o  (module_inhibit[`DBG_TOP_CPU1_DEBUG_MODULE]),
        .rst_i          (rst_i),
        .cpu_clk_i      (cpu1_clk_i),
        .cpu_addr_o     (cpu1_addr_o),
        .cpu_data_i     (cpu1_data_i),
        .cpu_data_o     (cpu1_data_o),
        .cpu_bp_i       (cpu1_bp_i),
        .cpu_stall_o    (cpu1_stall_o),
        .cpu_stb_o      (cpu1_stb_o),
        .cpu_we_o       (cpu1_we_o),
        .cpu_ack_i      (cpu1_ack_i),
        .cpu_rst_o      (cpu1_rst_o)
      );
    end else begin : gen_no_cpu1
      assign tdo_cpu1                                   = 1'b0;
      assign module_inhibit[`DBG_TOP_CPU1_DEBUG_MODULE] = 1'b0;
      assign cpu1_addr_o                                = 32'h0;
      assign cpu1_data_o                                = 32'h0;
      assign cpu1_stall_o                               = 1'b0;
      assign cpu1_stb_o                                 = 1'b0;
      assign cpu1_we_o                                  = 1'b0;
      assign cpu1_rst_o                                 = 1'b0;
    end

    if (DBG_JSP_SUPPORTED != "NONE") begin : gen_jsp
      peripheral_dbg_pu_or1k_jsp_module #(
        .ADBG_JSP_SUPPORT_MULTI(ADBG_JSP_SUPPORT_MULTI)
      ) i_dbg_jsp (
        .tck_i          (tck_i),
        .module_tdo_o   (tdo_jsp),
        .tdi_i          (tdi_i),
        .capture_dr_i   (capture_dr_i),
        .shift_dr_i     (shift_dr_i),
        .update_dr_i    (update_dr_i),
        .data_register_i(input_shift_reg),
        .debug_select_i (debug_select_i),
        .module_select_i(module_selects[`DBG_TOP_JSP_DEBUG_MODULE]),
        .top_inhibit_o  (module_inhibit[`DBG_TOP_JSP_DEBUG_MODULE]),
        .rst_i          (rst_i),
        .tl_clk_i(tl_clk_i),
        .tl_rst_i(tl_rst_i),
        .tl_a_opcode_i(tl_jsp_a_opcode_i),
        .tl_a_param_i(tl_jsp_a_param_i),
        .tl_a_size_i(tl_jsp_a_size_i),
        .tl_a_source_i(tl_jsp_a_source_i),
        .tl_a_address_i(tl_jsp_a_address_i),
        .tl_a_mask_i(tl_jsp_a_mask_i),
        .tl_a_data_i(tl_jsp_a_data_i),
        .tl_a_corrupt_i(tl_jsp_a_corrupt_i),
        .tl_a_valid_i(tl_jsp_a_valid_i),
        .tl_a_ready_o(tl_jsp_a_ready_o),
        .tl_d_opcode_o(tl_jsp_d_opcode_o),
        .tl_d_param_o(tl_jsp_d_param_o),
        .tl_d_size_o(tl_jsp_d_size_o),
        .tl_d_source_o(tl_jsp_d_source_o),
        .tl_d_sink_o(tl_jsp_d_sink_o),
        .tl_d_denied_o(tl_jsp_d_denied_o),
        .tl_d_data_o(tl_jsp_d_data_o),
        .tl_d_corrupt_o(tl_jsp_d_corrupt_o),
        .tl_d_valid_o(tl_jsp_d_valid_o),
        .tl_d_ready_i(tl_jsp_d_ready_i),
        .int_o(int_o)
      );
    end else begin : gen_no_jsp
      assign tdo_jsp                                   = 1'b0;
      assign module_inhibit[`DBG_TOP_JSP_DEBUG_MODULE] = 1'b0;
    end
  endgenerate

  assign select_inhibit = |module_inhibit;

  always @(*) begin
    case (module_id_reg)
      `DBG_TOP_TL_DEBUG_MODULE:         tdo_o = tdo_tl;
      `DBG_TOP_CPU0_DEBUG_MODULE: tdo_o = tdo_cpu0;
      `DBG_TOP_CPU1_DEBUG_MODULE: tdo_o = tdo_cpu1;
      `DBG_TOP_JSP_DEBUG_MODULE:  tdo_o = tdo_jsp;
      default:                    tdo_o = 1'b0;
    endcase
  end
endmodule
