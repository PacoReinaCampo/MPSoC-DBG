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

// Status is the result of an MMIO or blocking bus transaction.
pub type Status = u32;

pub const STATUS_OK: Status = 0;
pub const STATUS_ACCESS_ERROR: Status = 2;
pub const STATUS_DECODE_ERROR: Status = 3;
pub const STATUS_TIMEOUT: Status = 4;

// Config controls the address window, bus timing, and peripheral capacity.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Config {
    pub base_addr: u32,
    pub wait_states: u32,
    pub id_width: u32,
    pub timeout: u32,
    pub word_addressed: bool,
}

pub const DBG_COMMAND: u32 = 0;
pub const DBG_STATUS: u32 = 4;
pub const DBG_ADDR: u32 = 8;
pub const DBG_WDATA: u32 = 12;
pub const DBG_RDATA: u32 = 16;
pub const DBGIRQ_ENABLE: u32 = 20;
pub const DBG_BREAK_ADDR: u32 = 24;
pub const DBG_BREAK_CTRL: u32 = 28;
pub const DBGPC: u32 = 32;

pub const DBG_HALT: u32 = 1;
pub const DBG_RESUME: u32 = 2;
pub const DBG_STEP: u32 = 3;
pub const DBG_READ: u32 = 4;
pub const DBG_WRITE: u32 = 5;

// Input models hTRANS values 2 and 3 select an active address phase.
// Set HReadyValid when HREADY is explicitly driven low or high.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub struct Input {
    pub reset: bool,
    pub h_sel: bool,
    pub h_write: bool,
    pub h_ready: bool,
    pub h_ready_valid: bool,
    pub h_mast_lock: bool,
    pub h_addr: u32,
    pub hw_data: u32,
    pub h_trans: u32,
    pub h_size: u32,
    pub h_burst: u32,
    pub h_prot: u32,
    pub core_halted: bool,
    pub core_pc_valid: bool,
    pub dbg_req_ready: bool,
    pub dbg_rsp_valid: bool,
    pub dbg_rsp_error: bool,
    pub core_pc: u32,
    pub dbg_rsp_rdata: u32,
}

// Output contains the observed signals for a bus cycle.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub struct Output {
    pub h_ready_out: bool,
    pub h_resp: bool,
    pub hr_data: u32,
    pub irq: bool,
    pub dbg_req_valid: bool,
    pub dbg_rsp_ready: bool,
    pub dbg_req_op: u32,
    pub dbg_req_addr: u32,
    pub dbg_req_wdata: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
struct BusState {
    pending: bool,
    write: bool,
    error_phase: bool,
    addr: u32,
    size: u32,
    wait: u32,
}

type DebugPhase = u32;

pub const DBG_IDLE: u32 = 0;
pub const DBG_REQUEST: u32 = 1;
pub const DBG_RESPONSE: u32 = 2;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
struct CoreState {
    address: u32,
    data: u32,
    result: u32,
    pc: u32,
    breakpoint: u32,
    irq_enable: u32,
    opcode: u32,
    request_address: u32,
    request_data: u32,
    halted: bool,
    enabled: bool,
    seen: bool,
    pending: bool,
    hit: bool,
    done: bool,
    failed: bool,
    phase: DebugPhase,
}

// Model holds the peripheral and bus state.
#[derive(Debug)]
pub struct Model {
    config: Config,
    core: CoreState,
    ports: Vec<BusState>,
    cycle: u64,
    window: u64,
}

// Expand four byte enables to the corresponding little-endian data lanes.
fn byte_mask(strobe: u32) -> u32 {
    let mut mask: u32 = 0;
    for lane in 0..4 {
        if strobe & 1 << lane != 0 {
            mask |= 0xff << 8 * lane;
        }
    }
    mask
}

// Convert a naturally aligned size code into a nonzero byte-lane mask.
fn lanes(address: u64, size: u32) -> u32 {
    if size > 2 || address > 0xffffffff {
        return 0;
    }
    let bytes: u32 = 1 << size;
    if address & (bytes - 1) as u64 != 0 {
        return 0;
    }
    (1 << bytes) - 1 << (address & 3)
}

fn core_reset(m: &mut Model) {
    m.core = CoreState::default();
}

fn core_read(m: &Model, offset: u32, _strobe: u32, _commit: bool, value: &mut u32) -> Status {
    let c = &m.core;
    match offset {
        DBG_COMMAND => {
            *value = 0;
        }
        DBG_STATUS => {
            *value = (bit(c.phase != DBG_IDLE) as isize | (bit(c.halted) as isize) << 1 | (bit(c.done) as isize) << 2 | (bit(c.failed) as isize) << 3 | (bit(c.hit) as isize) << 4) as u32;
        }
        DBG_ADDR => {
            *value = c.address;
        }
        DBG_WDATA => {
            *value = c.data;
        }
        DBG_RDATA => {
            *value = c.result;
        }
        DBGIRQ_ENABLE => {
            *value = c.irq_enable;
        }
        DBG_BREAK_ADDR => {
            *value = c.breakpoint;
        }
        DBG_BREAK_CTRL => {
            *value = bit(c.enabled);
        }
        DBGPC => {
            *value = c.pc;
        }
        _ => {}
    }
    STATUS_OK
}

// Capture arguments once so a stalled request cannot change under the target.
fn debug_start(c: &mut CoreState, opcode: u32) {
    c.phase = DBG_REQUEST;
    c.opcode = opcode;
    c.done = false;
    c.failed = false;
    if opcode == DBG_READ || opcode == DBG_WRITE {
        c.request_address = c.address;
    } else {
        c.request_address = 0;
    }
    if opcode == DBG_WRITE {
        c.request_data = c.data;
    } else {
        c.request_data = 0;
    }
}

fn core_write(m: &mut Model, offset: u32, strobe: u32, data: u32) -> Status {
    if strobe == 0 {
        return STATUS_OK;
    }
    let mask = byte_mask(strobe);
    let mut old: u32 = 0;
    core_read(m, offset, 15, false, &mut old);
    let c = &mut m.core;
    let mut value = old & !mask | data & mask;
    match offset {
        DBG_COMMAND => {
            value &= 255;
            if value != 0 {
                if c.phase != DBG_IDLE || value > DBG_WRITE || c.halted == (value == DBG_HALT) {
                    return STATUS_ACCESS_ERROR;
                }
                debug_start(c, value);
            }
        }
        DBG_STATUS => {
            c.done = c.done && data & mask & 4 == 0;
            c.failed = c.failed && data & mask & 8 == 0;
            c.hit = c.hit && data & mask & 16 == 0;
        }
        DBG_ADDR => {
            c.address = value;
        }
        DBG_WDATA => {
            c.data = value;
        }
        DBGIRQ_ENABLE => {
            c.irq_enable = value & 7;
        }
        DBG_BREAK_ADDR => {
            if value != c.breakpoint {
                c.seen = false;
                c.pending = false;
            }
            c.breakpoint = value;
        }
        DBG_BREAK_CTRL => {
            c.enabled = value & 1 != 0;
        }
        _ => {
            return STATUS_ACCESS_ERROR;
        }
    }
    STATUS_OK
}

// Snapshot the debug request, response readiness and interrupt before the edge.
fn core_before(m: &mut Model, i: &Input, o: &mut Output) {
    let c = &mut m.core;
    c.halted = i.core_halted;
    o.irq = c.irq_enable & (bit(c.done) as isize | (bit(c.failed) as isize) << 1 | (bit(c.hit) as isize) << 2) as u32 != 0;
    o.dbg_req_valid = c.phase == DBG_REQUEST;
    o.dbg_rsp_ready = c.phase == DBG_RESPONSE;
    if o.dbg_req_valid {
        o.dbg_req_op = c.opcode;
        o.dbg_req_addr = c.request_address;
        o.dbg_req_wdata = c.request_data;
    }
}

// Retire handshakes and issue a deferred halt on a newly matched breakpoint.
fn core_after(m: &mut Model, i: &Input, o: &Output) {
    let c = &mut m.core;
    if i.core_pc_valid {
        c.pc = i.core_pc;
    }
    if o.dbg_req_valid && i.dbg_req_ready {
        c.phase = DBG_RESPONSE;
    } else if o.dbg_rsp_ready && i.dbg_rsp_valid {
        c.phase = DBG_IDLE;
        c.failed = i.dbg_rsp_error;
        c.done = !c.failed;
        if c.done && c.opcode == DBG_READ {
            c.result = i.dbg_rsp_rdata;
        }
    }
    let matched = c.enabled && i.core_pc_valid && i.core_pc == c.breakpoint;
    if !c.halted && matched && !c.seen {
        c.hit = true;
        c.pending = true;
    }
    c.seen = matched;
    if c.halted || !c.enabled {
        c.pending = false;
    } else if !o.dbg_req_valid && !o.dbg_rsp_ready && c.phase == DBG_IDLE && c.pending {
        c.pending = false;
        debug_start(c, DBG_HALT);
    }
}

// Retire the current data phase before accepting the next address phase.
fn bus_tick(m: &mut Model, s: &mut BusState, i: &Input, o: &mut Output) {
    o.h_ready_out = true;
    if i.reset {
        return;
    }
    let global_ready = !i.h_ready_valid || i.h_ready;
    if s.pending {
        if s.error_phase {
            o.h_resp = true;
        } else if s.wait != 0 {
            s.wait -= 1;
            o.h_ready_out = false;
        } else {
            let lane_mask = lanes(s.addr as u64, s.size);
            let mut status: Status = STATUS_OK;
            if lane_mask == 0 || !in_window(m, s.addr) {
                status = STATUS_ACCESS_ERROR;
            } else if !s.write {
                status = read_word(m, s.addr, lane_mask, global_ready, &mut o.hr_data);
            } else if global_ready {
                status = write_word(m, s.addr, lane_mask, i.hw_data);
            }
            if status != STATUS_OK {
                o.h_resp = true;
                o.h_ready_out = false;
                s.error_phase = true;
            }
        }
    }
    if o.h_ready_out && global_ready {
        s.pending = i.h_sel && (i.h_trans == 2 || i.h_trans == 3);
        s.error_phase = false;
        if s.pending {
            s.addr = i.h_addr;
            s.size = i.h_size;
            s.write = i.h_write;
            s.wait = m.config.wait_states;
        }
    }
}

// Keep unmapped addresses distinct from access errors for protocols with both codes.
fn in_window(m: &Model, address: u32) -> bool {
    address >= m.config.base_addr && ((address - m.config.base_addr) as u64) < m.window
}

fn read_word(m: &mut Model, address: u32, strobe: u32, commit: bool, value: &mut u32) -> Status {
    *value = 0;
    if !in_window(m, address) {
        return STATUS_DECODE_ERROR;
    }
    if strobe > 15 {
        return STATUS_ACCESS_ERROR;
    }
    let offset = address - m.config.base_addr & !0x3;
    let status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    status
}

fn write_word(m: &mut Model, address: u32, strobe: u32, data: u32) -> Status {
    if !in_window(m, address) {
        return STATUS_DECODE_ERROR;
    }
    if strobe > 15 {
        return STATUS_ACCESS_ERROR;
    }
    let offset = address - m.config.base_addr & !0x3;
    core_write(m, offset, strobe, data)
}

fn drive_transfer(
    m: &mut Model,
    write: bool,
    address: u32,
    size: u32,
    _mask: u32,
    value: &mut u32,
) -> Status {
    let mut i: Input = Input::default();
    i.h_sel = true;
    i.h_trans = 2;
    i.h_size = size;
    i.h_addr = address;
    i.h_write = write;
    m.tick(i);
    i.h_sel = false;
    i.h_trans = 0;
    i.hw_data = *value;
    for _ in 0..m.config.timeout {
        let o = m.tick(i);
        if o.h_ready_out {
            if !write {
                *value = o.hr_data;
            }
            if o.h_resp {
                return STATUS_ACCESS_ERROR;
            }
            return STATUS_OK;
        }
    }
    STATUS_TIMEOUT
}

const ADDRESS_LIMIT: u64 = 4294967296;

// bit encodes a hardware flag in a register or signal word.
fn bit(value: bool) -> u32 {
    if value {
        return 1;
    }
    0
}

impl Default for Config {
    fn default() -> Self {
        Self {
            base_addr: 0,
            wait_states: 0,
            id_width: 4,
            timeout: 32,
            word_addressed: false,
        }
    }
}

impl Model {
    /// Validates the configuration and initializes an independent cycle model.
    pub fn new(c: Config) -> Result<Self, &'static str> {
        if c.base_addr % 4 != 0 || !(1..=16).contains(&c.id_width) || c.timeout == 0 {
            return Err("invalid bus configuration");
        }
        let window = 36;
        if u64::from(c.base_addr) + window > ADDRESS_LIMIT {
            return Err("peripheral window exceeds the bus address space");
        }
        let mut model = Self {
            config: c,
            core: CoreState::default(),
            ports: vec![BusState::default(); 1],
            cycle: 0,
            window,
        };
        core_reset(&mut model);
        Ok(model)
    }

    /// Samples the outputs for one bus cycle, then advances model state.
    pub fn tick(&mut self, input: Input) -> Output {
        if input.reset {
            self.ports.fill(BusState::default());
            core_reset(self);
        }
        let mut state = self.ports[0];
        let mut out = Output::default();
        core_before(self, &input, &mut out);
        bus_tick(self, &mut state, &input, &mut out);
        self.ports[0] = state;
        if !input.reset {
            core_after(self, &input, &out);
        }
        self.cycle = self.cycle.wrapping_add(1);
        out
    }

    /// Returns the number of elapsed model clocks.
    pub fn cycle(&self) -> u64 {
        self.cycle
    }

    /// Reads a right-justified value through the bus at the supplied byte offset.
    pub fn read(&mut self, offset: u32, bytes: u32) -> (u32, Status) {
        let mut value = 0;
        let status = self.transfer(false, offset, bytes, &mut value);
        (value, status)
    }

    /// Writes a right-justified value through the bus at the supplied byte offset.
    pub fn write(&mut self, offset: u32, bytes: u32, mut value: u32) -> Status {
        self.transfer(true, offset, bytes, &mut value)
    }

    /// Inspects a word by absolute byte address without consuming data or advancing the clock.
    pub fn peek(&mut self, address: u32) -> (u32, Status) {
        let mut value = 0;
        let status = read_word(self, address, 15, false, &mut value);
        (value, status)
    }

    fn transfer(&mut self, write: bool, offset: u32, bytes: u32, value: &mut u32) -> Status {
        let size = match bytes {
            1 => 0,
            2 => 1,
            4 => 2,
            _ => return STATUS_ACCESS_ERROR,
        };
        let address = u64::from(self.config.base_addr) + u64::from(offset);
        let mask = lanes(address, size);
        if mask == 0 || (write && bytes < 4 && *value >= (1 << (8 * bytes))) {
            return STATUS_ACCESS_ERROR;
        }
        let shift = 8 * (address & 3);
        let mut data = if write { *value << shift } else { 0 };
        let status = drive_transfer(self, write, address as u32, size, mask, &mut data);
        if status == STATUS_OK && !write {
            *value = (data & byte_mask(mask)) >> shift;
        }
        status
    }
}
