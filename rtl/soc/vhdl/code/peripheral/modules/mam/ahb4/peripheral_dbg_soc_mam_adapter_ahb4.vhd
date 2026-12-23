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

entity peripheral_dbg_soc_mam_adapter_ahb4 is
  generic (
    -- Bus dimensions and selection of the debug access path.
    PLEN      : integer := 32;
    XLEN      : integer := 32;
    USE_DEBUG : integer := 1
  );
  port (
    -- AHB4 SLAVE interface: input side (from CPU)
    ahb4_in_clk_i       : in    std_logic;
    ahb4_in_rst_i       : in    std_logic;
    ahb4_in_hsel_i      : in    std_logic;
    ahb4_in_haddr_i     : in    std_logic_vector(PLEN - 1 downto 0);
    ahb4_in_hwdata_i    : in    std_logic_vector(XLEN - 1 downto 0);
    ahb4_in_hrdata_o    : out   std_logic_vector(XLEN - 1 downto 0);
    ahb4_in_hwrite_i    : in    std_logic;
    ahb4_in_hsize_i     : in    std_logic_vector(2 downto 0);
    ahb4_in_hburst_i    : in    std_logic_vector(2 downto 0);
    ahb4_in_hprot_i     : in    std_logic_vector(3 downto 0);
    ahb4_in_htrans_i    : in    std_logic_vector(1 downto 0);
    ahb4_in_hmastlock_i : in    std_logic;
    ahb4_in_hready_o    : out   std_logic;
    ahb4_in_hresp_o     : out   std_logic;

    -- AHB4 MASTER interface: output side (to memory)
    ahb4_out_clk_i       : out   std_logic;
    ahb4_out_rst_i       : out   std_logic;
    ahb4_out_hsel_i      : out   std_logic;
    ahb4_out_haddr_i     : out   std_logic_vector(PLEN - 1 downto 0);
    ahb4_out_hwdata_i    : out   std_logic_vector(XLEN - 1 downto 0);
    ahb4_out_hrdata_o    : in    std_logic_vector(XLEN - 1 downto 0);
    ahb4_out_hwrite_i    : out   std_logic;
    ahb4_out_hsize_i     : out   std_logic_vector(2 downto 0);
    ahb4_out_hburst_i    : out   std_logic_vector(2 downto 0);
    ahb4_out_hprot_i     : out   std_logic_vector(3 downto 0);
    ahb4_out_htrans_i    : out   std_logic_vector(1 downto 0);
    ahb4_out_hmastlock_i : out   std_logic;
    ahb4_out_hready_o    : in    std_logic;
    ahb4_out_hresp_o     : in    std_logic;

    -- MAM AHB4 MASTER interface (incoming)
    ahb4_mam_hsel_o      : in    std_logic;
    ahb4_mam_haddr_o     : in    std_logic_vector(PLEN - 1 downto 0);
    ahb4_mam_hwdata_o    : in    std_logic_vector(XLEN - 1 downto 0);
    ahb4_mam_hrdata_i    : out   std_logic_vector(XLEN - 1 downto 0);
    ahb4_mam_hwrite_o    : in    std_logic;
    ahb4_mam_hsize_o     : in    std_logic_vector(2 downto 0);
    ahb4_mam_hburst_o    : in    std_logic_vector(2 downto 0);
    ahb4_mam_hprot_o     : in    std_logic_vector(3 downto 0);
    ahb4_mam_htrans_o    : in    std_logic_vector(1 downto 0);
    ahb4_mam_hmastlock_o : in    std_logic;
    ahb4_mam_hready_i    : out   std_logic;
    ahb4_mam_hresp_i     : out   std_logic
  );
end entity peripheral_dbg_soc_mam_adapter_ahb4;

-- Implement the soc mam adapter AHB4 datapath and control.

architecture rtl of peripheral_dbg_soc_mam_adapter_ahb4 is

begin

  ahb4_out_clk_i <= ahb4_in_clk_i;
  ahb4_out_rst_i <= ahb4_in_rst_i;

  -- Share the target bus with the memory access module.

  gen_dbg : if USE_DEBUG = 1 generate
    -- Data representation for arb state.

    type arb_state_t is (STATE_IDLE, STATE_MAM, STATE_CPU);

    -- Track ownership of the shared bus.
    signal arb_state   : arb_state_t;
    signal data_is_cpu : std_logic;
    signal mam_req     : std_logic;
    signal cpu_req     : std_logic;
    signal addr_is_cpu : std_logic;

  begin
    mam_req     <= ahb4_mam_hsel_o and ahb4_mam_htrans_o(1);
    cpu_req     <= ahb4_in_hsel_i  and ahb4_in_htrans_i(1);
    addr_is_cpu <= '1' when (arb_state = STATE_CPU) or ((arb_state = STATE_IDLE) and (mam_req = '0')) else '0';

    -- Update arb_state, data_is_cpu on the rising edge of ahb4_in_clk_i.
    p_seq : process (ahb4_in_clk_i)
    begin

      if rising_edge(ahb4_in_clk_i) then
        if ahb4_in_rst_i = '1' then
          arb_state   <= STATE_IDLE;
          data_is_cpu <= '1';
        elsif ahb4_out_hready_o = '1' then
          data_is_cpu <= addr_is_cpu;

          case arb_state is

            when STATE_IDLE =>

              if mam_req = '1' then
                arb_state <= STATE_MAM;
              elsif cpu_req = '1' then
                arb_state <= STATE_CPU;
              end if;

            when STATE_MAM =>

              if mam_req = '0' then
                if cpu_req = '1' then
                  arb_state <= STATE_CPU;
                else
                  arb_state <= STATE_IDLE;
                end if;
              end if;

            when STATE_CPU =>

              if cpu_req = '0' then
                if mam_req = '1' then
                  arb_state <= STATE_MAM;
                else
                  arb_state <= STATE_IDLE;
                end if;
              end if;

          end case;

        end if;
      end if;

    end process p_seq;

    ahb4_out_hsel_i      <= ahb4_in_hsel_i when addr_is_cpu = '1' else ahb4_mam_hsel_o;
    ahb4_out_haddr_i     <= ahb4_in_haddr_i when addr_is_cpu = '1' else ahb4_mam_haddr_o;
    ahb4_out_hwrite_i    <= ahb4_in_hwrite_i when addr_is_cpu = '1' else ahb4_mam_hwrite_o;
    ahb4_out_hsize_i     <= ahb4_in_hsize_i when addr_is_cpu = '1' else ahb4_mam_hsize_o;
    ahb4_out_hburst_i    <= ahb4_in_hburst_i when addr_is_cpu = '1' else ahb4_mam_hburst_o;
    ahb4_out_hprot_i     <= ahb4_in_hprot_i when addr_is_cpu = '1' else ahb4_mam_hprot_o;
    ahb4_out_htrans_i    <= ahb4_in_htrans_i when addr_is_cpu = '1' else ahb4_mam_htrans_o;
    ahb4_out_hmastlock_i <= ahb4_in_hmastlock_i when addr_is_cpu = '1' else ahb4_mam_hmastlock_o;
    ahb4_out_hwdata_i    <= ahb4_in_hwdata_i when data_is_cpu = '1' else ahb4_mam_hwdata_o;

    ahb4_in_hrdata_o <= ahb4_out_hrdata_o when data_is_cpu = '1' else (others => '0');
    ahb4_in_hready_o <= ahb4_out_hready_o when addr_is_cpu = '1' else '0';
    ahb4_in_hresp_o  <= ahb4_out_hresp_o when data_is_cpu = '1' else '0';

    ahb4_mam_hrdata_i <= ahb4_out_hrdata_o when data_is_cpu = '0' else (others => '0');
    ahb4_mam_hready_i <= ahb4_out_hready_o when addr_is_cpu = '0' else '0';
    ahb4_mam_hresp_i  <= ahb4_out_hresp_o when data_is_cpu = '0' else '0';
  end generate gen_dbg;

  -- Route processor requests directly to the target.

  gen_bypass : if USE_DEBUG /= 1 generate
    ahb4_out_hsel_i      <= ahb4_in_hsel_i;
    ahb4_out_haddr_i     <= ahb4_in_haddr_i;
    ahb4_out_hwdata_i    <= ahb4_in_hwdata_i;
    ahb4_out_hwrite_i    <= ahb4_in_hwrite_i;
    ahb4_out_hsize_i     <= ahb4_in_hsize_i;
    ahb4_out_hburst_i    <= ahb4_in_hburst_i;
    ahb4_out_hprot_i     <= ahb4_in_hprot_i;
    ahb4_out_htrans_i    <= ahb4_in_htrans_i;
    ahb4_out_hmastlock_i <= ahb4_in_hmastlock_i;

    ahb4_in_hrdata_o <= ahb4_out_hrdata_o;
    ahb4_in_hready_o <= ahb4_out_hready_o;
    ahb4_in_hresp_o  <= ahb4_out_hresp_o;

    ahb4_mam_hrdata_i <= (others => '0');
    ahb4_mam_hready_i <= '0';
    ahb4_mam_hresp_i  <= '0';
  end generate gen_bypass;

end architecture rtl;
