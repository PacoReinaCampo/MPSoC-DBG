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

entity peripheral_dbg_soc_debug_ring is
  generic (
    -- Number of local debug ports and routing parameters.
    PORTS        : integer := 1;
    BUFFER_SIZE  : integer := 4;
    SUBNET_BITS  : integer := 6;
    LOCAL_SUBNET : integer := 0
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk           : in    std_logic;
    rst           : in    std_logic;
    id_map        : in    slv16_vector_t(PORTS - 1 downto 0);
    dii_in        : in    dii_flit_vector_t(PORTS - 1 downto 0);
    dii_in_ready  : out   std_logic_vector(PORTS - 1 downto 0);
    dii_out       : out   dii_flit_vector_t(PORTS - 1 downto 0);
    dii_out_ready : in    std_logic_vector(PORTS - 1 downto 0)
  );
end entity peripheral_dbg_soc_debug_ring;

-- Implement the soc debug ring datapath and control.

architecture rtl of peripheral_dbg_soc_debug_ring is

  component peripheral_dbg_soc_debug_ring_expand is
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
  end component;

  -- External ring traffic and backpressure.
  signal ext_port     : dii_flit_vector_t(1 downto 0);
  signal ext_port_rdy : std_logic_vector(1 downto 0);

begin

  -- Connect the ring interface.
  u_ring : peripheral_dbg_soc_debug_ring_expand
    generic map (
      PORTS       => PORTS,
      BUFFER_SIZE => BUFFER_SIZE
    )
    port map (
      clk           => clk,
      rst           => rst,
      id_map        => id_map,
      dii_in        => dii_in,
      dii_in_ready  => dii_in_ready,
      dii_out       => dii_out,
      dii_out_ready => dii_out_ready,
      ext_in        => ext_port,
      ext_in_ready  => ext_port_rdy,
      ext_out       => ext_port,
      ext_out_ready => ext_port_rdy
    );

end architecture rtl;
