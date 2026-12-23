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

-- Select the active debug chain and route its serial response.

entity peripheral_dbg_pu_riscv_top_axi4 is
  generic (
    -- Tile dimensions, cores per tile and processor interface widths.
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
    tck_i : in    std_logic;
    tdi_i : in    std_logic;
    tdo_o : out   std_logic;

    -- TAP states
    tlr_i        : in    std_logic;
    shift_dr_i   : in    std_logic;
    pause_dr_i   : in    std_logic;
    update_dr_i  : in    std_logic;
    capture_dr_i : in    std_logic;

    -- Instructions
    -- Select the debug data register during a JTAG scan.
    debug_select_i : in    std_logic;

    -- AMBA4 AXI4 Bus Interface Master Interface
    aclk        : in    std_logic;
    areset_n    : in    std_logic;
    dbg_awid    : out   std_logic_vector(3 downto 0);
    dbg_awaddr  : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    dbg_awlen   : out   std_logic_vector(7 downto 0);
    dbg_awsize  : out   std_logic_vector(2 downto 0);
    dbg_awburst : out   std_logic_vector(1 downto 0);
    dbg_awlock  : out   std_logic;
    dbg_awcache : out   std_logic_vector(3 downto 0);
    dbg_awprot  : out   std_logic_vector(2 downto 0);
    dbg_awqos   : out   std_logic_vector(3 downto 0);
    dbg_awvalid : out   std_logic;
    dbg_awready : in    std_logic;
    dbg_wdata   : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    dbg_wstrb   : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
    dbg_wlast   : out   std_logic;
    dbg_wvalid  : out   std_logic;
    dbg_wready  : in    std_logic;
    dbg_bid     : in    std_logic_vector(3 downto 0);
    dbg_bresp   : in    std_logic_vector(1 downto 0);
    dbg_bvalid  : in    std_logic;
    dbg_bready  : out   std_logic;
    dbg_arid    : out   std_logic_vector(3 downto 0);
    dbg_araddr  : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    dbg_arlen   : out   std_logic_vector(7 downto 0);
    dbg_arsize  : out   std_logic_vector(2 downto 0);
    dbg_arburst : out   std_logic_vector(1 downto 0);
    dbg_arlock  : out   std_logic;
    dbg_arcache : out   std_logic_vector(3 downto 0);
    dbg_arprot  : out   std_logic_vector(2 downto 0);
    dbg_arqos   : out   std_logic_vector(3 downto 0);
    dbg_arvalid : out   std_logic;
    dbg_arready : in    std_logic;
    dbg_rid     : in    std_logic_vector(3 downto 0);
    dbg_rdata   : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    dbg_rresp   : in    std_logic_vector(1 downto 0);
    dbg_rlast   : in    std_logic;
    dbg_rvalid  : in    std_logic;
    dbg_rready  : out   std_logic;

    -- AMBA4 AXI4 Bus Interface JSP Slave Interface
    jsp_aclk     : in    std_logic;
    jsp_areset_n : in    std_logic;
    jsp_awid     : in    std_logic_vector(3 downto 0);
    jsp_awaddr   : in    std_logic_vector(2 downto 0);
    jsp_awvalid  : in    std_logic;
    jsp_awready  : out   std_logic;
    jsp_wdata    : in    std_logic_vector(7 downto 0);
    jsp_wstrb    : in    std_logic_vector(0 downto 0);
    jsp_wlast    : in    std_logic;
    jsp_wvalid   : in    std_logic;
    jsp_wready   : out   std_logic;
    jsp_bid      : out   std_logic_vector(3 downto 0);
    jsp_bresp    : out   std_logic_vector(1 downto 0);
    jsp_bvalid   : out   std_logic;
    jsp_bready   : in    std_logic;
    jsp_arid     : in    std_logic_vector(3 downto 0);
    jsp_araddr   : in    std_logic_vector(2 downto 0);
    jsp_arvalid  : in    std_logic;
    jsp_arready  : out   std_logic;
    jsp_rid      : out   std_logic_vector(3 downto 0);
    jsp_rdata    : out   std_logic_vector(7 downto 0);
    jsp_rresp    : out   std_logic_vector(1 downto 0);
    jsp_rlast    : out   std_logic;
    jsp_rvalid   : out   std_logic;
    jsp_rready   : in    std_logic;
    int_o        : out   std_logic;

    -- CPU/Thread debug ports
    cpu_clk_i   : in    std_logic;
    cpu_rstn_i  : in    std_logic;
    cpu_addr_o  : out   xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_ADDR_WIDTH - 1 downto 0);
    cpu_data_i  : in    xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_DATA_WIDTH - 1 downto 0);
    cpu_data_o  : out   xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_DATA_WIDTH - 1 downto 0);
    cpu_bp_i    : in    xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
    cpu_stall_o : out   xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
    cpu_stb_o   : out   xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
    cpu_we_o    : out   xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
    cpu_ack_i   : in    xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)
  );
end entity peripheral_dbg_pu_riscv_top_axi4;

-- Implement the riscv top AXI4 datapath and control.

architecture rtl of peripheral_dbg_pu_riscv_top_axi4 is

  component peripheral_dbg_pu_riscv_module_axi4 is
    generic (
      -- Address width and transfer field sizes in bits.
      ADDR_WIDTH      : integer := 32;
      DATA_WIDTH      : integer := 32;
      DBG_DATAREG_LEN : integer := 64
    );
    port (
      -- Clock and reset connections for the serial debug path.
      tck_i           : in    std_logic;
      module_tdo_o    : out   std_logic;
      tdi_i           : in    std_logic;
      tlr_i           : in    std_logic;
      capture_dr_i    : in    std_logic;
      shift_dr_i      : in    std_logic;
      update_dr_i     : in    std_logic;
      data_register_i : in    std_logic_vector(DBG_DATAREG_LEN - 1 downto 0);
      module_select_i : in    std_logic;
      top_inhibit_o   : out   std_logic;
      aclk            : in    std_logic;
      areset_n        : in    std_logic;
      awid            : out   std_logic_vector(3 downto 0);
      awaddr          : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
      awlen           : out   std_logic_vector(7 downto 0);
      awsize          : out   std_logic_vector(2 downto 0);
      awburst         : out   std_logic_vector(1 downto 0);
      awlock          : out   std_logic;
      awcache         : out   std_logic_vector(3 downto 0);
      awprot          : out   std_logic_vector(2 downto 0);
      awqos           : out   std_logic_vector(3 downto 0);
      awvalid         : out   std_logic;
      awready         : in    std_logic;
      wdata           : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
      wstrb           : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
      wlast           : out   std_logic;
      wvalid          : out   std_logic;
      wready          : in    std_logic;
      bid             : in    std_logic_vector(3 downto 0);
      bresp           : in    std_logic_vector(1 downto 0);
      bvalid          : in    std_logic;
      bready          : out   std_logic;
      arid            : out   std_logic_vector(3 downto 0);
      araddr          : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
      arlen           : out   std_logic_vector(7 downto 0);
      arsize          : out   std_logic_vector(2 downto 0);
      arburst         : out   std_logic_vector(1 downto 0);
      arlock          : out   std_logic;
      arcache         : out   std_logic_vector(3 downto 0);
      arprot          : out   std_logic_vector(2 downto 0);
      arqos           : out   std_logic_vector(3 downto 0);
      arvalid         : out   std_logic;
      arready         : in    std_logic;
      rid             : in    std_logic_vector(3 downto 0);
      rdata           : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
      rresp           : in    std_logic_vector(1 downto 0);
      rlast           : in    std_logic;
      rvalid          : in    std_logic;
      rready          : out   std_logic
    );
  end component;

  component peripheral_dbg_pu_riscv_module is
    generic (
      -- Tile dimensions, cores per tile and processor interface widths.
      X                    : integer := 2;
      Y                    : integer := 2;
      Z                    : integer := 2;
      CORES_PER_TILE       : integer := 1;
      CPU_ADDR_WIDTH       : integer := 32;
      CPU_DATA_WIDTH       : integer := 32;
      DBG_OR1K_DATAREG_LEN : integer := 64
    );
    port (
      -- Clock and reset connections for the serial debug path.
      tck_i           : in    std_logic;
      module_tdo_o    : out   std_logic;
      tdi_i           : in    std_logic;
      tlr_i           : in    std_logic;
      capture_dr_i    : in    std_logic;
      shift_dr_i      : in    std_logic;
      update_dr_i     : in    std_logic;
      data_register_i : in    std_logic_vector(DBG_OR1K_DATAREG_LEN - 1 downto 0);
      module_select_i : in    std_logic;
      top_inhibit_o   : out   std_logic;
      cpu_clk_i       : in    std_logic;
      cpu_rstn_i      : in    std_logic;
      cpu_addr_o      : out   xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_ADDR_WIDTH - 1 downto 0);
      cpu_data_i      : in    xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_DATA_WIDTH - 1 downto 0);
      cpu_data_o      : out   xyz_std_logic_matrix_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)(CPU_DATA_WIDTH - 1 downto 0);
      cpu_bp_i        : in    xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
      cpu_stall_o     : out   xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
      cpu_stb_o       : out   xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
      cpu_we_o        : out   xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0);
      cpu_ack_i       : in    xyz_std_logic_vector_t(X - 1 downto 0, Y - 1 downto 0, Z - 1 downto 0)(CORES_PER_TILE - 1 downto 0)
    );
  end component;

  component peripheral_dbg_pu_riscv_jsp_module_axi4 is
    generic (
      -- Width of the JTAG serial port shift register in bits.
      DBG_JSP_DATAREG_LEN : integer := 64
    );
    port (
      -- Clock and reset connections for the serial debug path.
      rst_i           : in    std_logic;
      tck_i           : in    std_logic;
      tdi_i           : in    std_logic;
      module_tdo_o    : out   std_logic;
      capture_dr_i    : in    std_logic;
      shift_dr_i      : in    std_logic;
      update_dr_i     : in    std_logic;
      data_register_i : in    std_logic_vector(DBG_JSP_DATAREG_LEN - 1 downto 0);
      module_select_i : in    std_logic;
      top_inhibit_o   : out   std_logic;
      aclk            : in    std_logic;
      areset_n        : in    std_logic;
      awid            : in    std_logic_vector(3 downto 0);
      awaddr          : in    std_logic_vector(2 downto 0);
      awvalid         : in    std_logic;
      awready         : out   std_logic;
      wdata           : in    std_logic_vector(7 downto 0);
      wstrb           : in    std_logic_vector(0 downto 0);
      wlast           : in    std_logic;
      wvalid          : in    std_logic;
      wready          : out   std_logic;
      bid             : out   std_logic_vector(3 downto 0);
      bresp           : out   std_logic_vector(1 downto 0);
      bvalid          : out   std_logic;
      bready          : in    std_logic;
      arid            : in    std_logic_vector(3 downto 0);
      araddr          : in    std_logic_vector(2 downto 0);
      arvalid         : in    std_logic;
      arready         : out   std_logic;
      rid             : out   std_logic_vector(3 downto 0);
      rdata           : out   std_logic_vector(7 downto 0);
      rresp           : out   std_logic_vector(1 downto 0);
      rlast           : out   std_logic;
      rvalid          : out   std_logic;
      rready          : in    std_logic;
      int_o           : out   std_logic
    );
  end component;

  -- Serial return paths and control for the enabled debug chains.
  signal tdo_busif       : std_logic;
  signal tdo_cpu         : std_logic;
  signal tdo_jsp         : std_logic;
  signal input_shift_reg : std_logic_vector(DBG_TOP_DATAREG_LEN - 1 downto 0);
  signal module_id_reg   : std_logic_vector(DBG_TOP_MODULE_ID_LENGTH - 1 downto 0);
  signal select_cmd      : std_logic;
  signal module_id_in    : std_logic_vector(DBG_TOP_MODULE_ID_LENGTH - 1 downto 0);
  signal module_selects  : std_logic_vector(DBG_TOP_MAX_MODULES - 1 downto 0);
  signal select_inhibit  : std_logic;
  signal module_inhibit  : std_logic_vector(DBG_TOP_MAX_MODULES - 1 downto 0);

begin

  select_cmd   <= input_shift_reg(DBG_TOP_DATAREG_LEN - 1);
  module_id_in <= input_shift_reg(DBG_TOP_DATAREG_LEN - 2 downto DBG_TOP_DATAREG_LEN - 1 - DBG_TOP_MODULE_ID_LENGTH);

  -- Update module_id_reg on the rising edge of tck_i.
  p_mod_id : process (tck_i, tlr_i)
  begin

    if (tlr_i = '1') then
      module_id_reg <= (others => '0');
    elsif rising_edge(tck_i) then
      if (debug_select_i = '1' and select_cmd = '1' and update_dr_i = '1' and select_inhibit = '0') then
        module_id_reg <= module_id_in;
      end if;
    end if;

  end process p_mod_id;

  -- Compute module_selects from the current inputs.
  p_mod_sel : process (module_id_reg)
  begin

    module_selects                                      <= (others => '0');
    module_selects(to_integer(unsigned(module_id_reg))) <= '1';

  end process p_mod_sel;

  -- Update input_shift_reg on the rising edge of tck_i.
  p_shift : process (tck_i, tlr_i)
  begin

    if (tlr_i = '1') then
      input_shift_reg <= (others => '0');
    elsif rising_edge(tck_i) then
      if (debug_select_i = '1' and shift_dr_i = '1') then
        input_shift_reg <= tdi_i & input_shift_reg(DBG_TOP_DATAREG_LEN - 1 downto 1);
      end if;
    end if;

  end process p_shift;

  -- Connect the DBG AXI4 interface.
  u_dbg_axi4 : peripheral_dbg_pu_riscv_module_axi4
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
      data_register_i => input_shift_reg(DBG_TOP_DATAREG_LEN - 1 downto DBG_TOP_DATAREG_LEN - DATAREG_LEN),
      module_select_i => module_selects(DBG_TOP_BUSIF_DEBUG_MODULE),
      top_inhibit_o   => module_inhibit(DBG_TOP_BUSIF_DEBUG_MODULE),
      aclk            => aclk,
      areset_n        => areset_n,
      awid            => dbg_awid,
      awaddr          => dbg_awaddr,
      awlen           => dbg_awlen,
      awsize          => dbg_awsize,
      awburst         => dbg_awburst,
      awlock          => dbg_awlock,
      awcache         => dbg_awcache,
      awprot          => dbg_awprot,
      awqos           => dbg_awqos,
      awvalid         => dbg_awvalid,
      awready         => dbg_awready,
      wdata           => dbg_wdata,
      wstrb           => dbg_wstrb,
      wlast           => dbg_wlast,
      wvalid          => dbg_wvalid,
      wready          => dbg_wready,
      bid             => dbg_bid,
      bresp           => dbg_bresp,
      bvalid          => dbg_bvalid,
      bready          => dbg_bready,
      arid            => dbg_arid,
      araddr          => dbg_araddr,
      arlen           => dbg_arlen,
      arsize          => dbg_arsize,
      arburst         => dbg_arburst,
      arlock          => dbg_arlock,
      arcache         => dbg_arcache,
      arprot          => dbg_arprot,
      arqos           => dbg_arqos,
      arvalid         => dbg_arvalid,
      arready         => dbg_arready,
      rid             => dbg_rid,
      rdata           => dbg_rdata,
      rresp           => dbg_rresp,
      rlast           => dbg_rlast,
      rvalid          => dbg_rvalid,
      rready          => dbg_rready
    );

  -- Connect the processor debug interface.
  u_dbg_cpu_or1k : peripheral_dbg_pu_riscv_module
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
      data_register_i => input_shift_reg(DBG_TOP_DATAREG_LEN - 1 downto DBG_TOP_DATAREG_LEN - DBG_OR1K_DATAREG_LEN),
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

  -- Connect the serial port debug interface.
  u_dbg_jsp : peripheral_dbg_pu_riscv_jsp_module_axi4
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
      data_register_i => input_shift_reg(DBG_TOP_DATAREG_LEN - 1 downto DBG_TOP_DATAREG_LEN - DBG_JSP_DATAREG_LEN),
      module_select_i => module_selects(DBG_TOP_JSP_DEBUG_MODULE),
      top_inhibit_o   => module_inhibit(DBG_TOP_JSP_DEBUG_MODULE),
      aclk            => jsp_aclk,
      areset_n        => jsp_areset_n,
      awid            => jsp_awid,
      awaddr          => jsp_awaddr,
      awvalid         => jsp_awvalid,
      awready         => jsp_awready,
      wdata           => jsp_wdata,
      wstrb           => jsp_wstrb,
      wlast           => jsp_wlast,
      wvalid          => jsp_wvalid,
      wready          => jsp_wready,
      bid             => jsp_bid,
      bresp           => jsp_bresp,
      bvalid          => jsp_bvalid,
      bready          => jsp_bready,
      arid            => jsp_arid,
      araddr          => jsp_araddr,
      arvalid         => jsp_arvalid,
      arready         => jsp_arready,
      rid             => jsp_rid,
      rdata           => jsp_rdata,
      rresp           => jsp_rresp,
      rlast           => jsp_rlast,
      rvalid          => jsp_rvalid,
      rready          => jsp_rready,
      int_o           => int_o
    );

  module_inhibit(DBG_TOP_RESERVED_DBG_MODULE) <= '0';
  select_inhibit                              <= reduce_or(module_inhibit);

  -- Evaluate the TDO mux logic.
  p_tdo_mux : process (module_id_reg, tdo_busif, tdo_cpu, tdo_jsp)
  begin

    case to_integer(unsigned(module_id_reg)) is

      when DBG_TOP_BUSIF_DEBUG_MODULE => tdo_o <= tdo_busif;

      when DBG_TOP_CPU_DEBUG_MODULE => tdo_o <= tdo_cpu;

      when DBG_TOP_JSP_DEBUG_MODULE => tdo_o <= tdo_jsp;

      when others => tdo_o <= '0';

    end case;

  end process p_tdo_mux;

end architecture rtl;
