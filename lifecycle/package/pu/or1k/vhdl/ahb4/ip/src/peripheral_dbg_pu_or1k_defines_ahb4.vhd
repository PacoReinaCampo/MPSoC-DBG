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
--              AMBA4 AHB-Lite Bus Interface                    --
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

-- Share pu or1k defines AHB4 definitions across design units.
package peripheral_dbg_pu_or1k_defines_ahb4_pkg is

  -- Endian-ness of the AMBA4 AHB-Lite Bus Interface (false = BIG endian, default for OR1200)
  constant DBG_AHB4_LITTLE_ENDIAN : boolean := false;

  -- Internal register sizing
  constant DBG_AHB4_REGSELECT_SIZE : integer := 1;
  constant DBG_AHB4_NUM_INTREG     : integer := 1;

  -- Register index definitions for module-internal registers
  constant DBG_AHB4_INTREG_ERROR : std_logic_vector(0 downto 0) := "0";

  -- Valid commands/opcodes for the ahb4 debug module
  constant DBG_AHB4_CMD_BWRITE8  : std_logic_vector(3 downto 0) := X"1";
  constant DBG_AHB4_CMD_BWRITE16 : std_logic_vector(3 downto 0) := X"2";
  constant DBG_AHB4_CMD_BWRITE32 : std_logic_vector(3 downto 0) := X"3";
  constant DBG_AHB4_CMD_BREAD8   : std_logic_vector(3 downto 0) := X"5";
  constant DBG_AHB4_CMD_BREAD16  : std_logic_vector(3 downto 0) := X"6";
  constant DBG_AHB4_CMD_BREAD32  : std_logic_vector(3 downto 0) := X"7";
  constant DBG_AHB4_CMD_IREG_WR  : std_logic_vector(3 downto 0) := X"9";
  constant DBG_AHB4_CMD_IREG_SEL : std_logic_vector(3 downto 0) := X"d";

end package peripheral_dbg_pu_or1k_defines_ahb4_pkg;
