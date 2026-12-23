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
//              AMBA4 AHB-Lite Bus Interface                    //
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

// Select the active debug chain and route its serial response.
module peripheral_dbg_pu_riscv_top_ahb4 #(
  // Tile dimensions, cores per tile and processor address and data widths.
  parameter X              = 2,
  parameter Y              = 2,
  parameter Z              = 2,
  parameter CORES_PER_TILE = 1,
  parameter ADDR_WIDTH     = 32,
  parameter DATA_WIDTH     = 32,
  parameter CPU_ADDR_WIDTH = 32,
  parameter CPU_DATA_WIDTH = 32,
  parameter DATAREG_LEN    = 64
) (
  // JTAG signals
  input      tck_i,
  input      tdi_i,
  output reg tdo_o,

  // TAP states
  input tlr_i,
  input shift_dr_i,
  input pause_dr_i,
  input update_dr_i,
  input capture_dr_i,

  // Instructions
  // Select the debug data register during a JTAG scan.
  input debug_select_i,

  // AMBA4 AHB-Lite Bus Interface Master Interface
  input                   hclk,
  input                   hreset_n,
  output                  dbg_hsel,
  output [ADDR_WIDTH-1:0] dbg_haddr,
  output [DATA_WIDTH-1:0] dbg_hwdata,
  input  [DATA_WIDTH-1:0] dbg_hrdata,
  output                  dbg_hwrite,
  output [           2:0] dbg_hsize,
  output [           2:0] dbg_hburst,
  output [           3:0] dbg_hprot,
  output [           1:0] dbg_htrans,
  output                  dbg_hmastlock,
  input                   dbg_hready,
  input                   dbg_hresp,

  // AMBA4 AHB-Lite Bus Interface JSP Slave Interface
  input        preset_n,
  input        pclk,
  input        jsp_psel,
  input        jsp_penable,
  input        jsp_pwrite,
  input  [2:0] jsp_paddr,
  input  [7:0] jsp_pwdata,
  output [7:0] jsp_prdata,
  output       jsp_pready,
  output       jsp_pslverr,
  output       int_o,

  // CPU/Thread debug ports
  input                                                                cpu_clk_i,
  input                                                                cpu_rstn_i,
  output [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_ADDR_WIDTH-1:0] cpu_addr_o,
  input  [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_i,
  output [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0][CPU_DATA_WIDTH-1:0] cpu_data_o,
  input  [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_bp_i,
  output [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_stall_o,
  output [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_stb_o,
  output [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_we_o,
  input  [X-1:0][Y-1:0][Z-1:0][CORES_PER_TILE-1:0]                     cpu_ack_i
);

  // Serial return data from each debug chain.
  logic tdo_busif;
  logic tdo_cpu;
  logic tdo_jsp;

  // Capture serial commands and retain the selected module identifier.
  reg [`DBG_TOP_DATAREG_LEN     -1:0] input_shift_reg;
  reg [`DBG_TOP_MODULE_ID_LENGTH-1:0] module_id_reg;

  // Extract the module selection request and destination from the scan register.
  wire                                 select_cmd;
  wire [`DBG_TOP_MODULE_ID_LENGTH-1:0] module_id_in;
  // One select bit per debug chain.
  reg  [`DBG_TOP_MAX_MODULES     -1:0] module_selects;
  // Prevent chain selection changes while a transfer is active.
  wire                                 select_inhibit;
  wire [`DBG_TOP_MAX_MODULES     -1:0] module_inhibit;

  assign select_cmd   = input_shift_reg[`DBG_TOP_DATAREG_LEN-1];
  assign module_id_in = input_shift_reg[`DBG_TOP_DATAREG_LEN-2-:`DBG_TOP_MODULE_ID_LENGTH];

  // Update module_id_reg on the rising edge of tck_i.
  always @(posedge tck_i, posedge tlr_i) begin : p_module_id_reg
    if (tlr_i) begin
      module_id_reg <= 'h0;
    end else if (debug_select_i && select_cmd && update_dr_i && !select_inhibit) begin
      module_id_reg <= module_id_in;
    end
  end

  // Compute module_selects from the current inputs.
  always @(*) begin : p_module_selects
    module_selects                = 'h0;
    module_selects[module_id_reg] = 1'b1;
  end

  // Update input_shift_reg on the rising edge of tck_i.
  always @(posedge tck_i, posedge tlr_i) begin : p_input_shift_reg
    if (tlr_i) begin
      input_shift_reg <= 'h0;
    end else if (debug_select_i && shift_dr_i) begin
      input_shift_reg <= {tdi_i, input_shift_reg[`DBG_TOP_DATAREG_LEN-1:1]};
    end
  end

  // Connect the DBG AHB4 interface.
  peripheral_dbg_pu_riscv_module_ahb4 #(
    .ADDR_WIDTH     (ADDR_WIDTH),
    .DATA_WIDTH     (DATA_WIDTH),
    .DBG_DATAREG_LEN(DATAREG_LEN)
  ) u_dbg_ahb4 (
    .tck_i          (tck_i),
    .module_tdo_o   (tdo_busif),
    .tdi_i          (tdi_i),
    .tlr_i          (tlr_i),
    .capture_dr_i   (capture_dr_i),
    .shift_dr_i     (shift_dr_i),
    .update_dr_i    (update_dr_i),
    .data_register_i(input_shift_reg[`DBG_TOP_DATAREG_LEN-1-:DATAREG_LEN]),
    .module_select_i(module_selects[`DBG_TOP_BUSIF_DEBUG_MODULE]),
    .top_inhibit_o  (module_inhibit[`DBG_TOP_BUSIF_DEBUG_MODULE]),
    .hclk           (hclk),
    .hreset_n       (hreset_n),
    .hsel           (dbg_hsel),
    .haddr          (dbg_haddr),
    .hwdata         (dbg_hwdata),
    .hrdata         (dbg_hrdata),
    .hwrite         (dbg_hwrite),
    .hsize          (dbg_hsize),
    .hburst         (dbg_hburst),
    .hprot          (dbg_hprot),
    .htrans         (dbg_htrans),
    .hmastlock      (dbg_hmastlock),
    .hready         (dbg_hready),
    .hresp          (dbg_hresp)
  );

  // Connect the processor debug interface.
  peripheral_dbg_pu_riscv_module #(
    .X                   (X),
    .Y                   (Y),
    .Z                   (Z),
    .CORES_PER_TILE      (CORES_PER_TILE),
    .CPU_ADDR_WIDTH      (CPU_ADDR_WIDTH),
    .CPU_DATA_WIDTH      (CPU_DATA_WIDTH),
    .DBG_OR1K_DATAREG_LEN(`DBG_OR1K_DATAREG_LEN)
  ) u_dbg_cpu_or1k (
    .tck_i          (tck_i),
    .module_tdo_o   (tdo_cpu),
    .tdi_i          (tdi_i),
    .tlr_i          (tlr_i),
    .capture_dr_i   (capture_dr_i),
    .shift_dr_i     (shift_dr_i),
    .update_dr_i    (update_dr_i),
    .data_register_i(input_shift_reg[`DBG_TOP_DATAREG_LEN-1-:`DBG_OR1K_DATAREG_LEN]),
    .module_select_i(module_selects[`DBG_TOP_CPU_DEBUG_MODULE]),
    .top_inhibit_o  (module_inhibit[`DBG_TOP_CPU_DEBUG_MODULE]),
    .cpu_rstn_i     (cpu_rstn_i),
    .cpu_clk_i      (cpu_clk_i),
    .cpu_addr_o     (cpu_addr_o),
    .cpu_data_i     (cpu_data_i),
    .cpu_data_o     (cpu_data_o),
    .cpu_bp_i       (cpu_bp_i),
    .cpu_stall_o    (cpu_stall_o),
    .cpu_stb_o      (cpu_stb_o),
    .cpu_we_o       (cpu_we_o),
    .cpu_ack_i      (cpu_ack_i)
  );

  // Connect the serial port debug interface.
  peripheral_dbg_pu_riscv_jsp_module_ahb4 #(
    .DBG_JSP_DATAREG_LEN(`DBG_JSP_DATAREG_LEN)
  ) u_dbg_jsp (
    .rst_i          (tlr_i),
    .tck_i          (tck_i),
    .module_tdo_o   (tdo_jsp),
    .tdi_i          (tdi_i),
    .capture_dr_i   (capture_dr_i),
    .shift_dr_i     (shift_dr_i),
    .update_dr_i    (update_dr_i),
    .data_register_i(input_shift_reg[`DBG_TOP_DATAREG_LEN-1-:`DBG_JSP_DATAREG_LEN]),
    .module_select_i(module_selects[`DBG_TOP_JSP_DEBUG_MODULE]),
    .top_inhibit_o  (module_inhibit[`DBG_TOP_JSP_DEBUG_MODULE]),
    .preset_n       (preset_n),
    .pclk           (pclk),
    .psel           (jsp_psel),
    .penable        (jsp_penable),
    .pwrite         (jsp_pwrite),
    .paddr          (jsp_paddr),
    .pwdata         (jsp_pwdata),
    .prdata         (jsp_prdata),
    .pready         (jsp_pready),
    .pslverr        (jsp_pslverr),
    .int_o          (int_o)
  );

  assign module_inhibit[`DBG_TOP_RESERVED_DBG_MODULE] = 1'b0;
  assign select_inhibit                               = |module_inhibit;

  // Evaluate the TDO o logic.
  always @(*) begin : p_tdo_o
    case (module_id_reg)
      `DBG_TOP_BUSIF_DEBUG_MODULE: tdo_o = tdo_busif;
      `DBG_TOP_CPU_DEBUG_MODULE:   tdo_o = tdo_cpu;
      `DBG_TOP_JSP_DEBUG_MODULE:   tdo_o = tdo_jsp;
      default:                     tdo_o = 1'b0;
    endcase
  end
endmodule
