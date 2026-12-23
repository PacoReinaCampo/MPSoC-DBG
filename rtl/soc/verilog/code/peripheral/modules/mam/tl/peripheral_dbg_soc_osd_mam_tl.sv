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
//   Nico Gutmann <nicolai.gutmann@gmail.com>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

import peripheral_dbg_soc_dii_channel_pkg::dii_flit_t;

// Transfer memory requests and data between debug packets and the bus.
module peripheral_dbg_soc_osd_mam_tl #(
  // Bus widths and address windows for up to eight memory regions.
  parameter  XLEN        = 32,
  parameter  PLEN        = 32,
  parameter  MAX_PKT_LEN = 12,
  parameter  REGIONS     = 1,
  parameter  MEM_SIZE0   = 0,
  parameter  BASE_ADDR0  = 0,
  parameter  MEM_SIZE1   = 0,
  parameter  BASE_ADDR1  = 0,
  parameter  MEM_SIZE2   = 0,
  parameter  BASE_ADDR2  = 0,
  parameter  MEM_SIZE3   = 0,
  parameter  BASE_ADDR3  = 0,
  parameter  MEM_SIZE4   = 0,
  parameter  BASE_ADDR4  = 0,
  parameter  MEM_SIZE5   = 0,
  parameter  BASE_ADDR5  = 0,
  parameter  MEM_SIZE6   = 0,
  parameter  BASE_ADDR6  = 0,
  parameter  MEM_SIZE7   = 0,
  parameter  BASE_ADDR7  = 0,
  // Define sw.
  localparam SW          = XLEN / 8
) (
  // Clock and reset connections for the transfer logic.
  input clk_i,
  input rst_i,

  // Debug interconnect flits and backpressure.
  input  dii_flit_t debug_in,
  output dii_flit_t debug_out,
  output            debug_in_ready,
  input             debug_out_ready,

  // Module identifier used to address debug packets.
  input [15:0] id,

  // Flow control and payload for the transfer handshake.
  output [           2:0] tl_a_opcode_o,
  output [           2:0] tl_a_param_o,
  output [           2:0] tl_a_size_o,
  output [           3:0] tl_a_source_o,
  output [PLEN      -1:0] tl_a_address_o,
  output [SW        -1:0] tl_a_mask_o,
  output [XLEN      -1:0] tl_a_data_o,
  output                  tl_a_corrupt_o,
  output                  tl_a_valid_o,
  input                   tl_a_ready_i,

  // Flow control and payload for the transfer handshake.
  input  [           2:0] tl_d_opcode_i,
  input  [           1:0] tl_d_param_i,
  input  [           2:0] tl_d_size_i,
  input  [           3:0] tl_d_source_i,
  input                   tl_d_sink_i,
  input                   tl_d_denied_i,
  input  [XLEN      -1:0] tl_d_data_i,
  input                   tl_d_corrupt_i,
  input                   tl_d_valid_i,
  output                  tl_d_ready_o
);

  // Flow control and payload for the transfer handshake.
  logic            req_valid;
  logic            req_ready;
  logic            req_we;
  logic [PLEN-1:0] req_addr;
  logic            req_burst;
  logic [    12:0] req_beats;
  logic            req_sync;

  // Flow control and payload for the transfer handshake.
  logic            write_valid;
  logic [XLEN-1:0] write_data;
  logic [SW  -1:0] write_strb;
  logic            write_ready;
  logic            write_complete;

  // Flow control and payload for the transfer handshake.
  logic            read_valid;
  logic [XLEN-1:0] read_data;
  logic            read_ready;

  // Connect the mam interface.
  peripheral_dbg_soc_osd_mam #(
    .DATA_WIDTH (XLEN),
    .ADDR_WIDTH (PLEN),
    .MAX_PKT_LEN(MAX_PKT_LEN),
    .REGIONS    (REGIONS),
    .BASE_ADDR0 (BASE_ADDR0),
    .MEM_SIZE0  (MEM_SIZE0),
    .BASE_ADDR1 (BASE_ADDR1),
    .MEM_SIZE1  (MEM_SIZE1),
    .BASE_ADDR2 (BASE_ADDR2),
    .MEM_SIZE2  (MEM_SIZE2),
    .BASE_ADDR3 (BASE_ADDR3),
    .MEM_SIZE3  (MEM_SIZE3),
    .BASE_ADDR4 (BASE_ADDR4),
    .MEM_SIZE4  (MEM_SIZE4),
    .BASE_ADDR5 (BASE_ADDR5),
    .MEM_SIZE5  (MEM_SIZE5),
    .BASE_ADDR6 (BASE_ADDR6),
    .MEM_SIZE6  (MEM_SIZE6),
    .BASE_ADDR7 (BASE_ADDR7),
    .MEM_SIZE7  (MEM_SIZE7)
  ) u_mam (
    .*,
    .clk(clk_i),
    .rst(rst_i)
  );

  assign write_complete = 1'b1;

  // Connect the memory access module to the TL bus.
  peripheral_dbg_soc_osd_mam_if_tl #(
    .XLEN(XLEN),
    .PLEN(PLEN)
  ) u_mam_tl_if (
    .*
  );
endmodule
