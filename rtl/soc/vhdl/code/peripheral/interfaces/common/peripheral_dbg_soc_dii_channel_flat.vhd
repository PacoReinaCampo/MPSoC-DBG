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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Share soc DII channel flat definitions across design units.
package peripheral_dbg_soc_dii_channel_flat_pkg is

  -- Data representation for DII channel flat rec.

  type dii_channel_flat_rec_t is record
    -- Flow control and payload for the transfer handshake.
    data  : std_logic_vector(15 downto 0);
    first : std_logic;
    last  : std_logic;
    valid : std_logic;
    ready : std_logic;
  end record;

  -- Data representation for DII channel flat vector.

  type dii_channel_flat_vector_t is array (natural range <>) of dii_channel_flat_rec_t;

  -- Compute the DII to flat result.

  function dii_to_flat (
    -- Flit fields for interface conversion.
    f : dii_flit_t;
    rdy : std_logic := '0'
  ) return dii_channel_flat_rec_t;
  -- Compute the flat to DII result.

  function flat_to_dii (
    -- Flit fields for interface conversion.
    f : dii_channel_flat_rec_t
  ) return dii_flit_t;

end package peripheral_dbg_soc_dii_channel_flat_pkg;

package body peripheral_dbg_soc_dii_channel_flat_pkg is

  -- Compute the DII to flat result.

  function dii_to_flat (
    -- Flit fields for interface conversion.
    f : dii_flit_t;
    rdy : std_logic := '0'
  ) return dii_channel_flat_rec_t is

    -- Accumulate the return value.
    variable res : dii_channel_flat_rec_t;

  begin

    res.data  := f.data;
    res.first := '0';
    res.last  := f.last;
    res.valid := f.valid;
    res.ready := rdy;
    return res;

  end function;

  -- Compute the flat to DII result.

  function flat_to_dii (
    -- Flit fields for interface conversion.
    f : dii_channel_flat_rec_t
  ) return dii_flit_t is

    -- Accumulate the return value.
    variable res : dii_flit_t;

  begin

    res.data  := f.data;
    res.last  := f.last;
    res.valid := f.valid;
    return res;

  end function;

end package body peripheral_dbg_soc_dii_channel_flat_pkg;
