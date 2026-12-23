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

-- Route debug packets through the ring.

entity peripheral_dbg_soc_ring_router_gateway is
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
end entity peripheral_dbg_soc_ring_router_gateway;

-- Implement the soc ring router gateway datapath and control.

architecture rtl of peripheral_dbg_soc_ring_router_gateway is

  component peripheral_dbg_soc_dii_buffer is
    generic (
      -- Buffer depth in flits and packet buffering mode.
      BUF_SIZE   : integer := 4;
      FULLPACKET : integer := 0
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk            : in    std_logic;
      rst            : in    std_logic;
      packet_size    : out   std_logic_vector(clog2(BUF_SIZE + 1) - 1 downto 0);
      flit_in        : in    dii_flit_t;
      flit_in_ready  : out   std_logic;
      flit_out       : out   dii_flit_t;
      flit_out_ready : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_ring_router_gateway_demux is
    generic (
      -- Width and value of the local subnet identifier.
      SUBNET_BITS  : integer := 6;
      LOCAL_SUBNET : integer := 0
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk             : in    std_logic;
      rst             : in    std_logic;
      id              : in    std_logic_vector(15 downto 0);
      in_ring         : in    dii_flit_t;
      in_ring_ready   : out   std_logic;
      out_local       : out   dii_flit_t;
      out_local_ready : in    std_logic;
      out_ext         : out   dii_flit_t;
      out_ext_ready   : in    std_logic;
      out_ring        : out   dii_flit_t;
      out_ring_ready  : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_ring_router_gateway_mux is
    port (
      -- Clock and reset connections for the transfer logic.
      clk            : in    std_logic;
      rst            : in    std_logic;
      in_ring        : in    dii_flit_t;
      in_ring_ready  : out   std_logic;
      in_local       : in    dii_flit_t;
      in_local_ready : out   std_logic;
      in_ext         : in    dii_flit_t;
      in_ext_ready   : out   std_logic;
      out_mux        : out   dii_flit_t;
      out_mux_ready  : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_ring_router_mux_rr is
    port (
      -- Clock and reset connections for the transfer logic.
      clk           : in    std_logic;
      rst           : in    std_logic;
      in0           : in    dii_flit_t;
      in0_ready     : out   std_logic;
      in1           : in    dii_flit_t;
      in1_ready     : out   std_logic;
      out_mux       : out   dii_flit_t;
      out_mux_ready : in    std_logic
    );
  end component;

  -- Internal signals for buf_in0 through dummy_rdy2.
  signal buf_in0          : dii_flit_t;
  signal buf_in1          : dii_flit_t;
  signal buf_in0_rdy      : std_logic;
  signal buf_in1_rdy      : std_logic;
  signal loc_from0        : dii_flit_t;
  signal loc_from1        : dii_flit_t;
  signal loc_from0_rdy    : std_logic;
  signal loc_from1_rdy    : std_logic;
  signal ext_from0        : dii_flit_t;
  signal ext_from1        : dii_flit_t;
  signal ext_from0_rdy    : std_logic;
  signal ext_from1_rdy    : std_logic;
  signal fwd0             : dii_flit_t;
  signal fwd1             : dii_flit_t;
  signal fwd0_rdy         : std_logic;
  signal fwd1_rdy         : std_logic;
  signal ext_to_local     : dii_flit_t;
  signal ext_to_ring      : dii_flit_t;
  signal ext_to_local_rdy : std_logic;
  signal ext_to_ring_rdy  : std_logic;
  signal loc_to_ext       : dii_flit_t;
  signal loc_to_ring      : dii_flit_t;
  signal loc_to_ext_rdy   : std_logic;
  signal loc_to_ring_rdy  : std_logic;
  signal loc_merged       : dii_flit_t;
  signal ext_merged       : dii_flit_t;
  signal loc_merged_rdy   : std_logic;
  signal ext_merged_rdy   : std_logic;
  signal dummy_rdy1       : std_logic;
  signal dummy_rdy2       : std_logic;

begin

  -- Connect the buf0 interface.
  u_buf0 : peripheral_dbg_soc_dii_buffer
    generic map (BUF_SIZE => BUFFER_SIZE, FULLPACKET => 0)
    port map (clk => clk, rst => rst, packet_size => open, flit_in => ring_in0, flit_in_ready => ring_in0_ready, flit_out => buf_in0, flit_out_ready => buf_in0_rdy);

  -- Connect the buf1 interface.
  u_buf1 : peripheral_dbg_soc_dii_buffer
    generic map (BUF_SIZE => BUFFER_SIZE, FULLPACKET => 0)
    port map (clk => clk, rst => rst, packet_size => open, flit_in => ring_in1, flit_in_ready => ring_in1_ready, flit_out => buf_in1, flit_out_ready => buf_in1_rdy);

  -- Connect the demux0 interface.
  u_demux0 : peripheral_dbg_soc_ring_router_gateway_demux
    generic map (SUBNET_BITS => SUBNET_BITS, LOCAL_SUBNET => LOCAL_SUBNET)
    port map (clk => clk, rst => rst, id => id, in_ring => buf_in0, in_ring_ready => buf_in0_rdy, out_local => loc_from0, out_local_ready => loc_from0_rdy, out_ext => ext_from0, out_ext_ready => ext_from0_rdy, out_ring => fwd0, out_ring_ready => fwd0_rdy);

  -- Connect the demux1 interface.
  u_demux1 : peripheral_dbg_soc_ring_router_gateway_demux
    generic map (SUBNET_BITS => SUBNET_BITS, LOCAL_SUBNET => LOCAL_SUBNET)
    port map (clk => clk, rst => rst, id => id, in_ring => buf_in1, in_ring_ready => buf_in1_rdy, out_local => loc_from1, out_local_ready => loc_from1_rdy, out_ext => ext_from1, out_ext_ready => ext_from1_rdy, out_ring => fwd1, out_ring_ready => fwd1_rdy);

  -- Demux ext_in to local vs ring
  u_ext_demux : peripheral_dbg_soc_ring_router_gateway_demux
    generic map (SUBNET_BITS => SUBNET_BITS, LOCAL_SUBNET => LOCAL_SUBNET)
    port map (clk => clk, rst => rst, id => id, in_ring => ext_in, in_ring_ready => ext_in_ready, out_local => ext_to_local, out_local_ready => ext_to_local_rdy, out_ext => open, out_ext_ready => '1', out_ring => ext_to_ring, out_ring_ready => ext_to_ring_rdy);

  -- Demux local_in to ext vs ring
  u_loc_demux : peripheral_dbg_soc_ring_router_gateway_demux
    generic map (SUBNET_BITS => SUBNET_BITS, LOCAL_SUBNET => LOCAL_SUBNET)
    port map (clk => clk, rst => rst, id => id, in_ring => local_in, in_ring_ready => local_in_ready, out_local => open, out_local_ready => '1', out_ext => loc_to_ext, out_ext_ready => loc_to_ext_rdy, out_ring => loc_to_ring, out_ring_ready => loc_to_ring_rdy);

  -- Connect the loc rr0 interface.
  u_loc_rr0 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => loc_from0, in0_ready => loc_from0_rdy, in1 => loc_from1, in1_ready => loc_from1_rdy, out_mux => loc_merged, out_mux_ready => loc_merged_rdy);

  -- Connect the loc rr1 interface.
  u_loc_rr1 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => loc_merged, in0_ready => loc_merged_rdy, in1 => ext_to_local, in1_ready => ext_to_local_rdy, out_mux => local_out, out_mux_ready => local_out_ready);

  -- Connect the ext rr0 interface.
  u_ext_rr0 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => ext_from0, in0_ready => ext_from0_rdy, in1 => ext_from1, in1_ready => ext_from1_rdy, out_mux => ext_merged, out_mux_ready => ext_merged_rdy);

  -- Connect the ext rr1 interface.
  u_ext_rr1 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => ext_merged, in0_ready => ext_merged_rdy, in1 => loc_to_ext, in1_ready => loc_to_ext_rdy, out_mux => ext_out, out_mux_ready => ext_out_ready);

  -- Connect the mux0 interface.
  u_mux0 : peripheral_dbg_soc_ring_router_gateway_mux
    port map (clk => clk, rst => rst, in_ring => fwd0, in_ring_ready => fwd0_rdy, in_local => loc_to_ring, in_local_ready => loc_to_ring_rdy, in_ext => ext_to_ring, in_ext_ready => ext_to_ring_rdy, out_mux => ring_out0, out_mux_ready => ring_out0_ready);

  -- Connect the mux1 interface.
  u_mux1 : peripheral_dbg_soc_ring_router_gateway_mux
    port map (clk => clk, rst => rst, in_ring => fwd1, in_ring_ready => fwd1_rdy, in_local => DII_FLIT_ZERO, in_local_ready => dummy_rdy1, in_ext => DII_FLIT_ZERO, in_ext_ready => dummy_rdy2, out_mux => ring_out1, out_mux_ready => ring_out1_ready);

end architecture rtl;
