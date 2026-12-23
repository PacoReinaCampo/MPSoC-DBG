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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Format trace events as debug packets.

entity peripheral_dbg_soc_osd_event_packetization is
  generic (
    -- Upper bounds on event data and packet length.
    MAX_DATA_NUM_WORDS : integer := 4;
    MAX_PKT_LEN        : integer := 12
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk             : in    std_logic;
    rst             : in    std_logic;
    debug_out       : out   dii_flit_t;
    debug_out_ready : in    std_logic;
    id              : in    std_logic_vector(15 downto 0);
    dest            : in    std_logic_vector(15 downto 0);
    overflow        : in    std_logic;
    event_available : in    std_logic;
    event_consumed  : out   std_logic;
    data_num_words  : in    std_logic_vector(max_int(1, clog2(MAX_DATA_NUM_WORDS + 1)) - 1 downto 0);
    data_req_valid  : out   std_logic;
    data_req_idx    : out   std_logic_vector(max_int(1, clog2(MAX_DATA_NUM_WORDS)) - 1 downto 0);
    data            : in    std_logic_vector(15 downto 0)
  );
end entity peripheral_dbg_soc_osd_event_packetization;

-- Implement the soc OSD event packetization datapath and control.

architecture rtl of peripheral_dbg_soc_osd_event_packetization is

  -- Define num header flits and related encodings.
  constant NUM_HEADER_FLITS : integer := 3;
  constant MAX_PAYLOAD_LEN  : integer := max_int(1, MAX_PKT_LEN - NUM_HEADER_FLITS);
  constant IDX_W            : integer := max_int(1, clog2(MAX_DATA_NUM_WORDS));
  constant NUM_W            : integer := max_int(1, clog2(MAX_DATA_NUM_WORDS + 1));

  -- Data representation for state.

  type state_t is (STATE_IDLE, STATE_DEST, STATE_SRC, STATE_FLAGS, STATE_PAYLOAD);

  -- Track progress through the transfer sequence.
  signal state        : state_t;
  signal word_idx     : unsigned(NUM_W - 1 downto 0);
  signal pkt_word_cnt : unsigned(NUM_W - 1 downto 0);
  signal ov_reg       : std_logic;
  signal num_words_q  : unsigned(NUM_W - 1 downto 0);
  signal is_last_pkt  : std_logic;
  signal is_last_word : std_logic;

begin

  is_last_pkt  <= '1' when ((to_integer(num_words_q) - to_integer(word_idx)) <= MAX_PAYLOAD_LEN) else '0';
  is_last_word <= '1' when ((to_integer(word_idx) + 1 >= to_integer(num_words_q)) or
                             (to_integer(pkt_word_cnt) + 1 >= MAX_PAYLOAD_LEN)) else '0';

  -- Update state, word_idx on the rising edge of clk.
  p_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state        <= STATE_IDLE;
        word_idx     <= (others => '0');
        pkt_word_cnt <= (others => '0');
        ov_reg       <= '0';
        num_words_q  <= (others => '0');
      else

        case state is

          when STATE_IDLE =>

            if (event_available = '1') then
              ov_reg       <= overflow;
              word_idx     <= (others => '0');
              pkt_word_cnt <= (others => '0');
              if (overflow = '1') then
                num_words_q <= to_unsigned(1, NUM_W);
              else
                num_words_q <= unsigned(data_num_words);
              end if;
              state <= STATE_DEST;
            end if;

          when STATE_DEST =>

            if (debug_out_ready = '1') then
              state <= STATE_SRC;
            end if;

          when STATE_SRC =>

            if (debug_out_ready = '1') then
              state <= STATE_FLAGS;
            end if;

          when STATE_FLAGS =>

            if (debug_out_ready = '1') then
              pkt_word_cnt <= (others => '0');
              if (num_words_q = 0) then
                state <= STATE_IDLE;
              else
                state <= STATE_PAYLOAD;
              end if;
            end if;

          when STATE_PAYLOAD =>

            if (debug_out_ready = '1') then
              if (to_integer(word_idx) + 1 >= to_integer(num_words_q)) then
                state <= STATE_IDLE;
              elsif (to_integer(pkt_word_cnt) + 1 >= MAX_PAYLOAD_LEN) then
                word_idx     <= word_idx + 1;
                pkt_word_cnt <= (others => '0');
                state        <= STATE_DEST;
              else
                word_idx     <= word_idx + 1;
                pkt_word_cnt <= pkt_word_cnt + 1;
              end if;
            end if;

        end case;

      end if;
    end if;

  end process p_seq;

  -- Compute debug_out, event_consumed from the current inputs.
  p_comb : process (state, dest, id, ov_reg, is_last_pkt, is_last_word, num_words_q,
                    word_idx, data, debug_out_ready)
  begin

    debug_out      <= DII_FLIT_ZERO;
    event_consumed <= '0';
    data_req_valid <= '0';
    data_req_idx   <= std_logic_vector(resize(word_idx, IDX_W));

    case state is

      when STATE_IDLE =>

        null;

      when STATE_DEST =>

        debug_out.valid <= '1';
        debug_out.data  <= dest;

      when STATE_SRC =>

        debug_out.valid <= '1';
        debug_out.data  <= id;

      when STATE_FLAGS =>

        debug_out.valid <= '1';

        if (ov_reg = '1') then
          debug_out.data <= TYPE_EVENT & TYPE_SUB_EVENT_OVERFLOW & "0000000000";
        elsif (is_last_pkt = '1') then
          debug_out.data <= TYPE_EVENT & TYPE_SUB_EVENT_LAST & "0000000000";
        else
          debug_out.data <= TYPE_EVENT & TYPE_SUB_EVENT_CONT & "0000000000";
        end if;

        if (num_words_q = 0) then
          debug_out.last <= '1';
          if (debug_out_ready = '1') then
            event_consumed <= '1';
          end if;
        end if;

      when STATE_PAYLOAD =>

        data_req_valid  <= '1';
        debug_out.valid <= '1';
        debug_out.data  <= data;
        debug_out.last  <= is_last_word;

        if (debug_out_ready = '1' and (to_integer(word_idx) + 1 >= to_integer(num_words_q))) then
          event_consumed <= '1';
        end if;

    end case;

  end process p_comb;

end architecture rtl;
