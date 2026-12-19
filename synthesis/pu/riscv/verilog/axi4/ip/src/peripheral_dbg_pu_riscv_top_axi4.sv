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

module peripheral_dbg_pu_riscv_top_axi4 #(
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
  input      tlr_i,
  input      shift_dr_i,
  input      pause_dr_i,
  input      update_dr_i,
  input      capture_dr_i,

  // Instructions
  input      debug_select_i,

  // AMBA4 AXI4 Bus Interface Master Interface
  input ACLK,
  input ARESETn,
  output [3:0] dbg_AWID,
  output [ADDR_WIDTH-1:0] dbg_AWADDR,
  output [7:0] dbg_AWLEN,
  output [2:0] dbg_AWSIZE,
  output [1:0] dbg_AWBURST,
  output dbg_AWLOCK,
  output [3:0] dbg_AWCACHE,
  output [2:0] dbg_AWPROT,
  output [3:0] dbg_AWQOS,
  output dbg_AWVALID,
  input dbg_AWREADY,
  output [DATA_WIDTH-1:0] dbg_WDATA,
  output [DATA_WIDTH/8-1:0] dbg_WSTRB,
  output dbg_WLAST,
  output dbg_WVALID,
  input dbg_WREADY,
  input [3:0] dbg_BID,
  input [1:0] dbg_BRESP,
  input dbg_BVALID,
  output dbg_BREADY,
  output [3:0] dbg_ARID,
  output [ADDR_WIDTH-1:0] dbg_ARADDR,
  output [7:0] dbg_ARLEN,
  output [2:0] dbg_ARSIZE,
  output [1:0] dbg_ARBURST,
  output dbg_ARLOCK,
  output [3:0] dbg_ARCACHE,
  output [2:0] dbg_ARPROT,
  output [3:0] dbg_ARQOS,
  output dbg_ARVALID,
  input dbg_ARREADY,
  input [3:0] dbg_RID,
  input [DATA_WIDTH-1:0] dbg_RDATA,
  input [1:0] dbg_RRESP,
  input dbg_RLAST,
  input dbg_RVALID,
  output dbg_RREADY,

  // AMBA4 AXI4 Bus Interface JSP Slave Interface
  input jsp_ACLK,
  input jsp_ARESETn,
  input [3:0] jsp_AWID,
  input [2:0] jsp_AWADDR,
  input jsp_AWVALID,
  output jsp_AWREADY,
  input [7:0] jsp_WDATA,
  input [0:0] jsp_WSTRB,
  input jsp_WLAST,
  input jsp_WVALID,
  output jsp_WREADY,
  output [3:0] jsp_BID,
  output [1:0] jsp_BRESP,
  output jsp_BVALID,
  input jsp_BREADY,
  input [3:0] jsp_ARID,
  input [2:0] jsp_ARADDR,
  input jsp_ARVALID,
  output jsp_ARREADY,
  output [3:0] jsp_RID,
  output [7:0] jsp_RDATA,
  output [1:0] jsp_RRESP,
  output jsp_RLAST,
  output jsp_RVALID,
  input jsp_RREADY,
  output int_o,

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

  logic                                 tdo_busif;
  logic                                 tdo_cpu;
  logic                                 tdo_jsp;

  reg   [`DBG_TOP_DATAREG_LEN     -1:0] input_shift_reg;
  reg   [`DBG_TOP_MODULE_ID_LENGTH-1:0] module_id_reg;

  wire                                  select_cmd;
  wire  [`DBG_TOP_MODULE_ID_LENGTH-1:0] module_id_in;
  reg   [`DBG_TOP_MAX_MODULES     -1:0] module_selects;
  wire                                  select_inhibit;
  wire  [`DBG_TOP_MAX_MODULES     -1:0] module_inhibit;

  assign select_cmd   = input_shift_reg[`DBG_TOP_DATAREG_LEN-1];
  assign module_id_in = input_shift_reg[`DBG_TOP_DATAREG_LEN-2-:`DBG_TOP_MODULE_ID_LENGTH];

  always @(posedge tck_i, posedge tlr_i) begin
    if (tlr_i) begin
      module_id_reg <= 'h0;
    end else if (debug_select_i && select_cmd && update_dr_i && !select_inhibit) begin
      module_id_reg <= module_id_in;
    end
  end

  always @(*) begin
    module_selects                = 'h0;
    module_selects[module_id_reg] = 1'b1;
  end

  always @(posedge tck_i, posedge tlr_i) begin
    if (tlr_i) begin
      input_shift_reg <= 'h0;
    end else if (debug_select_i && shift_dr_i) begin
      input_shift_reg <= {tdi_i, input_shift_reg[`DBG_TOP_DATAREG_LEN-1:1]};
    end
  end

  peripheral_dbg_pu_riscv_module_axi4 #(
    .ADDR_WIDTH     (ADDR_WIDTH),
    .DATA_WIDTH     (DATA_WIDTH),
    .DBG_DATAREG_LEN(DATAREG_LEN)
  ) i_dbg_axi4 (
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
    .ACLK(ACLK),
    .ARESETn(ARESETn),
    .AWID(dbg_AWID),
    .AWADDR(dbg_AWADDR),
    .AWLEN(dbg_AWLEN),
    .AWSIZE(dbg_AWSIZE),
    .AWBURST(dbg_AWBURST),
    .AWLOCK(dbg_AWLOCK),
    .AWCACHE(dbg_AWCACHE),
    .AWPROT(dbg_AWPROT),
    .AWQOS(dbg_AWQOS),
    .AWVALID(dbg_AWVALID),
    .AWREADY(dbg_AWREADY),
    .WDATA(dbg_WDATA),
    .WSTRB(dbg_WSTRB),
    .WLAST(dbg_WLAST),
    .WVALID(dbg_WVALID),
    .WREADY(dbg_WREADY),
    .BID(dbg_BID),
    .BRESP(dbg_BRESP),
    .BVALID(dbg_BVALID),
    .BREADY(dbg_BREADY),
    .ARID(dbg_ARID),
    .ARADDR(dbg_ARADDR),
    .ARLEN(dbg_ARLEN),
    .ARSIZE(dbg_ARSIZE),
    .ARBURST(dbg_ARBURST),
    .ARLOCK(dbg_ARLOCK),
    .ARCACHE(dbg_ARCACHE),
    .ARPROT(dbg_ARPROT),
    .ARQOS(dbg_ARQOS),
    .ARVALID(dbg_ARVALID),
    .ARREADY(dbg_ARREADY),
    .RID(dbg_RID),
    .RDATA(dbg_RDATA),
    .RRESP(dbg_RRESP),
    .RLAST(dbg_RLAST),
    .RVALID(dbg_RVALID),
    .RREADY(dbg_RREADY)
  );

  peripheral_dbg_pu_riscv_module #(
    .X                   (X),
    .Y                   (Y),
    .Z                   (Z),
    .CORES_PER_TILE      (CORES_PER_TILE),
    .CPU_ADDR_WIDTH      (CPU_ADDR_WIDTH),
    .CPU_DATA_WIDTH      (CPU_DATA_WIDTH),
    .DBG_OR1K_DATAREG_LEN(`DBG_OR1K_DATAREG_LEN)
  ) i_dbg_cpu_or1k (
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

  peripheral_dbg_pu_riscv_jsp_module_axi4 #(
    .DBG_JSP_DATAREG_LEN(`DBG_JSP_DATAREG_LEN)
  ) i_dbg_jsp (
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
    .ACLK(jsp_ACLK),
    .ARESETn(jsp_ARESETn),
    .AWID(jsp_AWID),
    .AWADDR(jsp_AWADDR),
    .AWVALID(jsp_AWVALID),
    .AWREADY(jsp_AWREADY),
    .WDATA(jsp_WDATA),
    .WSTRB(jsp_WSTRB),
    .WLAST(jsp_WLAST),
    .WVALID(jsp_WVALID),
    .WREADY(jsp_WREADY),
    .BID(jsp_BID),
    .BRESP(jsp_BRESP),
    .BVALID(jsp_BVALID),
    .BREADY(jsp_BREADY),
    .ARID(jsp_ARID),
    .ARADDR(jsp_ARADDR),
    .ARVALID(jsp_ARVALID),
    .ARREADY(jsp_ARREADY),
    .RID(jsp_RID),
    .RDATA(jsp_RDATA),
    .RRESP(jsp_RRESP),
    .RLAST(jsp_RLAST),
    .RVALID(jsp_RVALID),
    .RREADY(jsp_RREADY),
    .int_o(int_o)
  );

  assign module_inhibit[`DBG_TOP_RESERVED_DBG_MODULE] = 1'b0;
  assign select_inhibit                               = |module_inhibit;

  always @(*) begin
    case (module_id_reg)
      `DBG_TOP_BUSIF_DEBUG_MODULE: tdo_o = tdo_busif;
      `DBG_TOP_CPU_DEBUG_MODULE:   tdo_o = tdo_cpu;
      `DBG_TOP_JSP_DEBUG_MODULE:   tdo_o = tdo_jsp;
      default:                     tdo_o = 1'b0;
    endcase
  end
endmodule
