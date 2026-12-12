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

#ifndef MPSOC_DBG_TL_PERIPHERAL_DESIGN_H
#define MPSOC_DBG_TL_PERIPHERAL_DESIGN_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    PERIPHERAL_OK = 0,
    PERIPHERAL_ACCESS_ERROR = 2,
    PERIPHERAL_DECODE_ERROR = 3,
    PERIPHERAL_TIMEOUT = 4
} peripheral_status;

/* Options supplied when allocating an independent model instance. */
typedef struct {
    uint32_t base_addr;
    unsigned wait_states, id_width, timeout;
    bool word_addressed;

} peripheral_config;

typedef struct peripheral_design peripheral_design;

/* Debug command, status, staged arguments and breakpoint registers. */
enum peripheral_register {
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

enum peripheral_debug_opcode {
    DBG_HALT = 1,
    DBG_RESUME = 2,
    DBG_STEP = 3,
    DBG_READ = 4,
    DBG_WRITE = 5
};

/* TileLink UL A opcodes are 0 (PutFullData), 1 (PutPartialData) and 4 (Get). */
typedef struct {
    bool reset, a_valid, a_corrupt, d_ready;
    uint32_t a_address, a_data;
    unsigned a_opcode, a_param, a_size, a_source, a_mask;
    bool core_halted, core_pc_valid, dbg_req_ready, dbg_rsp_valid, dbg_rsp_error;
    uint32_t core_pc, dbg_rsp_rdata;

} peripheral_input;
typedef struct {
    bool a_ready, d_valid, d_denied, d_corrupt;
    uint32_t d_data;
    unsigned d_opcode, d_param, d_size, d_source, d_sink;

    bool irq, dbg_req_valid, dbg_rsp_ready;
    uint32_t dbg_req_op, dbg_req_addr, dbg_req_wdata;
} peripheral_output;

/* Create a zero-initialized model from validated options. NULL selects defaults. */
peripheral_config peripheral_defaults(void);
peripheral_design *peripheral_create(const peripheral_config *config);
void peripheral_destroy(peripheral_design *model);

/* Return outputs sampled on this cycle and then advance model state. */
peripheral_output peripheral_tick(peripheral_design *model, peripheral_input input);

/* Perform a blocking 1-, 2- or 4-byte bus access with right-justified data. */
peripheral_status peripheral_transfer(peripheral_design *model, bool write, uint32_t offset,
                                      unsigned bytes, uint32_t *value);

/* Inspect a full MMIO word without side effects or advancing the model. */
peripheral_status peripheral_peek(peripheral_design *model, uint32_t address, uint32_t *value);
uint64_t peripheral_cycle(const peripheral_design *model);

#ifdef __cplusplus
}
#endif
#endif /* MPSOC_DBG_TL_PERIPHERAL_DESIGN_H */
