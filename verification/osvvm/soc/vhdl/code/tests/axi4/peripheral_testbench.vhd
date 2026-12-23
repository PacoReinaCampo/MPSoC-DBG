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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Verify DII memory and UART accesses using the AXI4 memory model.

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
  signal m_awid         : std_logic_vector(3 downto 0);
  signal m_awcache      : std_logic_vector(3 downto 0);
  signal m_awqos        : std_logic_vector(3 downto 0);
  signal m_wstrb        : std_logic_vector(3 downto 0);
  signal m_bid          : std_logic_vector(3 downto 0);
  signal m_arid         : std_logic_vector(3 downto 0);
  signal m_arcache      : std_logic_vector(3 downto 0);
  signal m_arqos        : std_logic_vector(3 downto 0);
  signal m_rid          : std_logic_vector(3 downto 0);
  signal m_awaddr       : std_logic_vector(31 downto 0);
  signal m_wdata        : std_logic_vector(31 downto 0);
  signal m_araddr       : std_logic_vector(31 downto 0);
  signal m_rdata        : std_logic_vector(31 downto 0);
  signal m_awlen        : std_logic_vector(7 downto 0);
  signal m_arlen        : std_logic_vector(7 downto 0);
  signal m_awsize       : std_logic_vector(2 downto 0);
  signal m_awprot       : std_logic_vector(2 downto 0);
  signal m_arsize       : std_logic_vector(2 downto 0);
  signal m_arprot       : std_logic_vector(2 downto 0);
  signal m_awburst      : std_logic_vector(1 downto 0);
  signal m_bresp        : std_logic_vector(1 downto 0);
  signal m_arburst      : std_logic_vector(1 downto 0);
  signal m_rresp        : std_logic_vector(1 downto 0);
  signal m_awlock       : std_logic;
  signal m_awvalid      : std_logic;
  signal m_awready      : std_logic;
  signal m_wlast        : std_logic;
  signal m_wvalid       : std_logic;
  signal m_wready       : std_logic;
  signal m_bvalid       : std_logic;
  signal m_bready       : std_logic;
  signal m_arlock       : std_logic;
  signal m_arvalid      : std_logic;
  signal m_arready      : std_logic;
  signal m_rlast        : std_logic;
  signal m_rvalid       : std_logic;
  signal m_rready       : std_logic;

  -- Adapter outputs and return path from the RAM.
  signal out_clk   : std_logic;
  signal out_rst   : std_logic;
  signal out_rstn  : std_logic;
  signal o_awid    : std_logic_vector(3 downto 0);
  signal o_awcache : std_logic_vector(3 downto 0);
  signal o_awqos   : std_logic_vector(3 downto 0);
  signal o_wstrb   : std_logic_vector(3 downto 0);
  signal o_bid     : std_logic_vector(3 downto 0);
  signal o_arid    : std_logic_vector(3 downto 0);
  signal o_arcache : std_logic_vector(3 downto 0);
  signal o_arqos   : std_logic_vector(3 downto 0);
  signal o_rid     : std_logic_vector(3 downto 0);
  signal o_awaddr  : std_logic_vector(31 downto 0);
  signal o_wdata   : std_logic_vector(31 downto 0);
  signal o_araddr  : std_logic_vector(31 downto 0);
  signal o_rdata   : std_logic_vector(31 downto 0);
  signal o_awlen   : std_logic_vector(7 downto 0);
  signal o_arlen   : std_logic_vector(7 downto 0);
  signal o_awsize  : std_logic_vector(2 downto 0);
  signal o_awprot  : std_logic_vector(2 downto 0);
  signal o_arsize  : std_logic_vector(2 downto 0);
  signal o_arprot  : std_logic_vector(2 downto 0);
  signal o_awburst : std_logic_vector(1 downto 0);
  signal o_bresp   : std_logic_vector(1 downto 0);
  signal o_arburst : std_logic_vector(1 downto 0);
  signal o_rresp   : std_logic_vector(1 downto 0);
  signal o_awlock  : std_logic;
  signal o_awvalid : std_logic;
  signal o_awready : std_logic;
  signal o_wlast   : std_logic;
  signal o_wvalid  : std_logic;
  signal o_wready  : std_logic;
  signal o_bvalid  : std_logic;
  signal o_bready  : std_logic;
  signal o_arlock  : std_logic;
  signal o_arvalid : std_logic;
  signal o_arready : std_logic;
  signal o_rlast   : std_logic;
  signal o_rvalid  : std_logic;
  signal o_rready  : std_logic;

begin

  clk <= not clk after 5 ns;

  out_rstn <= not out_rst;

  -- Translate packets addressed to module 1 into memory bus transactions.
  u_mam : entity work.peripheral_dbg_soc_osd_mam_axi4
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
      axi4_awid_o     => m_awid,
      axi4_awaddr_o   => m_awaddr,
      axi4_awlen_o    => m_awlen,
      axi4_awsize_o   => m_awsize,
      axi4_awburst_o  => m_awburst,
      axi4_awlock_o   => m_awlock,
      axi4_awcache_o  => m_awcache,
      axi4_awprot_o   => m_awprot,
      axi4_awqos_o    => m_awqos,
      axi4_awvalid_o  => m_awvalid,
      axi4_awready_i  => m_awready,
      axi4_wdata_o    => m_wdata,
      axi4_wstrb_o    => m_wstrb,
      axi4_wlast_o    => m_wlast,
      axi4_wvalid_o   => m_wvalid,
      axi4_wready_i   => m_wready,
      axi4_bid_i      => m_bid,
      axi4_bresp_i    => m_bresp,
      axi4_bvalid_i   => m_bvalid,
      axi4_bready_o   => m_bready,
      axi4_arid_o     => m_arid,
      axi4_araddr_o   => m_araddr,
      axi4_arlen_o    => m_arlen,
      axi4_arsize_o   => m_arsize,
      axi4_arburst_o  => m_arburst,
      axi4_arlock_o   => m_arlock,
      axi4_arcache_o  => m_arcache,
      axi4_arprot_o   => m_arprot,
      axi4_arqos_o    => m_arqos,
      axi4_arvalid_o  => m_arvalid,
      axi4_arready_i  => m_arready,
      axi4_rid_i      => m_rid,
      axi4_rdata_i    => m_rdata,
      axi4_rresp_i    => m_rresp,
      axi4_rlast_i    => m_rlast,
      axi4_rvalid_i   => m_rvalid,
      axi4_rready_o   => m_rready
    );

  -- Route memory access module requests to the RAM with the normal master idle.
  u_adapter : entity work.peripheral_dbg_soc_mam_adapter_axi4
    generic map (
      PLEN      => 32,
      XLEN      => 32,
      USE_DEBUG => 1
    )
    port map (
      axi4_in_clk_i      => clk,
      axi4_in_rst_i      => rst,
      axi4_in_awid_i     => "0000",
      axi4_in_awaddr_i   => (others => '0'),
      axi4_in_awlen_i    => X"00",
      axi4_in_awsize_i   => "000",
      axi4_in_awburst_i  => "00",
      axi4_in_awlock_i   => '0',
      axi4_in_awcache_i  => "0000",
      axi4_in_awprot_i   => "000",
      axi4_in_awqos_i    => "0000",
      axi4_in_awvalid_i  => '0',
      axi4_in_awready_o  => open,
      axi4_in_wdata_i    => (others => '0'),
      axi4_in_wstrb_i    => "0000",
      axi4_in_wlast_i    => '0',
      axi4_in_wvalid_i   => '0',
      axi4_in_wready_o   => open,
      axi4_in_bid_o      => open,
      axi4_in_bresp_o    => open,
      axi4_in_bvalid_o   => open,
      axi4_in_bready_i   => '0',
      axi4_in_arid_i     => "0000",
      axi4_in_araddr_i   => (others => '0'),
      axi4_in_arlen_i    => X"00",
      axi4_in_arsize_i   => "000",
      axi4_in_arburst_i  => "00",
      axi4_in_arlock_i   => '0',
      axi4_in_arcache_i  => "0000",
      axi4_in_arprot_i   => "000",
      axi4_in_arqos_i    => "0000",
      axi4_in_arvalid_i  => '0',
      axi4_in_arready_o  => open,
      axi4_in_rid_o      => open,
      axi4_in_rdata_o    => open,
      axi4_in_rresp_o    => open,
      axi4_in_rlast_o    => open,
      axi4_in_rvalid_o   => open,
      axi4_in_rready_i   => '0',
      axi4_out_clk_i     => out_clk,
      axi4_out_rst_i     => out_rst,
      axi4_out_awid_i    => o_awid,
      axi4_out_awaddr_i  => o_awaddr,
      axi4_out_awlen_i   => o_awlen,
      axi4_out_awsize_i  => o_awsize,
      axi4_out_awburst_i => o_awburst,
      axi4_out_awlock_i  => o_awlock,
      axi4_out_awcache_i => o_awcache,
      axi4_out_awprot_i  => o_awprot,
      axi4_out_awqos_i   => o_awqos,
      axi4_out_awvalid_i => o_awvalid,
      axi4_out_awready_o => o_awready,
      axi4_out_wdata_i   => o_wdata,
      axi4_out_wstrb_i   => o_wstrb,
      axi4_out_wlast_i   => o_wlast,
      axi4_out_wvalid_i  => o_wvalid,
      axi4_out_wready_o  => o_wready,
      axi4_out_bid_o     => o_bid,
      axi4_out_bresp_o   => o_bresp,
      axi4_out_bvalid_o  => o_bvalid,
      axi4_out_bready_i  => o_bready,
      axi4_out_arid_i    => o_arid,
      axi4_out_araddr_i  => o_araddr,
      axi4_out_arlen_i   => o_arlen,
      axi4_out_arsize_i  => o_arsize,
      axi4_out_arburst_i => o_arburst,
      axi4_out_arlock_i  => o_arlock,
      axi4_out_arcache_i => o_arcache,
      axi4_out_arprot_i  => o_arprot,
      axi4_out_arqos_i   => o_arqos,
      axi4_out_arvalid_i => o_arvalid,
      axi4_out_arready_o => o_arready,
      axi4_out_rid_o     => o_rid,
      axi4_out_rdata_o   => o_rdata,
      axi4_out_rresp_o   => o_rresp,
      axi4_out_rlast_o   => o_rlast,
      axi4_out_rvalid_o  => o_rvalid,
      axi4_out_rready_i  => o_rready,
      axi4_mam_awid_o    => m_awid,
      axi4_mam_awaddr_o  => m_awaddr,
      axi4_mam_awlen_o   => m_awlen,
      axi4_mam_awsize_o  => m_awsize,
      axi4_mam_awburst_o => m_awburst,
      axi4_mam_awlock_o  => m_awlock,
      axi4_mam_awcache_o => m_awcache,
      axi4_mam_awprot_o  => m_awprot,
      axi4_mam_awqos_o   => m_awqos,
      axi4_mam_awvalid_o => m_awvalid,
      axi4_mam_awready_i => m_awready,
      axi4_mam_wdata_o   => m_wdata,
      axi4_mam_wstrb_o   => m_wstrb,
      axi4_mam_wlast_o   => m_wlast,
      axi4_mam_wvalid_o  => m_wvalid,
      axi4_mam_wready_i  => m_wready,
      axi4_mam_bid_i     => m_bid,
      axi4_mam_bresp_i   => m_bresp,
      axi4_mam_bvalid_i  => m_bvalid,
      axi4_mam_bready_o  => m_bready,
      axi4_mam_arid_o    => m_arid,
      axi4_mam_araddr_o  => m_araddr,
      axi4_mam_arlen_o   => m_arlen,
      axi4_mam_arsize_o  => m_arsize,
      axi4_mam_arburst_o => m_arburst,
      axi4_mam_arlock_o  => m_arlock,
      axi4_mam_arcache_o => m_arcache,
      axi4_mam_arprot_o  => m_arprot,
      axi4_mam_arqos_o   => m_arqos,
      axi4_mam_arvalid_o => m_arvalid,
      axi4_mam_arready_i => m_arready,
      axi4_mam_rid_i     => m_rid,
      axi4_mam_rdata_i   => m_rdata,
      axi4_mam_rresp_i   => m_rresp,
      axi4_mam_rlast_i   => m_rlast,
      axi4_mam_rvalid_i  => m_rvalid,
      axi4_mam_rready_o  => m_rready
    );

  -- Provide the readback target for debug writes.
  u_ram : entity work.peripheral_dbg_ram_b3_axi4
    port map (
      axi4_aclk_i    => out_clk,
      axi4_aresetn_i => out_rstn,
      axi4_awid_i    => o_awid,
      axi4_awaddr_i  => o_awaddr,
      axi4_awlen_i   => o_awlen,
      axi4_awsize_i  => o_awsize,
      axi4_awburst_i => o_awburst,
      axi4_awlock_i  => o_awlock,
      axi4_awcache_i => o_awcache,
      axi4_awprot_i  => o_awprot,
      axi4_awqos_i   => o_awqos,
      axi4_awvalid_i => o_awvalid,
      axi4_awready_o => o_awready,
      axi4_wdata_i   => o_wdata,
      axi4_wstrb_i   => o_wstrb,
      axi4_wlast_i   => o_wlast,
      axi4_wvalid_i  => o_wvalid,
      axi4_wready_o  => o_wready,
      axi4_bid_o     => o_bid,
      axi4_bresp_o   => o_bresp,
      axi4_bvalid_o  => o_bvalid,
      axi4_bready_i  => o_bready,
      axi4_arid_i    => o_arid,
      axi4_araddr_i  => o_araddr,
      axi4_arlen_i   => o_arlen,
      axi4_arsize_i  => o_arsize,
      axi4_arburst_i => o_arburst,
      axi4_arlock_i  => o_arlock,
      axi4_arcache_i => o_arcache,
      axi4_arprot_i  => o_arprot,
      axi4_arqos_i   => o_arqos,
      axi4_arvalid_i => o_arvalid,
      axi4_arready_o => o_arready,
      axi4_rid_o     => o_rid,
      axi4_rdata_o   => o_rdata,
      axi4_rresp_o   => o_rresp,
      axi4_rlast_o   => o_rlast,
      axi4_rvalid_o  => o_rvalid,
      axi4_rready_i  => o_rready
    );

  -- Expose the UART debug registers at module ID 2.
  u_uart : entity work.peripheral_dbg_soc_osd_dem_uart_axi4
    generic map (
      DW  => 32,
      AW  => 16,
      IDW => 4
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
      axi4_awid_i     => "0000",
      axi4_awaddr_i   => (others => '0'),
      axi4_awlen_i    => X"00",
      axi4_awsize_i   => "000",
      axi4_awburst_i  => "00",
      axi4_awlock_i   => '0',
      axi4_awcache_i  => "0000",
      axi4_awprot_i   => "000",
      axi4_awqos_i    => "0000",
      axi4_awvalid_i  => '0',
      axi4_awready_o  => open,
      axi4_wdata_i    => (others => '0'),
      axi4_wstrb_i    => "0000",
      axi4_wlast_i    => '0',
      axi4_wvalid_i   => '0',
      axi4_wready_o   => open,
      axi4_bid_o      => open,
      axi4_bresp_o    => open,
      axi4_bvalid_o   => open,
      axi4_bready_i   => '0',
      axi4_arid_i     => "0000",
      axi4_araddr_i   => (others => '0'),
      axi4_arlen_i    => X"00",
      axi4_arsize_i   => "000",
      axi4_arburst_i  => "00",
      axi4_arlock_i   => '0',
      axi4_arcache_i  => "0000",
      axi4_arprot_i   => "000",
      axi4_arqos_i    => "0000",
      axi4_arvalid_i  => '0',
      axi4_arready_o  => open,
      axi4_rid_o      => open,
      axi4_rdata_o    => open,
      axi4_rresp_o    => open,
      axi4_rlast_o    => open,
      axi4_rvalid_o   => open,
      axi4_rready_i   => '0'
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
    report "PASS [osvvm/soc/axi4]: 100% OSVVM coverage bins hit (4/4)";
    stop;

  end process p_stimulus;

end architecture test;
