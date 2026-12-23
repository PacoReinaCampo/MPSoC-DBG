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

// Connect the bus to the JTAG serial port.
module peripheral_dbg_pu_riscv_jsp_axi4_biu (
  // Debug interface signals
  input        tck_i,
  input        rst_i,
  input  [7:0] data_i,
  output [7:0] data_o,
  output [3:0] bytes_available_o,
  output [3:0] bytes_free_o,
  input        rd_strobe_i,
  input        wr_strobe_i,

  // AMBA4 AXI4 Bus Interface JSP slave signals
  input        aclk,
  input        areset_n,
  input  [3:0] awid,
  input  [2:0] awaddr,
  input        awvalid,
  output       awready,
  input  [7:0] wdata,
  input  [0:0] wstrb,
  input        wlast,
  input        wvalid,
  output       wready,
  output [3:0] bid,
  output [1:0] bresp,
  output       bvalid,
  input        bready,
  input  [3:0] arid,
  input  [2:0] araddr,
  input        arvalid,
  output       arready,
  output [3:0] rid,
  output [7:0] rdata,
  output [1:0] rresp,
  output       rlast,
  output       rvalid,
  input        rready,
  output       int_o
);

  // State encodings for the transfer sequencer.
  localparam [1:0] STATE_RD_IDLE = 2'b11;
  localparam [1:0] STATE_RD_PUSH = 2'b10;
  localparam [1:0] STATE_RD_POP = 2'b01;
  localparam [1:0] STATE_RD_LATCH = 2'b00;

  // State encodings for the transfer sequencer.
  localparam [1:0] STATE_WR_IDLE = 2'b10;
  localparam [1:0] STATE_WR_PUSH = 2'b01;
  localparam [1:0] STATE_WR_POP = 2'b00;

  // Bus slave bridge
  localparam [2:0] STATE_AXI_IDLE = 3'd0;
  localparam [2:0] STATE_AXI_WDATA = 3'd1;
  localparam [2:0] STATE_AXI_WEXEC = 3'd2;
  localparam [2:0] STATE_AXI_BRESP = 3'd3;
  localparam [2:0] STATE_AXI_REXEC = 3'd4;
  localparam [2:0] STATE_AXI_RRESP = 3'd5;

  // Clock and reset connections for the transfer logic.
  logic       bus_clk;
  logic       bus_rst;
  logic       bus_req;
  logic       bus_access;
  logic       bus_we;
  logic [2:0] bus_addr;
  logic [7:0] bus_wdata;
  logic [7:0] bus_rdata;

  // Buffer input data and transfer strobes.
  reg [7:0] data_in;
  reg [7:0] jtag_rdata;
  reg       wen_tff;
  reg       ren_tff;

  // A high push control writes a byte. A low level removes the oldest byte when enabled.
  wire       fifo_ack;
  wire [3:0] wr_bytes_free;
  wire [3:0] rd_bytes_avail;
  wire [3:0] wr_bytes_avail;
  wire       rd_bytes_avail_not_zero;
  wire       ren_sff_out;
  wire [7:0] rd_fifo_data_out;
  wire [7:0] data_to_extbus;
  wire [7:0] data_from_extbus;
  wire       wr_fifo_not_empty;
  wire       rx_fifo_rst;
  wire       tx_fifo_rst;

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
  wire fifo_rd;
  wire fifo_wr;
  wire pop;
  wire rcz;

  // Current state and decoded transition.
  logic [1:0] rd_fsm_state;
  logic [1:0] next_rd_fsm_state;
  logic [1:0] wr_fsm_state;
  logic [1:0] next_wr_fsm_state;

  // UART control, status and scratch registers.
  logic [3:0] ier;
  logic [7:0] iir;
  logic [7:0] lcr;
  logic [4:0] mcr;
  logic [7:0] lsr;
  logic [7:0] msr;
  logic [7:0] scr;

  // Acknowledge the register request.
  reg  reg_ack;
  // Indicate available room and pending empty status in the receive FIFO.
  wire rd_fifo_not_full;
  wire rd_fifo_becoming_empty;
  // Arm the transmit holding register interrupt.
  reg  thr_int_arm;
  // Identify a read of the interrupt identification register.
  wire iir_read;


  // Latch the request address and associated transfer fields.
  logic [2:0] axi_s_state;
  logic [3:0] axi_id_reg;
  logic [2:0] axi_addr_reg;
  logic [7:0] axi_wdata_reg;
  logic [7:0] axi_rdata_reg;

  assign bus_clk = aclk;
  assign bus_rst = ~areset_n;

  // Update axi_s_state, axi_id_reg on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_axi_s_state
    if (bus_rst) begin
      axi_s_state   <= STATE_AXI_IDLE;
      axi_id_reg    <= 4'h0;
      axi_addr_reg  <= 3'h0;
      axi_wdata_reg <= 8'h0;
      axi_rdata_reg <= 8'h0;
    end else begin
      case (axi_s_state)
        STATE_AXI_IDLE: begin
          if (awvalid) begin
            axi_id_reg   <= awid;
            axi_addr_reg <= awaddr;
            if (wvalid) begin
              axi_wdata_reg <= wdata;
              axi_s_state   <= (|wstrb) ? STATE_AXI_WEXEC : STATE_AXI_BRESP;
            end else begin
              axi_s_state <= STATE_AXI_WDATA;
            end
          end else if (arvalid) begin
            axi_id_reg   <= arid;
            axi_addr_reg <= araddr;
            axi_s_state  <= STATE_AXI_REXEC;
          end
        end
        STATE_AXI_WDATA: begin
          if (wvalid) begin
            axi_wdata_reg <= wdata;
            axi_s_state   <= (|wstrb) ? STATE_AXI_WEXEC : STATE_AXI_BRESP;
          end
        end
        STATE_AXI_WEXEC: begin
          if (fifo_ack || reg_ack) axi_s_state <= STATE_AXI_BRESP;
        end
        STATE_AXI_BRESP: begin
          if (bready) axi_s_state <= STATE_AXI_IDLE;
        end
        STATE_AXI_REXEC: begin
          if (fifo_ack || reg_ack) begin
            axi_rdata_reg <= bus_rdata;
            axi_s_state   <= STATE_AXI_RRESP;
          end
        end
        STATE_AXI_RRESP: begin
          if (rready) axi_s_state <= STATE_AXI_IDLE;
        end
        default: axi_s_state <= STATE_AXI_IDLE;
      endcase
    end
  end

  assign bus_req    = (axi_s_state == STATE_AXI_WEXEC) || (axi_s_state == STATE_AXI_REXEC);
  assign bus_access = bus_req;
  assign bus_we     = (axi_s_state == STATE_AXI_WEXEC);
  assign bus_addr   = axi_addr_reg;
  assign bus_wdata  = axi_wdata_reg;

  assign awready = (axi_s_state == STATE_AXI_IDLE);
  assign wready  = ((axi_s_state == STATE_AXI_IDLE) && awvalid) || (axi_s_state == STATE_AXI_WDATA);
  assign bid     = axi_id_reg;
  assign bresp   = 2'b00;
  assign bvalid  = (axi_s_state == STATE_AXI_BRESP);
  assign arready = (axi_s_state == STATE_AXI_IDLE) && !awvalid;
  assign rid     = axi_id_reg;
  assign rdata   = axi_rdata_reg;
  assign rresp   = 2'b00;
  assign rlast   = 1'b1;
  assign rvalid  = (axi_s_state == STATE_AXI_RRESP);


  // TCK clock domain
  assign data_o = jtag_rdata;

  // Update wen_tff, ren_tff on the rising edge of tck_i.
  always @(posedge tck_i or posedge rst_i) begin : p_wen_tff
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

  // Update jtag_rdata on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_jtag_rdata
    if (bus_rst) begin
      jtag_rdata <= 8'h0;
    end else if (rdata_en) begin
      jtag_rdata <= rd_fifo_data_out;
    end
  end

  // Connect the write-enable synchronizer interface.
  peripheral_dbg_pu_riscv_syncflop u_wen_sff (
    .reset    (rst_i),
    .dest_clk (bus_clk),
    .d_set    (1'b0),
    .d_rst    (wda_rst),
    .toggle_in(wen_tff),
    .d_out    (wdata_avail)
  );

  // Connect the read-enable synchronizer interface.
  peripheral_dbg_pu_riscv_syncflop u_ren_sff (
    .reset    (rst_i),
    .dest_clk (bus_clk),
    .d_set    (1'b0),
    .d_rst    (ren_rst),
    .toggle_in(ren_tff),
    .d_out    (ren_sff_out)
  );

  // Connect the free-space counter synchronizer interface.
  peripheral_dbg_pu_riscv_syncreg u_freespace_syncreg (
    .rst     (rst_i),
    .clk_a   (bus_clk),
    .clk_b   (tck_i),
    .data_in (wr_bytes_free),
    .data_out(bytes_free_o)
  );

  // Connect the byte-count synchronizer interface.
  peripheral_dbg_pu_riscv_syncreg u_bytesavail_syncreg (
    .rst     (rst_i),
    .clk_a   (bus_clk),
    .clk_b   (tck_i),
    .data_in (rd_bytes_avail),
    .data_out(bytes_available_o)
  );

  // Connect the write FIFO interface.
  peripheral_dbg_pu_riscv_bytefifo u_wr_fifo (
    .rst        (rst_i | rx_fifo_rst),
    .clk        (bus_clk),
    .data_in    (data_in),
    .data_out   (data_to_extbus),
    .push_pop_n (wpp),
    .en         (w_fifo_en),
    .bytes_avail(wr_bytes_avail),
    .bytes_free (wr_bytes_free)
  );

  // Connect the read FIFO interface.
  peripheral_dbg_pu_riscv_bytefifo u_rd_fifo (
    .rst        (rst_i | tx_fifo_rst),
    .clk        (bus_clk),
    .data_in    (data_from_extbus),
    .data_out   (rd_fifo_data_out),
    .push_pop_n (rpp),
    .en         (r_fifo_en),
    .bytes_avail(rd_bytes_avail),
    .bytes_free ()
  );

  // Update rd FSM state on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_rd_fsm_state
    if (bus_rst) rd_fsm_state <= STATE_RD_IDLE;
    else rd_fsm_state <= next_rd_fsm_state;
  end

  // Compute STATE_RD_IDLE, STATE_RD_PUSH from the current inputs.
  always @(*) begin : p_next_rd_fsm_state
    case (rd_fsm_state)
      STATE_RD_IDLE:  next_rd_fsm_state = fifo_wr ? STATE_RD_PUSH : (pop ? STATE_RD_POP : STATE_RD_IDLE);
      STATE_RD_PUSH:  next_rd_fsm_state = rcz ? STATE_RD_LATCH : (pop ? STATE_RD_POP : STATE_RD_IDLE);
      STATE_RD_POP:   next_rd_fsm_state = STATE_RD_LATCH;
      STATE_RD_LATCH: next_rd_fsm_state = fifo_wr ? STATE_RD_PUSH : (pop ? STATE_RD_POP : STATE_RD_IDLE);
      default:        next_rd_fsm_state = STATE_RD_IDLE;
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
      STATE_RD_PUSH: begin
        rpp       = 1'b1;
        r_fifo_en = 1'b1;
        r_bus_ack = 1'b1;
      end
      STATE_RD_POP: begin
        ren_rst   = 1'b1;
        r_fifo_en = 1'b1;
      end
      STATE_RD_LATCH: rdata_en = 1'b1;
      default:        ;
    endcase
  end

  // Update wr FSM state on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_wr_fsm_state
    if (bus_rst) wr_fsm_state <= STATE_WR_IDLE;
    else wr_fsm_state <= next_wr_fsm_state;
  end

  // Compute STATE_WR_IDLE, STATE_WR_PUSH from the current inputs.
  always @(*) begin : p_next_wr_fsm_state
    case (wr_fsm_state)
      STATE_WR_IDLE: next_wr_fsm_state = fifo_rd ? STATE_WR_POP : (wdata_avail ? STATE_WR_PUSH : STATE_WR_IDLE);
      STATE_WR_PUSH: next_wr_fsm_state = fifo_rd ? STATE_WR_POP : STATE_WR_IDLE;
      STATE_WR_POP:  next_wr_fsm_state = wdata_avail ? STATE_WR_PUSH : STATE_WR_IDLE;
      default:       next_wr_fsm_state = STATE_WR_IDLE;
    endcase
  end

  // Compute wda_rst, wpp from the current inputs.
  always @(*) begin : p_wda_rst
    wda_rst   = 1'b0;
    wpp       = 1'b0;
    w_fifo_en = 1'b0;
    w_bus_ack = 1'b0;
    case (wr_fsm_state)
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

  assign mcr              = 5'h0;
  assign msr              = 8'h0b;
  assign rd_fifo_not_full = !(rd_bytes_avail == 4'h8);
  assign lsr              = {1'b0, rd_fifo_not_full, rd_fifo_not_full, 4'h0, wr_fifo_not_empty};

  // Update ier, lcr on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_ier
    if (bus_rst) begin
      ier <= 4'h0;
      lcr <= 8'h0;
      scr <= 8'h0;
    end else if (bus_access & bus_we) begin
      case (bus_addr)
        3'b001:  if (!lcr[7]) ier <= bus_wdata[3:0];
        3'b011:  lcr <= bus_wdata;
        3'b111:  scr <= bus_wdata;
        default: ;
      endcase
    end
  end

  assign fifo_rd = bus_req & ~bus_we & (bus_addr == 3'b000) & ~lcr[7];
  assign fifo_wr = bus_req & bus_we & (bus_addr == 3'b000) & ~lcr[7];

  // Update reg ack on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_reg_ack
    if (bus_rst) reg_ack <= 1'b0;
    else reg_ack <= bus_req & (lcr[7] | (bus_addr != 3'b000));
  end

  assign rx_fifo_rst            = bus_access & bus_we & (bus_addr == 3'b010) & bus_wdata[1];
  assign tx_fifo_rst            = bus_access & bus_we & (bus_addr == 3'b010) & bus_wdata[2];
  assign rd_fifo_becoming_empty = r_fifo_en & (~rpp) & (rd_bytes_avail == 4'h1);
  assign iir_read               = bus_access & ~bus_we & (bus_addr == 3'b010);

  // Update thr_int_arm on the rising edge of bus_clk.
  always @(posedge bus_clk or posedge bus_rst) begin : p_thr_int_arm
    if (bus_rst) begin
      thr_int_arm <= 1'b0;
    end else if (fifo_wr || rd_fifo_becoming_empty) begin
      thr_int_arm <= 1'b1;
    end else if (iir_read && !wr_fifo_not_empty) begin
      thr_int_arm <= 1'b0;
    end
  end

  // Evaluate the iir logic.
  always @(*) begin : p_iir
    if (wr_fifo_not_empty) iir = 8'b0000_0100;
    else if (thr_int_arm && rd_fifo_not_full) iir = 8'b0000_0010;
    else iir = 8'b0000_0001;
  end

  // Select the UART register addressed by the bus.
  always @(*) begin : p_bus_rdata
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
