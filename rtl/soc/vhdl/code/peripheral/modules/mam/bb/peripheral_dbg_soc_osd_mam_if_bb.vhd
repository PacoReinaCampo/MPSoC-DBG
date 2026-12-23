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

entity peripheral_dbg_soc_osd_mam_if_bb is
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

    -- Address and data exchange with the target.
    addr_o : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    din_o  : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    en_o   : out   std_logic;
    we_o   : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
    dout_i : in    std_logic_vector(DATA_WIDTH - 1 downto 0)
  );
end entity peripheral_dbg_soc_osd_mam_if_bb;

-- Implement the soc OSD mam if bb datapath and control.

architecture rtl of peripheral_dbg_soc_osd_mam_if_bb is

  -- Define sw.
  constant SW : integer := DATA_WIDTH / 8;

  -- Data representation for state.

  type state_t is (
    STATE_IDLE,
    STATE_WWAIT,
    STATE_WRITE,
    STATE_READ_REQ,
    STATE_READ_WAIT
  );

  -- Latch the request address and associated transfer fields.
  signal state     : state_t;
  signal addr_reg  : std_logic_vector(ADDR_WIDTH - 1 downto 0);
  signal wdata_reg : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal wstrb_reg : std_logic_vector(SW - 1 downto 0);
  signal burst_reg : std_logic;
  signal rdata_reg : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal beats_reg : unsigned(12 downto 0);

begin

  -- Update state, addr_reg on the rising edge of clk_i.
  p_seq : process (clk_i)
  begin

    if rising_edge(clk_i) then
      if rst_i = '1' then
        state     <= STATE_IDLE;
        addr_reg  <= (others => '0');
        wdata_reg <= (others => '0');
        wstrb_reg <= (others => '0');
        burst_reg <= '0';
        rdata_reg <= (others => '0');
        beats_reg <= (others => '0');
      else

        case state is

          when STATE_IDLE =>

            if req_valid = '1' then
              addr_reg  <= req_addr;
              burst_reg <= req_burst;
              if req_burst = '1' then
                beats_reg <= unsigned(req_beats);
              else
                beats_reg <= to_unsigned(1, 13);
              end if;
              if req_we = '1' then
                if write_valid = '1' then
                  wdata_reg <= write_data;
                  if req_burst = '1' then
                    wstrb_reg <= (others => '1');
                  else
                    wstrb_reg <= write_strb;
                  end if;
                  state <= STATE_WRITE;
                else
                  state <= STATE_WWAIT;
                end if;
              else
                state <= STATE_READ_REQ;
              end if;
            end if;

          when STATE_WWAIT =>

            if write_valid = '1' then
              wdata_reg <= write_data;
              if burst_reg = '1' then
                wstrb_reg <= (others => '1');
              else
                wstrb_reg <= write_strb;
              end if;
              state <= STATE_WRITE;
            end if;

          when STATE_WRITE =>

            if beats_reg <= 1 then
              state <= STATE_IDLE;
            else
              addr_reg  <= std_logic_vector(unsigned(addr_reg) + SW);
              beats_reg <= beats_reg - 1;
              if write_valid = '1' then
                wdata_reg <= write_data;
                if burst_reg = '1' then
                  wstrb_reg <= (others => '1');
                else
                  wstrb_reg <= write_strb;
                end if;
                state <= STATE_WRITE;
              else
                state <= STATE_WWAIT;
              end if;
            end if;

          when STATE_READ_REQ =>

            rdata_reg <= dout_i;
            state     <= STATE_READ_WAIT;

          when STATE_READ_WAIT =>

            if read_ready = '1' then
              if beats_reg <= 1 then
                state <= STATE_IDLE;
              else
                addr_reg  <= std_logic_vector(unsigned(addr_reg) + SW);
                beats_reg <= beats_reg - 1;
                state     <= STATE_READ_REQ;
              end if;
            end if;

        end case;

      end if;
    end if;

  end process p_seq;

  req_ready   <= '1' when state = STATE_IDLE else '0';
  write_ready <= '1' when ((state = STATE_IDLE) and (req_valid = '1') and (req_we = '1')) or
                   (state = STATE_WWAIT) or
                   ((state = STATE_WRITE) and (beats_reg > 1)) else '0';
  read_valid  <= '1' when state = STATE_READ_WAIT else '0';
  read_data   <= rdata_reg;

  addr_o <= addr_reg;
  din_o  <= wdata_reg;
  en_o   <= '1' when (state = STATE_WRITE) or (state = STATE_READ_REQ) else '0';
  we_o   <= wstrb_reg when state = STATE_WRITE else (others => '0');

end architecture rtl;
