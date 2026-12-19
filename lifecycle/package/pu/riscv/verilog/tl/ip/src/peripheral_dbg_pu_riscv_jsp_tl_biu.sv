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

module peripheral_dbg_pu_riscv_jsp_tl_biu (
  // Debug interface signals
  input        tck_i,
  input        rst_i,
  input  [7:0] data_i,
  output [7:0] data_o,
  output [3:0] bytes_available_o,
  output [3:0] bytes_free_o,
  input        rd_strobe_i,
  input        wr_strobe_i,

  // TileLink Bus Interface JSP slave signals
  input tl_clk_i,
  input tl_rst_i,
  input [2:0] tl_a_opcode_i,
  input [2:0] tl_a_param_i,
  input [1:0] tl_a_size_i,
  input [3:0] tl_a_source_i,
  input [2:0] tl_a_address_i,
  input [0:0] tl_a_mask_i,
  input [7:0] tl_a_data_i,
  input tl_a_corrupt_i,
  input tl_a_valid_i,
  output tl_a_ready_o,
  output [2:0] tl_d_opcode_o,
  output [1:0] tl_d_param_o,
  output [1:0] tl_d_size_o,
  output [3:0] tl_d_source_o,
  output tl_d_sink_o,
  output tl_d_denied_o,
  output [7:0] tl_d_data_o,
  output tl_d_corrupt_o,
  output tl_d_valid_o,
  input tl_d_ready_i,
  output int_o
);

  localparam [1:0] RD_IDLE  = 2'b11;
  localparam [1:0] RD_PUSH  = 2'b10;
  localparam [1:0] RD_POP   = 2'b01;
  localparam [1:0] RD_LATCH = 2'b00;

  localparam [1:0] WR_IDLE  = 2'b10;
  localparam [1:0] WR_PUSH  = 2'b01;
  localparam [1:0] WR_POP   = 2'b00;

  logic       bus_clk;
  logic       bus_rst;
  logic       bus_req;
  logic       bus_access;
  logic       bus_we;
  logic [2:0] bus_addr;
  logic [7:0] bus_wdata;
  logic [7:0] bus_rdata;

  reg   [7:0] data_in;
  reg   [7:0] rdata;
  reg         wen_tff;
  reg         ren_tff;

  wire        fifo_ack;
  wire  [3:0] wr_bytes_free;
  wire  [3:0] rd_bytes_avail;
  wire  [3:0] wr_bytes_avail;
  wire        rd_bytes_avail_not_zero;
  wire        ren_sff_out;
  wire  [7:0] rd_fifo_data_out;
  wire  [7:0] data_to_extbus;
  wire  [7:0] data_from_extbus;
  wire        wr_fifo_not_empty;
  wire        rx_fifo_rst;
  wire        tx_fifo_rst;

  reg         wda_rst;
  reg         wpp;
  reg         w_fifo_en;
  reg         ren_rst;
  reg         rdata_en;
  reg         rpp;
  reg         r_fifo_en;
  reg         r_bus_ack;
  reg         w_bus_ack;

  wire        wdata_avail;
  wire        fifo_rd;
  wire        fifo_wr;
  wire        pop;
  wire        rcz;

  logic [1:0] rd_fsm_state, next_rd_fsm_state;
  logic [1:0] wr_fsm_state, next_wr_fsm_state;

  logic [3:0] ier;
  logic [7:0] iir;
  logic [7:0] lcr;
  logic [4:0] mcr;
  logic [7:0] lsr;
  logic [7:0] msr;
  logic [7:0] scr;

  reg         reg_ack;
  wire        rd_fifo_not_full;
  wire        rd_fifo_becoming_empty;
  reg         thr_int_arm;
  wire        iir_read;

  // Bus slave bridge
  localparam [1:0] TL_IDLE   = 2'd0;
  localparam [1:0] TL_ACCESS = 2'd1;
  localparam [1:0] TL_RESP   = 2'd2;

  logic [1:0] tl_s_state;
  logic       tl_is_wr;
  logic [1:0] tl_size_reg;
  logic [3:0] tl_src_reg;
  logic [2:0] tl_addr_reg;
  logic [7:0] tl_wdata_reg;
  logic [7:0] tl_rdata_reg;

  assign bus_clk = tl_clk_i;
  assign bus_rst = tl_rst_i;

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) begin
      tl_s_state   <= TL_IDLE;
      tl_is_wr     <= 1'b0;
      tl_size_reg  <= 2'd0;
      tl_src_reg   <= 4'h0;
      tl_addr_reg  <= 3'h0;
      tl_wdata_reg <= 8'h0;
      tl_rdata_reg <= 8'h0;
    end else begin
      case (tl_s_state)
        TL_IDLE: begin
          if (tl_a_valid_i) begin
            tl_is_wr     <= (tl_a_opcode_i == 3'd0) || (tl_a_opcode_i == 3'd1);
            tl_size_reg  <= tl_a_size_i;
            tl_src_reg   <= tl_a_source_i;
            tl_addr_reg  <= tl_a_address_i;
            tl_wdata_reg <= tl_a_data_i;
            tl_s_state   <= TL_ACCESS;
          end
        end
        TL_ACCESS: begin
          if (fifo_ack || reg_ack) begin
            tl_rdata_reg <= bus_rdata;
            tl_s_state   <= TL_RESP;
          end
        end
        TL_RESP: begin
          if (tl_d_ready_i) tl_s_state <= TL_IDLE;
        end
        default: tl_s_state <= TL_IDLE;
      endcase
    end
  end

  assign bus_req        = (tl_s_state == TL_ACCESS);
  assign bus_access     = bus_req;
  assign bus_we         = tl_is_wr;
  assign bus_addr       = tl_addr_reg;
  assign bus_wdata      = tl_wdata_reg;

  assign tl_a_ready_o   = (tl_s_state == TL_IDLE);
  assign tl_d_opcode_o  = tl_is_wr ? 3'd0 : 3'd1;
  assign tl_d_param_o   = 2'b00;
  assign tl_d_size_o    = tl_size_reg;
  assign tl_d_source_o  = tl_src_reg;
  assign tl_d_sink_o    = 1'b0;
  assign tl_d_denied_o  = 1'b0;
  assign tl_d_data_o    = tl_rdata_reg;
  assign tl_d_corrupt_o = 1'b0;
  assign tl_d_valid_o   = (tl_s_state == TL_RESP);


  // TCK clock domain
  assign data_o = rdata;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      wen_tff <= 1'b0;
      ren_tff <= 1'b0;
      data_in <= 8'h0;
    end else begin
      if (wr_strobe_i) begin
        wen_tff <= ~wen_tff;
        data_in <= data_i;
      end
      if (rd_strobe_i) begin
        ren_tff <= ~ren_tff;
      end
    end
  end

  // Bus clock domain
  assign rd_bytes_avail_not_zero = |rd_bytes_avail;
  assign pop                     = ren_sff_out & rd_bytes_avail_not_zero;
  assign rcz                     = ~rd_bytes_avail_not_zero;
  assign fifo_ack                = r_bus_ack | w_bus_ack;
  assign wr_fifo_not_empty       = |wr_bytes_avail;

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) begin
      rdata <= 8'h0;
    end else if (rdata_en) begin
      rdata <= rd_fifo_data_out;
    end
  end

  peripheral_dbg_pu_riscv_syncflop wen_sff (
    .RESET    (rst_i),
    .DEST_CLK (bus_clk),
    .D_SET    (1'b0),
    .D_RST    (wda_rst),
    .TOGGLE_IN(wen_tff),
    .D_OUT    (wdata_avail)
  );

  peripheral_dbg_pu_riscv_syncflop ren_sff (
    .RESET    (rst_i),
    .DEST_CLK (bus_clk),
    .D_SET    (1'b0),
    .D_RST    (ren_rst),
    .TOGGLE_IN(ren_tff),
    .D_OUT    (ren_sff_out)
  );

  peripheral_dbg_pu_riscv_syncreg freespace_syncreg (
    .RST     (rst_i),
    .CLKA    (bus_clk),
    .CLKB    (tck_i),
    .DATA_IN (wr_bytes_free),
    .DATA_OUT(bytes_free_o)
  );

  peripheral_dbg_pu_riscv_syncreg bytesavail_syncreg (
    .RST     (rst_i),
    .CLKA    (bus_clk),
    .CLKB    (tck_i),
    .DATA_IN (rd_bytes_avail),
    .DATA_OUT(bytes_available_o)
  );

  peripheral_dbg_pu_riscv_bytefifo wr_fifo (
    .RST        (rst_i | rx_fifo_rst),
    .CLK        (bus_clk),
    .DATA_IN    (data_in),
    .DATA_OUT   (data_to_extbus),
    .PUSH_POPn  (wpp),
    .EN         (w_fifo_en),
    .BYTES_AVAIL(wr_bytes_avail),
    .BYTES_FREE (wr_bytes_free)
  );

  peripheral_dbg_pu_riscv_bytefifo rd_fifo (
    .RST        (rst_i | tx_fifo_rst),
    .CLK        (bus_clk),
    .DATA_IN    (data_from_extbus),
    .DATA_OUT   (rd_fifo_data_out),
    .PUSH_POPn  (rpp),
    .EN         (r_fifo_en),
    .BYTES_AVAIL(rd_bytes_avail),
    .BYTES_FREE ()
  );

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) rd_fsm_state <= RD_IDLE;
    else         rd_fsm_state <= next_rd_fsm_state;
  end

  always @(*) begin
    case (rd_fsm_state)
      RD_IDLE:  next_rd_fsm_state = fifo_wr ? RD_PUSH : (pop ? RD_POP : RD_IDLE);
      RD_PUSH:  next_rd_fsm_state = rcz ? RD_LATCH : (pop ? RD_POP : RD_IDLE);
      RD_POP:   next_rd_fsm_state = RD_LATCH;
      RD_LATCH: next_rd_fsm_state = fifo_wr ? RD_PUSH : (pop ? RD_POP : RD_IDLE);
      default:  next_rd_fsm_state = RD_IDLE;
    endcase
  end

  always @(*) begin
    ren_rst   = 1'b0;
    rpp       = 1'b0;
    r_fifo_en = 1'b0;
    rdata_en  = 1'b0;
    r_bus_ack = 1'b0;
    case (rd_fsm_state)
      RD_PUSH: begin
        rpp       = 1'b1;
        r_fifo_en = 1'b1;
        r_bus_ack = 1'b1;
      end
      RD_POP: begin
        ren_rst   = 1'b1;
        r_fifo_en = 1'b1;
      end
      RD_LATCH: rdata_en = 1'b1;
      default: ;
    endcase
  end

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) wr_fsm_state <= WR_IDLE;
    else         wr_fsm_state <= next_wr_fsm_state;
  end

  always @(*) begin
    case (wr_fsm_state)
      WR_IDLE: next_wr_fsm_state = fifo_rd ? WR_POP : (wdata_avail ? WR_PUSH : WR_IDLE);
      WR_PUSH: next_wr_fsm_state = fifo_rd ? WR_POP : WR_IDLE;
      WR_POP:  next_wr_fsm_state = wdata_avail ? WR_PUSH : WR_IDLE;
      default: next_wr_fsm_state = WR_IDLE;
    endcase
  end

  always @(*) begin
    wda_rst   = 1'b0;
    wpp       = 1'b0;
    w_fifo_en = 1'b0;
    w_bus_ack = 1'b0;
    case (wr_fsm_state)
      WR_PUSH: begin
        wda_rst   = 1'b1;
        wpp       = 1'b1;
        w_fifo_en = 1'b1;
      end
      WR_POP: begin
        w_bus_ack = 1'b1;
        w_fifo_en = 1'b1;
      end
      default: ;
    endcase
  end

  assign mcr              = 5'h0;
  assign msr              = 8'h0b;
  assign rd_fifo_not_full = !(rd_bytes_avail == 4'h8);
  assign lsr              = {1'b0, rd_fifo_not_full, rd_fifo_not_full, 4'h0, wr_fifo_not_empty};

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) begin
      ier <= 4'h0;
      lcr <= 8'h0;
      scr <= 8'h0;
    end else if (bus_access & bus_we) begin
      case (bus_addr)
        3'b001: if (!lcr[7]) ier <= bus_wdata[3:0];
        3'b011: lcr <= bus_wdata;
        3'b111: scr <= bus_wdata;
        default: ;
      endcase
    end
  end

  assign fifo_rd = bus_req & ~bus_we & (bus_addr == 3'b000) & ~lcr[7];
  assign fifo_wr = bus_req &  bus_we & (bus_addr == 3'b000) & ~lcr[7];

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) reg_ack <= 1'b0;
    else         reg_ack <= bus_req & (lcr[7] | (bus_addr != 3'b000));
  end

  assign rx_fifo_rst            = bus_access & bus_we & (bus_addr == 3'b010) & bus_wdata[1];
  assign tx_fifo_rst            = bus_access & bus_we & (bus_addr == 3'b010) & bus_wdata[2];
  assign rd_fifo_becoming_empty = r_fifo_en & (~rpp) & (rd_bytes_avail == 4'h1);
  assign iir_read               = bus_access & ~bus_we & (bus_addr == 3'b010);

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) begin
      thr_int_arm <= 1'b0;
    end else if (fifo_wr || rd_fifo_becoming_empty) begin
      thr_int_arm <= 1'b1;
    end else if (iir_read && !wr_fifo_not_empty) begin
      thr_int_arm <= 1'b0;
    end
  end

  always @(*) begin
    if (wr_fifo_not_empty)               iir = 8'b0000_0100;
    else if (thr_int_arm && rd_fifo_not_full) iir = 8'b0000_0010;
    else                                 iir = 8'b0000_0001;
  end

  always @(*) begin
    case (bus_addr)
      3'b000:  bus_rdata = data_to_extbus;
      3'b001:  bus_rdata = {4'h0, ier};
      3'b010:  bus_rdata = iir;
      3'b011:  bus_rdata = lcr;
      3'b100:  bus_rdata = {3'h0, mcr};
      3'b101:  bus_rdata = lsr;
      3'b110:  bus_rdata = msr;
      3'b111:  bus_rdata = scr;
      default: bus_rdata = 8'h0;
    endcase
  end

  assign data_from_extbus = bus_wdata;
  assign int_o            = (rd_fifo_not_full & thr_int_arm & ier[1]) | (wr_fifo_not_empty & ier[0]);
endmodule
