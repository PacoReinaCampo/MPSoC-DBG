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

entity peripheral_dbg_soc_osd_dem_uart_tl is
  generic (
    -- Number of data bits per bus word.
    DW       : integer := 32;
    AW       : integer := 16;
    SZW      : integer := 3;
    SOURCE_W : integer := 4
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
    tl_a_valid_i    : in    std_logic;
    tl_a_ready_o    : out   std_logic;
    tl_a_opcode_i   : in    std_logic_vector(2 downto 0);
    tl_a_param_i    : in    std_logic_vector(2 downto 0);
    tl_a_size_i     : in    std_logic_vector(SZW - 1 downto 0);
    tl_a_source_i   : in    std_logic_vector(SOURCE_W - 1 downto 0);
    tl_a_address_i  : in    std_logic_vector(AW - 1 downto 0);
    tl_a_mask_i     : in    std_logic_vector(DW / 8 - 1 downto 0);
    tl_a_data_i     : in    std_logic_vector(DW - 1 downto 0);
    tl_a_corrupt_i  : in    std_logic;
    tl_d_valid_o    : out   std_logic;
    tl_d_ready_i    : in    std_logic;
    tl_d_opcode_o   : out   std_logic_vector(2 downto 0);
    tl_d_param_o    : out   std_logic_vector(1 downto 0);
    tl_d_size_o     : out   std_logic_vector(SZW - 1 downto 0);
    tl_d_source_o   : out   std_logic_vector(SOURCE_W - 1 downto 0);
    tl_d_sink_o     : out   std_logic;
    tl_d_denied_o   : out   std_logic;
    tl_d_data_o     : out   std_logic_vector(DW - 1 downto 0);
    tl_d_corrupt_o  : out   std_logic
  );
end entity peripheral_dbg_soc_osd_dem_uart_tl;

-- Implement the soc OSD dem UART TL datapath and control.

architecture rtl of peripheral_dbg_soc_osd_dem_uart_tl is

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

  -- Data representation for TL state.

  type tl_state_t is (STATE_TL_IDLE, STATE_TL_ACCESS, STATE_TL_RESP);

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
  signal state     : tl_state_t;
  signal is_wr     : std_logic;
  signal size_reg  : std_logic_vector(SZW - 1 downto 0);
  signal src_reg   : std_logic_vector(SOURCE_W - 1 downto 0);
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

  -- Update state, is_wr on the rising edge of clk.
  p_tl : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state     <= STATE_TL_IDLE;
        is_wr     <= '0';
        size_reg  <= (others => '0');
        src_reg   <= (others => '0');
        addr_reg  <= (others => '0');
        wdata_reg <= (others => '0');
        rdata_reg <= (others => '0');
      else

        case state is

          when STATE_TL_IDLE =>

            if (tl_a_valid_i = '1') then
              if (tl_a_opcode_i = "000" or tl_a_opcode_i = "001") then is_wr <= '1';
              else                                                     is_wr <= '0'; end if;
              size_reg                                                       <= tl_a_size_i;
              src_reg                                                        <= tl_a_source_i;
              addr_reg                                                       <= tl_a_address_i(2 downto 0);
              wdata_reg                                                      <= tl_a_data_i(7 downto 0);
              state                                                          <= STATE_TL_ACCESS;
            end if;

          when STATE_TL_ACCESS =>

            if (bus_ack = '1') then
              rdata_reg <= bus_rdata;
              state     <= STATE_TL_RESP;
            end if;

          when STATE_TL_RESP =>

            if (tl_d_ready_i = '1') then state <= STATE_TL_IDLE; end if;

        end case;

      end if;
    end if;

  end process p_tl;

  bus_req   <= '1' when (state = STATE_TL_ACCESS) else '0';
  bus_addr  <= addr_reg;
  bus_write <= is_wr;
  bus_wdata <= wdata_reg;

  tl_a_ready_o   <= '1' when (state = STATE_TL_IDLE) else '0';
  tl_d_valid_o   <= '1' when (state = STATE_TL_RESP) else '0';
  tl_d_opcode_o  <= "000" when (is_wr = '1') else "001";
  tl_d_param_o   <= "00";
  tl_d_size_o    <= size_reg;
  tl_d_source_o  <= src_reg;
  tl_d_sink_o    <= '0';
  tl_d_denied_o  <= '0';
  tl_d_corrupt_o <= '0';

  -- Replicate the UART read byte across all data lanes.

  gen_rep : for i in 0 to (DW / 8) - 1 generate
    tl_d_data_o((i + 1) * 8 - 1 downto i * 8) <= rdata_reg;
  end generate gen_rep;

end architecture rtl;
