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

set sources [list \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_biu.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_bus_module_core.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_bytefifo.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_crc32.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_jsp_module_core.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_module.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_status_reg.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_syncflop.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_syncreg.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_axi4_biu.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_jsp_axi4_biu.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_jsp_module_axi4.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_module_axi4.sv \
  ../../../../../../rtl/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_top_axi4.sv]

set include_dir ../../../../../../rtl/pu/riscv/verilog/code/pkg/core
read_verilog -sv $sources
set headers [list $include_dir/peripheral_dbg_pu_riscv_pkg.sv]
read_verilog ../ip/src/peripheral_dbg_pu_riscv_axi4_verilog.v
read_xdc system.xdc

synth_design -part xc7z020clg484-1 -mode out_of_context -include_dirs $include_dir -top peripheral_dbg_pu_riscv_axi4_verilog

opt_design
place_design
route_design

report_utilization -file utilization.rpt
report_timing_summary -file timing.rpt

write_edif -force system.edif
write_checkpoint -force system.dcp

close_project
source package.tcl
