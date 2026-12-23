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
  use work.peripheral_dbg_soc_mor1kx_trace_exec_pkg.all;

-- Capture software trace events.

entity peripheral_dbg_soc_osd_stm_mor1kx is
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
    debug_in_ready  : out   std_logic;
    debug_out       : out   dii_flit_t;
    debug_out_ready : in    std_logic;
    trace_port      : in    peripheral_dbg_soc_mor1kx_trace_exec_t
  );
end entity peripheral_dbg_soc_osd_stm_mor1kx;

-- Implement the soc OSD stm mor1kx datapath and control.

architecture rtl of peripheral_dbg_soc_osd_stm_mor1kx is

  -- Size the internal fields for valwidth.
  constant VALWIDTH       : integer := 32;
  constant REG_ADDR_WIDTH : integer := 5;

  component peripheral_dbg_soc_osd_stm is
    generic (
      -- Register address width and packet limits.
      REG_ADDR_WIDTH : integer := 5;
      VALWIDTH       : integer := 64;
      MAX_PKT_LEN    : integer := 12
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
      trace_valid      : in    std_logic;
      trace_id         : in    std_logic_vector(15 downto 0);
      trace_value      : in    std_logic_vector(VALWIDTH - 1 downto 0);
      trace_reg_enable : out   std_logic;
      trace_reg_addr   : out   std_logic_vector(REG_ADDR_WIDTH - 1 downto 0)
    );
  end component;

  -- Qualify the current trace sample.
  signal trace_valid : std_logic;
  signal trace_id    : std_logic_vector(15 downto 0);
  signal r3_copy     : std_logic_vector(31 downto 0);

begin

  -- Update r3_copy on the rising edge of clk.
  p_r3 : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        r3_copy <= (others => '0');
      elsif (trace_port.wben = '1' and unsigned(trace_port.wbreg) = 3) then
        r3_copy <= trace_port.wbdata;
      end if;
    end if;

  end process p_r3;

  trace_valid <= '1' when (trace_port.valid = '1' and trace_port.insn(31 downto 16) = X"1500" and trace_port.insn(15 downto 0) /= X"0000") else '0';
  trace_id    <= trace_port.insn(15 downto 0);

  -- Connect the stm interface.
  u_stm : peripheral_dbg_soc_osd_stm
    generic map (
      REG_ADDR_WIDTH => REG_ADDR_WIDTH,
      VALWIDTH       => VALWIDTH,
      MAX_PKT_LEN    => MAX_PKT_LEN
    )
    port map (
      clk              => clk,
      rst              => rst,
      id               => id,
      debug_in         => debug_in,
      debug_in_ready   => debug_in_ready,
      debug_out        => debug_out,
      debug_out_ready  => debug_out_ready,
      trace_valid      => trace_valid,
      trace_id         => trace_id,
      trace_value      => r3_copy,
      trace_reg_enable => open,
      trace_reg_addr   => open
    );

end architecture rtl;
