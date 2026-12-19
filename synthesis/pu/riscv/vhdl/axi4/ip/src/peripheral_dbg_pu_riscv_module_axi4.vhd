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
--              AMBA4 AXI4 Bus Interface                        --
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

entity peripheral_dbg_pu_riscv_module_axi4 is
  generic (
    ADDR_WIDTH      : integer := 32;
    DATA_WIDTH      : integer := 32;
    DBG_DATAREG_LEN : integer := 64
  );
  port (
    -- JTAG signals
    tck_i           : in  std_logic;
    module_tdo_o    : out std_logic;
    tdi_i           : in  std_logic;

    -- TAP states
    tlr_i           : in  std_logic;
    capture_dr_i    : in  std_logic;
    shift_dr_i      : in  std_logic;
    update_dr_i     : in  std_logic;

    data_register_i : in  std_logic_vector(DBG_DATAREG_LEN-1 downto 0);
    module_select_i : in  std_logic;
    top_inhibit_o   : out std_logic;

    -- AMBA4 AXI4 Bus Interface master
    ACLK             : in  std_logic;
    ARESETn          : in  std_logic;
    AWID             : out std_logic_vector(3 downto 0);
    AWADDR           : out std_logic_vector(ADDR_WIDTH-1 downto 0);
    AWLEN            : out std_logic_vector(7 downto 0);
    AWSIZE           : out std_logic_vector(2 downto 0);
    AWBURST          : out std_logic_vector(1 downto 0);
    AWLOCK           : out std_logic;
    AWCACHE          : out std_logic_vector(3 downto 0);
    AWPROT           : out std_logic_vector(2 downto 0);
    AWQOS            : out std_logic_vector(3 downto 0);
    AWVALID          : out std_logic;
    AWREADY          : in  std_logic;
    WDATA            : out std_logic_vector(DATA_WIDTH-1 downto 0);
    WSTRB            : out std_logic_vector(DATA_WIDTH/8-1 downto 0);
    WLAST            : out std_logic;
    WVALID           : out std_logic;
    WREADY           : in  std_logic;
    BID              : in  std_logic_vector(3 downto 0);
    BRESP            : in  std_logic_vector(1 downto 0);
    BVALID           : in  std_logic;
    BREADY           : out std_logic;
    ARID             : out std_logic_vector(3 downto 0);
    ARADDR           : out std_logic_vector(ADDR_WIDTH-1 downto 0);
    ARLEN            : out std_logic_vector(7 downto 0);
    ARSIZE           : out std_logic_vector(2 downto 0);
    ARBURST          : out std_logic_vector(1 downto 0);
    ARLOCK           : out std_logic;
    ARCACHE          : out std_logic_vector(3 downto 0);
    ARPROT           : out std_logic_vector(2 downto 0);
    ARQOS            : out std_logic_vector(3 downto 0);
    ARVALID          : out std_logic;
    ARREADY          : in  std_logic;
    RID              : in  std_logic_vector(3 downto 0);
    RDATA            : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    RRESP            : in  std_logic_vector(1 downto 0);
    RLAST            : in  std_logic;
    RVALID           : in  std_logic;
    RREADY           : out std_logic
  );
end entity peripheral_dbg_pu_riscv_module_axi4;

architecture rtl of peripheral_dbg_pu_riscv_module_axi4 is

  component peripheral_dbg_pu_riscv_bus_module_core is
    generic (
      ADDR_WIDTH  : integer := 32;
      DATA_WIDTH  : integer := 32;
      DATAREG_LEN : integer := 64
    );
    port (
      dbg_clk       : in  std_logic;
      dbg_rst       : in  std_logic;
      dbg_tdi       : in  std_logic;
      dbg_tdo       : out std_logic;
      capture_dr_i  : in  std_logic;
      shift_dr_i    : in  std_logic;
      update_dr_i   : in  std_logic;
      data_register : in  std_logic_vector(DATAREG_LEN-1 downto 0);
      module_select : in  std_logic;
      inhibit       : out std_logic;
      biu_clk       : out std_logic;
      biu_rst       : out std_logic;
      biu_di        : out std_logic_vector(DATA_WIDTH-1 downto 0);
      biu_do        : in  std_logic_vector(DATA_WIDTH-1 downto 0);
      biu_addr      : out std_logic_vector(ADDR_WIDTH-1 downto 0);
      biu_strb      : out std_logic;
      biu_rw        : out std_logic;
      biu_rdy       : in  std_logic;
      biu_err       : in  std_logic;
      biu_word_size : out std_logic_vector(3 downto 0)
    );
  end component;

  component peripheral_dbg_pu_riscv_axi4_biu is
    generic (
      LITTLE_ENDIAN : std_logic := '1';
      ADDR_WIDTH    : integer   := 32;
      DATA_WIDTH    : integer   := 32
    );
    port (
      biu_clk       : in  std_logic;
      biu_rst       : in  std_logic;
      biu_di        : in  std_logic_vector(DATA_WIDTH-1 downto 0);
      biu_do        : out std_logic_vector(DATA_WIDTH-1 downto 0);
      biu_addr      : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
      biu_strb      : in  std_logic;
      biu_rw        : in  std_logic;
      biu_rdy       : out std_logic;
      biu_err       : out std_logic;
      biu_word_size : in  std_logic_vector(3 downto 0);
      ACLK             : in  std_logic;
      ARESETn          : in  std_logic;
      AWID             : out std_logic_vector(3 downto 0);
      AWADDR           : out std_logic_vector(ADDR_WIDTH-1 downto 0);
      AWLEN            : out std_logic_vector(7 downto 0);
      AWSIZE           : out std_logic_vector(2 downto 0);
      AWBURST          : out std_logic_vector(1 downto 0);
      AWLOCK           : out std_logic;
      AWCACHE          : out std_logic_vector(3 downto 0);
      AWPROT           : out std_logic_vector(2 downto 0);
      AWQOS            : out std_logic_vector(3 downto 0);
      AWVALID          : out std_logic;
      AWREADY          : in  std_logic;
      WDATA            : out std_logic_vector(DATA_WIDTH-1 downto 0);
      WSTRB            : out std_logic_vector(DATA_WIDTH/8-1 downto 0);
      WLAST            : out std_logic;
      WVALID           : out std_logic;
      WREADY           : in  std_logic;
      BID              : in  std_logic_vector(3 downto 0);
      BRESP            : in  std_logic_vector(1 downto 0);
      BVALID           : in  std_logic;
      BREADY           : out std_logic;
      ARID             : out std_logic_vector(3 downto 0);
      ARADDR           : out std_logic_vector(ADDR_WIDTH-1 downto 0);
      ARLEN            : out std_logic_vector(7 downto 0);
      ARSIZE           : out std_logic_vector(2 downto 0);
      ARBURST          : out std_logic_vector(1 downto 0);
      ARLOCK           : out std_logic;
      ARCACHE          : out std_logic_vector(3 downto 0);
      ARPROT           : out std_logic_vector(2 downto 0);
      ARQOS            : out std_logic_vector(3 downto 0);
      ARVALID          : out std_logic;
      ARREADY          : in  std_logic;
      RID              : in  std_logic_vector(3 downto 0);
      RDATA            : in  std_logic_vector(DATA_WIDTH-1 downto 0);
      RRESP            : in  std_logic_vector(1 downto 0);
      RLAST            : in  std_logic;
      RVALID           : in  std_logic;
      RREADY           : out std_logic
    );
  end component;

  signal biu_clk       : std_logic;
  signal biu_rst       : std_logic;
  signal biu_do        : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal biu_di        : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal biu_addr      : std_logic_vector(ADDR_WIDTH-1 downto 0);
  signal biu_strb      : std_logic;
  signal biu_rw        : std_logic;
  signal biu_rdy       : std_logic;
  signal biu_err       : std_logic;
  signal biu_word_size : std_logic_vector(3 downto 0);

begin

  bus_module_core_inst : peripheral_dbg_pu_riscv_bus_module_core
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

  axi4_biu_i : peripheral_dbg_pu_riscv_axi4_biu
    generic map (
      LITTLE_ENDIAN => '1',
      ADDR_WIDTH    => ADDR_WIDTH,
      DATA_WIDTH    => DATA_WIDTH
    )
    port map (
      biu_clk       => biu_clk,
      biu_rst       => biu_rst,
      biu_di        => biu_di,
      biu_do        => biu_do,
      biu_addr      => biu_addr,
      biu_strb      => biu_strb,
      biu_rw        => biu_rw,
      biu_rdy       => biu_rdy,
      biu_err       => biu_err,
      biu_word_size => biu_word_size,
      ACLK             => ACLK,
      ARESETn          => ARESETn,
      AWID             => AWID,
      AWADDR           => AWADDR,
      AWLEN            => AWLEN,
      AWSIZE           => AWSIZE,
      AWBURST          => AWBURST,
      AWLOCK           => AWLOCK,
      AWCACHE          => AWCACHE,
      AWPROT           => AWPROT,
      AWQOS            => AWQOS,
      AWVALID          => AWVALID,
      AWREADY          => AWREADY,
      WDATA            => WDATA,
      WSTRB            => WSTRB,
      WLAST            => WLAST,
      WVALID           => WVALID,
      WREADY           => WREADY,
      BID              => BID,
      BRESP            => BRESP,
      BVALID           => BVALID,
      BREADY           => BREADY,
      ARID             => ARID,
      ARADDR           => ARADDR,
      ARLEN            => ARLEN,
      ARSIZE           => ARSIZE,
      ARBURST          => ARBURST,
      ARLOCK           => ARLOCK,
      ARCACHE          => ARCACHE,
      ARPROT           => ARPROT,
      ARQOS            => ARQOS,
      ARVALID          => ARVALID,
      ARREADY          => ARREADY,
      RID              => RID,
      RDATA            => RDATA,
      RRESP            => RRESP,
      RLAST            => RLAST,
      RVALID           => RVALID,
      RREADY           => RREADY
    );

end architecture rtl;
