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
--              Debug on Chip Interface                                       --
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
--   Stefan Wallentowitz <stefan@wallentowitz.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Buffer trace samples and track overflow.

entity peripheral_dbg_soc_osd_tracesample is
  generic (
    -- Number of bits in each stored or transferred word.
    WIDTH : integer := 32
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk           : in    std_logic;
    rst           : in    std_logic;
    sample_data   : in    std_logic_vector(WIDTH - 1 downto 0);
    sample_valid  : in    std_logic;
    fifo_data     : out   std_logic_vector(WIDTH - 1 downto 0);
    fifo_overflow : out   std_logic;
    fifo_valid    : out   std_logic;
    fifo_ready    : in    std_logic
  );
end entity peripheral_dbg_soc_osd_tracesample;

-- Implement the soc OSD tracesample datapath and control.

architecture rtl of peripheral_dbg_soc_osd_tracesample is

  -- Count trace samples dropped while the output is blocked.
  signal ov_counter  : unsigned(15 downto 0);
  signal ov_active   : std_logic;
  signal ov_saturate : std_logic;

begin

  ov_active   <= '1' when (ov_counter > 0) else '0';
  ov_saturate <= '1' when (ov_counter = X"FFFF") else '0';

  -- Update ov_counter on the rising edge of clk.
  p_ov : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        ov_counter <= (others => '0');
      else
        if (ov_active = '0') then
          if (sample_valid = '1' and fifo_ready = '0') then
            ov_counter <= to_unsigned(1, 16);
          end if;
        else
          if (fifo_ready = '1') then
            if (sample_valid = '1') then
              ov_counter <= to_unsigned(1, 16);
            else
              ov_counter <= (others => '0');
            end if;
          elsif (sample_valid = '1' and ov_saturate = '0') then
            ov_counter <= ov_counter + 1;
          end if;
        end if;
      end if;
    end if;

  end process p_ov;

  -- Compute fifo_data, fifo_overflow from the current inputs.
  p_out : process (ov_active, ov_counter, sample_data, sample_valid)
  begin

    if (ov_active = '1') then
      fifo_data              <= (others => '0');
      fifo_data(15 downto 0) <= std_logic_vector(ov_counter);
      fifo_overflow          <= '1';
      fifo_valid             <= '1';
    else
      fifo_data     <= sample_data;
      fifo_overflow <= '0';
      fifo_valid    <= sample_valid;
    end if;

  end process p_out;

end architecture rtl;
