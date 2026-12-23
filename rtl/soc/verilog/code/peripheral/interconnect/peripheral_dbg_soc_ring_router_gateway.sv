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
//   Philipp Wagner <philipp.wagner@tum.de>
//   Stefan Wallentowitz <stefan@wallentowitz.de>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

import peripheral_dbg_soc_dii_channel_pkg::dii_flit_t;

// Route debug packets through the ring.
module peripheral_dbg_soc_ring_router_gateway #(
  // Buffer capacity in debug flits.
  parameter BUFFER_SIZE  = 4,
  parameter SUBNET_BITS  = 6,
  parameter LOCAL_SUBNET = 0
) (
  // Clock and reset connections for the transfer logic.
  input clk,
  input rst,

  // Module identifier used to address debug packets.
  input [15:0] id,

  // Interface connections for ring_in0 through ring_in1.
  input dii_flit_t ring_in0,
  input dii_flit_t ring_in1,

  // Interface connections for ring_out0 through ring_out1.
  output dii_flit_t ring_out0,
  output dii_flit_t ring_out1,

  // Interface connections for local_in through local_out.
  input  dii_flit_t local_in,
  output dii_flit_t local_out,

  // Interface connections for ext_in through ext_out.
  input  dii_flit_t ext_in,
  output dii_flit_t ext_out,

  // Interface connections for ring_in0_ready through ring_in1_ready.
  output ring_in0_ready,
  output ring_in1_ready,

  // Interface connections for ring_out0_ready through ring_out1_ready.
  input ring_out0_ready,
  input ring_out1_ready,

  // Interface connections for local_in_ready through local_out_ready.
  output local_in_ready,
  input  local_out_ready,

  // Interface connections for ext_in_ready through ext_out_ready.
  output ext_in_ready,
  input  ext_out_ready
);

  // Forward traffic between the two ring channels and the local port.
  dii_flit_t ring_fwd0;
  dii_flit_t ring_fwd1;
  dii_flit_t ring_local0;
  dii_flit_t ring_local1;
  dii_flit_t ring_ext0;
  dii_flit_t ring_ext1;
  dii_flit_t ring_muxed;

  // Working values for ring_fwd0_ready through ring_muxed_ready.
  logic ring_fwd0_ready;
  logic ring_fwd1_ready;
  logic ring_local0_ready;
  logic ring_local1_ready;
  logic ring_ext0_ready;
  logic ring_ext1_ready;
  logic ring_muxed_ready;

  // Connect the demux0 interface.
  peripheral_dbg_soc_ring_router_gateway_demux #(
    .SUBNET_BITS (SUBNET_BITS),
    .LOCAL_SUBNET(LOCAL_SUBNET)
  ) u_demux0 (
    .*,
    .in_ring        (ring_in0),
    .in_ring_ready  (ring_in0_ready),
    .out_local      (ring_local0),
    .out_local_ready(ring_local0_ready),
    .out_ring       (ring_fwd0),
    .out_ring_ready (ring_fwd0_ready),
    .out_ext        (ring_ext0),
    .out_ext_ready  (ring_ext0_ready)
  );

  // Connect the demux1 interface.
  peripheral_dbg_soc_ring_router_gateway_demux #(
    .SUBNET_BITS (SUBNET_BITS),
    .LOCAL_SUBNET(LOCAL_SUBNET)
  ) u_demux1 (
    .*,
    .in_ring        (ring_in1),
    .in_ring_ready  (ring_in1_ready),
    .out_local      (ring_local1),
    .out_local_ready(ring_local1_ready),
    .out_ring       (ring_fwd1),
    .out_ring_ready (ring_fwd1_ready),
    .out_ext        (ring_ext1),
    .out_ext_ready  (ring_ext1_ready)
  );

  // Connect the mux local interface.
  peripheral_dbg_soc_ring_router_mux_rr u_mux_local (
    .*,
    .in0          (ring_local0),
    .in0_ready    (ring_local0_ready),
    .in1          (ring_local1),
    .in1_ready    (ring_local1_ready),
    .out_mux      (local_out),
    .out_mux_ready(local_out_ready)
  );

  // Connect the mux ext interface.
  peripheral_dbg_soc_ring_router_mux_rr u_mux_ext (
    .*,
    .in0          (ring_ext0),
    .in0_ready    (ring_ext0_ready),
    .in1          (ring_ext1),
    .in1_ready    (ring_ext1_ready),
    .out_mux      (ext_out),
    .out_mux_ready(ext_out_ready)
  );

  // Connect the mux ring0 interface.
  peripheral_dbg_soc_ring_router_gateway_mux u_mux_ring0 (
    .*,
    .in_ring       (ring_fwd0),
    .in_ring_ready (ring_fwd0_ready),
    .in_local      (local_in),
    .in_local_ready(local_in_ready),
    .in_ext        (ext_in),
    .in_ext_ready  (ext_in_ready),
    .out_mux       (ring_muxed),
    .out_mux_ready (ring_muxed_ready)
  );

  // Connect the buffer0 interface.
  peripheral_dbg_soc_dii_buffer #(
    .BUF_SIZE(BUFFER_SIZE)
  ) u_buffer0 (
    .*,
    .packet_size   (),
    .flit_in       (ring_muxed),
    .flit_in_ready (ring_muxed_ready),
    .flit_out      (ring_out0),
    .flit_out_ready(ring_out0_ready)
  );

  // Connect the buffer1 interface.
  peripheral_dbg_soc_dii_buffer #(
    .BUF_SIZE(BUFFER_SIZE)
  ) u_buffer1 (
    .*,
    .packet_size   (),
    .flit_in       (ring_fwd1),
    .flit_in_ready (ring_fwd1_ready),
    .flit_out      (ring_out1),
    .flit_out_ready(ring_out1_ready)
  );
endmodule
