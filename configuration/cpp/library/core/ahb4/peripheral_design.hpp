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

#ifndef MPSOC_DBG_AHB4_PERIPHERAL_DESIGN_HPP
#define MPSOC_DBG_AHB4_PERIPHERAL_DESIGN_HPP
#include <cstddef>
#include <cstdint>
#include <memory>

namespace mpsoc
{
namespace dbg
{
namespace ahb4
{

enum Status {
    PERIPHERAL_OK = 0,
    PERIPHERAL_ACCESS_ERROR = 2,
    PERIPHERAL_DECODE_ERROR = 3,
    PERIPHERAL_TIMEOUT = 4
};

/* Options supplied when allocating an independent model instance. */
struct Config {
    std::uint32_t base_addr{};
    unsigned wait_states{}, id_width{}, timeout{};
    bool word_addressed{};
};

/* Debug command, status, staged arguments and breakpoint registers. */
enum Register {
    DBG_COMMAND = 0,
    DBG_STATUS = 4,
    DBG_ADDR = 8,
    DBG_WDATA = 12,
    DBG_RDATA = 16,
    DBG_IRQ_ENABLE = 20,
    DBG_BREAK_ADDR = 24,
    DBG_BREAK_CTRL = 28,
    DBG_PC = 32
};

enum DebugOpcode { DBG_HALT = 1, DBG_RESUME = 2, DBG_STEP = 3, DBG_READ = 4, DBG_WRITE = 5 };

/* HTRANS values 2 and 3 select an active address phase.
 * Set hready_valid when HREADY is explicitly driven low or high. */
struct Input {
    bool reset{}, hsel{}, hwrite{}, hready{}, hready_valid{}, hmastlock{};
    std::uint32_t haddr{}, hwdata{};
    unsigned htrans{}, hsize{2}, hburst{}, hprot{};
    bool core_halted{}, core_pc_valid{}, dbg_req_ready{}, dbg_rsp_valid{}, dbg_rsp_error{};
    std::uint32_t core_pc{}, dbg_rsp_rdata{};
};
struct Output {
    bool hreadyout{}, hresp{};
    std::uint32_t hrdata{};

    bool irq{}, dbg_req_valid{}, dbg_rsp_ready{};
    std::uint32_t dbg_req_op{}, dbg_req_addr{}, dbg_req_wdata{};
};

namespace detail
{
struct ModelState;
}

/* An independently owned peripheral and its AHB4 bus state. */
class PeripheralDesign
{
  public:
    static Config defaults() noexcept;

    // Allocate the model and reject invalid configuration with std::invalid_argument.
    explicit PeripheralDesign(const Config &config = defaults());
    ~PeripheralDesign();

    // Sample bus and peripheral outputs, then advance one clock.
    Output tick(const Input &input = Input{});

    // Drive a blocking 1-, 2- or 4-byte transfer with right-justified data.
    // Call while the bus is idle. A failed read leaves value unchanged.
    Status transfer(bool write, std::uint32_t offset, unsigned bytes, std::uint32_t &value);

    // Inspect a word by absolute byte address without side effects or a clock edge.
    Status peek(std::uint32_t address, std::uint32_t &value) const;
    std::uint64_t cycle() const noexcept;

  private:
    std::unique_ptr<detail::ModelState> state_;
};

} // namespace ahb4
} // namespace dbg
} // namespace mpsoc

#endif // MPSOC_DBG_AHB4_PERIPHERAL_DESIGN_HPP
