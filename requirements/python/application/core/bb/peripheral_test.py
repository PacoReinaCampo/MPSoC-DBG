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

"""Exercise the BackBone register port and the processor handshake cycle by cycle."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "library" / "core" / "bb"))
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
    step(dict(puc_rst=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(puc_rst=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(per_en=1, per_addr=208), dict(per_dout=0))
    step(dict(per_en=1, per_addr=209), dict(per_dout=0))
    step(dict(core_pc_valid=1, core_pc=0x80401234), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=208), dict(per_dout=0x1234))
    step(dict(core_pc=0x80401234, per_en=1, per_addr=209), dict(per_dout=0x8040))
    step(dict(core_pc=0x80401234, per_en=1, per_addr=194), dict(per_dout=0))
    step(dict(core_pc=0x80401234, per_en=1, per_addr=195), dict(per_dout=0))
    step(dict(core_pc=0x80401234, per_en=1, per_addr=202, per_we=3, per_din=7), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=203, per_we=3), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=4), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=6), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Halt the processor and acknowledge its completion interrupt.
    step(dict(core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=1), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=194), dict(per_dout=1))
    step(dict(core_pc=0x80401234, per_en=1, per_addr=195), dict(per_dout=0))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0,
        dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=194), dict(per_dout=6))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=195), dict(per_dout=0))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=194, per_we=3, per_din=4), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=195, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Hold a write request with its original payload while updating staging registers.
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=196, per_we=3, per_din=0x408), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=197, per_we=3, per_din=0x102), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=198, per_we=3, per_din=0xbeef), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=199, per_we=3, per_din=0xdead), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=5), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=196, per_we=3, per_din=0xaaaa), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=197, per_we=3, per_din=0x2222), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=198, per_we=3, per_din=0xcafe), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=199, per_we=3, per_din=0xbad), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=5, dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=5,
        dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=194), dict(per_dout=6))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=195), dict(per_dout=0))

    # Read the processor, then keep the last successful result after an error.
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=4), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_rdata=0x1234fedc),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=200), dict(per_dout=0xfedc))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=201), dict(per_dout=0x1234))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=200, per_we=3, per_din=0xffff), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=201, per_we=3, per_din=0xffff), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=4), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1,
        dbg_rsp_rdata=0xffffffff), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=194), dict(per_dout=10))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=195), dict(per_dout=0))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=200), dict(per_dout=0xfedc))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=201), dict(per_dout=0x1234))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=194, per_we=3, per_din=4), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=195, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=194, per_we=3, per_din=8), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=195, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Step once and resume execution.
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=3,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=192, per_we=3, per_din=2), dict())
    step(dict(core_halted=1, core_pc=0x80401234, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=2,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, per_en=1, per_addr=194), dict(per_dout=4))
    step(dict(core_pc=0x80401234, per_en=1, per_addr=195), dict(per_dout=0))

    # Trigger a breakpoint and clear its interrupt with a status write.
    step(dict(core_pc=0x80401234, per_en=1, per_addr=202, per_we=3, per_din=4), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=203, per_we=3), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=204, per_we=3, per_din=16), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=205, per_we=3, per_din=0x8010), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=206, per_we=3, per_din=1), dict())
    step(dict(core_pc=0x80401234, per_en=1, per_addr=207, per_we=3), dict())
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=194), dict(per_dout=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=195), dict(per_dout=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=194), dict(per_dout=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=195), dict(per_dout=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=194, per_we=3,
        per_din=16), dict())
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=195, per_we=3), dict())
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=208), dict(per_dout=16))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=209),
        dict(per_dout=0x8010))

    # Resume with the same program counter and check that the hit does not repeat.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=192, per_we=3,
        per_din=2), dict())
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=194), dict(per_dout=4))
    step(dict(core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=195), dict(per_dout=0))

    # Queue a breakpoint while a step command is outstanding.
    step(dict(core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=192, per_we=3, per_din=1), dict())
    step(dict(core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=192, per_we=3,
        per_din=3), dict())
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=193, per_we=3), dict())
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
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=194), dict(per_dout=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=195), dict(per_dout=0))

    # Reset a pending read and check cleared registers and the address limit.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=192, per_we=3,
        per_din=4), dict())
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=193, per_we=3), dict())
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(puc_rst=1, core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(irq=0, dbg_rsp_ready=0,
        dbg_req_valid=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=200), dict(per_dout=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=201), dict(per_dout=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=206), dict(per_dout=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=207), dict(per_dout=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=194), dict(per_dout=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=195), dict(per_dout=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=210), dict(per_dout=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, per_en=1, per_addr=211), dict(per_dout=0))

    print(f"BackBone DBG passed {cycle} cycles.")


if __name__ == "__main__":
    main()
