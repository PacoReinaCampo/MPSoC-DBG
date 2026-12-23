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
//              TileLink Bus Interface                                        //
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

// Group the transaction driver and monitor with their stimulus source.
class peripheral_agent;
  // Stimulus components and their transaction connections.
  peripheral_driver    driver;
  peripheral_monitor   monitor;
  peripheral_generator generator;
  mailbox #(peripheral_transaction) generator_to_driver;
  mailbox #(peripheral_transaction) driver_to_monitor;

  // Connect the transaction channels supplied by the environment.
  function new(input virtual peripheral_design_if vif,  // Shared test pins.
               input mailbox#(peripheral_transaction) monitor_to_scoreboard  // Observed transfers.
                 );
    generator_to_driver = new();
    driver_to_monitor   = new();
    driver              = new(generator_to_driver, driver_to_monitor, vif);
    monitor             = new(driver_to_monitor, monitor_to_scoreboard, vif);
    generator           = new(generator_to_driver);
  endfunction

  // Launch the generator, driver and monitor without waiting for completion.
  task run();
    // The caller resumes before the forked tasks complete.
    fork : blk_agent_tasks
      driver.run();
      monitor.run();
      generator.run();
    join_none
  endtask
endclass
