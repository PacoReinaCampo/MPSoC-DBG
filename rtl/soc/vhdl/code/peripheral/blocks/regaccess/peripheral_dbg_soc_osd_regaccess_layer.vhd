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

-- Route debug register requests and responses.

entity peripheral_dbg_soc_osd_regaccess_layer is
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
end entity peripheral_dbg_soc_osd_regaccess_layer;

-- Implement the soc OSD regaccess layer datapath and control.

architecture rtl of peripheral_dbg_soc_osd_regaccess_layer is

  component peripheral_dbg_soc_osd_regaccess_demux is
    port (
      -- Clock and reset connections for the transfer logic.
      clk              : in    std_logic;
      rst              : in    std_logic;
      in_reg           : in    dii_flit_t;
      in_reg_ready     : out   std_logic;
      out_reg          : out   dii_flit_t;
      out_reg_ready    : in    std_logic;
      out_bypass       : out   dii_flit_t;
      out_bypass_ready : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_osd_regaccess is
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
      clk             : in    std_logic;
      rst             : in    std_logic;
      id              : in    std_logic_vector(15 downto 0);
      debug_in        : in    dii_flit_t;
      debug_in_ready  : out   std_logic;
      debug_out       : out   dii_flit_t;
      debug_out_ready : in    std_logic;
      reg_request     : out   std_logic;
      reg_write       : out   std_logic;
      reg_addr        : out   std_logic_vector(15 downto 0);
      reg_size        : out   std_logic_vector(1 downto 0);
      reg_wdata       : out   std_logic_vector(MAX_REG_SIZE - 1 downto 0);
      reg_ack         : in    std_logic;
      reg_err         : in    std_logic;
      reg_rdata       : in    std_logic_vector(MAX_REG_SIZE - 1 downto 0);
      stall           : out   std_logic;
      event_dest      : out   std_logic_vector(15 downto 0)
    );
  end component;

  component peripheral_dbg_soc_ring_router_mux is
    port (
      -- Clock and reset connections for the transfer logic.
      clk            : in    std_logic;
      rst            : in    std_logic;
      in_ring        : in    dii_flit_t;
      in_ring_ready  : out   std_logic;
      in_local       : in    dii_flit_t;
      in_local_ready : out   std_logic;
      out_mux        : out   dii_flit_t;
      out_mux_ready  : in    std_logic
    );
  end component;

  -- Internal signals for reg_in through reg_out_ready.
  signal reg_in        : dii_flit_t;
  signal reg_in_ready  : std_logic;
  signal reg_out       : dii_flit_t;
  signal reg_out_ready : std_logic;

begin

  -- Connect the demux interface.
  u_demux : peripheral_dbg_soc_osd_regaccess_demux
    port map (
      clk              => clk,
      rst              => rst,
      in_reg           => debug_in,
      in_reg_ready     => debug_in_ready,
      out_reg          => reg_in,
      out_reg_ready    => reg_in_ready,
      out_bypass       => module_out,
      out_bypass_ready => module_out_ready
    );

  -- Connect the regaccess interface.
  u_regaccess : peripheral_dbg_soc_osd_regaccess
    generic map (
      MOD_VENDOR             => MOD_VENDOR,
      MOD_TYPE               => MOD_TYPE,
      MOD_VERSION            => MOD_VERSION,
      MAX_REG_SIZE           => MAX_REG_SIZE,
      CAN_STALL              => CAN_STALL,
      MOD_EVENT_DEST_DEFAULT => MOD_EVENT_DEST_DEFAULT
    )
    port map (
      clk             => clk,
      rst             => rst,
      id              => id,
      debug_in        => reg_in,
      debug_in_ready  => reg_in_ready,
      debug_out       => reg_out,
      debug_out_ready => reg_out_ready,
      reg_request     => reg_request,
      reg_write       => reg_write,
      reg_addr        => reg_addr,
      reg_size        => reg_size,
      reg_wdata       => reg_wdata,
      reg_ack         => reg_ack,
      reg_err         => reg_err,
      reg_rdata       => reg_rdata,
      stall           => stall,
      event_dest      => event_dest
    );

  -- Connect the mux interface.
  u_mux : peripheral_dbg_soc_ring_router_mux
    port map (
      clk            => clk,
      rst            => rst,
      in_ring        => module_in,
      in_ring_ready  => module_in_ready,
      in_local       => reg_out,
      in_local_ready => reg_out_ready,
      out_mux        => debug_out,
      out_mux_ready  => debug_out_ready
    );

end architecture rtl;
