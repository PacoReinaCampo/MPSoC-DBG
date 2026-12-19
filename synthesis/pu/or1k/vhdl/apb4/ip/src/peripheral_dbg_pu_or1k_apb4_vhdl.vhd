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
--              APB4 Bus Interface                                            --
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

entity peripheral_dbg_pu_or1k_apb4_vhdl is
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
    apb4_pclk_i               : in  std_logic;
    apb4_presetn_i            : in  std_logic;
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

    -- APB4 master interface
    m_apb4_psel               : out std_logic;
    m_apb4_penable            : out std_logic;
    m_apb4_paddr              : out std_logic_vector(31 downto 0);
    m_apb4_pwrite             : out std_logic;
    m_apb4_pwdata             : out std_logic_vector(31 downto 0);
    m_apb4_pstrb              : out std_logic_vector(3 downto 0);
    m_apb4_pprot              : out std_logic_vector(2 downto 0);
    m_apb4_prdata             : in  std_logic_vector(31 downto 0);
    m_apb4_pready             : in  std_logic;
    m_apb4_pslverr            : in  std_logic;

    -- APB4 slave interface
    s_apb4_psel               : in  std_logic;
    s_apb4_penable            : in  std_logic;
    s_apb4_paddr              : in  std_logic_vector(31 downto 0);
    s_apb4_pwrite             : in  std_logic;
    s_apb4_pwdata             : in  std_logic_vector(31 downto 0);
    s_apb4_pstrb              : in  std_logic_vector(3 downto 0);
    s_apb4_pprot              : in  std_logic_vector(2 downto 0);
    s_apb4_prdata             : out std_logic_vector(31 downto 0);
    s_apb4_pready             : out std_logic;
    s_apb4_pslverr            : out std_logic
  );
end entity peripheral_dbg_pu_or1k_apb4_vhdl;

architecture rtl of peripheral_dbg_pu_or1k_apb4_vhdl is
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
      apb4_pclk_i               => apb4_pclk_i,
      apb4_presetn_i            => apb4_presetn_i,
      apb4_psel_o               => m_apb4_psel,
      apb4_penable_o            => m_apb4_penable,
      apb4_paddr_o              => m_apb4_paddr,
      apb4_pwrite_o             => m_apb4_pwrite,
      apb4_pwdata_o             => m_apb4_pwdata,
      apb4_pstrb_o              => m_apb4_pstrb,
      apb4_pprot_o              => m_apb4_pprot,
      apb4_prdata_i             => m_apb4_prdata,
      apb4_pready_i             => m_apb4_pready,
      apb4_pslverr_i            => m_apb4_pslverr,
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
      apb4_jsp_psel_i           => s_apb4_psel,
      apb4_jsp_penable_i        => s_apb4_penable,
      apb4_jsp_paddr_i          => s_apb4_paddr,
      apb4_jsp_pwrite_i         => s_apb4_pwrite,
      apb4_jsp_pwdata_i         => s_apb4_pwdata,
      apb4_jsp_pstrb_i          => s_apb4_pstrb,
      apb4_jsp_pprot_i          => s_apb4_pprot,
      apb4_jsp_prdata_o         => s_apb4_prdata,
      apb4_jsp_pready_o         => s_apb4_pready,
      apb4_jsp_pslverr_o        => s_apb4_pslverr,
      int_o                     => int_o
    );

end architecture rtl;
