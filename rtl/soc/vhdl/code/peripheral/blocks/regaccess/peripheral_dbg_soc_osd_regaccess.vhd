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

-- Route debug register requests and responses.

entity peripheral_dbg_soc_osd_regaccess is
  generic (
    -- Module identity and register interface limits reported over the debug network.
    MOD_VENDOR             : std_logic_vector(15 downto 0) := X"0000";
    MOD_TYPE               : std_logic_vector(15 downto 0) := X"0000";
    MOD_VERSION            : std_logic_vector(15 downto 0) := X"0000";
    MAX_REG_SIZE           : integer                       := 16;
    CAN_STALL              : integer                       := 0;
    MOD_EVENT_DEST_DEFAULT : std_logic_vector(15 downto 0) := X"0000"
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk             : in    std_logic;
    rst             : in    std_logic;
    id              : in    std_logic_vector(15 downto 0);
    debug_in        : in    dii_flit_t;
    debug_in_ready  : out   std_logic;
    debug_out       : out   dii_flit_t;
    debug_out_ready : in    std_logic;
    reg_request     : out   std_logic;
    reg_write       : out   std_logic;
    reg_addr        : out   std_logic_vector(15 downto 0);
    reg_size        : out   std_logic_vector(1 downto 0);
    reg_wdata       : out   std_logic_vector(MAX_REG_SIZE - 1 downto 0);
    reg_ack         : in    std_logic;
    reg_err         : in    std_logic;
    reg_rdata       : in    std_logic_vector(MAX_REG_SIZE - 1 downto 0);
    stall           : out   std_logic;
    event_dest      : out   std_logic_vector(15 downto 0)
  );
end entity peripheral_dbg_soc_osd_regaccess;

-- Implement the soc OSD regaccess datapath and control.

architecture rtl of peripheral_dbg_soc_osd_regaccess is

  -- Data representation for state.

  type state_t is (
    STATE_IDLE, STATE_SRC, STATE_FLAGS, STATE_ADDR, STATE_WRITE_DATA,
    STATE_EXT_REQ, STATE_RESP_DEST, STATE_RESP_SRC, STATE_RESP_FLAGS, STATE_RESP_DATA, STATE_DROP
  );

  -- Track progress through the transfer sequence.
  signal state        : state_t;
  signal req_src      : std_logic_vector(15 downto 0);
  signal req_type_sub : std_logic_vector(3 downto 0);
  signal req_addr_q   : std_logic_vector(15 downto 0);
  signal req_write_q  : std_logic;
  signal req_size_q   : std_logic_vector(1 downto 0);
  signal req_wdata_q  : std_logic_vector(MAX_REG_SIZE - 1 downto 0);
  signal resp_rdata_q : std_logic_vector(MAX_REG_SIZE - 1 downto 0);
  signal resp_err_q   : std_logic;
  signal word_cnt     : integer range 0 to 4;
  signal num_words    : integer range 1 to 4;
  signal cs_reg       : std_logic_vector(15 downto 0);
  signal evdest_reg   : std_logic_vector(15 downto 0);

  -- Compute the words for size result.

  function words_for_size (
    -- Encoded size of this access.
    sz : std_logic_vector(1 downto 0)
  ) return integer is
  begin

    case sz is

      when ACCESS_SIZE_16 => return 1;

      when ACCESS_SIZE_32 => return 2;

      when ACCESS_SIZE_64 => return 4;

      when others => return 1;

    end case;

  end function;

  -- Compute the size supported result.

  function size_supported (
    -- Encoded size of this access.
    sz : std_logic_vector(1 downto 0)
  ) return boolean is
  begin

    case sz is

      when ACCESS_SIZE_16 => return (MAX_REG_SIZE >= 16);

      when ACCESS_SIZE_32 => return (MAX_REG_SIZE >= 32);

      when ACCESS_SIZE_64 => return (MAX_REG_SIZE >= 64);

      when others => return false;

    end case;

  end function;

begin

  stall       <= cs_reg(0) when (CAN_STALL /= 0) else '0';
  event_dest  <= evdest_reg;
  reg_addr    <= req_addr_q;
  reg_write   <= req_write_q;
  reg_size    <= req_size_q;
  reg_wdata   <= req_wdata_q;
  reg_request <= '1' when (state = STATE_EXT_REQ) else '0';

  -- Update state, req_src on the rising edge of clk.
  p_seq : process (clk)

    -- Working values for is_base through wval.
    variable is_base : boolean;
    variable wval    : std_logic_vector(15 downto 0);

  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state        <= STATE_IDLE;
        req_src      <= (others => '0');
        req_type_sub <= (others => '0');
        req_addr_q   <= (others => '0');
        req_write_q  <= '0';
        req_size_q   <= ACCESS_SIZE_16;
        req_wdata_q  <= (others => '0');
        resp_rdata_q <= (others => '0');
        resp_err_q   <= '0';
        word_cnt     <= 0;
        num_words    <= 1;
        if (CAN_STALL /= 0) then
          cs_reg <= X"0001";
        else
          cs_reg <= X"0000";
        end if;
        evdest_reg <= MOD_EVENT_DEST_DEFAULT;
      else

        case state is

          when STATE_IDLE =>

            if (debug_in.valid = '1') then
              if (debug_in.last = '1') then
                state <= STATE_IDLE;
              else
                state <= STATE_SRC;
              end if;
            end if;

          when STATE_SRC =>

            if (debug_in.valid = '1') then
              req_src <= debug_in.data;
              if (debug_in.last = '1') then
                state <= STATE_IDLE;
              else
                state <= STATE_FLAGS;
              end if;
            end if;

          when STATE_FLAGS =>

            if (debug_in.valid = '1') then
              req_type_sub <= debug_in.data(13 downto 10);
              req_write_q  <= debug_in.data(12);
              req_size_q   <= debug_in.data(11 downto 10);
              num_words    <= words_for_size(debug_in.data(11 downto 10));
              word_cnt     <= 0;
              if (debug_in.last = '1') then
                state <= STATE_IDLE;
              elsif (debug_in.data(15 downto 14) = TYPE_REG) then
                state <= STATE_ADDR;
              else
                state <= STATE_DROP;
              end if;
            end if;

          when STATE_ADDR =>

            if (debug_in.valid = '1') then
              req_addr_q  <= debug_in.data;
              req_wdata_q <= (others => '0');
              word_cnt    <= 0;
              if (req_write_q = '1') then
                if (debug_in.last = '1') then
                  resp_err_q <= '1';
                  state      <= STATE_RESP_DEST;
                else
                  state <= STATE_WRITE_DATA;
                end if;
              else
                -- Read request
                is_base := (unsigned(debug_in.data) < 5);
                if (not size_supported(req_size_q)) then
                  resp_err_q <= '1';
                  state      <= STATE_RESP_DEST;
                elsif is_base then
                  resp_err_q   <= '0';
                  resp_rdata_q <= (others => '0');

                  case debug_in.data is

                    when REG_MOD_VENDOR => resp_rdata_q(15 downto 0) <= MOD_VENDOR;

                    when REG_MOD_TYPE => resp_rdata_q(15 downto 0) <= MOD_TYPE;

                    when REG_MOD_VERSION => resp_rdata_q(15 downto 0) <= MOD_VERSION;

                    when REG_MOD_CS => resp_rdata_q(15 downto 0) <= cs_reg;

                    when REG_MOD_EVDEST => resp_rdata_q(15 downto 0) <= evdest_reg;

                    when others => resp_err_q <= '1';

                  end case;

                  state <= STATE_RESP_DEST;
                else
                  state <= STATE_EXT_REQ;
                end if;
              end if;
            end if;

          when STATE_WRITE_DATA =>

            if (debug_in.valid = '1') then
              if (word_cnt * 16 + 15 < MAX_REG_SIZE) then
                req_wdata_q(word_cnt * 16 + 15 downto word_cnt * 16) <= debug_in.data;
              end if;
              if (debug_in.last = '1' or (word_cnt + 1 >= num_words)) then
                is_base := (unsigned(req_addr_q) < 5);
                wval    := debug_in.data;
                if (not size_supported(req_size_q)) then
                  resp_err_q <= '1';
                  state      <= STATE_RESP_DEST;
                elsif is_base then
                  resp_err_q <= '0';

                  case req_addr_q is

                    when REG_MOD_CS =>

                      if (CAN_STALL /= 0) then
                        cs_reg(0) <= wval(0);
                      end if;

                    when REG_MOD_EVDEST => evdest_reg <= wval;

                    when others => resp_err_q <= '1';

                  end case;

                  state <= STATE_RESP_DEST;
                else
                  state <= STATE_EXT_REQ;
                end if;
              else
                word_cnt <= word_cnt + 1;
              end if;
            end if;

          when STATE_EXT_REQ =>

            if (reg_ack = '1' or reg_err = '1') then
              resp_err_q   <= reg_err;
              resp_rdata_q <= reg_rdata;
              word_cnt     <= 0;
              state        <= STATE_RESP_DEST;
            end if;

          when STATE_RESP_DEST =>

            if (debug_out_ready = '1') then
              state <= STATE_RESP_SRC;
            end if;

          when STATE_RESP_SRC =>

            if (debug_out_ready = '1') then
              state <= STATE_RESP_FLAGS;
            end if;

          when STATE_RESP_FLAGS =>

            if (debug_out_ready = '1') then
              word_cnt <= 0;
              if (req_write_q = '1' or resp_err_q = '1') then
                state <= STATE_IDLE;
              else
                state <= STATE_RESP_DATA;
              end if;
            end if;

          when STATE_RESP_DATA =>

            if (debug_out_ready = '1') then
              if (word_cnt + 1 >= num_words) then
                state <= STATE_IDLE;
              else
                word_cnt <= word_cnt + 1;
              end if;
            end if;

          when STATE_DROP =>

            if (debug_in.valid = '1' and debug_in.last = '1') then
              state <= STATE_IDLE;
            end if;

        end case;

      end if;
    end if;

  end process p_seq;

  -- Compute debug_in_ready, debug_out from the current inputs.
  p_comb : process (state, req_src, id, req_write_q, req_size_q, resp_err_q, resp_rdata_q, word_cnt, num_words)
  begin

    debug_in_ready <= '0';
    debug_out      <= DII_FLIT_ZERO;

    case state is

      when STATE_IDLE | STATE_SRC | STATE_FLAGS | STATE_ADDR | STATE_WRITE_DATA | STATE_DROP =>

        debug_in_ready <= '1';

      when STATE_EXT_REQ =>

        null;

      when STATE_RESP_DEST =>

        debug_out.valid <= '1';
        debug_out.data  <= req_src;

      when STATE_RESP_SRC =>

        debug_out.valid <= '1';
        debug_out.data  <= id;

      when STATE_RESP_FLAGS =>

        debug_out.valid <= '1';

        if (req_write_q = '1') then
          debug_out.last <= '1';
          if (resp_err_q = '1') then
            debug_out.data <= TYPE_REG & TYPE_SUB_RESP_WRITE_REG_ERROR & "0000000000";
          else
            debug_out.data <= TYPE_REG & TYPE_SUB_RESP_WRITE_REG_SUCCESS & "0000000000";
          end if;
        else
          if (resp_err_q = '1') then
            debug_out.last <= '1';
            debug_out.data <= TYPE_REG & TYPE_SUB_RESP_READ_REG_ERROR & "0000000000";
          else
            debug_out.last <= '0';
            debug_out.data <= TYPE_REG & "10" & req_size_q & "0000000000";
          end if;
        end if;

      when STATE_RESP_DATA =>

        debug_out.valid <= '1';

        if (word_cnt * 16 + 15 < MAX_REG_SIZE) then
          debug_out.data <= resp_rdata_q(word_cnt * 16 + 15 downto word_cnt * 16);
        end if;

        if (word_cnt + 1 >= num_words) then
          debug_out.last <= '1';
        end if;

    end case;

  end process p_comb;

end architecture rtl;
