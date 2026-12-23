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

// Transfer debug requests and return responses across clock domains.
module peripheral_dbg_pu_riscv_axi4_biu #(
  // Byte order and bus widths for aligning debug transfers.
  parameter LITTLE_ENDIAN = 1,
  parameter ADDR_WIDTH    = 32,
  parameter DATA_WIDTH    = 32
) (
  // Debug interface signals
  input                       biu_clk,
  input                       biu_rst,
  input      [DATA_WIDTH-1:0] biu_di,
  output reg [DATA_WIDTH-1:0] biu_do,
  input      [ADDR_WIDTH-1:0] biu_addr,
  input                       biu_strb,
  input                       biu_rw,
  output reg                  biu_rdy,
  output reg                  biu_err,
  input      [           3:0] biu_word_size,

  // AMBA4 AXI4 Bus Interface Master signals
  input                     aclk,
  input                     areset_n,
  output [             3:0] awid,
  output [  ADDR_WIDTH-1:0] awaddr,
  output [             7:0] awlen,
  output [             2:0] awsize,
  output [             1:0] awburst,
  output                    awlock,
  output [             3:0] awcache,
  output [             2:0] awprot,
  output [             3:0] awqos,
  output                    awvalid,
  input                     awready,
  output [  DATA_WIDTH-1:0] wdata,
  output [DATA_WIDTH/8-1:0] wstrb,
  output                    wlast,
  output                    wvalid,
  input                     wready,
  input  [             3:0] bid,
  input  [             1:0] bresp,
  input                     bvalid,
  output                    bready,
  output [             3:0] arid,
  output [  ADDR_WIDTH-1:0] araddr,
  output [             7:0] arlen,
  output [             2:0] arsize,
  output [             1:0] arburst,
  output                    arlock,
  output [             3:0] arcache,
  output [             2:0] arprot,
  output [             3:0] arqos,
  output                    arvalid,
  input                     arready,
  input  [             3:0] rid,
  input  [  DATA_WIDTH-1:0] rdata,
  input  [             1:0] rresp,
  input                     rlast,
  input                     rvalid,
  output                    rready
);

  // State encodings for the transfer sequencer.
  localparam [2:0] STATE_IDLE = 3'd0;
  localparam [2:0] STATE_WREQ = 3'd1;
  localparam [2:0] STATE_WRESP = 3'd2;
  localparam [2:0] STATE_RREQ = 3'd3;
  localparam [2:0] STATE_RRESP = 3'd4;

  // Latch the request address and associated transfer fields.
  logic [ADDR_WIDTH  -1:0] addr_reg;
  logic [DATA_WIDTH  -1:0] wdata_reg;
  logic [DATA_WIDTH/8-1:0] strb_reg;
  logic [             3:0] size_reg;
  logic                    wr_reg;
  logic                    str_sync;
  logic                    rdy_sync;

  // Synchronize request and completion events between clock domains.
  logic [1:0] bus_rst_sync;
  logic       bus_rst;
  logic       rdy_sync_tff1;
  logic       rdy_sync_tff2;
  logic       rdy_sync_tff2q;
  logic       str_sync_bff1;
  logic       str_sync_bff2;
  logic       str_sync_bff2q;

  // A change in the synchronized request launches a bus transaction.
  logic                    start_toggle;
  logic                    xfer_ack;
  logic                    xfer_err;
  logic [DATA_WIDTH  -1:0] bus_rdata_in;
  logic [DATA_WIDTH/8-1:0] be_dec;
  logic [DATA_WIDTH  -1:0] wdata_aligned;
  logic [DATA_WIDTH  -1:0] rdata_aligned;

  // Byte-enable & write-data lane alignment (32-bit and 64-bit, LE and BE)
  generate
    // Elaborate the align32 hardware for this configuration.
    if (DATA_WIDTH == 32) begin : gen_align32
      // Compute wdata_aligned, be_dec from the current inputs.
      always @(*) begin : p_wdata_aligned
        case (biu_word_size)
          4'h1: begin
            wdata_aligned = {4{biu_di[31:24]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = 4'b0001 << biu_addr[1:0];
            end else begin
              be_dec = 4'b1000 >> biu_addr[1:0];
            end
          end
          4'h2: begin
            wdata_aligned = {2{biu_di[31:16]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = biu_addr[1] ? 4'b1100 : 4'b0011;
            end else begin
              be_dec = biu_addr[1] ? 4'b0011 : 4'b1100;
            end
          end
          default: begin
            wdata_aligned = biu_di;
            be_dec        = 4'b1111;
          end
        endcase
      end

      // Align the addressed portion of the returned bus word.
      always @(*) begin : p_rdata_aligned
        case (size_reg)
          4'h1: begin
            case (addr_reg[1:0])
              2'b00: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[7:0]} : {24'h0, bus_rdata_in[31:24]};
              2'b01: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[15:8]} : {24'h0, bus_rdata_in[23:16]};
              2'b10: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[23:16]} : {24'h0, bus_rdata_in[15:8]};
              2'b11: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[31:24]} : {24'h0, bus_rdata_in[7:0]};
            endcase
          end
          4'h2: begin
            case (addr_reg[1])
              1'b0: rdata_aligned = (LITTLE_ENDIAN != 0) ? {16'h0, bus_rdata_in[15:0]} : {16'h0, bus_rdata_in[31:16]};
              1'b1: rdata_aligned = (LITTLE_ENDIAN != 0) ? {16'h0, bus_rdata_in[31:16]} : {16'h0, bus_rdata_in[15:0]};
            endcase
          end
          default: rdata_aligned = bus_rdata_in;
        endcase
      end
    end else begin : gen_align64  // Select the align64 hardware path.
      // Compute wdata_aligned, be_dec from the current inputs.
      always @(*) begin : p_wdata_aligned_64
        case (biu_word_size)
          4'h1: begin
            wdata_aligned = {8{biu_di[DATA_WIDTH-1-:8]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = 8'b0000_0001 << biu_addr[2:0];
            end else begin
              be_dec = 8'b1000_0000 >> biu_addr[2:0];
            end
          end
          4'h2: begin
            wdata_aligned = {4{biu_di[DATA_WIDTH-1-:16]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = 8'b0000_0011 << {biu_addr[2:1], 1'b0};
            end else begin
              be_dec = 8'b1100_0000 >> {biu_addr[2:1], 1'b0};
            end
          end
          4'h4: begin
            wdata_aligned = {2{biu_di[DATA_WIDTH-1-:32]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = biu_addr[2] ? 8'b1111_0000 : 8'b0000_1111;
            end else begin
              be_dec = biu_addr[2] ? 8'b0000_1111 : 8'b1111_0000;
            end
          end
          default: begin
            wdata_aligned = biu_di;
            be_dec        = {DATA_WIDTH / 8{1'b1}};
          end
        endcase
      end

      // Align the addressed portion of the 64-bit bus word.
      always @(*) begin : p_rdata_aligned_64
        case (size_reg)
          4'h1: begin
            case (addr_reg[2:0])
              3'b000: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[7:0]} : {56'h0, bus_rdata_in[63:56]};
              3'b001: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[15:8]} : {56'h0, bus_rdata_in[55:48]};
              3'b010:
              rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[23:16]} : {56'h0, bus_rdata_in[47:40]};
              3'b011:
              rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[31:24]} : {56'h0, bus_rdata_in[39:32]};
              3'b100:
              rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[39:32]} : {56'h0, bus_rdata_in[31:24]};
              3'b101:
              rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[47:40]} : {56'h0, bus_rdata_in[23:16]};
              3'b110: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[55:48]} : {56'h0, bus_rdata_in[15:8]};
              3'b111: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[63:56]} : {56'h0, bus_rdata_in[7:0]};
            endcase
          end
          4'h2: begin
            case (addr_reg[2:1])
              2'b00: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[15:0]} : {48'h0, bus_rdata_in[63:48]};
              2'b01: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[31:16]} : {48'h0, bus_rdata_in[47:32]};
              2'b10: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[47:32]} : {48'h0, bus_rdata_in[31:16]};
              2'b11: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[63:48]} : {48'h0, bus_rdata_in[15:0]};
            endcase
          end
          4'h4: begin
            case (addr_reg[2])
              1'b0: rdata_aligned = (LITTLE_ENDIAN != 0) ? {32'h0, bus_rdata_in[31:0]} : {32'h0, bus_rdata_in[63:32]};
              1'b1: rdata_aligned = (LITTLE_ENDIAN != 0) ? {32'h0, bus_rdata_in[63:32]} : {32'h0, bus_rdata_in[31:0]};
            endcase
          end
          default: rdata_aligned = bus_rdata_in;
        endcase
      end
    end
  endgenerate

  // TCK clock domain
  always @(posedge biu_clk or posedge biu_rst) begin : p_addr_reg
    if (biu_rst) begin
      addr_reg  <= {ADDR_WIDTH{1'b0}};
      wdata_reg <= {DATA_WIDTH{1'b0}};
      strb_reg  <= {DATA_WIDTH / 8{1'b0}};
      size_reg  <= 4'h4;
      wr_reg    <= 1'b0;
      str_sync  <= 1'b0;
    end else if (biu_strb && biu_rdy) begin
      addr_reg  <= biu_addr;
      wdata_reg <= wdata_aligned;
      strb_reg  <= be_dec;
      size_reg  <= biu_word_size;
      wr_reg    <= ~biu_rw;
      str_sync  <= ~str_sync;
    end
  end

  // Update rdy_sync_tff1, rdy_sync_tff2 on the rising edge of biu_clk.
  always @(posedge biu_clk or posedge biu_rst) begin : p_rdy_sync_tff1
    if (biu_rst) begin
      rdy_sync_tff1  <= 1'b0;
      rdy_sync_tff2  <= 1'b0;
      rdy_sync_tff2q <= 1'b0;
      biu_rdy        <= 1'b1;
    end else begin
      rdy_sync_tff1  <= rdy_sync;
      rdy_sync_tff2  <= rdy_sync_tff1;
      rdy_sync_tff2q <= rdy_sync_tff2;
      if (biu_strb && biu_rdy) begin
        biu_rdy <= 1'b0;
      end else if (rdy_sync_tff2 != rdy_sync_tff2q) begin
        biu_rdy <= 1'b1;
      end
    end
  end


  // Working values for axi_state through axsize.
  logic [2:0] axi_state;
  logic       aw_done;
  logic       w_done;
  logic [2:0] axsize;

  assign axsize = (size_reg == 4'h1) ? 3'b000 : (size_reg == 4'h2) ? 3'b001 : (size_reg == 4'h4) ? 3'b010 : 3'b011;

  // Update bus_rst_sync on the rising edge of aclk.
  always @(posedge aclk or posedge biu_rst) begin : p_bus_rst_sync
    if (biu_rst) begin
      bus_rst_sync <= 2'b11;
    end else begin
      bus_rst_sync <= {1'b0, bus_rst_sync[1]};
    end
  end
  assign bus_rst = (~areset_n) | bus_rst_sync[0];

  // Update str_sync_bff1, str_sync_bff2 on the rising edge of aclk.
  always @(posedge aclk or posedge bus_rst) begin : p_str_sync_bff1
    if (bus_rst) begin
      str_sync_bff1  <= 1'b0;
      str_sync_bff2  <= 1'b0;
      str_sync_bff2q <= 1'b0;
      aw_done        <= 1'b0;
      w_done         <= 1'b0;
      biu_err        <= 1'b0;
      biu_do         <= {DATA_WIDTH{1'b0}};
      rdy_sync       <= 1'b0;
      axi_state      <= STATE_IDLE;
    end else begin
      str_sync_bff1  <= str_sync;
      str_sync_bff2  <= str_sync_bff1;
      str_sync_bff2q <= str_sync_bff2;

      if (xfer_ack) begin
        biu_err <= xfer_err;
        if (!wr_reg) biu_do <= rdata_aligned;
        rdy_sync <= ~rdy_sync;
      end

      case (axi_state)
        STATE_IDLE: begin
          aw_done <= 1'b0;
          w_done  <= 1'b0;
          if (start_toggle) begin
            axi_state <= wr_reg ? STATE_WREQ : STATE_RREQ;
          end
        end
        STATE_WREQ: begin
          if (awvalid && awready) aw_done <= 1'b1;
          if (wvalid && wready) w_done <= 1'b1;
          if ((aw_done || (awvalid && awready)) && (w_done || (wvalid && wready))) begin
            axi_state <= STATE_WRESP;
          end
        end
        STATE_WRESP: begin
          if (bvalid) axi_state <= STATE_IDLE;
        end
        STATE_RREQ: begin
          if (arready) axi_state <= STATE_RRESP;
        end
        STATE_RRESP: begin
          if (rvalid) axi_state <= STATE_IDLE;
        end
        default: axi_state <= STATE_IDLE;
      endcase
    end
  end

  assign start_toggle = (str_sync_bff2 != str_sync_bff2q);
  assign xfer_ack     = ((axi_state == STATE_WRESP) && bvalid) || ((axi_state == STATE_RRESP) && rvalid);
  assign xfer_err     = (axi_state == STATE_WRESP) ? (bresp != 2'b00) : (rresp != 2'b00);
  assign bus_rdata_in = rdata;

  assign awid    = 4'h0;
  assign awaddr  = addr_reg;
  assign awlen   = 8'h00;
  assign awsize  = axsize;
  assign awburst = 2'b01;
  assign awlock  = 1'b0;
  assign awcache = 4'b0000;
  assign awprot  = 3'b000;
  assign awqos   = 4'h0;
  assign awvalid = (axi_state == STATE_WREQ) && !aw_done;

  assign wdata  = wdata_reg;
  assign wstrb  = strb_reg;
  assign wlast  = 1'b1;
  assign wvalid = (axi_state == STATE_WREQ) && !w_done;

  assign bready = (axi_state == STATE_WRESP);

  assign arid    = 4'h0;
  assign araddr  = addr_reg;
  assign arlen   = 8'h00;
  assign arsize  = axsize;
  assign arburst = 2'b01;
  assign arlock  = 1'b0;
  assign arcache = 4'b0000;
  assign arprot  = 3'b000;
  assign arqos   = 4'h0;
  assign arvalid = (axi_state == STATE_RREQ);

  assign rready = (axi_state == STATE_RRESP);

endmodule
