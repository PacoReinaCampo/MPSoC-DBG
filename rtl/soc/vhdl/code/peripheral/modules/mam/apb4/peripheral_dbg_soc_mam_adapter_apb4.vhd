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

entity peripheral_dbg_soc_mam_adapter_apb4 is
  generic (
    -- Bus dimensions and selection of the debug access path.
    PLEN      : integer := 32;
    XLEN      : integer := 32;
    USE_DEBUG : integer := 1
  );
  port (
    -- APB4 SLAVE interface: input side (from CPU)
    apb4_in_clk_i     : in    std_logic;
    apb4_in_rst_i     : in    std_logic;
    apb4_in_psel_i    : in    std_logic;
    apb4_in_penable_i : in    std_logic;
    apb4_in_paddr_i   : in    std_logic_vector(PLEN - 1 downto 0);
    apb4_in_pwrite_i  : in    std_logic;
    apb4_in_pwdata_i  : in    std_logic_vector(XLEN - 1 downto 0);
    apb4_in_pstrb_i   : in    std_logic_vector(XLEN / 8 - 1 downto 0);
    apb4_in_pprot_i   : in    std_logic_vector(2 downto 0);
    apb4_in_prdata_o  : out   std_logic_vector(XLEN - 1 downto 0);
    apb4_in_pready_o  : out   std_logic;
    apb4_in_pslverr_o : out   std_logic;

    -- APB4 MASTER interface: output side (to memory)
    apb4_out_clk_i     : out   std_logic;
    apb4_out_rst_i     : out   std_logic;
    apb4_out_psel_i    : out   std_logic;
    apb4_out_penable_i : out   std_logic;
    apb4_out_paddr_i   : out   std_logic_vector(PLEN - 1 downto 0);
    apb4_out_pwrite_i  : out   std_logic;
    apb4_out_pwdata_i  : out   std_logic_vector(XLEN - 1 downto 0);
    apb4_out_pstrb_i   : out   std_logic_vector(XLEN / 8 - 1 downto 0);
    apb4_out_pprot_i   : out   std_logic_vector(2 downto 0);
    apb4_out_prdata_o  : in    std_logic_vector(XLEN - 1 downto 0);
    apb4_out_pready_o  : in    std_logic;
    apb4_out_pslverr_o : in    std_logic;

    -- MAM APB4 MASTER interface (incoming)
    apb4_mam_psel_o    : in    std_logic;
    apb4_mam_penable_o : in    std_logic;
    apb4_mam_paddr_o   : in    std_logic_vector(PLEN - 1 downto 0);
    apb4_mam_pwrite_o  : in    std_logic;
    apb4_mam_pwdata_o  : in    std_logic_vector(XLEN - 1 downto 0);
    apb4_mam_pstrb_o   : in    std_logic_vector(XLEN / 8 - 1 downto 0);
    apb4_mam_pprot_o   : in    std_logic_vector(2 downto 0);
    apb4_mam_prdata_i  : out   std_logic_vector(XLEN - 1 downto 0);
    apb4_mam_pready_i  : out   std_logic;
    apb4_mam_pslverr_i : out   std_logic
  );
end entity peripheral_dbg_soc_mam_adapter_apb4;

-- Implement the soc mam adapter APB4 datapath and control.

architecture rtl of peripheral_dbg_soc_mam_adapter_apb4 is

begin

  apb4_out_clk_i <= apb4_in_clk_i;
  apb4_out_rst_i <= apb4_in_rst_i;

  -- Share the target bus with the memory access module.

  gen_dbg : if USE_DEBUG = 1 generate
    -- Data representation for arb state.

    type arb_state_t is (STATE_IDLE, STATE_MAM, STATE_CPU);

    -- Track ownership of the shared bus.
    signal arb_state  : arb_state_t;
    signal access_cpu : std_logic;

  begin
    access_cpu <= '1' when (arb_state = STATE_CPU) or ((arb_state = STATE_IDLE) and (apb4_mam_psel_o = '0')) else '0';

    -- Update arb_state on the rising edge of apb4_in_clk_i.
    p_seq : process (apb4_in_clk_i)
    begin

      if rising_edge(apb4_in_clk_i) then
        if apb4_in_rst_i = '1' then
          arb_state <= STATE_IDLE;
        else

          case arb_state is

            when STATE_IDLE =>

              if apb4_mam_psel_o = '1' then
                arb_state <= STATE_MAM;
              elsif apb4_in_psel_i = '1' then
                arb_state <= STATE_CPU;
              end if;

            when STATE_MAM =>

              if apb4_mam_psel_o = '0' then
                if apb4_in_psel_i = '1' then
                  arb_state <= STATE_CPU;
                else
                  arb_state <= STATE_IDLE;
                end if;
              end if;

            when STATE_CPU =>

              if apb4_in_psel_i = '0' then
                if apb4_mam_psel_o = '1' then
                  arb_state <= STATE_MAM;
                else
                  arb_state <= STATE_IDLE;
                end if;
              end if;

          end case;

        end if;
      end if;

    end process p_seq;

    apb4_out_psel_i    <= apb4_in_psel_i when access_cpu = '1' else apb4_mam_psel_o;
    apb4_out_penable_i <= apb4_in_penable_i when access_cpu = '1' else apb4_mam_penable_o;
    apb4_out_paddr_i   <= apb4_in_paddr_i when access_cpu = '1' else apb4_mam_paddr_o;
    apb4_out_pwrite_i  <= apb4_in_pwrite_i when access_cpu = '1' else apb4_mam_pwrite_o;
    apb4_out_pwdata_i  <= apb4_in_pwdata_i when access_cpu = '1' else apb4_mam_pwdata_o;
    apb4_out_pstrb_i   <= apb4_in_pstrb_i when access_cpu = '1' else apb4_mam_pstrb_o;
    apb4_out_pprot_i   <= apb4_in_pprot_i when access_cpu = '1' else apb4_mam_pprot_o;

    apb4_in_prdata_o  <= apb4_out_prdata_o when access_cpu = '1' else (others => '0');
    apb4_in_pready_o  <= apb4_out_pready_o when access_cpu = '1' else '0';
    apb4_in_pslverr_o <= apb4_out_pslverr_o when access_cpu = '1' else '0';

    apb4_mam_prdata_i  <= apb4_out_prdata_o when access_cpu = '0' else (others => '0');
    apb4_mam_pready_i  <= apb4_out_pready_o when access_cpu = '0' else '0';
    apb4_mam_pslverr_i <= apb4_out_pslverr_o when access_cpu = '0' else '0';
  end generate gen_dbg;

  -- Route processor requests directly to the target.

  gen_bypass : if USE_DEBUG /= 1 generate
    apb4_out_psel_i    <= apb4_in_psel_i;
    apb4_out_penable_i <= apb4_in_penable_i;
    apb4_out_paddr_i   <= apb4_in_paddr_i;
    apb4_out_pwrite_i  <= apb4_in_pwrite_i;
    apb4_out_pwdata_i  <= apb4_in_pwdata_i;
    apb4_out_pstrb_i   <= apb4_in_pstrb_i;
    apb4_out_pprot_i   <= apb4_in_pprot_i;

    apb4_in_prdata_o  <= apb4_out_prdata_o;
    apb4_in_pready_o  <= apb4_out_pready_o;
    apb4_in_pslverr_o <= apb4_out_pslverr_o;

    apb4_mam_prdata_i  <= (others => '0');
    apb4_mam_pready_i  <= '0';
    apb4_mam_pslverr_i <= '0';
  end generate gen_bypass;

end architecture rtl;
