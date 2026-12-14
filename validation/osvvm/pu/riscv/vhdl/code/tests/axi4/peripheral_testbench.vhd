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
--              PU-RISCV                                                      --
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
use work.peripheral_dbg_pu_riscv_pkg.all;
use work.peripheral_osvvm_model_pkg.all;

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

architecture test of peripheral_osvvm_testbench is
  constant X              : integer := 1;
  constant Y              : integer := 1;
  constant Z              : integer := 1;
  constant CORES_PER_TILE : integer := 1;
  constant ADDR_WIDTH     : integer := 32;
  constant DATA_WIDTH     : integer := 32;
  constant CPU_ADDR_WIDTH : integer := 32;
  constant CPU_DATA_WIDTH : integer := 32;
  constant DATAREG_LEN    : integer := 64;

  signal sys_clock  : std_logic := '0';
  signal sys_reset  : std_logic := '1';
  signal sys_resetn : std_logic;
  signal tck_pad_i  : std_logic := '0';
  signal tms_pad_i  : std_logic := '1';
  signal tdi_pad_i  : std_logic := '0';
  signal tdo_pad_o  : std_logic;

  signal jtag_tap_tdo, jtag_tap_shift_dr, jtag_tap_pause_dr, jtag_tap_update_dr, jtag_tap_capture_dr : std_logic;
  signal dbg_if_tdo, dbg_if_select : std_logic;
  signal dbg_AWID, dbg_AWCACHE, dbg_AWQOS, dbg_WSTRB, dbg_BID : std_logic_vector(3 downto 0);
  signal dbg_ARID, dbg_ARCACHE, dbg_ARQOS, dbg_RID            : std_logic_vector(3 downto 0);
  signal dbg_AWADDR, dbg_WDATA, dbg_ARADDR, dbg_RDATA         : std_logic_vector(31 downto 0);
  signal dbg_AWLEN, dbg_ARLEN                                 : std_logic_vector(7 downto 0);
  signal dbg_AWSIZE, dbg_AWPROT, dbg_ARSIZE, dbg_ARPROT       : std_logic_vector(2 downto 0);
  signal dbg_AWBURST, dbg_BRESP, dbg_ARBURST, dbg_RRESP       : std_logic_vector(1 downto 0);
  signal dbg_AWLOCK, dbg_AWVALID, dbg_AWREADY, dbg_WLAST, dbg_WVALID, dbg_WREADY : std_logic;
  signal dbg_BVALID, dbg_BREADY, dbg_ARLOCK, dbg_ARVALID, dbg_ARREADY            : std_logic;
  signal dbg_RLAST, dbg_RVALID, dbg_RREADY                                       : std_logic;
  signal cpu_addr_o  : xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_ADDR_WIDTH-1 downto 0);
  signal cpu_data_i  : xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_DATA_WIDTH-1 downto 0) := (others => (others => (others => (others => (others => '0')))));
  signal cpu_data_o  : xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_DATA_WIDTH-1 downto 0);
  signal cpu_bp_i    : xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0) := (others => (others => (others => (others => '0'))));
  signal cpu_stall_o : xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
  signal cpu_stb_o   : xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
  signal cpu_we_o    : xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
  signal cpu_ack_i   : xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0) := (others => (others => (others => (others => '1'))));
begin
  sys_clock  <= not sys_clock after 10 ns;
  sys_resetn <= not sys_reset;

  u_tap : entity work.tap_top
    port map (
      tms_pad_i => tms_pad_i, tck_pad_i => tck_pad_i, trst_pad_i => sys_reset,
      tdi_pad_i => tdi_pad_i, tdo_pad_o => tdo_pad_o, tdo_padoe_o => open,
      shift_dr_o => jtag_tap_shift_dr, pause_dr_o => jtag_tap_pause_dr,
      update_dr_o => jtag_tap_update_dr, capture_dr_o => jtag_tap_capture_dr,
      tlr_o => open,
      extest_select_o => open, sample_preload_select_o => open, mbist_select_o => open,
      debug_select_o => dbg_if_select, tdo_o => jtag_tap_tdo,
      debug_tdi_i => dbg_if_tdo, bs_chain_tdi_i => '0', mbist_tdi_i => '0'
    );

  u_dut : entity work.peripheral_dbg_pu_riscv_top_axi4
    generic map (
      X => X, Y => Y, Z => Z, CORES_PER_TILE => CORES_PER_TILE,
      ADDR_WIDTH => ADDR_WIDTH, DATA_WIDTH => DATA_WIDTH,
      CPU_ADDR_WIDTH => CPU_ADDR_WIDTH, CPU_DATA_WIDTH => CPU_DATA_WIDTH,
      DATAREG_LEN => DATAREG_LEN
    )
    port map (
      tck_i => tck_pad_i, tdi_i => jtag_tap_tdo, tdo_o => dbg_if_tdo,
      tlr_i => sys_reset, shift_dr_i => jtag_tap_shift_dr, pause_dr_i => jtag_tap_pause_dr,
      update_dr_i => jtag_tap_update_dr, capture_dr_i => jtag_tap_capture_dr,
      debug_select_i => dbg_if_select,
      ACLK        => sys_clock,
      ARESETn     => sys_resetn,
      dbg_AWID    => dbg_AWID,
      dbg_AWADDR  => dbg_AWADDR,
      dbg_AWLEN   => dbg_AWLEN,
      dbg_AWSIZE  => dbg_AWSIZE,
      dbg_AWBURST => dbg_AWBURST,
      dbg_AWLOCK  => dbg_AWLOCK,
      dbg_AWCACHE => dbg_AWCACHE,
      dbg_AWPROT  => dbg_AWPROT,
      dbg_AWQOS   => dbg_AWQOS,
      dbg_AWVALID => dbg_AWVALID,
      dbg_AWREADY => dbg_AWREADY,
      dbg_WDATA   => dbg_WDATA,
      dbg_WSTRB   => dbg_WSTRB,
      dbg_WLAST   => dbg_WLAST,
      dbg_WVALID  => dbg_WVALID,
      dbg_WREADY  => dbg_WREADY,
      dbg_BID     => dbg_BID,
      dbg_BRESP   => dbg_BRESP,
      dbg_BVALID  => dbg_BVALID,
      dbg_BREADY  => dbg_BREADY,
      dbg_ARID    => dbg_ARID,
      dbg_ARADDR  => dbg_ARADDR,
      dbg_ARLEN   => dbg_ARLEN,
      dbg_ARSIZE  => dbg_ARSIZE,
      dbg_ARBURST => dbg_ARBURST,
      dbg_ARLOCK  => dbg_ARLOCK,
      dbg_ARCACHE => dbg_ARCACHE,
      dbg_ARPROT  => dbg_ARPROT,
      dbg_ARQOS   => dbg_ARQOS,
      dbg_ARVALID => dbg_ARVALID,
      dbg_ARREADY => dbg_ARREADY,
      dbg_RID     => dbg_RID,
      dbg_RDATA   => dbg_RDATA,
      dbg_RRESP   => dbg_RRESP,
      dbg_RLAST   => dbg_RLAST,
      dbg_RVALID  => dbg_RVALID,
      dbg_RREADY  => dbg_RREADY,
      jsp_ACLK    => sys_clock,
      jsp_ARESETn => sys_resetn,
      jsp_AWID    => "0000",
      jsp_AWADDR  => "000",
      jsp_AWVALID => '0',
      jsp_AWREADY => open,
      jsp_WDATA   => X"00",
      jsp_WSTRB   => "0",
      jsp_WLAST   => '0',
      jsp_WVALID  => '0',
      jsp_WREADY  => open,
      jsp_BID     => open,
      jsp_BRESP   => open,
      jsp_BVALID  => open,
      jsp_BREADY  => '0',
      jsp_ARID    => "0000",
      jsp_ARADDR  => "000",
      jsp_ARVALID => '0',
      jsp_ARREADY => open,
      jsp_RID     => open,
      jsp_RDATA   => open,
      jsp_RRESP   => open,
      jsp_RLAST   => open,
      jsp_RVALID  => open,
      jsp_RREADY  => '0',
      int_o       => open,
      cpu_clk_i => sys_clock, cpu_rstn_i => sys_resetn,
      cpu_addr_o => cpu_addr_o, cpu_data_i => cpu_data_i, cpu_data_o => cpu_data_o,
      cpu_bp_i => cpu_bp_i, cpu_stall_o => cpu_stall_o, cpu_stb_o => cpu_stb_o,
      cpu_we_o => cpu_we_o, cpu_ack_i => cpu_ack_i
    );

  u_ram : entity work.peripheral_dbg_ram_b3_axi4
    port map (
      axi4_aclk_i => sys_clock, axi4_aresetn_i => sys_resetn,
      axi4_awid_i => dbg_AWID, axi4_awaddr_i => dbg_AWADDR, axi4_awlen_i => dbg_AWLEN,
      axi4_awsize_i => dbg_AWSIZE, axi4_awburst_i => dbg_AWBURST, axi4_awlock_i => dbg_AWLOCK,
      axi4_awcache_i => dbg_AWCACHE, axi4_awprot_i => dbg_AWPROT, axi4_awqos_i => dbg_AWQOS,
      axi4_awvalid_i => dbg_AWVALID, axi4_awready_o => dbg_AWREADY,
      axi4_wdata_i => dbg_WDATA, axi4_wstrb_i => dbg_WSTRB, axi4_wlast_i => dbg_WLAST,
      axi4_wvalid_i => dbg_WVALID, axi4_wready_o => dbg_WREADY,
      axi4_bid_o => dbg_BID, axi4_bresp_o => dbg_BRESP, axi4_bvalid_o => dbg_BVALID, axi4_bready_i => dbg_BREADY,
      axi4_arid_i => dbg_ARID, axi4_araddr_i => dbg_ARADDR, axi4_arlen_i => dbg_ARLEN,
      axi4_arsize_i => dbg_ARSIZE, axi4_arburst_i => dbg_ARBURST, axi4_arlock_i => dbg_ARLOCK,
      axi4_arcache_i => dbg_ARCACHE, axi4_arprot_i => dbg_ARPROT, axi4_arqos_i => dbg_ARQOS,
      axi4_arvalid_i => dbg_ARVALID, axi4_arready_o => dbg_ARREADY,
      axi4_rid_o => dbg_RID, axi4_rdata_o => dbg_RDATA, axi4_rresp_o => dbg_RRESP,
      axi4_rlast_o => dbg_RLAST, axi4_rvalid_o => dbg_RVALID, axi4_rready_i => dbg_RREADY
    );

  stimulus : process
    variable lfsr   : std_logic_vector(31 downto 0) := X"A5C3F019";
    variable cov    : bus_cov_bins_t := init_bus_cov;
    variable wr_buf : word4_t;
    variable rd_buf : word4_t;
    variable crc_ok : std_logic;
  begin
    sys_reset <= '1';
    wait for 200 ns;
    sys_reset <= '0';
    wait for 200 ns;

    jtag_init_debug(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, "00");

    for w in 0 to 3 loop
      lfsr      := next_lfsr32(lfsr);
      wr_buf(w) := lfsr;
    end loop;
    adbg_burst_write32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000020", wr_buf, 4, crc_ok);
    assert crc_ok = '1' report "OSVVM burst write CRC error" severity failure;
    mark_bus_bin(cov, COV_BIN_BURST_WRITE);
    wait for 400 ns;

    adbg_burst_read32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000020", rd_buf, 4, crc_ok);
    assert crc_ok = '1' report "OSVVM burst read CRC error" severity failure;
    for w in 0 to 3 loop
      assert rd_buf(w) = wr_buf(w) report "OSVVM burst mismatch" severity failure;
    end loop;
    mark_bus_bin(cov, COV_BIN_BURST_READ);

    lfsr      := next_lfsr32(lfsr);
    wr_buf(0) := lfsr;
    adbg_burst_write32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000080", wr_buf, 1, crc_ok);
    assert crc_ok = '1' report "OSVVM single write CRC error" severity failure;
    mark_bus_bin(cov, COV_BIN_SINGLE_WRITE);
    wait for 400 ns;

    adbg_burst_read32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, X"00000080", rd_buf, 1, crc_ok);
    assert crc_ok = '1' report "OSVVM single read CRC error" severity failure;
    assert rd_buf(0) = wr_buf(0) report "OSVVM single mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_SINGLE_READ);

    assert all_bus_bins_covered(cov) report "OSVVM coverage incomplete" severity failure;
    report "PASS [osvvm/pu/riscv/axi4]: 100% OSVVM coverage bins hit (4/4)";
    stop;
  end process;
end architecture test;
