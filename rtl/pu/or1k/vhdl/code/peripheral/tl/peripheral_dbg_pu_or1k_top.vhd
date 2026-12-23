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
--              PU-OR1K                                                       --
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
  use work.peripheral_dbg_pu_or1k_defines_pkg.all;

-- Select the active debug chain and route its serial response.

entity peripheral_dbg_pu_or1k_top is
  generic (
    -- Select which debug chains to instantiate and whether to use high-speed transfers.
    DBG_TL_SUPPORTED       : string := "ENABLED";
    DBG_CPU0_SUPPORTED     : string := "ENABLED";
    DBG_CPU1_SUPPORTED     : string := "NONE";
    DBG_JSP_SUPPORTED      : string := "ENABLED";
    ADBG_JSP_SUPPORT_MULTI : string := "ENABLED";
    ADBG_USE_HISPEED       : string := "ENABLED"
  );
  port (
    -- JTAG signals
    tck_i : in    std_logic;
    tdi_i : in    std_logic;
    tdo_o : out   std_logic;
    rst_i : in    std_logic;

    -- TAP states
    shift_dr_i   : in    std_logic;
    pause_dr_i   : in    std_logic;
    update_dr_i  : in    std_logic;
    capture_dr_i : in    std_logic;

    -- Module select from TAP
    debug_select_i : in    std_logic;

    -- TileLink Bus Interface master
    tl_clk_i       : in    std_logic;
    tl_rst_i       : in    std_logic;
    tl_a_opcode_o  : out   std_logic_vector(2 downto 0);
    tl_a_param_o   : out   std_logic_vector(2 downto 0);
    tl_a_size_o    : out   std_logic_vector(1 downto 0);
    tl_a_source_o  : out   std_logic_vector(3 downto 0);
    tl_a_address_o : out   std_logic_vector(31 downto 0);
    tl_a_mask_o    : out   std_logic_vector(3 downto 0);
    tl_a_data_o    : out   std_logic_vector(31 downto 0);
    tl_a_corrupt_o : out   std_logic;
    tl_a_valid_o   : out   std_logic;
    tl_a_ready_i   : in    std_logic;
    tl_d_opcode_i  : in    std_logic_vector(2 downto 0);
    tl_d_param_i   : in    std_logic_vector(1 downto 0);
    tl_d_size_i    : in    std_logic_vector(1 downto 0);
    tl_d_source_i  : in    std_logic_vector(3 downto 0);
    tl_d_sink_i    : in    std_logic;
    tl_d_denied_i  : in    std_logic;
    tl_d_data_i    : in    std_logic_vector(31 downto 0);
    tl_d_corrupt_i : in    std_logic;
    tl_d_valid_i   : in    std_logic;
    tl_d_ready_o   : out   std_logic;

    -- CPU signals
    cpu0_clk_i   : in    std_logic;
    cpu0_addr_o  : out   std_logic_vector(31 downto 0);
    cpu0_data_i  : in    std_logic_vector(31 downto 0);
    cpu0_data_o  : out   std_logic_vector(31 downto 0);
    cpu0_bp_i    : in    std_logic;
    cpu0_stall_o : out   std_logic;
    cpu0_stb_o   : out   std_logic;
    cpu0_we_o    : out   std_logic;
    cpu0_ack_i   : in    std_logic;
    cpu0_rst_o   : out   std_logic;

    -- Clock and reset connections for the transfer logic.
    cpu1_clk_i   : in    std_logic;
    cpu1_addr_o  : out   std_logic_vector(31 downto 0);
    cpu1_data_i  : in    std_logic_vector(31 downto 0);
    cpu1_data_o  : out   std_logic_vector(31 downto 0);
    cpu1_bp_i    : in    std_logic;
    cpu1_stall_o : out   std_logic;
    cpu1_stb_o   : out   std_logic;
    cpu1_we_o    : out   std_logic;
    cpu1_ack_i   : in    std_logic;
    cpu1_rst_o   : out   std_logic;

    -- TileLink Bus Interface JSP slave
    tl_jsp_a_opcode_i  : in    std_logic_vector(2 downto 0);
    tl_jsp_a_param_i   : in    std_logic_vector(2 downto 0);
    tl_jsp_a_size_i    : in    std_logic_vector(1 downto 0);
    tl_jsp_a_source_i  : in    std_logic_vector(3 downto 0);
    tl_jsp_a_address_i : in    std_logic_vector(31 downto 0);
    tl_jsp_a_mask_i    : in    std_logic_vector(3 downto 0);
    tl_jsp_a_data_i    : in    std_logic_vector(31 downto 0);
    tl_jsp_a_corrupt_i : in    std_logic;
    tl_jsp_a_valid_i   : in    std_logic;
    tl_jsp_a_ready_o   : out   std_logic;
    tl_jsp_d_opcode_o  : out   std_logic_vector(2 downto 0);
    tl_jsp_d_param_o   : out   std_logic_vector(1 downto 0);
    tl_jsp_d_size_o    : out   std_logic_vector(1 downto 0);
    tl_jsp_d_source_o  : out   std_logic_vector(3 downto 0);
    tl_jsp_d_sink_o    : out   std_logic;
    tl_jsp_d_denied_o  : out   std_logic;
    tl_jsp_d_data_o    : out   std_logic_vector(31 downto 0);
    tl_jsp_d_corrupt_o : out   std_logic;
    tl_jsp_d_valid_o   : out   std_logic;
    tl_jsp_d_ready_i   : in    std_logic;
    int_o              : out   std_logic
  );
end entity peripheral_dbg_pu_or1k_top;

-- Implement the or1k top datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_top is

  component peripheral_dbg_pu_or1k_module_tl is
    generic (
      -- Select high-speed or standard serial transfer timing.
      ADBG_USE_HISPEED : string := "ENABLED"
    );
    port (
      -- Clock and reset connections for the serial debug path.
      tck_i           : in    std_logic;
      module_tdo_o    : out   std_logic;
      tdi_i           : in    std_logic;
      capture_dr_i    : in    std_logic;
      shift_dr_i      : in    std_logic;
      update_dr_i     : in    std_logic;
      data_register_i : in    std_logic_vector(52 downto 0);
      module_select_i : in    std_logic;
      top_inhibit_o   : out   std_logic;
      rst_i           : in    std_logic;
      tl_clk_i        : in    std_logic;
      tl_rst_i        : in    std_logic;
      tl_a_opcode_o   : out   std_logic_vector(2 downto 0);
      tl_a_param_o    : out   std_logic_vector(2 downto 0);
      tl_a_size_o     : out   std_logic_vector(1 downto 0);
      tl_a_source_o   : out   std_logic_vector(3 downto 0);
      tl_a_address_o  : out   std_logic_vector(31 downto 0);
      tl_a_mask_o     : out   std_logic_vector(3 downto 0);
      tl_a_data_o     : out   std_logic_vector(31 downto 0);
      tl_a_corrupt_o  : out   std_logic;
      tl_a_valid_o    : out   std_logic;
      tl_a_ready_i    : in    std_logic;
      tl_d_opcode_i   : in    std_logic_vector(2 downto 0);
      tl_d_param_i    : in    std_logic_vector(1 downto 0);
      tl_d_size_i     : in    std_logic_vector(1 downto 0);
      tl_d_source_i   : in    std_logic_vector(3 downto 0);
      tl_d_sink_i     : in    std_logic;
      tl_d_denied_i   : in    std_logic;
      tl_d_data_i     : in    std_logic_vector(31 downto 0);
      tl_d_corrupt_i  : in    std_logic;
      tl_d_valid_i    : in    std_logic;
      tl_d_ready_o    : out   std_logic
    );
  end component;

  component peripheral_dbg_pu_or1k_module is
    generic (
      -- Select high-speed or standard serial transfer timing.
      ADBG_USE_HISPEED : string := "ENABLED"
    );
    port (
      -- Clock and reset connections for the serial debug path.
      tck_i           : in    std_logic;
      module_tdo_o    : out   std_logic;
      tdi_i           : in    std_logic;
      capture_dr_i    : in    std_logic;
      shift_dr_i      : in    std_logic;
      update_dr_i     : in    std_logic;
      data_register_i : in    std_logic_vector(52 downto 0);
      module_select_i : in    std_logic;
      top_inhibit_o   : out   std_logic;
      rst_i           : in    std_logic;
      cpu_clk_i       : in    std_logic;
      cpu_addr_o      : out   std_logic_vector(31 downto 0);
      cpu_data_i      : in    std_logic_vector(31 downto 0);
      cpu_data_o      : out   std_logic_vector(31 downto 0);
      cpu_stb_o       : out   std_logic;
      cpu_we_o        : out   std_logic;
      cpu_ack_i       : in    std_logic;
      cpu_rst_o       : out   std_logic;
      cpu_bp_i        : in    std_logic;
      cpu_stall_o     : out   std_logic
    );
  end component;

  component peripheral_dbg_pu_or1k_jsp_module is
    generic (
      -- Enable serial transfers spanning multiple bytes.
      ADBG_JSP_SUPPORT_MULTI : string := "ENABLED"
    );
    port (
      -- Clock and reset connections for the serial debug path.
      tck_i           : in    std_logic;
      module_tdo_o    : out   std_logic;
      tdi_i           : in    std_logic;
      capture_dr_i    : in    std_logic;
      shift_dr_i      : in    std_logic;
      update_dr_i     : in    std_logic;
      data_register_i : in    std_logic_vector(52 downto 0);
      debug_select_i  : in    std_logic;
      module_select_i : in    std_logic;
      top_inhibit_o   : out   std_logic;
      rst_i           : in    std_logic;
      tl_clk_i        : in    std_logic;
      tl_rst_i        : in    std_logic;
      tl_a_opcode_i   : in    std_logic_vector(2 downto 0);
      tl_a_param_i    : in    std_logic_vector(2 downto 0);
      tl_a_size_i     : in    std_logic_vector(1 downto 0);
      tl_a_source_i   : in    std_logic_vector(3 downto 0);
      tl_a_address_i  : in    std_logic_vector(31 downto 0);
      tl_a_mask_i     : in    std_logic_vector(3 downto 0);
      tl_a_data_i     : in    std_logic_vector(31 downto 0);
      tl_a_corrupt_i  : in    std_logic;
      tl_a_valid_i    : in    std_logic;
      tl_a_ready_o    : out   std_logic;
      tl_d_opcode_o   : out   std_logic_vector(2 downto 0);
      tl_d_param_o    : out   std_logic_vector(1 downto 0);
      tl_d_size_o     : out   std_logic_vector(1 downto 0);
      tl_d_source_o   : out   std_logic_vector(3 downto 0);
      tl_d_sink_o     : out   std_logic;
      tl_d_denied_o   : out   std_logic;
      tl_d_data_o     : out   std_logic_vector(31 downto 0);
      tl_d_corrupt_o  : out   std_logic;
      tl_d_valid_o    : out   std_logic;
      tl_d_ready_i    : in    std_logic;
      int_o           : out   std_logic
    );
  end component;

  -- Serial return paths and control for the enabled debug chains.
  signal tdo_tl   : std_logic;
  signal tdo_cpu0 : std_logic;
  signal tdo_cpu1 : std_logic;
  signal tdo_jsp  : std_logic;

  -- Capture serial commands and retain the selected module identifier.
  signal input_shift_reg : std_logic_vector(DBG_TOP_MODULE_DATA_LEN - 1 downto 0);
  signal module_id_reg   : std_logic_vector(DBG_TOP_MODULE_ID_LENGTH - 1 downto 0);

  -- Decode the module selection instruction and mask busy chains.
  signal select_cmd     : std_logic;
  signal module_id_in   : std_logic_vector(DBG_TOP_MODULE_ID_LENGTH - 1 downto 0);
  signal module_selects : std_logic_vector(DBG_TOP_MAX_MODULES - 1 downto 0);
  signal select_inhibit : std_logic;
  signal module_inhibit : std_logic_vector(3 downto 0);

begin

  select_cmd   <= input_shift_reg(52);
  module_id_in <= input_shift_reg(51 downto 50);

  -- Update module_id_reg on the rising edge of tck_i.
  p_mod_id : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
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
  p_shift : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      input_shift_reg <= (others => '0');
    elsif rising_edge(tck_i) then
      if (debug_select_i = '1' and shift_dr_i = '1') then
        input_shift_reg <= tdi_i & input_shift_reg(52 downto 1);
      end if;
    end if;

  end process p_shift;

  -- Enable the TL debug path.

  gen_tl : if (DBG_TL_SUPPORTED /= "NONE") generate
    -- Connect the DBG TL interface.
    u_dbg_tl : peripheral_dbg_pu_or1k_module_tl
      generic map (
        ADBG_USE_HISPEED => ADBG_USE_HISPEED
      )
      port map (
        tck_i           => tck_i,
        module_tdo_o    => tdo_tl,
        tdi_i           => tdi_i,
        capture_dr_i    => capture_dr_i,
        shift_dr_i      => shift_dr_i,
        update_dr_i     => update_dr_i,
        data_register_i => input_shift_reg,
        module_select_i => module_selects(to_integer(unsigned(DBG_TOP_TL_DEBUG_MODULE))),
        top_inhibit_o   => module_inhibit(to_integer(unsigned(DBG_TOP_TL_DEBUG_MODULE))),
        rst_i           => rst_i,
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

  end generate gen_tl;

  -- Tie off the disabled TL debug path.

  gen_no_tl : if (DBG_TL_SUPPORTED = "NONE") generate
    tdo_tl                                                        <= '0';
    module_inhibit(to_integer(unsigned(DBG_TOP_TL_DEBUG_MODULE))) <= '0';
  end generate gen_no_tl;

  -- Enable the cpu0 debug path.

  gen_cpu0 : if (DBG_CPU0_SUPPORTED /= "NONE") generate
    -- Connect the processor debug interface.
    u_dbg_cpu_or1k : peripheral_dbg_pu_or1k_module
      generic map (
        ADBG_USE_HISPEED => ADBG_USE_HISPEED
      )
      port map (
        tck_i           => tck_i,
        module_tdo_o    => tdo_cpu0,
        tdi_i           => tdi_i,
        capture_dr_i    => capture_dr_i,
        shift_dr_i      => shift_dr_i,
        update_dr_i     => update_dr_i,
        data_register_i => input_shift_reg,
        module_select_i => module_selects(to_integer(unsigned(DBG_TOP_CPU0_DEBUG_MODULE))),
        top_inhibit_o   => module_inhibit(to_integer(unsigned(DBG_TOP_CPU0_DEBUG_MODULE))),
        rst_i           => rst_i,
        cpu_clk_i       => cpu0_clk_i,
        cpu_addr_o      => cpu0_addr_o,
        cpu_data_i      => cpu0_data_i,
        cpu_data_o      => cpu0_data_o,
        cpu_bp_i        => cpu0_bp_i,
        cpu_stall_o     => cpu0_stall_o,
        cpu_stb_o       => cpu0_stb_o,
        cpu_we_o        => cpu0_we_o,
        cpu_ack_i       => cpu0_ack_i,
        cpu_rst_o       => cpu0_rst_o
      );

  end generate gen_cpu0;

  -- Tie off the disabled cpu0 debug path.

  gen_no_cpu0 : if (DBG_CPU0_SUPPORTED = "NONE") generate
    tdo_cpu0                                                        <= '0';
    module_inhibit(to_integer(unsigned(DBG_TOP_CPU0_DEBUG_MODULE))) <= '0';
    cpu0_addr_o                                                     <= (others => '0');
    cpu0_data_o                                                     <= (others => '0');
    cpu0_stall_o                                                    <= '0';
    cpu0_stb_o                                                      <= '0';
    cpu0_we_o                                                       <= '0';
    cpu0_rst_o                                                      <= '0';
  end generate gen_no_cpu0;

  -- Enable the cpu1 debug path.

  gen_cpu1 : if (DBG_CPU1_SUPPORTED /= "NONE") generate
    -- Connect the DBG CPU 2 interface.
    u_dbg_cpu_2 : peripheral_dbg_pu_or1k_module
      generic map (
        ADBG_USE_HISPEED => ADBG_USE_HISPEED
      )
      port map (
        tck_i           => tck_i,
        module_tdo_o    => tdo_cpu1,
        tdi_i           => tdi_i,
        capture_dr_i    => capture_dr_i,
        shift_dr_i      => shift_dr_i,
        update_dr_i     => update_dr_i,
        data_register_i => input_shift_reg,
        module_select_i => module_selects(to_integer(unsigned(DBG_TOP_CPU1_DEBUG_MODULE))),
        top_inhibit_o   => module_inhibit(to_integer(unsigned(DBG_TOP_CPU1_DEBUG_MODULE))),
        rst_i           => rst_i,
        cpu_clk_i       => cpu1_clk_i,
        cpu_addr_o      => cpu1_addr_o,
        cpu_data_i      => cpu1_data_i,
        cpu_data_o      => cpu1_data_o,
        cpu_bp_i        => cpu1_bp_i,
        cpu_stall_o     => cpu1_stall_o,
        cpu_stb_o       => cpu1_stb_o,
        cpu_we_o        => cpu1_we_o,
        cpu_ack_i       => cpu1_ack_i,
        cpu_rst_o       => cpu1_rst_o
      );

  end generate gen_cpu1;

  -- Tie off the disabled cpu1 debug path.

  gen_no_cpu1 : if (DBG_CPU1_SUPPORTED = "NONE") generate
    tdo_cpu1                                                        <= '0';
    module_inhibit(to_integer(unsigned(DBG_TOP_CPU1_DEBUG_MODULE))) <= '0';
    cpu1_addr_o                                                     <= (others => '0');
    cpu1_data_o                                                     <= (others => '0');
    cpu1_stall_o                                                    <= '0';
    cpu1_stb_o                                                      <= '0';
    cpu1_we_o                                                       <= '0';
    cpu1_rst_o                                                      <= '0';
  end generate gen_no_cpu1;

  -- Enable the JSP debug path.

  gen_jsp : if (DBG_JSP_SUPPORTED /= "NONE") generate
    -- Connect the serial port debug interface.
    u_dbg_jsp : peripheral_dbg_pu_or1k_jsp_module
      generic map (
        ADBG_JSP_SUPPORT_MULTI => ADBG_JSP_SUPPORT_MULTI
      )
      port map (
        tck_i           => tck_i,
        module_tdo_o    => tdo_jsp,
        tdi_i           => tdi_i,
        capture_dr_i    => capture_dr_i,
        shift_dr_i      => shift_dr_i,
        update_dr_i     => update_dr_i,
        data_register_i => input_shift_reg,
        debug_select_i  => debug_select_i,
        module_select_i => module_selects(to_integer(unsigned(DBG_TOP_JSP_DEBUG_MODULE))),
        top_inhibit_o   => module_inhibit(to_integer(unsigned(DBG_TOP_JSP_DEBUG_MODULE))),
        rst_i           => rst_i,
        tl_clk_i        => tl_clk_i,
        tl_rst_i        => tl_rst_i,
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
        int_o           => int_o
      );

  end generate gen_jsp;

  -- Tie off the disabled JSP debug path.

  gen_no_jsp : if (DBG_JSP_SUPPORTED = "NONE") generate
    tdo_jsp                                                        <= '0';
    module_inhibit(to_integer(unsigned(DBG_TOP_JSP_DEBUG_MODULE))) <= '0';
  end generate gen_no_jsp;

  select_inhibit <= module_inhibit(0) or module_inhibit(1) or module_inhibit(2) or module_inhibit(3);

  -- Evaluate the TDO mux logic.
  p_tdo_mux : process (module_id_reg, tdo_tl, tdo_cpu0, tdo_cpu1, tdo_jsp)
  begin

    case module_id_reg is

      when DBG_TOP_TL_DEBUG_MODULE => tdo_o <= tdo_tl;

      when DBG_TOP_CPU0_DEBUG_MODULE => tdo_o <= tdo_cpu0;

      when DBG_TOP_CPU1_DEBUG_MODULE => tdo_o <= tdo_cpu1;

      when DBG_TOP_JSP_DEBUG_MODULE => tdo_o <= tdo_jsp;

      when others => tdo_o <= '0';

    end case;

  end process p_tdo_mux;

end architecture rtl;
