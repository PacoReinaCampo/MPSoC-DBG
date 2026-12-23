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

-- Connect processor and debug access to the shared bus.

entity peripheral_dbg_soc_mam_adapter_bb is
  generic (
    -- Bus dimensions and selection of the debug access path.
    AW        : integer := 32;
    DW        : integer := 32;
    USE_DEBUG : integer := 1
  );
  port (
    -- Clock and reset connections for the transfer logic.
    bb_in_clk_i  : in    std_logic;
    bb_in_rst_i  : in    std_logic;
    bb_in_addr_i : in    std_logic_vector(AW - 1 downto 0);
    bb_in_din_i  : in    std_logic_vector(DW - 1 downto 0);
    bb_in_en_i   : in    std_logic;
    bb_in_we_i   : in    std_logic_vector(DW / 8 - 1 downto 0);
    bb_in_dout_o : out   std_logic_vector(DW - 1 downto 0);

    -- Clock and reset connections for the transfer logic.
    bb_out_clk_i  : out   std_logic;
    bb_out_rst_i  : out   std_logic;
    bb_out_addr_i : out   std_logic_vector(AW - 1 downto 0);
    bb_out_din_i  : out   std_logic_vector(DW - 1 downto 0);
    bb_out_en_i   : out   std_logic;
    bb_out_we_i   : out   std_logic_vector(DW / 8 - 1 downto 0);
    bb_out_dout_o : in    std_logic_vector(DW - 1 downto 0);

    -- Interface connections for bb_mam_addr_o through bb_mam_dout_i.
    bb_mam_addr_o : in    std_logic_vector(AW - 1 downto 0);
    bb_mam_din_o  : in    std_logic_vector(DW - 1 downto 0);
    bb_mam_en_o   : in    std_logic;
    bb_mam_we_o   : in    std_logic_vector(DW / 8 - 1 downto 0);
    bb_mam_dout_i : out   std_logic_vector(DW - 1 downto 0)
  );
end entity peripheral_dbg_soc_mam_adapter_bb;

-- Implement the soc mam adapter bb datapath and control.

architecture rtl of peripheral_dbg_soc_mam_adapter_bb is

begin

  bb_out_clk_i <= bb_in_clk_i;
  bb_out_rst_i <= bb_in_rst_i;

  -- Share the target bus with the memory access module.

  gen_dbg : if USE_DEBUG = 1 generate
    -- Internal signals for addr_is_cpu.
    signal addr_is_cpu : std_logic;

  begin
    addr_is_cpu <= not bb_mam_en_o;

    bb_out_addr_i <= bb_in_addr_i when addr_is_cpu = '1' else bb_mam_addr_o;
    bb_out_din_i  <= bb_in_din_i when addr_is_cpu = '1' else bb_mam_din_o;
    bb_out_en_i   <= bb_in_en_i when addr_is_cpu = '1' else bb_mam_en_o;
    bb_out_we_i   <= bb_in_we_i when addr_is_cpu = '1' else bb_mam_we_o;

    bb_in_dout_o  <= bb_out_dout_o when addr_is_cpu = '1' else (others => '0');
    bb_mam_dout_i <= bb_out_dout_o when addr_is_cpu = '0' else (others => '0');
  end generate gen_dbg;

  -- Route processor requests directly to the target.

  gen_bypass : if USE_DEBUG /= 1 generate
    bb_out_addr_i <= bb_in_addr_i;
    bb_out_din_i  <= bb_in_din_i;
    bb_out_en_i   <= bb_in_en_i;
    bb_out_we_i   <= bb_in_we_i;

    bb_in_dout_o  <= bb_out_dout_o;
    bb_mam_dout_i <= (others => '0');
  end generate gen_bypass;

end architecture rtl;
