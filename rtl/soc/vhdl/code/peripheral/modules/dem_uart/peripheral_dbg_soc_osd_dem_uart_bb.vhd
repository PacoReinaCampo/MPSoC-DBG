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

entity peripheral_dbg_soc_osd_dem_uart_bb is
  generic (
    -- Number of data bits per bus word.
    DW : integer := 32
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
    bb_addr_i       : in    std_logic_vector(3 downto 0);
    bb_din_i        : in    std_logic_vector(DW - 1 downto 0);
    bb_en_i         : in    std_logic;
    bb_we_i         : in    std_logic_vector(DW / 8 - 1 downto 0);
    bb_dout_o       : out   std_logic_vector(DW - 1 downto 0)
  );
end entity peripheral_dbg_soc_osd_dem_uart_bb;

-- Implement the soc OSD dem UART bb datapath and control.

architecture rtl of peripheral_dbg_soc_osd_dem_uart_bb is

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

  bus_req   <= bb_en_i;
  bus_addr  <= bb_addr_i(2 downto 0);
  bus_write <= '1' when bb_we_i /= (bb_we_i'range => '0') else '0';
  bus_wdata <= bb_din_i(7 downto 0);

  -- Replicate the UART read byte across all data lanes.

  gen_rep : for i in 0 to (DW / 8) - 1 generate
    bb_dout_o((i + 1) * 8 - 1 downto i * 8) <= bus_rdata when (bb_en_i = '1' and bb_we_i = (bb_we_i'range => '0')) else (others => '0');
  end generate gen_rep;

end architecture rtl;
