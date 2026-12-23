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
--              Debug Interface                                               --
--              PU-OR1K                                                       --
--              WishBone Bus Interface                          --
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
--   Nathan Yawn <nathan.yawn@opencores.org>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_dbg_pu_or1k_defines_wb_pkg.all;

-- Transfer debug requests and return responses across clock domains.

entity peripheral_dbg_pu_or1k_wb_biu is
  port (
    -- Debug interface signals
    tck_i       : in    std_logic;
    rst_i       : in    std_logic;
    data_i      : in    std_logic_vector(31 downto 0);
    data_o      : out   std_logic_vector(31 downto 0);
    addr_i      : in    std_logic_vector(31 downto 0);
    strobe_i    : in    std_logic;
    rd_wrn_i    : in    std_logic;
    rdy_o       : out   std_logic;
    err_o       : out   std_logic;
    word_size_i : in    std_logic_vector(2 downto 0);

    -- WishBone Bus Interface master signals
    wb_clk_i : in    std_logic;
    wb_adr_o : out   std_logic_vector(31 downto 0);
    wb_dat_o : out   std_logic_vector(31 downto 0);
    wb_dat_i : in    std_logic_vector(31 downto 0);
    wb_cyc_o : out   std_logic;
    wb_stb_o : out   std_logic;
    wb_sel_o : out   std_logic_vector(3 downto 0);
    wb_we_o  : out   std_logic;
    wb_ack_i : in    std_logic;
    wb_cab_o : out   std_logic;
    wb_err_i : in    std_logic;
    wb_cti_o : out   std_logic_vector(2 downto 0);
    wb_bte_o : out   std_logic_vector(1 downto 0)
  );
end entity peripheral_dbg_pu_or1k_wb_biu;

-- Implement the or1k WB BIU datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_wb_biu is

  -- State encodings for the transfer sequencer.
  constant STATE_IDLE     : std_logic := '0';
  constant STATE_TRANSFER : std_logic := '1';

  -- Latch the request address and associated transfer fields.
  signal sel_reg      : std_logic_vector(3 downto 0);
  signal size_reg     : std_logic_vector(2 downto 0);
  signal addr_reg     : std_logic_vector(31 downto 0);
  signal data_in_reg  : std_logic_vector(31 downto 0);
  signal data_out_reg : std_logic_vector(31 downto 0);
  signal wr_reg       : std_logic;
  signal str_sync     : std_logic;
  signal rdy_sync     : std_logic;
  signal err_reg      : std_logic;
  signal rdy_int      : std_logic;

  -- Synchronize request and completion events between clock domains.
  signal rdy_sync_tff1  : std_logic;
  signal rdy_sync_tff2  : std_logic;
  signal rdy_sync_tff2q : std_logic;
  signal str_sync_bff1  : std_logic;
  signal str_sync_bff2  : std_logic;
  signal str_sync_bff2q : std_logic;

  -- Synchronize request and completion events between clock domains.
  signal be_dec           : std_logic_vector(3 downto 0);
  signal start_toggle     : std_logic;
  signal swapped_data_i   : std_logic_vector(31 downto 0);
  signal swapped_data_out : std_logic_vector(31 downto 0);
  signal data_o_en        : std_logic;
  signal rdy_sync_en      : std_logic;
  signal err_en           : std_logic;
  signal wb_fsm_state     : std_logic;
  signal next_fsm_state   : std_logic;

begin

  -- Compute be_dec from the current inputs.
  p_be_dec : process (word_size_i, addr_i)
  begin

    if DBG_WB_LITTLE_ENDIAN then

      case word_size_i is

        when "001" =>

          case addr_i(1 downto 0) is

            when "00" => be_dec <= "0001";

            when "01" => be_dec <= "0010";

            when "10" => be_dec <= "0100";

            when others => be_dec <= "1000";

          end case;

        when "010" =>

          if (addr_i(1) = '1') then
            be_dec <= "1100";
          else
            be_dec <= "0011";
          end if;

        when others =>

          be_dec <= "1111";

      end case;

    else

      case word_size_i is

        when "001" =>

          case addr_i(1 downto 0) is

            when "00" => be_dec <= "1000";

            when "01" => be_dec <= "0100";

            when "10" => be_dec <= "0010";

            when others => be_dec <= "0001";

          end case;

        when "010" =>

          if (addr_i(1) = '1') then
            be_dec <= "0011";
          else
            be_dec <= "1100";
          end if;

        when others =>

          be_dec <= "1111";

      end case;

    end if;

  end process p_be_dec;

  -- Evaluate the swap in logic.
  p_swap_in : process (be_dec, data_i)
  begin

    case be_dec is

      when "1111" => swapped_data_i <= data_i;

      when "0011" => swapped_data_i <= X"0000" & data_i(31 downto 16);

      when "1100" => swapped_data_i <= data_i;

      when "0001" => swapped_data_i <= X"000000" & data_i(31 downto 24);

      when "0010" => swapped_data_i <= X"0000" & data_i(31 downto 24) & X"00";

      when "0100" => swapped_data_i <= X"00" & data_i(31 downto 24) & X"0000";

      when "1000" => swapped_data_i <= data_i(31 downto 24) & X"000000";

      when others => swapped_data_i <= data_i;

    end case;

  end process p_swap_in;

  -- Update sel_reg, size_reg on the rising edge of tck_i.
  p_tck_latch : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      sel_reg     <= (others => '0');
      size_reg    <= "100";
      addr_reg    <= (others => '0');
      data_in_reg <= (others => '0');
      wr_reg      <= '0';
      str_sync    <= '0';
    elsif rising_edge(tck_i) then
      if (strobe_i = '1' and rdy_int = '1') then
        sel_reg  <= be_dec;
        size_reg <= word_size_i;
        addr_reg <= addr_i;
        if (rd_wrn_i = '0') then
          data_in_reg <= swapped_data_i;
        end if;
        wr_reg   <= not rd_wrn_i;
        str_sync <= not str_sync;
      end if;
    end if;

  end process p_tck_latch;

  -- Update rdy_sync_tff1, rdy_sync_tff2 on the rising edge of tck_i.
  p_rdy_tck : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      rdy_sync_tff1  <= '0';
      rdy_sync_tff2  <= '0';
      rdy_sync_tff2q <= '0';
      rdy_int        <= '1';
    elsif rising_edge(tck_i) then
      rdy_sync_tff1  <= rdy_sync;
      rdy_sync_tff2  <= rdy_sync_tff1;
      rdy_sync_tff2q <= rdy_sync_tff2;
      if (strobe_i = '1' and rdy_int = '1') then
        rdy_int <= '0';
      elsif (rdy_sync_tff2 /= rdy_sync_tff2q) then
        rdy_int <= '1';
      end if;
    end if;

  end process p_rdy_tck;

  rdy_o  <= rdy_int;
  data_o <= data_out_reg;
  err_o  <= err_reg;

  -- Evaluate the swap out logic.
  p_swap_out : process (sel_reg, wb_dat_i)
  begin

    case sel_reg is

      when "1111" => swapped_data_out <= wb_dat_i;

      when "0011" => swapped_data_out <= wb_dat_i;

      when "1100" => swapped_data_out <= X"0000" & wb_dat_i(31 downto 16);

      when "0001" => swapped_data_out <= wb_dat_i;

      when "0010" => swapped_data_out <= X"000000" & wb_dat_i(15 downto 8);

      when "0100" => swapped_data_out <= X"0000" & wb_dat_i(31 downto 16);

      when "1000" => swapped_data_out <= X"000000" & wb_dat_i(31 downto 24);

      when others => swapped_data_out <= wb_dat_i;

    end case;

  end process p_swap_out;

  wb_dat_o <= data_in_reg;
  wb_we_o  <= wr_reg;
  wb_adr_o <= addr_reg;
  wb_sel_o <= sel_reg;
  wb_cti_o <= "000";
  wb_bte_o <= "00";
  wb_cab_o <= '0';

  -- Update str_sync_bff1, str_sync_bff2 on the rising edge of wb_clk_i.
  p_wb_sync : process (wb_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      str_sync_bff1  <= '0';
      str_sync_bff2  <= '0';
      str_sync_bff2q <= '0';
    elsif rising_edge(wb_clk_i) then
      str_sync_bff1  <= str_sync;
      str_sync_bff2  <= str_sync_bff1;
      str_sync_bff2q <= str_sync_bff2;
    end if;

  end process p_wb_sync;

  start_toggle <= '1' when (str_sync_bff2 /= str_sync_bff2q) else '0';

  -- Update err_reg, data_out_reg on the rising edge of wb_clk_i.
  p_wb_seq : process (wb_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      err_reg      <= '0';
      data_out_reg <= (others => '0');
      rdy_sync     <= '0';
      wb_fsm_state <= STATE_IDLE;
    elsif rising_edge(wb_clk_i) then
      if (err_en = '1') then
        err_reg <= wb_err_i;
      end if;
      if (data_o_en = '1') then
        data_out_reg <= swapped_data_out;
      end if;
      if (rdy_sync_en = '1') then
        rdy_sync <= not rdy_sync;
      end if;
      wb_fsm_state <= next_fsm_state;
    end if;

  end process p_wb_seq;

  -- Compute next_fsm_state from the current inputs.
  p_wb_next : process (wb_fsm_state, start_toggle, wb_ack_i, wb_err_i)
  begin

    case wb_fsm_state is

      when STATE_IDLE =>

        if (start_toggle = '1' and wb_ack_i = '0' and wb_err_i = '0') then
          next_fsm_state <= STATE_TRANSFER;
        else
          next_fsm_state <= STATE_IDLE;
        end if;

      when STATE_TRANSFER =>

        if (wb_ack_i = '1' or wb_err_i = '1') then
          next_fsm_state <= STATE_IDLE;
        else
          next_fsm_state <= STATE_TRANSFER;
        end if;

      when others =>

        next_fsm_state <= STATE_IDLE;

    end case;

  end process p_wb_next;

  -- Compute rdy_sync_en, err_en from the current inputs.
  p_wb_out : process (wb_fsm_state, start_toggle, wb_ack_i, wb_err_i, wr_reg)
  begin

    rdy_sync_en <= '0';
    err_en      <= '0';
    data_o_en   <= '0';
    wb_cyc_o    <= '0';
    wb_stb_o    <= '0';

    case wb_fsm_state is

      when STATE_IDLE =>

        if (start_toggle = '1') then
          wb_cyc_o <= '1';
          wb_stb_o <= '1';
          if (wb_ack_i = '1' or wb_err_i = '1') then
            err_en      <= '1';
            rdy_sync_en <= '1';
          end if;
          if (wb_ack_i = '1' and wr_reg = '0') then
            data_o_en <= '1';
          end if;
        end if;

      when STATE_TRANSFER =>

        wb_cyc_o <= '1';
        wb_stb_o <= '1';

        if (wb_ack_i = '1') then
          err_en      <= '1';
          data_o_en   <= '1';
          rdy_sync_en <= '1';
        elsif (wb_err_i = '1') then
          err_en      <= '1';
          rdy_sync_en <= '1';
        end if;

      when others =>

        null;

    end case;

  end process p_wb_out;

end architecture rtl;
