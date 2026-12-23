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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Verify DII memory and UART accesses using the APB4 memory model.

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

  -- APB4 memory requests and responses.
  signal mam_psel    : std_logic;
  signal mam_penable : std_logic;
  signal mam_pwrite  : std_logic;
  signal mam_pready  : std_logic;
  signal mam_pslverr : std_logic;
  signal mam_paddr   : std_logic_vector(31 downto 0);
  signal mam_pwdata  : std_logic_vector(31 downto 0);
  signal mam_prdata  : std_logic_vector(31 downto 0);
  signal mam_pstrb   : std_logic_vector(3 downto 0);
  signal mam_pprot   : std_logic_vector(2 downto 0);

  -- Adapter outputs and return path from the RAM.
  signal out_clk     : std_logic;
  signal out_rst     : std_logic;
  signal out_rstn    : std_logic;
  signal out_psel    : std_logic;
  signal out_penable : std_logic;
  signal out_pwrite  : std_logic;
  signal out_pready  : std_logic;
  signal out_pslverr : std_logic;
  signal out_paddr   : std_logic_vector(31 downto 0);
  signal out_pwdata  : std_logic_vector(31 downto 0);
  signal out_prdata  : std_logic_vector(31 downto 0);
  signal out_pstrb   : std_logic_vector(3 downto 0);
  signal out_pprot   : std_logic_vector(2 downto 0);

begin

  clk <= not clk after 5 ns;

  out_rstn <= not out_rst;

  -- Translate packets addressed to module 1 into memory bus transactions.
  u_mam : entity work.peripheral_dbg_soc_osd_mam_apb4
    generic map (
      XLEN       => 32,
      PLEN       => 32,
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
      apb4_psel_o     => mam_psel,
      apb4_penable_o  => mam_penable,
      apb4_paddr_o    => mam_paddr,
      apb4_pwrite_o   => mam_pwrite,
      apb4_pwdata_o   => mam_pwdata,
      apb4_pstrb_o    => mam_pstrb,
      apb4_pprot_o    => mam_pprot,
      apb4_prdata_i   => mam_prdata,
      apb4_pready_i   => mam_pready,
      apb4_pslverr_i  => mam_pslverr
    );

  -- Route memory access module requests to the RAM with the normal master idle.
  u_adapter : entity work.peripheral_dbg_soc_mam_adapter_apb4
    generic map (
      PLEN      => 32,
      XLEN      => 32,
      USE_DEBUG => 1
    )
    port map (
      apb4_in_clk_i      => clk,
      apb4_in_rst_i      => rst,
      apb4_in_psel_i     => '0',
      apb4_in_penable_i  => '0',
      apb4_in_paddr_i    => (others => '0'),
      apb4_in_pwrite_i   => '0',
      apb4_in_pwdata_i   => (others => '0'),
      apb4_in_pstrb_i    => "0000",
      apb4_in_pprot_i    => "000",
      apb4_in_prdata_o   => open,
      apb4_in_pready_o   => open,
      apb4_in_pslverr_o  => open,
      apb4_out_clk_i     => out_clk,
      apb4_out_rst_i     => out_rst,
      apb4_out_psel_i    => out_psel,
      apb4_out_penable_i => out_penable,
      apb4_out_paddr_i   => out_paddr,
      apb4_out_pwrite_i  => out_pwrite,
      apb4_out_pwdata_i  => out_pwdata,
      apb4_out_pstrb_i   => out_pstrb,
      apb4_out_pprot_i   => out_pprot,
      apb4_out_prdata_o  => out_prdata,
      apb4_out_pready_o  => out_pready,
      apb4_out_pslverr_o => out_pslverr,
      apb4_mam_psel_o    => mam_psel,
      apb4_mam_penable_o => mam_penable,
      apb4_mam_paddr_o   => mam_paddr,
      apb4_mam_pwrite_o  => mam_pwrite,
      apb4_mam_pwdata_o  => mam_pwdata,
      apb4_mam_pstrb_o   => mam_pstrb,
      apb4_mam_pprot_o   => mam_pprot,
      apb4_mam_prdata_i  => mam_prdata,
      apb4_mam_pready_i  => mam_pready,
      apb4_mam_pslverr_i => mam_pslverr
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_apb4
    port map (
      apb4_pclk_i    => out_clk,
      apb4_presetn_i => out_rstn,
      apb4_psel_i    => out_psel,
      apb4_penable_i => out_penable,
      apb4_paddr_i   => out_paddr,
      apb4_pwrite_i  => out_pwrite,
      apb4_pwdata_i  => out_pwdata,
      apb4_pstrb_i   => out_pstrb,
      apb4_pprot_i   => out_pprot,
      apb4_prdata_o  => out_prdata,
      apb4_pready_o  => out_pready,
      apb4_pslverr_o => out_pslverr
    );

  -- Expose the UART debug registers at module ID 2.
  u_uart : entity work.peripheral_dbg_soc_osd_dem_uart_apb4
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
      apb4_psel_i     => '0',
      apb4_penable_i  => '0',
      apb4_paddr_i    => "000",
      apb4_pwrite_i   => '0',
      apb4_pwdata_i   => (others => '0'),
      apb4_pstrb_i    => "0000",
      apb4_pprot_i    => "000",
      apb4_prdata_o   => open,
      apb4_pready_o   => open,
      apb4_pslverr_o  => open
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
    report "PASS [osvvm/soc/apb4]: 100% OSVVM coverage bins hit (4/4)";
    stop;

  end process p_stimulus;

end architecture test;
