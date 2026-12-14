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
--              AMBA4 APB4 Bus Interface                                      --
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
  signal dbg_PSEL, dbg_PENABLE, dbg_PWRITE, dbg_PREADY, dbg_PSLVERR : std_logic;
  signal dbg_PADDR, dbg_PWDATA, dbg_PRDATA : std_logic_vector(31 downto 0);
  signal dbg_PSTRB                         : std_logic_vector(3 downto 0);
  signal dbg_PPROT                         : std_logic_vector(2 downto 0);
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

  u_dut : entity work.peripheral_dbg_pu_riscv_top_apb4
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
      PCLK        => sys_clock,
      PRESETn     => sys_resetn,
      dbg_PSEL    => dbg_PSEL,
      dbg_PENABLE => dbg_PENABLE,
      dbg_PADDR   => dbg_PADDR,
      dbg_PWRITE  => dbg_PWRITE,
      dbg_PWDATA  => dbg_PWDATA,
      dbg_PSTRB   => dbg_PSTRB,
      dbg_PPROT   => dbg_PPROT,
      dbg_PRDATA  => dbg_PRDATA,
      dbg_PREADY  => dbg_PREADY,
      dbg_PSLVERR => dbg_PSLVERR,
      jsp_PRESETn => sys_resetn,
      jsp_PCLK    => sys_clock,
      jsp_PSEL    => '0',
      jsp_PENABLE => '0',
      jsp_PWRITE  => '0',
      jsp_PADDR   => "000",
      jsp_PWDATA  => X"00",
      jsp_PRDATA  => open,
      jsp_PREADY  => open,
      jsp_PSLVERR => open,
      int_o       => open,
      cpu_clk_i => sys_clock, cpu_rstn_i => sys_resetn,
      cpu_addr_o => cpu_addr_o, cpu_data_i => cpu_data_i, cpu_data_o => cpu_data_o,
      cpu_bp_i => cpu_bp_i, cpu_stall_o => cpu_stall_o, cpu_stb_o => cpu_stb_o,
      cpu_we_o => cpu_we_o, cpu_ack_i => cpu_ack_i
    );

  u_ram : entity work.peripheral_dbg_ram_b3_apb4
    port map (
      apb4_pclk_i => sys_clock, apb4_presetn_i => sys_resetn,
      apb4_psel_i => dbg_PSEL, apb4_penable_i => dbg_PENABLE,
      apb4_paddr_i => dbg_PADDR, apb4_pwrite_i => dbg_PWRITE,
      apb4_pwdata_i => dbg_PWDATA, apb4_pstrb_i => dbg_PSTRB,
      apb4_pprot_i => dbg_PPROT, apb4_prdata_o => dbg_PRDATA,
      apb4_pready_o => dbg_PREADY, apb4_pslverr_o => dbg_PSLVERR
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
    report "PASS [osvvm/pu/riscv/apb4]: 100% OSVVM coverage bins hit (4/4)";
    stop;
  end process;
end architecture test;
