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

#include "peripheral_design.h"

#include <stdlib.h>
#include <string.h>

typedef struct {

    bool valid, denied, get;
    uint32_t data;
    unsigned size, source;
} bus_state;

typedef enum { DBG_IDLE, DBG_REQUEST, DBG_RESPONSE } debug_phase;
typedef struct {
    uint32_t address, data, result, pc, breakpoint, irq_enable;
    uint32_t opcode, request_address, request_data;
    bool halted, enabled, seen, pending, hit, done, failed;
    debug_phase phase;
} core_state;

struct peripheral_design {
    peripheral_config config;
    core_state core;
    bus_state *ports;
    uint64_t cycle;
    uint64_t window;
};

/* Expand four byte enables to the corresponding little-endian data lanes. */
static uint32_t byte_mask(unsigned strobe)
{
    uint32_t mask = 0;
    for (unsigned lane = 0; lane < 4; ++lane) {
        if (strobe & (1u << lane))
            mask |= UINT32_C(0xff) << (8 * lane);
    }
    return mask;
}

/* Convert a naturally aligned size code into a nonzero byte-lane mask. */
static unsigned lanes(uint64_t address, unsigned size)
{
    if (size > 2 || address > UINT32_MAX)
        return 0;
    unsigned bytes = 1u << size;
    if (address & (bytes - 1))
        return 0;
    return ((1u << bytes) - 1) << (address & 3);
}

static bool in_window(const peripheral_design *m, uint32_t address);
static peripheral_status drive_transfer(peripheral_design *m, bool write, uint32_t address,
                                        unsigned size, unsigned mask, uint32_t *value);
static peripheral_status read_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                   bool commit, uint32_t *value);
static peripheral_status write_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                    uint32_t data);

static bool core_init(peripheral_design *m)
{
    m->window = 36;
    return true;
}

static void core_destroy(peripheral_design *m)
{
    (void)m;
}

static void core_reset(peripheral_design *m)
{
    memset(&m->core, 0, sizeof(m->core));
}

static peripheral_status core_read(peripheral_design *m, uint32_t offset, unsigned strobe,
                                   bool commit, uint32_t *value)
{
    (void)strobe;
    (void)commit;
    const core_state *c = &m->core;
    switch (offset) {
    case DBG_COMMAND:
        *value = 0;
        break;
    case DBG_STATUS:
        *value = (c->phase != DBG_IDLE) | (c->halted << 1) | (c->done << 2) | (c->failed << 3) |
                 (c->hit << 4);
        break;
    case DBG_ADDR:
        *value = c->address;
        break;
    case DBG_WDATA:
        *value = c->data;
        break;
    case DBG_RDATA:
        *value = c->result;
        break;
    case DBG_IRQ_ENABLE:
        *value = c->irq_enable;
        break;
    case DBG_BREAK_ADDR:
        *value = c->breakpoint;
        break;
    case DBG_BREAK_CTRL:
        *value = c->enabled;
        break;
    case DBG_PC:
        *value = c->pc;
        break;
    }
    return PERIPHERAL_OK;
}

/* Capture arguments once so a stalled request cannot change under the target. */
static void debug_start(core_state *c, uint32_t opcode)
{
    c->phase = DBG_REQUEST;
    c->opcode = opcode;
    c->done = c->failed = false;
    c->request_address = opcode == DBG_READ || opcode == DBG_WRITE ? c->address : 0;
    c->request_data = opcode == DBG_WRITE ? c->data : 0;
}

static peripheral_status core_write(peripheral_design *m, uint32_t offset, unsigned strobe,
                                    uint32_t data)
{
    if (!strobe)
        return PERIPHERAL_OK;
    core_state *c = &m->core;
    uint32_t mask = byte_mask(strobe);
    uint32_t old = 0;
    core_read(m, offset, 15, false, &old);
    uint32_t value = (old & ~mask) | (data & mask);
    switch (offset) {
    case DBG_COMMAND:
        value &= 255;
        if (value) {
            if (c->phase != DBG_IDLE || value > DBG_WRITE || c->halted == (value == DBG_HALT))
                return PERIPHERAL_ACCESS_ERROR;
            debug_start(c, value);
        }
        break;
    case DBG_STATUS:
        c->done = c->done && !(data & mask & 4);
        c->failed = c->failed && !(data & mask & 8);
        c->hit = c->hit && !(data & mask & 16);
        break;
    case DBG_ADDR:
        c->address = value;
        break;
    case DBG_WDATA:
        c->data = value;
        break;
    case DBG_IRQ_ENABLE:
        c->irq_enable = value & 7;
        break;
    case DBG_BREAK_ADDR:
        if (value != c->breakpoint)
            c->seen = c->pending = false;
        c->breakpoint = value;
        break;
    case DBG_BREAK_CTRL:
        c->enabled = (value & 1) != 0;
        break;
    default:
        return PERIPHERAL_ACCESS_ERROR;
    }
    return PERIPHERAL_OK;
}

/* Snapshot the debug request, response readiness and interrupt before the edge. */
static void core_before(peripheral_design *m, const peripheral_input *i, peripheral_output *o)
{
    core_state *c = &m->core;
    c->halted = i->core_halted;
    o->irq = (c->irq_enable & (c->done | (c->failed << 1) | (c->hit << 2))) != 0;
    o->dbg_req_valid = c->phase == DBG_REQUEST;
    o->dbg_rsp_ready = c->phase == DBG_RESPONSE;
    if (o->dbg_req_valid) {
        o->dbg_req_op = c->opcode;
        o->dbg_req_addr = c->request_address;
        o->dbg_req_wdata = c->request_data;
    }
}

/* Retire handshakes and issue a deferred halt on a newly matched breakpoint. */
static void core_after(peripheral_design *m, const peripheral_input *i, const peripheral_output *o)
{
    core_state *c = &m->core;
    if (i->core_pc_valid)
        c->pc = i->core_pc;
    if (o->dbg_req_valid && i->dbg_req_ready) {
        c->phase = DBG_RESPONSE;
    } else if (o->dbg_rsp_ready && i->dbg_rsp_valid) {
        c->phase = DBG_IDLE;
        c->failed = i->dbg_rsp_error;
        c->done = !c->failed;
        if (c->done && c->opcode == DBG_READ)
            c->result = i->dbg_rsp_rdata;
    }
    const bool match = c->enabled && i->core_pc_valid && i->core_pc == c->breakpoint;
    if (!c->halted && match && !c->seen)
        c->hit = c->pending = true;
    c->seen = match;
    if (c->halted || !c->enabled) {
        c->pending = false;
    } else if (!o->dbg_req_valid && !o->dbg_rsp_ready && c->phase == DBG_IDLE && c->pending) {
        c->pending = false;
        debug_start(c, DBG_HALT);
    }
}

/* Keep the D response stable until the initiator accepts it. */
static void bus_tick(peripheral_design *m, bus_state *s, const peripheral_input *i,
                     peripheral_output *o)
{
    if (i->reset)
        return;
    o->a_ready = !s->valid;
    if (s->valid) {
        o->d_valid = true;
        o->d_opcode = s->get ? 1 : 0;
        o->d_size = s->size;
        o->d_source = s->source;
        o->d_denied = s->denied;
        o->d_corrupt = s->denied && s->get;
        o->d_data = s->data;
        if (i->d_ready)
            s->valid = false;
    }
    if (i->a_valid && o->a_ready) {
        const unsigned select = lanes(i->a_address, i->a_size);
        const bool get = i->a_opcode == 4;
        const bool full = i->a_opcode == 0;
        const bool partial = i->a_opcode == 1;
        peripheral_status status = PERIPHERAL_ACCESS_ERROR;
        s->data = 0;
        if (select && !i->a_param && !i->a_corrupt && i->a_mask <= 15 &&
            i->a_source < (1u << m->config.id_width) &&
            (((get || full) && i->a_mask == select) || (partial && !(i->a_mask & ~select)))) {
            if (get)
                status = read_word(m, i->a_address, select, true, &s->data);
            else
                status = write_word(m, i->a_address, i->a_mask, i->a_data);
        }
        s->valid = true;
        s->denied = status != PERIPHERAL_OK;
        s->get = get;
        s->size = i->a_size;
        s->source = i->a_source;
    }
}

peripheral_config peripheral_defaults(void)
{
    peripheral_config options = {0};
    options.base_addr = 0;
    options.id_width = 4;
    options.timeout = 32;

    return options;
}

peripheral_design *peripheral_create(const peripheral_config *config)
{
    peripheral_design *m = (peripheral_design *)calloc(1, sizeof(*m));
    if (!m)
        return NULL;
    m->config = config ? *config : peripheral_defaults();
    if (m->config.base_addr % 4 || m->config.id_width < 1 || m->config.id_width > 16 ||
        !m->config.timeout || !core_init(m) ||
        (uint64_t)m->config.base_addr + m->window > UINT64_C(0x100000000) ||
        1 > SIZE_MAX / sizeof(*m->ports)) {
        peripheral_destroy(m);
        return NULL;
    }
    m->ports = (bus_state *)calloc(1, sizeof(*m->ports));
    if (!m->ports) {
        peripheral_destroy(m);
        return NULL;
    }
    core_reset(m);
    return m;
}

void peripheral_destroy(peripheral_design *m)
{
    if (m) {
        core_destroy(m);
        free(m->ports);
        free(m);
    }
}

/* Keep unmapped addresses distinct from access errors for protocols with both codes. */
static bool in_window(const peripheral_design *m, uint32_t address)
{
    return address >= m->config.base_addr && address - m->config.base_addr < m->window;
}

static peripheral_status read_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                   bool commit, uint32_t *value)
{
    *value = 0;
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    peripheral_status status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    return status;
}

static peripheral_status write_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                    uint32_t data)
{
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    return core_write(m, offset, strobe, data);
}

peripheral_status peripheral_peek(peripheral_design *m, uint32_t address, uint32_t *value)
{
    if (!m || !value)
        return PERIPHERAL_ACCESS_ERROR;
    return read_word(m, address, 15, false, value);
}

uint64_t peripheral_cycle(const peripheral_design *m)
{
    return m->cycle;
}

peripheral_output peripheral_tick(peripheral_design *m, peripheral_input i)
{
    const bool reset = i.reset;
    bus_state *s = m->ports;
    if (reset) {
        memset(s, 0, 1 * sizeof(*s));
        core_reset(m);
    }
    peripheral_output o = {0};
    core_before(m, &i, &o);
    bus_tick(m, s, &i, &o);
    if (!reset)
        core_after(m, &i, &o);
    ++m->cycle;
    return o;
}

peripheral_status peripheral_transfer(peripheral_design *m, bool write, uint32_t offset,
                                      unsigned bytes, uint32_t *value)
{
    if (!m || !value || (bytes != 1 && bytes != 2 && bytes != 4))
        return PERIPHERAL_ACCESS_ERROR;
    uint64_t address = (uint64_t)m->config.base_addr + offset;
    unsigned size = bytes == 4 ? 2 : bytes - 1;
    unsigned mask = lanes(address, size);
    if (!mask || (write && bytes < 4 && *value > ((1u << (8 * bytes)) - 1)))
        return PERIPHERAL_ACCESS_ERROR;

    const unsigned shift = 8 * (address & 3);
    uint32_t data = write ? *value << shift : 0;
    peripheral_status status = drive_transfer(m, write, (uint32_t)address, size, mask, &data);
    if (status == PERIPHERAL_OK && !write)
        *value = (data & byte_mask(mask)) >> shift;
    return status;
}

static peripheral_status drive_transfer(peripheral_design *m, bool write, uint32_t address,
                                        unsigned size, unsigned mask, uint32_t *value)
{
    peripheral_input i = {0};

    i.a_valid = true;
    i.a_address = address;
    i.a_opcode = write ? 0 : 4;
    i.a_size = size;
    i.a_mask = mask;
    i.a_data = *value;
    i.d_ready = true;
    bool accepted = false;
    for (unsigned cycle = 0; cycle < m->config.timeout; ++cycle) {
        peripheral_output o = peripheral_tick(m, i);
        if (accepted && o.d_valid) {
            if (!write)
                *value = o.d_data;
            return o.d_denied ? PERIPHERAL_ACCESS_ERROR : PERIPHERAL_OK;
        }
        if (o.a_ready) {
            accepted = true;
            i.a_valid = false;
        }
    }
    return PERIPHERAL_TIMEOUT;
}
