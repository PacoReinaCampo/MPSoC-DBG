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
//              AMBA4 APB4 Bus Interface                                      //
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

// Check read data against a word-addressed reference memory.
class peripheral_uvm_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(peripheral_uvm_scoreboard)
  // Comparison counts, reference data and transaction input.
  uvm_analysis_imp #(peripheral_uvm_sequence_item, peripheral_uvm_scoreboard) imp;
  int compare_cnt = 0;
  int expected_cnt = 0;
  int errors = 0;
  bit [31:0] golden[0:255];

  // Register the component name and parent with UVM.
  function new(input string name = "peripheral_uvm_scoreboard",  // Factory name.
               input uvm_component parent = null  // Parent component.
                 );
    super.new(name, parent);
    imp = new("imp", this);
    for (int i = 0; i < 256; i++) golden[i] = 32'h0;
  endfunction

  // Update the reference memory on writes and compare each read word.
  function void write(
    input peripheral_uvm_sequence_item tr  // Completed transaction.
      );
    if (!tr.crc_ok) begin
      errors++;
      `uvm_error(get_type_name(), $sformatf("CRC mismatch at 0x%08x", tr.addr))
    end
    for (int w = 0; w < tr.nwords; w++) begin
      // Convert the byte address to a reference word index.
      int idx = (tr.addr >> 2) + w;
      if (tr.is_write) begin
        golden[idx] = tr.wdata[w];
      end else if (tr.rdata[w] !== golden[idx]) begin
        errors++;
        `uvm_error(get_type_name(), $sformatf("Read mismatch @0x%08x exp=0x%08x got=0x%08x", tr.addr + w * 4,
                                              golden[idx], tr.rdata[w]))
      end
    end
    compare_cnt++;
  endfunction

  // Check the final scoreboard totals after stimulus completes.
  function void check_phase(
    input uvm_phase phase  // Current phase.
      );
    if (errors != 0 || compare_cnt != expected_cnt)
      `uvm_fatal(get_type_name(), $sformatf(
                 "FAIL [uvm/pu/riscv/apb4]: cnt=%0d/%0d errors=%0d", compare_cnt, expected_cnt, errors))
    `uvm_info(get_type_name(), $sformatf("PASS [uvm/pu/riscv/apb4]: %0d transactions verified", compare_cnt), UVM_LOW)
  endfunction
endclass
