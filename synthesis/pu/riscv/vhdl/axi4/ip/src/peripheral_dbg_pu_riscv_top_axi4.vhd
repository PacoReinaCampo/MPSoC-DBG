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

entity peripheral_dbg_pu_riscv_top_axi4 is
  generic (
    X              : integer := 2;
    Y              : integer := 2;
    Z              : integer := 2;
    CORES_PER_TILE : integer := 1;
    ADDR_WIDTH     : integer := 32;
    DATA_WIDTH     : integer := 32;
    CPU_ADDR_WIDTH : integer := 32;
    CPU_DATA_WIDTH : integer := 32;
    DATAREG_LEN    : integer := 64
  );
  port (
    -- JTAG signals
    tck_i          : in  std_logic;
    tdi_i          : in  std_logic;
    tdo_o          : out std_logic;

    -- TAP states
    tlr_i          : in  std_logic;
    shift_dr_i     : in  std_logic;
    pause_dr_i     : in  std_logic;
    update_dr_i    : in  std_logic;
    capture_dr_i   : in  std_logic;

    -- Instructions
    debug_select_i : in  std_logic;

    -- AMBA4 AXI4 Bus Interface Master Interface
    ACLK             : in  std_logic;
    ARESETn          : in  std_logic;
    dbg_AWID         : out std_logic_vector(3 downto 0);
    dbg_AWADDR       : out std_logic_vector(ADDR_WIDTH-1 downto 0);
    dbg_AWLEN        : out std_logic_vector(7 downto 0);
    dbg_AWSIZE       : out std_logic_vector(2 downto 0);
    dbg_AWBURST      : out std_logic_vector(1 downto 0);
    dbg_AWLOCK       : out std_logic;
    dbg_AWCACHE      : out std_logic_vector(3 downto 0);
    dbg_AWPROT       : out std_logic_vector(2 downto 0);
    dbg_AWQOS        : out std_logic_vector(3 downto 0);
    dbg_AWVALID      : out std_logic;
    dbg_AWREADY      : in  std_logic;
    dbg_WDATA        : out std_logic_vector(DATA_WIDTH-1 downto 0);
    dbg_WSTRB        : out std_logic_vector(DATA_WIDTH/8-1 downto 0);
    dbg_WLAST        : out std_logic;
    dbg_WVALID       : out std_logic;
    dbg_WREADY       : in  std_logic;
    dbg_BID          : in  std_logic_vector(3 downto 0);
    dbg_BRESP        : in  std_logic_vector(1 downto 0);
    dbg_BVALID       : in  std_logic;
    dbg_BREADY       : out std_logic;
    dbg_ARID         : out std_logic_vector(3 downto 0);
    dbg_ARADDR       : out std_logic_vector(ADDR_WIDTH-1 downto 0);
    dbg_ARLEN        : out std_logic_vector(7 downto 0);
    dbg_ARSIZE       : out std_logic_vector(2 downto 0);
    dbg_ARBURST      : out std_logic_vector(1 downto 0);
    dbg_ARLOCK       : out std_logic;
    dbg_ARCACHE      : out std_logic_vector(3 downto 0);
    dbg_ARPROT       : out std_logic_vector(2 downto 0);
    dbg_ARQOS        : out std_logic_vector(3 downto 0);
    dbg_ARVALID      : out std_logic;
    dbg_ARREADY      : in  std_logic;
    dbg_RID          : in  std_logic_vector(3 downto 0);
    dbg_RDATA        : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    dbg_RRESP        : in  std_logic_vector(1 downto 0);
    dbg_RLAST        : in  std_logic;
    dbg_RVALID       : in  std_logic;
    dbg_RREADY       : out std_logic;

    -- AMBA4 AXI4 Bus Interface JSP Slave Interface
    jsp_ACLK         : in  std_logic;
    jsp_ARESETn      : in  std_logic;
    jsp_AWID         : in  std_logic_vector(3 downto 0);
    jsp_AWADDR       : in  std_logic_vector(2 downto 0);
    jsp_AWVALID      : in  std_logic;
    jsp_AWREADY      : out std_logic;
    jsp_WDATA        : in  std_logic_vector(7 downto 0);
    jsp_WSTRB        : in  std_logic_vector(0 downto 0);
    jsp_WLAST        : in  std_logic;
    jsp_WVALID       : in  std_logic;
    jsp_WREADY       : out std_logic;
    jsp_BID          : out std_logic_vector(3 downto 0);
    jsp_BRESP        : out std_logic_vector(1 downto 0);
    jsp_BVALID       : out std_logic;
    jsp_BREADY       : in  std_logic;
    jsp_ARID         : in  std_logic_vector(3 downto 0);
    jsp_ARADDR       : in  std_logic_vector(2 downto 0);
    jsp_ARVALID      : in  std_logic;
    jsp_ARREADY      : out std_logic;
    jsp_RID          : out std_logic_vector(3 downto 0);
    jsp_RDATA        : out std_logic_vector(7 downto 0);
    jsp_RRESP        : out std_logic_vector(1 downto 0);
    jsp_RLAST        : out std_logic;
    jsp_RVALID       : out std_logic;
    jsp_RREADY       : in  std_logic;
    int_o            : out std_logic;

    -- CPU/Thread debug ports
    cpu_clk_i      : in  std_logic;
    cpu_rstn_i     : in  std_logic;
    cpu_addr_o     : out xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_ADDR_WIDTH-1 downto 0);
    cpu_data_i     : in  xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_DATA_WIDTH-1 downto 0);
    cpu_data_o     : out xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_DATA_WIDTH-1 downto 0);
    cpu_bp_i       : in  xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
    cpu_stall_o    : out xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
    cpu_stb_o      : out xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
    cpu_we_o       : out xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
    cpu_ack_i      : in  xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)
  );
end entity peripheral_dbg_pu_riscv_top_axi4;

architecture rtl of peripheral_dbg_pu_riscv_top_axi4 is

  component peripheral_dbg_pu_riscv_module_axi4 is
    generic (
      ADDR_WIDTH      : integer := 32;
      DATA_WIDTH      : integer := 32;
      DBG_DATAREG_LEN : integer := 64
    );
    port (
      tck_i           : in  std_logic;
      module_tdo_o    : out std_logic;
      tdi_i           : in  std_logic;
      tlr_i           : in  std_logic;
      capture_dr_i    : in  std_logic;
      shift_dr_i      : in  std_logic;
      update_dr_i     : in  std_logic;
      data_register_i : in  std_logic_vector(DBG_DATAREG_LEN-1 downto 0);
      module_select_i : in  std_logic;
      top_inhibit_o   : out std_logic;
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

  component peripheral_dbg_pu_riscv_module is
    generic (
      X                    : integer := 2;
      Y                    : integer := 2;
      Z                    : integer := 2;
      CORES_PER_TILE       : integer := 1;
      CPU_ADDR_WIDTH       : integer := 32;
      CPU_DATA_WIDTH       : integer := 32;
      DBG_OR1K_DATAREG_LEN : integer := 64
    );
    port (
      tck_i           : in  std_logic;
      module_tdo_o    : out std_logic;
      tdi_i           : in  std_logic;
      tlr_i           : in  std_logic;
      capture_dr_i    : in  std_logic;
      shift_dr_i      : in  std_logic;
      update_dr_i     : in  std_logic;
      data_register_i : in  std_logic_vector(DBG_OR1K_DATAREG_LEN-1 downto 0);
      module_select_i : in  std_logic;
      top_inhibit_o   : out std_logic;
      cpu_clk_i       : in  std_logic;
      cpu_rstn_i      : in  std_logic;
      cpu_addr_o      : out xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_ADDR_WIDTH-1 downto 0);
      cpu_data_i      : in  xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_DATA_WIDTH-1 downto 0);
      cpu_data_o      : out xyz_std_logic_matrix(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)(CPU_DATA_WIDTH-1 downto 0);
      cpu_bp_i        : in  xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
      cpu_stall_o     : out xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
      cpu_stb_o       : out xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
      cpu_we_o        : out xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0);
      cpu_ack_i       : in  xyz_std_logic_vector(X-1 downto 0, Y-1 downto 0, Z-1 downto 0)(CORES_PER_TILE-1 downto 0)
    );
  end component;

  component peripheral_dbg_pu_riscv_jsp_module_axi4 is
    generic (
      DBG_JSP_DATAREG_LEN : integer := 64
    );
    port (
      rst_i           : in  std_logic;
      tck_i           : in  std_logic;
      tdi_i           : in  std_logic;
      module_tdo_o    : out std_logic;
      capture_dr_i    : in  std_logic;
      shift_dr_i      : in  std_logic;
      update_dr_i     : in  std_logic;
      data_register_i : in  std_logic_vector(DBG_JSP_DATAREG_LEN-1 downto 0);
      module_select_i : in  std_logic;
      top_inhibit_o   : out std_logic;
      ACLK             : in  std_logic;
      ARESETn          : in  std_logic;
      AWID             : in  std_logic_vector(3 downto 0);
      AWADDR           : in  std_logic_vector(2 downto 0);
      AWVALID          : in  std_logic;
      AWREADY          : out std_logic;
      WDATA            : in  std_logic_vector(7 downto 0);
      WSTRB            : in  std_logic_vector(0 downto 0);
      WLAST            : in  std_logic;
      WVALID           : in  std_logic;
      WREADY           : out std_logic;
      BID              : out std_logic_vector(3 downto 0);
      BRESP            : out std_logic_vector(1 downto 0);
      BVALID           : out std_logic;
      BREADY           : in  std_logic;
      ARID             : in  std_logic_vector(3 downto 0);
      ARADDR           : in  std_logic_vector(2 downto 0);
      ARVALID          : in  std_logic;
      ARREADY          : out std_logic;
      RID              : out std_logic_vector(3 downto 0);
      RDATA            : out std_logic_vector(7 downto 0);
      RRESP            : out std_logic_vector(1 downto 0);
      RLAST            : out std_logic;
      RVALID           : out std_logic;
      RREADY           : in  std_logic;
      int_o            : out std_logic
    );
  end component;

  signal tdo_busif       : std_logic;
  signal tdo_cpu         : std_logic;
  signal tdo_jsp         : std_logic;
  signal input_shift_reg : std_logic_vector(DBG_TOP_DATAREG_LEN-1 downto 0);
  signal module_id_reg   : std_logic_vector(DBG_TOP_MODULE_ID_LENGTH-1 downto 0);
  signal select_cmd      : std_logic;
  signal module_id_in    : std_logic_vector(DBG_TOP_MODULE_ID_LENGTH-1 downto 0);
  signal module_selects  : std_logic_vector(DBG_TOP_MAX_MODULES-1 downto 0);
  signal select_inhibit  : std_logic;
  signal module_inhibit  : std_logic_vector(DBG_TOP_MAX_MODULES-1 downto 0);

begin

  select_cmd   <= input_shift_reg(DBG_TOP_DATAREG_LEN-1);
  module_id_in <= input_shift_reg(DBG_TOP_DATAREG_LEN-2 downto DBG_TOP_DATAREG_LEN-1-DBG_TOP_MODULE_ID_LENGTH);

  p_mod_id : process (tck_i, tlr_i)
  begin
    if (tlr_i = '1') then
      module_id_reg <= (others => '0');
    elsif rising_edge(tck_i) then
      if (debug_select_i = '1' and select_cmd = '1' and update_dr_i = '1' and select_inhibit = '0') then
        module_id_reg <= module_id_in;
      end if;
    end if;
  end process;

  p_mod_sel : process (module_id_reg)
  begin
    module_selects                                    <= (others => '0');
    module_selects(to_integer(unsigned(module_id_reg))) <= '1';
  end process;

  p_shift : process (tck_i, tlr_i)
  begin
    if (tlr_i = '1') then
      input_shift_reg <= (others => '0');
    elsif rising_edge(tck_i) then
      if (debug_select_i = '1' and shift_dr_i = '1') then
        input_shift_reg <= tdi_i & input_shift_reg(DBG_TOP_DATAREG_LEN-1 downto 1);
      end if;
    end if;
  end process;

  i_dbg_axi4 : peripheral_dbg_pu_riscv_module_axi4
    generic map (
      ADDR_WIDTH      => ADDR_WIDTH,
      DATA_WIDTH      => DATA_WIDTH,
      DBG_DATAREG_LEN => DATAREG_LEN
    )
    port map (
      tck_i           => tck_i,
      module_tdo_o    => tdo_busif,
      tdi_i           => tdi_i,
      tlr_i           => tlr_i,
      capture_dr_i    => capture_dr_i,
      shift_dr_i      => shift_dr_i,
      update_dr_i     => update_dr_i,
      data_register_i => input_shift_reg(DBG_TOP_DATAREG_LEN-1 downto DBG_TOP_DATAREG_LEN-DATAREG_LEN),
      module_select_i => module_selects(DBG_TOP_BUSIF_DEBUG_MODULE),
      top_inhibit_o   => module_inhibit(DBG_TOP_BUSIF_DEBUG_MODULE),
      ACLK             => ACLK,
      ARESETn          => ARESETn,
      AWID             => dbg_AWID,
      AWADDR           => dbg_AWADDR,
      AWLEN            => dbg_AWLEN,
      AWSIZE           => dbg_AWSIZE,
      AWBURST          => dbg_AWBURST,
      AWLOCK           => dbg_AWLOCK,
      AWCACHE          => dbg_AWCACHE,
      AWPROT           => dbg_AWPROT,
      AWQOS            => dbg_AWQOS,
      AWVALID          => dbg_AWVALID,
      AWREADY          => dbg_AWREADY,
      WDATA            => dbg_WDATA,
      WSTRB            => dbg_WSTRB,
      WLAST            => dbg_WLAST,
      WVALID           => dbg_WVALID,
      WREADY           => dbg_WREADY,
      BID              => dbg_BID,
      BRESP            => dbg_BRESP,
      BVALID           => dbg_BVALID,
      BREADY           => dbg_BREADY,
      ARID             => dbg_ARID,
      ARADDR           => dbg_ARADDR,
      ARLEN            => dbg_ARLEN,
      ARSIZE           => dbg_ARSIZE,
      ARBURST          => dbg_ARBURST,
      ARLOCK           => dbg_ARLOCK,
      ARCACHE          => dbg_ARCACHE,
      ARPROT           => dbg_ARPROT,
      ARQOS            => dbg_ARQOS,
      ARVALID          => dbg_ARVALID,
      ARREADY          => dbg_ARREADY,
      RID              => dbg_RID,
      RDATA            => dbg_RDATA,
      RRESP            => dbg_RRESP,
      RLAST            => dbg_RLAST,
      RVALID           => dbg_RVALID,
      RREADY           => dbg_RREADY
    );

  i_dbg_cpu_or1k : peripheral_dbg_pu_riscv_module
    generic map (
      X                    => X,
      Y                    => Y,
      Z                    => Z,
      CORES_PER_TILE       => CORES_PER_TILE,
      CPU_ADDR_WIDTH       => CPU_ADDR_WIDTH,
      CPU_DATA_WIDTH       => CPU_DATA_WIDTH,
      DBG_OR1K_DATAREG_LEN => DBG_OR1K_DATAREG_LEN
    )
    port map (
      tck_i           => tck_i,
      module_tdo_o    => tdo_cpu,
      tdi_i           => tdi_i,
      tlr_i           => tlr_i,
      capture_dr_i    => capture_dr_i,
      shift_dr_i      => shift_dr_i,
      update_dr_i     => update_dr_i,
      data_register_i => input_shift_reg(DBG_TOP_DATAREG_LEN-1 downto DBG_TOP_DATAREG_LEN-DBG_OR1K_DATAREG_LEN),
      module_select_i => module_selects(DBG_TOP_CPU_DEBUG_MODULE),
      top_inhibit_o   => module_inhibit(DBG_TOP_CPU_DEBUG_MODULE),
      cpu_rstn_i      => cpu_rstn_i,
      cpu_clk_i       => cpu_clk_i,
      cpu_addr_o      => cpu_addr_o,
      cpu_data_i      => cpu_data_i,
      cpu_data_o      => cpu_data_o,
      cpu_bp_i        => cpu_bp_i,
      cpu_stall_o     => cpu_stall_o,
      cpu_stb_o       => cpu_stb_o,
      cpu_we_o        => cpu_we_o,
      cpu_ack_i       => cpu_ack_i
    );

  i_dbg_jsp : peripheral_dbg_pu_riscv_jsp_module_axi4
    generic map (
      DBG_JSP_DATAREG_LEN => DBG_JSP_DATAREG_LEN
    )
    port map (
      rst_i           => tlr_i,
      tck_i           => tck_i,
      module_tdo_o    => tdo_jsp,
      tdi_i           => tdi_i,
      capture_dr_i    => capture_dr_i,
      shift_dr_i      => shift_dr_i,
      update_dr_i     => update_dr_i,
      data_register_i => input_shift_reg(DBG_TOP_DATAREG_LEN-1 downto DBG_TOP_DATAREG_LEN-DBG_JSP_DATAREG_LEN),
      module_select_i => module_selects(DBG_TOP_JSP_DEBUG_MODULE),
      top_inhibit_o   => module_inhibit(DBG_TOP_JSP_DEBUG_MODULE),
      ACLK             => jsp_ACLK,
      ARESETn          => jsp_ARESETn,
      AWID             => jsp_AWID,
      AWADDR           => jsp_AWADDR,
      AWVALID          => jsp_AWVALID,
      AWREADY          => jsp_AWREADY,
      WDATA            => jsp_WDATA,
      WSTRB            => jsp_WSTRB,
      WLAST            => jsp_WLAST,
      WVALID           => jsp_WVALID,
      WREADY           => jsp_WREADY,
      BID              => jsp_BID,
      BRESP            => jsp_BRESP,
      BVALID           => jsp_BVALID,
      BREADY           => jsp_BREADY,
      ARID             => jsp_ARID,
      ARADDR           => jsp_ARADDR,
      ARVALID          => jsp_ARVALID,
      ARREADY          => jsp_ARREADY,
      RID              => jsp_RID,
      RDATA            => jsp_RDATA,
      RRESP            => jsp_RRESP,
      RLAST            => jsp_RLAST,
      RVALID           => jsp_RVALID,
      RREADY           => jsp_RREADY,
      int_o            => int_o
    );

  module_inhibit(DBG_TOP_RESERVED_DBG_MODULE) <= '0';
  select_inhibit <= reduce_or(module_inhibit);

  p_tdo_mux : process (module_id_reg, tdo_busif, tdo_cpu, tdo_jsp)
  begin
    case to_integer(unsigned(module_id_reg)) is
      when DBG_TOP_BUSIF_DEBUG_MODULE => tdo_o <= tdo_busif;
      when DBG_TOP_CPU_DEBUG_MODULE   => tdo_o <= tdo_cpu;
      when DBG_TOP_JSP_DEBUG_MODULE   => tdo_o <= tdo_jsp;
      when others                     => tdo_o <= '0';
    end case;
  end process;

end architecture rtl;
