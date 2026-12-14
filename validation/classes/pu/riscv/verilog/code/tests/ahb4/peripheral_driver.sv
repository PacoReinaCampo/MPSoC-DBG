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
//              AMBA4 AHB-Lite Bus Interface                                  //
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

class peripheral_driver;
  virtual peripheral_design_if vif;
  mailbox #(peripheral_transaction) generator_to_driver;
  mailbox #(peripheral_transaction) driver_to_monitor;

  localparam [31:0] ADBG_CRC_POLY = 32'hedb88320;
  localparam        TCK_HALF      = 50;

  function new(
    mailbox #(peripheral_transaction) generator_to_driver,
    mailbox #(peripheral_transaction) driver_to_monitor,
    virtual peripheral_design_if      vif
  );
    this.generator_to_driver = generator_to_driver;
    this.driver_to_monitor   = driver_to_monitor;
    this.vif                 = vif;
  endfunction

  function bit [31:0] adbg_crc32(bit [31:0] crc_in, bit [31:0] data_in, int nbits);
    bit [31:0] c = crc_in;
    for (int i = 0; i < nbits; i++) begin
      bit fb = data_in[i] ^ c[0];
      c = c >> 1;
      if (fb) c = c ^ ADBG_CRC_POLY;
    end
    return c;
  endfunction

  task jtag_tick(input bit tms_v, input bit tdi_v, output bit tdo_v);
    vif.tms_pad_i = tms_v;
    vif.tdi_pad_i = tdi_v;
    #TCK_HALF vif.tck_pad_i = 1'b1;
    tdo_v = vif.tdo_pad_o;
    #TCK_HALF vif.tck_pad_i = 1'b0;
  endtask

  task init_debug();
    bit d;
    for (int k = 0; k < 6; k++) jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d);
    // IR scan DEBUG = 4'b1000
    jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b1, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
    for (int k = 0; k < 4; k++) jtag_tick(k == 3, (k == 3), d);
    jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
    // Select DC_BUS = 2'b00 -> {1'b1, 2'b00}
    jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
    jtag_tick(1'b0, 1'b0, d); jtag_tick(1'b0, 1'b0, d); jtag_tick(1'b1, 1'b1, d);
    jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
  endtask

  task send_cmd(input bit [3:0] op, input bit [31:0] addr, input bit [15:0] cnt);
    bit [52:0] cmd = {1'b0, op, addr, cnt};
    bit d;
    jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
    for (int k = 0; k < 53; k++) jtag_tick(k == 52, cmd[k], d);
    jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
  endtask

  task run();
    peripheral_transaction tr;
    bit d, tdo_b;
    init_debug();
    forever begin
      generator_to_driver.get(tr);
      if (tr.is_write) begin
        bit [31:0] crc = 32'hffff_ffff;
        send_cmd(4'h3, tr.addr, tr.nwords[15:0]);
        jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
        jtag_tick(1'b0, 1'b1, d);
        for (int w = 0; w < tr.nwords; w++) begin
          crc = adbg_crc32(crc, tr.wdata[w], 32);
          for (int b = 0; b < 32; b++) jtag_tick(1'b0, tr.wdata[w][b], d);
        end
        for (int b = 0; b < 32; b++) jtag_tick(1'b0, crc[b], d);
        jtag_tick(1'b1, 1'b0, tr.crc_ok);
        jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
        repeat (20) @(posedge vif.sys_clock);
      end else begin
        bit [31:0] crc_calc = 32'hffff_ffff, crc_read = 32'h0;
        int wait_c = 0;
        send_cmd(4'h7, tr.addr, tr.nwords[15:0]);
        jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
        tdo_b = 1'b0;
        while (!tdo_b && wait_c < 128) begin jtag_tick(1'b0, 1'b0, tdo_b); wait_c++; end
        for (int w = 0; w < tr.nwords; w++) begin
          tr.rdata[w] = 32'h0;
          for (int b = 0; b < 32; b++) begin jtag_tick(1'b0, 1'b0, tdo_b); tr.rdata[w][b] = tdo_b; end
          crc_calc = adbg_crc32(crc_calc, tr.rdata[w], 32);
        end
        for (int b = 0; b < 32; b++) begin jtag_tick(b == 31, 1'b0, tdo_b); crc_read[b] = tdo_b; end
        jtag_tick(1'b1, 1'b0, d); jtag_tick(1'b0, 1'b0, d);
        tr.crc_ok = (crc_read == crc_calc);
      end
      driver_to_monitor.put(tr);
    end
  endtask
endclass
