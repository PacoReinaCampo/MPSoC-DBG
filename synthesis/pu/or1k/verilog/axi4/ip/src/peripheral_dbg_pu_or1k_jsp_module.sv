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

module peripheral_dbg_pu_or1k_jsp_module #(
  parameter ADBG_JSP_SUPPORT_MULTI = "ENABLED"
) (
  // JTAG signals
  input         tck_i,
  output        module_tdo_o,
  input         tdi_i,

  // TAP states
  input         capture_dr_i,
  input         shift_dr_i,
  input         update_dr_i,

  input  [52:0] data_register_i,
  input         debug_select_i,
  input         module_select_i,
  output        top_inhibit_o,
  input         rst_i,

  // AMBA4 AXI4 Bus Interface slave
  input axi4_aclk_i,
  input axi4_aresetn_i,
  input [3:0] axi4_awid_i,
  input [31:0] axi4_awaddr_i,
  input [7:0] axi4_awlen_i,
  input [2:0] axi4_awsize_i,
  input [1:0] axi4_awburst_i,
  input axi4_awlock_i,
  input [3:0] axi4_awcache_i,
  input [2:0] axi4_awprot_i,
  input [3:0] axi4_awqos_i,
  input axi4_awvalid_i,
  output axi4_awready_o,
  input [31:0] axi4_wdata_i,
  input [3:0] axi4_wstrb_i,
  input axi4_wlast_i,
  input axi4_wvalid_i,
  output axi4_wready_o,
  output [3:0] axi4_bid_o,
  output [1:0] axi4_bresp_o,
  output axi4_bvalid_o,
  input axi4_bready_i,
  input [3:0] axi4_arid_i,
  input [31:0] axi4_araddr_i,
  input [7:0] axi4_arlen_i,
  input [2:0] axi4_arsize_i,
  input [1:0] axi4_arburst_i,
  input axi4_arlock_i,
  input [3:0] axi4_arcache_i,
  input [2:0] axi4_arprot_i,
  input [3:0] axi4_arqos_i,
  input axi4_arvalid_i,
  output axi4_arready_o,
  output [3:0] axi4_rid_o,
  output [31:0] axi4_rdata_o,
  output [1:0] axi4_rresp_o,
  output axi4_rlast_o,
  output axi4_rvalid_o,
  input axi4_rready_i,
  output int_o
);

  localparam [2:0] STATE_rd_idle   = 3'h0;
  localparam [2:0] STATE_rd_counts = 3'h1;
  localparam [2:0] STATE_rd_rdack  = 3'h2;
  localparam [2:0] STATE_rd_xfer   = 3'h3;

  localparam [2:0] STATE_wr_idle   = 3'h0;
  localparam [2:0] STATE_wr_wait   = 3'h1;
  localparam [2:0] STATE_wr_counts = 3'h2;
  localparam [2:0] STATE_wr_xfer   = 3'h3;

  reg  [3:0] read_bit_count;
  reg  [3:0] write_bit_count;
  reg  [3:0] input_word_count;
  reg  [3:0] output_word_count;
  reg  [3:0] user_word_count;
  reg  [7:0] data_out_shift_reg;

  reg        rd_bit_ct_en;
  reg        rd_bit_ct_rst;
  reg        wr_bit_ct_en;
  reg        wr_bit_ct_rst;
  reg        in_word_ct_sel;
  reg        out_word_ct_sel;
  reg        in_word_ct_en;
  reg        out_word_ct_en;
  reg        user_word_ct_en;
  reg        user_word_ct_sel;
  reg        out_reg_ld_en;
  reg        out_reg_shift_en;
  reg        out_reg_data_sel;
  reg        biu_rd_strobe;
  reg        biu_wr_strobe;

  wire       in_word_count_zero;
  wire       out_word_count_zero;
  wire       user_word_count_zero;
  wire       rd_bit_count_max;
  wire       wr_bit_count_max;

  wire [3:0] data_to_in_word_counter;
  wire [3:0] data_to_out_word_counter;
  wire [3:0] data_to_user_word_counter;
  wire [3:0] decremented_in_word_count;
  wire [3:0] decremented_out_word_count;
  wire [3:0] decremented_user_word_count;
  wire [3:0] count_data_in;
  wire [7:0] data_to_biu;
  wire [7:0] data_from_biu;
  wire [3:0] biu_space_available;
  wire [3:0] biu_bytes_available;
  wire [7:0] count_data_from_biu;
  wire [7:0] out_reg_data;

  reg  [2:0] wr_module_state;
  reg  [2:0] wr_module_next_state;
  reg  [2:0] rd_module_state;
  reg  [2:0] rd_module_next_state;

  assign count_data_from_biu = {biu_bytes_available, biu_space_available};
  assign count_data_in       = {tdi_i, data_register_i[52:50]};
  assign data_to_biu         = {tdi_i, data_register_i[52:46]};
  assign top_inhibit_o       = 1'b0;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      write_bit_count <= 4'h0;
    end else if (wr_bit_ct_rst) begin
      write_bit_count <= 4'h0;
    end else if (wr_bit_ct_en) begin
      write_bit_count <= write_bit_count + 4'h1;
    end
  end

  assign wr_bit_count_max = (write_bit_count == 4'h7);

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      read_bit_count <= 4'h0;
    end else if (rd_bit_ct_rst) begin
      read_bit_count <= 4'h0;
    end else if (rd_bit_ct_en) begin
      read_bit_count <= read_bit_count + 4'h1;
    end
  end

  assign rd_bit_count_max          = (read_bit_count == 4'h7);

  assign data_to_in_word_counter   = (in_word_ct_sel) ? decremented_in_word_count : biu_space_available;
  assign decremented_in_word_count = input_word_count - 4'h1;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      input_word_count <= 4'h0;
    end else if (in_word_ct_en) begin
      input_word_count <= data_to_in_word_counter;
    end
  end

  assign in_word_count_zero         = (input_word_count == 4'h0);

  assign data_to_out_word_counter   = (out_word_ct_sel) ? decremented_out_word_count : biu_bytes_available;
  assign decremented_out_word_count = output_word_count - 4'h1;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      output_word_count <= 4'h0;
    end else if (out_word_ct_en) begin
      output_word_count <= data_to_out_word_counter;
    end
  end

  assign out_word_count_zero         = (output_word_count == 4'h0);

  assign data_to_user_word_counter   = (user_word_ct_sel) ? decremented_user_word_count : count_data_in;
  assign decremented_user_word_count = user_word_count - 4'h1;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      user_word_count <= 4'h0;
    end else if (user_word_ct_en) begin
      user_word_count <= data_to_user_word_counter;
    end
  end

  assign user_word_count_zero = (user_word_count == 4'h0);
  assign out_reg_data         = (out_reg_data_sel) ? count_data_from_biu : data_from_biu;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      data_out_shift_reg <= 8'h0;
    end else if (out_reg_ld_en) begin
      data_out_shift_reg <= out_reg_data;
    end else if (out_reg_shift_en) begin
      data_out_shift_reg <= {1'b0, data_out_shift_reg[7:1]};
    end
  end

  assign module_tdo_o = data_out_shift_reg[0];

  peripheral_dbg_pu_or1k_jsp_biu jsp_axi4_i (
    .tck_i            (tck_i),
    .rst_i            (rst_i),
    .data_i           (data_to_biu),
    .data_o           (data_from_biu),
    .bytes_available_o(biu_bytes_available),
    .bytes_free_o     (biu_space_available),
    .rd_strobe_i      (biu_rd_strobe),
    .wr_strobe_i      (biu_wr_strobe),
    .debug_select_i   (debug_select_i),
    .axi4_aclk_i(axi4_aclk_i),
    .axi4_aresetn_i(axi4_aresetn_i),
    .axi4_awid_i(axi4_awid_i),
    .axi4_awaddr_i(axi4_awaddr_i),
    .axi4_awlen_i(axi4_awlen_i),
    .axi4_awsize_i(axi4_awsize_i),
    .axi4_awburst_i(axi4_awburst_i),
    .axi4_awlock_i(axi4_awlock_i),
    .axi4_awcache_i(axi4_awcache_i),
    .axi4_awprot_i(axi4_awprot_i),
    .axi4_awqos_i(axi4_awqos_i),
    .axi4_awvalid_i(axi4_awvalid_i),
    .axi4_awready_o(axi4_awready_o),
    .axi4_wdata_i(axi4_wdata_i),
    .axi4_wstrb_i(axi4_wstrb_i),
    .axi4_wlast_i(axi4_wlast_i),
    .axi4_wvalid_i(axi4_wvalid_i),
    .axi4_wready_o(axi4_wready_o),
    .axi4_bid_o(axi4_bid_o),
    .axi4_bresp_o(axi4_bresp_o),
    .axi4_bvalid_o(axi4_bvalid_o),
    .axi4_bready_i(axi4_bready_i),
    .axi4_arid_i(axi4_arid_i),
    .axi4_araddr_i(axi4_araddr_i),
    .axi4_arlen_i(axi4_arlen_i),
    .axi4_arsize_i(axi4_arsize_i),
    .axi4_arburst_i(axi4_arburst_i),
    .axi4_arlock_i(axi4_arlock_i),
    .axi4_arcache_i(axi4_arcache_i),
    .axi4_arprot_i(axi4_arprot_i),
    .axi4_arqos_i(axi4_arqos_i),
    .axi4_arvalid_i(axi4_arvalid_i),
    .axi4_arready_o(axi4_arready_o),
    .axi4_rid_o(axi4_rid_o),
    .axi4_rdata_o(axi4_rdata_o),
    .axi4_rresp_o(axi4_rresp_o),
    .axi4_rlast_o(axi4_rlast_o),
    .axi4_rvalid_o(axi4_rvalid_o),
    .axi4_rready_i(axi4_rready_i),
    .int_o(int_o)
  );

  // Input Control FSM
  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      wr_module_state <= STATE_wr_idle;
    end else begin
      wr_module_state <= wr_module_next_state;
    end
  end

  always @(*) begin
    case (wr_module_state)
      STATE_wr_idle: begin
        if (module_select_i && capture_dr_i) begin
          if (ADBG_JSP_SUPPORT_MULTI != "NONE") begin
            wr_module_next_state = STATE_wr_wait;
          end else begin
            wr_module_next_state = STATE_wr_counts;
          end
        end else begin
          wr_module_next_state = STATE_wr_idle;
        end
      end
      STATE_wr_wait: begin
        if (update_dr_i) begin
          wr_module_next_state = STATE_wr_idle;
        end else if (module_select_i && tdi_i) begin
          wr_module_next_state = STATE_wr_counts;
        end else begin
          wr_module_next_state = STATE_wr_wait;
        end
      end
      STATE_wr_counts: begin
        if (update_dr_i) begin
          wr_module_next_state = STATE_wr_idle;
        end else if (wr_bit_count_max) begin
          wr_module_next_state = STATE_wr_xfer;
        end else begin
          wr_module_next_state = STATE_wr_counts;
        end
      end
      STATE_wr_xfer: begin
        if (update_dr_i) begin
          wr_module_next_state = STATE_wr_idle;
        end else begin
          wr_module_next_state = STATE_wr_xfer;
        end
      end
      default: begin
        wr_module_next_state = STATE_wr_idle;
      end
    endcase
  end

  always @(*) begin
    wr_bit_ct_en     = 1'b0;
    wr_bit_ct_rst    = 1'b0;
    in_word_ct_sel   = 1'b0;
    user_word_ct_sel = 1'b0;
    in_word_ct_en    = 1'b0;
    user_word_ct_en  = 1'b0;
    biu_wr_strobe    = 1'b0;

    case (wr_module_state)
      STATE_wr_idle: begin
        in_word_ct_sel = 1'b0;
        if (wr_module_next_state != STATE_wr_idle) begin
          wr_bit_ct_rst = 1'b1;
          in_word_ct_en = 1'b1;
        end
      end
      STATE_wr_wait: begin
        wr_bit_ct_en = 1'b0;
      end
      STATE_wr_counts: begin
        if (shift_dr_i) begin
          wr_bit_ct_en     = 1'b1;
          user_word_ct_sel = 1'b0;
          if (wr_bit_count_max) begin
            wr_bit_ct_rst   = 1'b1;
            user_word_ct_en = 1'b1;
          end
        end
      end
      STATE_wr_xfer: begin
        if (shift_dr_i) begin
          wr_bit_ct_en     = 1'b1;
          in_word_ct_sel   = 1'b1;
          user_word_ct_sel = 1'b1;
          if (wr_bit_count_max) begin
            wr_bit_ct_rst = 1'b1;
            if (!(in_word_count_zero || user_word_count_zero)) begin
              biu_wr_strobe   = 1'b1;
              in_word_ct_en   = 1'b1;
              user_word_ct_en = 1'b1;
            end
          end
        end
      end
      default: begin
      end
    endcase
  end

  // Output Control FSM
  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      rd_module_state <= STATE_rd_idle;
    end else begin
      rd_module_state <= rd_module_next_state;
    end
  end

  always @(*) begin
    case (rd_module_state)
      STATE_rd_idle: begin
        if (module_select_i && capture_dr_i) begin
          rd_module_next_state = STATE_rd_counts;
        end else begin
          rd_module_next_state = STATE_rd_idle;
        end
      end
      STATE_rd_counts: begin
        if (update_dr_i) begin
          rd_module_next_state = STATE_rd_idle;
        end else if (rd_bit_count_max) begin
          rd_module_next_state = STATE_rd_rdack;
        end else begin
          rd_module_next_state = STATE_rd_counts;
        end
      end
      STATE_rd_rdack: begin
        if (update_dr_i) begin
          rd_module_next_state = STATE_rd_idle;
        end else begin
          rd_module_next_state = STATE_rd_xfer;
        end
      end
      STATE_rd_xfer: begin
        if (update_dr_i) begin
          rd_module_next_state = STATE_rd_idle;
        end else if (rd_bit_count_max) begin
          rd_module_next_state = STATE_rd_rdack;
        end else begin
          rd_module_next_state = STATE_rd_xfer;
        end
      end
      default: begin
        rd_module_next_state = STATE_rd_idle;
      end
    endcase
  end

  always @(*) begin
    rd_bit_ct_en     = 1'b0;
    rd_bit_ct_rst    = 1'b0;
    out_word_ct_sel  = 1'b0;
    out_word_ct_en   = 1'b0;
    out_reg_ld_en    = 1'b0;
    out_reg_shift_en = 1'b0;
    out_reg_data_sel = 1'b0;
    biu_rd_strobe    = 1'b0;

    case (rd_module_state)
      STATE_rd_idle: begin
        out_reg_data_sel = 1'b1;
        out_word_ct_sel  = 1'b0;
        if (rd_module_next_state != STATE_rd_idle) begin
          out_reg_ld_en  = 1'b1;
          rd_bit_ct_rst  = 1'b1;
          out_word_ct_en = 1'b1;
        end
      end
      STATE_rd_counts: begin
        if (shift_dr_i) begin
          rd_bit_ct_en     = 1'b1;
          out_reg_shift_en = 1'b1;
          if (rd_bit_count_max) begin
            rd_bit_ct_rst = 1'b1;
            if (!out_word_count_zero) begin
              out_reg_ld_en    = 1'b1;
              out_reg_shift_en = 1'b0;
            end
          end
        end
      end
      STATE_rd_rdack: begin
        if (shift_dr_i) begin
          rd_bit_ct_en     = 1'b1;
          out_reg_shift_en = 1'b1;
          out_reg_data_sel = 1'b0;
          if (!out_word_count_zero) begin
            biu_rd_strobe = 1'b1;
          end
        end
      end
      STATE_rd_xfer: begin
        if (shift_dr_i) begin
          rd_bit_ct_en     = 1'b1;
          out_word_ct_sel  = 1'b1;
          out_reg_shift_en = 1'b1;
          out_reg_data_sel = 1'b0;
          if (rd_bit_count_max) begin
            rd_bit_ct_rst = 1'b1;
            if (!out_word_count_zero) begin
              out_reg_ld_en    = 1'b1;
              out_reg_shift_en = 1'b0;
              out_word_ct_en   = 1'b1;
            end
          end
        end
      end
      default: begin
      end
    endcase
  end
endmodule
