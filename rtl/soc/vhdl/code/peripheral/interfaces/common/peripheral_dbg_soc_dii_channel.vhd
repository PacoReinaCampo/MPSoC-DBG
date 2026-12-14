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
--   Wei Song <ws327@cam.ac.uk>
--   Stefan Wallentowitz <stefan@wallentowitz.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
use ieee.std_logic_1164.all;

package peripheral_dbg_soc_dii_channel is

  type dii_flit is record
    valid : std_logic;
    last  : std_logic;
    data  : std_logic_vector(15 downto 0);
  end record;

  type dii_flit_vector is array (natural range <>) of dii_flit;

  constant DII_FLIT_ZERO : dii_flit := (
    valid => '0',
    last  => '0',
    data  => (others => '0')
  );

  function dii_flit_assemble (
    m_valid : std_logic;
    m_last  : std_logic;
    m_data  : std_logic_vector(15 downto 0)
  ) return dii_flit;

end package peripheral_dbg_soc_dii_channel;

package body peripheral_dbg_soc_dii_channel is

  function dii_flit_assemble (
    m_valid : std_logic;
    m_last  : std_logic;
    m_data  : std_logic_vector(15 downto 0)
  ) return dii_flit is
    variable res : dii_flit;
  begin
    res.valid := m_valid;
    res.last  := m_last;
    res.data  := m_data;
    return res;
  end function;

end package body peripheral_dbg_soc_dii_channel;
