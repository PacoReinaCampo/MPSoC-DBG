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

entity peripheral_dbg_soc_debug_ring_expand is
  generic (
    -- Number of local debug ports and routing parameters.
    PORTS       : integer := 1;
    BUFFER_SIZE : integer := 4
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk           : in    std_logic;
    rst           : in    std_logic;
    id_map        : in    slv16_vector_t(PORTS - 1 downto 0);
    dii_in        : in    dii_flit_vector_t(PORTS - 1 downto 0);
    dii_in_ready  : out   std_logic_vector(PORTS - 1 downto 0);
    dii_out       : out   dii_flit_vector_t(PORTS - 1 downto 0);
    dii_out_ready : in    std_logic_vector(PORTS - 1 downto 0);
    ext_in        : in    dii_flit_vector_t(1 downto 0);
    ext_in_ready  : out   std_logic_vector(1 downto 0);
    ext_out       : out   dii_flit_vector_t(1 downto 0);
    ext_out_ready : in    std_logic_vector(1 downto 0)
  );
end entity peripheral_dbg_soc_debug_ring_expand;

-- Implement the soc debug ring expand datapath and control.

architecture rtl of peripheral_dbg_soc_debug_ring_expand is

  component peripheral_dbg_soc_ring_router is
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
  end component;

  -- Flits and backpressure for the two ring directions.
  signal chain0     : dii_flit_vector_t(PORTS downto 0);
  signal chain0_rdy : std_logic_vector(PORTS downto 0);
  signal chain1     : dii_flit_vector_t(PORTS downto 0);
  signal chain1_rdy : std_logic_vector(PORTS downto 0);

begin

  chain0(0)         <= ext_in(0);
  ext_in_ready(0)   <= chain0_rdy(0);
  ext_out(0)        <= chain0(PORTS);
  chain0_rdy(PORTS) <= ext_out_ready(0);

  chain1(PORTS)   <= ext_in(1);
  ext_in_ready(1) <= chain1_rdy(PORTS);
  ext_out(1)      <= chain1(0);
  chain1_rdy(0)   <= ext_out_ready(1);

  -- Insert one debug router per local port.

  gen_routers : for i in 0 to PORTS - 1 generate
    -- Connect the router interface.
    u_router : peripheral_dbg_soc_ring_router
      generic map (BUFFER_SIZE => BUFFER_SIZE)
      port map (
        clk             => clk,
        rst             => rst,
        id              => id_map(i),
        ring_in0        => chain0(i),
        ring_in0_ready  => chain0_rdy(i),
        ring_in1        => chain1(i + 1),
        ring_in1_ready  => chain1_rdy(i + 1),
        ring_out0       => chain0(i + 1),
        ring_out0_ready => chain0_rdy(i + 1),
        ring_out1       => chain1(i),
        ring_out1_ready => chain1_rdy(i),
        local_in        => dii_in(i),
        local_in_ready  => dii_in_ready(i),
        local_out       => dii_out(i),
        local_out_ready => dii_out_ready(i)
      );

  end generate gen_routers;

end architecture rtl;
