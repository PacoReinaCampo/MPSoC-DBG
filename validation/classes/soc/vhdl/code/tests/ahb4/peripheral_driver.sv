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
//              SoC OpenSoCDebug                                              //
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

  function new(
    mailbox #(peripheral_transaction) generator_to_driver,
    mailbox #(peripheral_transaction) driver_to_monitor,
    virtual peripheral_design_if      vif
  );
    this.generator_to_driver = generator_to_driver;
    this.driver_to_monitor   = driver_to_monitor;
    this.vif                 = vif;
  endfunction

  task send_flit(input bit [15:0] d, input bit l);
    @(negedge vif.clk);
    vif.mam_in.data  = d;
    vif.mam_in.last  = l;
    vif.mam_in.valid = 1'b1;
    @(posedge vif.clk);
    while (!vif.mam_in_ready) @(posedge vif.clk);
    @(negedge vif.clk);
    vif.mam_in.valid = 1'b0;
  endtask

  task recv_flit(output bit [15:0] d, output bit l);
    @(negedge vif.clk);
    vif.mam_out_ready = 1'b1;
    @(posedge vif.clk);
    while (!vif.mam_out.valid) @(posedge vif.clk);
    d = vif.mam_out.data;
    l = vif.mam_out.last;
    @(negedge vif.clk);
    vif.mam_out_ready = 1'b0;
  endtask

  task run();
    peripheral_transaction tr;
    bit [15:0] r0, r1, r2, hi, lo;
    bit l;
    forever begin
      generator_to_driver.get(tr);
      send_flit(16'h0001, 1'b0);
      send_flit(16'h0000, 1'b0);
      send_flit(16'h8000, 1'b0);
      if (tr.is_write) begin
        bit [15:0] hdr = (tr.nwords > 1) ? (16'hE000 | tr.nwords[7:0]) : 16'hA00F;
        send_flit(hdr, 1'b0);
        send_flit(tr.addr[31:16], 1'b0);
        send_flit(tr.addr[15:0], 1'b0);
        for (int w = 0; w < tr.nwords; w++) begin
          send_flit(tr.wdata[w][31:16], 1'b0);
          send_flit(tr.wdata[w][15:0], (w == tr.nwords - 1));
        end
        recv_flit(r0, l); recv_flit(r1, l); recv_flit(r2, l);
      end else begin
        bit [15:0] hdr = (tr.nwords > 1) ? (16'h4000 | tr.nwords[7:0]) : 16'h0000;
        send_flit(hdr, 1'b0);
        send_flit(tr.addr[31:16], 1'b0);
        send_flit(tr.addr[15:0], 1'b1);
        recv_flit(r0, l); recv_flit(r1, l); recv_flit(r2, l);
        for (int w = 0; w < tr.nwords; w++) begin
          recv_flit(hi, l); recv_flit(lo, l);
          tr.rdata[w] = {hi, lo};
        end
      end
      driver_to_monitor.put(tr);
    end
  endtask
endclass
