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

class peripheral_uvm_sequence extends uvm_sequence #(peripheral_uvm_sequence_item);
  `uvm_object_utils(peripheral_uvm_sequence)
  int count = 4;

  function new(string name = "peripheral_uvm_sequence");
    super.new(name);
  endfunction

  task body();
    peripheral_uvm_sequence_item wr_item, rd_item;
    for (int i = 0; i < count; i++) begin
      wr_item = peripheral_uvm_sequence_item::type_id::create($sformatf("wr_%0d", i));
      start_item(wr_item);
      if (!wr_item.randomize()) `uvm_fatal(get_type_name(), "Randomization failed")
      wr_item.nwords   = (i == 0) ? 4 : 1;
      wr_item.is_write = 1'b1;
      finish_item(wr_item);

      rd_item = peripheral_uvm_sequence_item::type_id::create($sformatf("rd_%0d", i));
      start_item(rd_item);
      rd_item.addr     = wr_item.addr;
      rd_item.nwords   = wr_item.nwords;
      rd_item.is_write = 1'b0;
      finish_item(rd_item);
    end
  endtask
endclass
