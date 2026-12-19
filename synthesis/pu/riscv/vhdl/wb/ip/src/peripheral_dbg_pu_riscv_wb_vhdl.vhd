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
use work.peripheral_dbg_pu_riscv_pkg.all;

entity peripheral_dbg_pu_riscv_wb_vhdl is
  port (
    -- Common and peripheral signals
    tck_i                     : in  std_logic;
    tdi_i                     : in  std_logic;
    tdo_o                     : out std_logic;
    tlr_i                     : in  std_logic;
    shift_dr_i                : in  std_logic;
    pause_dr_i                : in  std_logic;
    update_dr_i               : in  std_logic;
    capture_dr_i              : in  std_logic;
    debug_select_i            : in  std_logic;
    wb_clk_i                  : in  std_logic;
    wb_jsp_clk_i              : in  std_logic;
    wb_jsp_rst_i              : in  std_logic;
    jsp_int_o                 : out std_logic;
    cpu_clk_i                 : in  std_logic;
    cpu_rstn_i                : in  std_logic;
    cpu_addr_o                : out std_logic_vector(255 downto 0);
    cpu_data_i                : in  std_logic_vector(255 downto 0);
    cpu_data_o                : out std_logic_vector(255 downto 0);
    cpu_bp_i                  : in  std_logic_vector(7 downto 0);
    cpu_stall_o               : out std_logic_vector(7 downto 0);
    cpu_stb_o                 : out std_logic_vector(7 downto 0);
    cpu_we_o                  : out std_logic_vector(7 downto 0);
    cpu_ack_i                 : in  std_logic_vector(7 downto 0);

    -- Wishbone master interface
    m_wb_cyc                  : out std_logic;
    m_wb_stb                  : out std_logic;
    m_wb_cti                  : out std_logic_vector(2 downto 0);
    m_wb_bte                  : out std_logic_vector(1 downto 0);
    m_wb_we                   : out std_logic;
    m_wb_adr                  : out std_logic_vector(31 downto 0);
    m_wb_sel                  : out std_logic_vector(3 downto 0);
    m_wb_dat_mosi             : out std_logic_vector(31 downto 0);
    m_wb_dat_miso             : in  std_logic_vector(31 downto 0);
    m_wb_ack                  : in  std_logic;
    m_wb_err                  : in  std_logic;

    -- Wishbone slave interface
    s_wb_cyc                  : in  std_logic;
    s_wb_stb                  : in  std_logic;
    s_wb_we                   : in  std_logic;
    s_wb_adr                  : in  std_logic_vector(2 downto 0);
    s_wb_dat_miso             : out std_logic_vector(7 downto 0);
    s_wb_dat_mosi             : in  std_logic_vector(7 downto 0);
    s_wb_ack                  : out std_logic;
    s_wb_err                  : out std_logic
  );
end entity peripheral_dbg_pu_riscv_wb_vhdl;

architecture rtl of peripheral_dbg_pu_riscv_wb_vhdl is
  signal cpu_addr_o_int   : xyz_std_logic_matrix(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_data_i_int   : xyz_std_logic_matrix(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_data_o_int   : xyz_std_logic_matrix(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_bp_i_int     : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_stall_o_int  : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_stb_o_int    : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_we_o_int     : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_ack_i_int    : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
begin

  gen_x : for i in 0 to 1 generate
    gen_y : for j in 0 to 1 generate
      gen_z : for k in 0 to 1 generate
        constant n : integer := 4*i + 2*j + k;
      begin
        cpu_addr_o(32*n+31 downto 32*n)  <= cpu_addr_o_int(i, j, k)(0);
        cpu_data_i_int(i, j, k)(0)       <= cpu_data_i(32*n+31 downto 32*n);
        cpu_data_o(32*n+31 downto 32*n)  <= cpu_data_o_int(i, j, k)(0);
        cpu_bp_i_int(i, j, k)(0)         <= cpu_bp_i(n);
        cpu_stall_o(n)                   <= cpu_stall_o_int(i, j, k)(0);
        cpu_stb_o(n)                     <= cpu_stb_o_int(i, j, k)(0);
        cpu_we_o(n)                      <= cpu_we_o_int(i, j, k)(0);
        cpu_ack_i_int(i, j, k)(0)        <= cpu_ack_i(n);
      end generate;
    end generate;
  end generate;
  u_peripheral : entity work.peripheral_dbg_pu_riscv_top_wb
    port map (
      tck_i                     => tck_i,
      tdi_i                     => tdi_i,
      tdo_o                     => tdo_o,
      tlr_i                     => tlr_i,
      shift_dr_i                => shift_dr_i,
      pause_dr_i                => pause_dr_i,
      update_dr_i               => update_dr_i,
      capture_dr_i              => capture_dr_i,
      debug_select_i            => debug_select_i,
      wb_clk_i                  => wb_clk_i,
      wb_cyc_o                  => m_wb_cyc,
      wb_stb_o                  => m_wb_stb,
      wb_cti_o                  => m_wb_cti,
      wb_bte_o                  => m_wb_bte,
      wb_we_o                   => m_wb_we,
      wb_adr_o                  => m_wb_adr,
      wb_sel_o                  => m_wb_sel,
      wb_dat_o                  => m_wb_dat_mosi,
      wb_dat_i                  => m_wb_dat_miso,
      wb_ack_i                  => m_wb_ack,
      wb_err_i                  => m_wb_err,
      wb_jsp_clk_i              => wb_jsp_clk_i,
      wb_jsp_rst_i              => wb_jsp_rst_i,
      wb_jsp_cyc_i              => s_wb_cyc,
      wb_jsp_stb_i              => s_wb_stb,
      wb_jsp_we_i               => s_wb_we,
      wb_jsp_adr_i              => s_wb_adr,
      wb_jsp_dat_o              => s_wb_dat_miso,
      wb_jsp_dat_i              => s_wb_dat_mosi,
      wb_jsp_ack_o              => s_wb_ack,
      wb_jsp_err_o              => s_wb_err,
      jsp_int_o                 => jsp_int_o,
      cpu_clk_i                 => cpu_clk_i,
      cpu_rstn_i                => cpu_rstn_i,
      cpu_addr_o                => cpu_addr_o_int,
      cpu_data_i                => cpu_data_i_int,
      cpu_data_o                => cpu_data_o_int,
      cpu_bp_i                  => cpu_bp_i_int,
      cpu_stall_o               => cpu_stall_o_int,
      cpu_stb_o                 => cpu_stb_o_int,
      cpu_we_o                  => cpu_we_o_int,
      cpu_ack_i                 => cpu_ack_i_int
    );

end architecture rtl;
