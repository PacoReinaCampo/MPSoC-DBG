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
  use work.peripheral_dbg_pu_or1k_defines_pkg.all;
  use work.peripheral_dbg_pu_or1k_defines_axi4_pkg.all;

-- Decode serial commands and control debug transfers.

entity peripheral_dbg_pu_or1k_module_axi4 is
  generic (
    -- Select high-speed or standard serial transfer timing.
    ADBG_USE_HISPEED : string := "ENABLED"
  );
  port (
    -- JTAG signals
    tck_i        : in    std_logic;
    module_tdo_o : out   std_logic;
    tdi_i        : in    std_logic;

    -- TAP states
    capture_dr_i : in    std_logic;
    shift_dr_i   : in    std_logic;
    update_dr_i  : in    std_logic;

    -- Shared scan data and control for the selected debug chain.
    data_register_i : in    std_logic_vector(52 downto 0);
    module_select_i : in    std_logic;
    top_inhibit_o   : out   std_logic;
    rst_i           : in    std_logic;

    -- AMBA4 AXI4 Bus Interface master
    axi4_aclk_i    : in    std_logic;
    axi4_aresetn_i : in    std_logic;
    axi4_awid_o    : out   std_logic_vector(3 downto 0);
    axi4_awaddr_o  : out   std_logic_vector(31 downto 0);
    axi4_awlen_o   : out   std_logic_vector(7 downto 0);
    axi4_awsize_o  : out   std_logic_vector(2 downto 0);
    axi4_awburst_o : out   std_logic_vector(1 downto 0);
    axi4_awlock_o  : out   std_logic;
    axi4_awcache_o : out   std_logic_vector(3 downto 0);
    axi4_awprot_o  : out   std_logic_vector(2 downto 0);
    axi4_awqos_o   : out   std_logic_vector(3 downto 0);
    axi4_awvalid_o : out   std_logic;
    axi4_awready_i : in    std_logic;
    axi4_wdata_o   : out   std_logic_vector(31 downto 0);
    axi4_wstrb_o   : out   std_logic_vector(3 downto 0);
    axi4_wlast_o   : out   std_logic;
    axi4_wvalid_o  : out   std_logic;
    axi4_wready_i  : in    std_logic;
    axi4_bid_i     : in    std_logic_vector(3 downto 0);
    axi4_bresp_i   : in    std_logic_vector(1 downto 0);
    axi4_bvalid_i  : in    std_logic;
    axi4_bready_o  : out   std_logic;
    axi4_arid_o    : out   std_logic_vector(3 downto 0);
    axi4_araddr_o  : out   std_logic_vector(31 downto 0);
    axi4_arlen_o   : out   std_logic_vector(7 downto 0);
    axi4_arsize_o  : out   std_logic_vector(2 downto 0);
    axi4_arburst_o : out   std_logic_vector(1 downto 0);
    axi4_arlock_o  : out   std_logic;
    axi4_arcache_o : out   std_logic_vector(3 downto 0);
    axi4_arprot_o  : out   std_logic_vector(2 downto 0);
    axi4_arqos_o   : out   std_logic_vector(3 downto 0);
    axi4_arvalid_o : out   std_logic;
    axi4_arready_i : in    std_logic;
    axi4_rid_i     : in    std_logic_vector(3 downto 0);
    axi4_rdata_i   : in    std_logic_vector(31 downto 0);
    axi4_rresp_i   : in    std_logic_vector(1 downto 0);
    axi4_rlast_i   : in    std_logic;
    axi4_rvalid_i  : in    std_logic;
    axi4_rready_o  : out   std_logic
  );
end entity peripheral_dbg_pu_or1k_module_axi4;

-- Implement the or1k module AXI4 datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_module_axi4 is

  -- State encodings for the transfer sequencer.
  constant STATE_IDLE     : std_logic_vector(3 downto 0) := X"0";
  constant STATE_R_BEGIN  : std_logic_vector(3 downto 0) := X"1";
  constant STATE_R_READY  : std_logic_vector(3 downto 0) := X"2";
  constant STATE_R_STATUS : std_logic_vector(3 downto 0) := X"3";
  constant STATE_R_BURST  : std_logic_vector(3 downto 0) := X"4";
  constant STATE_W_READY  : std_logic_vector(3 downto 0) := X"5";
  constant STATE_W_WAIT   : std_logic_vector(3 downto 0) := X"6";
  constant STATE_W_BURST  : std_logic_vector(3 downto 0) := X"7";
  constant STATE_W_STATUS : std_logic_vector(3 downto 0) := X"8";
  constant STATE_R_CRC    : std_logic_vector(3 downto 0) := X"9";
  constant STATE_W_CRC    : std_logic_vector(3 downto 0) := X"a";
  constant STATE_W_MATCH  : std_logic_vector(3 downto 0) := X"b";

  component peripheral_dbg_pu_or1k_axi4_biu is
    port (
      -- Clock and reset connections for the serial debug path.
      tck_i          : in    std_logic;
      rst_i          : in    std_logic;
      data_i         : in    std_logic_vector(31 downto 0);
      data_o         : out   std_logic_vector(31 downto 0);
      addr_i         : in    std_logic_vector(31 downto 0);
      strobe_i       : in    std_logic;
      rd_wrn_i       : in    std_logic;
      rdy_o          : out   std_logic;
      err_o          : out   std_logic;
      word_size_i    : in    std_logic_vector(2 downto 0);
      axi4_aclk_i    : in    std_logic;
      axi4_aresetn_i : in    std_logic;
      axi4_awid_o    : out   std_logic_vector(3 downto 0);
      axi4_awaddr_o  : out   std_logic_vector(31 downto 0);
      axi4_awlen_o   : out   std_logic_vector(7 downto 0);
      axi4_awsize_o  : out   std_logic_vector(2 downto 0);
      axi4_awburst_o : out   std_logic_vector(1 downto 0);
      axi4_awlock_o  : out   std_logic;
      axi4_awcache_o : out   std_logic_vector(3 downto 0);
      axi4_awprot_o  : out   std_logic_vector(2 downto 0);
      axi4_awqos_o   : out   std_logic_vector(3 downto 0);
      axi4_awvalid_o : out   std_logic;
      axi4_awready_i : in    std_logic;
      axi4_wdata_o   : out   std_logic_vector(31 downto 0);
      axi4_wstrb_o   : out   std_logic_vector(3 downto 0);
      axi4_wlast_o   : out   std_logic;
      axi4_wvalid_o  : out   std_logic;
      axi4_wready_i  : in    std_logic;
      axi4_bid_i     : in    std_logic_vector(3 downto 0);
      axi4_bresp_i   : in    std_logic_vector(1 downto 0);
      axi4_bvalid_i  : in    std_logic;
      axi4_bready_o  : out   std_logic;
      axi4_arid_o    : out   std_logic_vector(3 downto 0);
      axi4_araddr_o  : out   std_logic_vector(31 downto 0);
      axi4_arlen_o   : out   std_logic_vector(7 downto 0);
      axi4_arsize_o  : out   std_logic_vector(2 downto 0);
      axi4_arburst_o : out   std_logic_vector(1 downto 0);
      axi4_arlock_o  : out   std_logic;
      axi4_arcache_o : out   std_logic_vector(3 downto 0);
      axi4_arprot_o  : out   std_logic_vector(2 downto 0);
      axi4_arqos_o   : out   std_logic_vector(3 downto 0);
      axi4_arvalid_o : out   std_logic;
      axi4_arready_i : in    std_logic;
      axi4_rid_i     : in    std_logic_vector(3 downto 0);
      axi4_rdata_i   : in    std_logic_vector(31 downto 0);
      axi4_rresp_i   : in    std_logic_vector(1 downto 0);
      axi4_rlast_i   : in    std_logic;
      axi4_rvalid_i  : in    std_logic;
      axi4_rready_o  : out   std_logic
    );
  end component;

  component peripheral_dbg_pu_or1k_crc32 is
    port (
      -- Serial CRC inputs and comparison results.
      clk        : in    std_logic;
      data       : in    std_logic;
      enable     : in    std_logic;
      shift      : in    std_logic;
      clr        : in    std_logic;
      rst        : in    std_logic;
      crc_out    : out   std_logic_vector(31 downto 0);
      serial_out : out   std_logic
    );
  end component;

  -- Shift outgoing data toward the serial output.
  signal address_counter          : std_logic_vector(31 downto 0);
  signal bit_count                : unsigned(5 downto 0);
  signal word_count               : unsigned(15 downto 0);
  signal operation                : std_logic_vector(3 downto 0);
  signal data_out_shift_reg       : std_logic_vector(32 downto 0);
  signal internal_reg_error       : std_logic_vector(32 downto 0);
  signal internal_register_select : std_logic_vector(DBG_AXI4_REGSELECT_SIZE - 1 downto 0);

  -- Serial CRC inputs and comparison results.
  signal addr_sel         : std_logic;
  signal addr_ct_en       : std_logic;
  signal op_reg_en        : std_logic;
  signal bit_ct_en        : std_logic;
  signal bit_ct_rst       : std_logic;
  signal word_ct_sel      : std_logic;
  signal word_ct_en       : std_logic;
  signal out_reg_ld_en    : std_logic;
  signal out_reg_shift_en : std_logic;
  signal out_reg_data_sel : std_logic;
  signal tdo_output_sel   : std_logic_vector(1 downto 0);
  signal biu_strobe       : std_logic;
  signal crc_clr          : std_logic;
  signal crc_en           : std_logic;
  signal crc_in_sel       : std_logic;
  signal crc_shift_en     : std_logic;
  signal regsel_ld_en     : std_logic;
  signal intreg_ld_en     : std_logic;
  signal error_reg_en     : std_logic;
  signal biu_clr_err      : std_logic;

  -- Serial CRC inputs and comparison results.
  signal word_count_zero    : std_logic;
  signal bit_count_max      : std_logic;
  signal module_cmd         : std_logic;
  signal biu_ready          : std_logic;
  signal biu_err            : std_logic;
  signal burst_instruction  : std_logic;
  signal intreg_instruction : std_logic;
  signal intreg_write       : std_logic;
  signal rd_op              : std_logic;
  signal crc_match          : std_logic;
  signal bit_count_32       : std_logic;

  -- Byte counts for the serial transfer.
  signal word_size_bits       : unsigned(5 downto 0);
  signal word_size_bytes      : std_logic_vector(2 downto 0);
  signal incremented_address  : std_logic_vector(31 downto 0);
  signal data_to_addr_counter : std_logic_vector(31 downto 0);
  signal data_to_word_counter : unsigned(15 downto 0);

  -- Remaining words after the current transfer.
  signal decremented_word_count : unsigned(15 downto 0);
  signal address_data_in        : std_logic_vector(31 downto 0);
  signal count_data_in          : unsigned(15 downto 0);
  signal operation_in           : std_logic_vector(3 downto 0);
  signal data_to_biu            : std_logic_vector(31 downto 0);
  signal data_from_biu          : std_logic_vector(31 downto 0);
  signal crc_data_out           : std_logic_vector(31 downto 0);
  signal crc_data_in            : std_logic;
  signal crc_serial_out         : std_logic;
  signal out_reg_data           : std_logic_vector(32 downto 0);
  signal data_from_internal_reg : std_logic_vector(32 downto 0);
  signal biu_rst                : std_logic;
  signal reg_select_data        : std_logic_vector(DBG_AXI4_REGSELECT_SIZE - 1 downto 0);

  -- Current state and decoded transition.
  signal module_state      : std_logic_vector(3 downto 0);
  signal module_next_state : std_logic_vector(3 downto 0);

begin

  module_cmd      <= not data_register_i(52);
  operation_in    <= data_register_i(51 downto 48);
  address_data_in <= data_register_i(47 downto 16);
  count_data_in   <= unsigned(data_register_i(15 downto 0));
  reg_select_data <= data_register_i(47 downto 47 - (DBG_AXI4_REGSELECT_SIZE - 1));

  -- Use high-speed serial transfer timing.

  gen_hispeed : if (ADBG_USE_HISPEED /= "NONE") generate
    data_to_biu <= tdi_i & data_register_i(52 downto 22);
  end generate gen_hispeed;

  -- Use standard serial transfer timing.

  gen_stdspeed : if (ADBG_USE_HISPEED = "NONE") generate
    data_to_biu <= data_register_i(52 downto 21);
  end generate gen_stdspeed;

  burst_instruction  <= (not operation_in(3)) and (operation_in(0) or operation_in(1));
  intreg_instruction <= '1' when (operation_in = DBG_AXI4_CMD_IREG_WR or operation_in = DBG_AXI4_CMD_IREG_SEL) else '0';
  intreg_write       <= '1' when (operation_in = DBG_AXI4_CMD_IREG_WR) else '0';

  -- Compute word_size_bits, word_size_bytes from the current inputs.
  p_op_dec : process (operation)
  begin

    case operation is

      when DBG_AXI4_CMD_BWRITE8 =>

        word_size_bits  <= to_unsigned(7, 6);
        word_size_bytes <= "001";
        rd_op           <= '0';

      when DBG_AXI4_CMD_BWRITE16 =>

        word_size_bits  <= to_unsigned(15, 6);
        word_size_bytes <= "010";
        rd_op           <= '0';

      when DBG_AXI4_CMD_BWRITE32 =>

        word_size_bits  <= to_unsigned(31, 6);
        word_size_bytes <= "100";
        rd_op           <= '0';

      when DBG_AXI4_CMD_BREAD8 =>

        word_size_bits  <= to_unsigned(7, 6);
        word_size_bytes <= "001";
        rd_op           <= '1';

      when DBG_AXI4_CMD_BREAD16 =>

        word_size_bits  <= to_unsigned(15, 6);
        word_size_bytes <= "010";
        rd_op           <= '1';

      when DBG_AXI4_CMD_BREAD32 =>

        word_size_bits  <= to_unsigned(31, 6);
        word_size_bytes <= "100";
        rd_op           <= '1';

      when others =>

        word_size_bits  <= to_unsigned(31, 6);
        word_size_bytes <= "100";
        rd_op           <= '0';

    end case;

  end process p_op_dec;

  -- Update internal_register_select on the rising edge of tck_i.
  p_regsel : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      internal_register_select <= (others => '0');
    elsif rising_edge(tck_i) then
      if (regsel_ld_en = '1') then
        internal_register_select <= reg_select_data;
      end if;
    end if;

  end process p_regsel;

  -- Compute data_from_internal_reg from the current inputs.
  p_intreg_mux : process (internal_register_select, internal_reg_error)
  begin

    case internal_register_select is

      when DBG_AXI4_INTREG_ERROR =>

        data_from_internal_reg <= internal_reg_error;

      when others =>

        data_from_internal_reg <= internal_reg_error;

    end case;

  end process p_intreg_mux;

  -- Update internal_reg_error on the rising edge of tck_i.
  p_err_reg : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      internal_reg_error <= (others => '0');
    elsif rising_edge(tck_i) then
      if (intreg_ld_en = '1' and reg_select_data = DBG_AXI4_INTREG_ERROR) then
        if (data_register_i(46) = '1') then
          internal_reg_error(0) <= '0';
        end if;
      elsif (error_reg_en = '1' and internal_reg_error(0) = '0') then
        if (ADBG_USE_HISPEED /= "NONE") then
          if (biu_err = '1' or biu_ready = '0') then
            internal_reg_error(0) <= '1';
          elsif (biu_strobe = '1') then
            internal_reg_error(32 downto 1) <= address_counter;
          end if;
        else
          if (biu_err = '1') then
            internal_reg_error(0) <= '1';
          elsif (biu_strobe = '1') then
            internal_reg_error(32 downto 1) <= address_counter;
          end if;
        end if;
      elsif (biu_strobe = '1' and internal_reg_error(0) = '0') then
        internal_reg_error(32 downto 1) <= address_counter;
      end if;
    end if;

  end process p_err_reg;

  incremented_address  <= std_logic_vector(unsigned(address_counter) + resize(unsigned(word_size_bytes), 32));
  data_to_addr_counter <= incremented_address when (addr_sel = '1') else address_data_in;

  -- Update address_counter on the rising edge of tck_i.
  p_addr_cnt : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      address_counter <= (others => '0');
    elsif rising_edge(tck_i) then
      if (addr_ct_en = '1') then
        address_counter <= data_to_addr_counter;
      end if;
    end if;

  end process p_addr_cnt;

  -- Update operation on the rising edge of tck_i.
  p_op : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      operation <= (others => '0');
    elsif rising_edge(tck_i) then
      if (op_reg_en = '1') then
        operation <= operation_in;
      end if;
    end if;

  end process p_op;

  -- Update bit_count on the rising edge of tck_i.
  p_bit_cnt : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      bit_count <= (others => '0');
    elsif rising_edge(tck_i) then
      if (bit_ct_rst = '1') then
        bit_count <= (others => '0');
      elsif (bit_ct_en = '1') then
        bit_count <= bit_count + 1;
      end if;
    end if;

  end process p_bit_cnt;

  bit_count_max <= '1' when (bit_count = word_size_bits) else '0';
  bit_count_32  <= '1' when (bit_count = to_unsigned(32, 6)) else '0';

  decremented_word_count <= word_count - 1;
  data_to_word_counter   <= decremented_word_count when (word_ct_sel = '1') else count_data_in;

  -- Update word_count on the rising edge of tck_i.
  p_word_cnt : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      word_count <= (others => '0');
    elsif rising_edge(tck_i) then
      if (word_ct_en = '1') then
        word_count <= data_to_word_counter;
      end if;
    end if;

  end process p_word_cnt;

  word_count_zero <= '1' when (word_count = to_unsigned(0, 16)) else '0';
  out_reg_data    <= data_from_internal_reg when (out_reg_data_sel = '1') else ('0' & data_from_biu);

  -- Update data_out_shift_reg on the rising edge of tck_i.
  p_out_shift : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      data_out_shift_reg <= (others => '0');
    elsif rising_edge(tck_i) then
      if (out_reg_ld_en = '1') then
        data_out_shift_reg <= out_reg_data;
      elsif (out_reg_shift_en = '1') then
        data_out_shift_reg <= '0' & data_out_shift_reg(32 downto 1);
      end if;
    end if;

  end process p_out_shift;

  -- Evaluate the TDO mux logic.
  p_tdo_mux : process (tdo_output_sel, biu_ready, data_out_shift_reg, crc_match, crc_serial_out)
  begin

    case tdo_output_sel is

      when "00" => module_tdo_o <= biu_ready;

      when "01" => module_tdo_o <= data_out_shift_reg(0);

      when "10" => module_tdo_o <= crc_match;

      when others => module_tdo_o <= crc_serial_out;

    end case;

  end process p_tdo_mux;

  biu_rst <= rst_i or biu_clr_err;

  -- Connect the AXI4 BIU interface.
  u_axi4_biu : peripheral_dbg_pu_or1k_axi4_biu
    port map (
      tck_i          => tck_i,
      rst_i          => biu_rst,
      data_i         => data_to_biu,
      data_o         => data_from_biu,
      addr_i         => address_counter,
      strobe_i       => biu_strobe,
      rd_wrn_i       => rd_op,
      rdy_o          => biu_ready,
      err_o          => biu_err,
      word_size_i    => word_size_bytes,
      axi4_aclk_i    => axi4_aclk_i,
      axi4_aresetn_i => axi4_aresetn_i,
      axi4_awid_o    => axi4_awid_o,
      axi4_awaddr_o  => axi4_awaddr_o,
      axi4_awlen_o   => axi4_awlen_o,
      axi4_awsize_o  => axi4_awsize_o,
      axi4_awburst_o => axi4_awburst_o,
      axi4_awlock_o  => axi4_awlock_o,
      axi4_awcache_o => axi4_awcache_o,
      axi4_awprot_o  => axi4_awprot_o,
      axi4_awqos_o   => axi4_awqos_o,
      axi4_awvalid_o => axi4_awvalid_o,
      axi4_awready_i => axi4_awready_i,
      axi4_wdata_o   => axi4_wdata_o,
      axi4_wstrb_o   => axi4_wstrb_o,
      axi4_wlast_o   => axi4_wlast_o,
      axi4_wvalid_o  => axi4_wvalid_o,
      axi4_wready_i  => axi4_wready_i,
      axi4_bid_i     => axi4_bid_i,
      axi4_bresp_i   => axi4_bresp_i,
      axi4_bvalid_i  => axi4_bvalid_i,
      axi4_bready_o  => axi4_bready_o,
      axi4_arid_o    => axi4_arid_o,
      axi4_araddr_o  => axi4_araddr_o,
      axi4_arlen_o   => axi4_arlen_o,
      axi4_arsize_o  => axi4_arsize_o,
      axi4_arburst_o => axi4_arburst_o,
      axi4_arlock_o  => axi4_arlock_o,
      axi4_arcache_o => axi4_arcache_o,
      axi4_arprot_o  => axi4_arprot_o,
      axi4_arqos_o   => axi4_arqos_o,
      axi4_arvalid_o => axi4_arvalid_o,
      axi4_arready_i => axi4_arready_i,
      axi4_rid_i     => axi4_rid_i,
      axi4_rdata_i   => axi4_rdata_i,
      axi4_rresp_i   => axi4_rresp_i,
      axi4_rlast_i   => axi4_rlast_i,
      axi4_rvalid_i  => axi4_rvalid_i,
      axi4_rready_o  => axi4_rready_o
    );

  crc_data_in <= tdi_i when (crc_in_sel = '1') else data_out_shift_reg(0);

  -- Connect the AXI4 CRC interface.
  u_axi4_crc : peripheral_dbg_pu_or1k_crc32
    port map (
      clk        => tck_i,
      data       => crc_data_in,
      enable     => crc_en,
      shift      => crc_shift_en,
      clr        => crc_clr,
      rst        => rst_i,
      crc_out    => crc_data_out,
      serial_out => crc_serial_out
    );

  crc_match <= '1' when (data_register_i(52 downto 21) = crc_data_out) else '0';

  -- Update module_state on the rising edge of tck_i.
  p_fsm_seq : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      module_state <= STATE_IDLE;
    elsif rising_edge(tck_i) then
      module_state <= module_next_state;
    end if;

  end process p_fsm_seq;

  -- Compute module_next_state from the current inputs.
  p_fsm_next : process (module_state, module_select_i, module_cmd, update_dr_i, capture_dr_i,
                        operation_in, word_count_zero, bit_count_max, data_register_i,
                        bit_count_32, biu_ready, burst_instruction)
  begin

    case module_state is

      when STATE_IDLE =>

        if (module_cmd = '1' and module_select_i = '1' and update_dr_i = '1' and burst_instruction = '1' and operation_in(2) = '1') then
          module_next_state <= STATE_R_BEGIN;
        elsif (module_cmd = '1' and module_select_i = '1' and update_dr_i = '1' and burst_instruction = '1') then
          module_next_state <= STATE_W_READY;
        else
          module_next_state <= STATE_IDLE;
        end if;

      when STATE_R_BEGIN =>

        if (word_count_zero = '1') then
          module_next_state <= STATE_IDLE;
        else
          module_next_state <= STATE_R_READY;
        end if;

      when STATE_R_READY =>

        if (module_select_i = '1' and capture_dr_i = '1') then
          module_next_state <= STATE_R_STATUS;
        else
          module_next_state <= STATE_R_READY;
        end if;

      when STATE_R_STATUS =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        elsif (biu_ready = '1') then
          module_next_state <= STATE_R_BURST;
        else
          module_next_state <= STATE_R_STATUS;
        end if;

      when STATE_R_BURST =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        elsif (bit_count_max = '1' and word_count_zero = '1') then
          module_next_state <= STATE_R_CRC;
        elsif (bit_count_max = '1' and ADBG_USE_HISPEED = "NONE") then
          module_next_state <= STATE_R_STATUS;
        else
          module_next_state <= STATE_R_BURST;
        end if;

      when STATE_R_CRC =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        else
          module_next_state <= STATE_R_CRC;
        end if;

      when STATE_W_READY =>

        if (word_count_zero = '1') then
          module_next_state <= STATE_IDLE;
        elsif (module_select_i = '1' and capture_dr_i = '1') then
          module_next_state <= STATE_W_WAIT;
        else
          module_next_state <= STATE_W_READY;
        end if;

      when STATE_W_WAIT =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        elsif (module_select_i = '1' and data_register_i(52) = '1') then
          module_next_state <= STATE_W_BURST;
        else
          module_next_state <= STATE_W_WAIT;
        end if;

      when STATE_W_BURST =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        elsif (bit_count_max = '1') then
          if (ADBG_USE_HISPEED /= "NONE") then
            if (word_count_zero = '1') then
              module_next_state <= STATE_W_CRC;
            else
              module_next_state <= STATE_W_BURST;
            end if;
          else
            module_next_state <= STATE_W_STATUS;
          end if;
        else
          module_next_state <= STATE_W_BURST;
        end if;

      when STATE_W_STATUS =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        elsif (word_count_zero = '1') then
          module_next_state <= STATE_W_CRC;
        else
          module_next_state <= STATE_W_BURST;
        end if;

      when STATE_W_CRC =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        elsif (bit_count_32 = '1') then
          module_next_state <= STATE_W_MATCH;
        else
          module_next_state <= STATE_W_CRC;
        end if;

      when STATE_W_MATCH =>

        if (update_dr_i = '1') then
          module_next_state <= STATE_IDLE;
        else
          module_next_state <= STATE_W_MATCH;
        end if;

      when others =>

        module_next_state <= STATE_IDLE;

    end case;

  end process p_fsm_next;

  -- Compute addr_sel, addr_ct_en from the current inputs.
  p_fsm_out : process (module_state, module_next_state, module_select_i, update_dr_i,
                       capture_dr_i, shift_dr_i, word_count_zero, bit_count_max,
                       intreg_instruction, module_cmd, intreg_write, decremented_word_count)
  begin

    addr_sel         <= '1';
    addr_ct_en       <= '0';
    op_reg_en        <= '0';
    bit_ct_en        <= '0';
    bit_ct_rst       <= '0';
    word_ct_sel      <= '1';
    word_ct_en       <= '0';
    out_reg_ld_en    <= '0';
    out_reg_shift_en <= '0';
    tdo_output_sel   <= "01";
    biu_strobe       <= '0';
    crc_clr          <= '0';
    crc_en           <= '0';
    crc_in_sel       <= '0';
    crc_shift_en     <= '0';
    out_reg_data_sel <= '1';
    regsel_ld_en     <= '0';
    intreg_ld_en     <= '0';
    error_reg_en     <= '0';
    biu_clr_err      <= '0';
    top_inhibit_o    <= '0';

    case module_state is

      when STATE_IDLE =>

        addr_sel    <= '0';
        word_ct_sel <= '0';

        if (module_select_i = '1' and shift_dr_i = '1') then
          out_reg_shift_en <= '1';
        end if;

        if (module_select_i = '1' and capture_dr_i = '1') then
          out_reg_data_sel <= '1';
          out_reg_ld_en    <= '1';
        end if;

        if (module_select_i = '1' and module_cmd = '1' and update_dr_i = '1') then
          if (intreg_instruction = '1') then
            regsel_ld_en <= '1';
          end if;
          if (intreg_write = '1') then
            intreg_ld_en <= '1';
          end if;
        end if;

        if (module_next_state /= STATE_IDLE) then
          addr_ct_en <= '1';
          op_reg_en  <= '1';
          bit_ct_rst <= '1';
          word_ct_en <= '1';
          crc_clr    <= '1';
        end if;

      when STATE_R_BEGIN =>

        if (word_count_zero = '0') then
          biu_strobe <= '1';
          addr_sel   <= '1';
          addr_ct_en <= '1';
        end if;

      when STATE_R_READY =>

        null;

      when STATE_R_STATUS =>

        tdo_output_sel <= "00";
        top_inhibit_o  <= '1';

        if (module_next_state = STATE_R_BURST) then
          error_reg_en     <= '1';
          out_reg_data_sel <= '0';
          out_reg_ld_en    <= '1';
          bit_ct_rst       <= '1';
          word_ct_sel      <= '1';
          word_ct_en       <= '1';
          if (decremented_word_count /= to_unsigned(0, 16) and word_count_zero = '0') then
            biu_strobe <= '1';
            addr_sel   <= '1';
            addr_ct_en <= '1';
          end if;
        end if;

      when STATE_R_BURST =>

        tdo_output_sel   <= "01";
        out_reg_shift_en <= '1';
        bit_ct_en        <= '1';
        crc_en           <= '1';
        crc_in_sel       <= '0';
        top_inhibit_o    <= '1';

        if (ADBG_USE_HISPEED /= "NONE" and bit_count_max = '1') then
          error_reg_en     <= '1';
          out_reg_data_sel <= '0';
          out_reg_ld_en    <= '1';
          bit_ct_rst       <= '1';
          word_ct_sel      <= '1';
          word_ct_en       <= '1';
          if (decremented_word_count /= to_unsigned(0, 16) and word_count_zero = '0') then
            biu_strobe <= '1';
            addr_sel   <= '1';
            addr_ct_en <= '1';
          end if;
        end if;

      when STATE_R_CRC =>

        tdo_output_sel <= "11";
        crc_shift_en   <= '1';
        top_inhibit_o  <= '1';

      when STATE_W_READY =>

        null;

      when STATE_W_WAIT =>

        tdo_output_sel <= "01";
        top_inhibit_o  <= '1';

        if (module_next_state = STATE_W_BURST) then
          biu_clr_err <= '1';
          bit_ct_en   <= '1';
          word_ct_sel <= '1';
          word_ct_en  <= '1';
          crc_en      <= '1';
          crc_in_sel  <= '1';
        end if;

      when STATE_W_BURST =>

        bit_ct_en      <= '1';
        tdo_output_sel <= "01";
        crc_en         <= '1';
        crc_in_sel     <= '1';
        top_inhibit_o  <= '1';

        if (ADBG_USE_HISPEED /= "NONE" and bit_count_max = '1') then
          error_reg_en <= '1';
          bit_ct_rst   <= '1';
          biu_strobe   <= '1';
          addr_ct_en   <= '1';
          word_ct_sel  <= '1';
          word_ct_en   <= '1';
        end if;

      when STATE_W_STATUS =>

        tdo_output_sel <= "00";
        error_reg_en   <= '1';
        biu_strobe     <= '1';
        word_ct_sel    <= '1';
        word_ct_en     <= '1';
        bit_ct_rst     <= '1';
        addr_ct_en     <= '1';
        top_inhibit_o  <= '1';

      when STATE_W_CRC =>

        bit_ct_en     <= '1';
        top_inhibit_o <= '1';

        if (module_next_state = STATE_W_MATCH) then
          tdo_output_sel <= "10";
        end if;

      when STATE_W_MATCH =>

        tdo_output_sel <= "10";
        top_inhibit_o  <= '1';

        if (module_next_state = STATE_IDLE) then
          error_reg_en <= '1';
        end if;

      when others =>

        null;

    end case;

  end process p_fsm_out;

end architecture rtl;
