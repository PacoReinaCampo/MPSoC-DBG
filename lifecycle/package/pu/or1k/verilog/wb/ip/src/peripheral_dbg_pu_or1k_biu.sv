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
//              WishBone Bus Interface                          //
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

module peripheral_dbg_pu_or1k_biu (
  // Debug interface signals
  input             tck_i,
  input             rst_i,
  input      [31:0] data_i,
  output     [31:0] data_o,
  input      [31:0] addr_i,
  input             strobe_i,
  input             rd_wrn_i,
  output reg        rdy_o,

  // OR1K SPR bus signals
  input             cpu_clk_i,
  output     [31:0] cpu_addr_o,
  input      [31:0] cpu_data_i,
  output     [31:0] cpu_data_o,
  output reg        cpu_stb_o,
  output            cpu_we_o,
  input             cpu_ack_i
);

  // State encodings for the transfer sequencer.
  localparam STATE_IDLE = 1'h0;
  localparam STATE_TRANSFER = 1'h1;

  // Latch the request address and associated transfer fields.
  reg [31:0] addr_reg;
  reg [31:0] data_in_reg;
  reg [31:0] data_out_reg;
  reg        wr_reg;
  reg        str_sync;
  reg        rdy_sync;

  // Synchronize request and completion events between clock domains.
  reg rdy_sync_tff1;
  reg rdy_sync_tff2;
  reg rdy_sync_tff2q;
  reg str_sync_wbff1;
  reg str_sync_wbff2;
  reg str_sync_wbff2q;

  // Synchronize request and completion events between clock domains.
  reg data_o_en;
  reg rdy_sync_en;

  // A change in the synchronized request launches a bus transaction.
  wire start_toggle;

  // Current state and decoded transition.
  reg cpu_fsm_state;
  reg next_fsm_state;

  // TCK clock domain
  always @(posedge tck_i or posedge rst_i) begin : p_addr_reg
    if (rst_i) begin
      addr_reg    <= 32'h0;
      data_in_reg <= 32'h0;
      wr_reg      <= 1'b0;
    end else if (strobe_i && rdy_o) begin
      addr_reg <= addr_i;
      if (!rd_wrn_i) begin
        data_in_reg <= data_i;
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

  assign cpu_data_o = data_in_reg;
  assign cpu_we_o   = wr_reg;
  assign cpu_addr_o = addr_reg;
  assign data_o     = data_out_reg;

  // CPU clock domain
  always @(posedge cpu_clk_i or posedge rst_i) begin : p_str_sync_wbff1
    if (rst_i) begin
      str_sync_wbff1  <= 1'b0;
      str_sync_wbff2  <= 1'b0;
      str_sync_wbff2q <= 1'b0;
    end else begin
      str_sync_wbff1  <= str_sync;
      str_sync_wbff2  <= str_sync_wbff1;
      str_sync_wbff2q <= str_sync_wbff2;
    end
  end

  assign start_toggle = (str_sync_wbff2 != str_sync_wbff2q);

  // Update data_out_reg on the rising edge of cpu_clk_i.
  always @(posedge cpu_clk_i or posedge rst_i) begin : p_data_out_reg
    if (rst_i) begin
      data_out_reg <= 32'h0;
    end else if (data_o_en) begin
      data_out_reg <= cpu_data_i;
    end
  end

  // Update rdy_sync on the rising edge of cpu_clk_i.
  always @(posedge cpu_clk_i or posedge rst_i) begin : p_rdy_sync
    if (rst_i) begin
      rdy_sync <= 1'b0;
    end else if (rdy_sync_en) begin
      rdy_sync <= ~rdy_sync;
    end
  end

  // Update cpu_fsm_state on the rising edge of cpu_clk_i.
  always @(posedge cpu_clk_i or posedge rst_i) begin : p_cpu_fsm_state
    if (rst_i) begin
      cpu_fsm_state <= STATE_IDLE;
    end else begin
      cpu_fsm_state <= next_fsm_state;
    end
  end

  // Compute next_fsm_state from the current inputs.
  always @(*) begin : p_next_fsm_state
    case (cpu_fsm_state)
      STATE_IDLE: begin
        if (start_toggle && !cpu_ack_i) begin
          next_fsm_state = STATE_TRANSFER;
        end else begin
          next_fsm_state = STATE_IDLE;
        end
      end
      STATE_TRANSFER: begin
        if (cpu_ack_i) begin
          next_fsm_state = STATE_IDLE;
        end else begin
          next_fsm_state = STATE_TRANSFER;
        end
      end
      default: begin
        next_fsm_state = STATE_IDLE;
      end
    endcase
  end

  // Compute rdy_sync_en, data_o_en from the current inputs.
  always @(*) begin : p_rdy_sync_en
    rdy_sync_en = 1'b0;
    data_o_en   = 1'b0;
    cpu_stb_o   = 1'b0;

    case (cpu_fsm_state)
      STATE_IDLE: begin
        if (start_toggle) begin
          cpu_stb_o = 1'b1;
          if (cpu_ack_i) begin
            rdy_sync_en = 1'b1;
          end
          if (cpu_ack_i && !wr_reg) begin
            data_o_en = 1'b1;
          end
        end
      end
      STATE_TRANSFER: begin
        cpu_stb_o = 1'b1;
        if (cpu_ack_i) begin
          data_o_en   = 1'b1;
          rdy_sync_en = 1'b1;
        end
      end
      default: begin
      end
    endcase
  end
endmodule
