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

entity peripheral_dbg_soc_ring_router_gateway_mux is
  port (
    -- Clock and reset connections for the transfer logic.
    clk            : in    std_logic;
    rst            : in    std_logic;
    in_ring        : in    dii_flit_t;
    in_ring_ready  : out   std_logic;
    in_local       : in    dii_flit_t;
    in_local_ready : out   std_logic;
    in_ext         : in    dii_flit_t;
    in_ext_ready   : out   std_logic;
    out_mux        : out   dii_flit_t;
    out_mux_ready  : in    std_logic
  );
end entity peripheral_dbg_soc_ring_router_gateway_mux;

-- Implement the soc ring router gateway mux datapath and control.

architecture rtl of peripheral_dbg_soc_ring_router_gateway_mux is

  -- Data representation for state.

  type state_t is (STATE_IDLE, STATE_RING, STATE_LOCAL, STATE_EXT);

  -- Current state and decoded transition.
  signal state     : state_t;
  signal nxt_state : state_t;

begin

  -- Update state on the rising edge of clk.
  p_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state <= STATE_IDLE;
      else
        state <= nxt_state;
      end if;
    end if;

  end process p_seq;

  -- Compute nxt_state, out_mux from the current inputs.
  p_comb : process (state, in_ring, in_local, in_ext, out_mux_ready)
  begin

    nxt_state      <= state;
    out_mux        <= DII_FLIT_ZERO;
    in_ring_ready  <= '0';
    in_local_ready <= '0';
    in_ext_ready   <= '0';

    case state is

      when STATE_IDLE =>

        if (in_ring.valid = '1') then
          out_mux       <= in_ring;
          in_ring_ready <= out_mux_ready;
          if (out_mux_ready = '1' and in_ring.last = '0') then nxt_state <= STATE_RING; end if;
        elsif (in_local.valid = '1') then
          out_mux        <= in_local;
          in_local_ready <= out_mux_ready;
          if (out_mux_ready = '1' and in_local.last = '0') then nxt_state <= STATE_LOCAL; end if;
        elsif (in_ext.valid = '1') then
          out_mux      <= in_ext;
          in_ext_ready <= out_mux_ready;
          if (out_mux_ready = '1' and in_ext.last = '0') then nxt_state <= STATE_EXT; end if;
        end if;

      when STATE_RING =>

        out_mux       <= in_ring;
        in_ring_ready <= out_mux_ready;

        if (in_ring.valid = '1' and out_mux_ready = '1' and in_ring.last = '1') then nxt_state <= STATE_IDLE; end if;

      when STATE_LOCAL =>

        out_mux        <= in_local;
        in_local_ready <= out_mux_ready;

        if (in_local.valid = '1' and out_mux_ready = '1' and in_local.last = '1') then nxt_state <= STATE_IDLE; end if;

      when STATE_EXT =>

        out_mux      <= in_ext;
        in_ext_ready <= out_mux_ready;

        if (in_ext.valid = '1' and out_mux_ready = '1' and in_ext.last = '1') then nxt_state <= STATE_IDLE; end if;

    end case;

  end process p_comb;

end architecture rtl;
