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
//              WishBone Bus Interface                                        //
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

  // Hold the memory access flit until the receiver is ready.
  task send_flit(input bit [15:0] d,  // Flit payload.
                 input bit l  // End of packet.
                   );
    @(negedge vif.clk);
    vif.mam_in.data  = d;
    vif.mam_in.last  = l;
    vif.mam_in.valid = 1'b1;
    @(posedge vif.clk);
    while (!vif.mam_in_ready) @(posedge vif.clk);
    @(negedge vif.clk);
    vif.mam_in.valid = 1'b0;
  endtask

  // Capture the memory access response when valid is asserted.
  task recv_flit(output bit [15:0] d,  // Flit payload.
                 output bit l  // End of packet.
                   );
    @(negedge vif.clk);
    vif.mam_out_ready = 1'b1;
    @(posedge vif.clk);
    while (!vif.mam_out.valid) @(posedge vif.clk);
    d = vif.mam_out.data;
    l = vif.mam_out.last;
    @(negedge vif.clk);
    vif.mam_out_ready = 1'b0;
  endtask

  // Serialize requests and publish the response for each completed transfer.
  task run_phase(
    input uvm_phase phase  // Current phase.
      );
    // Request and response data for the current transfer.
    peripheral_uvm_sequence_item        req;
    bit                          [15:0] r0;
    bit                          [15:0] r1;
    bit                          [15:0] r2;
    bit                          [15:0] hi;
    bit                          [15:0] lo;
    bit                                 l;
    wait (vif.rst === 1'b0);
    repeat (2) @(posedge vif.clk);
    forever begin
      seq_item_port.get_next_item(req);
      send_flit(16'h0001, 1'b0);
      send_flit(16'h0000, 1'b0);
      send_flit(16'h8000, 1'b0);
      if (req.is_write) begin
        // Encode the write burst or the single-word byte enables.
        bit [15:0] hdr = (req.nwords > 1) ? (16'hE000 | req.nwords[7:0]) : 16'hA00F;
        send_flit(hdr, 1'b0);
        send_flit(req.addr[31:16], 1'b0);
        send_flit(req.addr[15:0], 1'b0);
        for (int w = 0; w < req.nwords; w++) begin
          send_flit(req.wdata[w][31:16], 1'b0);
          send_flit(req.wdata[w][15:0], (w == req.nwords - 1));
        end
        recv_flit(r0, l);
        recv_flit(r1, l);
        recv_flit(r2, l);
      end else begin
        // Select a burst or single-word read.
        bit [15:0] hdr = (req.nwords > 1) ? (16'h4000 | req.nwords[7:0]) : 16'h0000;
        send_flit(hdr, 1'b0);
        send_flit(req.addr[31:16], 1'b0);
        send_flit(req.addr[15:0], 1'b1);
        recv_flit(r0, l);
        recv_flit(r1, l);
        recv_flit(r2, l);
        for (int w = 0; w < req.nwords; w++) begin
          recv_flit(hi, l);
          recv_flit(lo, l);
          req.rdata[w] = {hi, lo};
        end
      end
      ap.write(req);
      seq_item_port.item_done();
    end
  endtask
endclass
