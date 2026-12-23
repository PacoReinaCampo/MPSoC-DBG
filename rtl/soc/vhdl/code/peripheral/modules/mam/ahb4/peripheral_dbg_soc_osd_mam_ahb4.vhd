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
--   Nico Gutmann <nicolai.gutmann@gmail.com>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Transfer memory requests and data between debug packets and the bus.

entity peripheral_dbg_soc_osd_mam_ahb4 is
  generic (
    -- Bus widths and address windows for up to eight memory regions.
    XLEN        : integer := 32;
    PLEN        : integer := 32;
    MAX_PKT_LEN : integer := 12;
    REGIONS     : integer := 1;
    MEM_SIZE0   : integer := 0;
    BASE_ADDR0  : integer := 0;
    MEM_SIZE1   : integer := 0;
    BASE_ADDR1  : integer := 0;
    MEM_SIZE2   : integer := 0;
    BASE_ADDR2  : integer := 0;
    MEM_SIZE3   : integer := 0;
    BASE_ADDR3  : integer := 0;
    MEM_SIZE4   : integer := 0;
    BASE_ADDR4  : integer := 0;
    MEM_SIZE5   : integer := 0;
    BASE_ADDR5  : integer := 0;
    MEM_SIZE6   : integer := 0;
    BASE_ADDR6  : integer := 0;
    MEM_SIZE7   : integer := 0;
    BASE_ADDR7  : integer := 0
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk_i : in    std_logic;
    rst_i : in    std_logic;

    -- Debug interconnect flits and backpressure.
    debug_in        : in    dii_flit_t;
    debug_out       : out   dii_flit_t;
    debug_in_ready  : out   std_logic;
    debug_out_ready : in    std_logic;

    -- Module identifier used to address debug packets.
    id : in    std_logic_vector(15 downto 0);

    -- AHB address phase and data phase connections.
    ahb4_hsel_o      : out   std_logic;
    ahb4_haddr_o     : out   std_logic_vector(PLEN - 1 downto 0);
    ahb4_hwdata_o    : out   std_logic_vector(XLEN - 1 downto 0);
    ahb4_hrdata_i    : in    std_logic_vector(XLEN - 1 downto 0);
    ahb4_hwrite_o    : out   std_logic;
    ahb4_hsize_o     : out   std_logic_vector(2 downto 0);
    ahb4_hburst_o    : out   std_logic_vector(2 downto 0);
    ahb4_hprot_o     : out   std_logic_vector(3 downto 0);
    ahb4_htrans_o    : out   std_logic_vector(1 downto 0);
    ahb4_hmastlock_o : out   std_logic;
    ahb4_hready_i    : in    std_logic;
    ahb4_hresp_i     : in    std_logic
  );
end entity peripheral_dbg_soc_osd_mam_ahb4;

-- Implement the soc OSD mam AHB4 datapath and control.

architecture rtl of peripheral_dbg_soc_osd_mam_ahb4 is

  -- Define sw.
  constant SW : integer := XLEN / 8;

  -- Flow control and payload for the transfer handshake.
  signal req_valid : std_logic;
  signal req_ready : std_logic;
  signal req_we    : std_logic;
  signal req_addr  : std_logic_vector(PLEN - 1 downto 0);
  signal req_burst : std_logic;
  signal req_beats : std_logic_vector(12 downto 0);
  signal req_sync  : std_logic;

  -- Flow control and payload for the transfer handshake.
  signal write_valid    : std_logic;
  signal write_data     : std_logic_vector(XLEN - 1 downto 0);
  signal write_strb     : std_logic_vector(SW - 1 downto 0);
  signal write_ready    : std_logic;
  signal write_complete : std_logic;

  -- Flow control and payload for the transfer handshake.
  signal read_valid : std_logic;
  signal read_data  : std_logic_vector(XLEN - 1 downto 0);
  signal read_ready : std_logic;

begin

  write_complete <= '1';

  -- Connect the mam interface.
  u_mam : entity work.peripheral_dbg_soc_osd_mam
    generic map (
      DATA_WIDTH  => XLEN,
      ADDR_WIDTH  => PLEN,
      MAX_PKT_LEN => MAX_PKT_LEN,
      REGIONS     => REGIONS,
      BASE_ADDR0  => BASE_ADDR0,
      MEM_SIZE0   => MEM_SIZE0,
      BASE_ADDR1  => BASE_ADDR1,
      MEM_SIZE1   => MEM_SIZE1,
      BASE_ADDR2  => BASE_ADDR2,
      MEM_SIZE2   => MEM_SIZE2,
      BASE_ADDR3  => BASE_ADDR3,
      MEM_SIZE3   => MEM_SIZE3,
      BASE_ADDR4  => BASE_ADDR4,
      MEM_SIZE4   => MEM_SIZE4,
      BASE_ADDR5  => BASE_ADDR5,
      MEM_SIZE5   => MEM_SIZE5,
      BASE_ADDR6  => BASE_ADDR6,
      MEM_SIZE6   => MEM_SIZE6,
      BASE_ADDR7  => BASE_ADDR7,
      MEM_SIZE7   => MEM_SIZE7
    )
    port map (
      clk             => clk_i,
      rst             => rst_i,
      debug_in        => debug_in,
      debug_out       => debug_out,
      debug_in_ready  => debug_in_ready,
      debug_out_ready => debug_out_ready,
      id              => id,
      req_valid       => req_valid,
      req_ready       => req_ready,
      req_we          => req_we,
      req_addr        => req_addr,
      req_burst       => req_burst,
      req_beats       => req_beats,
      req_sync        => req_sync,
      write_valid     => write_valid,
      write_data      => write_data,
      write_strb      => write_strb,
      write_ready     => write_ready,
      write_complete  => write_complete,
      read_valid      => read_valid,
      read_data       => read_data,
      read_ready      => read_ready
    );

  -- Connect the mam AHB4 if interface.
  u_mam_ahb4_if : entity work.peripheral_dbg_soc_osd_mam_if_ahb4
    generic map (
      XLEN => XLEN,
      PLEN => PLEN
    )
    port map (
      clk_i            => clk_i,
      rst_i            => rst_i,
      req_valid        => req_valid,
      req_ready        => req_ready,
      req_we           => req_we,
      req_addr         => req_addr,
      req_burst        => req_burst,
      req_beats        => req_beats,
      write_valid      => write_valid,
      write_data       => write_data,
      write_strb       => write_strb,
      write_ready      => write_ready,
      read_valid       => read_valid,
      read_data        => read_data,
      read_ready       => read_ready,
      ahb4_hsel_o      => ahb4_hsel_o,
      ahb4_haddr_o     => ahb4_haddr_o,
      ahb4_hwdata_o    => ahb4_hwdata_o,
      ahb4_hrdata_i    => ahb4_hrdata_i,
      ahb4_hwrite_o    => ahb4_hwrite_o,
      ahb4_hsize_o     => ahb4_hsize_o,
      ahb4_hburst_o    => ahb4_hburst_o,
      ahb4_hprot_o     => ahb4_hprot_o,
      ahb4_htrans_o    => ahb4_htrans_o,
      ahb4_hmastlock_o => ahb4_hmastlock_o,
      ahb4_hready_i    => ahb4_hready_i,
      ahb4_hresp_i     => ahb4_hresp_i
    );

end architecture rtl;
