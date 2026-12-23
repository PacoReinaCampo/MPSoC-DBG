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
--              AMBA4 AHB-Lite Bus Interface                    --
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

-- Transfer a four-bit value between clock domains with request and acknowledge toggles.

entity peripheral_dbg_pu_or1k_syncreg is
  port (
    -- Clock and reset connections for the transfer logic.
    clk_a    : in    std_logic;
    clk_b    : in    std_logic;
    rst      : in    std_logic;
    data_in  : in    std_logic_vector(3 downto 0);
    data_out : out   std_logic_vector(3 downto 0)
  );
end entity peripheral_dbg_pu_or1k_syncreg;

-- Implement the or1k syncreg datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_syncreg is

  component peripheral_dbg_pu_or1k_syncflop is
    port (
      -- Sample the incoming toggle with the destination clock.
      dest_clk  : in    std_logic;
      d_set     : in    std_logic;
      d_rst     : in    std_logic;
      reset     : in    std_logic;
      toggle_in : in    std_logic;
      d_out     : out   std_logic
    );
  end component;

  -- Allow another sample after the destination acknowledges the previous update.
  signal reg_a          : std_logic_vector(3 downto 0);
  signal reg_b          : std_logic_vector(3 downto 0);
  signal strobe_toggle  : std_logic;
  signal ack_toggle     : std_logic;
  signal a_not_equal    : std_logic;
  signal a_enable       : std_logic;
  signal strobe_sff_out : std_logic;
  signal ack_sff_out    : std_logic;

begin

  a_not_equal <= '1' when (data_in /= reg_a) else '0';
  a_enable    <= a_not_equal and ack_sff_out;
  data_out    <= reg_b;

  -- Update reg_a, strobe_toggle on the rising edge of clk_a.
  p_clka : process (clk_a, rst)
  begin

    if (rst = '1') then
      reg_a         <= (others => '0');
      strobe_toggle <= '0';
    elsif rising_edge(clk_a) then
      if (a_enable = '1') then
        reg_a         <= data_in;
        strobe_toggle <= not strobe_toggle;
      end if;
    end if;

  end process p_clka;

  -- Update reg_b, ack_toggle on the rising edge of clk_b.
  p_clkb : process (clk_b, rst)
  begin

    if (rst = '1') then
      reg_b      <= (others => '0');
      ack_toggle <= '1';
    elsif rising_edge(clk_b) then
      if (strobe_sff_out = '1') then
        reg_b      <= reg_a;
        ack_toggle <= not ack_toggle;
      end if;
    end if;

  end process p_clkb;

  -- Connect the strobe synchronizer interface.
  u_strobe_sff : peripheral_dbg_pu_or1k_syncflop
    port map (
      dest_clk  => clk_b,
      d_set     => '0',
      d_rst     => strobe_sff_out,
      reset     => rst,
      toggle_in => strobe_toggle,
      d_out     => strobe_sff_out
    );

  -- Connect the acknowledgment synchronizer interface.
  u_ack_sff : peripheral_dbg_pu_or1k_syncflop
    port map (
      dest_clk  => clk_a,
      d_set     => '0',
      d_rst     => a_enable,
      reset     => rst,
      toggle_in => ack_toggle,
      d_out     => ack_sff_out
    );

end architecture rtl;
