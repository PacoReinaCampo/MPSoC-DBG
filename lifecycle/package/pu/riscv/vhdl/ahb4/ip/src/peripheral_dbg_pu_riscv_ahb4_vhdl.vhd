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
--              MPSoC-DBG CPU                                                 --
--              Debug Interface                                               --
--              AHB4 Bus Interface                                            --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2018-2019 by the author(s)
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
--   Nathan Yawn <nathan.yawn@opencores.org>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use work.peripheral_dbg_pu_riscv_pkg.all;

-- Adapt the debug interfaces for IP packaging.

entity peripheral_dbg_pu_riscv_ahb4_vhdl is
  port (
    -- Common and peripheral signals
    tck_i          : in    std_logic;
    tdi_i          : in    std_logic;
    tdo_o          : out   std_logic;
    tlr_i          : in    std_logic;
    shift_dr_i     : in    std_logic;
    pause_dr_i     : in    std_logic;
    update_dr_i    : in    std_logic;
    capture_dr_i   : in    std_logic;
    debug_select_i : in    std_logic;
    hclk           : in    std_logic;
    hreset_n       : in    std_logic;
    preset_n       : in    std_logic;
    pclk           : in    std_logic;
    int_o          : out   std_logic;
    cpu_clk_i      : in    std_logic;
    cpu_rstn_i     : in    std_logic;
    cpu_addr_o     : out   std_logic_vector(255 downto 0);
    cpu_data_i     : in    std_logic_vector(255 downto 0);
    cpu_data_o     : out   std_logic_vector(255 downto 0);
    cpu_bp_i       : in    std_logic_vector(7 downto 0);
    cpu_stall_o    : out   std_logic_vector(7 downto 0);
    cpu_stb_o      : out   std_logic_vector(7 downto 0);
    cpu_we_o       : out   std_logic_vector(7 downto 0);
    cpu_ack_i      : in    std_logic_vector(7 downto 0);

    -- AHB4 master interface
    m_ahb4_hsel      : out   std_logic;
    m_ahb4_haddr     : out   std_logic_vector(31 downto 0);
    m_ahb4_hwdata    : out   std_logic_vector(31 downto 0);
    m_ahb4_hrdata    : in    std_logic_vector(31 downto 0);
    m_ahb4_hwrite    : out   std_logic;
    m_ahb4_hsize     : out   std_logic_vector(2 downto 0);
    m_ahb4_hburst    : out   std_logic_vector(2 downto 0);
    m_ahb4_hprot     : out   std_logic_vector(3 downto 0);
    m_ahb4_htrans    : out   std_logic_vector(1 downto 0);
    m_ahb4_hmastlock : out   std_logic;
    m_ahb4_hready    : in    std_logic;
    m_ahb4_hresp     : in    std_logic;

    -- APB4 slave interface
    s_apb4_psel    : in    std_logic;
    s_apb4_penable : in    std_logic;
    s_apb4_pwrite  : in    std_logic;
    s_apb4_paddr   : in    std_logic_vector(31 downto 0);
    s_apb4_pwdata  : in    std_logic_vector(31 downto 0);
    s_apb4_prdata  : out   std_logic_vector(31 downto 0);
    s_apb4_pready  : out   std_logic;
    s_apb4_pslverr : out   std_logic
  );
end entity peripheral_dbg_pu_riscv_ahb4_vhdl;

-- Implement the riscv AHB4 vhdl datapath and control.

architecture rtl of peripheral_dbg_pu_riscv_ahb4_vhdl is

  -- Map the flat processor interface to the tile and core indices.
  signal cpu_addr_o_int  : xyz_std_logic_matrix_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_data_i_int  : xyz_std_logic_matrix_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_data_o_int  : xyz_std_logic_matrix_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_bp_i_int    : xyz_std_logic_vector_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_stall_o_int : xyz_std_logic_vector_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_stb_o_int   : xyz_std_logic_vector_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_we_o_int    : xyz_std_logic_vector_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_ack_i_int   : xyz_std_logic_vector_t(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);

begin

  -- Replicate the tile connections along the X axis.

  gen_x : for i in 0 to 1 generate
    -- Replicate the tile connections along the Y axis.

    gen_y : for j in 0 to 1 generate
      -- Replicate the tile connections along the Z axis.

      gen_z : for k in 0 to 1 generate
        -- Flatten the three tile coordinates into a single vector index.
        constant TILE_INDEX : integer := 4 * i + 2 * j + k;

      begin
        cpu_addr_o(32 * TILE_INDEX + 31 downto 32 * TILE_INDEX) <= cpu_addr_o_int(i, j, k)(0);
        cpu_data_i_int(i, j, k)(0)                              <= cpu_data_i(32 * TILE_INDEX + 31 downto 32 * TILE_INDEX);
        cpu_data_o(32 * TILE_INDEX + 31 downto 32 * TILE_INDEX) <= cpu_data_o_int(i, j, k)(0);
        cpu_bp_i_int(i, j, k)(0)                                <= cpu_bp_i(TILE_INDEX);
        cpu_stall_o(TILE_INDEX)                                 <= cpu_stall_o_int(i, j, k)(0);
        cpu_stb_o(TILE_INDEX)                                   <= cpu_stb_o_int(i, j, k)(0);
        cpu_we_o(TILE_INDEX)                                    <= cpu_we_o_int(i, j, k)(0);
        cpu_ack_i_int(i, j, k)(0)                               <= cpu_ack_i(TILE_INDEX);
      end generate gen_z;

    end generate gen_y;

  end generate gen_x;

  s_apb4_prdata(31 downto 8) <= (others => '0');
  -- Connect the peripheral interface.
  u_peripheral : entity work.peripheral_dbg_pu_riscv_top_ahb4
    port map (
      tck_i          => tck_i,
      tdi_i          => tdi_i,
      tdo_o          => tdo_o,
      tlr_i          => tlr_i,
      shift_dr_i     => shift_dr_i,
      pause_dr_i     => pause_dr_i,
      update_dr_i    => update_dr_i,
      capture_dr_i   => capture_dr_i,
      debug_select_i => debug_select_i,
      hclk           => hclk,
      hreset_n       => hreset_n,
      dbg_hsel       => m_ahb4_hsel,
      dbg_haddr      => m_ahb4_haddr,
      dbg_hwdata     => m_ahb4_hwdata,
      dbg_hrdata     => m_ahb4_hrdata,
      dbg_hwrite     => m_ahb4_hwrite,
      dbg_hsize      => m_ahb4_hsize,
      dbg_hburst     => m_ahb4_hburst,
      dbg_hprot      => m_ahb4_hprot,
      dbg_htrans     => m_ahb4_htrans,
      dbg_hmastlock  => m_ahb4_hmastlock,
      dbg_hready     => m_ahb4_hready,
      dbg_hresp      => m_ahb4_hresp,
      preset_n       => preset_n,
      pclk           => pclk,
      jsp_psel       => s_apb4_psel,
      jsp_penable    => s_apb4_penable,
      jsp_pwrite     => s_apb4_pwrite,
      jsp_paddr      => s_apb4_paddr(4 downto 2),
      jsp_pwdata     => s_apb4_pwdata(7 downto 0),
      jsp_prdata     => s_apb4_prdata(7 downto 0),
      jsp_pready     => s_apb4_pready,
      jsp_pslverr    => s_apb4_pslverr,
      int_o          => int_o,
      cpu_clk_i      => cpu_clk_i,
      cpu_rstn_i     => cpu_rstn_i,
      cpu_addr_o     => cpu_addr_o_int,
      cpu_data_i     => cpu_data_i_int,
      cpu_data_o     => cpu_data_o_int,
      cpu_bp_i       => cpu_bp_i_int,
      cpu_stall_o    => cpu_stall_o_int,
      cpu_stb_o      => cpu_stb_o_int,
      cpu_we_o       => cpu_we_o_int,
      cpu_ack_i      => cpu_ack_i_int
    );

end architecture rtl;
