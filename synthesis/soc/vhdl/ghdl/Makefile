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

GHDL ?= ghdl
PYTHON ?= python3

SOURCES = ../../../../rtl/soc/vhdl/code/pkg/peripheral_dbg_soc_pkg.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/interfaces/common/peripheral_dbg_soc_dii_channel.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/blocks/buffer/peripheral_dbg_soc_dii_buffer.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_mux.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_mux_rr.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway_mux.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway_demux.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess_demux.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess_layer.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/modules/him/peripheral_dbg_soc_osd_him.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/modules/scm/peripheral_dbg_soc_osd_scm.vhd \
          ../../../../rtl/soc/vhdl/code/peripheral/top/peripheral_dbg_soc_interface.vhd

.PHONY: all synthesize clean

all: synthesize

synthesize:
	$(GHDL) --synth --std=08 $(SOURCES) -e peripheral_dbg_soc_interface > system.vhd
	$(PYTHON) ghdl.py "$(GHDL)" peripheral_dbg_soc_interface ../../../../rtl/soc/vhdl/code/pkg/peripheral_dbg_soc_pkg.vhd ../../../../rtl/soc/vhdl/code/peripheral/interfaces/common/peripheral_dbg_soc_dii_channel.vhd

clean:
	rm -f system.vhd
