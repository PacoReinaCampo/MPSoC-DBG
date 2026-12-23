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

entity peripheral_dbg_soc_osd_mam_if_apb4 is
  generic (
    -- Processor data width and associated bus dimensions in bits.
    XLEN : integer := 32;
    PLEN : integer := 32
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk_i : in    std_logic;
    rst_i : in    std_logic;

    -- Flow control and payload for the transfer handshake.
    req_valid : in    std_logic;
    req_ready : out   std_logic;
    req_we    : in    std_logic;
    req_addr  : in    std_logic_vector(PLEN - 1 downto 0);
    req_burst : in    std_logic;
    req_beats : in    std_logic_vector(12 downto 0);

    -- Flow control and payload for the transfer handshake.
    write_valid : in    std_logic;
    write_data  : in    std_logic_vector(XLEN - 1 downto 0);
    write_strb  : in    std_logic_vector(XLEN / 8 - 1 downto 0);
    write_ready : out   std_logic;

    -- Flow control and payload for the transfer handshake.
    read_valid : out   std_logic;
    read_data  : out   std_logic_vector(XLEN - 1 downto 0);
    read_ready : in    std_logic;

    -- APB select, access and completion signals.
    apb4_psel_o    : out   std_logic;
    apb4_penable_o : out   std_logic;
    apb4_paddr_o   : out   std_logic_vector(PLEN - 1 downto 0);
    apb4_pwrite_o  : out   std_logic;
    apb4_pwdata_o  : out   std_logic_vector(XLEN - 1 downto 0);
    apb4_pstrb_o   : out   std_logic_vector(XLEN / 8 - 1 downto 0);
    apb4_pprot_o   : out   std_logic_vector(2 downto 0);
    apb4_prdata_i  : in    std_logic_vector(XLEN - 1 downto 0);
    apb4_pready_i  : in    std_logic;
    apb4_pslverr_i : in    std_logic
  );
end entity peripheral_dbg_soc_osd_mam_if_apb4;

-- Implement the soc OSD mam if APB4 datapath and control.

architecture rtl of peripheral_dbg_soc_osd_mam_if_apb4 is

  -- Define sw.
  constant SW : integer := XLEN / 8;

  -- Data representation for state.

  type state_t is (
    STATE_IDLE,
    STATE_WWAIT,
    STATE_SETUP,
    STATE_ACCESS,
    STATE_RWAIT
  );

  -- Latch the request address and associated transfer fields.
  signal state     : state_t;
  signal we_reg    : std_logic;
  signal burst_reg : std_logic;
  signal addr_reg  : std_logic_vector(PLEN - 1 downto 0);
  signal wdata_reg : std_logic_vector(XLEN - 1 downto 0);
  signal wstrb_reg : std_logic_vector(SW - 1 downto 0);
  signal rdata_reg : std_logic_vector(XLEN - 1 downto 0);
  signal beats_reg : unsigned(12 downto 0);

begin

  -- Update state, we_reg on the rising edge of clk_i.
  p_seq : process (clk_i)
  begin

    if rising_edge(clk_i) then
      if rst_i = '1' then
        state     <= STATE_IDLE;
        we_reg    <= '0';
        burst_reg <= '0';
        addr_reg  <= (others => '0');
        wdata_reg <= (others => '0');
        wstrb_reg <= (others => '1');
        rdata_reg <= (others => '0');
        beats_reg <= (others => '0');
      else

        case state is

          when STATE_IDLE =>

            if req_valid = '1' then
              we_reg    <= req_we;
              burst_reg <= req_burst;
              addr_reg  <= req_addr;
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
                  state <= STATE_SETUP;
                else
                  state <= STATE_WWAIT;
                end if;
              else
                wstrb_reg <= (others => '0');
                state     <= STATE_SETUP;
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
              state <= STATE_SETUP;
            end if;

          when STATE_SETUP =>

            state <= STATE_ACCESS;

          when STATE_ACCESS =>

            if apb4_pready_i = '1' then
              if we_reg = '1' then
                if beats_reg <= 1 then
                  state <= STATE_IDLE;
                else
                  addr_reg  <= std_logic_vector(unsigned(addr_reg) + SW);
                  beats_reg <= beats_reg - 1;
                  if write_valid = '1' then
                    wdata_reg <= write_data;
                    wstrb_reg <= (others => '1');
                    state     <= STATE_SETUP;
                  else
                    state <= STATE_WWAIT;
                  end if;
                end if;
              else
                rdata_reg <= apb4_prdata_i;
                state     <= STATE_RWAIT;
              end if;
            end if;

          when STATE_RWAIT =>

            if read_ready = '1' then
              if beats_reg <= 1 then
                state <= STATE_IDLE;
              else
                addr_reg  <= std_logic_vector(unsigned(addr_reg) + SW);
                beats_reg <= beats_reg - 1;
                state     <= STATE_SETUP;
              end if;
            end if;

        end case;

      end if;
    end if;

  end process p_seq;

  req_ready   <= '1' when state = STATE_IDLE else '0';
  write_ready <= '1' when ((state = STATE_IDLE) and (req_valid = '1') and (req_we = '1')) or
                   (state = STATE_WWAIT) or
                   ((state = STATE_ACCESS) and (apb4_pready_i = '1') and (we_reg = '1') and (beats_reg > 1)) else '0';
  read_valid  <= '1' when state = STATE_RWAIT else '0';
  read_data   <= rdata_reg;

  apb4_psel_o    <= '1' when (state = STATE_SETUP) or (state = STATE_ACCESS) else '0';
  apb4_penable_o <= '1' when state = STATE_ACCESS else '0';
  apb4_paddr_o   <= addr_reg;
  apb4_pwrite_o  <= we_reg;
  apb4_pwdata_o  <= wdata_reg;
  apb4_pstrb_o   <= wstrb_reg when we_reg = '1' else (others => '0');
  apb4_pprot_o   <= "000";

end architecture rtl;
