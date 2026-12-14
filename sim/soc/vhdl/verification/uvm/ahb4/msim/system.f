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

+incdir+../../../../../../../verification/uvm/src
+incdir+../../../../../../../verification/uvm/soc/vhdl/code/tests/ahb4

../../../../../../../rtl/soc/vhdl/code/pkg/peripheral_dbg_pu_pkg.vhd
../../../../../../../rtl/soc/vhdl/code/pkg/peripheral_dbg_soc_pkg.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/common/peripheral_dbg_soc_dii_channel.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/common/peripheral_dbg_soc_dii_channel_flat.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/or1k/peripheral_dbg_soc_mor1kx_trace_exec.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/riscv/peripheral_dbg_soc_mriscv_trace_exec.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/buffer/peripheral_dbg_soc_dii_buffer.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/buffer/peripheral_dbg_soc_osd_fifo.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/eventpacket/peripheral_dbg_soc_osd_event_packetization.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/eventpacket/peripheral_dbg_soc_osd_event_packetization_fixedwidth.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess_demux.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess_layer.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/timestamp/peripheral_dbg_soc_osd_timestamp.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/tracesample/peripheral_dbg_soc_osd_tracesample.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_demux.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_mux_rr.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_mux.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway_demux.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway_mux.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_debug_ring.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_debug_ring_expand.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/him/peripheral_dbg_soc_osd_him.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/scm/peripheral_dbg_soc_osd_scm.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/ctm/common/peripheral_dbg_soc_osd_ctm.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/ctm/or1k/peripheral_dbg_soc_osd_ctm_mor1kx.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/ctm/riscv/peripheral_dbg_soc_osd_ctm_mriscv.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/stm/common/peripheral_dbg_soc_osd_stm.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/stm/or1k/mor1kx/peripheral_dbg_soc_osd_stm_mor1kx.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/stm/riscv/mriscv/peripheral_dbg_soc_osd_stm_mriscv.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/common/peripheral_dbg_soc_osd_mam.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/ahb4/peripheral_dbg_soc_osd_mam_if_ahb4.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/ahb4/peripheral_dbg_soc_osd_mam_ahb4.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/ahb4/peripheral_dbg_soc_mam_adapter_ahb4.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/dem_uart/peripheral_dbg_soc_osd_dem_uart_16550.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/dem_uart/peripheral_dbg_soc_osd_dem_uart.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/modules/dem_uart/peripheral_dbg_soc_osd_dem_uart_ahb4.vhd
../../../../../../../rtl/soc/vhdl/code/peripheral/top/peripheral_dbg_soc_interface.vhd
../../../../../../../verification/uvm/src/uvm_pkg.sv
../../../../../../../verification/uvm/soc/vhdl/code/tests/ahb4/peripheral_dbg_ram_b3_ahb4.sv
../../../../../../../verification/uvm/soc/vhdl/code/tests/ahb4/peripheral_testbench.sv
