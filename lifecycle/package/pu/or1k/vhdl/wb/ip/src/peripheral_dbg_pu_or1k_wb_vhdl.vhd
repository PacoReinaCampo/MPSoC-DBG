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
--              PU-OR1K                                                       --
--              Wishbone Bus Interface                                        --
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

entity peripheral_dbg_pu_or1k_wb_vhdl is
  port (
    -- Common and peripheral signals
    tck_i                     : in  std_logic;
    tdi_i                     : in  std_logic;
    tdo_o                     : out std_logic;
    rst_i                     : in  std_logic;
    shift_dr_i                : in  std_logic;
    pause_dr_i                : in  std_logic;
    update_dr_i               : in  std_logic;
    capture_dr_i              : in  std_logic;
    debug_select_i            : in  std_logic;
    wb_clk_i                  : in  std_logic;
    wb_rst_i                  : in  std_logic;
    cpu0_clk_i                : in  std_logic;
    cpu0_addr_o               : out std_logic_vector(31 downto 0);
    cpu0_data_i               : in  std_logic_vector(31 downto 0);
    cpu0_data_o               : out std_logic_vector(31 downto 0);
    cpu0_bp_i                 : in  std_logic;
    cpu0_stall_o              : out std_logic;
    cpu0_stb_o                : out std_logic;
    cpu0_we_o                 : out std_logic;
    cpu0_ack_i                : in  std_logic;
    cpu0_rst_o                : out std_logic;
    cpu1_clk_i                : in  std_logic;
    cpu1_addr_o               : out std_logic_vector(31 downto 0);
    cpu1_data_i               : in  std_logic_vector(31 downto 0);
    cpu1_data_o               : out std_logic_vector(31 downto 0);
    cpu1_bp_i                 : in  std_logic;
    cpu1_stall_o              : out std_logic;
    cpu1_stb_o                : out std_logic;
    cpu1_we_o                 : out std_logic;
    cpu1_ack_i                : in  std_logic;
    cpu1_rst_o                : out std_logic;
    int_o                     : out std_logic;

    -- Wishbone master interface
    m_wb_adr                  : out std_logic_vector(31 downto 0);
    m_wb_dat_mosi             : out std_logic_vector(31 downto 0);
    m_wb_dat_miso             : in  std_logic_vector(31 downto 0);
    m_wb_cyc                  : out std_logic;
    m_wb_stb                  : out std_logic;
    m_wb_sel                  : out std_logic_vector(3 downto 0);
    m_wb_we                   : out std_logic;
    m_wb_ack                  : in  std_logic;
    m_wb_cab                  : out std_logic;
    m_wb_err                  : in  std_logic;
    m_wb_cti                  : out std_logic_vector(2 downto 0);
    m_wb_bte                  : out std_logic_vector(1 downto 0);

    -- Wishbone slave interface
    s_wb_adr                  : in  std_logic_vector(31 downto 0);
    s_wb_dat_miso             : out std_logic_vector(31 downto 0);
    s_wb_dat_mosi             : in  std_logic_vector(31 downto 0);
    s_wb_cyc                  : in  std_logic;
    s_wb_stb                  : in  std_logic;
    s_wb_sel                  : in  std_logic_vector(3 downto 0);
    s_wb_we                   : in  std_logic;
    s_wb_ack                  : out std_logic;
    s_wb_cab                  : in  std_logic;
    s_wb_err                  : out std_logic;
    s_wb_cti                  : in  std_logic_vector(2 downto 0);
    s_wb_bte                  : in  std_logic_vector(1 downto 0)
  );
end entity peripheral_dbg_pu_or1k_wb_vhdl;

architecture rtl of peripheral_dbg_pu_or1k_wb_vhdl is
begin

  u_peripheral : entity work.peripheral_dbg_pu_or1k_top
    port map (
      tck_i                     => tck_i,
      tdi_i                     => tdi_i,
      tdo_o                     => tdo_o,
      rst_i                     => rst_i,
      shift_dr_i                => shift_dr_i,
      pause_dr_i                => pause_dr_i,
      update_dr_i               => update_dr_i,
      capture_dr_i              => capture_dr_i,
      debug_select_i            => debug_select_i,
      wb_clk_i                  => wb_clk_i,
      wb_rst_i                  => wb_rst_i,
      wb_adr_o                  => m_wb_adr,
      wb_dat_o                  => m_wb_dat_mosi,
      wb_dat_i                  => m_wb_dat_miso,
      wb_cyc_o                  => m_wb_cyc,
      wb_stb_o                  => m_wb_stb,
      wb_sel_o                  => m_wb_sel,
      wb_we_o                   => m_wb_we,
      wb_ack_i                  => m_wb_ack,
      wb_cab_o                  => m_wb_cab,
      wb_err_i                  => m_wb_err,
      wb_cti_o                  => m_wb_cti,
      wb_bte_o                  => m_wb_bte,
      cpu0_clk_i                => cpu0_clk_i,
      cpu0_addr_o               => cpu0_addr_o,
      cpu0_data_i               => cpu0_data_i,
      cpu0_data_o               => cpu0_data_o,
      cpu0_bp_i                 => cpu0_bp_i,
      cpu0_stall_o              => cpu0_stall_o,
      cpu0_stb_o                => cpu0_stb_o,
      cpu0_we_o                 => cpu0_we_o,
      cpu0_ack_i                => cpu0_ack_i,
      cpu0_rst_o                => cpu0_rst_o,
      cpu1_clk_i                => cpu1_clk_i,
      cpu1_addr_o               => cpu1_addr_o,
      cpu1_data_i               => cpu1_data_i,
      cpu1_data_o               => cpu1_data_o,
      cpu1_bp_i                 => cpu1_bp_i,
      cpu1_stall_o              => cpu1_stall_o,
      cpu1_stb_o                => cpu1_stb_o,
      cpu1_we_o                 => cpu1_we_o,
      cpu1_ack_i                => cpu1_ack_i,
      cpu1_rst_o                => cpu1_rst_o,
      wb_jsp_adr_i              => s_wb_adr,
      wb_jsp_dat_o              => s_wb_dat_miso,
      wb_jsp_dat_i              => s_wb_dat_mosi,
      wb_jsp_cyc_i              => s_wb_cyc,
      wb_jsp_stb_i              => s_wb_stb,
      wb_jsp_sel_i              => s_wb_sel,
      wb_jsp_we_i               => s_wb_we,
      wb_jsp_ack_o              => s_wb_ack,
      wb_jsp_cab_i              => s_wb_cab,
      wb_jsp_err_o              => s_wb_err,
      wb_jsp_cti_i              => s_wb_cti,
      wb_jsp_bte_i              => s_wb_bte,
      int_o                     => int_o
    );

end architecture rtl;
