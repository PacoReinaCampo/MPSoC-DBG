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
--   Nico Gutmann <nicolai.gutmann@gmail.com>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Transfer memory requests and data between debug packets and the bus.

entity peripheral_dbg_soc_osd_mam_if_wb is
  generic (
    -- Data width and related transfer limits.
    DATA_WIDTH : integer := 32;
    ADDR_WIDTH : integer := 32
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk_i : in    std_logic;
    rst_i : in    std_logic;

    -- Flow control and payload for the transfer handshake.
    req_valid : in    std_logic;
    req_ready : out   std_logic;
    req_we    : in    std_logic;
    req_addr  : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
    req_burst : in    std_logic;
    req_beats : in    std_logic_vector(12 downto 0);

    -- Flow control and payload for the transfer handshake.
    write_valid : in    std_logic;
    write_data  : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    write_strb  : in    std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
    write_ready : out   std_logic;

    -- Flow control and payload for the transfer handshake.
    read_valid : out   std_logic;
    read_data  : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    read_ready : in    std_logic;

    -- Target transfer strobes and byte enables.
    stb_o  : out   std_logic;
    cyc_o  : out   std_logic;
    ack_i  : in    std_logic;
    we_o   : out   std_logic;
    addr_o : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    dat_o  : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    dat_i  : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    cti_o  : out   std_logic_vector(2 downto 0);
    bte_o  : out   std_logic_vector(1 downto 0);
    sel_o  : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0)
  );
end entity peripheral_dbg_soc_osd_mam_if_wb;

-- Implement the soc OSD mam if WB datapath and control.

architecture rtl of peripheral_dbg_soc_osd_mam_if_wb is

  -- Define sw.
  constant SW : integer := DATA_WIDTH / 8;

  -- Data representation for state.

  type state_t is (
    STATE_IDLE,
    STATE_WRITE_LAST,
    STATE_WRITE_LAST_WAIT,
    STATE_WRITE,
    STATE_WRITE_WAIT,
    STATE_READ,
    STATE_READ_WAIT
  );

  -- Current state and decoded transition.
  signal state             : state_t;
  signal nxt_state         : state_t;
  signal we_r              : std_logic;
  signal nxt_we_o          : std_logic;
  signal cti_r             : std_logic_vector(2 downto 0);
  signal nxt_cti_o         : std_logic_vector(2 downto 0);
  signal bte_r             : std_logic_vector(1 downto 0);
  signal nxt_bte_o         : std_logic_vector(1 downto 0);
  signal read_data_reg     : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal nxt_read_data_reg : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal dat_o_reg         : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal nxt_dat_o_reg     : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal sel_o_reg         : std_logic_vector(SW - 1 downto 0);
  signal nxt_sel_o_reg     : std_logic_vector(SW - 1 downto 0);
  signal addr_r            : std_logic_vector(ADDR_WIDTH - 1 downto 0);
  signal nxt_addr_o        : std_logic_vector(ADDR_WIDTH - 1 downto 0);
  signal beats             : unsigned(12 downto 0);
  signal nxt_beats         : unsigned(12 downto 0);
  signal stb_s             : std_logic;

begin

  stb_o  <= stb_s;
  cyc_o  <= stb_s;
  we_o   <= we_r;
  cti_o  <= cti_r;
  bte_o  <= bte_r;
  addr_o <= addr_r;

  -- Update state, we_r on the rising edge of clk_i.
  p_seq : process (clk_i)
  begin

    if rising_edge(clk_i) then
      if rst_i = '1' then
        state         <= STATE_IDLE;
        we_r          <= '0';
        cti_r         <= "000";
        bte_r         <= "00";
        read_data_reg <= (others => '0');
        dat_o_reg     <= (others => '0');
        sel_o_reg     <= (others => '1');
        addr_r        <= (others => '0');
        beats         <= (others => '0');
      else
        state         <= nxt_state;
        we_r          <= nxt_we_o;
        cti_r         <= nxt_cti_o;
        bte_r         <= nxt_bte_o;
        read_data_reg <= nxt_read_data_reg;
        dat_o_reg     <= nxt_dat_o_reg;
        sel_o_reg     <= nxt_sel_o_reg;
        addr_r        <= nxt_addr_o;
        beats         <= nxt_beats;
      end if;
    end if;

  end process p_seq;

  -- Compute nxt_state, nxt_we_o from the current inputs.
  p_comb : process (all)
  begin

    nxt_state         <= state;
    nxt_we_o          <= we_r;
    nxt_cti_o         <= cti_r;
    nxt_bte_o         <= "00";
    nxt_read_data_reg <= read_data_reg;
    nxt_dat_o_reg     <= dat_o_reg;
    nxt_sel_o_reg     <= sel_o_reg;
    nxt_addr_o        <= addr_r;
    nxt_beats         <= beats;

    sel_o       <= sel_o_reg;
    stb_s       <= '0';
    req_ready   <= '0';
    write_ready <= '0';
    read_valid  <= '0';
    dat_o       <= dat_o_reg;
    read_data   <= read_data_reg;

    case state is

      when STATE_IDLE =>

        req_ready <= '1';

        if req_burst = '1' then
          nxt_beats <= unsigned(req_beats);
        else
          nxt_beats <= to_unsigned(1, 13);
        end if;

        nxt_addr_o    <= req_addr;
        nxt_sel_o_reg <= (others => '1');

        if req_valid = '1' then
          if req_we = '1' then
            nxt_we_o <= '1';
            if (req_burst = '1') and (unsigned(req_beats) > 1) then
              nxt_cti_o <= "010";
              if write_valid = '1' then
                write_ready   <= '1';
                nxt_state     <= STATE_WRITE;
                nxt_dat_o_reg <= write_data;
                nxt_beats     <= unsigned(req_beats) - 1;
              else
                nxt_state <= STATE_WRITE_WAIT;
              end if;
            else
              nxt_cti_o <= "111";
              if req_burst = '1' then
                nxt_sel_o_reg <= (others => '1');
              else
                nxt_sel_o_reg <= write_strb;
              end if;
              if write_valid = '1' then
                write_ready   <= '1';
                nxt_state     <= STATE_WRITE_LAST;
                nxt_dat_o_reg <= write_data;
              else
                nxt_state <= STATE_WRITE_LAST_WAIT;
              end if;
            end if;
          else
            nxt_we_o  <= '0';
            nxt_state <= STATE_READ;
            if (req_burst = '1') and (unsigned(req_beats) > 1) then
              nxt_cti_o <= "010";
            else
              nxt_cti_o <= "111";
            end if;
          end if;
        end if;

      when STATE_WRITE_LAST_WAIT =>

        write_ready <= '1';

        if write_valid = '1' then
          nxt_state     <= STATE_WRITE_LAST;
          nxt_dat_o_reg <= write_data;
          nxt_sel_o_reg <= write_strb;
        end if;

      when STATE_WRITE_LAST =>

        stb_s <= '1';

        if ack_i = '1' then
          nxt_state <= STATE_IDLE;
          nxt_cti_o <= "000";
        end if;

      when STATE_WRITE_WAIT =>

        write_ready <= '1';

        if write_valid = '1' then
          nxt_state     <= STATE_WRITE;
          nxt_dat_o_reg <= write_data;
          nxt_beats     <= beats - 1;
        end if;

      when STATE_WRITE =>

        stb_s <= '1';

        if ack_i = '1' then
          nxt_addr_o <= std_logic_vector(unsigned(addr_r) + SW);
          if beats = 1 then
            nxt_cti_o <= "111";
            if write_valid = '1' then
              write_ready   <= '1';
              nxt_state     <= STATE_WRITE_LAST;
              nxt_dat_o_reg <= write_data;
            else
              nxt_state <= STATE_WRITE_LAST_WAIT;
            end if;
          else
            if write_valid = '1' then
              write_ready   <= '1';
              nxt_state     <= STATE_WRITE;
              nxt_dat_o_reg <= write_data;
              nxt_beats     <= beats - 1;
            else
              nxt_state <= STATE_WRITE_WAIT;
            end if;
          end if;
        end if;

      when STATE_READ =>

        stb_s <= '1';

        if ack_i = '1' then
          nxt_read_data_reg <= dat_i;
          nxt_beats         <= beats - 1;
          nxt_addr_o        <= std_logic_vector(unsigned(addr_r) + SW);
          nxt_state         <= STATE_READ_WAIT;
        end if;

      when STATE_READ_WAIT =>

        read_valid <= '1';

        if read_ready = '1' then
          if beats = 1 then
            nxt_cti_o <= "111";
          end if;
          if beats = 0 then
            nxt_state <= STATE_IDLE;
          else
            nxt_state <= STATE_READ;
          end if;
        end if;

      when others =>

        nxt_state <= STATE_IDLE;

    end case;

  end process p_comb;

end architecture rtl;
