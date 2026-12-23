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
  use work.peripheral_dbg_soc_pkg.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Route debug register requests and responses.

entity peripheral_dbg_soc_osd_regaccess_demux is
  port (
    -- Clock and reset connections for the transfer logic.
    clk              : in    std_logic;
    rst              : in    std_logic;
    in_reg           : in    dii_flit_t;
    in_reg_ready     : out   std_logic;
    out_reg          : out   dii_flit_t;
    out_reg_ready    : in    std_logic;
    out_bypass       : out   dii_flit_t;
    out_bypass_ready : in    std_logic
  );
end entity peripheral_dbg_soc_osd_regaccess_demux;

-- Implement the soc OSD regaccess demux datapath and control.

architecture rtl of peripheral_dbg_soc_osd_regaccess_demux is

  -- Data representation for state.

  type state_t is (STATE_DEST, STATE_SRC, STATE_FLAGS, STATE_REG, STATE_BYPASS);

  -- Track progress through the transfer sequence.
  signal state      : state_t;
  signal flit_dest  : dii_flit_t;
  signal flit_src   : dii_flit_t;
  signal flit_flags : dii_flit_t;
  signal hdr_cnt    : integer range 0 to 3;
  signal is_reg     : std_logic;

begin

  -- Update state, flit_dest on the rising edge of clk.
  p_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state      <= STATE_DEST;
        flit_dest  <= DII_FLIT_ZERO;
        flit_src   <= DII_FLIT_ZERO;
        flit_flags <= DII_FLIT_ZERO;
        hdr_cnt    <= 0;
        is_reg     <= '0';
      else

        case state is

          when STATE_DEST =>

            if (in_reg.valid = '1') then
              flit_dest <= in_reg;
              if (in_reg.last = '1') then
                state <= STATE_DEST;
              else
                state <= STATE_SRC;
              end if;
            end if;

          when STATE_SRC =>

            if (in_reg.valid = '1') then
              flit_src <= in_reg;
              if (in_reg.last = '1') then
                state <= STATE_DEST;
              else
                state <= STATE_FLAGS;
              end if;
            end if;

          when STATE_FLAGS =>

            if (in_reg.valid = '1') then
              flit_flags <= in_reg;
              hdr_cnt    <= 0;
              if (in_reg.data(15 downto 14) = TYPE_REG) then
                is_reg <= '1';
                state  <= STATE_REG;
              else
                is_reg <= '0';
                state  <= STATE_BYPASS;
              end if;
            end if;

          when STATE_REG =>

            if (out_reg_ready = '1') then
              if (hdr_cnt < 2) then
                hdr_cnt <= hdr_cnt + 1;
              elsif (hdr_cnt = 2) then
                if (flit_flags.last = '1') then
                  state <= STATE_DEST;
                else
                  hdr_cnt <= 3;
                end if;
              elsif (in_reg.valid = '1' and in_reg.last = '1') then
                state <= STATE_DEST;
              end if;
            end if;

          when STATE_BYPASS =>

            if (out_bypass_ready = '1') then
              if (hdr_cnt < 2) then
                hdr_cnt <= hdr_cnt + 1;
              elsif (hdr_cnt = 2) then
                if (flit_flags.last = '1') then
                  state <= STATE_DEST;
                else
                  hdr_cnt <= 3;
                end if;
              elsif (in_reg.valid = '1' and in_reg.last = '1') then
                state <= STATE_DEST;
              end if;
            end if;

        end case;

      end if;
    end if;

  end process p_seq;

  -- Compute in_reg_ready, out_reg from the current inputs.
  p_comb : process (state, hdr_cnt, flit_dest, flit_src, flit_flags, in_reg, out_reg_ready, out_bypass_ready)
  begin

    in_reg_ready <= '0';
    out_reg      <= DII_FLIT_ZERO;
    out_bypass   <= DII_FLIT_ZERO;

    case state is

      when STATE_DEST | STATE_SRC | STATE_FLAGS =>

        in_reg_ready <= '1';

      when STATE_REG =>

        if (hdr_cnt = 0) then
          out_reg <= flit_dest;
        elsif (hdr_cnt = 1) then
          out_reg <= flit_src;
        elsif (hdr_cnt = 2) then
          out_reg <= flit_flags;
        else
          out_reg      <= in_reg;
          in_reg_ready <= out_reg_ready;
        end if;

      when STATE_BYPASS =>

        if (hdr_cnt = 0) then
          out_bypass <= flit_dest;
        elsif (hdr_cnt = 1) then
          out_bypass <= flit_src;
        elsif (hdr_cnt = 2) then
          out_bypass <= flit_flags;
        else
          out_bypass   <= in_reg;
          in_reg_ready <= out_bypass_ready;
        end if;

    end case;

  end process p_comb;

end architecture rtl;
