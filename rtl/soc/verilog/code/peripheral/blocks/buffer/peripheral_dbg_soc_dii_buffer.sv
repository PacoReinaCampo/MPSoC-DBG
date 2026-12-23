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
//              Debug on Chip Interface                                       //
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
//   Wei Song <ws327@cam.ac.uk>
//   Stefan Wallentowitz <stefan@wallentowitz.de>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

import peripheral_dbg_soc_dii_channel_pkg::dii_flit_t;
import peripheral_dbg_soc_dii_channel_pkg::dii_flit_assemble;

// Buffer debug interconnect flits under backpressure.
module peripheral_dbg_soc_dii_buffer #(
  parameter BUF_SIZE   = 4,  // length of the buffer
  parameter FULLPACKET = 0
) (
  // Clock and reset connections for the transfer logic.
  input clk,
  input rst,

  // Interface connections for packet_size.
  output logic [$clog2(BUF_SIZE):0] packet_size,

  // Interface connections for flit_in through flit_out.
  input  dii_flit_t flit_in,
  output dii_flit_t flit_out,

  // Interface connections for flit_in_ready through flit_out_ready.
  output flit_in_ready,
  input  flit_out_ready
);

  // the width of the index
  localparam ID_W = $clog2(BUF_SIZE);

  // internal shift register
  dii_flit_t [BUF_SIZE-1:0] data;

  // read pointer
  reg [ID_W:0] rp;

  // local output valid
  logic reg_out_valid;

  // Detect accepted flits on both buffer interfaces.
  logic flit_in_fire;
  logic flit_out_fire;

  assign flit_in_ready = (rp != BUF_SIZE - 1) || !reg_out_valid;
  assign flit_in_fire  = flit_in.valid && flit_in_ready;
  assign flit_out_fire = flit_out.valid && flit_out_ready;

  // Update reg_out_valid on the rising edge of clk.
  always_ff @(posedge clk) begin : p_reg_out_valid
    if (rst) begin
      reg_out_valid <= 0;
    end else if (flit_in.valid) begin
      reg_out_valid <= 1;
    end else if (flit_out_fire && rp == 0) begin
      reg_out_valid <= 0;
    end
  end

  // Update rp on the rising edge of clk.
  always_ff @(posedge clk) begin : p_rp
    if (rst) begin
      rp <= 0;
    end else if (flit_in_fire && !flit_out_fire && reg_out_valid) begin
      rp <= rp + 1;
    end else if (flit_out_fire && !flit_in_fire && rp != 0) begin
      rp <= rp - 1;
    end
  end

  // Update data on the rising edge of clk.
  always @(posedge clk) begin : p_data
    if (flit_in_fire) begin
      data <= {data[BUF_SIZE-2:0], flit_in};
    end
  end

  generate  // SRL does not allow parallel read
    if (FULLPACKET != 0) begin : gen_full_packet
      // Retain packet boundaries alongside the buffered flits.
      logic [BUF_SIZE-1:0] data_last_buf;
      logic [BUF_SIZE-1:0] data_last_shifted;

      // Update data_last_buf on the rising edge of clk.
      always_ff @(posedge clk) begin : p_data_last_buf
        if (rst) begin
          data_last_buf <= 0;
        end else if (flit_in_fire) begin
          data_last_buf <= {data_last_buf[BUF_SIZE-2:0], flit_in.last && flit_in.valid};
        end
      end

      // extra logic to get the packet size in a stable manner
      assign data_last_shifted = data_last_buf << BUF_SIZE - 1 - rp;

      // Compute the find first one result.
      function logic [ID_W:0] find_first_one(input logic [BUF_SIZE-1:0] data);  // Payload for the transfer.
        // Index the elements in the transfer loop.
        automatic int i;
        for (i = BUF_SIZE - 1; i >= 0; i--) begin
          if (data[i]) begin
            return i;
          end
        end
        return BUF_SIZE;
      endfunction

      assign packet_size = BUF_SIZE - find_first_one(data_last_shifted);

      // Compute flit_out from the current inputs.
      always @(*) begin : p_flit_out
        flit_out       = data[rp];
        flit_out.valid = reg_out_valid && |data_last_shifted;
      end
    end else begin : gen_streaming  // Select the streaming hardware path.
      assign packet_size = 0;
      // Compute flit_out from the current inputs.
      always @(*) begin : p_flit_out_decode
        flit_out       = data[rp];
        flit_out.valid = reg_out_valid;
      end
    end
  endgenerate
endmodule
