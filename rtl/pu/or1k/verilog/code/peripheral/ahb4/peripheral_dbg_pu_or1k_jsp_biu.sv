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

  // AMBA4 AHB-Lite Bus Interface slave signals
  input         ahb4_clk_i,
  input         ahb4_rstn_i,
  input         ahb4_hsel_i,
  input  [31:0] ahb4_haddr_i,
  input  [31:0] ahb4_hwdata_i,
  output [31:0] ahb4_hrdata_o,
  input         ahb4_hwrite_i,
  input  [ 2:0] ahb4_hsize_i,
  input  [ 2:0] ahb4_hburst_i,
  input  [ 3:0] ahb4_hprot_i,
  input  [ 1:0] ahb4_htrans_i,
  input         ahb4_hmastlock_i,
  input         ahb4_hready_i,
  output        ahb4_hready_o,
  output        ahb4_hresp_o,
  output        int_o
);

  // State encodings for the transfer sequencer.
  localparam [1:0] STATE_WR_IDLE = 2'h0;
  localparam [1:0] STATE_WR_PUSH = 2'h1;
  localparam [1:0] STATE_WR_POP = 2'h2;

  // State encodings for the transfer sequencer.
  localparam [1:0] STATE_RD_IDLE = 2'h0;
  localparam [1:0] STATE_RD_PUSH = 2'h1;
  localparam [1:0] STATE_RD_POP = 2'h2;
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

  // Buffer input data and transfer strobes.
  reg [7:0] data_in;
  reg [7:0] rdata;
  reg       wen_tff;
  reg       ren_tff;

  // A high push control writes a byte. A low level removes the oldest byte when enabled.
  wire       bus_fifo_ack;
  wire [3:0] wr_bytes_free;
  wire [3:0] rd_bytes_avail;
  wire [3:0] wr_bytes_avail;
  wire       rd_bytes_avail_not_zero;
  wire       ren_sff_out;
  wire [7:0] rd_fifo_data_out;
  wire [7:0] data_to_bus;
  wire [7:0] data_from_bus;
  wire       wr_fifo_not_empty;
  wire       rcvr_fifo_rst;
  wire       xmit_fifo_rst;

  // Control serial FIFO transfers and issue bus acknowledgments.
  reg wda_rst;
  reg wpp;
  reg w_fifo_en;
  reg ren_rst;
  reg rdata_en;
  reg rpp;
  reg r_fifo_en;
  reg r_bus_ack;
  reg w_bus_ack;

  // Track queued write data and the remaining receive count.
  wire wdata_avail;
  wire bus_rd;
  wire bus_wr;
  wire pop;
  wire rcz;

  // Current state and decoded transition.
  reg [1:0] rd_fsm_state;
  reg [1:0] next_rd_fsm_state;
  reg [1:0] wr_fsm_state;
  reg [1:0] next_wr_fsm_state;

  // Low bus byte and FIFO occupancy indicators.
  wire [31:0] bus_data_lo;
  wire [31:0] bus_data_hi;
  wire        bus_reg_ack;
  wire        rd_fifo_not_full;
  // Encoded UART interrupt source.
  reg  [ 2:0] iir_gen;
  // Detect consumption of the final byte in the receive FIFO.
  wire        rd_fifo_becoming_empty;

  // Select the UART divisor latch or the overlapping data registers.
  reg        reg_dlab_bit;
  reg  [3:0] reg_ier;
  // Identify the pending UART interrupt.
  wire [2:0] reg_iir;
  // Arm the transmit holding register interrupt.
  reg        thr_int_arm;
  // UART line status and FIFO control signals.
  wire [7:0] reg_lsr;
  wire       reg_dlab_bit_wren;
  wire       reg_ier_wren;
  wire       reg_iir_rden;
  wire [7:0] reg_lcr;
  wire       reg_fcr_wren;

  // UART modem control and register selection.
  wire [7:0] reg_mcr;
  wire [7:0] reg_msr;
  wire [7:0] reg_scr;
  wire       fifo_access;

  // Bus-specific slave bridge
  reg        ahb_active;
  reg        ahb_write;
  reg [31:0] ahb_addr;
  reg [ 3:0] ahb_sel;

  // Working values for ahb_be_next.
  reg [3:0] ahb_be_next;
  // Decode the byte enables for the next AHB transfer.
  always @(*) begin : p_ahb_be_next
    case (ahb4_hsize_i)
      3'b000: begin
        case (ahb4_haddr_i[1:0])
          2'b00:   ahb_be_next = 4'b1000;
          2'b01:   ahb_be_next = 4'b0100;
          2'b10:   ahb_be_next = 4'b0010;
          default: ahb_be_next = 4'b0001;
        endcase
      end
      3'b001:  ahb_be_next = ahb4_haddr_i[1] ? 4'b0011 : 4'b1100;
      default: ahb_be_next = 4'b1111;
    endcase
  end

  assign bus_clk = ahb4_clk_i;
  assign bus_rst = ~ahb4_rstn_i;

  // Update ahb_active, ahb_write on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_ahb_active
    if (bus_rst) begin
      ahb_active <= 1'b0;
      ahb_write  <= 1'b0;
      ahb_addr   <= 32'h0;
      ahb_sel    <= 4'h0;
    end else if (ahb4_hready_i && ahb4_hready_o) begin
      if (ahb4_hsel_i && ahb4_htrans_i[1]) begin
        ahb_active <= 1'b1;
        ahb_write  <= ahb4_hwrite_i;
        ahb_addr   <= ahb4_haddr_i;
        ahb_sel    <= ahb_be_next;
      end else begin
        ahb_active <= 1'b0;
      end
    end
  end

  assign bus_cyc       = ahb_active;
  assign bus_stb       = ahb_active;
  assign bus_we        = ahb_write;
  assign bus_adr       = ahb_addr;
  assign bus_sel       = ahb_sel;
  assign bus_wdata     = ahb4_hwdata_i;
  assign ahb4_hrdata_o = bus_rdata;
  assign ahb4_hready_o = ahb_active ? bus_ack : 1'b1;
  assign ahb4_hresp_o  = 1'b0;


  // TCK clock domain
  assign data_o = rdata;

  // Update wen_tff on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_wen_tff
    if (rst_i) begin
      wen_tff <= 1'b0;
    end else if (wr_strobe_i) begin
      wen_tff <= ~wen_tff;
    end
  end

  // Update ren_tff on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_ren_tff
    if (rst_i) begin
      ren_tff <= 1'b0;
    end else if (rd_strobe_i) begin
      ren_tff <= ~ren_tff;
    end
  end

  // Update data_in on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_data_in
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

  // Update rdata on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge rst_i) begin : p_rdata
    if (rst_i) begin
      rdata <= 8'h0;
    end else if (rdata_en) begin
      rdata <= rd_fifo_data_out;
    end
  end

  // Connect the write-enable synchronizer interface.
  peripheral_dbg_pu_or1k_syncflop u_wen_sff (
    .dest_clk (bus_clk),
    .d_set    (1'b0),
    .d_rst    (wda_rst),
    .reset    (rst_i),
    .toggle_in(wen_tff),
    .d_out    (wdata_avail)
  );

  // Connect the read-enable synchronizer interface.
  peripheral_dbg_pu_or1k_syncflop u_ren_sff (
    .dest_clk (bus_clk),
    .d_set    (1'b0),
    .d_rst    (ren_rst),
    .reset    (rst_i),
    .toggle_in(ren_tff),
    .d_out    (ren_sff_out)
  );

  // Connect the free-space counter synchronizer interface.
  peripheral_dbg_pu_or1k_syncreg u_freespace_syncreg (
    .clk_a   (bus_clk),
    .clk_b   (tck_i),
    .rst     (rst_i),
    .data_in (wr_bytes_free),
    .data_out(bytes_free_o)
  );

  // Connect the byte-count synchronizer interface.
  peripheral_dbg_pu_or1k_syncreg u_bytesavail_syncreg (
    .clk_a   (bus_clk),
    .clk_b   (tck_i),
    .rst     (rst_i),
    .data_in (rd_bytes_avail),
    .data_out(bytes_available_o)
  );

  // Connect the write FIFO interface.
  peripheral_dbg_pu_or1k_bytefifo u_wr_fifo (
    .clk        (bus_clk),
    .rst        (rst_i | rcvr_fifo_rst),
    .data_in    (data_in),
    .data_out   (data_to_bus),
    .push_pop_n (wpp),
    .en         (w_fifo_en),
    .bytes_avail(wr_bytes_avail),
    .bytes_free (wr_bytes_free)
  );

  // Connect the read FIFO interface.
  peripheral_dbg_pu_or1k_bytefifo u_rd_fifo (
    .clk        (bus_clk),
    .rst        (rst_i | xmit_fifo_rst),
    .data_in    (data_from_bus),
    .data_out   (rd_fifo_data_out),
    .push_pop_n (rpp),
    .en         (r_fifo_en),
    .bytes_avail(rd_bytes_avail),
    .bytes_free ()
  );

  // Read FIFO FSM
  always @(posedge bus_clk or posedge rst_i) begin : p_rd_fsm_state
    if (rst_i) begin
      rd_fsm_state <= STATE_RD_IDLE;
    end else begin
      rd_fsm_state <= next_rd_fsm_state;
    end
  end

  // Compute STATE_RD_POP from the current inputs.
  always @(*) begin : p_next_rd_fsm_state
    case (rd_fsm_state)
      STATE_RD_IDLE: begin
        if (bus_wr) next_rd_fsm_state = STATE_RD_PUSH;
        else if (pop) next_rd_fsm_state = STATE_RD_POP;
        else next_rd_fsm_state = STATE_RD_IDLE;
      end
      STATE_RD_PUSH: begin
        if (rcz) next_rd_fsm_state = STATE_RD_LATCH;
        else if (pop) next_rd_fsm_state = STATE_RD_POP;
        else next_rd_fsm_state = STATE_RD_IDLE;
      end
      STATE_RD_POP: next_rd_fsm_state = STATE_RD_LATCH;
      STATE_RD_LATCH: begin
        if (bus_wr) next_rd_fsm_state = STATE_RD_PUSH;
        else if (pop) next_rd_fsm_state = STATE_RD_POP;
        else next_rd_fsm_state = STATE_RD_IDLE;
      end
      default:      next_rd_fsm_state = STATE_RD_IDLE;
    endcase
  end

  // Compute ren_rst, rpp from the current inputs.
  always @(*) begin : p_ren_rst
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
      default:       ;
    endcase
  end

  // Write FIFO FSM
  always @(posedge bus_clk or posedge rst_i) begin : p_wr_fsm_state
    if (rst_i) begin
      wr_fsm_state <= STATE_WR_IDLE;
    end else begin
      wr_fsm_state <= next_wr_fsm_state;
    end
  end

  // Evaluate the next wr FSM state logic.
  always @(*) begin : p_next_wr_fsm_state
    case (wr_fsm_state)
      STATE_WR_IDLE: begin
        if (bus_rd) next_wr_fsm_state = STATE_WR_POP;
        else if (wdata_avail) next_wr_fsm_state = STATE_WR_PUSH;
        else next_wr_fsm_state = STATE_WR_IDLE;
      end
      STATE_WR_PUSH: begin
        if (bus_rd) next_wr_fsm_state = STATE_WR_POP;
        else next_wr_fsm_state = STATE_WR_IDLE;
      end
      STATE_WR_POP: begin
        if (wdata_avail) next_wr_fsm_state = STATE_WR_PUSH;
        else next_wr_fsm_state = STATE_WR_IDLE;
      end
      default: next_wr_fsm_state = STATE_WR_IDLE;
    endcase
  end

  // Compute wda_rst, wpp from the current inputs.
  always @(*) begin : p_wda_rst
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
      default:       ;
    endcase
  end

  // 16550 UART Register interface
  assign fifo_access = !bus_adr[2] & bus_sel[3];
  assign bus_rd      = bus_cyc & bus_stb & (~bus_we) & fifo_access & (~reg_dlab_bit);
  assign bus_wr      = bus_cyc & bus_stb & bus_we & fifo_access & (~reg_dlab_bit);
  assign bus_ack     = bus_fifo_ack | bus_reg_ack;

  assign reg_mcr = 8'h00;
  assign reg_msr = 8'hB0;
  assign reg_scr = 8'h00;

  assign rd_fifo_not_full = !(rd_bytes_avail == 4'h8);
  assign reg_lcr          = {reg_dlab_bit, 7'h03};
  assign reg_lsr          = {1'b0, rd_fifo_not_full, rd_fifo_not_full, 4'b0000, wr_fifo_not_empty};

  assign reg_dlab_bit_wren = bus_cyc & bus_stb & bus_we & bus_sel[0] & (bus_adr[2] == 1'b0);
  assign reg_ier_wren      = bus_cyc & bus_stb & bus_we & bus_sel[2] & (bus_adr[2] == 1'b0) & (~reg_dlab_bit);
  assign reg_iir_rden      = bus_cyc & bus_stb & (~bus_we) & bus_sel[1] & (bus_adr[2] == 1'b0);
  assign bus_reg_ack       = bus_cyc & bus_stb & (|bus_sel[3:0]) & (reg_dlab_bit | !fifo_access);
  assign reg_fcr_wren      = bus_cyc & bus_stb & bus_we & bus_sel[1] & (bus_adr[2] == 1'b0);

  assign rcvr_fifo_rst = reg_fcr_wren & bus_wdata[9];
  assign xmit_fifo_rst = reg_fcr_wren & bus_wdata[10];

  // Update reg_dlab_bit on the rising edge of bus_clk.
  always @(posedge bus_clk) begin : p_reg_dlab_bit
    if (bus_rst) begin
      reg_dlab_bit <= 1'b0;
    end else if (reg_dlab_bit_wren) begin
      reg_dlab_bit <= bus_wdata[7];
    end
  end

  // Update reg_ier on the rising edge of bus_clk.
  always @(posedge bus_clk) begin : p_reg_ier
    if (bus_rst) begin
      reg_ier <= 4'h0;
    end else if (reg_ier_wren) begin
      reg_ier <= bus_wdata[19:16];
    end
  end

  assign rd_fifo_becoming_empty = r_fifo_en & (~rpp) & (rd_bytes_avail == 4'h1);

  // Update thr_int_arm on the rising edge of bus_clk.
  always @(posedge bus_clk) begin : p_thr_int_arm
    if (bus_rst) begin
      thr_int_arm <= 1'b0;
    end else if (bus_wr | rd_fifo_becoming_empty) begin
      thr_int_arm <= 1'b1;
    end else if (reg_iir_rden & (~wr_fifo_not_empty)) begin
      thr_int_arm <= 1'b0;
    end
  end

  // Compute iir_gen from the current inputs.
  always @(*) begin : p_iir_gen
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
