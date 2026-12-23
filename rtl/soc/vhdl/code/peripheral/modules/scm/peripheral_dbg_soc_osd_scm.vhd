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
  use ieee.numeric_std.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Provide system control registers to the debug network.

entity peripheral_dbg_soc_osd_scm is
  generic (
    -- Vendor and system identification fields for discovery.
    SYSTEM_VENDOR_ID : integer := 0;
    SYSTEM_DEVICE_ID : integer := 0;
    NUM_MOD          : integer := 0;
    MAX_PKT_LEN      : integer := 12
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk             : in    std_logic;
    rst             : in    std_logic;
    id              : in    std_logic_vector(15 downto 0);
    debug_in        : in    dii_flit_t;
    debug_in_ready  : out   std_logic;
    debug_out       : out   dii_flit_t;
    debug_out_ready : in    std_logic;
    sys_rst         : out   std_logic;
    cpu_rst         : out   std_logic
  );
end entity peripheral_dbg_soc_osd_scm;

-- Implement the soc OSD scm datapath and control.

architecture rtl of peripheral_dbg_soc_osd_scm is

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

  -- Debug register access request and response fields.
  signal reg_request : std_logic;
  signal reg_write   : std_logic;
  signal reg_addr    : std_logic_vector(15 downto 0);
  signal reg_size    : std_logic_vector(1 downto 0);
  signal reg_wdata   : std_logic_vector(15 downto 0);
  signal reg_ack     : std_logic;
  signal reg_err     : std_logic;
  signal reg_rdata   : std_logic_vector(15 downto 0);
  signal rst_vector  : std_logic_vector(1 downto 0);

begin

  sys_rst <= rst_vector(0);
  cpu_rst <= rst_vector(1);

  -- Connect the regaccess interface.
  u_regaccess : peripheral_dbg_soc_osd_regaccess_layer
    generic map (
      MOD_VENDOR             => X"0001",
      MOD_TYPE               => X"0001",
      MOD_VERSION            => X"0000",
      MAX_REG_SIZE           => 16,
      CAN_STALL              => 0,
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
      module_in        => DII_FLIT_ZERO,
      module_in_ready  => open,
      module_out       => open,
      module_out_ready => '1',
      reg_request      => reg_request,
      reg_write        => reg_write,
      reg_addr         => reg_addr,
      reg_size         => reg_size,
      reg_wdata        => reg_wdata,
      reg_ack          => reg_ack,
      reg_err          => reg_err,
      reg_rdata        => reg_rdata,
      stall            => open,
      event_dest       => open
    );

  -- Update rst_vector on the rising edge of clk.
  p_rst_reg : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        rst_vector <= "00";
      elsif (reg_request = '1' and reg_write = '1' and reg_addr = X"0204") then
        rst_vector <= reg_wdata(1 downto 0);
      end if;
    end if;

  end process p_rst_reg;

  -- Compute reg_ack, reg_err from the current inputs.
  p_reg_read : process (reg_request, reg_write, reg_addr, rst_vector)
  begin

    reg_ack   <= '0';
    reg_err   <= '0';
    reg_rdata <= (others => '0');

    if (reg_request = '1') then

      case reg_addr is

        when X"0200" =>

          reg_ack   <= not reg_write;
          reg_err   <= reg_write;
          reg_rdata <= std_logic_vector(to_unsigned(SYSTEM_VENDOR_ID, 16));

        when X"0201" =>

          reg_ack   <= not reg_write;
          reg_err   <= reg_write;
          reg_rdata <= std_logic_vector(to_unsigned(SYSTEM_DEVICE_ID, 16));

        when X"0202" =>

          reg_ack   <= not reg_write;
          reg_err   <= reg_write;
          reg_rdata <= std_logic_vector(to_unsigned(NUM_MOD, 16));

        when X"0203" =>

          reg_ack   <= not reg_write;
          reg_err   <= reg_write;
          reg_rdata <= std_logic_vector(to_unsigned(MAX_PKT_LEN, 16));

        when X"0204" =>

          reg_ack   <= '1';
          reg_rdata <= (15 downto 2 => '0') & rst_vector;

        when others =>

          reg_err <= '1';

      end case;

    end if;

  end process p_reg_read;

end architecture rtl;
