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
--              TileLink Bus Interface                                        --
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

-- Verify DII memory and UART accesses using the TileLink memory model.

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
  signal m_a_op         : std_logic_vector(2 downto 0);
  signal m_a_par        : std_logic_vector(2 downto 0);
  signal m_a_sz         : std_logic_vector(2 downto 0);
  signal m_d_op         : std_logic_vector(2 downto 0);
  signal m_d_sz         : std_logic_vector(2 downto 0);
  signal m_d_par        : std_logic_vector(1 downto 0);
  signal m_a_src        : std_logic_vector(3 downto 0);
  signal m_a_msk        : std_logic_vector(3 downto 0);
  signal m_d_src        : std_logic_vector(3 downto 0);
  signal m_a_adr        : std_logic_vector(31 downto 0);
  signal m_a_dat        : std_logic_vector(31 downto 0);
  signal m_d_dat        : std_logic_vector(31 downto 0);
  signal m_a_cor        : std_logic;
  signal m_a_val        : std_logic;
  signal m_a_rdy        : std_logic;
  signal m_d_snk        : std_logic;
  signal m_d_den        : std_logic;
  signal m_d_cor        : std_logic;
  signal m_d_val        : std_logic;
  signal m_d_rdy        : std_logic;

  -- Adapter outputs and return path from the RAM.
  signal out_clk : std_logic;
  signal out_rst : std_logic;
  signal o_a_op  : std_logic_vector(2 downto 0);
  signal o_a_par : std_logic_vector(2 downto 0);
  signal o_a_sz  : std_logic_vector(2 downto 0);
  signal o_d_op  : std_logic_vector(2 downto 0);
  signal o_d_sz  : std_logic_vector(2 downto 0);
  signal o_d_par : std_logic_vector(1 downto 0);
  signal o_a_src : std_logic_vector(3 downto 0);
  signal o_a_msk : std_logic_vector(3 downto 0);
  signal o_d_src : std_logic_vector(3 downto 0);
  signal o_a_adr : std_logic_vector(31 downto 0);
  signal o_a_dat : std_logic_vector(31 downto 0);
  signal o_d_dat : std_logic_vector(31 downto 0);
  signal o_a_cor : std_logic;
  signal o_a_val : std_logic;
  signal o_a_rdy : std_logic;
  signal o_d_snk : std_logic;
  signal o_d_den : std_logic;
  signal o_d_cor : std_logic;
  signal o_d_val : std_logic;
  signal o_d_rdy : std_logic;

begin

  clk <= not clk after 5 ns;

  -- Translate packets addressed to module 1 into memory bus transactions.
  u_mam : entity work.peripheral_dbg_soc_osd_mam_tl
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
      tl_a_opcode_o   => m_a_op,
      tl_a_param_o    => m_a_par,
      tl_a_size_o     => m_a_sz,
      tl_a_source_o   => m_a_src,
      tl_a_address_o  => m_a_adr,
      tl_a_mask_o     => m_a_msk,
      tl_a_data_o     => m_a_dat,
      tl_a_corrupt_o  => m_a_cor,
      tl_a_valid_o    => m_a_val,
      tl_a_ready_i    => m_a_rdy,
      tl_d_opcode_i   => m_d_op,
      tl_d_param_i    => m_d_par,
      tl_d_size_i     => m_d_sz,
      tl_d_source_i   => m_d_src,
      tl_d_sink_i     => m_d_snk,
      tl_d_denied_i   => m_d_den,
      tl_d_data_i     => m_d_dat,
      tl_d_corrupt_i  => m_d_cor,
      tl_d_valid_i    => m_d_val,
      tl_d_ready_o    => m_d_rdy
    );

  -- Route memory access module requests to the RAM with the normal master idle.
  u_adapter : entity work.peripheral_dbg_soc_mam_adapter_tl
    generic map (
      PLEN      => 32,
      XLEN      => 32,
      USE_DEBUG => 1
    )
    port map (
      tl_in_clk_i        => clk,
      tl_in_rst_i        => rst,
      tl_in_a_opcode_i   => "000",
      tl_in_a_param_i    => "000",
      tl_in_a_size_i     => "000",
      tl_in_a_source_i   => "0000",
      tl_in_a_address_i  => (others => '0'),
      tl_in_a_mask_i     => "0000",
      tl_in_a_data_i     => (others => '0'),
      tl_in_a_corrupt_i  => '0',
      tl_in_a_valid_i    => '0',
      tl_in_a_ready_o    => open,
      tl_in_d_opcode_o   => open,
      tl_in_d_param_o    => open,
      tl_in_d_size_o     => open,
      tl_in_d_source_o   => open,
      tl_in_d_sink_o     => open,
      tl_in_d_denied_o   => open,
      tl_in_d_data_o     => open,
      tl_in_d_corrupt_o  => open,
      tl_in_d_valid_o    => open,
      tl_in_d_ready_i    => '0',
      tl_out_clk_i       => out_clk,
      tl_out_rst_i       => out_rst,
      tl_out_a_opcode_i  => o_a_op,
      tl_out_a_param_i   => o_a_par,
      tl_out_a_size_i    => o_a_sz,
      tl_out_a_source_i  => o_a_src,
      tl_out_a_address_i => o_a_adr,
      tl_out_a_mask_i    => o_a_msk,
      tl_out_a_data_i    => o_a_dat,
      tl_out_a_corrupt_i => o_a_cor,
      tl_out_a_valid_i   => o_a_val,
      tl_out_a_ready_o   => o_a_rdy,
      tl_out_d_opcode_o  => o_d_op,
      tl_out_d_param_o   => o_d_par,
      tl_out_d_size_o    => o_d_sz,
      tl_out_d_source_o  => o_d_src,
      tl_out_d_sink_o    => o_d_snk,
      tl_out_d_denied_o  => o_d_den,
      tl_out_d_data_o    => o_d_dat,
      tl_out_d_corrupt_o => o_d_cor,
      tl_out_d_valid_o   => o_d_val,
      tl_out_d_ready_i   => o_d_rdy,
      tl_mam_a_opcode_o  => m_a_op,
      tl_mam_a_param_o   => m_a_par,
      tl_mam_a_size_o    => m_a_sz,
      tl_mam_a_source_o  => m_a_src,
      tl_mam_a_address_o => m_a_adr,
      tl_mam_a_mask_o    => m_a_msk,
      tl_mam_a_data_o    => m_a_dat,
      tl_mam_a_corrupt_o => m_a_cor,
      tl_mam_a_valid_o   => m_a_val,
      tl_mam_a_ready_i   => m_a_rdy,
      tl_mam_d_opcode_i  => m_d_op,
      tl_mam_d_param_i   => m_d_par,
      tl_mam_d_size_i    => m_d_sz,
      tl_mam_d_source_i  => m_d_src,
      tl_mam_d_sink_i    => m_d_snk,
      tl_mam_d_denied_i  => m_d_den,
      tl_mam_d_data_i    => m_d_dat,
      tl_mam_d_corrupt_i => m_d_cor,
      tl_mam_d_valid_i   => m_d_val,
      tl_mam_d_ready_o   => m_d_rdy
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_tl
    port map (
      tl_clk_i       => out_clk,
      tl_rst_i       => out_rst,
      tl_a_opcode_i  => o_a_op,
      tl_a_param_i   => o_a_par,
      tl_a_size_i    => o_a_sz,
      tl_a_source_i  => o_a_src,
      tl_a_address_i => o_a_adr,
      tl_a_mask_i    => o_a_msk,
      tl_a_data_i    => o_a_dat,
      tl_a_corrupt_i => o_a_cor,
      tl_a_valid_i   => o_a_val,
      tl_a_ready_o   => o_a_rdy,
      tl_d_opcode_o  => o_d_op,
      tl_d_param_o   => o_d_par,
      tl_d_size_o    => o_d_sz,
      tl_d_source_o  => o_d_src,
      tl_d_sink_o    => o_d_snk,
      tl_d_denied_o  => o_d_den,
      tl_d_data_o    => o_d_dat,
      tl_d_corrupt_o => o_d_cor,
      tl_d_valid_o   => o_d_val,
      tl_d_ready_i   => o_d_rdy
    );

  -- Expose the UART debug registers at module ID 2.
  u_uart : entity work.peripheral_dbg_soc_osd_dem_uart_tl
    generic map (
      DW => 32,
      AW => 16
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
      tl_a_opcode_i   => "000",
      tl_a_param_i    => "000",
      tl_a_size_i     => "000",
      tl_a_source_i   => "0000",
      tl_a_address_i  => (others => '0'),
      tl_a_mask_i     => "0000",
      tl_a_data_i     => (others => '0'),
      tl_a_corrupt_i  => '0',
      tl_a_valid_i    => '0',
      tl_a_ready_o    => open,
      tl_d_opcode_o   => open,
      tl_d_param_o    => open,
      tl_d_size_o     => open,
      tl_d_source_o   => open,
      tl_d_sink_o     => open,
      tl_d_denied_o   => open,
      tl_d_data_o     => open,
      tl_d_corrupt_o  => open,
      tl_d_valid_o    => open,
      tl_d_ready_i    => '0'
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
    report "PASS [osvvm/soc/tl]: 100% OSVVM coverage bins hit (4/4)";
    stop;

  end process p_stimulus;

end architecture test;
