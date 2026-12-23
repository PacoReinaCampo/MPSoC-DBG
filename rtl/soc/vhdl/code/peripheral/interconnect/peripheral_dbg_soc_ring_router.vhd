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

entity peripheral_dbg_soc_ring_router is
  generic (
    -- Buffer capacity in debug flits.
    BUFFER_SIZE : integer := 4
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
    local_out_ready : in    std_logic
  );
end entity peripheral_dbg_soc_ring_router;

-- Implement the soc ring router datapath and control.

architecture rtl of peripheral_dbg_soc_ring_router is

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

  component peripheral_dbg_soc_ring_router_demux is
    port (
      -- Clock and reset connections for the transfer logic.
      clk             : in    std_logic;
      rst             : in    std_logic;
      id              : in    std_logic_vector(15 downto 0);
      in_ring         : in    dii_flit_t;
      in_ring_ready   : out   std_logic;
      out_local       : out   dii_flit_t;
      out_local_ready : in    std_logic;
      out_ring        : out   dii_flit_t;
      out_ring_ready  : in    std_logic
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

  -- Internal signals for buf_in0 through local_to1_rdy.
  signal buf_in0       : dii_flit_t;
  signal buf_in1       : dii_flit_t;
  signal buf_in0_rdy   : std_logic;
  signal buf_in1_rdy   : std_logic;
  signal loc_from0     : dii_flit_t;
  signal loc_from1     : dii_flit_t;
  signal loc_from0_rdy : std_logic;
  signal loc_from1_rdy : std_logic;
  signal fwd0          : dii_flit_t;
  signal fwd1          : dii_flit_t;
  signal fwd0_rdy      : std_logic;
  signal fwd1_rdy      : std_logic;
  signal local_to0     : dii_flit_t;
  signal local_to1     : dii_flit_t;
  signal local_to0_rdy : std_logic;
  signal local_to1_rdy : std_logic;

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
  u_demux0 : peripheral_dbg_soc_ring_router_demux
    port map (clk => clk, rst => rst, id => id, in_ring => buf_in0, in_ring_ready => buf_in0_rdy, out_local => loc_from0, out_local_ready => loc_from0_rdy, out_ring => fwd0, out_ring_ready => fwd0_rdy);

  -- Connect the demux1 interface.
  u_demux1 : peripheral_dbg_soc_ring_router_demux
    port map (clk => clk, rst => rst, id => id, in_ring => buf_in1, in_ring_ready => buf_in1_rdy, out_local => loc_from1, out_local_ready => loc_from1_rdy, out_ring => fwd1, out_ring_ready => fwd1_rdy);

  -- Connect the local mux interface.
  u_local_mux : peripheral_dbg_soc_ring_router_mux_rr
    port map (clk => clk, rst => rst, in0 => loc_from0, in0_ready => loc_from0_rdy, in1 => loc_from1, in1_ready => loc_from1_rdy, out_mux => local_out, out_mux_ready => local_out_ready);

  -- Inject local traffic onto ring0 (standard OSD ring direction)
  local_to0      <= local_in;
  local_in_ready <= local_to0_rdy;
  local_to1      <= DII_FLIT_ZERO;

  -- Connect the mux0 interface.
  u_mux0 : peripheral_dbg_soc_ring_router_mux
    port map (clk => clk, rst => rst, in_ring => fwd0, in_ring_ready => fwd0_rdy, in_local => local_to0, in_local_ready => local_to0_rdy, out_mux => ring_out0, out_mux_ready => ring_out0_ready);

  -- Connect the mux1 interface.
  u_mux1 : peripheral_dbg_soc_ring_router_mux
    port map (clk => clk, rst => rst, in_ring => fwd1, in_ring_ready => fwd1_rdy, in_local => local_to1, in_local_ready => local_to1_rdy, out_mux => ring_out1, out_mux_ready => ring_out1_ready);

end architecture rtl;
