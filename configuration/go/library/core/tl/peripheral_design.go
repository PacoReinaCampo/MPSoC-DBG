// Copyright (c) 2020-2024 by the author(s)                                      //
//                                                                               //
// Permission is hereby granted, free of charge, to any person obtaining a copy  //
// of this software and associated documentation files (the "Software"), to deal //
// in the Software without restriction, including without limitation the rights  //
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     //
// copies of the Software, and to permit persons to whom the Software is         //
// furnished to do so, subject to the following conditions:                      //
//                                                                               //
// The above copyright notice and this permission notice shall be included in    //
// all copies or substantial portions of the Software.                           //
//                                                                               //
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    //
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      //
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   //
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        //
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, //
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     //
// THE SOFTWARE.                                                                 //
//                                                                               //
// ============================================================================= //
// Author(s):                                                                    //
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           //
//                                                                               //
///////////////////////////////////////////////////////////////////////////////////

// Package peripheral_design models the DBG peripheral on TL.
package peripheral_design

import "fmt"

// Status is the result of an MMIO or blocking bus transaction.
type Status uint32

const (
	StatusOK          = 0
	StatusAccessError = 2
	StatusDecodeError = 3
	StatusTimeout     = 4
)

// Config controls the address window, bus timing, and peripheral capacity.
type Config struct {
	BaseAddr      uint32
	WaitStates    uint32
	IDWidth       uint32
	Timeout       uint32
	WordAddressed bool
}

// Debug command, status, staged arguments and breakpoint registers.

const (
	DBGCommand   = 0
	DBGStatus    = 4
	DBGAddr      = 8
	DBGWdata     = 12
	DBGRdata     = 16
	DBGIRQEnable = 20
	DBGBreakAddr = 24
	DBGBreakCtrl = 28
	DBGPC        = 32
)

const (
	DBGHalt   = 1
	DBGResume = 2
	DBGStep   = 3
	DBGRead   = 4
	DBGWrite  = 5
)

// Input models tileLink UL A opcodes are 0 (PutFullData), 1 (PutPartialData) and 4 (Get).
type Input struct {
	Reset       bool
	AValid      bool
	ACorrupt    bool
	DReady      bool
	AAddress    uint32
	AData       uint32
	AOpcode     uint32
	AParam      uint32
	ASize       uint32
	ASource     uint32
	AMask       uint32
	CoreHalted  bool
	CorePCValid bool
	DBGReqReady bool
	DBGRspValid bool
	DBGRspError bool
	CorePC      uint32
	DBGRspRdata uint32
}

// Output contains the observed signals for a bus cycle.
type Output struct {
	AReady      bool
	DValid      bool
	DDenied     bool
	DCorrupt    bool
	DData       uint32
	DOpcode     uint32
	DParam      uint32
	DSize       uint32
	DSource     uint32
	DSink       uint32
	IRQ         bool
	DBGReqValid bool
	DBGRspReady bool
	DBGReqOp    uint32
	DBGReqAddr  uint32
	DBGReqWdata uint32
}

type busState struct {
	valid  bool
	denied bool
	get    bool
	data   uint32
	size   uint32
	source uint32
}

type debugPhase int

const (
	DBGIdle     = 0
	DBGRequest  = 1
	DBGResponse = 2
)

type coreState struct {
	address        uint32
	data           uint32
	result         uint32
	pc             uint32
	breakpoint     uint32
	irqEnable      uint32
	opcode         uint32
	requestAddress uint32
	requestData    uint32
	halted         bool
	enabled        bool
	seen           bool
	pending        bool
	hit            bool
	done           bool
	failed         bool
	phase          debugPhase
}

// Model holds the peripheral and bus state.
type Model struct {
	config Config
	core   coreState
	ports  []busState
	cycle  uint64
	window uint64
}

// Expand four byte enables to the corresponding little-endian data lanes.
func byteMask(strobe uint32) uint32 {
	var mask uint32
	for lane := uint32(0); lane < 4; lane++ {
		if strobe&(1<<lane) != 0 {
			mask |= 0xff << (8 * lane)
		}
	}
	return mask
}

// Convert a naturally aligned size code into a nonzero byte-lane mask.
func lanes(address uint64, size uint32) uint32 {
	if size > 2 || address > 0xffffffff {
		return 0
	}
	var bytes uint32 = 1 << size
	if address&uint64(bytes-1) != 0 {
		return 0
	}
	return (1<<bytes - 1) << (address & 3)
}

func coreInit(m *Model) bool {
	m.window = 36
	return true
}

func coreReset(m *Model) {
	m.core = coreState{}
}

func coreRead(m *Model, offset uint32, strobe uint32, commit bool, value *uint32) Status {

	c := &m.core
	switch offset {
	case DBGCommand:
		*value = 0
	case DBGStatus:
		*value = uint32(int(bit(c.phase != DBGIdle)) | int(bit(c.halted))<<1 | int(bit(c.done))<<2 | int(bit(c.failed))<<3 | int(bit(c.hit))<<4)
	case DBGAddr:
		*value = c.address
	case DBGWdata:
		*value = c.data
	case DBGRdata:
		*value = c.result
	case DBGIRQEnable:
		*value = c.irqEnable
	case DBGBreakAddr:
		*value = c.breakpoint
	case DBGBreakCtrl:
		*value = bit(c.enabled)
	case DBGPC:
		*value = c.pc
	}
	return StatusOK
}

// Capture arguments once so a stalled request cannot change under the target.
func debugStart(c *coreState, opcode uint32) {
	c.phase = DBGRequest
	c.opcode = opcode
	c.done, c.failed = false, false
	if opcode == DBGRead || opcode == DBGWrite {
		c.requestAddress = c.address
	} else {
		c.requestAddress = 0
	}
	if opcode == DBGWrite {
		c.requestData = c.data
	} else {
		c.requestData = 0
	}
}

func coreWrite(m *Model, offset uint32, strobe uint32, data uint32) Status {
	if strobe == 0 {
		return StatusOK
	}
	c := &m.core
	mask := byteMask(strobe)
	var old uint32
	coreRead(m, offset, 15, false, &old)
	value := old&^mask | data&mask
	switch offset {
	case DBGCommand:
		value &= 255
		if value != 0 {
			if c.phase != DBGIdle || value > DBGWrite || c.halted == (value == DBGHalt) {
				return StatusAccessError
			}
			debugStart(c, value)
		}
	case DBGStatus:
		c.done = c.done && data&mask&4 == 0
		c.failed = c.failed && data&mask&8 == 0
		c.hit = c.hit && data&mask&16 == 0
	case DBGAddr:
		c.address = value
	case DBGWdata:
		c.data = value
	case DBGIRQEnable:
		c.irqEnable = value & 7
	case DBGBreakAddr:
		if value != c.breakpoint {
			c.seen, c.pending = false, false
		}
		c.breakpoint = value
	case DBGBreakCtrl:
		c.enabled = value&1 != 0
	default:
		return StatusAccessError
	}
	return StatusOK
}

// Snapshot the debug request, response readiness and interrupt before the edge.
func coreBefore(m *Model, i *Input, o *Output) {
	c := &m.core
	c.halted = i.CoreHalted
	o.IRQ = c.irqEnable&uint32(int(bit(c.done))|int(bit(c.failed))<<1|int(bit(c.hit))<<2) != 0
	o.DBGReqValid = c.phase == DBGRequest
	o.DBGRspReady = c.phase == DBGResponse
	if o.DBGReqValid {
		o.DBGReqOp = c.opcode
		o.DBGReqAddr = c.requestAddress
		o.DBGReqWdata = c.requestData
	}
}

// Retire handshakes and issue a deferred halt on a newly matched breakpoint.
func coreAfter(m *Model, i *Input, o *Output) {
	c := &m.core
	if i.CorePCValid {
		c.pc = i.CorePC
	}
	if o.DBGReqValid && i.DBGReqReady {
		c.phase = DBGResponse
	} else if o.DBGRspReady && i.DBGRspValid {
		c.phase = DBGIdle
		c.failed = i.DBGRspError
		c.done = !c.failed
		if c.done && c.opcode == DBGRead {
			c.result = i.DBGRspRdata
		}
	}
	match := c.enabled && i.CorePCValid && i.CorePC == c.breakpoint
	if !c.halted && match && !c.seen {
		c.hit, c.pending = true, true
	}
	c.seen = match
	if c.halted || !c.enabled {
		c.pending = false
	} else if !o.DBGReqValid && !o.DBGRspReady && c.phase == DBGIdle && c.pending {
		c.pending = false
		debugStart(c, DBGHalt)
	}
}

// Keep the D response stable until the initiator accepts it.
func busTick(m *Model, s *busState, i *Input, o *Output) {
	if i.Reset {
		return
	}
	o.AReady = !s.valid
	if s.valid {
		o.DValid = true
		if s.get {
			o.DOpcode = 1
		} else {
			o.DOpcode = 0
		}
		o.DSize = s.size
		o.DSource = s.source
		o.DDenied = s.denied
		o.DCorrupt = s.denied && s.get
		o.DData = s.data
		if i.DReady {
			s.valid = false
		}
	}
	if i.AValid && o.AReady {
		laneMask := lanes(uint64(i.AAddress), i.ASize)
		get := i.AOpcode == 4
		full := i.AOpcode == 0
		partial := i.AOpcode == 1
		var status Status = StatusAccessError
		s.data = 0
		if laneMask != 0 && i.AParam == 0 && !i.ACorrupt && i.AMask <= 15 && i.ASource < 1<<m.config.IDWidth && ((get || full) && i.AMask == laneMask || partial && i.AMask&^laneMask == 0) {
			if get {
				status = readWord(m, i.AAddress, laneMask, true, &s.data)
			} else {
				status = writeWord(m, i.AAddress, i.AMask, i.AData)
			}
		}
		s.valid = true
		s.denied = status != StatusOK
		s.get = get
		s.size = i.ASize
		s.source = i.ASource
	}
}

// DefaultConfig returns the reference configuration for this model.
func DefaultConfig() Config {
	var options Config
	options.BaseAddr = 0
	options.IDWidth = 4
	options.Timeout = 32
	return options
}

// Keep unmapped addresses distinct from access errors for protocols with both codes.
func inWindow(m *Model, address uint32) bool {
	return address >= m.config.BaseAddr && uint64(address-m.config.BaseAddr) < m.window
}

func readWord(m *Model, address uint32, strobe uint32, commit bool, value *uint32) Status {
	*value = 0
	if !inWindow(m, address) {
		return StatusDecodeError
	}
	if strobe > 15 {
		return StatusAccessError
	}
	offset := (address - m.config.BaseAddr) &^ uint32(0x3)
	status := coreRead(m, offset, strobe, commit, value)
	*value &= byteMask(strobe)
	return status
}

func writeWord(m *Model, address uint32, strobe uint32, data uint32) Status {
	if !inWindow(m, address) {
		return StatusDecodeError
	}
	if strobe > 15 {
		return StatusAccessError
	}
	offset := (address - m.config.BaseAddr) &^ uint32(0x3)
	return coreWrite(m, offset, strobe, data)
}

// Cycle returns the number of completed model clocks.
func (m *Model) Cycle() uint64 {
	return m.cycle
}

// Tick samples the outputs for the current bus cycle and then advances one clock.
func (m *Model) Tick(i Input) Output {
	reset := i.Reset
	s := &m.ports[0]
	if reset {
		for k := range m.ports {
			m.ports[k] = busState{}
		}
		coreReset(m)
	}
	var o Output
	coreBefore(m, &i, &o)
	busTick(m, s, &i, &o)
	if !reset {
		coreAfter(m, &i, &o)
	}
	m.cycle++
	return o
}

func (m *Model) transfer(write bool, offset uint32, bytes uint32, value *uint32) Status {
	if m == nil || value == nil || bytes != 1 && bytes != 2 && bytes != 4 {
		return StatusAccessError
	}
	address := uint64(m.config.BaseAddr) + uint64(offset)
	var size uint32
	if bytes == 4 {
		size = 2
	} else {
		size = bytes - 1
	}
	mask := lanes(address, size)
	if mask == 0 || write && bytes < 4 && *value > 1<<(8*bytes)-1 {
		return StatusAccessError
	}
	shift := uint32(8 * (address & 3))
	var data uint32
	if write {
		data = *value << shift
	} else {
		data = 0
	}
	status := driveTransfer(m, write, uint32(address), size, mask, &data)
	if status == StatusOK && !write {
		*value = data & byteMask(mask) >> shift
	}
	return status
}

func driveTransfer(m *Model, write bool, address uint32, size uint32, mask uint32, value *uint32) Status {
	var i Input
	i.AValid = true
	i.AAddress = address
	if write {
		i.AOpcode = 0
	} else {
		i.AOpcode = 4
	}
	i.ASize = size
	i.AMask = mask
	i.AData = *value
	i.DReady = true
	accepted := false
	for cycle := uint32(0); cycle < m.config.Timeout; cycle++ {
		o := m.Tick(i)
		if accepted && o.DValid {
			if !write {
				*value = o.DData
			}
			if o.DDenied {
				return StatusAccessError
			}
			return StatusOK
		}
		if o.AReady {
			accepted = true
			i.AValid = false
		}
	}
	return StatusTimeout
}

const addressLimit = 1 << 32

// New validates the configuration and creates an independent model.
func New(c Config) (*Model, error) {
	m := &Model{config: c}
	if c.BaseAddr%4 != 0 || c.IDWidth < 1 || c.IDWidth > 16 || c.Timeout == 0 ||
		!coreInit(m) || uint64(c.BaseAddr)+m.window > addressLimit {
		return nil, fmt.Errorf("invalid DBG/TL configuration")
	}
	m.ports = make([]busState, 1)
	coreReset(m)
	return m, nil
}

// Read performs a blocking bus transfer at a byte offset from the base address.
// Drive the bus with Tick for cycle-level control. Read assumes an idle bus.
func (m *Model) Read(offset uint32, bytes uint32) (uint32, Status) {
	var value uint32
	status := m.transfer(false, offset, bytes, &value)
	return value, status
}

// Write performs a blocking bus transfer with right-justified data.
func (m *Model) Write(offset uint32, bytes uint32, value uint32) Status {
	return m.transfer(true, offset, bytes, &value)
}

// Peek inspects a full MMIO word without side effects or advancing the clock.
func (m *Model) Peek(address uint32) (uint32, Status) {
	var value uint32
	status := readWord(m, address, 15, false, &value)
	return value, status
}

// bit encodes a hardware flag in a register or signal word.
func bit(value bool) uint32 {
	if value {
		return 1
	}
	return 0
}
