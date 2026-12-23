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

-- Connect processor and debug access to the shared bus.

entity peripheral_dbg_soc_mam_adapter_wb is
  generic (
    -- Bus dimensions and selection of the debug access path.
    AW        : integer := 32;
    DW        : integer := 32;
    USE_DEBUG : integer := 1
  );
  port (
    -- WishBone SLAVE interface: input side (to the CPU etc.)
    wb_in_adr_i : in    std_logic_vector(AW - 1 downto 0);
    wb_in_bte_i : in    std_logic_vector(1 downto 0);
    wb_in_cti_i : in    std_logic_vector(2 downto 0);
    wb_in_cyc_i : in    std_logic;
    wb_in_dat_i : in    std_logic_vector(DW - 1 downto 0);
    wb_in_sel_i : in    std_logic_vector(DW / 8 - 1 downto 0);
    wb_in_stb_i : in    std_logic;
    wb_in_we_i  : in    std_logic;
    wb_in_ack_o : out   std_logic;
    wb_in_err_o : out   std_logic;
    wb_in_rty_o : out   std_logic;
    wb_in_dat_o : out   std_logic_vector(DW - 1 downto 0);
    wb_in_clk_i : in    std_logic;
    wb_in_rst_i : in    std_logic;

    -- WishBone MASTER interface: output side (to the memory)
    wb_out_adr_i : out   std_logic_vector(AW - 1 downto 0);
    wb_out_bte_i : out   std_logic_vector(1 downto 0);
    wb_out_cti_i : out   std_logic_vector(2 downto 0);
    wb_out_cyc_i : out   std_logic;
    wb_out_dat_i : out   std_logic_vector(DW - 1 downto 0);
    wb_out_sel_i : out   std_logic_vector(DW / 8 - 1 downto 0);
    wb_out_stb_i : out   std_logic;
    wb_out_we_i  : out   std_logic;
    wb_out_ack_o : in    std_logic;
    wb_out_err_o : in    std_logic;
    wb_out_rty_o : in    std_logic;
    wb_out_dat_o : in    std_logic_vector(DW - 1 downto 0);
    wb_out_clk_i : out   std_logic;
    wb_out_rst_i : out   std_logic;

    -- MAM WishBone MASTER interface (incoming)
    wb_mam_adr_o : in    std_logic_vector(AW - 1 downto 0);
    wb_mam_cyc_o : in    std_logic;
    wb_mam_dat_o : in    std_logic_vector(DW - 1 downto 0);
    wb_mam_sel_o : in    std_logic_vector(DW / 8 - 1 downto 0);
    wb_mam_stb_o : in    std_logic;
    wb_mam_we_o  : in    std_logic;
    wb_mam_cab_o : in    std_logic;
    wb_mam_cti_o : in    std_logic_vector(2 downto 0);
    wb_mam_bte_o : in    std_logic_vector(1 downto 0);
    wb_mam_ack_i : out   std_logic;
    wb_mam_rty_i : out   std_logic;
    wb_mam_err_i : out   std_logic;
    wb_mam_dat_i : out   std_logic_vector(DW - 1 downto 0)
  );
end entity peripheral_dbg_soc_mam_adapter_wb;

-- Implement the soc mam adapter WB datapath and control.

architecture rtl of peripheral_dbg_soc_mam_adapter_wb is

begin

  wb_out_clk_i <= wb_in_clk_i;
  wb_out_rst_i <= wb_in_rst_i;

  -- Share the target bus with the memory access module.

  gen_dbg : if USE_DEBUG = 1 generate
    -- Data representation for arb state.

    type arb_state_t is (STATE_ARB_IDLE, STATE_ARB_ACCESS_MAM, STATE_ARB_ACCESS_CPU);

    -- Current state and decoded transition.
    signal fsm_arb_state      : arb_state_t;
    signal fsm_arb_state_next : arb_state_t;
    signal grant_access_cpu   : std_logic;
    signal grant_access_mam   : std_logic;
    signal access_cpu         : std_logic;

  begin
    -- Update fsm_arb_state, access_cpu on the rising edge of wb_in_clk_i.
    p_seq : process (wb_in_clk_i)
    begin

      if rising_edge(wb_in_clk_i) then
        if wb_in_rst_i = '1' then
          fsm_arb_state <= STATE_ARB_IDLE;
          access_cpu    <= '1';
        else
          fsm_arb_state <= fsm_arb_state_next;
          if grant_access_cpu = '1' then
            access_cpu <= '1';
          elsif grant_access_mam = '1' then
            access_cpu <= '0';
          end if;
        end if;
      end if;

    end process p_seq;

    -- Compute grant_access_cpu, grant_access_mam from the current inputs.
    p_comb : process (all)
    begin

      grant_access_cpu   <= '0';
      grant_access_mam   <= '0';
      fsm_arb_state_next <= STATE_ARB_IDLE;

      case fsm_arb_state is

        when STATE_ARB_IDLE =>

          if wb_mam_cyc_o = '1' then
            fsm_arb_state_next <= STATE_ARB_ACCESS_MAM;
          elsif wb_in_cyc_i = '1' then
            fsm_arb_state_next <= STATE_ARB_ACCESS_CPU;
          else
            fsm_arb_state_next <= STATE_ARB_IDLE;
          end if;

        when STATE_ARB_ACCESS_MAM =>

          grant_access_mam <= '1';

          if wb_mam_cyc_o = '1' then
            fsm_arb_state_next <= STATE_ARB_ACCESS_MAM;
          else
            fsm_arb_state_next <= STATE_ARB_IDLE;
          end if;

        when STATE_ARB_ACCESS_CPU =>

          grant_access_cpu <= '1';

          if wb_in_cyc_i = '1' then
            fsm_arb_state_next <= STATE_ARB_ACCESS_CPU;
          elsif wb_mam_cyc_o = '1' then
            fsm_arb_state_next <= STATE_ARB_ACCESS_MAM;
          else
            fsm_arb_state_next <= STATE_ARB_IDLE;
          end if;

      end case;

    end process p_comb;

    wb_out_adr_i <= wb_in_adr_i when access_cpu = '1' else wb_mam_adr_o;
    wb_out_bte_i <= wb_in_bte_i when access_cpu = '1' else wb_mam_bte_o;
    wb_out_cti_i <= wb_in_cti_i when access_cpu = '1' else wb_mam_cti_o;
    wb_out_cyc_i <= wb_in_cyc_i when access_cpu = '1' else wb_mam_cyc_o;
    wb_out_dat_i <= wb_in_dat_i when access_cpu = '1' else wb_mam_dat_o;
    wb_out_sel_i <= wb_in_sel_i when access_cpu = '1' else wb_mam_sel_o;
    wb_out_stb_i <= wb_in_stb_i when access_cpu = '1' else wb_mam_stb_o;
    wb_out_we_i  <= wb_in_we_i when access_cpu = '1' else wb_mam_we_o;

    wb_in_ack_o <= wb_out_ack_o when access_cpu = '1' else '0';
    wb_in_err_o <= wb_out_err_o when access_cpu = '1' else '0';
    wb_in_rty_o <= wb_out_rty_o when access_cpu = '1' else '0';
    wb_in_dat_o <= wb_out_dat_o when access_cpu = '1' else (others => '0');

    wb_mam_ack_i <= wb_out_ack_o when access_cpu = '0' else '0';
    wb_mam_err_i <= wb_out_err_o when access_cpu = '0' else '0';
    wb_mam_rty_i <= wb_out_rty_o when access_cpu = '0' else '0';
    wb_mam_dat_i <= wb_out_dat_o when access_cpu = '0' else (others => '0');
  end generate gen_dbg;

  -- Route processor requests directly to the target.

  gen_bypass : if USE_DEBUG /= 1 generate
    wb_out_adr_i <= wb_in_adr_i;
    wb_out_bte_i <= wb_in_bte_i;
    wb_out_cti_i <= wb_in_cti_i;
    wb_out_cyc_i <= wb_in_cyc_i;
    wb_out_dat_i <= wb_in_dat_i;
    wb_out_sel_i <= wb_in_sel_i;
    wb_out_stb_i <= wb_in_stb_i;
    wb_out_we_i  <= wb_in_we_i;

    wb_in_ack_o <= wb_out_ack_o;
    wb_in_err_o <= wb_out_err_o;
    wb_in_rty_o <= wb_out_rty_o;
    wb_in_dat_o <= wb_out_dat_o;

    wb_mam_ack_i <= '0';
    wb_mam_err_i <= '0';
    wb_mam_rty_i <= '0';
    wb_mam_dat_i <= (others => '0');
  end generate gen_bypass;

end architecture rtl;
