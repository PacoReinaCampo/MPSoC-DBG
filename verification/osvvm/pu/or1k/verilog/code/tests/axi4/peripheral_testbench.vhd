--------------------------------------------------------------------------------
--                                            __ _      _     _               --
--                                           / _(_)    | |   | |              --
--                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |              --
--               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |              --
--              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |              --
--               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|              --
--                  | |                                                       --
--                  |_|                                                       --
--                                                                            --
--                                                                            --
--              MPSoC-RISCV CPU                                               --
--              Debug Interface                                               --
--              PU-OR1K                                                       --
--              AMBA4 AXI4 Bus Interface                                      --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2018-2025 by the author(s)
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in
-- all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
-- THE SOFTWARE.
--
--------------------------------------------------------------------------------
-- Author(s):
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use std.env.all;

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Verify JTAG debug accesses using the AXI4 memory model.

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

-- Drive reset, generate the system clock and check the JTAG debug path.

architecture test of peripheral_osvvm_testbench is

  -- System clock and reset signals.
  signal sys_clock  : std_logic := '0';
  signal sys_reset  : std_logic := '1';
  signal sys_resetn : std_logic;

  -- Scan clock, mode and serial data at the test access port.
  signal tck_pad_i : std_logic := '0';
  signal tms_pad_i : std_logic := '1';
  signal tdi_pad_i : std_logic := '0';
  signal tdo_pad_o : std_logic;

  -- Internal data register controls and debug scan path.
  signal jtag_tap_tdo        : std_logic;
  signal jtag_tap_shift_dr   : std_logic;
  signal jtag_tap_pause_dr   : std_logic;
  signal jtag_tap_update_dr  : std_logic;
  signal jtag_tap_capture_dr : std_logic;
  signal dbg_if_tdo          : std_logic;
  signal dbg_if_select       : std_logic;

  -- AXI4 memory requests and responses.
  signal axi4_awid    : std_logic_vector(3 downto 0);
  signal axi4_awcache : std_logic_vector(3 downto 0);
  signal axi4_awqos   : std_logic_vector(3 downto 0);
  signal axi4_wstrb   : std_logic_vector(3 downto 0);
  signal axi4_bid     : std_logic_vector(3 downto 0);
  signal axi4_arid    : std_logic_vector(3 downto 0);
  signal axi4_arcache : std_logic_vector(3 downto 0);
  signal axi4_arqos   : std_logic_vector(3 downto 0);
  signal axi4_rid     : std_logic_vector(3 downto 0);
  signal axi4_awaddr  : std_logic_vector(31 downto 0);
  signal axi4_wdata   : std_logic_vector(31 downto 0);
  signal axi4_araddr  : std_logic_vector(31 downto 0);
  signal axi4_rdata   : std_logic_vector(31 downto 0);
  signal axi4_awlen   : std_logic_vector(7 downto 0);
  signal axi4_arlen   : std_logic_vector(7 downto 0);
  signal axi4_awsize  : std_logic_vector(2 downto 0);
  signal axi4_awprot  : std_logic_vector(2 downto 0);
  signal axi4_arsize  : std_logic_vector(2 downto 0);
  signal axi4_arprot  : std_logic_vector(2 downto 0);
  signal axi4_awburst : std_logic_vector(1 downto 0);
  signal axi4_bresp   : std_logic_vector(1 downto 0);
  signal axi4_arburst : std_logic_vector(1 downto 0);
  signal axi4_rresp   : std_logic_vector(1 downto 0);
  signal axi4_awlock  : std_logic;
  signal axi4_awvalid : std_logic;
  signal axi4_awready : std_logic;
  signal axi4_wlast   : std_logic;
  signal axi4_wvalid  : std_logic;
  signal axi4_wready  : std_logic;
  signal axi4_bvalid  : std_logic;
  signal axi4_bready  : std_logic;
  signal axi4_arlock  : std_logic;
  signal axi4_arvalid : std_logic;
  signal axi4_arready : std_logic;
  signal axi4_rlast   : std_logic;
  signal axi4_rvalid  : std_logic;
  signal axi4_rready  : std_logic;

begin

  sys_clock  <= not sys_clock after 10 ns;
  sys_resetn <= not sys_reset;

  -- Decode the JTAG stimulus and route serial debug data to TDO.
  u_tap : entity work.tap_top
    port map (
      tms_pad_i               => tms_pad_i,
      tck_pad_i               => tck_pad_i,
      trst_pad_i              => sys_reset,
      tdi_pad_i               => tdi_pad_i,
      tdo_pad_o               => tdo_pad_o,
      tdo_padoe_o             => open,
      shift_dr_o              => jtag_tap_shift_dr,
      pause_dr_o              => jtag_tap_pause_dr,
      update_dr_o             => jtag_tap_update_dr,
      capture_dr_o            => jtag_tap_capture_dr,
      tlr_o                   => open,
      extest_select_o         => open,
      sample_preload_select_o => open,
      mbist_select_o          => open,
      debug_select_o          => dbg_if_select,
      tdo_o                   => jtag_tap_tdo,
      debug_tdi_i             => dbg_if_tdo,
      bs_chain_tdi_i          => '0',
      mbist_tdi_i             => '0'
    );

  -- Connect the debug interface to the TAP, CPU signals and memory bus.
  u_dut : entity work.peripheral_dbg_pu_or1k_top
    port map (
      tck_i              => tck_pad_i,
      tdi_i              => jtag_tap_tdo,
      tdo_o              => dbg_if_tdo,
      rst_i              => sys_reset,
      shift_dr_i         => jtag_tap_shift_dr,
      pause_dr_i         => jtag_tap_pause_dr,
      update_dr_i        => jtag_tap_update_dr,
      capture_dr_i       => jtag_tap_capture_dr,
      debug_select_i     => dbg_if_select,
      cpu0_clk_i         => sys_clock,
      cpu0_addr_o        => open,
      cpu0_data_i        => X"CAFEBABE",
      cpu0_data_o        => open,
      cpu0_bp_i          => '0',
      cpu0_stall_o       => open,
      cpu0_stb_o         => open,
      cpu0_we_o          => open,
      cpu0_ack_i         => '1',
      cpu0_rst_o         => open,
      cpu1_clk_i         => sys_clock,
      cpu1_addr_o        => open,
      cpu1_data_i        => X"00000000",
      cpu1_data_o        => open,
      cpu1_bp_i          => '0',
      cpu1_stall_o       => open,
      cpu1_stb_o         => open,
      cpu1_we_o          => open,
      cpu1_ack_i         => '1',
      cpu1_rst_o         => open,
      axi4_aclk_i        => sys_clock,
      axi4_aresetn_i     => sys_resetn,
      axi4_awid_o        => axi4_awid,
      axi4_awaddr_o      => axi4_awaddr,
      axi4_awlen_o       => axi4_awlen,
      axi4_awsize_o      => axi4_awsize,
      axi4_awburst_o     => axi4_awburst,
      axi4_awlock_o      => axi4_awlock,
      axi4_awcache_o     => axi4_awcache,
      axi4_awprot_o      => axi4_awprot,
      axi4_awqos_o       => axi4_awqos,
      axi4_awvalid_o     => axi4_awvalid,
      axi4_awready_i     => axi4_awready,
      axi4_wdata_o       => axi4_wdata,
      axi4_wstrb_o       => axi4_wstrb,
      axi4_wlast_o       => axi4_wlast,
      axi4_wvalid_o      => axi4_wvalid,
      axi4_wready_i      => axi4_wready,
      axi4_bid_i         => axi4_bid,
      axi4_bresp_i       => axi4_bresp,
      axi4_bvalid_i      => axi4_bvalid,
      axi4_bready_o      => axi4_bready,
      axi4_arid_o        => axi4_arid,
      axi4_araddr_o      => axi4_araddr,
      axi4_arlen_o       => axi4_arlen,
      axi4_arsize_o      => axi4_arsize,
      axi4_arburst_o     => axi4_arburst,
      axi4_arlock_o      => axi4_arlock,
      axi4_arcache_o     => axi4_arcache,
      axi4_arprot_o      => axi4_arprot,
      axi4_arqos_o       => axi4_arqos,
      axi4_arvalid_o     => axi4_arvalid,
      axi4_arready_i     => axi4_arready,
      axi4_rid_i         => axi4_rid,
      axi4_rdata_i       => axi4_rdata,
      axi4_rresp_i       => axi4_rresp,
      axi4_rlast_i       => axi4_rlast,
      axi4_rvalid_i      => axi4_rvalid,
      axi4_rready_o      => axi4_rready,
      axi4_jsp_awid_i    => "0000",
      axi4_jsp_awaddr_i  => (others => '0'),
      axi4_jsp_awlen_i   => X"00",
      axi4_jsp_awsize_i  => "000",
      axi4_jsp_awburst_i => "00",
      axi4_jsp_awlock_i  => '0',
      axi4_jsp_awcache_i => "0000",
      axi4_jsp_awprot_i  => "000",
      axi4_jsp_awqos_i   => "0000",
      axi4_jsp_awvalid_i => '0',
      axi4_jsp_awready_o => open,
      axi4_jsp_wdata_i   => (others => '0'),
      axi4_jsp_wstrb_i   => "0000",
      axi4_jsp_wlast_i   => '0',
      axi4_jsp_wvalid_i  => '0',
      axi4_jsp_wready_o  => open,
      axi4_jsp_bid_o     => open,
      axi4_jsp_bresp_o   => open,
      axi4_jsp_bvalid_o  => open,
      axi4_jsp_bready_i  => '0',
      axi4_jsp_arid_i    => "0000",
      axi4_jsp_araddr_i  => (others => '0'),
      axi4_jsp_arlen_i   => X"00",
      axi4_jsp_arsize_i  => "000",
      axi4_jsp_arburst_i => "00",
      axi4_jsp_arlock_i  => '0',
      axi4_jsp_arcache_i => "0000",
      axi4_jsp_arprot_i  => "000",
      axi4_jsp_arqos_i   => "0000",
      axi4_jsp_arvalid_i => '0',
      axi4_jsp_arready_o => open,
      axi4_jsp_rid_o     => open,
      axi4_jsp_rdata_o   => open,
      axi4_jsp_rresp_o   => open,
      axi4_jsp_rlast_o   => open,
      axi4_jsp_rvalid_o  => open,
      axi4_jsp_rready_i  => '0',
      int_o              => open
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_axi4
    port map (
      axi4_aclk_i    => sys_clock,
      axi4_aresetn_i => sys_resetn,
      axi4_awid_i    => axi4_awid,
      axi4_awaddr_i  => axi4_awaddr,
      axi4_awlen_i   => axi4_awlen,
      axi4_awsize_i  => axi4_awsize,
      axi4_awburst_i => axi4_awburst,
      axi4_awlock_i  => axi4_awlock,
      axi4_awcache_i => axi4_awcache,
      axi4_awprot_i  => axi4_awprot,
      axi4_awqos_i   => axi4_awqos,
      axi4_awvalid_i => axi4_awvalid,
      axi4_awready_o => axi4_awready,
      axi4_wdata_i   => axi4_wdata,
      axi4_wstrb_i   => axi4_wstrb,
      axi4_wlast_i   => axi4_wlast,
      axi4_wvalid_i  => axi4_wvalid,
      axi4_wready_o  => axi4_wready,
      axi4_bid_o     => axi4_bid,
      axi4_bresp_o   => axi4_bresp,
      axi4_bvalid_o  => axi4_bvalid,
      axi4_bready_i  => axi4_bready,
      axi4_arid_i    => axi4_arid,
      axi4_araddr_i  => axi4_araddr,
      axi4_arlen_i   => axi4_arlen,
      axi4_arsize_i  => axi4_arsize,
      axi4_arburst_i => axi4_arburst,
      axi4_arlock_i  => axi4_arlock,
      axi4_arcache_i => axi4_arcache,
      axi4_arprot_i  => axi4_arprot,
      axi4_arqos_i   => axi4_arqos,
      axi4_arvalid_i => axi4_arvalid,
      axi4_arready_o => axi4_arready,
      axi4_rid_o     => axi4_rid,
      axi4_rdata_o   => axi4_rdata,
      axi4_rresp_o   => axi4_rresp,
      axi4_rlast_o   => axi4_rlast,
      axi4_rvalid_o  => axi4_rvalid,
      axi4_rready_i  => axi4_rready
    );

  -- Exercise each transfer category with LFSR data and check coverage before stopping.
  p_stimulus : process

    -- Pattern generator state, coverage bins and transaction data.
    variable lfsr   : std_logic_vector(31 downto 0) := X"A5C3F019";
    variable cov    : bus_cov_bins_t                := init_bus_cov;
    variable wr_buf : word4_t;
    variable rd_buf : word4_t;
    variable crc_ok : std_logic;

  begin

    sys_reset <= '1';
    wait for 200 ns;
    sys_reset <= '0';
    wait for 200 ns;

    jtag_init_debug(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, "00");

    -- Pseudo-random 4-word burst
    for w in 0 to 3 loop

      lfsr      := next_lfsr32(lfsr);
      wr_buf(w) := lfsr;

    end loop;

    adbg_burst_write32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000020", wr_buf, 4, crc_ok);
    -- The target must accept the transmitted checksum.
    a_burst_write_crc : assert crc_ok = '1'
      report "OSVVM burst write CRC error" severity failure;
    mark_bus_bin(cov, COV_BIN_BURST_WRITE);
    wait for 400 ns;

    adbg_burst_read32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000020", rd_buf, 4, crc_ok);
    -- The returned checksum must match the received data.
    a_burst_read_crc : assert crc_ok = '1'
      report "OSVVM burst read CRC error" severity failure;

    for w in 0 to 3 loop

      -- Readback must match the corresponding write data.
      a_burst_readback : assert rd_buf(w) = wr_buf(w)
        report "OSVVM burst mismatch" severity failure;

    end loop;

    mark_bus_bin(cov, COV_BIN_BURST_READ);

    -- Pseudo-random single word
    lfsr      := next_lfsr32(lfsr);
    wr_buf(0) := lfsr;
    adbg_burst_write32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000080", wr_buf, 1, crc_ok);
    -- The target must accept the transmitted checksum.
    a_single_write_crc : assert crc_ok = '1'
      report "OSVVM single write CRC error" severity failure;
    mark_bus_bin(cov, COV_BIN_SINGLE_WRITE);
    wait for 400 ns;

    adbg_burst_read32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000080", rd_buf, 1, crc_ok);
    -- The returned checksum must match the received data.
    a_single_read_crc : assert crc_ok = '1'
      report "OSVVM single read CRC error" severity failure;
    -- Readback must match the corresponding write data.
    a_single_readback : assert rd_buf(0) = wr_buf(0)
      report "OSVVM single mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_SINGLE_READ);

    -- Every required coverage bin must meet its hit target.
    a_coverage : assert all_bus_bins_covered(cov)
      report "OSVVM coverage incomplete" severity failure;
    report "PASS [osvvm/pu/or1k/axi4]: 100% OSVVM coverage bins hit (4/4)";
    stop;

  end process p_stimulus;

end architecture test;
