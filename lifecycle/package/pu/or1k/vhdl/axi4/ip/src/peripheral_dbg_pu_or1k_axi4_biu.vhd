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
--              AMBA4 AXI4 Bus Interface                        --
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
  use work.peripheral_dbg_pu_or1k_defines_axi4_pkg.all;

-- Transfer debug requests and return responses across clock domains.

entity peripheral_dbg_pu_or1k_axi4_biu is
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

    -- AMBA4 AXI4 Bus Interface master signals
    axi4_aclk_i    : in    std_logic;
    axi4_aresetn_i : in    std_logic;
    axi4_awid_o    : out   std_logic_vector(3 downto 0);
    axi4_awaddr_o  : out   std_logic_vector(31 downto 0);
    axi4_awlen_o   : out   std_logic_vector(7 downto 0);
    axi4_awsize_o  : out   std_logic_vector(2 downto 0);
    axi4_awburst_o : out   std_logic_vector(1 downto 0);
    axi4_awlock_o  : out   std_logic;
    axi4_awcache_o : out   std_logic_vector(3 downto 0);
    axi4_awprot_o  : out   std_logic_vector(2 downto 0);
    axi4_awqos_o   : out   std_logic_vector(3 downto 0);
    axi4_awvalid_o : out   std_logic;
    axi4_awready_i : in    std_logic;
    axi4_wdata_o   : out   std_logic_vector(31 downto 0);
    axi4_wstrb_o   : out   std_logic_vector(3 downto 0);
    axi4_wlast_o   : out   std_logic;
    axi4_wvalid_o  : out   std_logic;
    axi4_wready_i  : in    std_logic;
    axi4_bid_i     : in    std_logic_vector(3 downto 0);
    axi4_bresp_i   : in    std_logic_vector(1 downto 0);
    axi4_bvalid_i  : in    std_logic;
    axi4_bready_o  : out   std_logic;
    axi4_arid_o    : out   std_logic_vector(3 downto 0);
    axi4_araddr_o  : out   std_logic_vector(31 downto 0);
    axi4_arlen_o   : out   std_logic_vector(7 downto 0);
    axi4_arsize_o  : out   std_logic_vector(2 downto 0);
    axi4_arburst_o : out   std_logic_vector(1 downto 0);
    axi4_arlock_o  : out   std_logic;
    axi4_arcache_o : out   std_logic_vector(3 downto 0);
    axi4_arprot_o  : out   std_logic_vector(2 downto 0);
    axi4_arqos_o   : out   std_logic_vector(3 downto 0);
    axi4_arvalid_o : out   std_logic;
    axi4_arready_i : in    std_logic;
    axi4_rid_i     : in    std_logic_vector(3 downto 0);
    axi4_rdata_i   : in    std_logic_vector(31 downto 0);
    axi4_rresp_i   : in    std_logic_vector(1 downto 0);
    axi4_rlast_i   : in    std_logic;
    axi4_rvalid_i  : in    std_logic;
    axi4_rready_o  : out   std_logic
  );
end entity peripheral_dbg_pu_or1k_axi4_biu;

-- Implement the or1k AXI4 BIU datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_axi4_biu is

  -- State encodings for the transfer sequencer.
  constant STATE_IDLE  : std_logic_vector(2 downto 0) := "000";
  constant STATE_WREQ  : std_logic_vector(2 downto 0) := "001";
  constant STATE_WRESP : std_logic_vector(2 downto 0) := "010";
  constant STATE_RREQ  : std_logic_vector(2 downto 0) := "011";
  constant STATE_RRESP : std_logic_vector(2 downto 0) := "100";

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

  -- AXI address, data and response handshakes.
  signal be_dec           : std_logic_vector(3 downto 0);
  signal start_toggle     : std_logic;
  signal swapped_data_i   : std_logic_vector(31 downto 0);
  signal swapped_data_out : std_logic_vector(31 downto 0);
  signal axi_state        : std_logic_vector(2 downto 0);
  signal aw_done          : std_logic;
  signal w_done           : std_logic;
  signal bus_rst          : std_logic;
  signal axsize           : std_logic_vector(2 downto 0);
  signal awvalid_int      : std_logic;
  signal wvalid_int       : std_logic;

begin

  -- Compute be_dec from the current inputs.
  p_be_dec : process (word_size_i, addr_i)
  begin

    if DBG_AXI4_LITTLE_ENDIAN then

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
  p_swap_out : process (sel_reg, axi4_rdata_i)
  begin

    case sel_reg is

      when "1111" => swapped_data_out <= axi4_rdata_i;

      when "0011" => swapped_data_out <= axi4_rdata_i;

      when "1100" => swapped_data_out <= X"0000" & axi4_rdata_i(31 downto 16);

      when "0001" => swapped_data_out <= axi4_rdata_i;

      when "0010" => swapped_data_out <= X"000000" & axi4_rdata_i(15 downto 8);

      when "0100" => swapped_data_out <= X"0000" & axi4_rdata_i(31 downto 16);

      when "1000" => swapped_data_out <= X"000000" & axi4_rdata_i(31 downto 24);

      when others => swapped_data_out <= axi4_rdata_i;

    end case;

  end process p_swap_out;

  bus_rst <= rst_i or (not axi4_aresetn_i);
  axsize  <= "000" when (size_reg = "001") else
             "001" when (size_reg = "010") else
             "010";

  awvalid_int <= '1' when (axi_state = STATE_WREQ and aw_done = '0') else '0';
  wvalid_int  <= '1' when (axi_state = STATE_WREQ and w_done = '0') else '0';

  -- Update str_sync_bff1, str_sync_bff2 on the rising edge of axi4_aclk_i.
  p_axi_sync : process (axi4_aclk_i, bus_rst)
  begin

    if (bus_rst = '1') then
      str_sync_bff1  <= '0';
      str_sync_bff2  <= '0';
      str_sync_bff2q <= '0';
    elsif rising_edge(axi4_aclk_i) then
      str_sync_bff1  <= str_sync;
      str_sync_bff2  <= str_sync_bff1;
      str_sync_bff2q <= str_sync_bff2;
    end if;

  end process p_axi_sync;

  start_toggle <= '1' when (str_sync_bff2 /= str_sync_bff2q) else '0';

  -- Update axi_state, aw_done on the rising edge of axi4_aclk_i.
  p_axi_fsm : process (axi4_aclk_i, bus_rst)
  begin

    if (bus_rst = '1') then
      axi_state    <= STATE_IDLE;
      aw_done      <= '0';
      w_done       <= '0';
      err_reg      <= '0';
      data_out_reg <= (others => '0');
      rdy_sync     <= '0';
    elsif rising_edge(axi4_aclk_i) then

      case axi_state is

        when STATE_IDLE =>

          aw_done <= '0';
          w_done  <= '0';
          if (start_toggle = '1') then
            if (wr_reg = '1') then
              axi_state <= STATE_WREQ;
            else
              axi_state <= STATE_RREQ;
            end if;
          end if;

        when STATE_WREQ =>

          if (awvalid_int = '1' and axi4_awready_i = '1') then
            aw_done <= '1';
          end if;
          if (wvalid_int = '1' and axi4_wready_i = '1') then
            w_done <= '1';
          end if;
          if ((aw_done = '1' or (awvalid_int = '1' and axi4_awready_i = '1')) and
              (w_done = '1' or (wvalid_int = '1' and axi4_wready_i = '1'))) then
            axi_state <= STATE_WRESP;
          end if;

        when STATE_WRESP =>

          if (axi4_bvalid_i = '1') then
            if (axi4_bresp_i /= "00") then
              err_reg <= '1';
            else
              err_reg <= '0';
            end if;
            rdy_sync  <= not rdy_sync;
            axi_state <= STATE_IDLE;
          end if;

        when STATE_RREQ =>

          if (axi4_arready_i = '1') then
            axi_state <= STATE_RRESP;
          end if;

        when STATE_RRESP =>

          if (axi4_rvalid_i = '1') then
            if (axi4_rresp_i /= "00") then
              err_reg <= '1';
            else
              err_reg      <= '0';
              data_out_reg <= swapped_data_out;
            end if;
            rdy_sync  <= not rdy_sync;
            axi_state <= STATE_IDLE;
          end if;

        when others =>

          axi_state <= STATE_IDLE;

      end case;

    end if;

  end process p_axi_fsm;

  axi4_awid_o    <= X"0";
  axi4_awaddr_o  <= addr_reg;
  axi4_awlen_o   <= X"00";
  axi4_awsize_o  <= axsize;
  axi4_awburst_o <= "01";
  axi4_awlock_o  <= '0';
  axi4_awcache_o <= "0000";
  axi4_awprot_o  <= "000";
  axi4_awqos_o   <= X"0";
  axi4_awvalid_o <= awvalid_int;

  axi4_wdata_o  <= data_in_reg;
  axi4_wstrb_o  <= sel_reg;
  axi4_wlast_o  <= '1';
  axi4_wvalid_o <= wvalid_int;

  axi4_bready_o <= '1' when (axi_state = STATE_WRESP) else '0';

  axi4_arid_o    <= X"0";
  axi4_araddr_o  <= addr_reg;
  axi4_arlen_o   <= X"00";
  axi4_arsize_o  <= axsize;
  axi4_arburst_o <= "01";
  axi4_arlock_o  <= '0';
  axi4_arcache_o <= "0000";
  axi4_arprot_o  <= "000";
  axi4_arqos_o   <= X"0";
  axi4_arvalid_o <= '1' when (axi_state = STATE_RREQ) else '0';

  axi4_rready_o <= '1' when (axi_state = STATE_RRESP) else '0';

end architecture rtl;
