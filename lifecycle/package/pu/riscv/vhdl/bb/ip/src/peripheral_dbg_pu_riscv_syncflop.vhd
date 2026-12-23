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
--              Degub Interface                                               --
--              AMBA4 AHB-Lite Bus Interface                                  --
--              WishBone Bus Interface                                        --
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
  use ieee.numeric_std.all;

-- Synchronize a toggle into the destination clock domain.

entity peripheral_dbg_pu_riscv_syncflop is
  port (
    reset : in    std_logic; -- asynchronous reset

    dest_clk  : in    std_logic; -- destination clock domain clock
    d_set     : in    std_logic; -- synchronously set output to '1' (synchronous to dest.clock domain)
    d_rst     : in    std_logic; -- synchronously reset output to '0' (synch. to dest.clock domain)
    toggle_in : in    std_logic; -- toggle data from source clock domain
    d_out     : out   std_logic  -- output (synch. to dest.clock domain)
  );
end entity peripheral_dbg_pu_riscv_syncflop;

-- Implement the riscv syncflop datapath and control.

architecture rtl of peripheral_dbg_pu_riscv_syncflop is

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------
  -- Successive clock samples for toggle detection.
  signal sync1 : std_logic;
  signal sync2 : std_logic;

  -- Previous toggle sample used for edge detection.
  signal syncprev : std_logic;

  -- Hold the synchronized set or reset request.
  signal srflop : std_logic;

  -- Combinatorial assignments
  signal toggle  : std_logic;
  signal srinput : std_logic;

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  -- Synchronise toggle signal to destination clock domain

  -- First synchronisation stage
  p_sync_first : process (dest_clk, reset)
  begin

    if (reset = '1') then
      sync1 <= '0';
    elsif (rising_edge(dest_clk)) then
      sync1 <= toggle_in;
    end if;

  end process p_sync_first;

  -- Second synchronisation stage
  p_sync_second : process (dest_clk, reset)
  begin

    if (reset = '1') then
      sync2 <= '0';
    elsif (rising_edge(dest_clk)) then
      sync2 <= sync1;
    end if;

  end process p_sync_second;

  -- Detect toggle

  -- Previous synchronized value
  p_previous_sample : process (dest_clk, reset)
  begin

    if (reset = '1') then
      syncprev <= '0';
    elsif (rising_edge(dest_clk)) then
      syncprev <= sync2;
    end if;

  end process p_previous_sample;

  toggle  <= sync2 xor syncprev;
  srinput <= toggle or d_set;

  d_out <= toggle or srflop;

  -- Set/Reset FF (holds detected toggles)
  p_set_reset : process (dest_clk, reset)
  begin

    if (reset = '1') then
      srflop <= '0';
    elsif (rising_edge(dest_clk)) then
      if (d_rst = '1') then
        srflop <= '0';
      elsif (srinput = '1') then
        srflop <= '1';
      end if;
    end if;

  end process p_set_reset;

end architecture rtl;
