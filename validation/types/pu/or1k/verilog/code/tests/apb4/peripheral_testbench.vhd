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
  use work.peripheral_types_model_pkg.all;

-- Verify JTAG debug accesses using the APB4 memory model.

entity peripheral_types_testbench is
end entity peripheral_types_testbench;

-- Drive reset, generate the system clock and check the JTAG debug path.

architecture test of peripheral_types_testbench is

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

  -- APB4 memory requests and responses.
  signal apb4_psel    : std_logic;
  signal apb4_penable : std_logic;
  signal apb4_pwrite  : std_logic;
  signal apb4_pready  : std_logic;
  signal apb4_pslverr : std_logic;
  signal apb4_paddr   : std_logic_vector(31 downto 0);
  signal apb4_pwdata  : std_logic_vector(31 downto 0);
  signal apb4_prdata  : std_logic_vector(31 downto 0);
  signal apb4_pstrb   : std_logic_vector(3 downto 0);
  signal apb4_pprot   : std_logic_vector(2 downto 0);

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
      apb4_pclk_i        => sys_clock,
      apb4_presetn_i     => sys_resetn,
      apb4_psel_o        => apb4_psel,
      apb4_penable_o     => apb4_penable,
      apb4_paddr_o       => apb4_paddr,
      apb4_pwrite_o      => apb4_pwrite,
      apb4_pwdata_o      => apb4_pwdata,
      apb4_pstrb_o       => apb4_pstrb,
      apb4_pprot_o       => apb4_pprot,
      apb4_prdata_i      => apb4_prdata,
      apb4_pready_i      => apb4_pready,
      apb4_pslverr_i     => apb4_pslverr,
      apb4_jsp_psel_i    => '0',
      apb4_jsp_penable_i => '0',
      apb4_jsp_paddr_i   => (others => '0'),
      apb4_jsp_pwrite_i  => '0',
      apb4_jsp_pwdata_i  => (others => '0'),
      apb4_jsp_pstrb_i   => "0000",
      apb4_jsp_pprot_i   => "000",
      apb4_jsp_prdata_o  => open,
      apb4_jsp_pready_o  => open,
      apb4_jsp_pslverr_o => open,
      int_o              => open
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_apb4
    port map (
      apb4_pclk_i    => sys_clock,
      apb4_presetn_i => sys_resetn,
      apb4_psel_i    => apb4_psel,
      apb4_penable_i => apb4_penable,
      apb4_paddr_i   => apb4_paddr,
      apb4_pwrite_i  => apb4_pwrite,
      apb4_pwdata_i  => apb4_pwdata,
      apb4_pstrb_i   => apb4_pstrb,
      apb4_pprot_i   => apb4_pprot,
      apb4_prdata_o  => apb4_prdata,
      apb4_pready_o  => apb4_pready,
      apb4_pslverr_o => apb4_pslverr
    );

  -- Replay the transaction table in order and compare each returned word.
  p_stimulus : process

    -- Readback data and checksum status for the current test vector.
    variable rd_buf : word4_t;
    variable crc_ok : std_logic;

  begin

    sys_reset <= '1';
    wait for 200 ns;
    sys_reset <= '0';
    wait for 200 ns;

    jtag_init_debug(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o, "00");

    for idx in DBG_TEST_VECTOR'range loop

      if DBG_TEST_VECTOR(idx).is_write then
        adbg_burst_write32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o,
                           DBG_TEST_VECTOR(idx).addr, DBG_TEST_VECTOR(idx).data, DBG_TEST_VECTOR(idx).nwords, crc_ok);
        -- The target must accept the transmitted checksum.
        a_write_crc : assert crc_ok = '1'
          report "Types write CRC error" severity failure;
        wait for 400 ns;
      else
        adbg_burst_read32(tms_pad_i, tdi_pad_i, tck_pad_i, tdo_pad_o,
                          DBG_TEST_VECTOR(idx).addr, rd_buf, DBG_TEST_VECTOR(idx).nwords, crc_ok);
        -- The returned checksum must match the received data.
        a_read_crc : assert crc_ok = '1'
          report "Types read CRC error" severity failure;

        for w in 0 to DBG_TEST_VECTOR(idx).nwords - 1 loop

          -- Readback must match the corresponding write data.
          a_readback : assert rd_buf(w) = DBG_TEST_VECTOR(idx).data(w)
            report "Types data mismatch at case " & integer'image(idx)
            severity failure;

        end loop;

      end if;

    end loop;

    report "PASS [types/pu/or1k/apb4]: " & integer'image(DBG_TEST_VECTOR'length) & " typed vectors verified";
    stop;

  end process p_stimulus;

end architecture test;
