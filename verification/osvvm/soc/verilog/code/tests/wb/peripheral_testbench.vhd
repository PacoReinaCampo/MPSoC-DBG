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
--              SoC OpenSoCDebug                                              --
--              WishBone Bus Interface                                        --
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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Verify DII memory and UART accesses using the Wishbone memory model.

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

-- Drive reset, generate the system clock and check the DII memory and UART path.

architecture test of peripheral_osvvm_testbench is

  -- System clock and reset signals.
  signal clk : std_logic := '0';
  signal rst : std_logic := '1';

  -- Memory access module request and response channels.
  signal mam_in        : dii_flit_t := (valid => '0', last => '0', data => (others => '0'));
  signal mam_out       : dii_flit_t;
  signal mam_in_ready  : std_logic;
  signal mam_out_ready : std_logic  := '0';

  -- UART register request and response channels.
  signal uart_in        : dii_flit_t := (valid => '0', last => '0', data => (others => '0'));
  signal uart_out       : dii_flit_t;
  signal uart_in_ready  : std_logic;
  signal uart_out_ready : std_logic  := '0';

  -- Wishbone memory requests and responses.
  signal mam_stb   : std_logic;
  signal mam_cyc   : std_logic;
  signal mam_ack   : std_logic;
  signal mam_we    : std_logic;
  signal mam_err   : std_logic;
  signal mam_rty   : std_logic;
  signal mam_addr  : std_logic_vector(31 downto 0);
  signal mam_dat_o : std_logic_vector(31 downto 0);
  signal mam_dat_i : std_logic_vector(31 downto 0);
  signal mam_cti   : std_logic_vector(2 downto 0);
  signal mam_bte   : std_logic_vector(1 downto 0);
  signal mam_sel   : std_logic_vector(3 downto 0);

  -- Adapter outputs and return path from the RAM.
  signal out_clk   : std_logic;
  signal out_rst   : std_logic;
  signal out_stb   : std_logic;
  signal out_cyc   : std_logic;
  signal out_ack   : std_logic;
  signal out_we    : std_logic;
  signal out_err   : std_logic;
  signal out_rty   : std_logic;
  signal out_addr  : std_logic_vector(31 downto 0);
  signal out_dat_o : std_logic_vector(31 downto 0);
  signal out_dat_i : std_logic_vector(31 downto 0);
  signal out_cti   : std_logic_vector(2 downto 0);
  signal out_bte   : std_logic_vector(1 downto 0);
  signal out_sel   : std_logic_vector(3 downto 0);

begin

  clk <= not clk after 5 ns;

  -- Translate packets addressed to module 1 into memory bus transactions.
  u_mam : entity work.peripheral_dbg_soc_osd_mam_wb
    generic map (
      DATA_WIDTH => 32,
      ADDR_WIDTH => 32,
      REGIONS    => 1,
      BASE_ADDR0 => 0,
      MEM_SIZE0  => 1024
    )
    port map (
      clk_i           => clk,
      rst_i           => rst,
      debug_in        => mam_in,
      debug_out       => mam_out,
      debug_in_ready  => mam_in_ready,
      debug_out_ready => mam_out_ready,
      id              => X"0001",
      stb_o           => mam_stb,
      cyc_o           => mam_cyc,
      ack_i           => mam_ack,
      we_o            => mam_we,
      addr_o          => mam_addr,
      dat_o           => mam_dat_o,
      dat_i           => mam_dat_i,
      cti_o           => mam_cti,
      bte_o           => mam_bte,
      sel_o           => mam_sel
    );

  -- Route memory access module requests to the RAM with the normal master idle.
  u_adapter : entity work.peripheral_dbg_soc_mam_adapter_wb
    generic map (
      AW        => 32,
      DW        => 32,
      USE_DEBUG => 1
    )
    port map (
      wb_in_clk_i  => clk,
      wb_in_rst_i  => rst,
      wb_in_adr_i  => (others => '0'),
      wb_in_bte_i  => "00",
      wb_in_cti_i  => "000",
      wb_in_cyc_i  => '0',
      wb_in_dat_i  => (others => '0'),
      wb_in_sel_i  => "0000",
      wb_in_stb_i  => '0',
      wb_in_we_i   => '0',
      wb_in_ack_o  => open,
      wb_in_err_o  => open,
      wb_in_rty_o  => open,
      wb_in_dat_o  => open,
      wb_out_clk_i => out_clk,
      wb_out_rst_i => out_rst,
      wb_out_adr_i => out_addr,
      wb_out_bte_i => out_bte,
      wb_out_cti_i => out_cti,
      wb_out_cyc_i => out_cyc,
      wb_out_dat_i => out_dat_o,
      wb_out_sel_i => out_sel,
      wb_out_stb_i => out_stb,
      wb_out_we_i  => out_we,
      wb_out_ack_o => out_ack,
      wb_out_err_o => out_err,
      wb_out_rty_o => out_rty,
      wb_out_dat_o => out_dat_i,
      wb_mam_adr_o => mam_addr,
      wb_mam_cyc_o => mam_cyc,
      wb_mam_dat_o => mam_dat_o,
      wb_mam_sel_o => mam_sel,
      wb_mam_stb_o => mam_stb,
      wb_mam_we_o  => mam_we,
      wb_mam_cab_o => '0',
      wb_mam_cti_o => mam_cti,
      wb_mam_bte_o => mam_bte,
      wb_mam_ack_i => mam_ack,
      wb_mam_rty_i => mam_rty,
      wb_mam_err_i => mam_err,
      wb_mam_dat_i => mam_dat_i
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_wb
    port map (
      wb_clk_i => out_clk,
      wb_rst_i => out_rst,
      wb_adr_i => out_addr,
      wb_dat_i => out_dat_o,
      wb_sel_i => out_sel,
      wb_we_i  => out_we,
      wb_bte_i => out_bte,
      wb_cti_i => out_cti,
      wb_cyc_i => out_cyc,
      wb_stb_i => out_stb,
      wb_ack_o => out_ack,
      wb_err_o => out_err,
      wb_rty_o => out_rty,
      wb_dat_o => out_dat_i
    );

  -- Expose the UART debug registers at module ID 2.
  u_uart : entity work.peripheral_dbg_soc_osd_dem_uart_wb
    generic map (
      DW => 32
    )
    port map (
      clk             => clk,
      rst             => rst,
      debug_in        => uart_in,
      debug_out       => uart_out,
      debug_in_ready  => uart_in_ready,
      debug_out_ready => uart_out_ready,
      id              => X"0002",
      irq             => open,
      wb_adr_i        => "0000",
      wb_cyc_i        => '0',
      wb_dat_i        => (others => '0'),
      wb_sel_i        => "0000",
      wb_stb_i        => '0',
      wb_we_i         => '0',
      wb_cti_i        => "000",
      wb_bte_i        => "00",
      wb_ack_o        => open,
      wb_rty_o        => open,
      wb_err_o        => open,
      wb_dat_o        => open
    );

  -- Exercise each transfer category with LFSR data and check coverage before stopping.
  p_stimulus : process

    -- Coverage counters, pattern generator state and transaction data.
    variable cov    : bus_cov_bins_t                := init_bus_cov;
    variable lfsr   : std_logic_vector(31 downto 0) := X"5A3C96F1";
    variable r16    : std_logic_vector(15 downto 0);
    variable wr_buf : word2_t;
    variable rd_buf : word2_t;

  begin

    rst <= '1';
    wait for 50 ns;
    rst <= '0';
    wait for 20 ns;

    dii_reg_read16(clk, mam_in, mam_in_ready, mam_out, mam_out_ready, X"0001", X"0200", r16);
    -- The test transfers 32-bit memory words.
    a_mam_width : assert r16 = X"0020"
      report "OSVVM MAM DATA_WIDTH mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_MAM_REG);

    lfsr      := next_lfsr32(lfsr);
    wr_buf(0) := lfsr;
    lfsr      := next_lfsr32(lfsr);
    wr_buf(1) := lfsr;
    dii_mam_write(clk, mam_in, mam_in_ready, mam_out, mam_out_ready, X"00000020", wr_buf, 2);
    dii_mam_read(clk, mam_in, mam_in_ready, mam_out, mam_out_ready, X"00000020", rd_buf, 2);
    -- Readback must match the corresponding write data.
    a_burst_readback : assert rd_buf(0) = wr_buf(0) and rd_buf(1) = wr_buf(1)
      report "OSVVM MAM burst mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_MAM_BURST);

    lfsr      := next_lfsr32(lfsr);
    wr_buf(0) := lfsr;
    dii_mam_write(clk, mam_in, mam_in_ready, mam_out, mam_out_ready, X"00000060", wr_buf, 1);
    dii_mam_read(clk, mam_in, mam_in_ready, mam_out, mam_out_ready, X"00000060", rd_buf, 1);
    -- Readback must match the corresponding write data.
    a_single_readback : assert rd_buf(0) = wr_buf(0)
      report "OSVVM MAM single mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_MAM_SINGLE);

    dii_reg_read16(clk, uart_in, uart_in_ready, uart_out, uart_out_ready, X"0002", X"0001", r16);
    -- Module 2 must identify itself as the UART.
    a_uart_type : assert r16 = X"0002"
      report "OSVVM UART MOD_TYPE mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_UART_REG);

    -- Every required coverage bin must meet its hit target.
    a_coverage : assert all_bus_bins_covered(cov)
      report "OSVVM coverage incomplete" severity failure;
    report "PASS [osvvm/soc/wb]: 100% OSVVM coverage bins hit (4/4)";
    stop;

  end process p_stimulus;

end architecture test;
