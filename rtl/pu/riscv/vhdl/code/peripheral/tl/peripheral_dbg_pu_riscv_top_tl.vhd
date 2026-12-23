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

-- Select the active debug chain and route its serial response.

entity peripheral_dbg_pu_riscv_top_tl is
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

    -- TileLink Bus Interface Master Interface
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
    tl_d_ready_o   : out   std_logic;

    -- TileLink Bus Interface JSP Slave Interface
    tl_jsp_clk_i       : in    std_logic;
    tl_jsp_rst_i       : in    std_logic;
    tl_jsp_a_opcode_i  : in    std_logic_vector(2 downto 0);
    tl_jsp_a_param_i   : in    std_logic_vector(2 downto 0);
    tl_jsp_a_size_i    : in    std_logic_vector(1 downto 0);
    tl_jsp_a_source_i  : in    std_logic_vector(3 downto 0);
    tl_jsp_a_address_i : in    std_logic_vector(2 downto 0);
    tl_jsp_a_mask_i    : in    std_logic_vector(0 downto 0);
    tl_jsp_a_data_i    : in    std_logic_vector(7 downto 0);
    tl_jsp_a_corrupt_i : in    std_logic;
    tl_jsp_a_valid_i   : in    std_logic;
    tl_jsp_a_ready_o   : out   std_logic;
    tl_jsp_d_opcode_o  : out   std_logic_vector(2 downto 0);
    tl_jsp_d_param_o   : out   std_logic_vector(1 downto 0);
    tl_jsp_d_size_o    : out   std_logic_vector(1 downto 0);
    tl_jsp_d_source_o  : out   std_logic_vector(3 downto 0);
    tl_jsp_d_sink_o    : out   std_logic;
    tl_jsp_d_denied_o  : out   std_logic;
    tl_jsp_d_data_o    : out   std_logic_vector(7 downto 0);
    tl_jsp_d_corrupt_o : out   std_logic;
    tl_jsp_d_valid_o   : out   std_logic;
    tl_jsp_d_ready_i   : in    std_logic;
    jsp_int_o          : out   std_logic;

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
end entity peripheral_dbg_pu_riscv_top_tl;

-- Implement the riscv top TL datapath and control.

architecture rtl of peripheral_dbg_pu_riscv_top_tl is

  component peripheral_dbg_pu_riscv_module_tl is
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
      tl_clk_i        : in    std_logic;
      tl_rst_i        : in    std_logic;
      tl_a_opcode_o   : out   std_logic_vector(2 downto 0);
      tl_a_param_o    : out   std_logic_vector(2 downto 0);
      tl_a_size_o     : out   std_logic_vector(2 downto 0);
      tl_a_source_o   : out   std_logic_vector(3 downto 0);
      tl_a_address_o  : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
      tl_a_mask_o     : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
      tl_a_data_o     : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
      tl_a_corrupt_o  : out   std_logic;
      tl_a_valid_o    : out   std_logic;
      tl_a_ready_i    : in    std_logic;
      tl_d_opcode_i   : in    std_logic_vector(2 downto 0);
      tl_d_param_i    : in    std_logic_vector(1 downto 0);
      tl_d_size_i     : in    std_logic_vector(2 downto 0);
      tl_d_source_i   : in    std_logic_vector(3 downto 0);
      tl_d_sink_i     : in    std_logic;
      tl_d_denied_i   : in    std_logic;
      tl_d_data_i     : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
      tl_d_corrupt_i  : in    std_logic;
      tl_d_valid_i    : in    std_logic;
      tl_d_ready_o    : out   std_logic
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

  component peripheral_dbg_pu_riscv_jsp_module_tl is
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
      tl_clk_i        : in    std_logic;
      tl_rst_i        : in    std_logic;
      tl_a_opcode_i   : in    std_logic_vector(2 downto 0);
      tl_a_param_i    : in    std_logic_vector(2 downto 0);
      tl_a_size_i     : in    std_logic_vector(1 downto 0);
      tl_a_source_i   : in    std_logic_vector(3 downto 0);
      tl_a_address_i  : in    std_logic_vector(2 downto 0);
      tl_a_mask_i     : in    std_logic_vector(0 downto 0);
      tl_a_data_i     : in    std_logic_vector(7 downto 0);
      tl_a_corrupt_i  : in    std_logic;
      tl_a_valid_i    : in    std_logic;
      tl_a_ready_o    : out   std_logic;
      tl_d_opcode_o   : out   std_logic_vector(2 downto 0);
      tl_d_param_o    : out   std_logic_vector(1 downto 0);
      tl_d_size_o     : out   std_logic_vector(1 downto 0);
      tl_d_source_o   : out   std_logic_vector(3 downto 0);
      tl_d_sink_o     : out   std_logic;
      tl_d_denied_o   : out   std_logic;
      tl_d_data_o     : out   std_logic_vector(7 downto 0);
      tl_d_corrupt_o  : out   std_logic;
      tl_d_valid_o    : out   std_logic;
      tl_d_ready_i    : in    std_logic;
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

  -- Connect the DBG TL interface.
  u_dbg_tl : peripheral_dbg_pu_riscv_module_tl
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
      tl_clk_i        => tl_clk_i,
      tl_rst_i        => tl_rst_i,
      tl_a_opcode_o   => tl_a_opcode_o,
      tl_a_param_o    => tl_a_param_o,
      tl_a_size_o     => tl_a_size_o,
      tl_a_source_o   => tl_a_source_o,
      tl_a_address_o  => tl_a_address_o,
      tl_a_mask_o     => tl_a_mask_o,
      tl_a_data_o     => tl_a_data_o,
      tl_a_corrupt_o  => tl_a_corrupt_o,
      tl_a_valid_o    => tl_a_valid_o,
      tl_a_ready_i    => tl_a_ready_i,
      tl_d_opcode_i   => tl_d_opcode_i,
      tl_d_param_i    => tl_d_param_i,
      tl_d_size_i     => tl_d_size_i,
      tl_d_source_i   => tl_d_source_i,
      tl_d_sink_i     => tl_d_sink_i,
      tl_d_denied_i   => tl_d_denied_i,
      tl_d_data_i     => tl_d_data_i,
      tl_d_corrupt_i  => tl_d_corrupt_i,
      tl_d_valid_i    => tl_d_valid_i,
      tl_d_ready_o    => tl_d_ready_o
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
  u_dbg_jsp : peripheral_dbg_pu_riscv_jsp_module_tl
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
      tl_clk_i        => tl_jsp_clk_i,
      tl_rst_i        => tl_jsp_rst_i,
      tl_a_opcode_i   => tl_jsp_a_opcode_i,
      tl_a_param_i    => tl_jsp_a_param_i,
      tl_a_size_i     => tl_jsp_a_size_i,
      tl_a_source_i   => tl_jsp_a_source_i,
      tl_a_address_i  => tl_jsp_a_address_i,
      tl_a_mask_i     => tl_jsp_a_mask_i,
      tl_a_data_i     => tl_jsp_a_data_i,
      tl_a_corrupt_i  => tl_jsp_a_corrupt_i,
      tl_a_valid_i    => tl_jsp_a_valid_i,
      tl_a_ready_o    => tl_jsp_a_ready_o,
      tl_d_opcode_o   => tl_jsp_d_opcode_o,
      tl_d_param_o    => tl_jsp_d_param_o,
      tl_d_size_o     => tl_jsp_d_size_o,
      tl_d_source_o   => tl_jsp_d_source_o,
      tl_d_sink_o     => tl_jsp_d_sink_o,
      tl_d_denied_o   => tl_jsp_d_denied_o,
      tl_d_data_o     => tl_jsp_d_data_o,
      tl_d_corrupt_o  => tl_jsp_d_corrupt_o,
      tl_d_valid_o    => tl_jsp_d_valid_o,
      tl_d_ready_i    => tl_jsp_d_ready_i,
      int_o           => jsp_int_o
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
