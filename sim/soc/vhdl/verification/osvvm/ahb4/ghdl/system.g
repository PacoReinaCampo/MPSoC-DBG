ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/OsvvmScriptSettingsPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/TextUtilPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/ResolutionPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/NamePkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/OsvvmGlobalPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/VendorCovApiPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/TranscriptPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/AlertLogPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/NameStorePkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/MessageListPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/SortListPkg_int.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/RandomBasePkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/RandomPkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/RandomProcedurePkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/CoveragePkg.vhd
ghdl -a --std=08 --work=osvvm ../../../../../../../verification/osvvm/src/OsvvmScriptSettingsPkg_default.vhd

ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/pkg/peripheral_dbg_pu_pkg.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/pkg/peripheral_dbg_soc_pkg.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/common/peripheral_dbg_soc_dii_channel.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/common/peripheral_dbg_soc_dii_channel_flat.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/or1k/peripheral_dbg_soc_mor1kx_trace_exec.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interfaces/riscv/peripheral_dbg_soc_mriscv_trace_exec.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/buffer/peripheral_dbg_soc_dii_buffer.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/buffer/peripheral_dbg_soc_osd_fifo.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/eventpacket/peripheral_dbg_soc_osd_event_packetization.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/eventpacket/peripheral_dbg_soc_osd_event_packetization_fixedwidth.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess_demux.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/regaccess/peripheral_dbg_soc_osd_regaccess_layer.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/timestamp/peripheral_dbg_soc_osd_timestamp.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/blocks/tracesample/peripheral_dbg_soc_osd_tracesample.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_demux.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_mux_rr.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_mux.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway_demux.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway_mux.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_ring_router_gateway.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_debug_ring.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/interconnect/peripheral_dbg_soc_debug_ring_expand.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/him/peripheral_dbg_soc_osd_him.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/scm/peripheral_dbg_soc_osd_scm.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/ctm/common/peripheral_dbg_soc_osd_ctm.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/ctm/or1k/peripheral_dbg_soc_osd_ctm_mor1kx.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/ctm/riscv/peripheral_dbg_soc_osd_ctm_mriscv.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/stm/common/peripheral_dbg_soc_osd_stm.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/stm/or1k/mor1kx/peripheral_dbg_soc_osd_stm_mor1kx.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/stm/riscv/mriscv/peripheral_dbg_soc_osd_stm_mriscv.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/common/peripheral_dbg_soc_osd_mam.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/ahb4/peripheral_dbg_soc_osd_mam_if_ahb4.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/ahb4/peripheral_dbg_soc_osd_mam_ahb4.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/mam/ahb4/peripheral_dbg_soc_mam_adapter_ahb4.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/dem_uart/peripheral_dbg_soc_osd_dem_uart_16550.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/dem_uart/peripheral_dbg_soc_osd_dem_uart.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/modules/dem_uart/peripheral_dbg_soc_osd_dem_uart_ahb4.vhd
ghdl -a --std=08 ../../../../../../../rtl/soc/vhdl/code/peripheral/top/peripheral_dbg_soc_interface.vhd
ghdl -a --std=08 ../../../../../../../verification/osvvm/soc/vhdl/code/tests/ahb4/peripheral_model.vhd
ghdl -a --std=08 ../../../../../../../verification/osvvm/soc/vhdl/code/tests/ahb4/peripheral_testbench.vhd
