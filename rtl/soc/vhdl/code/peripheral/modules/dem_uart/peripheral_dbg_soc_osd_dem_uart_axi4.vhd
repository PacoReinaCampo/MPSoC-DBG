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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Exchange debug packets with the UART.

entity peripheral_dbg_soc_osd_dem_uart_axi4 is
  generic (
    -- Number of data bits per bus word.
    DW  : integer := 32;
    AW  : integer := 16;
    IDW : integer := 4
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk             : in    std_logic;
    rst             : in    std_logic;
    debug_in        : in    dii_flit_t;
    debug_out       : out   dii_flit_t;
    debug_in_ready  : out   std_logic;
    debug_out_ready : in    std_logic;
    id              : in    std_logic_vector(15 downto 0);
    irq             : out   std_logic;
    axi4_awid_i     : in    std_logic_vector(IDW - 1 downto 0);
    axi4_awaddr_i   : in    std_logic_vector(AW - 1 downto 0);
    axi4_awlen_i    : in    std_logic_vector(7 downto 0);
    axi4_awsize_i   : in    std_logic_vector(2 downto 0);
    axi4_awburst_i  : in    std_logic_vector(1 downto 0);
    axi4_awlock_i   : in    std_logic;
    axi4_awcache_i  : in    std_logic_vector(3 downto 0);
    axi4_awprot_i   : in    std_logic_vector(2 downto 0);
    axi4_awqos_i    : in    std_logic_vector(3 downto 0);
    axi4_awvalid_i  : in    std_logic;
    axi4_awready_o  : out   std_logic;
    axi4_wdata_i    : in    std_logic_vector(DW - 1 downto 0);
    axi4_wstrb_i    : in    std_logic_vector(DW / 8 - 1 downto 0);
    axi4_wlast_i    : in    std_logic;
    axi4_wvalid_i   : in    std_logic;
    axi4_wready_o   : out   std_logic;
    axi4_bid_o      : out   std_logic_vector(IDW - 1 downto 0);
    axi4_bresp_o    : out   std_logic_vector(1 downto 0);
    axi4_bvalid_o   : out   std_logic;
    axi4_bready_i   : in    std_logic;
    axi4_arid_i     : in    std_logic_vector(IDW - 1 downto 0);
    axi4_araddr_i   : in    std_logic_vector(AW - 1 downto 0);
    axi4_arlen_i    : in    std_logic_vector(7 downto 0);
    axi4_arsize_i   : in    std_logic_vector(2 downto 0);
    axi4_arburst_i  : in    std_logic_vector(1 downto 0);
    axi4_arlock_i   : in    std_logic;
    axi4_arcache_i  : in    std_logic_vector(3 downto 0);
    axi4_arprot_i   : in    std_logic_vector(2 downto 0);
    axi4_arqos_i    : in    std_logic_vector(3 downto 0);
    axi4_arvalid_i  : in    std_logic;
    axi4_arready_o  : out   std_logic;
    axi4_rid_o      : out   std_logic_vector(IDW - 1 downto 0);
    axi4_rdata_o    : out   std_logic_vector(DW - 1 downto 0);
    axi4_rresp_o    : out   std_logic_vector(1 downto 0);
    axi4_rlast_o    : out   std_logic;
    axi4_rvalid_o   : out   std_logic;
    axi4_rready_i   : in    std_logic
  );
end entity peripheral_dbg_soc_osd_dem_uart_axi4;

-- Implement the soc OSD dem UART AXI4 datapath and control.

architecture rtl of peripheral_dbg_soc_osd_dem_uart_axi4 is

  component peripheral_dbg_soc_osd_dem_uart is
    port (
      -- Clock and reset connections for the transfer logic.
      clk             : in    std_logic;
      rst             : in    std_logic;
      debug_in        : in    dii_flit_t;
      debug_out       : out   dii_flit_t;
      debug_in_ready  : out   std_logic;
      debug_out_ready : in    std_logic;
      id              : in    std_logic_vector(15 downto 0);
      drop            : out   std_logic;
      out_char        : in    std_logic_vector(7 downto 0);
      out_valid       : in    std_logic;
      out_ready       : out   std_logic;
      in_char         : out   std_logic_vector(7 downto 0);
      in_valid        : out   std_logic;
      in_ready        : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_osd_dem_uart_16550 is
    port (
      -- Clock and reset connections for the transfer logic.
      clk       : in    std_logic;
      rst       : in    std_logic;
      bus_req   : in    std_logic;
      bus_addr  : in    std_logic_vector(2 downto 0);
      bus_write : in    std_logic;
      bus_wdata : in    std_logic_vector(7 downto 0);
      bus_ack   : out   std_logic;
      bus_rdata : out   std_logic_vector(7 downto 0);
      drop      : in    std_logic;
      out_valid : out   std_logic;
      out_char  : out   std_logic_vector(7 downto 0);
      out_ready : in    std_logic;
      in_valid  : in    std_logic;
      in_char   : in    std_logic_vector(7 downto 0);
      in_ready  : out   std_logic;
      irq       : out   std_logic
    );
  end component;

  -- Data representation for AXI state.

  type axi_state_t is (STATE_AXI_IDLE, STATE_AXI_WDATA, STATE_AXI_WEXEC, STATE_AXI_BRESP, STATE_AXI_REXEC, STATE_AXI_RRESP);

  -- Flow control and payload for the transfer handshake.
  signal bus_req   : std_logic;
  signal bus_addr  : std_logic_vector(2 downto 0);
  signal bus_write : std_logic;
  signal bus_wdata : std_logic_vector(7 downto 0);
  signal bus_ack   : std_logic;
  signal bus_rdata : std_logic_vector(7 downto 0);
  signal drop      : std_logic;
  signal out_valid : std_logic;
  signal out_char  : std_logic_vector(7 downto 0);
  signal out_ready : std_logic;
  signal in_valid  : std_logic;
  signal in_char   : std_logic_vector(7 downto 0);
  signal in_ready  : std_logic;

  -- Latch the request address and associated transfer fields.
  signal state     : axi_state_t;
  signal id_reg    : std_logic_vector(IDW - 1 downto 0);
  signal addr_reg  : std_logic_vector(2 downto 0);
  signal wdata_reg : std_logic_vector(7 downto 0);
  signal rdata_reg : std_logic_vector(7 downto 0);

begin

  -- Connect the UART emul interface.
  u_uart_emul : peripheral_dbg_soc_osd_dem_uart
    port map (
      clk             => clk,
      rst             => rst,
      id              => id,
      debug_in        => debug_in,
      debug_in_ready  => debug_in_ready,
      debug_out       => debug_out,
      debug_out_ready => debug_out_ready,
      out_valid       => out_valid,
      out_char        => out_char,
      out_ready       => out_ready,
      in_valid        => in_valid,
      in_char         => in_char,
      in_ready        => in_ready,
      drop            => drop
    );

  -- Connect the 16550 interface.
  u_16550 : peripheral_dbg_soc_osd_dem_uart_16550
    port map (
      clk       => clk,
      rst       => rst,
      out_valid => out_valid,
      out_char  => out_char,
      out_ready => out_ready,
      in_valid  => in_valid,
      in_char   => in_char,
      in_ready  => in_ready,
      bus_req   => bus_req,
      bus_addr  => bus_addr,
      bus_write => bus_write,
      bus_wdata => bus_wdata,
      bus_ack   => bus_ack,
      bus_rdata => bus_rdata,
      drop      => drop,
      irq       => irq
    );

  -- Update state, id_reg on the rising edge of clk.
  p_axi : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state     <= STATE_AXI_IDLE;
        id_reg    <= (others => '0');
        addr_reg  <= (others => '0');
        wdata_reg <= (others => '0');
        rdata_reg <= (others => '0');
      else

        case state is

          when STATE_AXI_IDLE =>

            if (axi4_awvalid_i = '1') then
              id_reg   <= axi4_awid_i;
              addr_reg <= axi4_awaddr_i(2 downto 0);
              if (axi4_wvalid_i = '1') then
                wdata_reg <= axi4_wdata_i(7 downto 0);
                state     <= STATE_AXI_WEXEC;
              else
                state <= STATE_AXI_WDATA;
              end if;
            elsif (axi4_arvalid_i = '1') then
              id_reg   <= axi4_arid_i;
              addr_reg <= axi4_araddr_i(2 downto 0);
              state    <= STATE_AXI_REXEC;
            end if;

          when STATE_AXI_WDATA =>

            if (axi4_wvalid_i = '1') then
              wdata_reg <= axi4_wdata_i(7 downto 0);
              state     <= STATE_AXI_WEXEC;
            end if;

          when STATE_AXI_WEXEC =>

            if (bus_ack = '1') then state <= STATE_AXI_BRESP; end if;

          when STATE_AXI_BRESP =>

            if (axi4_bready_i = '1') then state <= STATE_AXI_IDLE; end if;

          when STATE_AXI_REXEC =>

            if (bus_ack = '1') then
              rdata_reg <= bus_rdata;
              state     <= STATE_AXI_RRESP;
            end if;

          when STATE_AXI_RRESP =>

            if (axi4_rready_i = '1') then state <= STATE_AXI_IDLE; end if;

        end case;

      end if;
    end if;

  end process p_axi;

  bus_req   <= '1' when (state = STATE_AXI_WEXEC or state = STATE_AXI_REXEC) else '0';
  bus_addr  <= addr_reg;
  bus_write <= '1' when (state = STATE_AXI_WEXEC) else '0';
  bus_wdata <= wdata_reg;

  axi4_awready_o <= '1' when (state = STATE_AXI_IDLE) else '0';
  axi4_wready_o  <= '1' when ((state = STATE_AXI_IDLE and axi4_awvalid_i = '1') or state = STATE_AXI_WDATA) else '0';
  axi4_bid_o     <= id_reg;
  axi4_bresp_o   <= "00";
  axi4_bvalid_o  <= '1' when (state = STATE_AXI_BRESP) else '0';
  axi4_arready_o <= '1' when (state = STATE_AXI_IDLE and axi4_awvalid_i = '0') else '0';
  axi4_rid_o     <= id_reg;
  axi4_rresp_o   <= "00";
  axi4_rlast_o   <= '1';
  axi4_rvalid_o  <= '1' when (state = STATE_AXI_RRESP) else '0';

  -- Replicate the UART read byte across all data lanes.

  gen_rep : for i in 0 to (DW / 8) - 1 generate
    axi4_rdata_o((i + 1) * 8 - 1 downto i * 8) <= rdata_reg;
  end generate gen_rep;

end architecture rtl;
