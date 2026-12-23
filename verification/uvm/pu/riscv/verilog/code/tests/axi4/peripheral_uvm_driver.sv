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
//              PU-RISCV                                                       //
//              AMBA4 AXI4 Bus Interface                                      //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2025 by the author(s)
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
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

// Drive memory requests and publish the completed transactions.
class peripheral_uvm_driver extends uvm_driver #(peripheral_uvm_sequence_item);
  `uvm_component_utils(peripheral_uvm_driver)
  // Reflected CRC polynomial and JTAG half period.
  localparam [31:0] ADBG_CRC_POLY = 32'hedb88320;
  localparam TCK_HALF = 50;

  // Virtual test interface and transaction channels.
  virtual peripheral_design_if vif;
  uvm_analysis_port #(peripheral_uvm_sequence_item) ap;

  // Register the component name and parent with UVM.
  function new(input string name = "peripheral_uvm_driver",  // Factory name.
               input uvm_component parent = null  // Parent component.
                 );
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  // Configure the component before connecting the transaction paths.
  function void build_phase(
    input uvm_phase phase  // Current phase.
      );
    super.build_phase(phase);
    if (!uvm_config_db#(virtual peripheral_design_if)::get(this, "", "vif", vif))
      `uvm_fatal(get_type_name(), "Virtual interface not set")
  endfunction

  // Advance the reflected CRC from the least significant data bit.
  function bit [31:0] adbg_crc32(input bit [31:0] crc_in,  // Running CRC.
                                 input bit [31:0] data_in,  // Next data word.
                                 input int nbits  // Bits to process.
                                   );
    // Bit position and running CRC feedback.
    bit [31:0] c = crc_in;
    for (int i = 0; i < nbits; i++) begin
      // Feed the incoming bit into the reflected CRC.
      bit fb = data_in[i] ^ c[0];
      c = c >> 1;
      if (fb) c = c ^ ADBG_CRC_POLY;
    end
    return c;
  endfunction

  // Drive TMS and TDI before the rising TCK edge and sample TDO.
  task jtag_tick(input bit tms_v,  // Mode select.
                 input bit tdi_v,  // Serial input.
                 output bit tdo_v  // Sampled serial output.
                   );
    vif.tms_pad_i = tms_v;
    vif.tdi_pad_i = tdi_v;
    #TCK_HALF vif.tck_pad_i = 1'b1;
    tdo_v = vif.tdo_pad_o;
    #TCK_HALF vif.tck_pad_i = 1'b0;
  endtask

  // Reset the TAP, load the debug instruction and select the bus module.
  task init_debug();
    // Discard TDO while configuring the TAP.
    bit d;
    for (int k = 0; k < 6; k++) jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    for (int k = 0; k < 4; k++) jtag_tick(k == 3, (k == 3), d);
    jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b1, 1'b1, d);
    jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
  endtask

  // Send the 53-bit burst command least significant bit first.
  task send_cmd(input bit [3:0] op,  // Bus opcode.
                input bit [31:0] addr,  // Byte address.
                input bit [15:0] cnt  // Word count.
                  );
    // Command bit stream and unused TDO sample.
    bit [52:0] cmd = {1'b0, op, addr, cnt};
    bit        d;
    jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    for (int k = 0; k < 53; k++) jtag_tick(k == 52, cmd[k], d);
    jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
  endtask

  // Serialize requests and publish the response for each completed transfer.
  task run_phase(
    input uvm_phase phase  // Current phase.
      );
    // Request and response data for the current transfer.
    peripheral_uvm_sequence_item req;
    bit                          d;
    bit                          tdo_b;
    wait (vif.sys_reset === 1'b0);
    repeat (5) @(posedge vif.sys_clock);
    init_debug();
    forever begin
      seq_item_port.get_next_item(req);
      if (req.is_write) begin
        // Seed the write CRC with all bits set.
        bit [31:0] crc = 32'hffff_ffff;
        send_cmd(4'h3, req.addr, req.nwords[15:0]);
        jtag_tick(1'b1, 1'b0, d);
        jtag_tick(1'b0, 1'b0, d);
        jtag_tick(1'b0, 1'b0, d);
        jtag_tick(1'b0, 1'b1, d);
        for (int w = 0; w < req.nwords; w++) begin
          crc = adbg_crc32(crc, req.wdata[w], 32);
          for (int b = 0; b < 32; b++) jtag_tick(1'b0, req.wdata[w][b], d);
        end
        for (int b = 0; b < 32; b++) jtag_tick(1'b0, crc[b], d);
        jtag_tick(1'b1, 1'b0, req.crc_ok);
        jtag_tick(1'b1, 1'b0, d);
        jtag_tick(1'b0, 1'b0, d);
        repeat (20) @(posedge vif.sys_clock);
      end else begin
        // Accumulate the expected CRC separately from the received bits.
        bit [31:0] crc_calc = 32'hffff_ffff;
        bit [31:0] crc_read = 32'h0;
        int        wait_c = 0;
        send_cmd(4'h7, req.addr, req.nwords[15:0]);
        jtag_tick(1'b1, 1'b0, d);
        jtag_tick(1'b0, 1'b0, d);
        jtag_tick(1'b0, 1'b0, d);
        tdo_b = 1'b0;
        while (!tdo_b && wait_c < 128) begin
          jtag_tick(1'b0, 1'b0, tdo_b);
          wait_c++;
        end
        for (int w = 0; w < req.nwords; w++) begin
          req.rdata[w] = 32'h0;
          for (int b = 0; b < 32; b++) begin
            jtag_tick(1'b0, 1'b0, tdo_b);
            req.rdata[w][b] = tdo_b;
          end
          crc_calc = adbg_crc32(crc_calc, req.rdata[w], 32);
        end
        for (int b = 0; b < 32; b++) begin
          jtag_tick(b == 31, 1'b0, tdo_b);
          crc_read[b] = tdo_b;
        end
        jtag_tick(1'b1, 1'b0, d);
        jtag_tick(1'b0, 1'b0, d);
        req.crc_ok = (crc_read == crc_calc);
      end
      ap.write(req);
      seq_item_port.item_done();
    end
  endtask
endclass
