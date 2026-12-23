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
  use work.peripheral_dbg_pu_riscv_pkg.all;

-- Queue eight bytes and expose occupied and free slots.

entity peripheral_dbg_pu_riscv_bytefifo is
  port (
    -- A high push control writes a byte. A low level removes the oldest byte when enabled.
    clk         : in    std_logic;
    rst         : in    std_logic;
    data_in     : in    std_logic_vector(7 downto 0);
    data_out    : out   std_logic_vector(7 downto 0);
    push_pop_n  : in    std_logic;
    en          : in    std_logic;
    bytes_avail : out   std_logic_vector(3 downto 0);
    bytes_free  : out   std_logic_vector(3 downto 0)
  );
end entity peripheral_dbg_pu_riscv_bytefifo;

-- Implement the riscv bytefifo datapath and control.

architecture rtl of peripheral_dbg_pu_riscv_bytefifo is

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------
  -- Byte storage ordered from newest to oldest.
  signal reg0 : std_logic_vector(7 downto 0);
  signal reg1 : std_logic_vector(7 downto 0);
  signal reg2 : std_logic_vector(7 downto 0);
  signal reg3 : std_logic_vector(7 downto 0);
  signal reg4 : std_logic_vector(7 downto 0);
  signal reg5 : std_logic_vector(7 downto 0);
  signal reg6 : std_logic_vector(7 downto 0);
  signal reg7 : std_logic_vector(7 downto 0);

  -- Track the number of valid bytes in the FIFO.
  signal counter : std_logic_vector(3 downto 0);

  -- Block writes when full and reads when empty.
  signal push_ok : std_logic;
  signal pop_ok  : std_logic;

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  -- Combinatorial assignments
  bytes_avail <= counter;
  bytes_free  <= std_logic_vector(to_unsigned(8, 4) - unsigned(counter));
  push_ok     <= not to_stdlogic(counter = X"8");
  pop_ok      <= not to_stdlogic(counter = X"0");

  -- FIFO memory / shift registers

  -- Reg 0 - takes input from DATA_IN
  p_byte_0 : process (clk, rst)
  begin

    if (rst = '1') then
      reg0 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg0 <= data_in;
      end if;
    end if;

  end process p_byte_0;

  -- Reg 1 - takes input from reg0
  p_byte_1 : process (clk, rst)
  begin

    if (rst = '1') then
      reg1 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg1 <= reg0;
      end if;
    end if;

  end process p_byte_1;

  -- Reg 2 - takes input from reg1
  p_byte_2 : process (clk, rst)
  begin

    if (rst = '1') then
      reg2 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg2 <= reg1;
      end if;
    end if;

  end process p_byte_2;

  -- Reg 3 - takes input from reg2
  p_byte_3 : process (clk, rst)
  begin

    if (rst = '1') then
      reg3 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg3 <= reg2;
      end if;
    end if;

  end process p_byte_3;

  -- Reg 4 - takes input from reg3
  p_byte_4 : process (clk, rst)
  begin

    if (rst = '1') then
      reg4 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg4 <= reg3;
      end if;
    end if;

  end process p_byte_4;

  -- Reg 5 - takes input from reg4
  p_byte_5 : process (clk, rst)
  begin

    if (rst = '1') then
      reg5 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg5 <= reg4;
      end if;
    end if;

  end process p_byte_5;

  -- Reg 6 - takes input from reg5
  p_byte_6 : process (clk, rst)
  begin

    if (rst = '1') then
      reg6 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg6 <= reg5;
      end if;
    end if;

  end process p_byte_6;

  -- Reg 7 - takes input from reg6
  p_byte_7 : process (clk, rst)
  begin

    if (rst = '1') then
      reg7 <= X"00";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        reg7 <= reg6;
      end if;
    end if;

  end process p_byte_7;

  -- Read counter
  -- This is a 4-bit saturating up/down counter
  -- The 'saturating' is done via push_ok and pop_ok
  p_occupancy : process (clk, rst)
  begin

    if (rst = '1') then
      counter <= X"0";
    elsif (rising_edge(clk)) then
      if (en = '1' and push_pop_n = '1' and push_ok = '1') then
        counter <= std_logic_vector(unsigned(counter) + 1);
      elsif (en = '1' and push_pop_n = '0' and pop_ok = '1') then
        counter <= std_logic_vector(unsigned(counter) - 1);
      end if;
    end if;

  end process p_occupancy;

  -- Output decoder
  p_read_mux : process (counter, reg0, reg1, reg2, reg3, reg4, reg5, reg6, reg7)
  begin

    case (counter) is

      when X"1" =>

        data_out <= reg0;

      when X"2" =>

        data_out <= reg1;

      when X"3" =>

        data_out <= reg2;

      when X"4" =>

        data_out <= reg3;

      when X"5" =>

        data_out <= reg4;

      when X"6" =>

        data_out <= reg5;

      when X"7" =>

        data_out <= reg6;

      when X"8" =>

        data_out <= reg7;

      when others =>

        data_out <= X"00";

    end case;

  end process p_read_mux;

end architecture rtl;
