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

"""Exercise the APB4 register port and the processor handshake cycle by cycle."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "library" / "core" / "apb4"))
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
    step(dict(presetn=0), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(presetn=0), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(psel=1, paddr=32), dict(pready=0))
    step(dict(psel=1, paddr=32, penable=1), dict(pready=1, pslverr=0, prdata=0))
    step(dict(core_pc_valid=1, core_pc=0x80401234), dict())
    step(dict(core_pc=0x80401234, psel=1, paddr=32), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=32, penable=1), dict(pready=1, pslverr=0, prdata=0x80401234))
    step(dict(core_pc=0x80401234, psel=1, paddr=4), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0, prdata=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=20, pwrite=1, pwdata=7, pstrb=15), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=20, pwrite=1, pwdata=7, pstrb=15, penable=1), dict(pready=1,
        pslverr=0))
    step(dict(core_pc=0x80401234, psel=1, pwrite=1, pwdata=4, pstrb=15), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, pwrite=1, pwdata=4, pstrb=15, penable=1), dict(pready=1,
        pslverr=1))
    step(dict(core_pc=0x80401234, psel=1, pwrite=1, pwdata=6, pstrb=15), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, pwrite=1, pwdata=6, pstrb=15, penable=1), dict(pready=1,
        pslverr=1))
    step(dict(core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Halt the processor and acknowledge its completion interrupt.
    step(dict(core_pc=0x80401234, psel=1, pwrite=1, pwdata=1, pstrb=15), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, pwrite=1, pwdata=1, pstrb=15, penable=1), dict(pready=1,
        pslverr=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=4), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0, prdata=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0,
        dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0,
        prdata=6))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, pwrite=1, pwdata=4, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, pwrite=1, pwdata=4, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Hold a write request with its original payload while updating staging registers.
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=8, pwrite=1, pwdata=0x1020408, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=8, pwrite=1, pwdata=0x1020408, pstrb=15,
        penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=12, pwrite=1, pwdata=0xdeadbeef, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=12, pwrite=1, pwdata=0xdeadbeef, pstrb=15,
        penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=5, pstrb=15), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=5, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=8, pwrite=1, pwdata=0x2222aaaa, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=8, pwrite=1, pwdata=0x2222aaaa, pstrb=15,
        penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=12, pwrite=1, pwdata=0xbadcafe, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=12, pwrite=1, pwdata=0xbadcafe, pstrb=15,
        penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=3, pstrb=15), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=3, pstrb=15, penable=1),
        dict(pready=1, pslverr=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=5, dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=5,
        dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0,
        prdata=6))

    # Read the processor, then keep the last successful result after an error.
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=4, pstrb=15), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=4, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_rdata=0x1234fedc),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=16), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=16, penable=1), dict(pready=1, pslverr=0,
        prdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=16, pwrite=1, pwdata=0xffffffff, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=16, pwrite=1, pwdata=0xffffffff, pstrb=15,
        penable=1), dict(pready=1, pslverr=1))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=4, pstrb=15), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=4, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1,
        dbg_rsp_rdata=0xffffffff), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0,
        prdata=10))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=16), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=16, penable=1), dict(pready=1, pslverr=0,
        prdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, pwrite=1, pwdata=4, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, pwrite=1, pwdata=4, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, pwrite=1, pwdata=8, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, paddr=4, pwrite=1, pwdata=8, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Step once and resume execution.
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=3, pstrb=15), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=3, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=3,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=2, pstrb=15), dict(pready=0))
    step(dict(core_halted=1, core_pc=0x80401234, psel=1, pwrite=1, pwdata=2, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=2,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, psel=1, paddr=4), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0, prdata=4))

    # Trigger a breakpoint and clear its interrupt with a status write.
    step(dict(core_pc=0x80401234, psel=1, paddr=20, pwrite=1, pwdata=4, pstrb=15), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=20, pwrite=1, pwdata=4, pstrb=15, penable=1), dict(pready=1,
        pslverr=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=24, pwrite=1, pwdata=0x80100010, pstrb=15), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=24, pwrite=1, pwdata=0x80100010, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=28, pwrite=1, pwdata=1, pstrb=15), dict(pready=0))
    step(dict(core_pc=0x80401234, psel=1, paddr=28, pwrite=1, pwdata=1, pstrb=15, penable=1), dict(pready=1,
        pslverr=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4), dict(pready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0,
        prdata=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4, penable=1),
        dict(pready=1, pslverr=0, prdata=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4, pwrite=1, pwdata=16,
        pstrb=15), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4, pwrite=1, pwdata=16,
        pstrb=15, penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=32), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=32, penable=1),
        dict(pready=1, pslverr=0, prdata=0x80100010))

    # Resume with the same program counter and check that the hit does not repeat.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=2, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=2, pstrb=15,
        penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4), dict(pready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4, penable=1), dict(pready=1, pslverr=0,
        prdata=4))

    # Queue a breakpoint while a step command is outstanding.
    step(dict(core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=1, pstrb=15), dict(pready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=1, pstrb=15, penable=1),
        dict(pready=1, pslverr=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=3, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=3, pstrb=15,
        penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc=0x80100010), dict(dbg_rsp_ready=1, dbg_req_valid=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_rsp_ready=1, dbg_req_valid=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_rsp_ready=1, dbg_req_valid=0, irq=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4, penable=1),
        dict(pready=1, pslverr=0, prdata=22))

    # Reset a pending read and check cleared registers and the address limit.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=4, pstrb=15),
        dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, pwrite=1, pwdata=4, pstrb=15,
        penable=1), dict(pready=1, pslverr=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(presetn=0, core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(irq=0, dbg_rsp_ready=0,
        dbg_req_valid=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=16), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=16, penable=1),
        dict(pready=1, pslverr=0, prdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=28), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=28, penable=1),
        dict(pready=1, pslverr=0, prdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=4, penable=1),
        dict(pready=1, pslverr=0, prdata=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=36), dict(pready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, psel=1, paddr=36, penable=1),
        dict(pready=1, pslverr=1, prdata=0))

    print(f"APB4 DBG passed {cycle} cycles.")


if __name__ == "__main__":
    main()
