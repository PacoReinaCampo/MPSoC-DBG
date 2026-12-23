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

entity peripheral_dbg_soc_mam_adapter_tl is
  generic (
    -- Bus dimensions and selection of the debug access path.
    PLEN      : integer := 32;
    XLEN      : integer := 32;
    USE_DEBUG : integer := 1
  );
  port (
    -- TileLink SLAVE interface: input side (from CPU)
    tl_in_clk_i       : in    std_logic;
    tl_in_rst_i       : in    std_logic;
    tl_in_a_opcode_i  : in    std_logic_vector(2 downto 0);
    tl_in_a_param_i   : in    std_logic_vector(2 downto 0);
    tl_in_a_size_i    : in    std_logic_vector(2 downto 0);
    tl_in_a_source_i  : in    std_logic_vector(3 downto 0);
    tl_in_a_address_i : in    std_logic_vector(PLEN - 1 downto 0);
    tl_in_a_mask_i    : in    std_logic_vector(XLEN / 8 - 1 downto 0);
    tl_in_a_data_i    : in    std_logic_vector(XLEN - 1 downto 0);
    tl_in_a_corrupt_i : in    std_logic;
    tl_in_a_valid_i   : in    std_logic;
    tl_in_a_ready_o   : out   std_logic;
    tl_in_d_opcode_o  : out   std_logic_vector(2 downto 0);
    tl_in_d_param_o   : out   std_logic_vector(1 downto 0);
    tl_in_d_size_o    : out   std_logic_vector(2 downto 0);
    tl_in_d_source_o  : out   std_logic_vector(3 downto 0);
    tl_in_d_sink_o    : out   std_logic;
    tl_in_d_denied_o  : out   std_logic;
    tl_in_d_data_o    : out   std_logic_vector(XLEN - 1 downto 0);
    tl_in_d_corrupt_o : out   std_logic;
    tl_in_d_valid_o   : out   std_logic;
    tl_in_d_ready_i   : in    std_logic;

    -- TileLink MASTER interface: output side (to memory)
    tl_out_clk_i       : out   std_logic;
    tl_out_rst_i       : out   std_logic;
    tl_out_a_opcode_i  : out   std_logic_vector(2 downto 0);
    tl_out_a_param_i   : out   std_logic_vector(2 downto 0);
    tl_out_a_size_i    : out   std_logic_vector(2 downto 0);
    tl_out_a_source_i  : out   std_logic_vector(3 downto 0);
    tl_out_a_address_i : out   std_logic_vector(PLEN - 1 downto 0);
    tl_out_a_mask_i    : out   std_logic_vector(XLEN / 8 - 1 downto 0);
    tl_out_a_data_i    : out   std_logic_vector(XLEN - 1 downto 0);
    tl_out_a_corrupt_i : out   std_logic;
    tl_out_a_valid_i   : out   std_logic;
    tl_out_a_ready_o   : in    std_logic;
    tl_out_d_opcode_o  : in    std_logic_vector(2 downto 0);
    tl_out_d_param_o   : in    std_logic_vector(1 downto 0);
    tl_out_d_size_o    : in    std_logic_vector(2 downto 0);
    tl_out_d_source_o  : in    std_logic_vector(3 downto 0);
    tl_out_d_sink_o    : in    std_logic;
    tl_out_d_denied_o  : in    std_logic;
    tl_out_d_data_o    : in    std_logic_vector(XLEN - 1 downto 0);
    tl_out_d_corrupt_o : in    std_logic;
    tl_out_d_valid_o   : in    std_logic;
    tl_out_d_ready_i   : out   std_logic;

    -- MAM TileLink MASTER interface (incoming)
    tl_mam_a_opcode_o  : in    std_logic_vector(2 downto 0);
    tl_mam_a_param_o   : in    std_logic_vector(2 downto 0);
    tl_mam_a_size_o    : in    std_logic_vector(2 downto 0);
    tl_mam_a_source_o  : in    std_logic_vector(3 downto 0);
    tl_mam_a_address_o : in    std_logic_vector(PLEN - 1 downto 0);
    tl_mam_a_mask_o    : in    std_logic_vector(XLEN / 8 - 1 downto 0);
    tl_mam_a_data_o    : in    std_logic_vector(XLEN - 1 downto 0);
    tl_mam_a_corrupt_o : in    std_logic;
    tl_mam_a_valid_o   : in    std_logic;
    tl_mam_a_ready_i   : out   std_logic;
    tl_mam_d_opcode_i  : out   std_logic_vector(2 downto 0);
    tl_mam_d_param_i   : out   std_logic_vector(1 downto 0);
    tl_mam_d_size_i    : out   std_logic_vector(2 downto 0);
    tl_mam_d_source_i  : out   std_logic_vector(3 downto 0);
    tl_mam_d_sink_i    : out   std_logic;
    tl_mam_d_denied_i  : out   std_logic;
    tl_mam_d_data_i    : out   std_logic_vector(XLEN - 1 downto 0);
    tl_mam_d_corrupt_i : out   std_logic;
    tl_mam_d_valid_i   : out   std_logic;
    tl_mam_d_ready_o   : in    std_logic
  );
end entity peripheral_dbg_soc_mam_adapter_tl;

-- Implement the soc mam adapter TL datapath and control.

architecture rtl of peripheral_dbg_soc_mam_adapter_tl is

begin

  tl_out_clk_i <= tl_in_clk_i;
  tl_out_rst_i <= tl_in_rst_i;

  -- Share the target bus with the memory access module.

  gen_dbg : if USE_DEBUG = 1 generate
    -- Data representation for arb state.

    type arb_state_t is (STATE_IDLE, STATE_MAM, STATE_CPU);

    -- Track ownership of the shared bus.
    signal arb_state  : arb_state_t;
    signal mam_active : std_logic;
    signal cpu_active : std_logic;
    signal access_cpu : std_logic;

  begin
    mam_active <= tl_mam_a_valid_o or tl_mam_d_ready_o;
    cpu_active <= tl_in_a_valid_i  or tl_in_d_ready_i;
    access_cpu <= '1' when (arb_state = STATE_CPU) or ((arb_state = STATE_IDLE) and (mam_active = '0')) else '0';

    -- Update arb_state on the rising edge of tl_in_clk_i.
    p_seq : process (tl_in_clk_i)
    begin

      if rising_edge(tl_in_clk_i) then
        if tl_in_rst_i = '1' then
          arb_state <= STATE_IDLE;
        else

          case arb_state is

            when STATE_IDLE =>

              if mam_active = '1' then
                arb_state <= STATE_MAM;
              elsif cpu_active = '1' then
                arb_state <= STATE_CPU;
              end if;

            when STATE_MAM =>

              if mam_active = '0' then
                if cpu_active = '1' then
                  arb_state <= STATE_CPU;
                else
                  arb_state <= STATE_IDLE;
                end if;
              end if;

            when STATE_CPU =>

              if cpu_active = '0' then
                if mam_active = '1' then
                  arb_state <= STATE_MAM;
                else
                  arb_state <= STATE_IDLE;
                end if;
              end if;

          end case;

        end if;
      end if;

    end process p_seq;

    tl_out_a_opcode_i  <= tl_in_a_opcode_i when access_cpu = '1' else tl_mam_a_opcode_o;
    tl_out_a_param_i   <= tl_in_a_param_i when access_cpu = '1' else tl_mam_a_param_o;
    tl_out_a_size_i    <= tl_in_a_size_i when access_cpu = '1' else tl_mam_a_size_o;
    tl_out_a_source_i  <= tl_in_a_source_i when access_cpu = '1' else tl_mam_a_source_o;
    tl_out_a_address_i <= tl_in_a_address_i when access_cpu = '1' else tl_mam_a_address_o;
    tl_out_a_mask_i    <= tl_in_a_mask_i when access_cpu = '1' else tl_mam_a_mask_o;
    tl_out_a_data_i    <= tl_in_a_data_i when access_cpu = '1' else tl_mam_a_data_o;
    tl_out_a_corrupt_i <= tl_in_a_corrupt_i when access_cpu = '1' else tl_mam_a_corrupt_o;
    tl_out_a_valid_i   <= tl_in_a_valid_i when access_cpu = '1' else tl_mam_a_valid_o;
    tl_out_d_ready_i   <= tl_in_d_ready_i when access_cpu = '1' else tl_mam_d_ready_o;

    tl_in_a_ready_o   <= tl_out_a_ready_o when access_cpu = '1' else '0';
    tl_in_d_opcode_o  <= tl_out_d_opcode_o when access_cpu = '1' else "000";
    tl_in_d_param_o   <= tl_out_d_param_o when access_cpu = '1' else "00";
    tl_in_d_size_o    <= tl_out_d_size_o when access_cpu = '1' else "000";
    tl_in_d_source_o  <= tl_out_d_source_o when access_cpu = '1' else "0000";
    tl_in_d_sink_o    <= tl_out_d_sink_o when access_cpu = '1' else '0';
    tl_in_d_denied_o  <= tl_out_d_denied_o when access_cpu = '1' else '0';
    tl_in_d_data_o    <= tl_out_d_data_o when access_cpu = '1' else (others => '0');
    tl_in_d_corrupt_o <= tl_out_d_corrupt_o when access_cpu = '1' else '0';
    tl_in_d_valid_o   <= tl_out_d_valid_o when access_cpu = '1' else '0';

    tl_mam_a_ready_i   <= tl_out_a_ready_o when access_cpu = '0' else '0';
    tl_mam_d_opcode_i  <= tl_out_d_opcode_o when access_cpu = '0' else "000";
    tl_mam_d_param_i   <= tl_out_d_param_o when access_cpu = '0' else "00";
    tl_mam_d_size_i    <= tl_out_d_size_o when access_cpu = '0' else "000";
    tl_mam_d_source_i  <= tl_out_d_source_o when access_cpu = '0' else "0000";
    tl_mam_d_sink_i    <= tl_out_d_sink_o when access_cpu = '0' else '0';
    tl_mam_d_denied_i  <= tl_out_d_denied_o when access_cpu = '0' else '0';
    tl_mam_d_data_i    <= tl_out_d_data_o when access_cpu = '0' else (others => '0');
    tl_mam_d_corrupt_i <= tl_out_d_corrupt_o when access_cpu = '0' else '0';
    tl_mam_d_valid_i   <= tl_out_d_valid_o when access_cpu = '0' else '0';
  end generate gen_dbg;

  -- Route processor requests directly to the target.

  gen_bypass : if USE_DEBUG /= 1 generate
    tl_out_a_opcode_i  <= tl_in_a_opcode_i;
    tl_out_a_param_i   <= tl_in_a_param_i;
    tl_out_a_size_i    <= tl_in_a_size_i;
    tl_out_a_source_i  <= tl_in_a_source_i;
    tl_out_a_address_i <= tl_in_a_address_i;
    tl_out_a_mask_i    <= tl_in_a_mask_i;
    tl_out_a_data_i    <= tl_in_a_data_i;
    tl_out_a_corrupt_i <= tl_in_a_corrupt_i;
    tl_out_a_valid_i   <= tl_in_a_valid_i;
    tl_out_d_ready_i   <= tl_in_d_ready_i;

    tl_in_a_ready_o   <= tl_out_a_ready_o;
    tl_in_d_opcode_o  <= tl_out_d_opcode_o;
    tl_in_d_param_o   <= tl_out_d_param_o;
    tl_in_d_size_o    <= tl_out_d_size_o;
    tl_in_d_source_o  <= tl_out_d_source_o;
    tl_in_d_sink_o    <= tl_out_d_sink_o;
    tl_in_d_denied_o  <= tl_out_d_denied_o;
    tl_in_d_data_o    <= tl_out_d_data_o;
    tl_in_d_corrupt_o <= tl_out_d_corrupt_o;
    tl_in_d_valid_o   <= tl_out_d_valid_o;

    tl_mam_a_ready_i   <= '0';
    tl_mam_d_opcode_i  <= "000";
    tl_mam_d_param_i   <= "00";
    tl_mam_d_size_i    <= "000";
    tl_mam_d_source_i  <= "0000";
    tl_mam_d_sink_i    <= '0';
    tl_mam_d_denied_i  <= '0';
    tl_mam_d_data_i    <= (others => '0');
    tl_mam_d_corrupt_i <= '0';
    tl_mam_d_valid_i   <= '0';
  end generate gen_bypass;

end architecture rtl;
