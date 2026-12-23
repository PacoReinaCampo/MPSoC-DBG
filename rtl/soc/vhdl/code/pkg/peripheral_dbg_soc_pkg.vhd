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
--   Philipp Wagner <philipp.wagner@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Share soc definitions across design units.
package peripheral_dbg_soc_pkg is

  -- Size the internal fields for OSD DII width.
  constant OSD_DII_WIDTH    : integer := 16;
  constant OSD_MAX_PKT_LEN  : integer := 12;
  constant OSD_SUBNET_BITS  : integer := 6;
  constant OSD_LOCAL_SUBNET : integer := 0;

  -- Register access sizes
  constant ACCESS_SIZE_16 : std_logic_vector(1 downto 0) := "00";
  constant ACCESS_SIZE_32 : std_logic_vector(1 downto 0) := "01";
  constant ACCESS_SIZE_64 : std_logic_vector(1 downto 0) := "10";

  -- OSD packet types
  constant TYPE_REG   : std_logic_vector(1 downto 0) := "00";
  constant TYPE_PLAIN : std_logic_vector(1 downto 0) := "01";
  constant TYPE_EVENT : std_logic_vector(1 downto 0) := "10";

  -- Event subtypes
  constant TYPE_SUB_EVENT_LAST     : std_logic_vector(3 downto 0) := "0000";
  constant TYPE_SUB_EVENT_CONT     : std_logic_vector(3 downto 0) := "0001";
  constant TYPE_SUB_EVENT_OVERFLOW : std_logic_vector(3 downto 0) := "0101";

  -- Regaccess subtypes
  constant TYPE_SUB_REQ_READ_REG_16  : std_logic_vector(3 downto 0) := "0000";
  constant TYPE_SUB_REQ_READ_REG_32  : std_logic_vector(3 downto 0) := "0001";
  constant TYPE_SUB_REQ_READ_REG_64  : std_logic_vector(3 downto 0) := "0010";
  constant TYPE_SUB_REQ_WRITE_REG_16 : std_logic_vector(3 downto 0) := "0100";
  constant TYPE_SUB_REQ_WRITE_REG_32 : std_logic_vector(3 downto 0) := "0101";
  constant TYPE_SUB_REQ_WRITE_REG_64 : std_logic_vector(3 downto 0) := "0110";

  -- Packet header encodings.
  constant TYPE_SUB_RESP_READ_REG_SUCCESS_16 : std_logic_vector(3 downto 0) := "1000";
  constant TYPE_SUB_RESP_READ_REG_SUCCESS_32 : std_logic_vector(3 downto 0) := "1001";
  constant TYPE_SUB_RESP_READ_REG_SUCCESS_64 : std_logic_vector(3 downto 0) := "1010";
  constant TYPE_SUB_RESP_READ_REG_ERROR      : std_logic_vector(3 downto 0) := "1011";
  constant TYPE_SUB_RESP_WRITE_REG_SUCCESS   : std_logic_vector(3 downto 0) := "1100";
  constant TYPE_SUB_RESP_WRITE_REG_ERROR     : std_logic_vector(3 downto 0) := "1101";

  -- Base register addresses
  constant REG_MOD_VENDOR  : std_logic_vector(15 downto 0) := X"0000";
  constant REG_MOD_TYPE    : std_logic_vector(15 downto 0) := X"0001";
  constant REG_MOD_VERSION : std_logic_vector(15 downto 0) := X"0002";
  constant REG_MOD_CS      : std_logic_vector(15 downto 0) := X"0003";
  constant REG_MOD_EVDEST  : std_logic_vector(15 downto 0) := X"0004";

  -- Data representation for slv16 vector.

  type slv16_vector_t is array (natural range <>) of std_logic_vector(15 downto 0);

  -- Return the ceiling of the base-two logarithm.

  function clog2 (
    -- Integer input to the calculation.
    n : positive
  ) return natural;
  -- Select the larger integer.

  function max_int (
    -- Operands to compare or combine.
    a : integer;
    b : integer
  ) return integer;

end package peripheral_dbg_soc_pkg;

package body peripheral_dbg_soc_pkg is

  -- Return the ceiling of the base-two logarithm.

  function clog2 (
    -- Integer input to the calculation.
    n : positive
  ) return natural is

    -- Working values for v through r.
    variable v : natural := n - 1;
    variable r : natural := 0;

  begin

    while v > 0 loop

      v := v / 2;
      r := r + 1;

    end loop;

    return r;

  end function;

  -- Select the larger integer.

  function max_int (
    -- Operands to compare or combine.
    a : integer;
    b : integer
  ) return integer is
  begin

    if a > b then
      return a;
    else
      return b;
    end if;

  end function;

end package body peripheral_dbg_soc_pkg;
