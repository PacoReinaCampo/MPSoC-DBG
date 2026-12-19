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

# Package the AXI4 debug interface and its RTL sources.
set script_dir [file dirname [file normalize [info script]]]
set ip_dir [file normalize $script_dir/../ip]
set rtl_dir [file normalize $script_dir/../../../../../../../rtl]

set sources [list \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_biu.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_bus_module_core.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_bytefifo.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_crc32.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_jsp_module_core.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_module.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_status_reg.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_syncflop.sv \
  $rtl_dir/pu/riscv/verilog/code/core/peripheral_dbg_pu_riscv_syncreg.sv \
  $rtl_dir/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_axi4_biu.sv \
  $rtl_dir/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_jsp_axi4_biu.sv \
  $rtl_dir/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_jsp_module_axi4.sv \
  $rtl_dir/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_module_axi4.sv \
  $rtl_dir/pu/riscv/verilog/code/peripheral/axi4/peripheral_dbg_pu_riscv_top_axi4.sv]
set headers [list $rtl_dir/pu/riscv/verilog/code/pkg/core/peripheral_dbg_pu_riscv_pkg.sv]

file mkdir $ip_dir/src
set top peripheral_dbg_pu_riscv_axi4_verilog

create_project -in_memory -part xc7z020clg484-1
set_property target_language Verilog [current_project]

foreach header $headers {
  file copy -force $header $ip_dir/src
  set file_name [file tail $header]
  add_files -norecurse $ip_dir/src/$file_name
  set_property file_type {Verilog Header} [get_files $file_name]
}
foreach source_file $sources {
  file copy -force $source_file $ip_dir/src
  add_files -norecurse $ip_dir/src/[file tail $source_file]
}
add_files -norecurse $ip_dir/src/peripheral_dbg_pu_riscv_axi4_verilog.v
set_property top $top [current_fileset]
update_compile_order -fileset sources_1

ipx::package_project -root_dir $ip_dir -vendor queenfield.tech -library peripheral -taxonomy /UserIP -force_update_compile_order -force
set core [ipx::current_core]
set_property name $top $core
set_property display_name {MPSoC DBG RISC-V AXI4 (Verilog)} $core
set_property description {JTAG debug interface with a 32-bit AXI4 master and a single-transfer AXI4 serial port slave} $core

# The bus and JSP interfaces issue and accept single transfers.
foreach name {m_axi s_axi} {
  set bus [ipx::get_bus_interfaces $name -of_objects $core]
  set_property value AXI4 [ipx::add_bus_parameter PROTOCOL $bus]
  set_property value 1 [ipx::add_bus_parameter MAX_BURST_LENGTH $bus]
}
set_property value 1 [ipx::add_bus_parameter SUPPORTS_NARROW_BURST [ipx::get_bus_interfaces m_axi -of_objects $core]]

ipx::create_xgui_files $core
ipx::update_checksums $core
ipx::check_integrity $core
ipx::save_core $core
close_project
