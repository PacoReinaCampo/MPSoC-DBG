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

entity peripheral_dbg_soc_mam_adapter_axi4 is
  generic (
    -- Bus dimensions and selection of the debug access path.
    PLEN      : integer := 32;
    XLEN      : integer := 32;
    USE_DEBUG : integer := 1
  );
  port (
    -- AXI4 SLAVE interface: input side (from CPU)
    axi4_in_clk_i     : in    std_logic;
    axi4_in_rst_i     : in    std_logic;
    axi4_in_awid_i    : in    std_logic_vector(3 downto 0);
    axi4_in_awaddr_i  : in    std_logic_vector(PLEN - 1 downto 0);
    axi4_in_awlen_i   : in    std_logic_vector(7 downto 0);
    axi4_in_awsize_i  : in    std_logic_vector(2 downto 0);
    axi4_in_awburst_i : in    std_logic_vector(1 downto 0);
    axi4_in_awlock_i  : in    std_logic;
    axi4_in_awcache_i : in    std_logic_vector(3 downto 0);
    axi4_in_awprot_i  : in    std_logic_vector(2 downto 0);
    axi4_in_awqos_i   : in    std_logic_vector(3 downto 0);
    axi4_in_awvalid_i : in    std_logic;
    axi4_in_awready_o : out   std_logic;
    axi4_in_wdata_i   : in    std_logic_vector(XLEN - 1 downto 0);
    axi4_in_wstrb_i   : in    std_logic_vector(XLEN / 8 - 1 downto 0);
    axi4_in_wlast_i   : in    std_logic;
    axi4_in_wvalid_i  : in    std_logic;
    axi4_in_wready_o  : out   std_logic;
    axi4_in_bid_o     : out   std_logic_vector(3 downto 0);
    axi4_in_bresp_o   : out   std_logic_vector(1 downto 0);
    axi4_in_bvalid_o  : out   std_logic;
    axi4_in_bready_i  : in    std_logic;
    axi4_in_arid_i    : in    std_logic_vector(3 downto 0);
    axi4_in_araddr_i  : in    std_logic_vector(PLEN - 1 downto 0);
    axi4_in_arlen_i   : in    std_logic_vector(7 downto 0);
    axi4_in_arsize_i  : in    std_logic_vector(2 downto 0);
    axi4_in_arburst_i : in    std_logic_vector(1 downto 0);
    axi4_in_arlock_i  : in    std_logic;
    axi4_in_arcache_i : in    std_logic_vector(3 downto 0);
    axi4_in_arprot_i  : in    std_logic_vector(2 downto 0);
    axi4_in_arqos_i   : in    std_logic_vector(3 downto 0);
    axi4_in_arvalid_i : in    std_logic;
    axi4_in_arready_o : out   std_logic;
    axi4_in_rid_o     : out   std_logic_vector(3 downto 0);
    axi4_in_rdata_o   : out   std_logic_vector(XLEN - 1 downto 0);
    axi4_in_rresp_o   : out   std_logic_vector(1 downto 0);
    axi4_in_rlast_o   : out   std_logic;
    axi4_in_rvalid_o  : out   std_logic;
    axi4_in_rready_i  : in    std_logic;

    -- AXI4 MASTER interface: output side (to memory)
    axi4_out_clk_i     : out   std_logic;
    axi4_out_rst_i     : out   std_logic;
    axi4_out_awid_i    : out   std_logic_vector(3 downto 0);
    axi4_out_awaddr_i  : out   std_logic_vector(PLEN - 1 downto 0);
    axi4_out_awlen_i   : out   std_logic_vector(7 downto 0);
    axi4_out_awsize_i  : out   std_logic_vector(2 downto 0);
    axi4_out_awburst_i : out   std_logic_vector(1 downto 0);
    axi4_out_awlock_i  : out   std_logic;
    axi4_out_awcache_i : out   std_logic_vector(3 downto 0);
    axi4_out_awprot_i  : out   std_logic_vector(2 downto 0);
    axi4_out_awqos_i   : out   std_logic_vector(3 downto 0);
    axi4_out_awvalid_i : out   std_logic;
    axi4_out_awready_o : in    std_logic;
    axi4_out_wdata_i   : out   std_logic_vector(XLEN - 1 downto 0);
    axi4_out_wstrb_i   : out   std_logic_vector(XLEN / 8 - 1 downto 0);
    axi4_out_wlast_i   : out   std_logic;
    axi4_out_wvalid_i  : out   std_logic;
    axi4_out_wready_o  : in    std_logic;
    axi4_out_bid_o     : in    std_logic_vector(3 downto 0);
    axi4_out_bresp_o   : in    std_logic_vector(1 downto 0);
    axi4_out_bvalid_o  : in    std_logic;
    axi4_out_bready_i  : out   std_logic;
    axi4_out_arid_i    : out   std_logic_vector(3 downto 0);
    axi4_out_araddr_i  : out   std_logic_vector(PLEN - 1 downto 0);
    axi4_out_arlen_i   : out   std_logic_vector(7 downto 0);
    axi4_out_arsize_i  : out   std_logic_vector(2 downto 0);
    axi4_out_arburst_i : out   std_logic_vector(1 downto 0);
    axi4_out_arlock_i  : out   std_logic;
    axi4_out_arcache_i : out   std_logic_vector(3 downto 0);
    axi4_out_arprot_i  : out   std_logic_vector(2 downto 0);
    axi4_out_arqos_i   : out   std_logic_vector(3 downto 0);
    axi4_out_arvalid_i : out   std_logic;
    axi4_out_arready_o : in    std_logic;
    axi4_out_rid_o     : in    std_logic_vector(3 downto 0);
    axi4_out_rdata_o   : in    std_logic_vector(XLEN - 1 downto 0);
    axi4_out_rresp_o   : in    std_logic_vector(1 downto 0);
    axi4_out_rlast_o   : in    std_logic;
    axi4_out_rvalid_o  : in    std_logic;
    axi4_out_rready_i  : out   std_logic;

    -- MAM AXI4 MASTER interface (incoming)
    axi4_mam_awid_o    : in    std_logic_vector(3 downto 0);
    axi4_mam_awaddr_o  : in    std_logic_vector(PLEN - 1 downto 0);
    axi4_mam_awlen_o   : in    std_logic_vector(7 downto 0);
    axi4_mam_awsize_o  : in    std_logic_vector(2 downto 0);
    axi4_mam_awburst_o : in    std_logic_vector(1 downto 0);
    axi4_mam_awlock_o  : in    std_logic;
    axi4_mam_awcache_o : in    std_logic_vector(3 downto 0);
    axi4_mam_awprot_o  : in    std_logic_vector(2 downto 0);
    axi4_mam_awqos_o   : in    std_logic_vector(3 downto 0);
    axi4_mam_awvalid_o : in    std_logic;
    axi4_mam_awready_i : out   std_logic;
    axi4_mam_wdata_o   : in    std_logic_vector(XLEN - 1 downto 0);
    axi4_mam_wstrb_o   : in    std_logic_vector(XLEN / 8 - 1 downto 0);
    axi4_mam_wlast_o   : in    std_logic;
    axi4_mam_wvalid_o  : in    std_logic;
    axi4_mam_wready_i  : out   std_logic;
    axi4_mam_bid_i     : out   std_logic_vector(3 downto 0);
    axi4_mam_bresp_i   : out   std_logic_vector(1 downto 0);
    axi4_mam_bvalid_i  : out   std_logic;
    axi4_mam_bready_o  : in    std_logic;
    axi4_mam_arid_o    : in    std_logic_vector(3 downto 0);
    axi4_mam_araddr_o  : in    std_logic_vector(PLEN - 1 downto 0);
    axi4_mam_arlen_o   : in    std_logic_vector(7 downto 0);
    axi4_mam_arsize_o  : in    std_logic_vector(2 downto 0);
    axi4_mam_arburst_o : in    std_logic_vector(1 downto 0);
    axi4_mam_arlock_o  : in    std_logic;
    axi4_mam_arcache_o : in    std_logic_vector(3 downto 0);
    axi4_mam_arprot_o  : in    std_logic_vector(2 downto 0);
    axi4_mam_arqos_o   : in    std_logic_vector(3 downto 0);
    axi4_mam_arvalid_o : in    std_logic;
    axi4_mam_arready_i : out   std_logic;
    axi4_mam_rid_i     : out   std_logic_vector(3 downto 0);
    axi4_mam_rdata_i   : out   std_logic_vector(XLEN - 1 downto 0);
    axi4_mam_rresp_i   : out   std_logic_vector(1 downto 0);
    axi4_mam_rlast_i   : out   std_logic;
    axi4_mam_rvalid_i  : out   std_logic;
    axi4_mam_rready_o  : in    std_logic
  );
end entity peripheral_dbg_soc_mam_adapter_axi4;

-- Implement the soc mam adapter AXI4 datapath and control.

architecture rtl of peripheral_dbg_soc_mam_adapter_axi4 is

begin

  axi4_out_clk_i <= axi4_in_clk_i;
  axi4_out_rst_i <= axi4_in_rst_i;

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
    mam_active <= axi4_mam_awvalid_o or axi4_mam_wvalid_o or axi4_mam_bready_o or axi4_mam_arvalid_o or axi4_mam_rready_o;
    cpu_active <= axi4_in_awvalid_i  or axi4_in_wvalid_i  or axi4_in_bready_i  or axi4_in_arvalid_i  or axi4_in_rready_i;
    access_cpu <= '1' when (arb_state = STATE_CPU) or ((arb_state = STATE_IDLE) and (mam_active = '0')) else '0';

    -- Update arb_state on the rising edge of axi4_in_clk_i.
    p_seq : process (axi4_in_clk_i)
    begin

      if rising_edge(axi4_in_clk_i) then
        if axi4_in_rst_i = '1' then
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

    axi4_out_awid_i    <= axi4_in_awid_i when access_cpu = '1' else axi4_mam_awid_o;
    axi4_out_awaddr_i  <= axi4_in_awaddr_i when access_cpu = '1' else axi4_mam_awaddr_o;
    axi4_out_awlen_i   <= axi4_in_awlen_i when access_cpu = '1' else axi4_mam_awlen_o;
    axi4_out_awsize_i  <= axi4_in_awsize_i when access_cpu = '1' else axi4_mam_awsize_o;
    axi4_out_awburst_i <= axi4_in_awburst_i when access_cpu = '1' else axi4_mam_awburst_o;
    axi4_out_awlock_i  <= axi4_in_awlock_i when access_cpu = '1' else axi4_mam_awlock_o;
    axi4_out_awcache_i <= axi4_in_awcache_i when access_cpu = '1' else axi4_mam_awcache_o;
    axi4_out_awprot_i  <= axi4_in_awprot_i when access_cpu = '1' else axi4_mam_awprot_o;
    axi4_out_awqos_i   <= axi4_in_awqos_i when access_cpu = '1' else axi4_mam_awqos_o;
    axi4_out_awvalid_i <= axi4_in_awvalid_i when access_cpu = '1' else axi4_mam_awvalid_o;
    axi4_out_wdata_i   <= axi4_in_wdata_i when access_cpu = '1' else axi4_mam_wdata_o;
    axi4_out_wstrb_i   <= axi4_in_wstrb_i when access_cpu = '1' else axi4_mam_wstrb_o;
    axi4_out_wlast_i   <= axi4_in_wlast_i when access_cpu = '1' else axi4_mam_wlast_o;
    axi4_out_wvalid_i  <= axi4_in_wvalid_i when access_cpu = '1' else axi4_mam_wvalid_o;
    axi4_out_bready_i  <= axi4_in_bready_i when access_cpu = '1' else axi4_mam_bready_o;
    axi4_out_arid_i    <= axi4_in_arid_i when access_cpu = '1' else axi4_mam_arid_o;
    axi4_out_araddr_i  <= axi4_in_araddr_i when access_cpu = '1' else axi4_mam_araddr_o;
    axi4_out_arlen_i   <= axi4_in_arlen_i when access_cpu = '1' else axi4_mam_arlen_o;
    axi4_out_arsize_i  <= axi4_in_arsize_i when access_cpu = '1' else axi4_mam_arsize_o;
    axi4_out_arburst_i <= axi4_in_arburst_i when access_cpu = '1' else axi4_mam_arburst_o;
    axi4_out_arlock_i  <= axi4_in_arlock_i when access_cpu = '1' else axi4_mam_arlock_o;
    axi4_out_arcache_i <= axi4_in_arcache_i when access_cpu = '1' else axi4_mam_arcache_o;
    axi4_out_arprot_i  <= axi4_in_arprot_i when access_cpu = '1' else axi4_mam_arprot_o;
    axi4_out_arqos_i   <= axi4_in_arqos_i when access_cpu = '1' else axi4_mam_arqos_o;
    axi4_out_arvalid_i <= axi4_in_arvalid_i when access_cpu = '1' else axi4_mam_arvalid_o;
    axi4_out_rready_i  <= axi4_in_rready_i when access_cpu = '1' else axi4_mam_rready_o;

    axi4_in_awready_o <= axi4_out_awready_o when access_cpu = '1' else '0';
    axi4_in_wready_o  <= axi4_out_wready_o when access_cpu = '1' else '0';
    axi4_in_bid_o     <= axi4_out_bid_o when access_cpu = '1' else "0000";
    axi4_in_bresp_o   <= axi4_out_bresp_o when access_cpu = '1' else "00";
    axi4_in_bvalid_o  <= axi4_out_bvalid_o when access_cpu = '1' else '0';
    axi4_in_arready_o <= axi4_out_arready_o when access_cpu = '1' else '0';
    axi4_in_rid_o     <= axi4_out_rid_o when access_cpu = '1' else "0000";
    axi4_in_rdata_o   <= axi4_out_rdata_o when access_cpu = '1' else (others => '0');
    axi4_in_rresp_o   <= axi4_out_rresp_o when access_cpu = '1' else "00";
    axi4_in_rlast_o   <= axi4_out_rlast_o when access_cpu = '1' else '0';
    axi4_in_rvalid_o  <= axi4_out_rvalid_o when access_cpu = '1' else '0';

    axi4_mam_awready_i <= axi4_out_awready_o when access_cpu = '0' else '0';
    axi4_mam_wready_i  <= axi4_out_wready_o when access_cpu = '0' else '0';
    axi4_mam_bid_i     <= axi4_out_bid_o when access_cpu = '0' else "0000";
    axi4_mam_bresp_i   <= axi4_out_bresp_o when access_cpu = '0' else "00";
    axi4_mam_bvalid_i  <= axi4_out_bvalid_o when access_cpu = '0' else '0';
    axi4_mam_arready_i <= axi4_out_arready_o when access_cpu = '0' else '0';
    axi4_mam_rid_i     <= axi4_out_rid_o when access_cpu = '0' else "0000";
    axi4_mam_rdata_i   <= axi4_out_rdata_o when access_cpu = '0' else (others => '0');
    axi4_mam_rresp_i   <= axi4_out_rresp_o when access_cpu = '0' else "00";
    axi4_mam_rlast_i   <= axi4_out_rlast_o when access_cpu = '0' else '0';
    axi4_mam_rvalid_i  <= axi4_out_rvalid_o when access_cpu = '0' else '0';
  end generate gen_dbg;

  -- Route processor requests directly to the target.

  gen_bypass : if USE_DEBUG /= 1 generate
    axi4_out_awid_i    <= axi4_in_awid_i;
    axi4_out_awaddr_i  <= axi4_in_awaddr_i;
    axi4_out_awlen_i   <= axi4_in_awlen_i;
    axi4_out_awsize_i  <= axi4_in_awsize_i;
    axi4_out_awburst_i <= axi4_in_awburst_i;
    axi4_out_awlock_i  <= axi4_in_awlock_i;
    axi4_out_awcache_i <= axi4_in_awcache_i;
    axi4_out_awprot_i  <= axi4_in_awprot_i;
    axi4_out_awqos_i   <= axi4_in_awqos_i;
    axi4_out_awvalid_i <= axi4_in_awvalid_i;
    axi4_out_wdata_i   <= axi4_in_wdata_i;
    axi4_out_wstrb_i   <= axi4_in_wstrb_i;
    axi4_out_wlast_i   <= axi4_in_wlast_i;
    axi4_out_wvalid_i  <= axi4_in_wvalid_i;
    axi4_out_bready_i  <= axi4_in_bready_i;
    axi4_out_arid_i    <= axi4_in_arid_i;
    axi4_out_araddr_i  <= axi4_in_araddr_i;
    axi4_out_arlen_i   <= axi4_in_arlen_i;
    axi4_out_arsize_i  <= axi4_in_arsize_i;
    axi4_out_arburst_i <= axi4_in_arburst_i;
    axi4_out_arlock_i  <= axi4_in_arlock_i;
    axi4_out_arcache_i <= axi4_in_arcache_i;
    axi4_out_arprot_i  <= axi4_in_arprot_i;
    axi4_out_arqos_i   <= axi4_in_arqos_i;
    axi4_out_arvalid_i <= axi4_in_arvalid_i;
    axi4_out_rready_i  <= axi4_in_rready_i;

    axi4_in_awready_o <= axi4_out_awready_o;
    axi4_in_wready_o  <= axi4_out_wready_o;
    axi4_in_bid_o     <= axi4_out_bid_o;
    axi4_in_bresp_o   <= axi4_out_bresp_o;
    axi4_in_bvalid_o  <= axi4_out_bvalid_o;
    axi4_in_arready_o <= axi4_out_arready_o;
    axi4_in_rid_o     <= axi4_out_rid_o;
    axi4_in_rdata_o   <= axi4_out_rdata_o;
    axi4_in_rresp_o   <= axi4_out_rresp_o;
    axi4_in_rlast_o   <= axi4_out_rlast_o;
    axi4_in_rvalid_o  <= axi4_out_rvalid_o;

    axi4_mam_awready_i <= '0';
    axi4_mam_wready_i  <= '0';
    axi4_mam_bid_i     <= "0000";
    axi4_mam_bresp_i   <= "00";
    axi4_mam_bvalid_i  <= '0';
    axi4_mam_arready_i <= '0';
    axi4_mam_rid_i     <= "0000";
    axi4_mam_rdata_i   <= (others => '0');
    axi4_mam_rresp_i   <= "00";
    axi4_mam_rlast_i   <= '0';
    axi4_mam_rvalid_i  <= '0';
  end generate gen_bypass;

end architecture rtl;
