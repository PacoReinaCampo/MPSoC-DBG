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

`include "peripheral_dbg_pu_or1k_defines_axi4.sv"

// Transfer debug requests and return responses across clock domains.
module peripheral_dbg_pu_or1k_axi4_biu (
  // Debug interface signals
  input             tck_i,
  input             rst_i,
  input      [31:0] data_i,
  output     [31:0] data_o,
  input      [31:0] addr_i,
  input             strobe_i,
  input             rd_wrn_i,
  output reg        rdy_o,
  output            err_o,
  input      [ 2:0] word_size_i,

  // AMBA4 AXI4 Bus Interface master signals
  input         axi4_aclk_i,
  input         axi4_aresetn_i,
  output [ 3:0] axi4_awid_o,
  output [31:0] axi4_awaddr_o,
  output [ 7:0] axi4_awlen_o,
  output [ 2:0] axi4_awsize_o,
  output [ 1:0] axi4_awburst_o,
  output        axi4_awlock_o,
  output [ 3:0] axi4_awcache_o,
  output [ 2:0] axi4_awprot_o,
  output [ 3:0] axi4_awqos_o,
  output        axi4_awvalid_o,
  input         axi4_awready_i,
  output [31:0] axi4_wdata_o,
  output [ 3:0] axi4_wstrb_o,
  output        axi4_wlast_o,
  output        axi4_wvalid_o,
  input         axi4_wready_i,
  input  [ 3:0] axi4_bid_i,
  input  [ 1:0] axi4_bresp_i,
  input         axi4_bvalid_i,
  output        axi4_bready_o,
  output [ 3:0] axi4_arid_o,
  output [31:0] axi4_araddr_o,
  output [ 7:0] axi4_arlen_o,
  output [ 2:0] axi4_arsize_o,
  output [ 1:0] axi4_arburst_o,
  output        axi4_arlock_o,
  output [ 3:0] axi4_arcache_o,
  output [ 2:0] axi4_arprot_o,
  output [ 3:0] axi4_arqos_o,
  output        axi4_arvalid_o,
  input         axi4_arready_i,
  input  [ 3:0] axi4_rid_i,
  input  [31:0] axi4_rdata_i,
  input  [ 1:0] axi4_rresp_i,
  input         axi4_rlast_i,
  input         axi4_rvalid_i,
  output        axi4_rready_o
);

  // State encodings for the transfer sequencer.
  localparam [2:0] STATE_IDLE = 3'd0;
  localparam [2:0] STATE_WREQ = 3'd1;
  localparam [2:0] STATE_WRESP = 3'd2;
  localparam [2:0] STATE_RREQ = 3'd3;
  localparam [2:0] STATE_RRESP = 3'd4;

  // Latch the request address and associated transfer fields.
  reg [ 3:0] sel_reg;
  reg [ 2:0] size_reg;
  reg [31:0] addr_reg;
  reg [31:0] data_in_reg;
  reg [31:0] data_out_reg;
  reg        wr_reg;
  reg        str_sync;
  reg        rdy_sync;
  reg        err_reg;

  // Synchronize request and completion events between clock domains.
  reg rdy_sync_tff1;
  reg rdy_sync_tff2;
  reg rdy_sync_tff2q;
  reg str_sync_bff1;
  reg str_sync_bff2;
  reg str_sync_bff2q;

  // Decode enabled byte lanes from transfer size and address.
  reg  [ 3:0] be_dec;
  // A change in the synchronized request launches a bus transaction.
  wire        start_toggle;
  // Adjust the bus byte order for reads and writes.
  reg  [31:0] swapped_data_i;
  reg  [31:0] swapped_data_out;

`ifdef DBG_AXI4_LITTLE_ENDIAN
  // Map size and byte address to enabled lanes in little-endian order.
  always @(*) begin : p_be_dec
    case (word_size_i)
      3'h1: begin
        case (addr_i[1:0])
          2'b00:   be_dec = 4'b0001;
          2'b01:   be_dec = 4'b0010;
          2'b10:   be_dec = 4'b0100;
          default: be_dec = 4'b1000;
        endcase
      end
      3'h2:    be_dec = addr_i[1] ? 4'b1100 : 4'b0011;
      default: be_dec = 4'b1111;
    endcase
  end
`else
  // Map size and byte address to enabled lanes in big-endian order.
  always @(*) begin : p_be_dec_big_endian
    case (word_size_i)
      3'h1: begin
        case (addr_i[1:0])
          2'b00:   be_dec = 4'b1000;
          2'b01:   be_dec = 4'b0100;
          2'b10:   be_dec = 4'b0010;
          default: be_dec = 4'b0001;
        endcase
      end
      3'h2:    be_dec = addr_i[1] ? 4'b0011 : 4'b1100;
      default: be_dec = 4'b1111;
    endcase
  end
`endif

  // Place the incoming data in the selected write lanes.
  always @(*) begin : p_swapped_data_i
    case (be_dec)
      4'b1111: swapped_data_i = data_i;
      4'b0011: swapped_data_i = {16'h0, data_i[31:16]};
      4'b1100: swapped_data_i = data_i;
      4'b0001: swapped_data_i = {24'h0, data_i[31:24]};
      4'b0010: swapped_data_i = {16'h0, data_i[31:24], 8'h0};
      4'b0100: swapped_data_i = {8'h0, data_i[31:24], 16'h0};
      4'b1000: swapped_data_i = {data_i[31:24], 24'h0};
      default: swapped_data_i = data_i;
    endcase
  end

  // Update sel_reg, size_reg on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_sel_reg
    if (rst_i) begin
      sel_reg     <= 4'h0;
      size_reg    <= 3'h4;
      addr_reg    <= 32'h0;
      data_in_reg <= 32'h0;
      wr_reg      <= 1'b0;
    end else if (strobe_i && rdy_o) begin
      sel_reg  <= be_dec;
      size_reg <= word_size_i;
      addr_reg <= addr_i;
      if (!rd_wrn_i) begin
        data_in_reg <= swapped_data_i;
      end
      wr_reg <= ~rd_wrn_i;
    end
  end

  // Update str_sync on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_str_sync
    if (rst_i) begin
      str_sync <= 1'b0;
    end else if (strobe_i && rdy_o) begin
      str_sync <= ~str_sync;
    end
  end

  // Update rdy_sync_tff1, rdy_sync_tff2 on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_rdy_sync_tff1
    if (rst_i) begin
      rdy_sync_tff1  <= 1'b0;
      rdy_sync_tff2  <= 1'b0;
      rdy_sync_tff2q <= 1'b0;
      rdy_o          <= 1'b1;
    end else begin
      rdy_sync_tff1  <= rdy_sync;
      rdy_sync_tff2  <= rdy_sync_tff1;
      rdy_sync_tff2q <= rdy_sync_tff2;

      if (strobe_i && rdy_o) begin
        rdy_o <= 1'b0;
      end else if (rdy_sync_tff2 != rdy_sync_tff2q) begin
        rdy_o <= 1'b1;
      end
    end
  end

  assign data_o = data_out_reg;
  assign err_o  = err_reg;
  // Extract the selected read lanes from the returned bus data.
  always @(*) begin : p_swapped_data_out
    case (sel_reg)
      4'b1111: swapped_data_out = axi4_rdata_i;
      4'b0011: swapped_data_out = axi4_rdata_i;
      4'b1100: swapped_data_out = {16'h0, axi4_rdata_i[31:16]};
      4'b0001: swapped_data_out = axi4_rdata_i;
      4'b0010: swapped_data_out = {24'h0, axi4_rdata_i[15:8]};
      4'b0100: swapped_data_out = {16'h0, axi4_rdata_i[31:16]};
      4'b1000: swapped_data_out = {24'h0, axi4_rdata_i[31:24]};
      default: swapped_data_out = axi4_rdata_i;
    endcase
  end


  // Working values for axi_state through w_done.
  reg  [2:0] axi_state;
  reg        aw_done;
  reg        w_done;
  // Reset for the bus clock domain.
  wire       bus_rst = rst_i | (~axi4_aresetn_i);
  wire [2:0] axsize = (size_reg == 3'd1) ? 3'b000 : (size_reg == 3'd2) ? 3'b001 : 3'b010;

  // Update str_sync_bff1, str_sync_bff2 on the rising edge of axi4_aclk_i.
  always @(posedge axi4_aclk_i or posedge bus_rst) begin : p_str_sync_bff1
    if (bus_rst) begin
      str_sync_bff1  <= 1'b0;
      str_sync_bff2  <= 1'b0;
      str_sync_bff2q <= 1'b0;
    end else begin
      str_sync_bff1  <= str_sync;
      str_sync_bff2  <= str_sync_bff1;
      str_sync_bff2q <= str_sync_bff2;
    end
  end

  assign start_toggle = (str_sync_bff2 != str_sync_bff2q);

  // Update axi_state, aw_done on the rising edge of axi4_aclk_i.
  always @(posedge axi4_aclk_i or posedge bus_rst) begin : p_axi_state
    if (bus_rst) begin
      axi_state    <= STATE_IDLE;
      aw_done      <= 1'b0;
      w_done       <= 1'b0;
      err_reg      <= 1'b0;
      data_out_reg <= 32'h0;
      rdy_sync     <= 1'b0;
    end else begin
      case (axi_state)
        STATE_IDLE: begin
          aw_done <= 1'b0;
          w_done  <= 1'b0;
          if (start_toggle) begin
            axi_state <= wr_reg ? STATE_WREQ : STATE_RREQ;
          end
        end
        STATE_WREQ: begin
          if (axi4_awvalid_o && axi4_awready_i) aw_done <= 1'b1;
          if (axi4_wvalid_o && axi4_wready_i) w_done <= 1'b1;
          if ((aw_done || (axi4_awvalid_o && axi4_awready_i)) && (w_done || (axi4_wvalid_o && axi4_wready_i))) begin
            axi_state <= STATE_WRESP;
          end
        end
        STATE_WRESP: begin
          if (axi4_bvalid_i) begin
            err_reg   <= (axi4_bresp_i != 2'b00);
            rdy_sync  <= ~rdy_sync;
            axi_state <= STATE_IDLE;
          end
        end
        STATE_RREQ: begin
          if (axi4_arready_i) begin
            axi_state <= STATE_RRESP;
          end
        end
        STATE_RRESP: begin
          if (axi4_rvalid_i) begin
            err_reg <= (axi4_rresp_i != 2'b00);
            if (axi4_rresp_i == 2'b00) begin
              data_out_reg <= swapped_data_out;
            end
            rdy_sync  <= ~rdy_sync;
            axi_state <= STATE_IDLE;
          end
        end
        default: axi_state <= STATE_IDLE;
      endcase
    end
  end

  assign axi4_awid_o    = 4'h0;
  assign axi4_awaddr_o  = addr_reg;
  assign axi4_awlen_o   = 8'h00;
  assign axi4_awsize_o  = axsize;
  assign axi4_awburst_o = 2'b01;
  assign axi4_awlock_o  = 1'b0;
  assign axi4_awcache_o = 4'b0000;
  assign axi4_awprot_o  = 3'b000;
  assign axi4_awqos_o   = 4'h0;
  assign axi4_awvalid_o = (axi_state == STATE_WREQ) && !aw_done;

  assign axi4_wdata_o  = data_in_reg;
  assign axi4_wstrb_o  = sel_reg;
  assign axi4_wlast_o  = 1'b1;
  assign axi4_wvalid_o = (axi_state == STATE_WREQ) && !w_done;

  assign axi4_bready_o = (axi_state == STATE_WRESP);

  assign axi4_arid_o    = 4'h0;
  assign axi4_araddr_o  = addr_reg;
  assign axi4_arlen_o   = 8'h00;
  assign axi4_arsize_o  = axsize;
  assign axi4_arburst_o = 2'b01;
  assign axi4_arlock_o  = 1'b0;
  assign axi4_arcache_o = 4'b0000;
  assign axi4_arprot_o  = 3'b000;
  assign axi4_arqos_o   = 4'h0;
  assign axi4_arvalid_o = (axi_state == STATE_RREQ);

  assign axi4_rready_o = (axi_state == STATE_RRESP);

endmodule
