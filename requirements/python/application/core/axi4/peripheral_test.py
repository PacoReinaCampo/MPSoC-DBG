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

"""Exercise the AXI4 register port and the processor handshake cycle by cycle."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "library" / "core" / "axi4"))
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
    step(dict(aresetn=0), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(aresetn=0), dict(irq=0, dbg_req_valid=0, dbg_rsp_ready=0))
    step(dict(), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(arvalid=1, araddr=32, arid=6), dict(arready=1))
    step(dict(), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0))
    step(dict(rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0))
    step(dict(core_pc_valid=1, core_pc=0x80401234), dict())
    step(dict(core_pc=0x80401234, arvalid=1, araddr=32, arid=6), dict(arready=1))
    step(dict(core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0x80401234))
    step(dict(core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0x80401234))
    step(dict(core_pc=0x80401234, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0))
    step(dict(core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0))
    step(dict(core_pc=0x80401234, wvalid=1, wdata=7), dict(wready=1))
    step(dict(core_pc=0x80401234, awvalid=1, awaddr=20, awid=5), dict(awready=1))
    step(dict(core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, wvalid=1, wdata=4), dict(wready=1))
    step(dict(core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_pc=0x80401234), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_pc=0x80401234, wvalid=1, wdata=6), dict(wready=1))
    step(dict(core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_pc=0x80401234), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Halt the processor and acknowledge its completion interrupt.
    step(dict(core_pc=0x80401234, wvalid=1, wdata=1), dict(wready=1))
    step(dict(core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=1))
    step(dict(core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1, dbg_req_addr=0,
        dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=6))
    step(dict(core_halted=1, core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=6))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=4), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=4, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Hold a write request with its original payload while updating staging registers.
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=0x1020408), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=8, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=0xdeadbeef), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=12, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=5), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=0x2222aaaa), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=8, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=0xbadcafe), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=12, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=3), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=5, dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=5,
        dbg_req_addr=0x1020408, dbg_req_wdata=0xdeadbeef, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=6))
    step(dict(core_halted=1, core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=6))

    # Read the processor, then keep the last successful result after an error.
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=4), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_rdata=0x1234fedc),
        dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, arvalid=1, araddr=16, arid=6), dict(arready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=0xffffffff), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=16, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=2, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=4), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=4,
        dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1,
        dbg_rsp_rdata=0xffffffff), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=10))
    step(dict(core_halted=1, core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=10))
    step(dict(core_halted=1, core_pc=0x80401234, arvalid=1, araddr=16, arid=6), dict(arready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=0x1234fedc))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=4), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=4, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=1))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=8), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awaddr=4, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))

    # Step once and resume execution.
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=3), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=3, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=3,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc=0x80401234, wvalid=1, wdata=2), dict(wready=1))
    step(dict(core_halted=1, core_pc=0x80401234, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=2,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc=0x80401234, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc=0x80401234, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_pc=0x80401234), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=4))
    step(dict(core_pc=0x80401234, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=4))

    # Trigger a breakpoint and clear its interrupt with a status write.
    step(dict(core_pc=0x80401234, wvalid=1, wdata=4), dict(wready=1))
    step(dict(core_pc=0x80401234, awvalid=1, awaddr=20, awid=5), dict(awready=1))
    step(dict(core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, wvalid=1, wdata=0x80100010), dict(wready=1))
    step(dict(core_pc=0x80401234, awvalid=1, awaddr=24, awid=5), dict(awready=1))
    step(dict(core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, wvalid=1, wdata=1), dict(wready=1))
    step(dict(core_pc=0x80401234, awvalid=1, awaddr=28, awid=5), dict(awready=1))
    step(dict(core_pc=0x80401234), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc=0x80401234, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=17))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=4, arid=6),
        dict(arready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1,
        rresp=0, rid=6, rdata=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, wvalid=1, wdata=16), dict(wready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, awvalid=1, awaddr=4, awid=5),
        dict(awready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=32, arid=6),
        dict(arready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=0x80100010))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1,
        rresp=0, rid=6, rdata=0x80100010))

    # Resume with the same program counter and check that the hit does not repeat.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, wvalid=1, wdata=2), dict(wready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=2, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0, irq=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=4, arid=6), dict(arready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6, rdata=4))
    step(dict(core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=4))

    # Queue a breakpoint while a step command is outstanding.
    step(dict(core_pc_valid=1, core_pc=0x80100010, wvalid=1, wdata=1), dict(wready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_pc_valid=1, core_pc=0x80100010), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc_valid=1, core_pc=0x80100010, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1), dict(dbg_req_valid=1,
        dbg_req_op=1, dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1, dbg_req_op=1,
        dbg_req_addr=0, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0, dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, wvalid=1, wdata=3), dict(wready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, bready=1), dict(bvalid=1, bresp=0, bid=5))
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
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=4, arid=6),
        dict(arready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=22))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1,
        rresp=0, rid=6, rdata=22))

    # Reset a pending read and check cleared registers and the address limit.
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, wvalid=1, wdata=4), dict(wready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, awvalid=1, awid=5), dict(awready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, bready=1), dict(bvalid=1, bresp=0, bid=5))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_rsp_valid=1, dbg_rsp_error=1),
        dict(dbg_req_valid=1, dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=1,
        dbg_req_op=4, dbg_req_addr=0x2222aaaa, dbg_req_wdata=0, dbg_rsp_ready=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, dbg_req_ready=1), dict(dbg_req_valid=0,
        dbg_rsp_ready=1))
    step(dict(aresetn=0, core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(irq=0, dbg_rsp_ready=0,
        dbg_req_valid=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(dbg_req_valid=0, dbg_rsp_ready=0,
        irq=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=16, arid=6),
        dict(arready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1,
        rresp=0, rid=6, rdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=28, arid=6),
        dict(arready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1,
        rresp=0, rid=6, rdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=4, arid=6),
        dict(arready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=0, rid=6,
        rdata=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1,
        rresp=0, rid=6, rdata=2))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, arvalid=1, araddr=36, arid=6),
        dict(arready=1))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010), dict(rvalid=1, rlast=1, rresp=3, rid=6,
        rdata=0))
    step(dict(core_halted=1, core_pc_valid=1, core_pc=0x80100010, rready=1), dict(rvalid=1, rlast=1,
        rresp=3, rid=6, rdata=0))

    print(f"AXI4 DBG passed {cycle} cycles.")


if __name__ == "__main__":
    main()
