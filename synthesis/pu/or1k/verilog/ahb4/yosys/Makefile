###################################################################################
##                                            __ _      _     _                  ##
##                                           / _(_)    | |   | |                 ##
##                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |                 ##
##               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |                 ##
##              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |                 ##
##               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|                 ##
##                  | |                                                          ##
##                  |_|                                                          ##
##                                                                               ##
##                                                                               ##
##              MPSoC-DBG CPU                                                    ##
##              Synthesis Test Makefile                                          ##
##                                                                               ##
###################################################################################

###################################################################################
##                                                                               ##
## Copyright (c) 2018-2019 by the author(s)                                      ##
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
##   Francisco Javier Reina Campo <pacoreinacampo@queenfield.tech>               ##
##                                                                               ##
###################################################################################

SV2V ?= sv2v
export PATH := $(PATH):$(HOME)/.local/bin

SOURCES = ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_ahb4_biu.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_biu.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_bytefifo.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_crc32.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_jsp_biu.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_jsp_module.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_module.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_module_ahb4.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_status_reg.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_syncflop.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_syncreg.sv \
          ../../../../../../rtl/pu/or1k/verilog/code/peripheral/ahb4/peripheral_dbg_pu_or1k_top.sv

.PHONY: all synthesize clean

all: synthesize

synthesize:
	$(SV2V) -DSYNTHESIS -I../../../../../../rtl/pu/or1k/verilog/code/pkg/ahb4 --top=peripheral_dbg_pu_or1k_top $(SOURCES) > system.v
	yosys -s system.ys

clean:
	rm -f system.v system.edif abc.history
