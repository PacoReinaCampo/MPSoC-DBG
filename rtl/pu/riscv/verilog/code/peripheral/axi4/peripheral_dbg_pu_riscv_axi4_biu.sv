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

module peripheral_dbg_pu_riscv_axi4_biu #(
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
  input ACLK,
  input ARESETn,
  output [3:0] AWID,
  output [ADDR_WIDTH-1:0] AWADDR,
  output [7:0] AWLEN,
  output [2:0] AWSIZE,
  output [1:0] AWBURST,
  output AWLOCK,
  output [3:0] AWCACHE,
  output [2:0] AWPROT,
  output [3:0] AWQOS,
  output AWVALID,
  input AWREADY,
  output [DATA_WIDTH-1:0] WDATA,
  output [DATA_WIDTH/8-1:0] WSTRB,
  output WLAST,
  output WVALID,
  input WREADY,
  input [3:0] BID,
  input [1:0] BRESP,
  input BVALID,
  output BREADY,
  output [3:0] ARID,
  output [ADDR_WIDTH-1:0] ARADDR,
  output [7:0] ARLEN,
  output [2:0] ARSIZE,
  output [1:0] ARBURST,
  output ARLOCK,
  output [3:0] ARCACHE,
  output [2:0] ARPROT,
  output [3:0] ARQOS,
  output ARVALID,
  input ARREADY,
  input [3:0] RID,
  input [DATA_WIDTH-1:0] RDATA,
  input [1:0] RRESP,
  input RLAST,
  input RVALID,
  output RREADY
);

  logic [ADDR_WIDTH  -1:0] addr_reg;
  logic [DATA_WIDTH  -1:0] wdata_reg;
  logic [DATA_WIDTH/8-1:0] strb_reg;
  logic [             3:0] size_reg;
  logic                    wr_reg;
  logic                    str_sync;
  logic                    rdy_sync;

  logic [             1:0] bus_rst_sync;
  logic                    bus_rst;
  logic                    rdy_sync_tff1;
  logic                    rdy_sync_tff2;
  logic                    rdy_sync_tff2q;
  logic                    str_sync_bff1;
  logic                    str_sync_bff2;
  logic                    str_sync_bff2q;

  logic                    start_toggle;
  logic                    xfer_ack;
  logic                    xfer_err;
  logic [DATA_WIDTH  -1:0] bus_rdata_in;
  logic [DATA_WIDTH/8-1:0] be_dec;
  logic [DATA_WIDTH  -1:0] wdata_aligned;
  logic [DATA_WIDTH  -1:0] rdata_aligned;

  // Byte-enable & write-data lane alignment (32-bit and 64-bit, LE and BE)
  generate
    if (DATA_WIDTH == 32) begin : gen_align32
      always @(*) begin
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

      always @(*) begin
        case (size_reg)
          4'h1: begin
            case (addr_reg[1:0])
              2'b00: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[ 7: 0]} : {24'h0, bus_rdata_in[31:24]};
              2'b01: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[15: 8]} : {24'h0, bus_rdata_in[23:16]};
              2'b10: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[23:16]} : {24'h0, bus_rdata_in[15: 8]};
              2'b11: rdata_aligned = (LITTLE_ENDIAN != 0) ? {24'h0, bus_rdata_in[31:24]} : {24'h0, bus_rdata_in[ 7: 0]};
            endcase
          end
          4'h2: begin
            case (addr_reg[1])
              1'b0: rdata_aligned = (LITTLE_ENDIAN != 0) ? {16'h0, bus_rdata_in[15: 0]} : {16'h0, bus_rdata_in[31:16]};
              1'b1: rdata_aligned = (LITTLE_ENDIAN != 0) ? {16'h0, bus_rdata_in[31:16]} : {16'h0, bus_rdata_in[15: 0]};
            endcase
          end
          default: rdata_aligned = bus_rdata_in;
        endcase
      end
    end else begin : gen_align64
      always @(*) begin
        case (biu_word_size)
          4'h1: begin
            wdata_aligned = {8{biu_di[DATA_WIDTH-1 -: 8]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = 8'b0000_0001 << biu_addr[2:0];
            end else begin
              be_dec = 8'b1000_0000 >> biu_addr[2:0];
            end
          end
          4'h2: begin
            wdata_aligned = {4{biu_di[DATA_WIDTH-1 -: 16]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = 8'b0000_0011 << {biu_addr[2:1], 1'b0};
            end else begin
              be_dec = 8'b1100_0000 >> {biu_addr[2:1], 1'b0};
            end
          end
          4'h4: begin
            wdata_aligned = {2{biu_di[DATA_WIDTH-1 -: 32]}};
            if (LITTLE_ENDIAN != 0) begin
              be_dec = biu_addr[2] ? 8'b1111_0000 : 8'b0000_1111;
            end else begin
              be_dec = biu_addr[2] ? 8'b0000_1111 : 8'b1111_0000;
            end
          end
          default: begin
            wdata_aligned = biu_di;
            be_dec        = {DATA_WIDTH/8{1'b1}};
          end
        endcase
      end

      always @(*) begin
        case (size_reg)
          4'h1: begin
            case (addr_reg[2:0])
              3'b000: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[ 7: 0]} : {56'h0, bus_rdata_in[63:56]};
              3'b001: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[15: 8]} : {56'h0, bus_rdata_in[55:48]};
              3'b010: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[23:16]} : {56'h0, bus_rdata_in[47:40]};
              3'b011: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[31:24]} : {56'h0, bus_rdata_in[39:32]};
              3'b100: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[39:32]} : {56'h0, bus_rdata_in[31:24]};
              3'b101: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[47:40]} : {56'h0, bus_rdata_in[23:16]};
              3'b110: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[55:48]} : {56'h0, bus_rdata_in[15: 8]};
              3'b111: rdata_aligned = (LITTLE_ENDIAN != 0) ? {56'h0, bus_rdata_in[63:56]} : {56'h0, bus_rdata_in[ 7: 0]};
            endcase
          end
          4'h2: begin
            case (addr_reg[2:1])
              2'b00: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[15: 0]} : {48'h0, bus_rdata_in[63:48]};
              2'b01: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[31:16]} : {48'h0, bus_rdata_in[47:32]};
              2'b10: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[47:32]} : {48'h0, bus_rdata_in[31:16]};
              2'b11: rdata_aligned = (LITTLE_ENDIAN != 0) ? {48'h0, bus_rdata_in[63:48]} : {48'h0, bus_rdata_in[15: 0]};
            endcase
          end
          4'h4: begin
            case (addr_reg[2])
              1'b0: rdata_aligned = (LITTLE_ENDIAN != 0) ? {32'h0, bus_rdata_in[31: 0]} : {32'h0, bus_rdata_in[63:32]};
              1'b1: rdata_aligned = (LITTLE_ENDIAN != 0) ? {32'h0, bus_rdata_in[63:32]} : {32'h0, bus_rdata_in[31: 0]};
            endcase
          end
          default: rdata_aligned = bus_rdata_in;
        endcase
      end
    end
  endgenerate

  // TCK clock domain
  always @(posedge biu_clk or posedge biu_rst) begin
    if (biu_rst) begin
      addr_reg  <= {ADDR_WIDTH{1'b0}};
      wdata_reg <= {DATA_WIDTH{1'b0}};
      strb_reg  <= {DATA_WIDTH/8{1'b0}};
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

  always @(posedge biu_clk or posedge biu_rst) begin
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

  localparam [2:0] STATE_IDLE  = 3'd0;
  localparam [2:0] STATE_WREQ  = 3'd1;
  localparam [2:0] STATE_WRESP = 3'd2;
  localparam [2:0] STATE_RREQ  = 3'd3;
  localparam [2:0] STATE_RRESP = 3'd4;

  logic [2:0] axi_state;
  logic       aw_done;
  logic       w_done;
  logic [2:0] axsize;

  assign axsize = (size_reg == 4'h1) ? 3'b000 :
                  (size_reg == 4'h2) ? 3'b001 :
                  (size_reg == 4'h4) ? 3'b010 : 3'b011;

  always @(posedge ACLK or posedge biu_rst) begin
    if (biu_rst) begin
      bus_rst_sync <= 2'b11;
    end else begin
      bus_rst_sync <= {1'b0, bus_rst_sync[1]};
    end
  end
  assign bus_rst = (~ARESETn) | bus_rst_sync[0];

  always @(posedge ACLK or posedge bus_rst) begin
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
        biu_err  <= xfer_err;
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
          if (AWVALID && AWREADY) aw_done <= 1'b1;
          if (WVALID  && WREADY)  w_done  <= 1'b1;
          if ((aw_done || (AWVALID && AWREADY)) && (w_done || (WVALID && WREADY))) begin
            axi_state <= STATE_WRESP;
          end
        end
        STATE_WRESP: begin
          if (BVALID) axi_state <= STATE_IDLE;
        end
        STATE_RREQ: begin
          if (ARREADY) axi_state <= STATE_RRESP;
        end
        STATE_RRESP: begin
          if (RVALID) axi_state <= STATE_IDLE;
        end
        default: axi_state <= STATE_IDLE;
      endcase
    end
  end

  assign start_toggle = (str_sync_bff2 != str_sync_bff2q);
  assign xfer_ack     = ((axi_state == STATE_WRESP) && BVALID) || ((axi_state == STATE_RRESP) && RVALID);
  assign xfer_err     = (axi_state == STATE_WRESP) ? (BRESP != 2'b00) : (RRESP != 2'b00);
  assign bus_rdata_in = RDATA;

  assign AWID    = 4'h0;
  assign AWADDR  = addr_reg;
  assign AWLEN   = 8'h00;
  assign AWSIZE  = axsize;
  assign AWBURST = 2'b01;
  assign AWLOCK  = 1'b0;
  assign AWCACHE = 4'b0000;
  assign AWPROT  = 3'b000;
  assign AWQOS   = 4'h0;
  assign AWVALID = (axi_state == STATE_WREQ) && !aw_done;

  assign WDATA   = wdata_reg;
  assign WSTRB   = strb_reg;
  assign WLAST   = 1'b1;
  assign WVALID  = (axi_state == STATE_WREQ) && !w_done;

  assign BREADY  = (axi_state == STATE_WRESP);

  assign ARID    = 4'h0;
  assign ARADDR  = addr_reg;
  assign ARLEN   = 8'h00;
  assign ARSIZE  = axsize;
  assign ARBURST = 2'b01;
  assign ARLOCK  = 1'b0;
  assign ARCACHE = 4'b0000;
  assign ARPROT  = 3'b000;
  assign ARQOS   = 4'h0;
  assign ARVALID = (axi_state == STATE_RREQ);

  assign RREADY  = (axi_state == STATE_RRESP);

endmodule
