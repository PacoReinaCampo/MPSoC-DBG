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
--   Philipp Wagner <philipp.wagner@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_dbg_soc_pkg.all;

-- Buffer words between the input and output handshakes.

entity peripheral_dbg_soc_osd_fifo is
  generic (
    -- Word width in bits and number of storage locations.
    WIDTH : integer := 16;
    DEPTH : integer := 4
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk       : in    std_logic;
    rst       : in    std_logic;
    in_data   : in    std_logic_vector(WIDTH - 1 downto 0);
    in_valid  : in    std_logic;
    in_ready  : out   std_logic;
    out_data  : out   std_logic_vector(WIDTH - 1 downto 0);
    out_valid : out   std_logic;
    out_ready : in    std_logic
  );
end entity peripheral_dbg_soc_osd_fifo;

-- Implement the soc OSD FIFO datapath and control.

architecture rtl of peripheral_dbg_soc_osd_fifo is

  -- Define ptr w and related encodings.
  constant PTR_W : integer := max_int(1, clog2(DEPTH));
  constant CNT_W : integer := clog2(DEPTH + 1);

  -- Data representation for mem.

  type mem_t is array (0 to DEPTH - 1) of std_logic_vector(WIDTH - 1 downto 0);

  -- Buffered payload and output validity.
  signal mem     : mem_t;
  signal wr_ptr  : unsigned(PTR_W - 1 downto 0);
  signal rd_ptr  : unsigned(PTR_W - 1 downto 0);
  signal count   : unsigned(CNT_W - 1 downto 0);
  signal push    : std_logic;
  signal pop     : std_logic;
  signal in_rdy  : std_logic;
  signal out_vld : std_logic;

begin

  in_rdy    <= '1' when (count < to_unsigned(DEPTH, CNT_W)) else '0';
  out_vld   <= '1' when (count > 0) else '0';
  in_ready  <= in_rdy;
  out_valid <= out_vld;
  out_data  <= mem(to_integer(rd_ptr));

  push <= in_valid and in_rdy;
  pop  <= out_vld and out_ready;

  -- Update wr_ptr, rd_ptr on the rising edge of clk.
  p_fifo : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        wr_ptr <= (others => '0');
        rd_ptr <= (others => '0');
        count  <= (others => '0');
      else
        if (push = '1') then
          mem(to_integer(wr_ptr)) <= in_data;
          if (to_integer(wr_ptr) = DEPTH - 1) then
            wr_ptr <= (others => '0');
          else
            wr_ptr <= wr_ptr + 1;
          end if;
        end if;

        if (pop = '1') then
          if (to_integer(rd_ptr) = DEPTH - 1) then
            rd_ptr <= (others => '0');
          else
            rd_ptr <= rd_ptr + 1;
          end if;
        end if;

        if (push = '1' and pop = '0') then
          count <= count + 1;
        elsif (push = '0' and pop = '1') then
          count <= count - 1;
        end if;
      end if;
    end if;

  end process p_fifo;

end architecture rtl;
