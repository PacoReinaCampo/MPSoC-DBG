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

"""Cycle-based on-chip debugger with the HDL register map.

Drive the processor state and its request/response handshake on every bus tick.
The returned bus and debug outputs are sampled before the simulated clock edge.
Reset the debug peer together with this model to discard outstanding commands.
"""

from enum import IntEnum


class Register(IntEnum):
    """Offsets in bytes from the bus base address."""

    COMMAND = 0
    STATUS = 4
    ADDR = 8
    WDATA = 12
    RDATA = 16
    IRQ_ENABLE = 20
    BREAK_ADDR = 24
    BREAK_CTRL = 28
    PC = 32


class Opcode(IntEnum):
    HALT = 1
    RESUME = 2
    STEP = 3
    READ = 4
    WRITE = 5


class Phase(IntEnum):
    IDLE = 0
    REQUEST = 1
    RESPONSE = 2


class BusAccessError(Exception):
    """Distinguish an unmapped address from a rejected register access."""

    def __init__(self, message, decode=False):
        super().__init__(message)
        self.decode = decode


class Debugger:
    """One outstanding debug command and one instruction-address breakpoint."""

    def __init__(self):
        self.reset()

    def reset(self):
        self.address_stage = self.data_stage = self.read_data = 0
        self.break_addr = self.last_pc = self.irq_enable = 0
        self.break_enabled = self.break_seen = self.break_pending = self.break_hit = False
        self.done = self.failed = False
        self.phase = Phase.IDLE
        self.opcode = self.request_addr = self.request_data = 0

    @property
    def irq(self):
        flags = int(self.done) | (int(self.failed) << 1) | (int(self.break_hit) << 2)
        return bool(self.irq_enable & flags)

    def read_reg(self, reg, halted):
        # STATUS bits 0 through 4 are busy, halted, done, error, and breakpoint hit.
        status = (int(self.phase != Phase.IDLE) | (int(halted) << 1) | (int(self.done) << 2)
                  | (int(self.failed) << 3) | (int(self.break_hit) << 4))
        return {
            Register.COMMAND: 0,
            Register.STATUS: status,
            Register.ADDR: self.address_stage,
            Register.WDATA: self.data_stage,
            Register.RDATA: self.read_data,
            Register.IRQ_ENABLE: self.irq_enable,
            Register.BREAK_ADDR: self.break_addr,
            Register.BREAK_CTRL: int(self.break_enabled),
            Register.PC: self.last_pc,
        }[reg]

    def write_reg(self, reg, data, mask, halted):
        # Merge enabled lanes. STATUS uses write-one-to-clear for its sticky bits.
        value = (self.read_reg(reg, halted) & ~mask) | (data & mask)
        if reg == Register.COMMAND:
            command = value & 255
            if command:
                # HALT requires a running core. All other commands require a halted core.
                if self.phase != Phase.IDLE or command > Opcode.WRITE or halted == (command == Opcode.HALT):
                    raise BusAccessError('Command is unsupported, busy, or invalid for the target state')
                self._start(command)
        elif reg == Register.STATUS:
            clear = data & mask
            self.done = self.done and not bool(clear & 4)
            self.failed = self.failed and not bool(clear & 8)
            self.break_hit = self.break_hit and not bool(clear & 16)
        elif reg == Register.ADDR:
            self.address_stage = value
        elif reg == Register.WDATA:
            self.data_stage = value
        elif reg == Register.IRQ_ENABLE:
            self.irq_enable = value & 7
        elif reg == Register.BREAK_ADDR:
            if value != self.break_addr:
                self.break_seen = self.break_pending = False
            self.break_addr = value
        elif reg == Register.BREAK_CTRL:
            self.break_enabled = bool(value & 1)
        else:
            raise BusAccessError('Read-only debug register')

    def _start(self, command):
        # Capture the complete payload before the request can be stalled by the target.
        self.phase = Phase.REQUEST
        self.opcode = command
        self.done = self.failed = False
        self.request_addr = self.address_stage if command in (Opcode.READ, Opcode.WRITE) else 0
        self.request_data = self.data_stage if command == Opcode.WRITE else 0

    def outputs(self):
        request = self.phase == Phase.REQUEST
        return dict(
            irq=self.irq,
            dbg_req_valid=request,
            dbg_req_op=self.opcode if request else 0,
            dbg_req_addr=self.request_addr if request else 0,
            dbg_req_wdata=self.request_data if request else 0,
            dbg_rsp_ready=self.phase == Phase.RESPONSE,
        )

    def advance(self, out, halted, pc_valid, pc, ready, valid, data, error):
        # Advance from pre-edge handshakes, so a new command cannot be accepted early.
        if pc_valid:
            self.last_pc = pc
        if out['dbg_req_valid'] and ready:
            self.phase = Phase.RESPONSE
        elif out['dbg_rsp_ready'] and valid:
            self.phase = Phase.IDLE
            self.failed = bool(error)
            self.done = not self.failed
            if self.done and self.opcode == Opcode.READ:
                self.read_data = data

        # Queue a halt for a new match while running and clear it if the core is already halted.
        # A held match does not retrigger, and a host command has priority over a queued halt.
        match = self.break_enabled and bool(pc_valid) and pc == self.break_addr
        if not halted and match and not self.break_seen:
            self.break_hit = self.break_pending = True
        self.break_seen = match
        if halted or not self.break_enabled:
            self.break_pending = False
        elif not out['dbg_req_valid'] and not out['dbg_rsp_ready'] and self.phase == Phase.IDLE and self.break_pending:
            self.break_pending = False
            self._start(Opcode.HALT)


class DBGBus:
    """Shared address decoding and little-endian byte lane operations."""

    def __init__(self, base_addr=0):
        if not isinstance(base_addr, int) or not 0 <= base_addr <= 0xFFFFFFDC or base_addr % 4:
            raise ValueError('The 36-byte debug window must be aligned and fit in the address space')
        self.base_addr = base_addr
        self.dbg = Debugger()
        self._core_halted = False

    def reset_core(self):
        self.dbg.reset()

    def decode(self, address):
        if not isinstance(address, int) or not self.base_addr <= address < self.base_addr + 36:
            raise BusAccessError('Unmapped debug register address', decode=True)
        return Register((address - self.base_addr) & ~3)

    @staticmethod
    def lanes(address, size):
        """Select natural byte lanes for a 1-, 2-, or 4-byte transfer."""
        if (not isinstance(size, int) or size not in (0, 1, 2) or not isinstance(address, int)
                or not 0 <= address <= 0xFFFFFFFF or address % (1 << size)):
            raise BusAccessError('Unsupported transfer size or alignment')
        return ((1 << (1 << size)) - 1) << (address & 3)

    @staticmethod
    def byte_mask(strobe):
        if not isinstance(strobe, int) or not 0 <= strobe <= 15:
            raise BusAccessError('Invalid byte enable')
        return sum(0xFF << (8 * lane) for lane in range(4) if strobe & (1 << lane))

    def read_word(self, address, lanes=15):
        return self.dbg.read_reg(self.decode(address), self._core_halted) & self.byte_mask(lanes)

    def write_word(self, address, data, strobe=15):
        reg = self.decode(address)
        if not isinstance(data, int) or not 0 <= data <= 0xFFFFFFFF:
            raise BusAccessError('Invalid write data')
        mask = self.byte_mask(strobe)
        if mask:
            self.dbg.write_reg(reg, data, mask, self._core_halted)


OKAY, SLVERR, DECERR = 0, 2, 3
FIXED, INCR, WRAP = 0, 1, 2


class DBGAXI4(DBGBus):
    # Initialize the debugger and the AXI4 interface state.
    def __init__(self, base_addr=0, id_width=4):
        super().__init__(base_addr)
        if not isinstance(id_width, int) or not 1 <= id_width <= 16:
            raise ValueError('AXI ID width must be between 1 and 16')
        self.id_width = id_width
        self._clear()

    # Discard outstanding AXI4 channel state on reset.
    def _clear(self):
        self.aw = self.ar = self.w = self.b = self.r = None

    # Validate the burst and compute beat addresses without crossing a 4 KiB boundary.
    def _burst(self, address, length, size, burst, ident, lock):
        count = length + 1
        valid = (0 <= length <= 255 and size in (0, 1, 2) and 0 <= address <= 0xFFFFFFFF
                 and not address % (1 << size) and burst in (FIXED, INCR, WRAP)
                 and not lock and 0 <= ident < 1 << self.id_width
                 and (burst != FIXED or count <= 16)
                 and (burst != WRAP or count in (2, 4, 8, 16)))
        addresses = []
        if valid:
            step = 1 << size
            boundary = address // (count * step) * (count * step)
            for i in range(count):
                a = address if burst == FIXED else address + i * step
                if burst == WRAP:
                    a = boundary + (a - boundary) % (count * step)
                addresses.append(a)
            valid = all(a // 4096 == address // 4096 and
                        (a + step - 1) // 4096 == address // 4096 for a in addresses)
        return dict(addresses=addresses if valid else [], count=max(1, min(count, 256)), index=0,
                    size=size, ident=ident, resp=OKAY if valid else SLVERR)

    # Translate an address decode or register access failure to an AXI4 response.
    @staticmethod
    def _error(exc):
        return DECERR if exc.decode else SLVERR

    # Buffer independent address and data handshakes and hold B and R responses under backpressure.
    def tick(
        self,
        *,
        awvalid=False,
        awaddr=0,
        awlen=0,
        awsize=2,
        awburst=INCR,
        awid=0,
        awlock=0,
        awcache=0,
        awprot=0,
        awqos=0,
        awregion=0,
        wvalid=False,
        wdata=0,
        wstrb=15,
        wlast=True,
        bready=False,
        arvalid=False,
        araddr=0,
        arlen=0,
        arsize=2,
        arburst=INCR,
        arid=0,
        arlock=0,
        arcache=0,
        arprot=0,
        arqos=0,
        arregion=0,
        rready=False,
        aresetn=True,
        core_halted=False,
        core_pc_valid=False,
        core_pc=0,
        dbg_req_ready=False,
        dbg_rsp_valid=False,
        dbg_rsp_rdata=0,
        dbg_rsp_error=False,
    ):
        self._core_halted = bool(core_halted)
        if not aresetn:
            self._clear()
            self.reset_core()
        out = dict(awready=bool(aresetn and self.aw is None and self.b is None),
                   wready=bool(aresetn and self.w is None and self.b is None),
                   arready=bool(aresetn and self.ar is None and self.r is None),
                   bvalid=self.b is not None, bid=self.b[0] if self.b else 0,
                   bresp=self.b[1] if self.b else OKAY,
                   rvalid=self.r is not None, rid=self.r[0] if self.r else 0,
                   rdata=self.r[1] if self.r else 0, rresp=self.r[2] if self.r else OKAY,
                   rlast=self.r[3] if self.r else False)
        out.update(self.dbg.outputs())
        if not aresetn:
            return out
        if out['bvalid'] and bready:
            self.b = None
        if out['rvalid'] and rready:
            if self.r[3]:
                self.ar = None
            self.r = None
        if awvalid and out['awready']:
            self.aw = self._burst(awaddr, awlen, awsize, awburst, awid, awlock)
        if wvalid and out['wready']:
            self.w = (wdata, wstrb, bool(wlast))
        if arvalid and out['arready']:
            self.ar = self._burst(araddr, arlen, arsize, arburst, arid, arlock)
        # CACHE, PROT, QOS, and REGION do not affect this register window.
        # An elastic W buffer permits data to arrive before its address.
        if self.aw is not None and self.w is not None:
            t = self.aw
            data, strobe, last = self.w
            expected = t['index'] == t['count'] - 1
            if last != expected:
                t['resp'] = max(t['resp'], SLVERR)
            elif t['addresses']:
                a = t['addresses'][t['index']]
                try:
                    if strobe & ~self.lanes(a, t['size']):
                        raise BusAccessError('Strobe outside transfer lanes')
                    self.write_word(a, data, strobe)
                except BusAccessError as exc:
                    t['resp'] = max(t['resp'], self._error(exc))
            self.w = None
            t['index'] += 1
            # Early WLAST is a malformed master transaction; terminate defensively.
            if expected or last:
                self.b = (t['ident'], t['resp'])
                self.aw = None
        elif self.ar is not None and self.r is None:
            t = self.ar
            data, resp = 0, t['resp']
            if t['addresses']:
                a = t['addresses'][t['index']]
                try:
                    data = self.read_word(a, self.lanes(a, t['size']))
                except BusAccessError as exc:
                    resp = self._error(exc)
            t['index'] += 1
            self.r = (t['ident'], data, resp, t['index'] == t['count'])
        self.dbg.advance(out, bool(core_halted), core_pc_valid, core_pc,
                         dbg_req_ready, dbg_rsp_valid, dbg_rsp_rdata, dbg_rsp_error)
        return out


PeripheralDesign = DBGAXI4
