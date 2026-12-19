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
--              AMBA4 APB4 Bus Interface                        --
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

entity peripheral_dbg_pu_or1k_bytefifo is
  port (
    CLK         : in  std_logic;
    RST         : in  std_logic;
    DATA_IN     : in  std_logic_vector(7 downto 0);
    DATA_OUT    : out std_logic_vector(7 downto 0);
    PUSH_POPn   : in  std_logic;
    EN          : in  std_logic;
    BYTES_AVAIL : out std_logic_vector(3 downto 0);
    BYTES_FREE  : out std_logic_vector(3 downto 0)
  );
end entity peripheral_dbg_pu_or1k_bytefifo;

architecture rtl of peripheral_dbg_pu_or1k_bytefifo is

  signal reg0, reg1, reg2, reg3 : std_logic_vector(7 downto 0);
  signal reg4, reg5, reg6, reg7 : std_logic_vector(7 downto 0);
  signal counter                : unsigned(3 downto 0);
  signal push_ok                : std_logic;
  signal pop_ok                 : std_logic;

begin

  BYTES_AVAIL <= std_logic_vector(counter);
  BYTES_FREE  <= std_logic_vector(to_unsigned(8, 4) - counter);
  push_ok     <= '1' when (counter /= to_unsigned(8, 4)) else '0';
  pop_ok      <= '1' when (counter /= to_unsigned(0, 4)) else '0';

  p_regs : process (CLK, RST)
  begin
    if (RST = '1') then
      reg0 <= (others => '0');
      reg1 <= (others => '0');
      reg2 <= (others => '0');
      reg3 <= (others => '0');
      reg4 <= (others => '0');
      reg5 <= (others => '0');
      reg6 <= (others => '0');
      reg7 <= (others => '0');
    elsif rising_edge(CLK) then
      if (EN = '1' and PUSH_POPn = '1' and push_ok = '1') then
        reg0 <= DATA_IN;
        reg1 <= reg0;
        reg2 <= reg1;
        reg3 <= reg2;
        reg4 <= reg3;
        reg5 <= reg4;
        reg6 <= reg5;
        reg7 <= reg6;
      end if;
    end if;
  end process;

  p_cnt : process (CLK, RST)
  begin
    if (RST = '1') then
      counter <= (others => '0');
    elsif rising_edge(CLK) then
      if (EN = '1' and PUSH_POPn = '1' and push_ok = '1') then
        counter <= counter + 1;
      elsif (EN = '1' and PUSH_POPn = '0' and pop_ok = '1') then
        counter <= counter - 1;
      end if;
    end if;
  end process;

  p_out : process (counter, reg0, reg1, reg2, reg3, reg4, reg5, reg6, reg7)
  begin
    case counter is
      when X"1"   => DATA_OUT <= reg0;
      when X"2"   => DATA_OUT <= reg1;
      when X"3"   => DATA_OUT <= reg2;
      when X"4"   => DATA_OUT <= reg3;
      when X"5"   => DATA_OUT <= reg4;
      when X"6"   => DATA_OUT <= reg5;
      when X"7"   => DATA_OUT <= reg6;
      when X"8"   => DATA_OUT <= reg7;
      when others => DATA_OUT <= (others => '0');
    end case;
  end process;

end architecture rtl;
