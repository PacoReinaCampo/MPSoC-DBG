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
use work.peripheral_dbg_soc_dii_channel.all;

entity peripheral_dbg_soc_ring_router_gateway is
  generic (
    BUFFER_SIZE  : integer := 4;
    SUBNET_BITS  : integer := 6;
    LOCAL_SUBNET : integer := 0
  );
  port (
    clk             : in  std_logic;
    rst             : in  std_logic;
    id              : in  std_logic_vector(15 downto 0);
    ring_in0        : in  dii_flit;
    ring_in0_ready  : out std_logic;
    ring_in1        : in  dii_flit;
    ring_in1_ready  : out std_logic;
    ring_out0       : out dii_flit;
    ring_out0_ready : in  std_logic;
    ring_out1       : out dii_flit;
    ring_out1_ready : in  std_logic;
    local_in        : in  dii_flit;
    local_in_ready  : out std_logic;
    local_out       : out dii_flit;
    local_out_ready : in  std_logic;
    ext_in          : in  dii_flit;
    ext_in_ready    : out std_logic;
    ext_out         : out dii_flit;
    ext_out_ready   : in  std_logic
  );
end entity peripheral_dbg_soc_ring_router_gateway;

architecture rtl of peripheral_dbg_soc_ring_router_gateway is

  component peripheral_dbg_soc_dii_buffer is
    generic (
      BUF_SIZE   : integer := 4;
      FULLPACKET : integer := 0
    );
    port (
      clk            : in  std_logic;
      rst            : in  std_logic;
      packet_size    : out std_logic_vector(clog2(BUF_SIZE + 1)-1 downto 0);
      flit_in        : in  dii_flit;
      flit_in_ready  : out std_logic;
      flit_out       : out dii_flit;
      flit_out_ready : in  std_logic
    );
  end component;

  component peripheral_dbg_soc_ring_router_gateway_demux is
    generic (
      SUBNET_BITS  : integer := 6;
      LOCAL_SUBNET : integer := 0
    );
    port (
      clk             : in  std_logic;
      rst             : in  std_logic;
      id              : in  std_logic_vector(15 downto 0);
      in_ring         : in  dii_flit;
      in_ring_ready   : out std_logic;
      out_local       : out dii_flit;
      out_local_ready : in  std_logic;
      out_ext         : out dii_flit;
      out_ext_ready   : in  std_logic;
      out_ring        : out dii_flit;
      out_ring_ready  : in  std_logic
    );
  end component;

  component peripheral_dbg_soc_ring_router_gateway_mux is
    port (
      clk            : in  std_logic;
      rst            : in  std_logic;
      in_ring        : in  dii_flit;
      in_ring_ready  : out std_logic;
      in_local       : in  dii_flit;
      in_local_ready : out std_logic;
      in_ext         : in  dii_flit;
      in_ext_ready   : out std_logic;
      out_mux        : out dii_flit;
      out_mux_ready  : in  std_logic
    );
  end component;

  component peripheral_dbg_soc_ring_router_mux_rr is
    port (
      clk           : in  std_logic;
      rst           : in  std_logic;
      in0           : in  dii_flit;
      in0_ready     : out std_logic;
      in1           : in  dii_flit;
      in1_ready     : out std_logic;
      out_mux       : out dii_flit;
      out_mux_ready : in  std_logic
    );
  end component;

  signal buf_in0, buf_in1             : dii_flit;
  signal buf_in0_rdy, buf_in1_rdy     : std_logic;
  signal loc_from0, loc_from1         : dii_flit;
  signal loc_from0_rdy, loc_from1_rdy : std_logic;
  signal ext_from0, ext_from1         : dii_flit;
  signal ext_from0_rdy, ext_from1_rdy : std_logic;
  signal fwd0, fwd1                   : dii_flit;
  signal fwd0_rdy, fwd1_rdy           : std_logic;
  signal ext_to_local, ext_to_ring    : dii_flit;
  signal ext_to_local_rdy, ext_to_ring_rdy : std_logic;
  signal loc_to_ext, loc_to_ring      : dii_flit;
  signal loc_to_ext_rdy, loc_to_ring_rdy : std_logic;
  signal loc_merged, ext_merged       : dii_flit;
  signal loc_merged_rdy, ext_merged_rdy : std_logic;
  signal dummy_rdy1, dummy_rdy2       : std_logic;

begin

  u_buf0 : peripheral_dbg_soc_dii_buffer
    generic map (BUF_SIZE => BUFFER_SIZE, FULLPACKET => 0)
    port map (clk => clk, rst => rst, packet_size => open, flit_in => ring_in0, flit_in_ready => ring_in0_ready, flit_out => buf_in0, flit_out_ready => buf_in0_rdy);

  u_buf1 : peripheral_dbg_soc_dii_buffer
    generic map (BUF_SIZE => BUFFER_SIZE, FULLPACKET => 0)
    port map (clk => clk, rst => rst, packet_size => open, flit_in => ring_in1, flit_in_ready => ring_in1_ready, flit_out => buf_in1, flit_out_ready => buf_in1_rdy);

  u_demux0 : peripheral_dbg_soc_ring_router_gateway_demux
    generic map (SUBNET_BITS => SUBNET_BITS, LOCAL_SUBNET => LOCAL_SUBNET)
    port map (clk => clk, rst => rst, id => id, in_ring => buf_in0, in_ring_ready => buf_in0_rdy, out_local => loc_from0, out_local_ready => loc_from0_rdy, out_ext => ext_from0, out_ext_ready => ext_from0_rdy, out_ring => fwd0, out_ring_ready => fwd0_rdy);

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

  u_loc_rr0 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => loc_from0, in0_ready => loc_from0_rdy, in1 => loc_from1, in1_ready => loc_from1_rdy, out_mux => loc_merged, out_mux_ready => loc_merged_rdy);

  u_loc_rr1 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => loc_merged, in0_ready => loc_merged_rdy, in1 => ext_to_local, in1_ready => ext_to_local_rdy, out_mux => local_out, out_mux_ready => local_out_ready);

  u_ext_rr0 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => ext_from0, in0_ready => ext_from0_rdy, in1 => ext_from1, in1_ready => ext_from1_rdy, out_mux => ext_merged, out_mux_ready => ext_merged_rdy);

  u_ext_rr1 : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => ext_merged, in0_ready => ext_merged_rdy, in1 => loc_to_ext, in1_ready => loc_to_ext_rdy, out_mux => ext_out, out_mux_ready => ext_out_ready);

  u_mux0 : peripheral_dbg_soc_ring_router_gateway_mux
    port map (clk => clk, rst => rst, in_ring => fwd0, in_ring_ready => fwd0_rdy, in_local => loc_to_ring, in_local_ready => loc_to_ring_rdy, in_ext => ext_to_ring, in_ext_ready => ext_to_ring_rdy, out_mux => ring_out0, out_mux_ready => ring_out0_ready);

  u_mux1 : peripheral_dbg_soc_ring_router_gateway_mux
    port map (clk => clk, rst => rst, in_ring => fwd1, in_ring_ready => fwd1_rdy, in_local => DII_FLIT_ZERO, in_local_ready => dummy_rdy1, in_ext => DII_FLIT_ZERO, in_ext_ready => dummy_rdy2, out_mux => ring_out1, out_mux_ready => ring_out1_ready);

end architecture rtl;
