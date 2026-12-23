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
--              AMBA4 AHB-Lite Bus Interface                                  --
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

-- Verify DII memory and UART accesses using the AHB-Lite memory model.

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

  -- AHB-Lite memory requests and responses.
  signal mam_hsel      : std_logic;
  signal mam_hwrite    : std_logic;
  signal mam_hmastlock : std_logic;
  signal mam_hready    : std_logic;
  signal mam_hresp     : std_logic;
  signal mam_haddr     : std_logic_vector(31 downto 0);
  signal mam_hwdata    : std_logic_vector(31 downto 0);
  signal mam_hrdata    : std_logic_vector(31 downto 0);
  signal mam_hsize     : std_logic_vector(2 downto 0);
  signal mam_hburst    : std_logic_vector(2 downto 0);
  signal mam_hprot     : std_logic_vector(3 downto 0);
  signal mam_htrans    : std_logic_vector(1 downto 0);

  -- Adapter outputs and return path from the RAM.
  signal out_clk       : std_logic;
  signal out_rst       : std_logic;
  signal out_rstn      : std_logic;
  signal out_hsel      : std_logic;
  signal out_hwrite    : std_logic;
  signal out_hmastlock : std_logic;
  signal out_hready    : std_logic;
  signal out_hresp     : std_logic;
  signal out_haddr     : std_logic_vector(31 downto 0);
  signal out_hwdata    : std_logic_vector(31 downto 0);
  signal out_hrdata    : std_logic_vector(31 downto 0);
  signal out_hsize     : std_logic_vector(2 downto 0);
  signal out_hburst    : std_logic_vector(2 downto 0);
  signal out_hprot     : std_logic_vector(3 downto 0);
  signal out_htrans    : std_logic_vector(1 downto 0);

begin

  clk <= not clk after 5 ns;

  out_rstn <= not out_rst;

  -- Translate packets addressed to module 1 into memory bus transactions.
  u_mam : entity work.peripheral_dbg_soc_osd_mam_ahb4
    generic map (
      XLEN       => 32,
      PLEN       => 32,
      REGIONS    => 1,
      BASE_ADDR0 => 0,
      MEM_SIZE0  => 1024
    )
    port map (
      clk_i            => clk,
      rst_i            => rst,
      debug_in         => mam_in,
      debug_out        => mam_out,
      debug_in_ready   => mam_in_ready,
      debug_out_ready  => mam_out_ready,
      id               => X"0001",
      ahb4_hsel_o      => mam_hsel,
      ahb4_haddr_o     => mam_haddr,
      ahb4_hwdata_o    => mam_hwdata,
      ahb4_hrdata_i    => mam_hrdata,
      ahb4_hwrite_o    => mam_hwrite,
      ahb4_hsize_o     => mam_hsize,
      ahb4_hburst_o    => mam_hburst,
      ahb4_hprot_o     => mam_hprot,
      ahb4_htrans_o    => mam_htrans,
      ahb4_hmastlock_o => mam_hmastlock,
      ahb4_hready_i    => mam_hready,
      ahb4_hresp_i     => mam_hresp
    );

  -- Route memory access module requests to the RAM with the normal master idle.
  u_adapter : entity work.peripheral_dbg_soc_mam_adapter_ahb4
    generic map (
      PLEN      => 32,
      XLEN      => 32,
      USE_DEBUG => 1
    )
    port map (
      ahb4_in_clk_i        => clk,
      ahb4_in_rst_i        => rst,
      ahb4_in_hsel_i       => '0',
      ahb4_in_haddr_i      => (others => '0'),
      ahb4_in_hwdata_i     => (others => '0'),
      ahb4_in_hrdata_o     => open,
      ahb4_in_hwrite_i     => '0',
      ahb4_in_hsize_i      => "000",
      ahb4_in_hburst_i     => "000",
      ahb4_in_hprot_i      => "0000",
      ahb4_in_htrans_i     => "00",
      ahb4_in_hmastlock_i  => '0',
      ahb4_in_hready_o     => open,
      ahb4_in_hresp_o      => open,
      ahb4_out_clk_i       => out_clk,
      ahb4_out_rst_i       => out_rst,
      ahb4_out_hsel_i      => out_hsel,
      ahb4_out_haddr_i     => out_haddr,
      ahb4_out_hwdata_i    => out_hwdata,
      ahb4_out_hrdata_o    => out_hrdata,
      ahb4_out_hwrite_i    => out_hwrite,
      ahb4_out_hsize_i     => out_hsize,
      ahb4_out_hburst_i    => out_hburst,
      ahb4_out_hprot_i     => out_hprot,
      ahb4_out_htrans_i    => out_htrans,
      ahb4_out_hmastlock_i => out_hmastlock,
      ahb4_out_hready_o    => out_hready,
      ahb4_out_hresp_o     => out_hresp,
      ahb4_mam_hsel_o      => mam_hsel,
      ahb4_mam_haddr_o     => mam_haddr,
      ahb4_mam_hwdata_o    => mam_hwdata,
      ahb4_mam_hrdata_i    => mam_hrdata,
      ahb4_mam_hwrite_o    => mam_hwrite,
      ahb4_mam_hsize_o     => mam_hsize,
      ahb4_mam_hburst_o    => mam_hburst,
      ahb4_mam_hprot_o     => mam_hprot,
      ahb4_mam_htrans_o    => mam_htrans,
      ahb4_mam_hmastlock_o => mam_hmastlock,
      ahb4_mam_hready_i    => mam_hready,
      ahb4_mam_hresp_i     => mam_hresp
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_ahb4
    port map (
      ahb4_clk_i       => out_clk,
      ahb4_rstn_i      => out_rstn,
      ahb4_hsel_i      => out_hsel,
      ahb4_haddr_i     => out_haddr,
      ahb4_hwdata_i    => out_hwdata,
      ahb4_hrdata_o    => out_hrdata,
      ahb4_hwrite_i    => out_hwrite,
      ahb4_hsize_i     => out_hsize,
      ahb4_hburst_i    => out_hburst,
      ahb4_hprot_i     => out_hprot,
      ahb4_htrans_i    => out_htrans,
      ahb4_hmastlock_i => out_hmastlock,
      ahb4_hready_o    => out_hready,
      ahb4_hresp_o     => out_hresp
    );

  -- Expose the UART debug registers at module ID 2.
  u_uart : entity work.peripheral_dbg_soc_osd_dem_uart_ahb4
    generic map (
      XLEN => 32
    )
    port map (
      clk              => clk,
      rst              => rst,
      debug_in         => uart_in,
      debug_out        => uart_out,
      debug_in_ready   => uart_in_ready,
      debug_out_ready  => uart_out_ready,
      id               => X"0002",
      irq              => open,
      ahb4_hsel_i      => '0',
      ahb4_haddr_i     => (others => '0'),
      ahb4_hwdata_i    => (others => '0'),
      ahb4_hrdata_o    => open,
      ahb4_hwrite_i    => '0',
      ahb4_hsize_i     => "000",
      ahb4_hburst_i    => "000",
      ahb4_hprot_i     => "0000",
      ahb4_htrans_i    => "00",
      ahb4_hmastlock_i => '0',
      ahb4_hready_i    => '1',
      ahb4_hready_o    => open,
      ahb4_hresp_o     => open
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
    report "PASS [osvvm/soc/ahb4]: 100% OSVVM coverage bins hit (4/4)";
    stop;

  end process p_stimulus;

end architecture test;
