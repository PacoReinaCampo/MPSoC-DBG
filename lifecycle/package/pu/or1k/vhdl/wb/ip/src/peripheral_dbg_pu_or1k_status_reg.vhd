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
--              PU-OR1K                                                       --
--              WishBone Bus Interface                          --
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
  use work.peripheral_dbg_pu_or1k_defines_pkg.all;

-- Bridge processor stall and reset controls to the debug interface.

entity peripheral_dbg_pu_or1k_status_reg is
  port (
    -- Clock and reset connections for the serial debug path.
    data_i      : in    std_logic_vector(DBG_OR1K_STATUS_LEN - 1 downto 0);
    we_i        : in    std_logic;
    tck_i       : in    std_logic;
    bp_i        : in    std_logic;
    rst_i       : in    std_logic;
    cpu_clk_i   : in    std_logic;
    cpu_stall_o : out   std_logic;
    cpu_rst_o   : out   std_logic;
    ctrl_reg_o  : out   std_logic_vector(DBG_OR1K_STATUS_LEN - 1 downto 0)
  );
end entity peripheral_dbg_pu_or1k_status_reg;

-- Implement the or1k status reg datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_status_reg is

  -- Track breakpoint and stall requests between the processor and debug clocks.
  signal cpu_reset      : std_logic;
  signal stall_bp       : std_logic;
  signal stall_bp_csff  : std_logic;
  signal stall_bp_tck   : std_logic;
  signal stall_reg      : std_logic;
  signal stall_reg_csff : std_logic;
  signal stall_reg_cpu  : std_logic;
  signal cpu_reset_csff : std_logic;

begin

  -- Update stall_bp on the rising edge of cpu_clk_i.
  p_stall_bp : process (cpu_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      stall_bp <= '0';
    elsif rising_edge(cpu_clk_i) then
      if (bp_i = '1') then
        stall_bp <= '1';
      elsif (stall_reg_cpu = '1') then
        stall_bp <= '0';
      end if;
    end if;

  end process p_stall_bp;

  -- Update stall_bp_csff, stall_bp_tck on the rising edge of tck_i.
  p_sync_tck : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      stall_bp_csff <= '0';
      stall_bp_tck  <= '0';
    elsif rising_edge(tck_i) then
      stall_bp_csff <= stall_bp;
      stall_bp_tck  <= stall_bp_csff;
    end if;

  end process p_sync_tck;

  -- Update stall_reg_csff, stall_reg_cpu on the rising edge of cpu_clk_i.
  p_sync_cpu : process (cpu_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      stall_reg_csff <= '0';
      stall_reg_cpu  <= '0';
    elsif rising_edge(cpu_clk_i) then
      stall_reg_csff <= stall_reg;
      stall_reg_cpu  <= stall_reg_csff;
    end if;

  end process p_sync_cpu;

  cpu_stall_o <= bp_i or stall_bp or stall_reg_cpu;

  -- Update stall_reg on the rising edge of tck_i.
  p_stall_reg : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      stall_reg <= '0';
    elsif rising_edge(tck_i) then
      if (stall_bp_tck = '1') then
        stall_reg <= '1';
      elsif (we_i = '1') then
        stall_reg <= data_i(0);
      end if;
    end if;

  end process p_stall_reg;

  -- Update cpu_reset on the rising edge of tck_i.
  p_cpu_reset : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      cpu_reset <= '0';
    elsif rising_edge(tck_i) then
      if (we_i = '1') then
        cpu_reset <= data_i(1);
      end if;
    end if;

  end process p_cpu_reset;

  -- Update cpu_reset_csff, cpu_rst_o on the rising edge of cpu_clk_i.
  p_sync_rst : process (cpu_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      cpu_reset_csff <= '0';
      cpu_rst_o      <= '0';
    elsif rising_edge(cpu_clk_i) then
      cpu_reset_csff <= cpu_reset;
      cpu_rst_o      <= cpu_reset_csff;
    end if;

  end process p_sync_rst;

  ctrl_reg_o <= cpu_reset & stall_reg;

end architecture rtl;
