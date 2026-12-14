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

entity peripheral_dbg_pu_or1k_syncflop is
  port (
    DEST_CLK  : in  std_logic;
    D_SET     : in  std_logic;
    D_RST     : in  std_logic;
    RESET     : in  std_logic;
    TOGGLE_IN : in  std_logic;
    D_OUT     : out std_logic
  );
end entity peripheral_dbg_pu_or1k_syncflop;

architecture rtl of peripheral_dbg_pu_or1k_syncflop is

  signal sync1    : std_logic;
  signal sync2    : std_logic;
  signal syncprev : std_logic;
  signal srflop   : std_logic;
  signal syncxor  : std_logic;
  signal srinput  : std_logic;

begin

  syncxor <= sync2 xor syncprev;
  srinput <= syncxor or D_SET;
  D_OUT   <= srflop or syncxor;

  p_sync : process (DEST_CLK, RESET)
  begin
    if (RESET = '1') then
      sync1    <= '0';
      sync2    <= '0';
      syncprev <= '0';
      srflop   <= '0';
    elsif rising_edge(DEST_CLK) then
      sync1    <= TOGGLE_IN;
      sync2    <= sync1;
      syncprev <= sync2;
      if (D_RST = '1') then
        srflop <= '0';
      elsif (srinput = '1') then
        srflop <= '1';
      end if;
    end if;
  end process;

end architecture rtl;
