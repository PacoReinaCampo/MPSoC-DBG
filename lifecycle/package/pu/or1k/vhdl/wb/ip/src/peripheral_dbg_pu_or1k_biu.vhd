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

-- Transfer debug requests and return responses across clock domains.

entity peripheral_dbg_pu_or1k_biu is
  port (
    -- Debug interface signals
    tck_i    : in    std_logic;
    rst_i    : in    std_logic;
    data_i   : in    std_logic_vector(31 downto 0);
    data_o   : out   std_logic_vector(31 downto 0);
    addr_i   : in    std_logic_vector(31 downto 0);
    strobe_i : in    std_logic;
    rd_wrn_i : in    std_logic;
    rdy_o    : out   std_logic;

    -- OR1K SPR bus signals
    cpu_clk_i  : in    std_logic;
    cpu_addr_o : out   std_logic_vector(31 downto 0);
    cpu_data_i : in    std_logic_vector(31 downto 0);
    cpu_data_o : out   std_logic_vector(31 downto 0);
    cpu_stb_o  : out   std_logic;
    cpu_we_o   : out   std_logic;
    cpu_ack_i  : in    std_logic
  );
end entity peripheral_dbg_pu_or1k_biu;

-- Implement the or1k BIU datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_biu is

  -- State encodings for the transfer sequencer.
  constant STATE_IDLE     : std_logic := '0';
  constant STATE_TRANSFER : std_logic := '1';

  -- Latch the request address and associated transfer fields.
  signal addr_reg     : std_logic_vector(31 downto 0);
  signal data_in_reg  : std_logic_vector(31 downto 0);
  signal data_out_reg : std_logic_vector(31 downto 0);
  signal wr_reg       : std_logic;
  signal str_sync     : std_logic;
  signal rdy_sync     : std_logic;
  signal rdy_int      : std_logic;

  -- Synchronize request and completion events between clock domains.
  signal rdy_sync_tff1   : std_logic;
  signal rdy_sync_tff2   : std_logic;
  signal rdy_sync_tff2q  : std_logic;
  signal str_sync_wbff1  : std_logic;
  signal str_sync_wbff2  : std_logic;
  signal str_sync_wbff2q : std_logic;

  -- Synchronize request and completion events between clock domains.
  signal data_o_en    : std_logic;
  signal rdy_sync_en  : std_logic;
  signal start_toggle : std_logic;

  -- Current state and decoded transition.
  signal cpu_fsm_state  : std_logic;
  signal next_fsm_state : std_logic;

begin

  -- TCK clock domain
  p_tck_latch : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      addr_reg    <= (others => '0');
      data_in_reg <= (others => '0');
      wr_reg      <= '0';
    elsif rising_edge(tck_i) then
      if (strobe_i = '1' and rdy_int = '1') then
        addr_reg <= addr_i;
        if (rd_wrn_i = '0') then
          data_in_reg <= data_i;
        end if;
        wr_reg <= not rd_wrn_i;
      end if;
    end if;

  end process p_tck_latch;

  -- Update str_sync on the rising edge of tck_i.
  p_str_sync : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      str_sync <= '0';
    elsif rising_edge(tck_i) then
      if (strobe_i = '1' and rdy_int = '1') then
        str_sync <= not str_sync;
      end if;
    end if;

  end process p_str_sync;

  -- Update rdy_sync_tff1, rdy_sync_tff2 on the rising edge of tck_i.
  p_rdy_sync_tck : process (tck_i, rst_i)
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

  end process p_rdy_sync_tck;

  rdy_o      <= rdy_int;
  cpu_data_o <= data_in_reg;
  cpu_we_o   <= wr_reg;
  cpu_addr_o <= addr_reg;
  data_o     <= data_out_reg;

  -- CPU clock domain
  p_str_sync_cpu : process (cpu_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      str_sync_wbff1  <= '0';
      str_sync_wbff2  <= '0';
      str_sync_wbff2q <= '0';
    elsif rising_edge(cpu_clk_i) then
      str_sync_wbff1  <= str_sync;
      str_sync_wbff2  <= str_sync_wbff1;
      str_sync_wbff2q <= str_sync_wbff2;
    end if;

  end process p_str_sync_cpu;

  start_toggle <= '1' when (str_sync_wbff2 /= str_sync_wbff2q) else '0';

  -- Update data_out_reg on the rising edge of cpu_clk_i.
  p_data_out : process (cpu_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      data_out_reg <= (others => '0');
    elsif rising_edge(cpu_clk_i) then
      if (data_o_en = '1') then
        data_out_reg <= cpu_data_i;
      end if;
    end if;

  end process p_data_out;

  -- Update rdy_sync on the rising edge of cpu_clk_i.
  p_rdy_toggle : process (cpu_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      rdy_sync <= '0';
    elsif rising_edge(cpu_clk_i) then
      if (rdy_sync_en = '1') then
        rdy_sync <= not rdy_sync;
      end if;
    end if;

  end process p_rdy_toggle;

  -- Update cpu_fsm_state on the rising edge of cpu_clk_i.
  p_fsm_seq : process (cpu_clk_i, rst_i)
  begin

    if (rst_i = '1') then
      cpu_fsm_state <= STATE_IDLE;
    elsif rising_edge(cpu_clk_i) then
      cpu_fsm_state <= next_fsm_state;
    end if;

  end process p_fsm_seq;

  -- Compute next_fsm_state from the current inputs.
  p_fsm_next : process (cpu_fsm_state, start_toggle, cpu_ack_i)
  begin

    case cpu_fsm_state is

      when STATE_IDLE =>

        if (start_toggle = '1' and cpu_ack_i = '0') then
          next_fsm_state <= STATE_TRANSFER;
        else
          next_fsm_state <= STATE_IDLE;
        end if;

      when STATE_TRANSFER =>

        if (cpu_ack_i = '1') then
          next_fsm_state <= STATE_IDLE;
        else
          next_fsm_state <= STATE_TRANSFER;
        end if;

      when others =>

        next_fsm_state <= STATE_IDLE;

    end case;

  end process p_fsm_next;

  -- Compute rdy_sync_en, data_o_en from the current inputs.
  p_fsm_out : process (cpu_fsm_state, start_toggle, cpu_ack_i, wr_reg)
  begin

    rdy_sync_en <= '0';
    data_o_en   <= '0';
    cpu_stb_o   <= '0';

    case cpu_fsm_state is

      when STATE_IDLE =>

        if (start_toggle = '1') then
          cpu_stb_o <= '1';
          if (cpu_ack_i = '1') then
            rdy_sync_en <= '1';
          end if;
          if (cpu_ack_i = '1' and wr_reg = '0') then
            data_o_en <= '1';
          end if;
        end if;

      when STATE_TRANSFER =>

        cpu_stb_o <= '1';

        if (cpu_ack_i = '1') then
          data_o_en   <= '1';
          rdy_sync_en <= '1';
        end if;

      when others =>

        null;

    end case;

  end process p_fsm_out;

end architecture rtl;
