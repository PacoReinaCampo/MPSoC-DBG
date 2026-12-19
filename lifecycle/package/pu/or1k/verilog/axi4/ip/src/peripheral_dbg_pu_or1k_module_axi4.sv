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

`include "peripheral_dbg_pu_or1k_defines.sv"
`include "peripheral_dbg_pu_or1k_defines_axi4.sv"

module peripheral_dbg_pu_or1k_module_axi4 #(
  parameter ADBG_USE_HISPEED = "ENABLED"
) (
  // JTAG signals
  input             tck_i,
  output reg        module_tdo_o,
  input             tdi_i,

  // TAP states
  input             capture_dr_i,
  input             shift_dr_i,
  input             update_dr_i,

  input      [52:0] data_register_i,
  input             module_select_i,
  output reg        top_inhibit_o,
  input             rst_i,

  // AMBA4 AXI4 Bus Interface master
  input axi4_aclk_i,
  input axi4_aresetn_i,
  output [3:0] axi4_awid_o,
  output [31:0] axi4_awaddr_o,
  output [7:0] axi4_awlen_o,
  output [2:0] axi4_awsize_o,
  output [1:0] axi4_awburst_o,
  output axi4_awlock_o,
  output [3:0] axi4_awcache_o,
  output [2:0] axi4_awprot_o,
  output [3:0] axi4_awqos_o,
  output axi4_awvalid_o,
  input axi4_awready_i,
  output [31:0] axi4_wdata_o,
  output [3:0] axi4_wstrb_o,
  output axi4_wlast_o,
  output axi4_wvalid_o,
  input axi4_wready_i,
  input [3:0] axi4_bid_i,
  input [1:0] axi4_bresp_i,
  input axi4_bvalid_i,
  output axi4_bready_o,
  output [3:0] axi4_arid_o,
  output [31:0] axi4_araddr_o,
  output [7:0] axi4_arlen_o,
  output [2:0] axi4_arsize_o,
  output [1:0] axi4_arburst_o,
  output axi4_arlock_o,
  output [3:0] axi4_arcache_o,
  output [2:0] axi4_arprot_o,
  output [3:0] axi4_arqos_o,
  output axi4_arvalid_o,
  input axi4_arready_i,
  input [3:0] axi4_rid_i,
  input [31:0] axi4_rdata_i,
  input [1:0] axi4_rresp_i,
  input axi4_rlast_i,
  input axi4_rvalid_i,
  output axi4_rready_o
);

  localparam [3:0] STATE_idle    = 4'h0;
  localparam [3:0] STATE_Rbegin  = 4'h1;
  localparam [3:0] STATE_Rready  = 4'h2;
  localparam [3:0] STATE_Rstatus = 4'h3;
  localparam [3:0] STATE_Rburst  = 4'h4;
  localparam [3:0] STATE_Wready  = 4'h5;
  localparam [3:0] STATE_Wwait   = 4'h6;
  localparam [3:0] STATE_Wburst  = 4'h7;
  localparam [3:0] STATE_Wstatus = 4'h8;
  localparam [3:0] STATE_Rcrc    = 4'h9;
  localparam [3:0] STATE_Wcrc    = 4'ha;
  localparam [3:0] STATE_Wmatch  = 4'hb;

  reg  [                         31:0] address_counter;
  reg  [                          5:0] bit_count;
  reg  [                         15:0] word_count;
  reg  [                          3:0] operation;
  reg  [                         32:0] data_out_shift_reg;
  reg  [                         32:0] internal_reg_error;
  reg  [`DBG_AXI4_REGSELECT_SIZE-1:0] internal_register_select;

  reg                                  addr_sel;
  reg                                  addr_ct_en;
  reg                                  op_reg_en;
  reg                                  bit_ct_en;
  reg                                  bit_ct_rst;
  reg                                  word_ct_sel;
  reg                                  word_ct_en;
  reg                                  out_reg_ld_en;
  reg                                  out_reg_shift_en;
  reg                                  out_reg_data_sel;
  reg  [                          1:0] tdo_output_sel;
  reg                                  biu_strobe;
  reg                                  crc_clr;
  reg                                  crc_en;
  reg                                  crc_in_sel;
  reg                                  crc_shift_en;
  reg                                  regsel_ld_en;
  reg                                  intreg_ld_en;
  reg                                  error_reg_en;
  reg                                  biu_clr_err;

  wire                                 word_count_zero;
  wire                                 bit_count_max;
  wire                                 module_cmd;
  wire                                 biu_ready;
  wire                                 biu_err;
  wire                                 burst_instruction;
  wire                                 intreg_instruction;
  wire                                 intreg_write;
  reg                                  rd_op;
  wire                                 crc_match;
  wire                                 bit_count_32;

  reg  [                          5:0] word_size_bits;
  reg  [                          2:0] word_size_bytes;
  wire [                         32:0] incremented_address;
  wire [                         31:0] data_to_addr_counter;
  wire [                         15:0] data_to_word_counter;
  wire [                         15:0] decremented_word_count;
  wire [                         31:0] address_data_in;
  wire [                         15:0] count_data_in;
  wire [                          3:0] operation_in;
  wire [                         31:0] data_to_biu;
  wire [                         31:0] data_from_biu;
  wire [                         31:0] crc_data_out;
  wire                                 crc_data_in;
  wire                                 crc_serial_out;
  wire [                         32:0] out_reg_data;
  reg  [                         32:0] data_from_internal_reg;
  wire                                 biu_rst;
  wire [`DBG_AXI4_REGSELECT_SIZE-1:0] reg_select_data;

  reg  [                          3:0] module_state;
  reg  [                          3:0] module_next_state;

  assign module_cmd      = ~(data_register_i[52]);
  assign operation_in    = data_register_i[51:48];
  assign address_data_in = data_register_i[47:16];
  assign count_data_in   = data_register_i[15:0];
  assign reg_select_data = data_register_i[47:(47-(`DBG_AXI4_REGSELECT_SIZE-1))];

  generate
    if (ADBG_USE_HISPEED != "NONE") begin : gen_hispeed
      assign data_to_biu = {tdi_i, data_register_i[52:22]};
    end else begin : gen_stdspeed
      assign data_to_biu = data_register_i[52:21];
    end
  endgenerate

  assign burst_instruction  = (~operation_in[3]) & (operation_in[0] | operation_in[1]);
  assign intreg_instruction = (operation_in == `DBG_AXI4_CMD_IREG_WR) | (operation_in == `DBG_AXI4_CMD_IREG_SEL);
  assign intreg_write       = (operation_in == `DBG_AXI4_CMD_IREG_WR);

  always @(*) begin
    case (operation)
      `DBG_AXI4_CMD_BWRITE8: begin
        word_size_bits  = 6'd7;
        word_size_bytes = 3'd1;
        rd_op           = 1'b0;
      end
      `DBG_AXI4_CMD_BWRITE16: begin
        word_size_bits  = 6'd15;
        word_size_bytes = 3'd2;
        rd_op           = 1'b0;
      end
      `DBG_AXI4_CMD_BWRITE32: begin
        word_size_bits  = 6'd31;
        word_size_bytes = 3'd4;
        rd_op           = 1'b0;
      end
      `DBG_AXI4_CMD_BREAD8: begin
        word_size_bits  = 6'd7;
        word_size_bytes = 3'd1;
        rd_op           = 1'b1;
      end
      `DBG_AXI4_CMD_BREAD16: begin
        word_size_bits  = 6'd15;
        word_size_bytes = 3'd2;
        rd_op           = 1'b1;
      end
      `DBG_AXI4_CMD_BREAD32: begin
        word_size_bits  = 6'd31;
        word_size_bytes = 3'd4;
        rd_op           = 1'b1;
      end
      default: begin
        word_size_bits  = 6'd31;
        word_size_bytes = 3'd4;
        rd_op           = 1'b0;
      end
    endcase
  end

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      internal_register_select <= 1'h0;
    end else if (regsel_ld_en) begin
      internal_register_select <= reg_select_data;
    end
  end

  always @(*) begin
    case (internal_register_select)
      `DBG_AXI4_INTREG_ERROR: data_from_internal_reg = internal_reg_error;
      default:                    data_from_internal_reg = internal_reg_error;
    endcase
  end

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      internal_reg_error <= 33'h0;
    end else if (intreg_ld_en && (reg_select_data == `DBG_AXI4_INTREG_ERROR)) begin
      if (data_register_i[46]) begin
        internal_reg_error[0] <= 1'b0;
      end
    end else if (error_reg_en && !internal_reg_error[0]) begin
      if (ADBG_USE_HISPEED != "NONE") begin
        if (biu_err || (!biu_ready)) begin
          internal_reg_error[0] <= 1'b1;
        end else if (biu_strobe) begin
          internal_reg_error[32:1] <= address_counter;
        end
      end else begin
        if (biu_err) begin
          internal_reg_error[0] <= 1'b1;
        end else if (biu_strobe) begin
          internal_reg_error[32:1] <= address_counter;
        end
      end
    end else if (biu_strobe && !internal_reg_error[0]) begin
      internal_reg_error[32:1] <= address_counter;
    end
  end

  assign data_to_addr_counter = (addr_sel) ? incremented_address[31:0] : address_data_in;
  assign incremented_address  = {1'b0, address_counter} + {30'h0, word_size_bytes};

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      address_counter <= 32'h0;
    end else if (addr_ct_en) begin
      address_counter <= data_to_addr_counter;
    end
  end

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      operation <= 4'h0;
    end else if (op_reg_en) begin
      operation <= operation_in;
    end
  end

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      bit_count <= 6'h0;
    end else if (bit_ct_rst) begin
      bit_count <= 6'h0;
    end else if (bit_ct_en) begin
      bit_count <= bit_count + 6'h1;
    end
  end

  assign bit_count_max          = (bit_count == word_size_bits);
  assign bit_count_32           = (bit_count == 6'h20);

  assign data_to_word_counter   = (word_ct_sel) ? decremented_word_count : count_data_in;
  assign decremented_word_count = word_count - 16'h1;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      word_count <= 16'h0;
    end else if (word_ct_en) begin
      word_count <= data_to_word_counter;
    end
  end

  assign word_count_zero = (word_count == 16'h0);
  assign out_reg_data    = (out_reg_data_sel) ? data_from_internal_reg : {1'b0, data_from_biu};

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      data_out_shift_reg <= 33'h0;
    end else if (out_reg_ld_en) begin
      data_out_shift_reg <= out_reg_data;
    end else if (out_reg_shift_en) begin
      data_out_shift_reg <= {1'b0, data_out_shift_reg[32:1]};
    end
  end

  always @(*) begin
    if (tdo_output_sel == 2'h0) begin
      module_tdo_o = biu_ready;
    end else if (tdo_output_sel == 2'h1) begin
      module_tdo_o = data_out_shift_reg[0];
    end else if (tdo_output_sel == 2'h2) begin
      module_tdo_o = crc_match;
    end else begin
      module_tdo_o = crc_serial_out;
    end
  end

  assign biu_rst = rst_i | biu_clr_err;

  peripheral_dbg_pu_or1k_axi4_biu axi4_biu_i (
    .tck_i      (tck_i),
    .rst_i      (biu_rst),
    .data_i     (data_to_biu),
    .data_o     (data_from_biu),
    .addr_i     (address_counter),
    .strobe_i   (biu_strobe),
    .rd_wrn_i   (rd_op),
    .rdy_o      (biu_ready),
    .err_o      (biu_err),
    .word_size_i(word_size_bytes),

    .axi4_aclk_i(axi4_aclk_i),
    .axi4_aresetn_i(axi4_aresetn_i),
    .axi4_awid_o(axi4_awid_o),
    .axi4_awaddr_o(axi4_awaddr_o),
    .axi4_awlen_o(axi4_awlen_o),
    .axi4_awsize_o(axi4_awsize_o),
    .axi4_awburst_o(axi4_awburst_o),
    .axi4_awlock_o(axi4_awlock_o),
    .axi4_awcache_o(axi4_awcache_o),
    .axi4_awprot_o(axi4_awprot_o),
    .axi4_awqos_o(axi4_awqos_o),
    .axi4_awvalid_o(axi4_awvalid_o),
    .axi4_awready_i(axi4_awready_i),
    .axi4_wdata_o(axi4_wdata_o),
    .axi4_wstrb_o(axi4_wstrb_o),
    .axi4_wlast_o(axi4_wlast_o),
    .axi4_wvalid_o(axi4_wvalid_o),
    .axi4_wready_i(axi4_wready_i),
    .axi4_bid_i(axi4_bid_i),
    .axi4_bresp_i(axi4_bresp_i),
    .axi4_bvalid_i(axi4_bvalid_i),
    .axi4_bready_o(axi4_bready_o),
    .axi4_arid_o(axi4_arid_o),
    .axi4_araddr_o(axi4_araddr_o),
    .axi4_arlen_o(axi4_arlen_o),
    .axi4_arsize_o(axi4_arsize_o),
    .axi4_arburst_o(axi4_arburst_o),
    .axi4_arlock_o(axi4_arlock_o),
    .axi4_arcache_o(axi4_arcache_o),
    .axi4_arprot_o(axi4_arprot_o),
    .axi4_arqos_o(axi4_arqos_o),
    .axi4_arvalid_o(axi4_arvalid_o),
    .axi4_arready_i(axi4_arready_i),
    .axi4_rid_i(axi4_rid_i),
    .axi4_rdata_i(axi4_rdata_i),
    .axi4_rresp_i(axi4_rresp_i),
    .axi4_rlast_i(axi4_rlast_i),
    .axi4_rvalid_i(axi4_rvalid_i),
    .axi4_rready_o(axi4_rready_o)
  );

  assign crc_data_in = (crc_in_sel) ? tdi_i : data_out_shift_reg[0];

  peripheral_dbg_pu_or1k_crc32 axi4_crc_i (
    .clk       (tck_i),
    .data      (crc_data_in),
    .enable    (crc_en),
    .shift     (crc_shift_en),
    .clr       (crc_clr),
    .rst       (rst_i),
    .crc_out   (crc_data_out),
    .serial_out(crc_serial_out)
  );

  assign crc_match = (data_register_i[52:21] == crc_data_out);

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      module_state <= STATE_idle;
    end else begin
      module_state <= module_next_state;
    end
  end

  always @(*) begin
    case (module_state)
      STATE_idle: begin
        if (module_cmd && module_select_i && update_dr_i && burst_instruction && operation_in[2]) begin
          module_next_state = STATE_Rbegin;
        end else if (module_cmd && module_select_i && update_dr_i && burst_instruction) begin
          module_next_state = STATE_Wready;
        end else begin
          module_next_state = STATE_idle;
        end
      end
      STATE_Rbegin: begin
        if (word_count_zero) begin
          module_next_state = STATE_idle;
        end else begin
          module_next_state = STATE_Rready;
        end
      end
      STATE_Rready: begin
        if (module_select_i && capture_dr_i) begin
          module_next_state = STATE_Rstatus;
        end else begin
          module_next_state = STATE_Rready;
        end
      end
      STATE_Rstatus: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else if (biu_ready) begin
          module_next_state = STATE_Rburst;
        end else begin
          module_next_state = STATE_Rstatus;
        end
      end
      STATE_Rburst: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else if (bit_count_max && word_count_zero) begin
          module_next_state = STATE_Rcrc;
        end else if (bit_count_max && (ADBG_USE_HISPEED == "NONE")) begin
          module_next_state = STATE_Rstatus;
        end else begin
          module_next_state = STATE_Rburst;
        end
      end
      STATE_Rcrc: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else begin
          module_next_state = STATE_Rcrc;
        end
      end
      STATE_Wready: begin
        if (word_count_zero) begin
          module_next_state = STATE_idle;
        end else if (module_select_i && capture_dr_i) begin
          module_next_state = STATE_Wwait;
        end else begin
          module_next_state = STATE_Wready;
        end
      end
      STATE_Wwait: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else if (module_select_i && data_register_i[52]) begin
          module_next_state = STATE_Wburst;
        end else begin
          module_next_state = STATE_Wwait;
        end
      end
      STATE_Wburst: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else if (bit_count_max) begin
          if (ADBG_USE_HISPEED != "NONE") begin
            if (word_count_zero) begin
              module_next_state = STATE_Wcrc;
            end else begin
              module_next_state = STATE_Wburst;
            end
          end else begin
            module_next_state = STATE_Wstatus;
          end
        end else begin
          module_next_state = STATE_Wburst;
        end
      end
      STATE_Wstatus: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else if (word_count_zero) begin
          module_next_state = STATE_Wcrc;
        end else begin
          module_next_state = STATE_Wburst;
        end
      end
      STATE_Wcrc: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else if (bit_count_32) begin
          module_next_state = STATE_Wmatch;
        end else begin
          module_next_state = STATE_Wcrc;
        end
      end
      STATE_Wmatch: begin
        if (update_dr_i) begin
          module_next_state = STATE_idle;
        end else begin
          module_next_state = STATE_Wmatch;
        end
      end
      default: begin
        module_next_state = STATE_idle;
      end
    endcase
  end

  always @(*) begin
    addr_sel         = 1'b1;
    addr_ct_en       = 1'b0;
    op_reg_en        = 1'b0;
    bit_ct_en        = 1'b0;
    bit_ct_rst       = 1'b0;
    word_ct_sel      = 1'b1;
    word_ct_en       = 1'b0;
    out_reg_ld_en    = 1'b0;
    out_reg_shift_en = 1'b0;
    tdo_output_sel   = 2'b01;
    biu_strobe       = 1'b0;
    crc_clr          = 1'b0;
    crc_en           = 1'b0;
    crc_in_sel       = 1'b0;
    crc_shift_en     = 1'b0;
    out_reg_data_sel = 1'b1;
    regsel_ld_en     = 1'b0;
    intreg_ld_en     = 1'b0;
    error_reg_en     = 1'b0;
    biu_clr_err      = 1'b0;
    top_inhibit_o    = 1'b0;

    case (module_state)
      STATE_idle: begin
        addr_sel    = 1'b0;
        word_ct_sel = 1'b0;
        if (module_select_i & shift_dr_i) begin
          out_reg_shift_en = 1'b1;
        end
        if (module_select_i & capture_dr_i) begin
          out_reg_data_sel = 1'b1;
          out_reg_ld_en    = 1'b1;
        end
        if (module_select_i & module_cmd & update_dr_i) begin
          if (intreg_instruction) begin
            regsel_ld_en = 1'b1;
          end
          if (intreg_write) begin
            intreg_ld_en = 1'b1;
          end
        end
        if (module_next_state != STATE_idle) begin
          addr_ct_en = 1'b1;
          op_reg_en  = 1'b1;
          bit_ct_rst = 1'b1;
          word_ct_en = 1'b1;
          crc_clr    = 1'b1;
        end
      end
      STATE_Rbegin: begin
        if (!word_count_zero) begin
          biu_strobe = 1'b1;
          addr_sel   = 1'b1;
          addr_ct_en = 1'b1;
        end
      end
      STATE_Rready: begin
      end
      STATE_Rstatus: begin
        tdo_output_sel = 2'h0;
        top_inhibit_o  = 1'b1;
        if (module_next_state == STATE_Rburst) begin
          error_reg_en     = 1'b1;
          out_reg_data_sel = 1'b0;
          out_reg_ld_en    = 1'b1;
          bit_ct_rst       = 1'b1;
          word_ct_sel      = 1'b1;
          word_ct_en       = 1'b1;
          if (!(decremented_word_count == 16'h0) && !word_count_zero) begin
            biu_strobe = 1'b1;
            addr_sel   = 1'b1;
            addr_ct_en = 1'b1;
          end
        end
      end
      STATE_Rburst: begin
        tdo_output_sel   = 2'h1;
        out_reg_shift_en = 1'b1;
        bit_ct_en        = 1'b1;
        crc_en           = 1'b1;
        crc_in_sel       = 1'b0;
        top_inhibit_o    = 1'b1;
        if ((ADBG_USE_HISPEED != "NONE") && bit_count_max) begin
          error_reg_en     = 1'b1;
          out_reg_data_sel = 1'b0;
          out_reg_ld_en    = 1'b1;
          bit_ct_rst       = 1'b1;
          word_ct_sel      = 1'b1;
          word_ct_en       = 1'b1;
          if (!(decremented_word_count == 16'h0) && !word_count_zero) begin
            biu_strobe = 1'b1;
            addr_sel   = 1'b1;
            addr_ct_en = 1'b1;
          end
        end
      end
      STATE_Rcrc: begin
        tdo_output_sel = 2'h3;
        crc_shift_en   = 1'b1;
        top_inhibit_o  = 1'b1;
      end
      STATE_Wready: begin
      end
      STATE_Wwait: begin
        tdo_output_sel = 2'h1;
        top_inhibit_o  = 1'b1;
        if (module_next_state == STATE_Wburst) begin
          biu_clr_err = 1'b1;
          bit_ct_en   = 1'b1;
          word_ct_sel = 1'b1;
          word_ct_en  = 1'b1;
          crc_en      = 1'b1;
          crc_in_sel  = 1'b1;
        end
      end
      STATE_Wburst: begin
        bit_ct_en      = 1'b1;
        tdo_output_sel = 2'h1;
        crc_en         = 1'b1;
        crc_in_sel     = 1'b1;
        top_inhibit_o  = 1'b1;
        if ((ADBG_USE_HISPEED != "NONE") && bit_count_max) begin
          error_reg_en = 1'b1;
          bit_ct_rst   = 1'b1;
          biu_strobe   = 1'b1;
          addr_ct_en   = 1'b1;
          word_ct_sel  = 1'b1;
          word_ct_en   = 1'b1;
        end
      end
      STATE_Wstatus: begin
        tdo_output_sel = 2'h0;
        error_reg_en   = 1'b1;
        biu_strobe     = 1'b1;
        word_ct_sel    = 1'b1;
        word_ct_en     = 1'b1;
        bit_ct_rst     = 1'b1;
        addr_ct_en     = 1'b1;
        top_inhibit_o  = 1'b1;
      end
      STATE_Wcrc: begin
        bit_ct_en     = 1'b1;
        top_inhibit_o = 1'b1;
        if (module_next_state == STATE_Wmatch) begin
          tdo_output_sel = 2'h2;
        end
      end
      STATE_Wmatch: begin
        tdo_output_sel = 2'h2;
        top_inhibit_o  = 1'b1;
        if (module_next_state == STATE_idle) begin
          error_reg_en = 1'b1;
        end
      end
      default: begin
      end
    endcase
  end
endmodule
