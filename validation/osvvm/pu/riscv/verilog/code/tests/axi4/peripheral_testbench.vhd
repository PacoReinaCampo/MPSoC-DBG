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

-- Verify JTAG debug accesses using the AXI4 memory model.

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

-- Drive reset, generate the system clock and check the JTAG debug path.

architecture test of peripheral_osvvm_testbench is

  -- Single-core topology and bus widths used to elaborate the debug block.
  constant X              : integer := 1;
  constant Y              : integer := 1;
  constant Z              : integer := 1;
  constant CORES_PER_TILE : integer := 1;
  constant ADDR_WIDTH     : integer := 32;
  constant DATA_WIDTH     : integer := 32;
  constant CPU_ADDR_WIDTH : integer := 32;
  constant CPU_DATA_WIDTH : integer := 32;
  constant DATAREG_LEN    : integer := 64;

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
  signal dbg_awid    : std_logic_vector(3 downto 0);
  signal dbg_awcache : std_logic_vector(3 downto 0);
  signal dbg_awqos   : std_logic_vector(3 downto 0);
  signal dbg_wstrb   : std_logic_vector(3 downto 0);
  signal dbg_bid     : std_logic_vector(3 downto 0);
  signal dbg_arid    : std_logic_vector(3 downto 0);
  signal dbg_arcache : std_logic_vector(3 downto 0);
  signal dbg_arqos   : std_logic_vector(3 downto 0);
  signal dbg_rid     : std_logic_vector(3 downto 0);
  signal dbg_awaddr  : std_logic_vector(31 downto 0);
  signal dbg_wdata   : std_logic_vector(31 downto 0);
  signal dbg_araddr  : std_logic_vector(31 downto 0);
  signal dbg_rdata   : std_logic_vector(31 downto 0);
  signal dbg_awlen   : std_logic_vector(7 downto 0);
  signal dbg_arlen   : std_logic_vector(7 downto 0);
  signal dbg_awsize  : std_logic_vector(2 downto 0);
  signal dbg_awprot  : std_logic_vector(2 downto 0);
  signal dbg_arsize  : std_logic_vector(2 downto 0);
  signal dbg_arprot  : std_logic_vector(2 downto 0);
  signal dbg_awburst : std_logic_vector(1 downto 0);
  signal dbg_bresp   : std_logic_vector(1 downto 0);
  signal dbg_arburst : std_logic_vector(1 downto 0);
  signal dbg_rresp   : std_logic_vector(1 downto 0);
  signal dbg_awlock  : std_logic;
  signal dbg_awvalid : std_logic;
  signal dbg_awready : std_logic;
  signal dbg_wlast   : std_logic;
  signal dbg_wvalid  : std_logic;
  signal dbg_wready  : std_logic;
  signal dbg_bvalid  : std_logic;
  signal dbg_bready  : std_logic;
  signal dbg_arlock  : std_logic;
  signal dbg_arvalid : std_logic;
  signal dbg_arready : std_logic;
  signal dbg_rlast   : std_logic;
  signal dbg_rvalid  : std_logic;
  signal dbg_rready  : std_logic;

  -- Per-core debug signals indexed by tile and core.
  signal cpu_addr_o  : xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_ADDR_WIDTH - 1 downto 0);
  signal cpu_data_i  : xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_DATA_WIDTH - 1 downto 0) := (others => (others => (others => (others => (others => '0')))));
  signal cpu_data_o  : xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_DATA_WIDTH - 1 downto 0);
  signal cpu_bp_i    : xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)                              := (others => (others => (others => (others => '0'))));
  signal cpu_stall_o : xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
  signal cpu_stb_o   : xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
  signal cpu_we_o    : xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
  signal cpu_ack_i   : xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)                              := (others => (others => (others => (others => '1'))));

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
  u_dut : entity work.peripheral_dbg_pu_riscv_top_axi4
    generic map (
      X              => X,
      Y              => Y,
      Z              => Z,
      CORES_PER_TILE => CORES_PER_TILE,
      ADDR_WIDTH     => ADDR_WIDTH,
      DATA_WIDTH     => DATA_WIDTH,
      CPU_ADDR_WIDTH => CPU_ADDR_WIDTH,
      CPU_DATA_WIDTH => CPU_DATA_WIDTH,
      DATAREG_LEN    => DATAREG_LEN
    )
    port map (
      tck_i          => tck_pad_i,
      tdi_i          => jtag_tap_tdo,
      tdo_o          => dbg_if_tdo,
      tlr_i          => sys_reset,
      shift_dr_i     => jtag_tap_shift_dr,
      pause_dr_i     => jtag_tap_pause_dr,
      update_dr_i    => jtag_tap_update_dr,
      capture_dr_i   => jtag_tap_capture_dr,
      debug_select_i => dbg_if_select,
      aclk           => sys_clock,
      areset_n       => sys_resetn,
      dbg_awid       => dbg_awid,
      dbg_awaddr     => dbg_awaddr,
      dbg_awlen      => dbg_awlen,
      dbg_awsize     => dbg_awsize,
      dbg_awburst    => dbg_awburst,
      dbg_awlock     => dbg_awlock,
      dbg_awcache    => dbg_awcache,
      dbg_awprot     => dbg_awprot,
      dbg_awqos      => dbg_awqos,
      dbg_awvalid    => dbg_awvalid,
      dbg_awready    => dbg_awready,
      dbg_wdata      => dbg_wdata,
      dbg_wstrb      => dbg_wstrb,
      dbg_wlast      => dbg_wlast,
      dbg_wvalid     => dbg_wvalid,
      dbg_wready     => dbg_wready,
      dbg_bid        => dbg_bid,
      dbg_bresp      => dbg_bresp,
      dbg_bvalid     => dbg_bvalid,
      dbg_bready     => dbg_bready,
      dbg_arid       => dbg_arid,
      dbg_araddr     => dbg_araddr,
      dbg_arlen      => dbg_arlen,
      dbg_arsize     => dbg_arsize,
      dbg_arburst    => dbg_arburst,
      dbg_arlock     => dbg_arlock,
      dbg_arcache    => dbg_arcache,
      dbg_arprot     => dbg_arprot,
      dbg_arqos      => dbg_arqos,
      dbg_arvalid    => dbg_arvalid,
      dbg_arready    => dbg_arready,
      dbg_rid        => dbg_rid,
      dbg_rdata      => dbg_rdata,
      dbg_rresp      => dbg_rresp,
      dbg_rlast      => dbg_rlast,
      dbg_rvalid     => dbg_rvalid,
      dbg_rready     => dbg_rready,
      jsp_aclk       => sys_clock,
      jsp_areset_n   => sys_resetn,
      jsp_awid       => "0000",
      jsp_awaddr     => "000",
      jsp_awvalid    => '0',
      jsp_awready    => open,
      jsp_wdata      => X"00",
      jsp_wstrb      => "0",
      jsp_wlast      => '0',
      jsp_wvalid     => '0',
      jsp_wready     => open,
      jsp_bid        => open,
      jsp_bresp      => open,
      jsp_bvalid     => open,
      jsp_bready     => '0',
      jsp_arid       => "0000",
      jsp_araddr     => "000",
      jsp_arvalid    => '0',
      jsp_arready    => open,
      jsp_rid        => open,
      jsp_rdata      => open,
      jsp_rresp      => open,
      jsp_rlast      => open,
      jsp_rvalid     => open,
      jsp_rready     => '0',
      int_o          => open,
      cpu_clk_i      => sys_clock,
      cpu_rstn_i     => sys_resetn,
      cpu_addr_o     => cpu_addr_o,
      cpu_data_i     => cpu_data_i,
      cpu_data_o     => cpu_data_o,
      cpu_bp_i       => cpu_bp_i,
      cpu_stall_o    => cpu_stall_o,
      cpu_stb_o      => cpu_stb_o,
      cpu_we_o       => cpu_we_o,
      cpu_ack_i      => cpu_ack_i
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_axi4
    port map (
      axi4_aclk_i    => sys_clock,
      axi4_aresetn_i => sys_resetn,
      axi4_awid_i    => dbg_awid,
      axi4_awaddr_i  => dbg_awaddr,
      axi4_awlen_i   => dbg_awlen,
      axi4_awsize_i  => dbg_awsize,
      axi4_awburst_i => dbg_awburst,
      axi4_awlock_i  => dbg_awlock,
      axi4_awcache_i => dbg_awcache,
      axi4_awprot_i  => dbg_awprot,
      axi4_awqos_i   => dbg_awqos,
      axi4_awvalid_i => dbg_awvalid,
      axi4_awready_o => dbg_awready,
      axi4_wdata_i   => dbg_wdata,
      axi4_wstrb_i   => dbg_wstrb,
      axi4_wlast_i   => dbg_wlast,
      axi4_wvalid_i  => dbg_wvalid,
      axi4_wready_o  => dbg_wready,
      axi4_bid_o     => dbg_bid,
      axi4_bresp_o   => dbg_bresp,
      axi4_bvalid_o  => dbg_bvalid,
      axi4_bready_i  => dbg_bready,
      axi4_arid_i    => dbg_arid,
      axi4_araddr_i  => dbg_araddr,
      axi4_arlen_i   => dbg_arlen,
      axi4_arsize_i  => dbg_arsize,
      axi4_arburst_i => dbg_arburst,
      axi4_arlock_i  => dbg_arlock,
      axi4_arcache_i => dbg_arcache,
      axi4_arprot_i  => dbg_arprot,
      axi4_arqos_i   => dbg_arqos,
      axi4_arvalid_i => dbg_arvalid,
      axi4_arready_o => dbg_arready,
      axi4_rid_o     => dbg_rid,
      axi4_rdata_o   => dbg_rdata,
      axi4_rresp_o   => dbg_rresp,
      axi4_rlast_o   => dbg_rlast,
      axi4_rvalid_o  => dbg_rvalid,
      axi4_rready_i  => dbg_rready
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
    report "PASS [osvvm/pu/riscv/axi4]: 100% OSVVM coverage bins hit (4/4)";
    stop;

  end process p_stimulus;

end architecture test;
