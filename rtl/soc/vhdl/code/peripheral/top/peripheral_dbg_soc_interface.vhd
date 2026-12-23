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
--   Stefan Wallentowitz <stefan@wallentowitz.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Interconnect host and debug modules.

entity peripheral_dbg_soc_interface is
  generic (
    -- Vendor and system identification fields for discovery.
    SYSTEM_VENDOR_ID         : integer := 0;
    SYSTEM_DEVICE_ID         : integer := 0;
    NUM_MODULES              : integer := 0;
    MAX_PKT_LEN              : integer := 12;
    SUBNET_BITS              : integer := 6;
    LOCAL_SUBNET             : integer := 0;
    DEBUG_ROUTER_BUFFER_SIZE : integer := 4
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk            : in    std_logic;
    rst            : in    std_logic;
    glip_in_data   : in    std_logic_vector(15 downto 0);
    glip_in_valid  : in    std_logic;
    glip_in_ready  : out   std_logic;
    glip_out_data  : out   std_logic_vector(15 downto 0);
    glip_out_valid : out   std_logic;
    glip_out_ready : in    std_logic;
    ring_out       : out   dii_flit_vector_t(1 downto 0);
    ring_in        : in    dii_flit_vector_t(1 downto 0);
    ring_out_ready : in    std_logic_vector(1 downto 0);
    ring_in_ready  : out   std_logic_vector(1 downto 0);
    sys_rst        : out   std_logic;
    cpu_rst        : out   std_logic
  );
end entity peripheral_dbg_soc_interface;

-- Implement the soc interface datapath and control.

architecture rtl of peripheral_dbg_soc_interface is

  component peripheral_dbg_soc_ring_router_gateway is
    generic (
      -- Buffer capacity in debug flits.
      BUFFER_SIZE  : integer := 4;
      SUBNET_BITS  : integer := 6;
      LOCAL_SUBNET : integer := 0
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk             : in    std_logic;
      rst             : in    std_logic;
      id              : in    std_logic_vector(15 downto 0);
      ring_in0        : in    dii_flit_t;
      ring_in0_ready  : out   std_logic;
      ring_in1        : in    dii_flit_t;
      ring_in1_ready  : out   std_logic;
      ring_out0       : out   dii_flit_t;
      ring_out0_ready : in    std_logic;
      ring_out1       : out   dii_flit_t;
      ring_out1_ready : in    std_logic;
      local_in        : in    dii_flit_t;
      local_in_ready  : out   std_logic;
      local_out       : out   dii_flit_t;
      local_out_ready : in    std_logic;
      ext_in          : in    dii_flit_t;
      ext_in_ready    : out   std_logic;
      ext_out         : out   dii_flit_t;
      ext_out_ready   : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_osd_him is
    generic (
      -- Maximum packet length in debug flits.
      MAX_PKT_LEN : integer := 12
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk            : in    std_logic;
      rst            : in    std_logic;
      glip_in_data   : in    std_logic_vector(15 downto 0);
      glip_in_valid  : in    std_logic;
      glip_in_ready  : out   std_logic;
      glip_out_data  : out   std_logic_vector(15 downto 0);
      glip_out_valid : out   std_logic;
      glip_out_ready : in    std_logic;
      dii_out        : out   dii_flit_t;
      dii_out_ready  : in    std_logic;
      dii_in         : in    dii_flit_t;
      dii_in_ready   : out   std_logic
    );
  end component;

  component peripheral_dbg_soc_osd_scm is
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
  end component;

  -- Debug interconnect flits and backpressure.
  signal him_debug_in        : dii_flit_t;
  signal him_debug_out       : dii_flit_t;
  signal him_debug_in_ready  : std_logic;
  signal him_debug_out_ready : std_logic;

  -- Debug interconnect flits and backpressure.
  signal scm_debug_in        : dii_flit_t;
  signal scm_debug_out       : dii_flit_t;
  signal scm_debug_in_ready  : std_logic;
  signal scm_debug_out_ready : std_logic;

begin

  -- Connect the gateway interface.
  u_gateway : peripheral_dbg_soc_ring_router_gateway
    generic map (
      BUFFER_SIZE  => DEBUG_ROUTER_BUFFER_SIZE,
      SUBNET_BITS  => SUBNET_BITS,
      LOCAL_SUBNET => LOCAL_SUBNET
    )
    port map (
      clk             => clk,
      rst             => rst,
      id              => X"0000",
      ring_in0        => ring_in(0),
      ring_in1        => ring_in(1),
      ring_in0_ready  => ring_in_ready(0),
      ring_in1_ready  => ring_in_ready(1),
      ring_out0       => ring_out(0),
      ring_out1       => ring_out(1),
      ring_out0_ready => ring_out_ready(0),
      ring_out1_ready => ring_out_ready(1),
      local_in        => scm_debug_out,
      local_out       => scm_debug_in,
      local_in_ready  => scm_debug_out_ready,
      local_out_ready => scm_debug_in_ready,
      ext_in          => him_debug_out,
      ext_out         => him_debug_in,
      ext_in_ready    => him_debug_out_ready,
      ext_out_ready   => him_debug_in_ready
    );

  -- Connect the him interface.
  u_him : peripheral_dbg_soc_osd_him
    generic map (MAX_PKT_LEN => MAX_PKT_LEN)
    port map (
      clk            => clk,
      rst            => rst,
      glip_in_data   => glip_in_data,
      glip_in_valid  => glip_in_valid,
      glip_in_ready  => glip_in_ready,
      glip_out_data  => glip_out_data,
      glip_out_valid => glip_out_valid,
      glip_out_ready => glip_out_ready,
      dii_out        => him_debug_out,
      dii_out_ready  => him_debug_out_ready,
      dii_in         => him_debug_in,
      dii_in_ready   => him_debug_in_ready
    );

  -- Connect the scm interface.
  u_scm : peripheral_dbg_soc_osd_scm
    generic map (
      SYSTEM_VENDOR_ID => SYSTEM_VENDOR_ID,
      SYSTEM_DEVICE_ID => SYSTEM_DEVICE_ID,
      NUM_MOD          => NUM_MODULES,
      MAX_PKT_LEN      => MAX_PKT_LEN
    )
    port map (
      clk             => clk,
      rst             => rst,
      id              => X"0000",
      debug_in        => scm_debug_in,
      debug_in_ready  => scm_debug_in_ready,
      debug_out       => scm_debug_out,
      debug_out_ready => scm_debug_out_ready,
      sys_rst         => sys_rst,
      cpu_rst         => cpu_rst
    );

end architecture rtl;
