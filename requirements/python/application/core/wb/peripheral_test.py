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

"""Exercise the Wishbone register port and the processor handshake cycle by cycle."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "library" / "core" / "wb"))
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
    step(dict(rst_i=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(rst_i=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(cyc_i=1, stb_i=1, adr_i=32), dict(ack_o=1, err_o=0, dat_o=0))
    step(dict(core_pc_valid=1, core_pc=0x80401234), dict())
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=32), dict(ack_o=1, err_o=0, dat_o=0x80401234))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0, dat_o=0))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=20, dat_i=7), dict(ack_o=1, err_o=0))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=4), dict(ack_o=0, err_o=1))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=6), dict(ack_o=0, err_o=1))
    step(dict(core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Halt the processor and acknowledge its completion interrupt.
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=1), dict(ack_o=1, err_o=0))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0, dat_o=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0,
        dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0, dat_o=6))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=4, dat_i=4), dict(ack_o=1,
        err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Hold a write request with its original payload while updating staging registers.
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=8, dat_i=0x1020408),
        dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=12, dat_i=0xdeadbeef),
        dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=5), dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=8, dat_i=0x2222aaaa),
        dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=12, dat_i=0xbadcafe),
        dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=3), dict(ack_o=0, err_o=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=5, dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=5,
        dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0, dat_o=6))

    # Read the processor, then keep the last successful result after an error.
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=4), dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_rdata=0x1234fedc),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=16), dict(ack_o=1, err_o=0,
        dat_o=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=16, dat_i=0xffffffff),
        dict(ack_o=0, err_o=1))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=4), dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1,
        dbg_rsp_rdata=0xffffffff), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0,
        dat_o=10))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=16), dict(ack_o=1, err_o=0,
        dat_o=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=4, dat_i=4), dict(ack_o=1,
        err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=4, dat_i=8), dict(ack_o=1,
        err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Step once and resume execution.
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=3), dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=3,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, dat_i=2), dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=2,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0, dat_o=4))

    # Trigger a breakpoint and clear its interrupt with a status write.
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=20, dat_i=4), dict(ack_o=1, err_o=0))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=24, dat_i=0x80100010), dict(ack_o=1,
        err_o=0))
    step(dict(core_pc=0x80401234, cyc_i=1, stb_i=1, we_i=1, adr_i=28, dat_i=1), dict(ack_o=1, err_o=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0,
        dat_o=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1,
        err_o=0, dat_o=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, we_i=1, adr_i=4,
        dat_i=16), dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=32), dict(ack_o=1,
        err_o=0, dat_o=0x80100010))

    # Resume with the same program counter and check that the hit does not repeat.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, we_i=1, dat_i=2),
        dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1, err_o=0,
        dat_o=4))

    # Queue a breakpoint while a step command is outstanding.
    step(dict(core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, we_i=1, dat_i=1), dict(ack_o=1,
        err_o=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, we_i=1, dat_i=3),
        dict(ack_o=1, err_o=0))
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
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1,
        err_o=0, dat_o=22))

    # Reset a pending read and check cleared registers and the address limit.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, we_i=1, dat_i=4),
        dict(ack_o=1, err_o=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(rst_i=1, core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(irq=0, dbg_rsp_ready=0,
        dbg_req_valid=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=16), dict(ack_o=1,
        err_o=0, dat_o=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=28), dict(ack_o=1,
        err_o=0, dat_o=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=4), dict(ack_o=1,
        err_o=0, dat_o=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, cyc_i=1, stb_i=1, adr_i=36), dict(ack_o=0,
        err_o=1, dat_o=0))

    print(f"Wishbone DBG passed {cycle} cycles.")


if __name__ == "__main__":
    main()
