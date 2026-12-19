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

module peripheral_dbg_pu_or1k_jsp_biu (
  // Debug interface signals
  input        tck_i,
  input        rst_i,
  input  [7:0] data_i,
  output [7:0] data_o,
  output [3:0] bytes_free_o,
  output [3:0] bytes_available_o,
  input        rd_strobe_i,
  input        wr_strobe_i,
  input        debug_select_i,

  // AMBA4 AXI4 Bus Interface slave signals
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

  localparam [1:0] STATE_WR_IDLE  = 2'h0;
  localparam [1:0] STATE_WR_PUSH  = 2'h1;
  localparam [1:0] STATE_WR_POP   = 2'h2;

  localparam [1:0] STATE_RD_IDLE  = 2'h0;
  localparam [1:0] STATE_RD_PUSH  = 2'h1;
  localparam [1:0] STATE_RD_POP   = 2'h2;
  localparam [1:0] STATE_RD_LATCH = 2'h3;

  // Internal normalized bus signals
  wire        bus_clk;
  wire        bus_rst;
  wire        bus_cyc;
  wire        bus_stb;
  wire        bus_we;
  wire [31:0] bus_adr;
  wire [ 3:0] bus_sel;
  wire [31:0] bus_wdata;
  wire [31:0] bus_rdata;
  wire        bus_ack;

  reg  [ 7:0] data_in;
  reg  [ 7:0] rdata;
  reg         wen_tff;
  reg         ren_tff;

  wire        bus_fifo_ack;
  wire [ 3:0] wr_bytes_free;
  wire [ 3:0] rd_bytes_avail;
  wire [ 3:0] wr_bytes_avail;
  wire        rd_bytes_avail_not_zero;
  wire        ren_sff_out;
  wire [ 7:0] rd_fifo_data_out;
  wire [ 7:0] data_to_bus;
  wire [ 7:0] data_from_bus;
  wire        wr_fifo_not_empty;
  wire        rcvr_fifo_rst;
  wire        xmit_fifo_rst;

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
  wire        bus_rd;
  wire        bus_wr;
  wire        pop;
  wire        rcz;

  reg  [ 1:0] rd_fsm_state;
  reg  [ 1:0] next_rd_fsm_state;
  reg  [ 1:0] wr_fsm_state;
  reg  [ 1:0] next_wr_fsm_state;

  wire [31:0] bus_data_lo;
  wire [31:0] bus_data_hi;
  wire        bus_reg_ack;
  wire        rd_fifo_not_full;
  reg  [ 2:0] iir_gen;
  wire        rd_fifo_becoming_empty;

  reg         reg_dlab_bit;
  reg  [ 3:0] reg_ier;
  wire [ 2:0] reg_iir;
  reg         thr_int_arm;
  wire [ 7:0] reg_lsr;
  wire        reg_dlab_bit_wren;
  wire        reg_ier_wren;
  wire        reg_iir_rden;
  wire [ 7:0] reg_lcr;
  wire        reg_fcr_wren;

  wire [ 7:0] reg_mcr;
  wire [ 7:0] reg_msr;
  wire [ 7:0] reg_scr;
  wire        fifo_access;

  // Bus-specific slave bridge
  localparam [2:0] AXI_IDLE  = 3'd0;
  localparam [2:0] AXI_WDATA = 3'd1;
  localparam [2:0] AXI_WEXEC = 3'd2;
  localparam [2:0] AXI_BRESP = 3'd3;
  localparam [2:0] AXI_REXEC = 3'd4;
  localparam [2:0] AXI_RRESP = 3'd5;

  reg [ 2:0] axi_s_state;
  reg [ 3:0] axi_id_reg;
  reg [31:0] axi_addr_reg;
  reg [31:0] axi_wdata_reg;
  reg [ 3:0] axi_wstrb_reg;
  reg [31:0] axi_rdata_reg;

  assign bus_clk = axi4_aclk_i;
  assign bus_rst = ~axi4_aresetn_i;

  always @(posedge bus_clk or posedge bus_rst) begin
    if (bus_rst) begin
      axi_s_state   <= AXI_IDLE;
      axi_id_reg    <= 4'h0;
      axi_addr_reg  <= 32'h0;
      axi_wdata_reg <= 32'h0;
      axi_wstrb_reg <= 4'h0;
      axi_rdata_reg <= 32'h0;
    end else begin
      case (axi_s_state)
        AXI_IDLE: begin
          if (axi4_awvalid_i) begin
            axi_id_reg   <= axi4_awid_i;
            axi_addr_reg <= axi4_awaddr_i;
            if (axi4_wvalid_i) begin
              axi_wdata_reg <= axi4_wdata_i;
              axi_wstrb_reg <= axi4_wstrb_i;
              axi_s_state   <= (|axi4_wstrb_i) ? AXI_WEXEC : AXI_BRESP;
            end else begin
              axi_s_state <= AXI_WDATA;
            end
          end else if (axi4_arvalid_i) begin
            axi_id_reg   <= axi4_arid_i;
            axi_addr_reg <= axi4_araddr_i;
            axi_s_state  <= AXI_REXEC;
          end
        end
        AXI_WDATA: begin
          if (axi4_wvalid_i) begin
            axi_wdata_reg <= axi4_wdata_i;
            axi_wstrb_reg <= axi4_wstrb_i;
            axi_s_state   <= (|axi4_wstrb_i) ? AXI_WEXEC : AXI_BRESP;
          end
        end
        AXI_WEXEC: begin
          if (bus_ack) begin
            axi_s_state <= AXI_BRESP;
          end
        end
        AXI_BRESP: begin
          if (axi4_bready_i) begin
            axi_s_state <= AXI_IDLE;
          end
        end
        AXI_REXEC: begin
          if (bus_ack) begin
            axi_rdata_reg <= bus_rdata;
            axi_s_state   <= AXI_RRESP;
          end
        end
        AXI_RRESP: begin
          if (axi4_rready_i) begin
            axi_s_state <= AXI_IDLE;
          end
        end
        default: axi_s_state <= AXI_IDLE;
      endcase
    end
  end

  assign bus_cyc        = (axi_s_state == AXI_WEXEC) || (axi_s_state == AXI_REXEC);
  assign bus_stb        = bus_cyc;
  assign bus_we         = (axi_s_state == AXI_WEXEC);
  assign bus_adr        = axi_addr_reg;
  assign bus_sel        = (axi_s_state == AXI_WEXEC) ? axi_wstrb_reg : 4'b1111;
  assign bus_wdata      = axi_wdata_reg;

  assign axi4_awready_o = (axi_s_state == AXI_IDLE);
  assign axi4_wready_o  = (axi_s_state == AXI_IDLE && axi4_awvalid_i) || (axi_s_state == AXI_WDATA);
  assign axi4_bid_o     = axi_id_reg;
  assign axi4_bresp_o   = 2'b00;
  assign axi4_bvalid_o  = (axi_s_state == AXI_BRESP);
  assign axi4_arready_o = (axi_s_state == AXI_IDLE) && !axi4_awvalid_i;
  assign axi4_rid_o     = axi_id_reg;
  assign axi4_rdata_o   = axi_rdata_reg;
  assign axi4_rresp_o   = 2'b00;
  assign axi4_rlast_o   = 1'b1;
  assign axi4_rvalid_o  = (axi_s_state == AXI_RRESP);


  // TCK clock domain
  assign data_o = rdata;

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      wen_tff <= 1'b0;
    end else if (wr_strobe_i) begin
      wen_tff <= ~wen_tff;
    end
  end

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      ren_tff <= 1'b0;
    end else if (rd_strobe_i) begin
      ren_tff <= ~ren_tff;
    end
  end

  always @(posedge tck_i or posedge rst_i) begin
    if (rst_i) begin
      data_in <= 8'h0;
    end else if (wr_strobe_i) begin
      data_in <= data_i;
    end
  end

  // Bus clock domain
  assign rd_bytes_avail_not_zero = !(rd_bytes_avail == 4'h0);
  assign pop                     = (ren_sff_out | ~debug_select_i) & rd_bytes_avail_not_zero;
  assign rcz                     = ~rd_bytes_avail_not_zero;
  assign bus_fifo_ack            = r_bus_ack | w_bus_ack;
  assign wr_fifo_not_empty       = !(wr_bytes_avail == 4'h0);

  always @(posedge bus_clk or posedge rst_i) begin
    if (rst_i) begin
      rdata <= 8'h0;
    end else if (rdata_en) begin
      rdata <= rd_fifo_data_out;
    end
  end

  peripheral_dbg_pu_or1k_syncflop wen_sff (
    .DEST_CLK (bus_clk),
    .D_SET    (1'b0),
    .D_RST    (wda_rst),
    .RESET    (rst_i),
    .TOGGLE_IN(wen_tff),
    .D_OUT    (wdata_avail)
  );

  peripheral_dbg_pu_or1k_syncflop ren_sff (
    .DEST_CLK (bus_clk),
    .D_SET    (1'b0),
    .D_RST    (ren_rst),
    .RESET    (rst_i),
    .TOGGLE_IN(ren_tff),
    .D_OUT    (ren_sff_out)
  );

  peripheral_dbg_pu_or1k_syncreg freespace_syncreg (
    .CLKA    (bus_clk),
    .CLKB    (tck_i),
    .RST     (rst_i),
    .DATA_IN (wr_bytes_free),
    .DATA_OUT(bytes_free_o)
  );

  peripheral_dbg_pu_or1k_syncreg bytesavail_syncreg (
    .CLKA    (bus_clk),
    .CLKB    (tck_i),
    .RST     (rst_i),
    .DATA_IN (rd_bytes_avail),
    .DATA_OUT(bytes_available_o)
  );

  peripheral_dbg_pu_or1k_bytefifo wr_fifo (
    .CLK        (bus_clk),
    .RST        (rst_i | rcvr_fifo_rst),
    .DATA_IN    (data_in),
    .DATA_OUT   (data_to_bus),
    .PUSH_POPn  (wpp),
    .EN         (w_fifo_en),
    .BYTES_AVAIL(wr_bytes_avail),
    .BYTES_FREE (wr_bytes_free)
  );

  peripheral_dbg_pu_or1k_bytefifo rd_fifo (
    .CLK        (bus_clk),
    .RST        (rst_i | xmit_fifo_rst),
    .DATA_IN    (data_from_bus),
    .DATA_OUT   (rd_fifo_data_out),
    .PUSH_POPn  (rpp),
    .EN         (r_fifo_en),
    .BYTES_AVAIL(rd_bytes_avail),
    .BYTES_FREE ()
  );

  // Read FIFO FSM
  always @(posedge bus_clk or posedge rst_i) begin
    if (rst_i) begin
      rd_fsm_state <= STATE_RD_IDLE;
    end else begin
      rd_fsm_state <= next_rd_fsm_state;
    end
  end

  always @(*) begin
    case (rd_fsm_state)
      STATE_RD_IDLE: begin
        if (bus_wr)     next_rd_fsm_state = STATE_RD_PUSH;
        else if (pop)   next_rd_fsm_state = STATE_RD_POP;
        else            next_rd_fsm_state = STATE_RD_IDLE;
      end
      STATE_RD_PUSH: begin
        if (rcz)        next_rd_fsm_state = STATE_RD_LATCH;
        else if (pop)   next_rd_fsm_state = STATE_RD_POP;
        else            next_rd_fsm_state = STATE_RD_IDLE;
      end
      STATE_RD_POP:     next_rd_fsm_state = STATE_RD_LATCH;
      STATE_RD_LATCH: begin
        if (bus_wr)     next_rd_fsm_state = STATE_RD_PUSH;
        else if (pop)   next_rd_fsm_state = STATE_RD_POP;
        else            next_rd_fsm_state = STATE_RD_IDLE;
      end
      default:          next_rd_fsm_state = STATE_RD_IDLE;
    endcase
  end

  always @(*) begin
    ren_rst   = 1'b0;
    rpp       = 1'b0;
    r_fifo_en = 1'b0;
    rdata_en  = 1'b0;
    r_bus_ack = 1'b0;
    case (rd_fsm_state)
      STATE_RD_IDLE: ;
      STATE_RD_PUSH: begin
        rpp       = 1'b1;
        r_fifo_en = 1'b1;
        r_bus_ack = 1'b1;
      end
      STATE_RD_POP: begin
        ren_rst   = 1'b1;
        r_fifo_en = 1'b1;
      end
      STATE_RD_LATCH: begin
        rdata_en = 1'b1;
      end
      default: ;
    endcase
  end

  // Write FIFO FSM
  always @(posedge bus_clk or posedge rst_i) begin
    if (rst_i) begin
      wr_fsm_state <= STATE_WR_IDLE;
    end else begin
      wr_fsm_state <= next_wr_fsm_state;
    end
  end

  always @(*) begin
    case (wr_fsm_state)
      STATE_WR_IDLE: begin
        if (bus_rd)          next_wr_fsm_state = STATE_WR_POP;
        else if (wdata_avail) next_wr_fsm_state = STATE_WR_PUSH;
        else                  next_wr_fsm_state = STATE_WR_IDLE;
      end
      STATE_WR_PUSH: begin
        if (bus_rd)          next_wr_fsm_state = STATE_WR_POP;
        else                  next_wr_fsm_state = STATE_WR_IDLE;
      end
      STATE_WR_POP: begin
        if (wdata_avail)     next_wr_fsm_state = STATE_WR_PUSH;
        else                  next_wr_fsm_state = STATE_WR_IDLE;
      end
      default:                next_wr_fsm_state = STATE_WR_IDLE;
    endcase
  end

  always @(*) begin
    wda_rst   = 1'b0;
    wpp       = 1'b0;
    w_fifo_en = 1'b0;
    w_bus_ack = 1'b0;
    case (wr_fsm_state)
      STATE_WR_IDLE: ;
      STATE_WR_PUSH: begin
        wda_rst   = 1'b1;
        wpp       = 1'b1;
        w_fifo_en = 1'b1;
      end
      STATE_WR_POP: begin
        w_bus_ack = 1'b1;
        w_fifo_en = 1'b1;
      end
      default: ;
    endcase
  end

  // 16550 UART Register interface
  assign fifo_access       = !bus_adr[2] & bus_sel[3];
  assign bus_rd            = bus_cyc & bus_stb & (~bus_we) & fifo_access & (~reg_dlab_bit);
  assign bus_wr            = bus_cyc & bus_stb & bus_we & fifo_access & (~reg_dlab_bit);
  assign bus_ack           = bus_fifo_ack | bus_reg_ack;

  assign reg_mcr           = 8'h00;
  assign reg_msr           = 8'hB0;
  assign reg_scr           = 8'h00;

  assign rd_fifo_not_full  = !(rd_bytes_avail == 4'h8);
  assign reg_lcr           = {reg_dlab_bit, 7'h03};
  assign reg_lsr           = {1'b0, rd_fifo_not_full, rd_fifo_not_full, 4'b0000, wr_fifo_not_empty};

  assign reg_dlab_bit_wren = bus_cyc & bus_stb & bus_we & bus_sel[0] & (bus_adr[2] == 1'b0);
  assign reg_ier_wren      = bus_cyc & bus_stb & bus_we & bus_sel[2] & (bus_adr[2] == 1'b0) & (~reg_dlab_bit);
  assign reg_iir_rden      = bus_cyc & bus_stb & (~bus_we) & bus_sel[1] & (bus_adr[2] == 1'b0);
  assign bus_reg_ack       = bus_cyc & bus_stb & (|bus_sel[3:0]) & (reg_dlab_bit | !fifo_access);
  assign reg_fcr_wren      = bus_cyc & bus_stb & bus_we & bus_sel[1] & (bus_adr[2] == 1'b0);

  assign rcvr_fifo_rst     = reg_fcr_wren & bus_wdata[9];
  assign xmit_fifo_rst     = reg_fcr_wren & bus_wdata[10];

  always @(posedge bus_clk) begin
    if (bus_rst) begin
      reg_dlab_bit <= 1'b0;
    end else if (reg_dlab_bit_wren) begin
      reg_dlab_bit <= bus_wdata[7];
    end
  end

  always @(posedge bus_clk) begin
    if (bus_rst) begin
      reg_ier <= 4'h0;
    end else if (reg_ier_wren) begin
      reg_ier <= bus_wdata[19:16];
    end
  end

  assign rd_fifo_becoming_empty = r_fifo_en & (~rpp) & (rd_bytes_avail == 4'h1);

  always @(posedge bus_clk) begin
    if (bus_rst) begin
      thr_int_arm <= 1'b0;
    end else if (bus_wr | rd_fifo_becoming_empty) begin
      thr_int_arm <= 1'b1;
    end else if (reg_iir_rden & (~wr_fifo_not_empty)) begin
      thr_int_arm <= 1'b0;
    end
  end

  always @(*) begin
    if (wr_fifo_not_empty) begin
      iir_gen = 3'b100;
    end else if (thr_int_arm & rd_fifo_not_full) begin
      iir_gen = 3'b010;
    end else begin
      iir_gen = 3'b001;
    end
  end

  assign reg_iir       = iir_gen;
  assign bus_data_lo   = {data_to_bus, {4'b0000, reg_ier}, {5'b00000, reg_iir}, reg_lcr};
  assign bus_data_hi   = {reg_mcr, reg_lsr, reg_msr, reg_scr};
  assign bus_rdata     = (bus_adr[2]) ? bus_data_hi : bus_data_lo;
  assign data_from_bus = bus_wdata[31:24];
  assign int_o         = (rd_fifo_not_full & thr_int_arm & reg_ier[1]) | (wr_fifo_not_empty & reg_ier[0]);
endmodule
