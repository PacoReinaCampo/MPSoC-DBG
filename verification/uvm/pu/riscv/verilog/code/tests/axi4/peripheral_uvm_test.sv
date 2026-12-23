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

// Reset the interface and launch the transaction test.
class peripheral_uvm_test extends uvm_test;
  `uvm_component_utils(peripheral_uvm_test)
  // Test environment and stimulus handles.
  virtual peripheral_design_if vif;
  peripheral_uvm_environment   environment;
  peripheral_uvm_sequence      base_sequence;

  // Register the component name and parent with UVM.
  function new(input string name = "peripheral_uvm_test",  // Factory name.
               input uvm_component parent = null  // Parent component.
                 );
    super.new(name, parent);
  endfunction

  // Configure the component before connecting the transaction paths.
  function void build_phase(
    input uvm_phase phase  // Current phase.
      );
    super.build_phase(phase);
    if (!uvm_config_db#(virtual peripheral_design_if)::get(this, "", "vif", vif))
      `uvm_fatal(get_type_name(), "Virtual interface not set")
    environment = peripheral_uvm_environment::type_id::create("environment", this);
  endfunction

  // Hold reset while establishing idle interface levels.
  task apply_reset();
    vif.sys_reset = 1'b1;
    vif.tck_pad_i = 1'b0;
    vif.tms_pad_i = 1'b1;
    vif.tdi_pad_i = 1'b0;
    repeat (10) @(posedge vif.sys_clock);
    vif.sys_reset = 1'b0;
    repeat (10) @(posedge vif.sys_clock);
  endtask

  // Run the sequence while the test holds a phase objection.
  task run_phase(
    input uvm_phase phase  // Current phase.
      );
    phase.raise_objection(this);
    apply_reset();
    base_sequence                       = peripheral_uvm_sequence::type_id::create("base_sequence");
    base_sequence.count                 = 4;
    environment.scoreboard.expected_cnt = 2 * base_sequence.count;
    base_sequence.start(environment.agent.sequencer);
    repeat (10) @(posedge vif.sys_clock);
    phase.drop_objection(this);
  endtask
endclass
