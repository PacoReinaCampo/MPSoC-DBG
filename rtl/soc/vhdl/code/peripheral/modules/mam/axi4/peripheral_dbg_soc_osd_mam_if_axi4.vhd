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

entity peripheral_dbg_soc_osd_mam_if_axi4 is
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

    -- AXI address, data and response handshakes.
    axi4_awid_o    : out   std_logic_vector(3 downto 0);
    axi4_awaddr_o  : out   std_logic_vector(PLEN - 1 downto 0);
    axi4_awlen_o   : out   std_logic_vector(7 downto 0);
    axi4_awsize_o  : out   std_logic_vector(2 downto 0);
    axi4_awburst_o : out   std_logic_vector(1 downto 0);
    axi4_awlock_o  : out   std_logic;
    axi4_awcache_o : out   std_logic_vector(3 downto 0);
    axi4_awprot_o  : out   std_logic_vector(2 downto 0);
    axi4_awqos_o   : out   std_logic_vector(3 downto 0);
    axi4_awvalid_o : out   std_logic;
    axi4_awready_i : in    std_logic;

    -- Flow control and payload for the transfer handshake.
    axi4_wdata_o  : out   std_logic_vector(XLEN - 1 downto 0);
    axi4_wstrb_o  : out   std_logic_vector(XLEN / 8 - 1 downto 0);
    axi4_wlast_o  : out   std_logic;
    axi4_wvalid_o : out   std_logic;
    axi4_wready_i : in    std_logic;

    -- Flow control and payload for the transfer handshake.
    axi4_bid_i    : in    std_logic_vector(3 downto 0);
    axi4_bresp_i  : in    std_logic_vector(1 downto 0);
    axi4_bvalid_i : in    std_logic;
    axi4_bready_o : out   std_logic;

    -- Flow control and payload for the transfer handshake.
    axi4_arid_o    : out   std_logic_vector(3 downto 0);
    axi4_araddr_o  : out   std_logic_vector(PLEN - 1 downto 0);
    axi4_arlen_o   : out   std_logic_vector(7 downto 0);
    axi4_arsize_o  : out   std_logic_vector(2 downto 0);
    axi4_arburst_o : out   std_logic_vector(1 downto 0);
    axi4_arlock_o  : out   std_logic;
    axi4_arcache_o : out   std_logic_vector(3 downto 0);
    axi4_arprot_o  : out   std_logic_vector(2 downto 0);
    axi4_arqos_o   : out   std_logic_vector(3 downto 0);
    axi4_arvalid_o : out   std_logic;
    axi4_arready_i : in    std_logic;

    -- Flow control and payload for the transfer handshake.
    axi4_rid_i    : in    std_logic_vector(3 downto 0);
    axi4_rdata_i  : in    std_logic_vector(XLEN - 1 downto 0);
    axi4_rresp_i  : in    std_logic_vector(1 downto 0);
    axi4_rlast_i  : in    std_logic;
    axi4_rvalid_i : in    std_logic;
    axi4_rready_o : out   std_logic
  );
end entity peripheral_dbg_soc_osd_mam_if_axi4;

-- Implement the soc OSD mam if AXI4 datapath and control.

architecture rtl of peripheral_dbg_soc_osd_mam_if_axi4 is

  -- Define sw.
  constant SW : integer := XLEN / 8;

  -- Data representation for state.

  type state_t is (
    STATE_IDLE,
    STATE_WWAIT,
    STATE_WREQ,
    STATE_WRESP,
    STATE_RREQ,
    STATE_RRESP,
    STATE_RWAIT
  );

  -- Latch the request address and associated transfer fields.
  signal state     : state_t;
  signal burst_reg : std_logic;
  signal addr_reg  : std_logic_vector(PLEN - 1 downto 0);
  signal wdata_reg : std_logic_vector(XLEN - 1 downto 0);
  signal wstrb_reg : std_logic_vector(SW - 1 downto 0);
  signal rdata_reg : std_logic_vector(XLEN - 1 downto 0);
  signal beats_reg : unsigned(12 downto 0);
  signal aw_done   : std_logic;
  signal w_done    : std_logic;
  signal awvalid_s : std_logic;
  signal wvalid_s  : std_logic;
  signal axsize    : std_logic_vector(2 downto 0);

begin

  axsize <= "011" when XLEN = 64 else
            "010" when XLEN = 32 else
            "001" when XLEN = 16 else
            "000";

  awvalid_s <= '1' when (state = STATE_WREQ) and (aw_done = '0') else '0';
  wvalid_s  <= '1' when (state = STATE_WREQ) and (w_done = '0') else '0';

  -- Update state, burst_reg on the rising edge of clk_i.
  p_seq : process (clk_i)

    -- Working values for aw_ok through w_ok.
    variable aw_ok : boolean;
    variable w_ok  : boolean;

  begin

    if rising_edge(clk_i) then
      if rst_i = '1' then
        state     <= STATE_IDLE;
        burst_reg <= '0';
        addr_reg  <= (others => '0');
        wdata_reg <= (others => '0');
        wstrb_reg <= (others => '1');
        rdata_reg <= (others => '0');
        beats_reg <= (others => '0');
        aw_done   <= '0';
        w_done    <= '0';
      else

        case state is

          when STATE_IDLE =>

            aw_done <= '0';
            w_done  <= '0';
            if req_valid = '1' then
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
                  state <= STATE_WREQ;
                else
                  state <= STATE_WWAIT;
                end if;
              else
                state <= STATE_RREQ;
              end if;
            end if;

          when STATE_WWAIT =>

            aw_done <= '0';
            w_done  <= '0';
            if write_valid = '1' then
              wdata_reg <= write_data;
              if burst_reg = '1' then
                wstrb_reg <= (others => '1');
              else
                wstrb_reg <= write_strb;
              end if;
              state <= STATE_WREQ;
            end if;

          when STATE_WREQ =>

            aw_ok := (aw_done = '1') or ((awvalid_s = '1') and (axi4_awready_i = '1'));
            w_ok  := (w_done = '1')  or ((wvalid_s = '1')  and (axi4_wready_i = '1'));
            if (awvalid_s = '1') and (axi4_awready_i = '1') then
              aw_done <= '1';
            end if;
            if (wvalid_s = '1') and (axi4_wready_i = '1') then
              w_done <= '1';
            end if;
            if aw_ok and w_ok then
              state <= STATE_WRESP;
            end if;

          when STATE_WRESP =>

            if axi4_bvalid_i = '1' then
              aw_done <= '0';
              w_done  <= '0';
              if beats_reg <= 1 then
                state <= STATE_IDLE;
              else
                addr_reg  <= std_logic_vector(unsigned(addr_reg) + SW);
                beats_reg <= beats_reg - 1;
                if write_valid = '1' then
                  wdata_reg <= write_data;
                  wstrb_reg <= (others => '1');
                  state     <= STATE_WREQ;
                else
                  state <= STATE_WWAIT;
                end if;
              end if;
            end if;

          when STATE_RREQ =>

            if axi4_arready_i = '1' then
              state <= STATE_RRESP;
            end if;

          when STATE_RRESP =>

            if axi4_rvalid_i = '1' then
              rdata_reg <= axi4_rdata_i;
              state     <= STATE_RWAIT;
            end if;

          when STATE_RWAIT =>

            if read_ready = '1' then
              if beats_reg <= 1 then
                state <= STATE_IDLE;
              else
                addr_reg  <= std_logic_vector(unsigned(addr_reg) + SW);
                beats_reg <= beats_reg - 1;
                state     <= STATE_RREQ;
              end if;
            end if;

        end case;

      end if;
    end if;

  end process p_seq;

  req_ready   <= '1' when state = STATE_IDLE else '0';
  write_ready <= '1' when ((state = STATE_IDLE) and (req_valid = '1') and (req_we = '1')) or
                   (state = STATE_WWAIT) or
                   ((state = STATE_WRESP) and (axi4_bvalid_i = '1') and (beats_reg > 1)) else '0';
  read_valid  <= '1' when state = STATE_RWAIT else '0';
  read_data   <= rdata_reg;

  axi4_awid_o    <= "0000";
  axi4_awaddr_o  <= addr_reg;
  axi4_awlen_o   <= X"00";
  axi4_awsize_o  <= axsize;
  axi4_awburst_o <= "01";
  axi4_awlock_o  <= '0';
  axi4_awcache_o <= "0000";
  axi4_awprot_o  <= "000";
  axi4_awqos_o   <= "0000";
  axi4_awvalid_o <= awvalid_s;

  axi4_wdata_o  <= wdata_reg;
  axi4_wstrb_o  <= wstrb_reg;
  axi4_wlast_o  <= '1';
  axi4_wvalid_o <= wvalid_s;
  axi4_bready_o <= '1' when state = STATE_WRESP else '0';

  axi4_arid_o    <= "0000";
  axi4_araddr_o  <= addr_reg;
  axi4_arlen_o   <= X"00";
  axi4_arsize_o  <= axsize;
  axi4_arburst_o <= "01";
  axi4_arlock_o  <= '0';
  axi4_arcache_o <= "0000";
  axi4_arprot_o  <= "000";
  axi4_arqos_o   <= "0000";
  axi4_arvalid_o <= '1' when state = STATE_RREQ else '0';
  axi4_rready_o  <= '1' when state = STATE_RRESP else '0';

end architecture rtl;
