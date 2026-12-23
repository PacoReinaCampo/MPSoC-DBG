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

// Generate random writes and matching reads at the same address.
class peripheral_generator;
  // Request count and mailbox feeding the driver.
  int count;
  mailbox #(peripheral_transaction) generator_to_driver;

  // Connect the transaction channels supplied by the environment.
  function new(
    input mailbox#(peripheral_transaction) generator_to_driver  // Pending requests.
      );
    this.generator_to_driver = generator_to_driver;
  endfunction

  // Pair every randomized write with a read of the same words.
  task run();
    // Matching write and read transactions.
    peripheral_transaction wr_tr;
    peripheral_transaction rd_tr;
    for (int i = 0; i < count; i++) begin
      wr_tr = new();
      if (!wr_tr.randomize()) $fatal(1, "Randomization failed");
      wr_tr.nwords   = (i == 0) ? 4 : 1;
      wr_tr.is_write = 1'b1;
      generator_to_driver.put(wr_tr);

      rd_tr          = new();
      rd_tr.addr     = wr_tr.addr;
      rd_tr.nwords   = wr_tr.nwords;
      rd_tr.is_write = 1'b0;
      generator_to_driver.put(rd_tr);
    end
  endtask
endclass
