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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Route debug packets through the ring.

entity peripheral_dbg_soc_ring_router_demux is
  port (
    -- Clock and reset connections for the transfer logic.
    clk             : in    std_logic;
    rst             : in    std_logic;
    id              : in    std_logic_vector(15 downto 0);
    in_ring         : in    dii_flit_t;
    in_ring_ready   : out   std_logic;
    out_local       : out   dii_flit_t;
    out_local_ready : in    std_logic;
    out_ring        : out   dii_flit_t;
    out_ring_ready  : in    std_logic
  );
end entity peripheral_dbg_soc_ring_router_demux;

-- Implement the soc ring router demux datapath and control.

architecture rtl of peripheral_dbg_soc_ring_router_demux is

  -- Data representation for state.

  type state_t is (STATE_IDLE, STATE_LOCAL, STATE_RING);

  -- Track progress through the transfer sequence.
  signal state        : state_t;
  signal is_local     : std_logic;
  signal switch_local : std_logic;
  signal switch_ring  : std_logic;
  signal rdy_int      : std_logic;

begin

  is_local     <= '1' when (in_ring.data = id) else '0';
  switch_local <= '1' when ((state = STATE_IDLE and in_ring.valid = '1' and is_local = '1') or state = STATE_LOCAL) else '0';
  switch_ring  <= '1' when ((state = STATE_IDLE and in_ring.valid = '1' and is_local = '0') or state = STATE_RING) else '0';

  -- Compute out_local, out_ring from the current inputs.
  p_comb : process (switch_local, switch_ring, in_ring, out_local_ready, out_ring_ready)
  begin

    out_local <= DII_FLIT_ZERO;
    out_ring  <= DII_FLIT_ZERO;
    rdy_int   <= '0';

    if (switch_local = '1') then
      out_local <= in_ring;
      rdy_int   <= out_local_ready;
    elsif (switch_ring = '1') then
      out_ring <= in_ring;
      rdy_int  <= out_ring_ready;
    end if;

  end process p_comb;

  in_ring_ready <= rdy_int;

  -- Update state on the rising edge of clk.
  p_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state <= STATE_IDLE;
      else

        case state is

          when STATE_IDLE =>

            if (in_ring.valid = '1' and rdy_int = '1' and in_ring.last = '0') then
              if (is_local = '1') then
                state <= STATE_LOCAL;
              else
                state <= STATE_RING;
              end if;
            end if;

          when STATE_LOCAL | STATE_RING =>

            if (in_ring.valid = '1' and rdy_int = '1' and in_ring.last = '1') then
              state <= STATE_IDLE;
            end if;

        end case;

      end if;
    end if;

  end process p_seq;

end architecture rtl;
