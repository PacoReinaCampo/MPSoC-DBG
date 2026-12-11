###################################################################################
## Copyright (c) 2022-2023 by the author(s)                                      ##
##                                                                               ##
## Permission is hereby granted, free of charge, to any person obtaining a copy  ##
## of this software and associated documentation files (the "Software"), to deal ##
## in the Software without restriction, including without limitation the rights  ##
## to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     ##
## copies of the Software, and to permit persons to whom the Software is         ##
## furnished to do so, subject to the following conditions:                      ##
##                                                                               ##
## The above copyright notice and this permission notice shall be included in    ##
## all copies or substantial portions of the Software.                           ##
##                                                                               ##
## THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    ##
## IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      ##
## FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   ##
## AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        ##
## LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, ##
## OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     ##
## THE SOFTWARE.                                                                 ##
##                                                                               ##
## ============================================================================= ##
## Author(s):                                                                    ##
##   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           ##
##                                                                               ##
###################################################################################

"""Exercise the AHB4 register port and the processor handshake cycle by cycle."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "library" / "core" / "ahb4"))
from peripheral_design import PeripheralDesign


def main():
    model = PeripheralDesign()
    cycle = 0

    def step(drive, expected):
        nonlocal cycle
        cycle += 1
        actual = model.tick(**drive)
        for name, value in expected.items():
            assert actual[name] == value, (
                f"Cycle {cycle}, {name}: expected {value}, got {actual[name]}"
            )

    # Reset, capture the program counter, and reject invalid commands.
    step(dict(hresetn=0, hready=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(hresetn=0, hready=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(hready=1, hsel=1, htrans=2, haddr=32), dict(hreadyout=1, hresp=0))
    step(dict(hready=1), dict(hreadyout=1, hresp=0, hrdata=0))
    step(dict(core_pc_valid=1, core_pc=0x80401234, hready=1), dict())
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=32), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=0x80401234))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=0))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=20, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hwdata=7), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hwdata=4), dict(hreadyout=0, hresp=1))
    step(dict(core_pc=0x80401234, hready=1, hwdata=4), dict(hreadyout=1, hresp=1))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hwdata=6), dict(hreadyout=0, hresp=1))
    step(dict(core_pc=0x80401234, hready=1, hwdata=6), dict(hreadyout=1, hresp=1))
    step(dict(core_pc=0x80401234, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Halt the processor and acknowledge its completion interrupt.
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hwdata=1), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=1))
    step(dict(core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=6))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=4), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Hold a write request with its original payload while updating staging registers.
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=8, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=0x1020408), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=12, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=0xdeadbeef), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=5), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=8, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=0x2222aaaa), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=12, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=0xbadcafe), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=3), dict(hreadyout=0, hresp=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=3), dict(hreadyout=1, hresp=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=5, dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef,
        dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=5, dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=6))

    # Read the processor, then keep the last successful result after an error.
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=4), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_rdata=0x1234fedc),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=16), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=16, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=0xffffffff), dict(hreadyout=0, hresp=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=0xffffffff), dict(hreadyout=1, hresp=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=4), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1,
        dbg_rsp_rdata=0xffffffff), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=10))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=16), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=4), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=8), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Step once and resume execution.
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=3), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, hwdata=2), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, hready=1, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1), dict(hreadyout=1, hresp=0, hrdata=4))

    # Trigger a breakpoint and clear its interrupt with a status write.
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=20, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hwdata=4), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=24, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hwdata=0x80100010), dict(hreadyout=1, hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hsel=1, htrans=2, haddr=28, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_pc=0x80401234, hready=1, hwdata=1), dict(hreadyout=1, hresp=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1,
        hresp=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0, hrdata=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=4),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0,
        hrdata=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=4,
        hwrite=1), dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hwdata=16), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=0, irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=32),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0,
        hrdata=0x80100010))

    # Resume with the same program counter and check that the hit does not repeat.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hwdata=2), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1,
        dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0,
        dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1),
        dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=4), dict(hreadyout=1,
        hresp=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0, hrdata=4))

    # Queue a breakpoint while a step command is outstanding.
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, hwrite=1), dict(hreadyout=1,
        hresp=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, hwdata=1), dict(hreadyout=1, hresp=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hwdata=3), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1,
        dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0,
        dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1),
        dict(dbg_req_valid=1, dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80100010, hready=1), dict(dbg_rsp_ready=1, dbg_req_valid=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_rsp_ready=1, dbg_req_valid=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_rsp_ready=1, dbg_req_valid=0, irq=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=4),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0,
        hrdata=22))

    # Reset a pending read and check cleared registers and the address limit.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, hwrite=1),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hwdata=4), dict(hreadyout=1,
        hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_rsp_valid=1,
        dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0,
        dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, dbg_req_ready=1),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(hresetn=0, core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(irq=0,
        dbg_rsp_ready=0, dbg_req_valid=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=0, irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=16),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0,
        hrdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=28),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0,
        hrdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=4),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=0,
        hrdata=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1, hsel=1, htrans=2, haddr=36),
        dict(hreadyout=1, hresp=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=0, hresp=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, hready=1), dict(hreadyout=1, hresp=1))

    print(f"AHB4 DBG passed {cycle} cycles.")


if __name__ == "__main__":
    main()
