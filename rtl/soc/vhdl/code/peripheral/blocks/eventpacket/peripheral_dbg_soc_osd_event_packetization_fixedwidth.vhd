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

entity peripheral_dbg_soc_osd_event_packetization_fixedwidth is
  generic (
    -- Data width and related transfer limits.
    DATA_WIDTH  : integer := 64;
    MAX_PKT_LEN : integer := 12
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
    data            : in    std_logic_vector(DATA_WIDTH - 1 downto 0)
  );
end entity peripheral_dbg_soc_osd_event_packetization_fixedwidth;

-- Implement the soc OSD event packetization fixedwidth datapath and control.

architecture rtl of peripheral_dbg_soc_osd_event_packetization_fixedwidth is

  -- Define max data num words and related encodings.
  constant MAX_DATA_NUM_WORDS : integer := (DATA_WIDTH + 15) / 16;
  constant PADDED_WIDTH       : integer := MAX_DATA_NUM_WORDS * 16;
  constant IDX_W              : integer := max_int(1, clog2(MAX_DATA_NUM_WORDS));
  constant NUM_W              : integer := max_int(1, clog2(MAX_DATA_NUM_WORDS + 1));

  component peripheral_dbg_soc_osd_event_packetization is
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
      data_num_words  : in    std_logic_vector(NUM_W - 1 downto 0);
      data_req_valid  : out   std_logic;
      data_req_idx    : out   std_logic_vector(IDX_W - 1 downto 0);
      data            : in    std_logic_vector(15 downto 0)
    );
  end component;

  -- Round the payload to an integral number of packet words.
  signal data_padded    : std_logic_vector(PADDED_WIDTH - 1 downto 0);
  signal data_req_valid : std_logic;
  signal data_req_idx   : std_logic_vector(IDX_W - 1 downto 0);
  signal data_word      : std_logic_vector(15 downto 0);
  signal num_words_vec  : std_logic_vector(NUM_W - 1 downto 0);

begin

  num_words_vec <= std_logic_vector(to_unsigned(MAX_DATA_NUM_WORDS, NUM_W));

  -- Compute data_padded from the current inputs.
  p_pad : process (data)
  begin

    data_padded                          <= (others => '0');
    data_padded(DATA_WIDTH - 1 downto 0) <= data;

  end process p_pad;

  -- Compute idx, data_word from the current inputs.
  p_word : process (data_padded, data_req_idx)

    -- Working values for idx.
    variable idx : integer;

  begin

    idx := to_integer(unsigned(data_req_idx));

    if (idx < MAX_DATA_NUM_WORDS) then
      data_word <= data_padded((idx + 1) * 16 - 1 downto idx * 16);
    else
      data_word <= (others => '0');
    end if;

  end process p_word;

  -- Connect the ep interface.
  u_ep : peripheral_dbg_soc_osd_event_packetization
    generic map (
      MAX_DATA_NUM_WORDS => MAX_DATA_NUM_WORDS,
      MAX_PKT_LEN        => MAX_PKT_LEN
    )
    port map (
      clk             => clk,
      rst             => rst,
      debug_out       => debug_out,
      debug_out_ready => debug_out_ready,
      id              => id,
      dest            => dest,
      overflow        => overflow,
      event_available => event_available,
      event_consumed  => event_consumed,
      data_num_words  => num_words_vec,
      data_req_valid  => data_req_valid,
      data_req_idx    => data_req_idx,
      data            => data_word
    );

end architecture rtl;
