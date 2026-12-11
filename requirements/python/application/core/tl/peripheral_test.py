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

"""Exercise the TileLink UL register port and the processor handshake cycle by cycle."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "library" / "core" / "tl"))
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
    step(dict(reset=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(reset=1), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(a_valid=1, a_address=32, a_source=7), dict(a_ready=1))
    step(dict(), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7, d_denied=0, d_corrupt=0,
        d_data=0))
    step(dict(d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7, d_denied=0,
        d_corrupt=0, d_data=0))
    step(dict(core_pc_valid=1, core_pc=0x80401234), dict())
    step(dict(core_pc=0x80401234, a_valid=1, a_address=32, a_source=7), dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7, d_denied=0,
        d_corrupt=0, d_data=0x80401234))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7,
        d_denied=0, d_corrupt=0, d_data=0x80401234))
    step(dict(core_pc=0x80401234, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7, d_denied=0,
        d_corrupt=0, d_data=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7,
        d_denied=0, d_corrupt=0, d_data=0))
    step(dict(core_pc=0x80401234, a_valid=1, a_address=20, a_opcode=0, a_data=7, a_source=7),
        dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7, d_denied=0,
        d_corrupt=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7,
        d_denied=0, d_corrupt=0))
    step(dict(core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=4, a_source=7), dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7, d_denied=1,
        d_corrupt=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7,
        d_denied=1, d_corrupt=0))
    step(dict(core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=6, a_source=7), dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7, d_denied=1,
        d_corrupt=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7,
        d_denied=1, d_corrupt=0))
    step(dict(core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Halt the processor and acknowledge its completion interrupt.
    step(dict(core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=1, a_source=7), dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7, d_denied=0,
        d_corrupt=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7,
        d_denied=0, d_corrupt=0))
    step(dict(core_pc=0x80401234, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7, d_denied=0,
        d_corrupt=0, d_data=1))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7,
        d_denied=0, d_corrupt=0, d_data=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0,
        dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1,
        d_source=7, d_denied=0, d_corrupt=0, d_data=6))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=6))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=4, a_opcode=0, a_data=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Hold a write request with its original payload while updating staging registers.
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=8, a_opcode=0, a_data=0x1020408,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=12, a_opcode=0, a_data=0xdeadbeef,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=5, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=8, a_opcode=0, a_data=0x2222aaaa,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=12, a_opcode=0, a_data=0xbadcafe,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=3, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=1, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=1, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=5, dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=5,
        dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1,
        d_source=7, d_denied=0, d_corrupt=0, d_data=6))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=6))

    # Read the processor, then keep the last successful result after an error.
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_rdata=0x1234fedc),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=16, a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1,
        d_source=7, d_denied=0, d_corrupt=0, d_data=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=16, a_opcode=0, a_data=0xffffffff,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=1, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=1, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1,
        dbg_rsp_rdata=0xffffffff), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1,
        d_source=7, d_denied=0, d_corrupt=0, d_data=10))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=10))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=16, a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1,
        d_source=7, d_denied=0, d_corrupt=0, d_data=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=4, a_opcode=0, a_data=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_address=4, a_opcode=0, a_data=8, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Step once and resume execution.
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=3, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=3,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, a_valid=1, a_opcode=0, a_data=2, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=2,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7, d_denied=0,
        d_corrupt=0, d_data=4))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1, d_source=7,
        d_denied=0, d_corrupt=0, d_data=4))

    # Trigger a breakpoint and clear its interrupt with a status write.
    step(dict(core_pc=0x80401234, a_valid=1, a_address=20, a_opcode=0, a_data=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7, d_denied=0,
        d_corrupt=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7,
        d_denied=0, d_corrupt=0))
    step(dict(core_pc=0x80401234, a_valid=1, a_address=24, a_opcode=0, a_data=0x80100010, a_source=7),
        dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7, d_denied=0,
        d_corrupt=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7,
        d_denied=0, d_corrupt=0))
    step(dict(core_pc=0x80401234, a_valid=1, a_address=28, a_opcode=0, a_data=1, a_source=7),
        dict(a_ready=1))
    step(dict(core_pc=0x80401234), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7, d_denied=0,
        d_corrupt=0))
    step(dict(core_pc=0x80401234, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0, d_source=7,
        d_denied=0, d_corrupt=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1,
        d_source=7, d_denied=0, d_corrupt=0, d_data=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=4, a_opcode=0,
        a_data=16, a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=32, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0x80100010))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0x80100010))

    # Resume with the same program counter and check that the hit does not repeat.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_opcode=0, a_data=2,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=4, a_source=7), dict(a_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=1,
        d_source=7, d_denied=0, d_corrupt=0, d_data=4))
    step(dict(core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=4))

    # Queue a breakpoint while a step command is outstanding.
    step(dict(core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_opcode=0, a_data=1, a_source=7),
        dict(a_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2, d_opcode=0,
        d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_opcode=0, a_data=3,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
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
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=22))

    # Reset a pending read and check cleared registers and the address limit.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_opcode=0, a_data=4,
        a_source=7), dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=0, d_source=7, d_denied=0, d_corrupt=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(reset=1, core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(irq=0, dbg_rsp_ready=0,
        dbg_req_valid=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=16, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=28, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=4, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=1, d_source=7, d_denied=0, d_corrupt=0, d_data=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, a_valid=1, a_address=36, a_source=7),
        dict(a_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(a_ready=0, d_valid=1, d_size=2,
        d_opcode=1, d_source=7, d_denied=1, d_corrupt=1, d_data=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, d_ready=1), dict(a_ready=0, d_valid=1,
        d_size=2, d_opcode=1, d_source=7, d_denied=1, d_corrupt=1, d_data=0))

    print(f"TileLink UL DBG passed {cycle} cycles.")


if __name__ == "__main__":
    main()
