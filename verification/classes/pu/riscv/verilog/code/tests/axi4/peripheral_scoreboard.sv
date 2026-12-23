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

// Check read data against a word-addressed reference memory.
class peripheral_scoreboard;
  // Comparison counts, reference data and transaction input.
  int compare_cnt;
  int errors;
  bit [31:0] golden[0:255];
  mailbox #(peripheral_transaction) monitor_to_scoreboard;

  // Connect the transaction channels supplied by the environment.
  function new(
    input mailbox#(peripheral_transaction) monitor_to_scoreboard  // Observed transfers.
      );
    this.monitor_to_scoreboard = monitor_to_scoreboard;
    compare_cnt                = 0;
    errors                     = 0;
    for (int i = 0; i < 256; i++) golden[i] = 32'h0;
  endfunction

  // Update the reference memory on writes and compare each read word.
  task run();
    // Request and response data for the current transfer.
    peripheral_transaction tr;
    forever begin
      monitor_to_scoreboard.get(tr);
      if (!tr.crc_ok) begin
        errors++;
        $fatal(1, "FAIL [classes/pu/riscv/axi4]: CRC error at 0x%08x", tr.addr);
      end
      for (int w = 0; w < tr.nwords; w++) begin
        // Convert the byte address to a reference word index.
        int idx = (tr.addr >> 2) + w;
        if (tr.is_write) begin
          golden[idx] = tr.wdata[w];
        end else if (tr.rdata[w] !== golden[idx]) begin
          errors++;
          $fatal(1, "FAIL [classes/pu/riscv/axi4]: Read mismatch @0x%08x exp=0x%08x got=0x%08x", tr.addr + w * 4,
                 golden[idx], tr.rdata[w]);
        end
      end
      compare_cnt++;
    end
  endtask
endclass
