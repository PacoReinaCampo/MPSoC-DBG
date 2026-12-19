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

entity peripheral_dbg_pu_or1k_ahb4_vhdl is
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
    ahb4_clk_i                : in  std_logic;
    ahb4_rstn_i               : in  std_logic;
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

    -- AHB4 master interface
    m_ahb4_hsel               : out std_logic;
    m_ahb4_haddr              : out std_logic_vector(31 downto 0);
    m_ahb4_hwdata             : out std_logic_vector(31 downto 0);
    m_ahb4_hrdata             : in  std_logic_vector(31 downto 0);
    m_ahb4_hwrite             : out std_logic;
    m_ahb4_hsize              : out std_logic_vector(2 downto 0);
    m_ahb4_hburst             : out std_logic_vector(2 downto 0);
    m_ahb4_hprot              : out std_logic_vector(3 downto 0);
    m_ahb4_htrans             : out std_logic_vector(1 downto 0);
    m_ahb4_hmastlock          : out std_logic;
    m_ahb4_hready             : in  std_logic;
    m_ahb4_hresp              : in  std_logic;

    -- AHB4 slave interface
    s_ahb4_hsel               : in  std_logic;
    s_ahb4_haddr              : in  std_logic_vector(31 downto 0);
    s_ahb4_hwdata             : in  std_logic_vector(31 downto 0);
    s_ahb4_hrdata             : out std_logic_vector(31 downto 0);
    s_ahb4_hwrite             : in  std_logic;
    s_ahb4_hsize              : in  std_logic_vector(2 downto 0);
    s_ahb4_hburst             : in  std_logic_vector(2 downto 0);
    s_ahb4_hprot              : in  std_logic_vector(3 downto 0);
    s_ahb4_htrans             : in  std_logic_vector(1 downto 0);
    s_ahb4_hmastlock          : in  std_logic;
    s_ahb4_hready             : in  std_logic;
    s_ahb4_hreadyout          : out std_logic;
    s_ahb4_hresp              : out std_logic
  );
end entity peripheral_dbg_pu_or1k_ahb4_vhdl;

architecture rtl of peripheral_dbg_pu_or1k_ahb4_vhdl is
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
      ahb4_clk_i                => ahb4_clk_i,
      ahb4_rstn_i               => ahb4_rstn_i,
      ahb4_hsel_o               => m_ahb4_hsel,
      ahb4_haddr_o              => m_ahb4_haddr,
      ahb4_hwdata_o             => m_ahb4_hwdata,
      ahb4_hrdata_i             => m_ahb4_hrdata,
      ahb4_hwrite_o             => m_ahb4_hwrite,
      ahb4_hsize_o              => m_ahb4_hsize,
      ahb4_hburst_o             => m_ahb4_hburst,
      ahb4_hprot_o              => m_ahb4_hprot,
      ahb4_htrans_o             => m_ahb4_htrans,
      ahb4_hmastlock_o          => m_ahb4_hmastlock,
      ahb4_hready_i             => m_ahb4_hready,
      ahb4_hresp_i              => m_ahb4_hresp,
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
      ahb4_jsp_hsel_i           => s_ahb4_hsel,
      ahb4_jsp_haddr_i          => s_ahb4_haddr,
      ahb4_jsp_hwdata_i         => s_ahb4_hwdata,
      ahb4_jsp_hrdata_o         => s_ahb4_hrdata,
      ahb4_jsp_hwrite_i         => s_ahb4_hwrite,
      ahb4_jsp_hsize_i          => s_ahb4_hsize,
      ahb4_jsp_hburst_i         => s_ahb4_hburst,
      ahb4_jsp_hprot_i          => s_ahb4_hprot,
      ahb4_jsp_htrans_i         => s_ahb4_htrans,
      ahb4_jsp_hmastlock_i      => s_ahb4_hmastlock,
      ahb4_jsp_hready_i         => s_ahb4_hready,
      ahb4_jsp_hready_o         => s_ahb4_hreadyout,
      ahb4_jsp_hresp_o          => s_ahb4_hresp,
      int_o                     => int_o
    );

end architecture rtl;
