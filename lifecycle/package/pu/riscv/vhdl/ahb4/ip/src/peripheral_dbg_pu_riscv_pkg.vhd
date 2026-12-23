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
--              Degub Interface                                               --
--              AMBA4 AHB-Lite Bus Interface                                  --
--              WishBone Bus Interface                                        --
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

-- Share pu riscv definitions across design units.
package peripheral_dbg_pu_riscv_pkg is

  -- Define DBG top datareg len.
  constant DBG_TOP_DATAREG_LEN : integer := 64;

  -- How many modules can be supported by the module id length
  constant DBG_TOP_MAX_MODULES : integer := 4;

  -- Return the ceiling of the base-two logarithm.

  function clog2 (
    -- Integer input to the calculation.
    n : natural
  ) return natural;

  -- Length of the MODULE ID register
  constant DBG_TOP_MODULE_ID_LENGTH : integer := clog2(DBG_TOP_MAX_MODULES);

  -- Chains
  -- Define DBG top busif debug module and related encodings.
  constant DBG_TOP_BUSIF_DEBUG_MODULE  : integer := 0;
  constant DBG_TOP_CPU_DEBUG_MODULE    : integer := 1;
  constant DBG_TOP_JSP_DEBUG_MODULE    : integer := 2;
  constant DBG_TOP_RESERVED_DBG_MODULE : integer := 3;

  -- Size of data-shift-register
  -- 01bit cmd
  -- 04bit operation
  -- 04bit core/thread select
  -- 32bit address
  -- 16bit count
  -- Should we put this in a packed struct?!
  constant DBG_OR1K_DATAREG_LEN : integer := 64;

  -- Size of the register-select register
  constant DBG_OR1K_REGSELECT_LEN : integer := 1;

  -- Register index definitions for module-internal registers
  -- Index 0 is the Status register, used for stall and reset
  constant DBG_OR1K_INTREG_STATUS : std_logic_vector(DBG_OR1K_REGSELECT_LEN - 1 downto 0) := "0";

  -- Valid commands/opcodes for the or1k debug module
  -- 0000        NOP
  -- 0001 - 0010 Reserved
  -- 0011        Write burst, 32-bit access
  -- 0100 - 0110 Reserved
  -- 0111        Read burst, 32-bit access
  -- 1000        Reserved
  -- 1001        Internal register select/write
  -- 1010 - 1100 Reserved
  -- 1101        Internal register select
  -- 1110 - 1111 Reserved
  -- Command codes decoded from the serial instruction.
  constant DBG_OR1K_CMD_BWRITE32 : std_logic_vector(3 downto 0) := X"3";
  constant DBG_OR1K_CMD_BREAD32  : std_logic_vector(3 downto 0) := X"7";
  constant DBG_OR1K_CMD_IREG_WR  : std_logic_vector(3 downto 0) := X"9";
  constant DBG_OR1K_CMD_IREG_SEL : std_logic_vector(3 downto 0) := X"d";

  -- Define DBG JSP datareg len.
  constant DBG_JSP_DATAREG_LEN : integer := 64;

  -- AMBA4 AHB-Lite Interface
  -- The AHB4 debug module requires 53 bits
  constant DBG_AHB_DATAREG_LEN : integer := 64;

  -- These relate to the number of internal registers, and how
  -- many bits are required in the Reg. Select register
  constant DBG_AHB_REGSELECT_SIZE : integer := 1;
  constant DBG_AHB_NUM_INTREG     : integer := 1;

  -- Register index definitions for module-internal registers
  -- The AHB module has just 1, the error register
  constant DBG_AHB_INTREG_ERROR : std_logic := '0';

  -- Valid commands/opcodes for the AHB debug module (same as Wishbone)
  -- 0000  NOP
  -- 0001  Write burst, 8-bit access
  -- 0010  Write burst, 16-bit access
  -- 0011  Write burst, 32-bit access
  -- 0100  Write burst, 64-bit access
  -- 0101  Read burst, 8-bit access
  -- 0110  Read burst, 16-bit access
  -- 0111  Read burst, 32-bit access
  -- 1000  Read burst, 64-bit access
  -- 1001  Internal register select/write
  -- 1010 - 1100 Reserved
  -- 1101  Internal register select
  -- 1110 - 1111 Reserved
  -- Command codes decoded from the serial instruction.
  constant DBG_AHB_CMD_BWRITE8  : std_logic_vector(3 downto 0) := X"1";
  constant DBG_AHB_CMD_BWRITE16 : std_logic_vector(3 downto 0) := X"2";
  constant DBG_AHB_CMD_BWRITE32 : std_logic_vector(3 downto 0) := X"3";
  constant DBG_AHB_CMD_BWRITE64 : std_logic_vector(3 downto 0) := X"4";
  constant DBG_AHB_CMD_BREAD8   : std_logic_vector(3 downto 0) := X"5";
  constant DBG_AHB_CMD_BREAD16  : std_logic_vector(3 downto 0) := X"6";
  constant DBG_AHB_CMD_BREAD32  : std_logic_vector(3 downto 0) := X"7";
  constant DBG_AHB_CMD_BREAD64  : std_logic_vector(3 downto 0) := X"8";
  constant DBG_AHB_CMD_IREG_WR  : std_logic_vector(3 downto 0) := X"9";
  constant DBG_AHB_CMD_IREG_SEL : std_logic_vector(3 downto 0) := X"d";

  -- AHB definitions
  constant HTRANS_IDLE   : std_logic_vector(1 downto 0) := "00";
  constant HTRANS_BUSY   : std_logic_vector(1 downto 0) := "01";
  constant HTRANS_NONSEQ : std_logic_vector(1 downto 0) := "10";
  constant HTRANS_SEQ    : std_logic_vector(1 downto 0) := "11";

  -- AHB burst mode encodings.
  constant HBURST_SINGLE : std_logic_vector(2 downto 0) := "000";
  constant HBURST_INCR   : std_logic_vector(2 downto 0) := "001";
  constant HBURST_WRAP4  : std_logic_vector(2 downto 0) := "010";
  constant HBURST_INCR4  : std_logic_vector(2 downto 0) := "011";
  constant HBURST_WRAP8  : std_logic_vector(2 downto 0) := "100";
  constant HBURST_INCR8  : std_logic_vector(2 downto 0) := "101";
  constant HBURST_WRAP16 : std_logic_vector(2 downto 0) := "110";
  constant HBURST_INCR16 : std_logic_vector(2 downto 0) := "111";

  -- Size the internal fields for hsize8.
  constant HSIZE8    : std_logic_vector(2 downto 0) := "000";
  constant HSIZE16   : std_logic_vector(2 downto 0) := "001";
  constant HSIZE32   : std_logic_vector(2 downto 0) := "010";
  constant HSIZE64   : std_logic_vector(2 downto 0) := "011";
  constant HSIZE128  : std_logic_vector(2 downto 0) := "100";
  constant HSIZE256  : std_logic_vector(2 downto 0) := "101";
  constant HSIZE512  : std_logic_vector(2 downto 0) := "110";
  constant HSIZE1024 : std_logic_vector(2 downto 0) := "111";

  -- Size the internal fields for hsize byte.
  constant HSIZE_BYTE   : std_logic_vector(2 downto 0) := "000";
  constant HSIZE_HWORD  : std_logic_vector(2 downto 0) := "001";
  constant HSIZE_WORD   : std_logic_vector(2 downto 0) := "010";
  constant HSIZE_DWORD  : std_logic_vector(2 downto 0) := "011";
  constant HSIZE_4WLINE : std_logic_vector(2 downto 0) := "100";
  constant HSIZE_8WLINE : std_logic_vector(2 downto 0) := "101";

  -- Define hprot opcode and related encodings.
  constant HPROT_OPCODE         : std_logic_vector(3 downto 0) := "0000";
  constant HPROT_DATA           : std_logic_vector(3 downto 0) := "0001";
  constant HPROT_USER           : std_logic_vector(3 downto 0) := "0000";
  constant HPROT_PRIVILEGED     : std_logic_vector(3 downto 0) := "0010";
  constant HPROT_NON_BUFFERABLE : std_logic_vector(3 downto 0) := "0000";
  constant HPROT_BUFFERABLE     : std_logic_vector(3 downto 0) := "0100";
  constant HPROT_NON_CACHEABLE  : std_logic_vector(3 downto 0) := "0000";
  constant HPROT_CACHEABLE      : std_logic_vector(3 downto 0) := "1000";

  -- AHB response codes.
  constant HRESP_OKAY : std_logic := '0';
  constant HRESP_ERR  : std_logic := '1';

  -- Wishbone Interface
  -- The Wishbone debug module requires 53 bits
  constant DBG_WB_DATAREG_LEN : integer := 64;

  -- These relate to the number of internal registers, and how
  -- many bits are required in the Reg. Select register
  constant DBG_WB_REGSELECT_SIZE : integer := 1;
  constant DBG_WB_NUM_INTREG     : integer := 1;

  -- Register index definitions for module-internal registers
  -- The WB module has just 1, the error register
  constant DBG_WB_INTREG_ERROR : std_logic := '0';

  -- Valid commands/opcodes for the wishbone debug module
  -- 0000  NOP
  -- 0001  Write burst, 8-bit access
  -- 0010  Write burst, 16-bit access
  -- 0011  Write burst, 32-bit access
  -- 0100  Write burst, 64-bit access
  -- 0101  Read burst, 8-bit access
  -- 0110  Read burst, 16-bit access
  -- 0111  Read burst, 32-bit access
  -- 1000  Read burst, 64-bit access
  -- 1001  Internal register select/write
  -- 1010 - 1100 Reserved
  -- 1101  Internal register select
  -- 1110 - 1111 Reserved
  -- Command codes decoded from the serial instruction.
  constant DBG_WB_CMD_BWRITE8  : std_logic_vector(3 downto 0) := X"1";
  constant DBG_WB_CMD_BWRITE16 : std_logic_vector(3 downto 0) := X"2";
  constant DBG_WB_CMD_BWRITE32 : std_logic_vector(3 downto 0) := X"3";
  constant DBG_WB_CMD_BWRITE64 : std_logic_vector(3 downto 0) := X"4";
  constant DBG_WB_CMD_BREAD8   : std_logic_vector(3 downto 0) := X"5";
  constant DBG_WB_CMD_BREAD16  : std_logic_vector(3 downto 0) := X"6";
  constant DBG_WB_CMD_BREAD32  : std_logic_vector(3 downto 0) := X"7";
  constant DBG_WB_CMD_BREAD64  : std_logic_vector(3 downto 0) := X"8";
  constant DBG_WB_CMD_IREG_WR  : std_logic_vector(3 downto 0) := X"9";
  constant DBG_WB_CMD_IREG_SEL : std_logic_vector(3 downto 0) := X"d";

  -- AMBA4 APB4 Interface
  constant DBG_APB_DATAREG_LEN    : integer   := 64;
  constant DBG_APB_REGSELECT_SIZE : integer   := 1;
  constant DBG_APB_NUM_INTREG     : integer   := 1;
  constant DBG_APB_INTREG_ERROR   : std_logic := '0';

  -- AMBA4 AXI4 Interface
  constant DBG_AXI_DATAREG_LEN    : integer   := 64;
  constant DBG_AXI_REGSELECT_SIZE : integer   := 1;
  constant DBG_AXI_NUM_INTREG     : integer   := 1;
  constant DBG_AXI_INTREG_ERROR   : std_logic := '0';

  -- Backbone Interface
  constant DBG_BB_DATAREG_LEN    : integer   := 64;
  constant DBG_BB_REGSELECT_SIZE : integer   := 1;
  constant DBG_BB_NUM_INTREG     : integer   := 1;
  constant DBG_BB_INTREG_ERROR   : std_logic := '0';

  -- TileLink-UL Interface
  constant DBG_TL_DATAREG_LEN    : integer   := 64;
  constant DBG_TL_REGSELECT_SIZE : integer   := 1;
  constant DBG_TL_NUM_INTREG     : integer   := 1;
  constant DBG_TL_INTREG_ERROR   : std_logic := '0';

  -- Define TL op put full data and related encodings.
  constant TL_OP_PUT_FULL_DATA    : std_logic_vector(2 downto 0) := "000";
  constant TL_OP_PUT_PARTIAL_DATA : std_logic_vector(2 downto 0) := "001";
  constant TL_OP_GET              : std_logic_vector(2 downto 0) := "100";
  constant TL_OP_ACCESS_ACK       : std_logic_vector(2 downto 0) := "000";
  constant TL_OP_ACCESS_ACK_DATA  : std_logic_vector(2 downto 0) := "001";

  -- Number of tiles along each axis.
  constant X : integer := 2;
  constant Y : integer := 2;
  constant Z : integer := 2;

  -- Processor count within each tile.
  constant CORES_PER_TILE : integer := 4;

  -- Size the internal fields for addr width.
  constant ADDR_WIDTH : integer := 32;
  constant DATA_WIDTH : integer := 32;

  -- Size the internal fields for CPU addr width.
  constant CPU_ADDR_WIDTH : integer := 32;
  constant CPU_DATA_WIDTH : integer := 32;

  -- Define datareg len.
  constant DATAREG_LEN : integer := 64;

  ------------------------------------------------------------------------------
  -- Types
  ------------------------------------------------------------------------------
  -- Data representation for std logic matrix.

  type std_logic_matrix_t is array (natural range <>) of std_logic_vector;

  -- Data representation for std logic 3array.

  type std_logic_3array_t is array (natural range <>) of std_logic_matrix_t;

  -- Data representation for std logic 4array.

  type std_logic_4array_t is array (natural range <>) of std_logic_3array_t;

  -- Data representation for std logic 5array.

  type std_logic_5array_t is array (natural range <>) of std_logic_4array_t;

  -- Data representation for std logic 6array.

  type std_logic_6array_t is array (natural range <>) of std_logic_5array_t;

  -- Data representation for std logic 7array.

  type std_logic_7array_t is array (natural range <>) of std_logic_6array_t;

  -- Data representation for std logic 8array.

  type std_logic_8array_t is array (natural range <>) of std_logic_7array_t;

  -- Data representation for std logic 9array.

  type std_logic_9array_t is array (natural range <>) of std_logic_8array_t;

  -- Data representation for xy std logic.

  type xy_std_logic_t is array (natural range <>, natural range <>) of std_logic;

  -- Data representation for xy std logic vector.

  type xy_std_logic_vector_t is array (natural range <>, natural range <>) of std_logic_vector;

  -- Data representation for xy std logic matrix.

  type xy_std_logic_matrix_t is array (natural range <>, natural range <>) of std_logic_matrix_t;

  -- Data representation for xy std logic 3array.

  type xy_std_logic_3array_t is array (natural range <>, natural range <>) of std_logic_3array_t;

  -- Data representation for xy std logic 4array.

  type xy_std_logic_4array_t is array (natural range <>, natural range <>) of std_logic_4array_t;

  -- Data representation for xy std logic 5array.

  type xy_std_logic_5array_t is array (natural range <>, natural range <>) of std_logic_5array_t;

  -- Data representation for xy std logic 6array.

  type xy_std_logic_6array_t is array (natural range <>, natural range <>) of std_logic_6array_t;

  -- Data representation for xy std logic 7array.

  type xy_std_logic_7array_t is array (natural range <>, natural range <>) of std_logic_7array_t;

  -- Data representation for xy std logic 8array.

  type xy_std_logic_8array_t is array (natural range <>, natural range <>) of std_logic_8array_t;

  -- Data representation for xy std logic 9array.

  type xy_std_logic_9array_t is array (natural range <>, natural range <>) of std_logic_9array_t;

  -- Data representation for xyz std logic.

  type xyz_std_logic_t is array (natural range <>, natural range <>, natural range <>) of std_logic;

  -- Data representation for xyz std logic vector.

  type xyz_std_logic_vector_t is array (natural range <>, natural range <>, natural range <>) of std_logic_vector;

  -- Data representation for xyz std logic matrix.

  type xyz_std_logic_matrix_t is array (natural range <>, natural range <>, natural range <>) of std_logic_matrix_t;

  -- Data representation for xyz std logic 3array.

  type xyz_std_logic_3array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_3array_t;

  -- Data representation for xyz std logic 4array.

  type xyz_std_logic_4array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_4array_t;

  -- Data representation for xyz std logic 5array.

  type xyz_std_logic_5array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_5array_t;

  -- Data representation for xyz std logic 6array.

  type xyz_std_logic_6array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_6array_t;

  -- Data representation for xyz std logic 7array.

  type xyz_std_logic_7array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_7array_t;

  -- Data representation for xyz std logic 8array.

  type xyz_std_logic_8array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_8array_t;

  -- Data representation for xyz std logic 9array.

  type xyz_std_logic_9array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_9array_t;

  -- Compute the to stdlogic result.

  function to_stdlogic (
    -- Input to the logic conversion.
    input        : boolean
  ) return std_logic;
  -- Compute the reduce or result.

  function reduce_or (
    -- Vector to reduce to a single logic value.
    reduce_or_in   : std_logic_vector
  ) return std_logic;
  -- Compute the reduce nor result.

  function reduce_nor (
    -- Vector to reduce to a single logic value.
    reduce_nor_in : std_logic_vector
  ) return std_logic;
  -- Compute the reduce and result.

  function reduce_and (
    -- Vector to reduce to a single logic value.
    reduce_and_in : std_logic_vector
  ) return std_logic;
  -- Compute the reduce nand result.

  function reduce_nand (
    -- Vector to reduce to a single logic value.
    reduce_nand_in : std_logic_vector
  ) return std_logic;

end peripheral_dbg_pu_riscv_pkg;

package body peripheral_dbg_pu_riscv_pkg is

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------
  -- Return the ceiling of the base-two logarithm.

  function clog2 (
    -- Integer input to the calculation.
    n : natural
  ) return natural is

    -- Accumulate the return value.
    variable res : natural := 0;
    variable val : natural := n;

  begin

    if val <= 1 then
      return 0;
    end if;

    val := val - 1;

    while val > 0 loop

      res := res + 1;
      val := val / 2;

    end loop;

    return res;

  end function clog2;

  -- Compute the to stdlogic result.

  function to_stdlogic (
    -- Input to the logic conversion.
    input : boolean
  ) return std_logic is
  begin

    if input then
      return('1');
    else
      return('0');
    end if;

  end function to_stdlogic;

  -- Compute the reduce or result.

  function reduce_or (
    -- Vector to reduce to a single logic value.
    reduce_or_in : std_logic_vector
  ) return std_logic is

    -- Accumulate the bitwise reduction.
    variable reduce_or_out : std_logic := '0';

  begin

    for i in reduce_or_in'range loop

      reduce_or_out := reduce_or_out or reduce_or_in(i);

    end loop;

    return reduce_or_out;

  end reduce_or;

  -- Compute the reduce nor result.

  function reduce_nor (
    -- Vector to reduce to a single logic value.
    reduce_nor_in : std_logic_vector
  ) return std_logic is
  begin

    return not reduce_or(reduce_nor_in);

  end reduce_nor;

  -- Compute the reduce and result.

  function reduce_and (
    -- Vector to reduce to a single logic value.
    reduce_and_in : std_logic_vector
  ) return std_logic is

    -- Accumulate the bitwise reduction.
    variable reduce_and_out : std_logic := '1';

  begin

    for i in reduce_and_in'range loop

      reduce_and_out := reduce_and_out and reduce_and_in(i);

    end loop;

    return reduce_and_out;

  end reduce_and;

  -- Compute the reduce nand result.

  function reduce_nand (
    -- Vector to reduce to a single logic value.
    reduce_nand_in : std_logic_vector
  ) return std_logic is
  begin

    return not reduce_and(reduce_nand_in);

  end reduce_nand;

end peripheral_dbg_pu_riscv_pkg;
