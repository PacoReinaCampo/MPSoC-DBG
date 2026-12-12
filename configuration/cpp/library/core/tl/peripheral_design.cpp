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


#include "peripheral_design.hpp"

#include <algorithm>
#include <stdexcept>
#include <vector>

namespace mpsoc
{
namespace dbg
{
namespace tl
{

namespace detail
{
struct BusState {

    bool valid, denied, get;
    std::uint32_t data;
    unsigned size, source;
};

enum DebugPhase { DBG_IDLE, DBG_REQUEST, DBG_RESPONSE };
struct CoreState {
    std::uint32_t address, data, result, pc, breakpoint, irq_enable;
    std::uint32_t opcode, request_address, request_data;
    bool halted, enabled, seen, pending, hit, done, failed;
    DebugPhase phase;
};

struct ModelState {
    Config config;
    CoreState core;
    std::vector<BusState> ports;
    std::uint64_t cycle;
    std::uint64_t window;
};

/* Expand four byte enables to the corresponding little-endian data lanes. */
static std::uint32_t byte_mask(unsigned strobe)
{
    std::uint32_t mask = 0;
    for (unsigned lane = 0; lane < 4; ++lane) {
        if (strobe & (1u << lane))
            mask |= UINT32_C(0xff) << (8 * lane);
    }
    return mask;
}

/* Convert a naturally aligned size code into a nonzero byte-lane mask. */
static unsigned lanes(std::uint64_t address, unsigned size)
{
    if (size > 2 || address > UINT32_MAX)
        return 0;
    unsigned bytes = 1u << size;
    if (address & (bytes - 1))
        return 0;
    return ((1u << bytes) - 1) << (address & 3);
}

static bool in_window(const ModelState *m, std::uint32_t address);
static Status drive_transfer(ModelState *m, bool write, std::uint32_t address, unsigned size,
                             unsigned mask, std::uint32_t *value);
static Status read_word(ModelState *m, std::uint32_t address, unsigned strobe, bool commit,
                        std::uint32_t *value);
static Status write_word(ModelState *m, std::uint32_t address, unsigned strobe, std::uint32_t data);

static bool core_init(ModelState *m)
{
    m->window = 36;
    return true;
}

static void core_reset(ModelState *m)
{
    m->core = CoreState{};
}

static Status core_read(ModelState *m, std::uint32_t offset, unsigned strobe, bool commit,
                        std::uint32_t *value)
{
    (void)strobe;
    (void)commit;
    const CoreState *c = &m->core;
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
static void debug_start(CoreState *c, std::uint32_t opcode)
{
    c->phase = DBG_REQUEST;
    c->opcode = opcode;
    c->done = c->failed = false;
    c->request_address = opcode == DBG_READ || opcode == DBG_WRITE ? c->address : 0;
    c->request_data = opcode == DBG_WRITE ? c->data : 0;
}

static Status core_write(ModelState *m, std::uint32_t offset, unsigned strobe, std::uint32_t data)
{
    if (!strobe)
        return PERIPHERAL_OK;
    CoreState *c = &m->core;
    std::uint32_t mask = byte_mask(strobe);
    std::uint32_t old = 0;
    core_read(m, offset, 15, false, &old);
    std::uint32_t value = (old & ~mask) | (data & mask);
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
static void core_before(ModelState *m, const Input *i, Output *o)
{
    CoreState *c = &m->core;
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
static void core_after(ModelState *m, const Input *i, const Output *o)
{
    CoreState *c = &m->core;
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
static void bus_tick(ModelState *m, BusState *s, const Input *i, Output *o)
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
        Status status = PERIPHERAL_ACCESS_ERROR;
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

/* Keep unmapped addresses distinct from access errors for protocols with both codes. */
static bool in_window(const ModelState *m, std::uint32_t address)
{
    return address >= m->config.base_addr && address - m->config.base_addr < m->window;
}

static Status read_word(ModelState *m, std::uint32_t address, unsigned strobe, bool commit,
                        std::uint32_t *value)
{
    *value = 0;
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const std::uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    Status status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    return status;
}

static Status write_word(ModelState *m, std::uint32_t address, unsigned strobe, std::uint32_t data)
{
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const std::uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    return core_write(m, offset, strobe, data);
}

static Output tick(ModelState *m, const Input &i)
{
    const bool reset = i.reset;
    auto *s = &m->ports.front();
    if (reset) {
        std::fill(m->ports.begin(), m->ports.end(), BusState{});
        core_reset(m);
    }
    Output o{};
    core_before(m, &i, &o);
    bus_tick(m, s, &i, &o);
    if (!reset)
        core_after(m, &i, &o);
    ++m->cycle;
    return o;
}

static Status transfer(ModelState *m, bool write, std::uint32_t offset, unsigned bytes,
                       std::uint32_t *value)
{
    if (bytes != 1 && bytes != 2 && bytes != 4)
        return PERIPHERAL_ACCESS_ERROR;
    std::uint64_t address = static_cast<std::uint64_t>(m->config.base_addr) + offset;
    unsigned size = bytes == 4 ? 2 : bytes - 1;
    unsigned mask = lanes(address, size);
    if (!mask || (write && bytes < 4 && *value > ((1u << (8 * bytes)) - 1)))
        return PERIPHERAL_ACCESS_ERROR;

    const unsigned shift = 8 * (address & 3);
    std::uint32_t data = write ? *value << shift : 0;
    Status status =
        drive_transfer(m, write, static_cast<std::uint32_t>(address), size, mask, &data);
    if (status == PERIPHERAL_OK && !write)
        *value = (data & byte_mask(mask)) >> shift;
    return status;
}

static Status drive_transfer(ModelState *m, bool write, std::uint32_t address, unsigned size,
                             unsigned mask, std::uint32_t *value)
{
    Input i{};

    i.a_valid = true;
    i.a_address = address;
    i.a_opcode = write ? 0 : 4;
    i.a_size = size;
    i.a_mask = mask;
    i.a_data = *value;
    i.d_ready = true;
    bool accepted = false;
    for (unsigned cycle = 0; cycle < m->config.timeout; ++cycle) {
        Output o = tick(m, i);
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

} // namespace detail

Config PeripheralDesign::defaults() noexcept
{
    Config options{};
    options.base_addr = 0;
    options.id_width = 4;
    options.timeout = 32;

    return options;
}

PeripheralDesign::PeripheralDesign(const Config &config) : state_(new detail::ModelState{})
{
    auto *m = state_.get();
    m->config = config;
    if (m->config.base_addr % 4 || m->config.id_width < 1 || m->config.id_width > 16 ||
        !m->config.timeout || !detail::core_init(m) ||
        static_cast<std::uint64_t>(m->config.base_addr) + m->window > UINT64_C(0x100000000))
        throw std::invalid_argument("Invalid peripheral configuration");

    m->ports.resize(1);
    detail::core_reset(m);
}

PeripheralDesign::~PeripheralDesign() = default;

Output PeripheralDesign::tick(const Input &input)
{
    return detail::tick(state_.get(), input);
}

Status PeripheralDesign::transfer(bool write, std::uint32_t offset, unsigned bytes,
                                  std::uint32_t &value)
{
    return detail::transfer(state_.get(), write, offset, bytes, &value);
}

Status PeripheralDesign::peek(std::uint32_t address, std::uint32_t &value) const
{
    return detail::read_word(state_.get(), address, 15, false, &value);
}

std::uint64_t PeripheralDesign::cycle() const noexcept
{
    return state_->cycle;
}

} // namespace tl
} // namespace dbg
} // namespace mpsoc
