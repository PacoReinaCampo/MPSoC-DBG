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
  use work.peripheral_dbg_soc_pkg.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Buffer debug interconnect flits under backpressure.

entity peripheral_dbg_soc_dii_buffer is
  generic (
    -- Buffer depth in flits and packet buffering mode.
    BUF_SIZE   : integer := 4;
    FULLPACKET : integer := 0
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk            : in    std_logic;
    rst            : in    std_logic;
    packet_size    : out   std_logic_vector(clog2(BUF_SIZE + 1) - 1 downto 0);
    flit_in        : in    dii_flit_t;
    flit_in_ready  : out   std_logic;
    flit_out       : out   dii_flit_t;
    flit_out_ready : in    std_logic
  );
end entity peripheral_dbg_soc_dii_buffer;

-- Implement the soc DII buffer datapath and control.

architecture rtl of peripheral_dbg_soc_dii_buffer is

  -- Define cnt w.
  constant CNT_W : integer := clog2(BUF_SIZE + 1);

  -- Flow control and payload for the transfer handshake.
  signal data          : dii_flit_vector_t(BUF_SIZE - 1 downto 0);
  signal data_last_buf : std_logic_vector(BUF_SIZE - 1 downto 0);
  signal rp            : unsigned(CNT_W - 1 downto 0);
  signal full_pkt      : std_logic;
  signal in_ready_int  : std_logic;
  signal out_valid_int : std_logic;
  signal in_fire       : std_logic;
  signal out_fire      : std_logic;

begin

  in_ready_int  <= '1' when (rp /= to_unsigned(BUF_SIZE, CNT_W)) else '0';
  flit_in_ready <= in_ready_int;

  -- Compute found, full_pkt from the current inputs.
  p_full_pkt : process (data_last_buf, rp)

    -- Track whether a complete packet is buffered.
    variable found : std_logic;

  begin

    found := '0';

    for i in 0 to BUF_SIZE - 1 loop

      if (i < to_integer(rp) and data_last_buf(i) = '1') then
        found := '1';
      end if;

    end loop;

    full_pkt <= found;

  end process p_full_pkt;

  -- Compute sz, packet_size from the current inputs.
  p_pkt_size : process (data_last_buf, rp)

    -- Working values for sz.
    variable sz : unsigned(CNT_W - 1 downto 0);

  begin

    sz := (others => '0');

    if (rp > 0) then

      for i in 0 to BUF_SIZE - 1 loop

        if (i < to_integer(rp) and data_last_buf(i) = '1') then
          sz := to_unsigned(to_integer(rp) - i, CNT_W);
        end if;

      end loop;

    end if;

    packet_size <= std_logic_vector(sz);

  end process p_pkt_size;

  -- Wait until a complete packet is buffered.

  gen_full : if (FULLPACKET /= 0) generate
    out_valid_int <= full_pkt;
  end generate gen_full;

  -- Allow a buffered flit to leave before the packet is complete.

  gen_cut : if (FULLPACKET = 0) generate
    out_valid_int <= '1' when (rp > 0) else '0';
  end generate gen_cut;

  -- Compute flit_out from the current inputs.
  p_out : process (data, rp, out_valid_int)
  begin

    flit_out <= DII_FLIT_ZERO;

    if (rp > 0) then
      flit_out       <= data(to_integer(rp) - 1);
      flit_out.valid <= out_valid_int;
    end if;

  end process p_out;

  in_fire  <= flit_in.valid and in_ready_int;
  out_fire <= out_valid_int and flit_out_ready;

  -- Update rp, data_last_buf on the rising edge of clk.
  p_buf : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        rp            <= (others => '0');
        data_last_buf <= (others => '0');

        for i in 0 to BUF_SIZE - 1 loop

          data(i) <= DII_FLIT_ZERO;

        end loop;

      else
        if (in_fire = '1') then

          for i in BUF_SIZE - 1 downto 1 loop

            data(i)          <= data(i - 1);
            data_last_buf(i) <= data_last_buf(i - 1);

          end loop;

          data(0)          <= flit_in;
          data_last_buf(0) <= flit_in.last;
        end if;

        if (in_fire = '1' and out_fire = '0') then
          rp <= rp + 1;
        elsif (in_fire = '0' and out_fire = '1') then
          rp <= rp - 1;
        end if;
      end if;
    end if;

  end process p_buf;

end architecture rtl;
