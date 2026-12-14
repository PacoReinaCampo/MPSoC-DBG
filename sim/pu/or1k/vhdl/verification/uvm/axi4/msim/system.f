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
##              Peripheral for MPSoC                                             ##
##              Multi-Processor System on Chip                                   ##
##                                                                               ##
###################################################################################

###################################################################################
##                                                                               ##
## Copyright (c) 2015-2016 by the author(s)                                      ##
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

+incdir+../../../../../../../../verification/uvm/src
+incdir+../../../../../../../../verification/uvm/pu/or1k/vhdl/code/tests/axi4

../../../../../../../../rtl/pu/or1k/vhdl/code/pkg/axi4/peripheral_dbg_pu_or1k_timescale.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/pkg/axi4/peripheral_dbg_pu_or1k_tap_defines.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/pkg/axi4/peripheral_dbg_pu_or1k_defines_axi4.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/pkg/axi4/peripheral_dbg_pu_or1k_defines.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_syncflop.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_syncreg.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_status_reg.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_crc32.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_bytefifo.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_biu.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_axi4_biu.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_jsp_biu.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_module.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_module_axi4.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_jsp_module.vhd
../../../../../../../../rtl/pu/or1k/vhdl/code/peripheral/axi4/peripheral_dbg_pu_or1k_top.vhd
../../../../../../../../verification/uvm/src/uvm_pkg.sv
../../../../../../../../verification/uvm/pu/or1k/vhdl/code/tests/axi4/tap_top.sv
../../../../../../../../verification/uvm/pu/or1k/vhdl/code/tests/axi4/peripheral_dbg_ram_b3_axi4.sv
../../../../../../../../verification/uvm/pu/or1k/vhdl/code/tests/axi4/peripheral_testbench.sv
