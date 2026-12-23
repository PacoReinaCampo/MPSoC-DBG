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
  use work.peripheral_dbg_pu_riscv_pkg.all;

-- Decode serial commands and control debug transfers.

entity peripheral_dbg_pu_riscv_module_tl is
  generic (
    -- Address width and transfer field sizes in bits.
    ADDR_WIDTH      : integer := 32;
    DATA_WIDTH      : integer := 32;
    DBG_DATAREG_LEN : integer := 64
  );
  port (
    -- JTAG signals
    tck_i        : in    std_logic;
    module_tdo_o : out   std_logic;
    tdi_i        : in    std_logic;

    -- TAP states
    tlr_i        : in    std_logic;
    capture_dr_i : in    std_logic;
    shift_dr_i   : in    std_logic;
    update_dr_i  : in    std_logic;

    -- Shared scan data and control for the selected debug chain.
    data_register_i : in    std_logic_vector(DBG_DATAREG_LEN - 1 downto 0);
    module_select_i : in    std_logic;
    top_inhibit_o   : out   std_logic;

    -- TileLink Bus Interface master
    tl_clk_i       : in    std_logic;
    tl_rst_i       : in    std_logic;
    tl_a_opcode_o  : out   std_logic_vector(2 downto 0);
    tl_a_param_o   : out   std_logic_vector(2 downto 0);
    tl_a_size_o    : out   std_logic_vector(2 downto 0);
    tl_a_source_o  : out   std_logic_vector(3 downto 0);
    tl_a_address_o : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    tl_a_mask_o    : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
    tl_a_data_o    : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    tl_a_corrupt_o : out   std_logic;
    tl_a_valid_o   : out   std_logic;
    tl_a_ready_i   : in    std_logic;
    tl_d_opcode_i  : in    std_logic_vector(2 downto 0);
    tl_d_param_i   : in    std_logic_vector(1 downto 0);
    tl_d_size_i    : in    std_logic_vector(2 downto 0);
    tl_d_source_i  : in    std_logic_vector(3 downto 0);
    tl_d_sink_i    : in    std_logic;
    tl_d_denied_i  : in    std_logic;
    tl_d_data_i    : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    tl_d_corrupt_i : in    std_logic;
    tl_d_valid_i   : in    std_logic;
    tl_d_ready_o   : out   std_logic
  );
end entity peripheral_dbg_pu_riscv_module_tl;

-- Implement the riscv module TL datapath and control.

architecture rtl of peripheral_dbg_pu_riscv_module_tl is

  component peripheral_dbg_pu_riscv_bus_module_core is
    generic (
      -- Address width and transfer field sizes in bits.
      ADDR_WIDTH  : integer := 32;
      DATA_WIDTH  : integer := 32;
      DATAREG_LEN : integer := 64
    );
    port (
      -- Clock and reset connections for the transfer logic.
      dbg_clk       : in    std_logic;
      dbg_rst       : in    std_logic;
      dbg_tdi       : in    std_logic;
      dbg_tdo       : out   std_logic;
      capture_dr_i  : in    std_logic;
      shift_dr_i    : in    std_logic;
      update_dr_i   : in    std_logic;
      data_register : in    std_logic_vector(DATAREG_LEN - 1 downto 0);
      module_select : in    std_logic;
      inhibit       : out   std_logic;
      biu_clk       : out   std_logic;
      biu_rst       : out   std_logic;
      biu_di        : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
      biu_do        : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
      biu_addr      : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
      biu_strb      : out   std_logic;
      biu_rw        : out   std_logic;
      biu_rdy       : in    std_logic;
      biu_err       : in    std_logic;
      biu_word_size : out   std_logic_vector(3 downto 0)
    );
  end component;

  component peripheral_dbg_pu_riscv_tl_biu is
    generic (
      -- Byte order and bus widths for aligning debug transfers.
      LITTLE_ENDIAN : std_logic := '1';
      ADDR_WIDTH    : integer   := 32;
      DATA_WIDTH    : integer   := 32
    );
    port (
      -- Clock and reset connections for the transfer logic.
      biu_clk        : in    std_logic;
      biu_rst        : in    std_logic;
      biu_di         : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
      biu_do         : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
      biu_addr       : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
      biu_strb       : in    std_logic;
      biu_rw         : in    std_logic;
      biu_rdy        : out   std_logic;
      biu_err        : out   std_logic;
      biu_word_size  : in    std_logic_vector(3 downto 0);
      tl_clk_i       : in    std_logic;
      tl_rst_i       : in    std_logic;
      tl_a_opcode_o  : out   std_logic_vector(2 downto 0);
      tl_a_param_o   : out   std_logic_vector(2 downto 0);
      tl_a_size_o    : out   std_logic_vector(2 downto 0);
      tl_a_source_o  : out   std_logic_vector(3 downto 0);
      tl_a_address_o : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
      tl_a_mask_o    : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
      tl_a_data_o    : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
      tl_a_corrupt_o : out   std_logic;
      tl_a_valid_o   : out   std_logic;
      tl_a_ready_i   : in    std_logic;
      tl_d_opcode_i  : in    std_logic_vector(2 downto 0);
      tl_d_param_i   : in    std_logic_vector(1 downto 0);
      tl_d_size_i    : in    std_logic_vector(2 downto 0);
      tl_d_source_i  : in    std_logic_vector(3 downto 0);
      tl_d_sink_i    : in    std_logic;
      tl_d_denied_i  : in    std_logic;
      tl_d_data_i    : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
      tl_d_corrupt_i : in    std_logic;
      tl_d_valid_i   : in    std_logic;
      tl_d_ready_o   : out   std_logic
    );
  end component;

  -- Clock and reset connections for the transfer logic.
  signal biu_clk       : std_logic;
  signal biu_rst       : std_logic;
  signal biu_do        : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal biu_di        : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal biu_addr      : std_logic_vector(ADDR_WIDTH - 1 downto 0);
  signal biu_strb      : std_logic;
  signal biu_rw        : std_logic;
  signal biu_rdy       : std_logic;
  signal biu_err       : std_logic;
  signal biu_word_size : std_logic_vector(3 downto 0);

begin

  -- Connect the bus module core interface.
  u_bus_module_core : peripheral_dbg_pu_riscv_bus_module_core
    generic map (
      ADDR_WIDTH  => ADDR_WIDTH,
      DATA_WIDTH  => DATA_WIDTH,
      DATAREG_LEN => DBG_DATAREG_LEN
    )
    port map (
      dbg_rst       => tlr_i,
      dbg_clk       => tck_i,
      dbg_tdi       => tdi_i,
      dbg_tdo       => module_tdo_o,
      capture_dr_i  => capture_dr_i,
      shift_dr_i    => shift_dr_i,
      update_dr_i   => update_dr_i,
      data_register => data_register_i,
      module_select => module_select_i,
      inhibit       => top_inhibit_o,
      biu_clk       => biu_clk,
      biu_rst       => biu_rst,
      biu_di        => biu_di,
      biu_do        => biu_do,
      biu_addr      => biu_addr,
      biu_strb      => biu_strb,
      biu_rw        => biu_rw,
      biu_rdy       => biu_rdy,
      biu_err       => biu_err,
      biu_word_size => biu_word_size
    );

  -- Connect the TL BIU interface.
  u_tl_biu : peripheral_dbg_pu_riscv_tl_biu
    generic map (
      LITTLE_ENDIAN => '1',
      ADDR_WIDTH    => ADDR_WIDTH,
      DATA_WIDTH    => DATA_WIDTH
    )
    port map (
      biu_clk        => biu_clk,
      biu_rst        => biu_rst,
      biu_di         => biu_di,
      biu_do         => biu_do,
      biu_addr       => biu_addr,
      biu_strb       => biu_strb,
      biu_rw         => biu_rw,
      biu_rdy        => biu_rdy,
      biu_err        => biu_err,
      biu_word_size  => biu_word_size,
      tl_clk_i       => tl_clk_i,
      tl_rst_i       => tl_rst_i,
      tl_a_opcode_o  => tl_a_opcode_o,
      tl_a_param_o   => tl_a_param_o,
      tl_a_size_o    => tl_a_size_o,
      tl_a_source_o  => tl_a_source_o,
      tl_a_address_o => tl_a_address_o,
      tl_a_mask_o    => tl_a_mask_o,
      tl_a_data_o    => tl_a_data_o,
      tl_a_corrupt_o => tl_a_corrupt_o,
      tl_a_valid_o   => tl_a_valid_o,
      tl_a_ready_i   => tl_a_ready_i,
      tl_d_opcode_i  => tl_d_opcode_i,
      tl_d_param_i   => tl_d_param_i,
      tl_d_size_i    => tl_d_size_i,
      tl_d_source_i  => tl_d_source_i,
      tl_d_sink_i    => tl_d_sink_i,
      tl_d_denied_i  => tl_d_denied_i,
      tl_d_data_i    => tl_d_data_i,
      tl_d_corrupt_i => tl_d_corrupt_i,
      tl_d_valid_i   => tl_d_valid_i,
      tl_d_ready_o   => tl_d_ready_o
    );

end architecture rtl;
