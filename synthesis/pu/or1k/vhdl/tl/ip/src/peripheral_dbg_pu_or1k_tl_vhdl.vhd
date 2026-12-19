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
--              TileLink Bus Interface                                        --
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

entity peripheral_dbg_pu_or1k_tl_vhdl is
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
    tl_clk_i                  : in  std_logic;
    tl_rst_i                  : in  std_logic;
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

    -- TileLink master interface
    m_tl_a_opcode             : out std_logic_vector(2 downto 0);
    m_tl_a_param              : out std_logic_vector(2 downto 0);
    m_tl_a_size               : out std_logic_vector(1 downto 0);
    m_tl_a_source             : out std_logic_vector(3 downto 0);
    m_tl_a_address            : out std_logic_vector(31 downto 0);
    m_tl_a_mask               : out std_logic_vector(3 downto 0);
    m_tl_a_data               : out std_logic_vector(31 downto 0);
    m_tl_a_corrupt            : out std_logic;
    m_tl_a_valid              : out std_logic;
    m_tl_a_ready              : in  std_logic;
    m_tl_d_opcode             : in  std_logic_vector(2 downto 0);
    m_tl_d_param              : in  std_logic_vector(1 downto 0);
    m_tl_d_size               : in  std_logic_vector(1 downto 0);
    m_tl_d_source             : in  std_logic_vector(3 downto 0);
    m_tl_d_sink               : in  std_logic;
    m_tl_d_denied             : in  std_logic;
    m_tl_d_data               : in  std_logic_vector(31 downto 0);
    m_tl_d_corrupt            : in  std_logic;
    m_tl_d_valid              : in  std_logic;
    m_tl_d_ready              : out std_logic;

    -- TileLink slave interface
    s_tl_a_opcode             : in  std_logic_vector(2 downto 0);
    s_tl_a_param              : in  std_logic_vector(2 downto 0);
    s_tl_a_size               : in  std_logic_vector(1 downto 0);
    s_tl_a_source             : in  std_logic_vector(3 downto 0);
    s_tl_a_address            : in  std_logic_vector(31 downto 0);
    s_tl_a_mask               : in  std_logic_vector(3 downto 0);
    s_tl_a_data               : in  std_logic_vector(31 downto 0);
    s_tl_a_corrupt            : in  std_logic;
    s_tl_a_valid              : in  std_logic;
    s_tl_a_ready              : out std_logic;
    s_tl_d_opcode             : out std_logic_vector(2 downto 0);
    s_tl_d_param              : out std_logic_vector(1 downto 0);
    s_tl_d_size               : out std_logic_vector(1 downto 0);
    s_tl_d_source             : out std_logic_vector(3 downto 0);
    s_tl_d_sink               : out std_logic;
    s_tl_d_denied             : out std_logic;
    s_tl_d_data               : out std_logic_vector(31 downto 0);
    s_tl_d_corrupt            : out std_logic;
    s_tl_d_valid              : out std_logic;
    s_tl_d_ready              : in  std_logic
  );
end entity peripheral_dbg_pu_or1k_tl_vhdl;

architecture rtl of peripheral_dbg_pu_or1k_tl_vhdl is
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
      tl_clk_i                  => tl_clk_i,
      tl_rst_i                  => tl_rst_i,
      tl_a_opcode_o             => m_tl_a_opcode,
      tl_a_param_o              => m_tl_a_param,
      tl_a_size_o               => m_tl_a_size,
      tl_a_source_o             => m_tl_a_source,
      tl_a_address_o            => m_tl_a_address,
      tl_a_mask_o               => m_tl_a_mask,
      tl_a_data_o               => m_tl_a_data,
      tl_a_corrupt_o            => m_tl_a_corrupt,
      tl_a_valid_o              => m_tl_a_valid,
      tl_a_ready_i              => m_tl_a_ready,
      tl_d_opcode_i             => m_tl_d_opcode,
      tl_d_param_i              => m_tl_d_param,
      tl_d_size_i               => m_tl_d_size,
      tl_d_source_i             => m_tl_d_source,
      tl_d_sink_i               => m_tl_d_sink,
      tl_d_denied_i             => m_tl_d_denied,
      tl_d_data_i               => m_tl_d_data,
      tl_d_corrupt_i            => m_tl_d_corrupt,
      tl_d_valid_i              => m_tl_d_valid,
      tl_d_ready_o              => m_tl_d_ready,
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
      tl_jsp_a_opcode_i         => s_tl_a_opcode,
      tl_jsp_a_param_i          => s_tl_a_param,
      tl_jsp_a_size_i           => s_tl_a_size,
      tl_jsp_a_source_i         => s_tl_a_source,
      tl_jsp_a_address_i        => s_tl_a_address,
      tl_jsp_a_mask_i           => s_tl_a_mask,
      tl_jsp_a_data_i           => s_tl_a_data,
      tl_jsp_a_corrupt_i        => s_tl_a_corrupt,
      tl_jsp_a_valid_i          => s_tl_a_valid,
      tl_jsp_a_ready_o          => s_tl_a_ready,
      tl_jsp_d_opcode_o         => s_tl_d_opcode,
      tl_jsp_d_param_o          => s_tl_d_param,
      tl_jsp_d_size_o           => s_tl_d_size,
      tl_jsp_d_source_o         => s_tl_d_source,
      tl_jsp_d_sink_o           => s_tl_d_sink,
      tl_jsp_d_denied_o         => s_tl_d_denied,
      tl_jsp_d_data_o           => s_tl_d_data,
      tl_jsp_d_corrupt_o        => s_tl_d_corrupt,
      tl_jsp_d_valid_o          => s_tl_d_valid,
      tl_jsp_d_ready_i          => s_tl_d_ready,
      int_o                     => int_o
    );

end architecture rtl;
