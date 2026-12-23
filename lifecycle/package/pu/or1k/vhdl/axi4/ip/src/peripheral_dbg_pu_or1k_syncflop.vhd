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
--              AMBA4 AXI4 Bus Interface                        --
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

-- Synchronize a toggle into the destination clock domain.

entity peripheral_dbg_pu_or1k_syncflop is
  port (
    -- Sample the incoming toggle with the destination clock.
    dest_clk  : in    std_logic;
    d_set     : in    std_logic;
    d_rst     : in    std_logic;
    reset     : in    std_logic;
    toggle_in : in    std_logic;
    d_out     : out   std_logic
  );
end entity peripheral_dbg_pu_or1k_syncflop;

-- Implement the or1k syncflop datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_syncflop is

  -- Successive clock samples for toggle detection.
  signal sync1    : std_logic;
  signal sync2    : std_logic;
  signal syncprev : std_logic;
  signal srflop   : std_logic;
  signal syncxor  : std_logic;
  signal srinput  : std_logic;

begin

  syncxor <= sync2 xor syncprev;
  srinput <= syncxor or d_set;
  d_out   <= srflop or syncxor;

  -- Update sync1, sync2 on the rising edge of dest_clk.
  p_sync : process (dest_clk, reset)
  begin

    if (reset = '1') then
      sync1    <= '0';
      sync2    <= '0';
      syncprev <= '0';
      srflop   <= '0';
    elsif rising_edge(dest_clk) then
      sync1    <= toggle_in;
      sync2    <= sync1;
      syncprev <= sync2;
      if (d_rst = '1') then
        srflop <= '0';
      elsif (srinput = '1') then
        srflop <= '1';
      end if;
    end if;

  end process p_sync;

end architecture rtl;
