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
  use work.peripheral_dbg_soc_mriscv_trace_exec_pkg.all;

-- Capture core execution events for tracing.

entity peripheral_dbg_soc_osd_ctm_mriscv is
  generic (
    -- Maximum packet length in debug flits.
    MAX_PKT_LEN : integer := 12
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk             : in    std_logic;
    rst             : in    std_logic;
    id              : in    std_logic_vector(15 downto 0);
    debug_in        : in    dii_flit_t;
    debug_out       : out   dii_flit_t;
    debug_in_ready  : out   std_logic;
    debug_out_ready : in    std_logic;
    trace_port      : in    peripheral_dbg_soc_mriscv_trace_exec_t
  );
end entity peripheral_dbg_soc_osd_ctm_mriscv;

-- Implement the soc OSD ctm mriscv datapath and control.

architecture rtl of peripheral_dbg_soc_osd_ctm_mriscv is

  -- Size the internal fields for addr width.
  constant ADDR_WIDTH : integer := 32;
  constant DATA_WIDTH : integer := 32;

  component peripheral_dbg_soc_osd_ctm is
    generic (
      -- Address width and transfer field sizes in bits.
      ADDR_WIDTH  : integer := 32;
      DATA_WIDTH  : integer := 32;
      MAX_PKT_LEN : integer := 12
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
      trace_valid     : in    std_logic;
      trace_pc        : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
      trace_npc       : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
      trace_jal       : in    std_logic;
      trace_jalr      : in    std_logic;
      trace_branch    : in    std_logic;
      trace_load      : in    std_logic;
      trace_store     : in    std_logic;
      trace_trap      : in    std_logic;
      trace_xcpt      : in    std_logic;
      trace_mem       : in    std_logic;
      trace_csr       : in    std_logic;
      trace_br_taken  : in    std_logic;
      trace_prv       : in    std_logic_vector(1 downto 0);
      trace_addr      : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
      trace_rdata     : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
      trace_wdata     : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
      trace_time      : in    std_logic_vector(DATA_WIDTH - 1 downto 0)
    );
  end component;

begin

  -- Connect the ctm interface.
  u_ctm : peripheral_dbg_soc_osd_ctm
    generic map (
      ADDR_WIDTH  => ADDR_WIDTH,
      DATA_WIDTH  => DATA_WIDTH,
      MAX_PKT_LEN => MAX_PKT_LEN
    )
    port map (
      clk             => clk,
      rst             => rst,
      id              => id,
      debug_in        => debug_in,
      debug_in_ready  => debug_in_ready,
      debug_out       => debug_out,
      debug_out_ready => debug_out_ready,
      trace_valid     => trace_port.valid,
      trace_pc        => trace_port.pc,
      trace_npc       => trace_port.jbtarget,
      trace_jal       => trace_port.jal,
      trace_jalr      => trace_port.jr,
      trace_branch    => '0',
      trace_load      => '0',
      trace_store     => '0',
      trace_trap      => '0',
      trace_xcpt      => '0',
      trace_mem       => '0',
      trace_csr       => '0',
      trace_br_taken  => '0',
      trace_prv       => "00",
      trace_addr      => (others => '0'),
      trace_rdata     => (others => '0'),
      trace_wdata     => (others => '0'),
      trace_time      => (others => '0')
    );

end architecture rtl;
