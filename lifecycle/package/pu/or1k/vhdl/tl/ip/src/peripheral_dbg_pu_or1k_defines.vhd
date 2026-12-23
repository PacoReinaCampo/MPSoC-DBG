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
--              Debug Interface                                               --
--              PU-OR1K                                                       --
--              TileLink Bus Interface                          --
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
--   Nathan Yawn <nathan.yawn@opencores.org>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Share pu or1k defines definitions across design units.
package peripheral_dbg_pu_or1k_defines_pkg is

  -- Length of the MODULE ID register
  constant DBG_TOP_MODULE_ID_LENGTH : integer := 2;

  -- How many modules can be supported by the module id length
  constant DBG_TOP_MAX_MODULES : integer := 4;

  -- Chains
  -- Define DBG top wishbone debug module and related encodings.
  constant DBG_TOP_WISHBONE_DEBUG_MODULE : std_logic_vector(1 downto 0) := "00";
  constant DBG_TOP_TL_DEBUG_MODULE       : std_logic_vector(1 downto 0) := "00";
  constant DBG_TOP_CPU0_DEBUG_MODULE     : std_logic_vector(1 downto 0) := "01";
  constant DBG_TOP_CPU1_DEBUG_MODULE     : std_logic_vector(1 downto 0) := "10";
  constant DBG_TOP_JSP_DEBUG_MODULE      : std_logic_vector(1 downto 0) := "11";

  -- Length of data
  constant DBG_TOP_MODULE_DATA_LEN : integer := 53;

  -- Internal register select sizing for OR1K CPU debug module
  constant DBG_OR1K_REGSELECT_SIZE : integer := 1;
  constant DBG_OR1K_NUM_INTREG     : integer := 1;

  -- Index 0 is the Status register, used for stall and reset
  constant DBG_OR1K_INTREG_STATUS : std_logic_vector(0 downto 0) := "0";
  constant DBG_OR1K_STATUS_LEN    : integer                      := 2;

  -- Valid commands/opcodes for the or1k debug module
  constant DBG_OR1K_CMD_BWRITE32 : std_logic_vector(3 downto 0) := X"3";
  constant DBG_OR1K_CMD_BREAD32  : std_logic_vector(3 downto 0) := X"7";
  constant DBG_OR1K_CMD_IREG_WR  : std_logic_vector(3 downto 0) := X"9";
  constant DBG_OR1K_CMD_IREG_SEL : std_logic_vector(3 downto 0) := X"d";

end package peripheral_dbg_pu_or1k_defines_pkg;
