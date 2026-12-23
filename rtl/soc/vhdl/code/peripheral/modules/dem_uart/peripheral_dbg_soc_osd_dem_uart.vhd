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
  use work.peripheral_dbg_soc_pkg.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Exchange debug packets with the UART.

entity peripheral_dbg_soc_osd_dem_uart is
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
end entity peripheral_dbg_soc_osd_dem_uart;

-- Implement the soc OSD dem UART datapath and control.

architecture rtl of peripheral_dbg_soc_osd_dem_uart is

  component peripheral_dbg_soc_osd_regaccess_layer is
    generic (
      -- Module identity and register interface limits reported over the debug network.
      MOD_VENDOR             : std_logic_vector(15 downto 0) := X"0000";
      MOD_TYPE               : std_logic_vector(15 downto 0) := X"0000";
      MOD_VERSION            : std_logic_vector(15 downto 0) := X"0000";
      MAX_REG_SIZE           : integer                       := 16;
      CAN_STALL              : integer                       := 0;
      MOD_EVENT_DEST_DEFAULT : std_logic_vector(15 downto 0) := X"0000"
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk              : in    std_logic;
      rst              : in    std_logic;
      id               : in    std_logic_vector(15 downto 0);
      debug_in         : in    dii_flit_t;
      debug_in_ready   : out   std_logic;
      debug_out        : out   dii_flit_t;
      debug_out_ready  : in    std_logic;
      module_in        : in    dii_flit_t;
      module_in_ready  : out   std_logic;
      module_out       : out   dii_flit_t;
      module_out_ready : in    std_logic;
      reg_request      : out   std_logic;
      reg_write        : out   std_logic;
      reg_addr         : out   std_logic_vector(15 downto 0);
      reg_size         : out   std_logic_vector(1 downto 0);
      reg_wdata        : out   std_logic_vector(MAX_REG_SIZE - 1 downto 0);
      reg_ack          : in    std_logic;
      reg_err          : in    std_logic;
      reg_rdata        : in    std_logic_vector(MAX_REG_SIZE - 1 downto 0);
      stall            : out   std_logic;
      event_dest       : out   std_logic_vector(15 downto 0)
    );
  end component;

  -- Data representation for state.

  type state_t is (STATE_IDLE, STATE_HDR_DEST, STATE_HDR_SRC, STATE_HDR_FLAGS, STATE_XFER);

  -- Current state and decoded transition.
  signal state_tx         : state_t;
  signal state_rx         : state_t;
  signal stall            : std_logic;
  signal c_uart_out       : dii_flit_t;
  signal c_uart_in        : dii_flit_t;
  signal c_uart_out_ready : std_logic;
  signal c_uart_in_ready  : std_logic;
  signal event_dest       : std_logic_vector(15 downto 0);
  signal out_char_buf     : std_logic_vector(7 downto 0);

begin

  drop <= stall;

  -- Connect the regaccess interface.
  u_regaccess : peripheral_dbg_soc_osd_regaccess_layer
    generic map (
      MOD_VENDOR             => X"0001",
      MOD_TYPE               => X"0002",
      MOD_VERSION            => X"0000",
      MAX_REG_SIZE           => 16,
      CAN_STALL              => 1,
      MOD_EVENT_DEST_DEFAULT => X"0000"
    )
    port map (
      clk              => clk,
      rst              => rst,
      id               => id,
      debug_in         => debug_in,
      debug_in_ready   => debug_in_ready,
      debug_out        => debug_out,
      debug_out_ready  => debug_out_ready,
      module_in        => c_uart_out,
      module_in_ready  => c_uart_out_ready,
      module_out       => c_uart_in,
      module_out_ready => c_uart_in_ready,
      reg_request      => open,
      reg_write        => open,
      reg_addr         => open,
      reg_size         => open,
      reg_wdata        => open,
      reg_ack          => '0',
      reg_err          => '0',
      reg_rdata        => X"0000",
      stall            => stall,
      event_dest       => event_dest
    );

  -- Update state_tx, state_rx on the rising edge of clk.
  p_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        state_tx     <= STATE_IDLE;
        state_rx     <= STATE_IDLE;
        out_char_buf <= (others => '0');
      else

        case state_tx is

          when STATE_IDLE =>

            if (out_valid = '1' and stall = '0') then
              state_tx     <= STATE_HDR_DEST;
              out_char_buf <= out_char;
            end if;

          when STATE_HDR_DEST =>

            if (c_uart_out_ready = '1') then state_tx <= STATE_HDR_SRC; end if;

          when STATE_HDR_SRC =>

            if (c_uart_out_ready = '1') then state_tx <= STATE_HDR_FLAGS; end if;

          when STATE_HDR_FLAGS =>

            if (c_uart_out_ready = '1') then state_tx <= STATE_XFER; end if;

          when STATE_XFER =>

            if (c_uart_out_ready = '1') then state_tx <= STATE_IDLE; end if;

        end case;

        case state_rx is

          when STATE_IDLE =>

            if (c_uart_in.valid = '1') then state_rx <= STATE_HDR_SRC; end if;

          when STATE_HDR_SRC =>

            if (c_uart_in.valid = '1') then state_rx <= STATE_HDR_FLAGS; end if;

          when STATE_HDR_FLAGS =>

            if (c_uart_in.valid = '1') then state_rx <= STATE_XFER; end if;

          when STATE_XFER =>

            if (c_uart_in.valid = '1' and in_ready = '1') then state_rx <= STATE_IDLE; end if;

          when others =>

            state_rx <= STATE_IDLE;

        end case;

      end if;
    end if;

  end process p_seq;

  -- Compute c_uart_out, out_ready from the current inputs.
  p_comb : process (state_tx, state_rx, stall, event_dest, id, out_char_buf, c_uart_in, in_ready)
  begin

    c_uart_out      <= DII_FLIT_ZERO;
    out_ready       <= '0';
    c_uart_in_ready <= '0';
    in_valid        <= '0';
    in_char         <= (others => '0');

    case state_tx is

      when STATE_IDLE =>

        out_ready <= not stall;

      when STATE_HDR_DEST =>

        c_uart_out.valid <= '1';
        c_uart_out.data  <= event_dest;

      when STATE_HDR_SRC =>

        c_uart_out.valid <= '1';
        c_uart_out.data  <= id;

      when STATE_HDR_FLAGS =>

        c_uart_out.valid <= '1';
        c_uart_out.data  <= TYPE_EVENT & TYPE_SUB_EVENT_LAST & "0000000000";

      when STATE_XFER =>

        c_uart_out.valid <= '1';
        c_uart_out.last  <= '1';
        c_uart_out.data  <= X"00" & out_char_buf;

    end case;

    case state_rx is

      when STATE_IDLE | STATE_HDR_SRC | STATE_HDR_FLAGS =>

        c_uart_in_ready <= '1';

      when STATE_XFER =>

        c_uart_in_ready <= in_ready;
        in_valid        <= c_uart_in.valid;
        in_char         <= c_uart_in.data(7 downto 0);

      when others =>

        null;

    end case;

  end process p_comb;

end architecture rtl;
