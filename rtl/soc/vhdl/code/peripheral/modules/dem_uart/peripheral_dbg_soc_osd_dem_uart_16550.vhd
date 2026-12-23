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
--   Thomas Leyk <thomas.leyk@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;

-- Exchange debug packets with the UART.

entity peripheral_dbg_soc_osd_dem_uart_16550 is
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
end entity peripheral_dbg_soc_osd_dem_uart_16550;

-- Implement the soc OSD dem UART 16550 datapath and control.

architecture rtl of peripheral_dbg_soc_osd_dem_uart_16550 is

  -- Define reg rbr thr and related encodings.
  constant REG_RBR_THR : std_logic_vector(2 downto 0) := "000";
  constant REG_IER     : std_logic_vector(2 downto 0) := "001";
  constant REG_IIR_FCR : std_logic_vector(2 downto 0) := "010";
  constant REG_LCR     : std_logic_vector(2 downto 0) := "011";
  constant REG_LSR     : std_logic_vector(2 downto 0) := "101";

  -- Define intr none and related encodings.
  constant INTR_NONE : std_logic_vector(3 downto 0) := "0001";
  constant INTR_LS   : std_logic_vector(3 downto 0) := "0110";
  constant INTR_RBF  : std_logic_vector(3 downto 0) := "0100";
  constant INTR_TBE  : std_logic_vector(3 downto 0) := "0010";

  -- UART line control and divisor selection.
  signal lcr               : std_logic_vector(7 downto 0);
  signal nxt_lcr           : std_logic_vector(7 downto 0);
  signal divisor           : std_logic_vector(15 downto 0);
  signal nxt_divisor       : std_logic_vector(15 downto 0);
  signal erbfi             : std_logic;
  signal etbei             : std_logic;
  signal elsi              : std_logic;
  signal nxt_erbfi         : std_logic;
  signal nxt_etbei         : std_logic;
  signal nxt_elsi          : std_logic;
  signal irq_rbf           : std_logic;
  signal irq_tbe           : std_logic;
  signal irq_ls            : std_logic;
  signal fifo_enable       : std_logic;
  signal fifo_rx_clear     : std_logic;
  signal fifo_tx_clear     : std_logic;
  signal dma_mode          : std_logic;
  signal nxt_fifo_enable   : std_logic;
  signal nxt_fifo_rx_clear : std_logic;
  signal nxt_fifo_tx_clear : std_logic;
  signal nxt_dma_mode      : std_logic;
  signal dlab              : std_logic;

begin

  irq_rbf <= erbfi and in_valid;
  irq_tbe <= etbei and (out_ready or drop);
  irq_ls  <= '0';
  irq     <= irq_rbf or irq_tbe or irq_ls;
  dlab    <= lcr(7);
  bus_ack <= bus_req;

  -- Update erbfi, etbei on the rising edge of clk.
  p_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        erbfi         <= '0';
        etbei         <= '0';
        elsi          <= '0';
        fifo_enable   <= '0';
        fifo_rx_clear <= '0';
        fifo_tx_clear <= '0';
        dma_mode      <= '0';
        lcr           <= (others => '0');
        divisor       <= (others => '0');
      else
        erbfi         <= nxt_erbfi;
        etbei         <= nxt_etbei;
        elsi          <= nxt_elsi;
        fifo_enable   <= nxt_fifo_enable;
        fifo_rx_clear <= nxt_fifo_rx_clear;
        fifo_tx_clear <= nxt_fifo_tx_clear;
        dma_mode      <= nxt_dma_mode;
        lcr           <= nxt_lcr;
        divisor       <= nxt_divisor;
      end if;
    end if;

  end process p_seq;

  -- Compute nxt_erbfi, nxt_etbei from the current inputs.
  p_comb : process (bus_req, bus_addr, bus_write, bus_wdata, dlab, divisor, lcr,
                    erbfi, etbei, elsi, fifo_enable, fifo_rx_clear, fifo_tx_clear, dma_mode,
                    irq_ls, irq_rbf, irq_tbe, in_char, in_valid, out_ready)
  begin

    nxt_erbfi         <= erbfi;
    nxt_etbei         <= etbei;
    nxt_elsi          <= elsi;
    nxt_fifo_enable   <= fifo_enable;
    nxt_fifo_rx_clear <= fifo_rx_clear;
    nxt_fifo_tx_clear <= fifo_tx_clear;
    nxt_dma_mode      <= dma_mode;
    nxt_lcr           <= lcr;
    nxt_divisor       <= divisor;

    out_char  <= (others => '0');
    out_valid <= '0';
    in_ready  <= '0';
    bus_rdata <= (others => '0');

    if (bus_req = '1') then

      case bus_addr is

        when REG_RBR_THR =>

          if (dlab = '1') then
            if (bus_write = '1') then nxt_divisor <= divisor(15 downto 8) & bus_wdata;
            else                      bus_rdata <= divisor(7 downto 0); end if;
          else
            if (bus_write = '1') then
              out_char  <= bus_wdata;
              out_valid <= '1';
            else
              bus_rdata <= in_char;
              in_ready  <= '1';
            end if;
          end if;

        when REG_IER =>

          if (dlab = '1') then
            if (bus_write = '1') then nxt_divisor <= bus_wdata & divisor(7 downto 0);
            else                      bus_rdata <= divisor(15 downto 8); end if;
          else
            if (bus_write = '1') then
              nxt_elsi  <= bus_wdata(2);
              nxt_etbei <= bus_wdata(1);
              nxt_erbfi <= bus_wdata(0);
            else
              bus_rdata <= "00000" & elsi & etbei & erbfi;
            end if;
          end if;

        when REG_IIR_FCR =>

          if (bus_write = '1') then
            nxt_dma_mode      <= bus_wdata(3);
            nxt_fifo_tx_clear <= bus_wdata(2);
            nxt_fifo_rx_clear <= bus_wdata(1);
            nxt_fifo_enable   <= bus_wdata(0);
          else
            bus_rdata(7 downto 6) <= fifo_enable & fifo_enable;
            bus_rdata(5 downto 4) <= "00";
            if (irq_ls = '1') then      bus_rdata(3 downto 0) <= INTR_LS;
            elsif (irq_rbf = '1') then  bus_rdata(3 downto 0) <= INTR_RBF;
            elsif (irq_tbe = '1') then  bus_rdata(3 downto 0) <= INTR_TBE;
            else                        bus_rdata(3 downto 0) <= INTR_NONE; end if;
          end if;

        when REG_LCR =>

          if (bus_write = '1') then nxt_lcr <= bus_wdata;
          else                      bus_rdata <= lcr; end if;

        when REG_LSR =>

          bus_rdata    <= (others => '0');
          bus_rdata(0) <= in_valid;
          bus_rdata(5) <= out_ready;
          bus_rdata(6) <= out_ready;

        when others =>

          null;

      end case;

    end if;

    if (fifo_enable = '1' and fifo_rx_clear = '1') then nxt_fifo_rx_clear <= '0'; end if;

    if (fifo_enable = '1' and fifo_tx_clear = '1') then nxt_fifo_tx_clear <= '0'; end if;

  end process p_comb;

end architecture rtl;
