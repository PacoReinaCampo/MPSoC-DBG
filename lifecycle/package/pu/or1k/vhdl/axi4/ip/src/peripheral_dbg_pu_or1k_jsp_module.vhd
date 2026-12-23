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

-- Decode JTAG serial port transfers.

entity peripheral_dbg_pu_or1k_jsp_module is
  generic (
    -- Enable serial transfers spanning multiple bytes.
    ADBG_JSP_SUPPORT_MULTI : string := "ENABLED"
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
    debug_select_i  : in    std_logic;
    module_select_i : in    std_logic;
    top_inhibit_o   : out   std_logic;
    rst_i           : in    std_logic;

    -- AMBA4 AXI4 Bus Interface slave
    axi4_aclk_i    : in    std_logic;
    axi4_aresetn_i : in    std_logic;
    axi4_awid_i    : in    std_logic_vector(3 downto 0);
    axi4_awaddr_i  : in    std_logic_vector(31 downto 0);
    axi4_awlen_i   : in    std_logic_vector(7 downto 0);
    axi4_awsize_i  : in    std_logic_vector(2 downto 0);
    axi4_awburst_i : in    std_logic_vector(1 downto 0);
    axi4_awlock_i  : in    std_logic;
    axi4_awcache_i : in    std_logic_vector(3 downto 0);
    axi4_awprot_i  : in    std_logic_vector(2 downto 0);
    axi4_awqos_i   : in    std_logic_vector(3 downto 0);
    axi4_awvalid_i : in    std_logic;
    axi4_awready_o : out   std_logic;
    axi4_wdata_i   : in    std_logic_vector(31 downto 0);
    axi4_wstrb_i   : in    std_logic_vector(3 downto 0);
    axi4_wlast_i   : in    std_logic;
    axi4_wvalid_i  : in    std_logic;
    axi4_wready_o  : out   std_logic;
    axi4_bid_o     : out   std_logic_vector(3 downto 0);
    axi4_bresp_o   : out   std_logic_vector(1 downto 0);
    axi4_bvalid_o  : out   std_logic;
    axi4_bready_i  : in    std_logic;
    axi4_arid_i    : in    std_logic_vector(3 downto 0);
    axi4_araddr_i  : in    std_logic_vector(31 downto 0);
    axi4_arlen_i   : in    std_logic_vector(7 downto 0);
    axi4_arsize_i  : in    std_logic_vector(2 downto 0);
    axi4_arburst_i : in    std_logic_vector(1 downto 0);
    axi4_arlock_i  : in    std_logic;
    axi4_arcache_i : in    std_logic_vector(3 downto 0);
    axi4_arprot_i  : in    std_logic_vector(2 downto 0);
    axi4_arqos_i   : in    std_logic_vector(3 downto 0);
    axi4_arvalid_i : in    std_logic;
    axi4_arready_o : out   std_logic;
    axi4_rid_o     : out   std_logic_vector(3 downto 0);
    axi4_rdata_o   : out   std_logic_vector(31 downto 0);
    axi4_rresp_o   : out   std_logic_vector(1 downto 0);
    axi4_rlast_o   : out   std_logic;
    axi4_rvalid_o  : out   std_logic;
    axi4_rready_i  : in    std_logic;
    int_o          : out   std_logic
  );
end entity peripheral_dbg_pu_or1k_jsp_module;

-- Implement the or1k JSP module datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_jsp_module is

  -- State encodings for the transfer sequencer.
  constant STATE_RD_IDLE   : std_logic_vector(2 downto 0) := "000";
  constant STATE_RD_COUNTS : std_logic_vector(2 downto 0) := "001";
  constant STATE_RD_RDACK  : std_logic_vector(2 downto 0) := "010";
  constant STATE_RD_XFER   : std_logic_vector(2 downto 0) := "011";

  -- State encodings for the transfer sequencer.
  constant STATE_WR_IDLE   : std_logic_vector(2 downto 0) := "000";
  constant STATE_WR_WAIT   : std_logic_vector(2 downto 0) := "001";
  constant STATE_WR_COUNTS : std_logic_vector(2 downto 0) := "010";
  constant STATE_WR_XFER   : std_logic_vector(2 downto 0) := "011";

  component peripheral_dbg_pu_or1k_jsp_biu is
    port (
      -- A high push control writes a byte. A low level removes the oldest byte when enabled.
      tck_i             : in    std_logic;
      rst_i             : in    std_logic;
      data_i            : in    std_logic_vector(7 downto 0);
      data_o            : out   std_logic_vector(7 downto 0);
      bytes_free_o      : out   std_logic_vector(3 downto 0);
      bytes_available_o : out   std_logic_vector(3 downto 0);
      rd_strobe_i       : in    std_logic;
      wr_strobe_i       : in    std_logic;
      debug_select_i    : in    std_logic;
      axi4_aclk_i       : in    std_logic;
      axi4_aresetn_i    : in    std_logic;
      axi4_awid_i       : in    std_logic_vector(3 downto 0);
      axi4_awaddr_i     : in    std_logic_vector(31 downto 0);
      axi4_awlen_i      : in    std_logic_vector(7 downto 0);
      axi4_awsize_i     : in    std_logic_vector(2 downto 0);
      axi4_awburst_i    : in    std_logic_vector(1 downto 0);
      axi4_awlock_i     : in    std_logic;
      axi4_awcache_i    : in    std_logic_vector(3 downto 0);
      axi4_awprot_i     : in    std_logic_vector(2 downto 0);
      axi4_awqos_i      : in    std_logic_vector(3 downto 0);
      axi4_awvalid_i    : in    std_logic;
      axi4_awready_o    : out   std_logic;
      axi4_wdata_i      : in    std_logic_vector(31 downto 0);
      axi4_wstrb_i      : in    std_logic_vector(3 downto 0);
      axi4_wlast_i      : in    std_logic;
      axi4_wvalid_i     : in    std_logic;
      axi4_wready_o     : out   std_logic;
      axi4_bid_o        : out   std_logic_vector(3 downto 0);
      axi4_bresp_o      : out   std_logic_vector(1 downto 0);
      axi4_bvalid_o     : out   std_logic;
      axi4_bready_i     : in    std_logic;
      axi4_arid_i       : in    std_logic_vector(3 downto 0);
      axi4_araddr_i     : in    std_logic_vector(31 downto 0);
      axi4_arlen_i      : in    std_logic_vector(7 downto 0);
      axi4_arsize_i     : in    std_logic_vector(2 downto 0);
      axi4_arburst_i    : in    std_logic_vector(1 downto 0);
      axi4_arlock_i     : in    std_logic;
      axi4_arcache_i    : in    std_logic_vector(3 downto 0);
      axi4_arprot_i     : in    std_logic_vector(2 downto 0);
      axi4_arqos_i      : in    std_logic_vector(3 downto 0);
      axi4_arvalid_i    : in    std_logic;
      axi4_arready_o    : out   std_logic;
      axi4_rid_o        : out   std_logic_vector(3 downto 0);
      axi4_rdata_o      : out   std_logic_vector(31 downto 0);
      axi4_rresp_o      : out   std_logic_vector(1 downto 0);
      axi4_rlast_o      : out   std_logic;
      axi4_rvalid_o     : out   std_logic;
      axi4_rready_i     : in    std_logic;
      int_o             : out   std_logic
    );
  end component;

  -- Shift outgoing data toward the serial output.
  signal read_bit_count     : unsigned(3 downto 0);
  signal write_bit_count    : unsigned(3 downto 0);
  signal input_word_count   : unsigned(3 downto 0);
  signal output_word_count  : unsigned(3 downto 0);
  signal user_word_count    : unsigned(3 downto 0);
  signal data_out_shift_reg : std_logic_vector(7 downto 0);

  -- Coordinate serial bit counting and bus transfer strobes.
  signal rd_bit_ct_en     : std_logic;
  signal rd_bit_ct_rst    : std_logic;
  signal wr_bit_ct_en     : std_logic;
  signal wr_bit_ct_rst    : std_logic;
  signal in_word_ct_sel   : std_logic;
  signal out_word_ct_sel  : std_logic;
  signal in_word_ct_en    : std_logic;
  signal out_word_ct_en   : std_logic;
  signal user_word_ct_en  : std_logic;
  signal user_word_ct_sel : std_logic;
  signal out_reg_ld_en    : std_logic;
  signal out_reg_shift_en : std_logic;
  signal out_reg_data_sel : std_logic;
  signal biu_rd_strobe    : std_logic;
  signal biu_wr_strobe    : std_logic;

  -- Track the bit position within each serial word.
  signal in_word_count_zero   : std_logic;
  signal out_word_count_zero  : std_logic;
  signal user_word_count_zero : std_logic;
  signal rd_bit_count_max     : std_logic;
  signal wr_bit_count_max     : std_logic;

  -- Byte counts for the serial transfer.
  signal data_to_in_word_counter     : unsigned(3 downto 0);
  signal data_to_out_word_counter    : unsigned(3 downto 0);
  signal data_to_user_word_counter   : unsigned(3 downto 0);
  signal decremented_in_word_count   : unsigned(3 downto 0);
  signal decremented_out_word_count  : unsigned(3 downto 0);
  signal decremented_user_word_count : unsigned(3 downto 0);
  signal count_data_in               : unsigned(3 downto 0);
  signal data_to_biu                 : std_logic_vector(7 downto 0);
  signal data_from_biu               : std_logic_vector(7 downto 0);
  signal biu_space_available         : std_logic_vector(3 downto 0);
  signal biu_bytes_available         : std_logic_vector(3 downto 0);
  signal count_data_from_biu         : std_logic_vector(7 downto 0);
  signal out_reg_data                : std_logic_vector(7 downto 0);

  -- Current state and decoded transition.
  signal wr_module_state      : std_logic_vector(2 downto 0);
  signal wr_module_next_state : std_logic_vector(2 downto 0);
  signal rd_module_state      : std_logic_vector(2 downto 0);
  signal rd_module_next_state : std_logic_vector(2 downto 0);

begin

  count_data_from_biu <= biu_bytes_available & biu_space_available;
  count_data_in       <= unsigned(tdi_i & data_register_i(52 downto 50));
  data_to_biu         <= tdi_i & data_register_i(52 downto 46);
  top_inhibit_o       <= '0';

  -- Update write_bit_count on the rising edge of tck_i.
  p_wr_bit : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      write_bit_count <= (others => '0');
    elsif rising_edge(tck_i) then
      if (wr_bit_ct_rst = '1') then
        write_bit_count <= (others => '0');
      elsif (wr_bit_ct_en = '1') then
        write_bit_count <= write_bit_count + 1;
      end if;
    end if;

  end process p_wr_bit;

  wr_bit_count_max <= '1' when (write_bit_count = to_unsigned(7, 4)) else '0';

  -- Update read_bit_count on the rising edge of tck_i.
  p_rd_bit : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      read_bit_count <= (others => '0');
    elsif rising_edge(tck_i) then
      if (rd_bit_ct_rst = '1') then
        read_bit_count <= (others => '0');
      elsif (rd_bit_ct_en = '1') then
        read_bit_count <= read_bit_count + 1;
      end if;
    end if;

  end process p_rd_bit;

  rd_bit_count_max <= '1' when (read_bit_count = to_unsigned(7, 4)) else '0';

  decremented_in_word_count <= input_word_count - 1;
  data_to_in_word_counter   <= decremented_in_word_count when (in_word_ct_sel = '1') else unsigned(biu_space_available);

  -- Update input_word_count on the rising edge of tck_i.
  p_in_word : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      input_word_count <= (others => '0');
    elsif rising_edge(tck_i) then
      if (in_word_ct_en = '1') then
        input_word_count <= data_to_in_word_counter;
      end if;
    end if;

  end process p_in_word;

  in_word_count_zero <= '1' when (input_word_count = to_unsigned(0, 4)) else '0';

  decremented_out_word_count <= output_word_count - 1;
  data_to_out_word_counter   <= decremented_out_word_count when (out_word_ct_sel = '1') else unsigned(biu_bytes_available);

  -- Update output_word_count on the rising edge of tck_i.
  p_out_word : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      output_word_count <= (others => '0');
    elsif rising_edge(tck_i) then
      if (out_word_ct_en = '1') then
        output_word_count <= data_to_out_word_counter;
      end if;
    end if;

  end process p_out_word;

  out_word_count_zero <= '1' when (output_word_count = to_unsigned(0, 4)) else '0';

  decremented_user_word_count <= user_word_count - 1;
  data_to_user_word_counter   <= decremented_user_word_count when (user_word_ct_sel = '1') else count_data_in;

  -- Update user_word_count on the rising edge of tck_i.
  p_user_word : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      user_word_count <= (others => '0');
    elsif rising_edge(tck_i) then
      if (user_word_ct_en = '1') then
        user_word_count <= data_to_user_word_counter;
      end if;
    end if;

  end process p_user_word;

  user_word_count_zero <= '1' when (user_word_count = to_unsigned(0, 4)) else '0';
  out_reg_data         <= count_data_from_biu when (out_reg_data_sel = '1') else data_from_biu;

  -- Update data_out_shift_reg on the rising edge of tck_i.
  p_out_shift : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      data_out_shift_reg <= (others => '0');
    elsif rising_edge(tck_i) then
      if (out_reg_ld_en = '1') then
        data_out_shift_reg <= out_reg_data;
      elsif (out_reg_shift_en = '1') then
        data_out_shift_reg <= '0' & data_out_shift_reg(7 downto 1);
      end if;
    end if;

  end process p_out_shift;

  module_tdo_o <= data_out_shift_reg(0);

  -- Connect the JSP AXI4 interface.
  u_jsp_axi4 : peripheral_dbg_pu_or1k_jsp_biu
    port map (
      tck_i             => tck_i,
      rst_i             => rst_i,
      data_i            => data_to_biu,
      data_o            => data_from_biu,
      bytes_available_o => biu_bytes_available,
      bytes_free_o      => biu_space_available,
      rd_strobe_i       => biu_rd_strobe,
      wr_strobe_i       => biu_wr_strobe,
      debug_select_i    => debug_select_i,
      axi4_aclk_i       => axi4_aclk_i,
      axi4_aresetn_i    => axi4_aresetn_i,
      axi4_awid_i       => axi4_awid_i,
      axi4_awaddr_i     => axi4_awaddr_i,
      axi4_awlen_i      => axi4_awlen_i,
      axi4_awsize_i     => axi4_awsize_i,
      axi4_awburst_i    => axi4_awburst_i,
      axi4_awlock_i     => axi4_awlock_i,
      axi4_awcache_i    => axi4_awcache_i,
      axi4_awprot_i     => axi4_awprot_i,
      axi4_awqos_i      => axi4_awqos_i,
      axi4_awvalid_i    => axi4_awvalid_i,
      axi4_awready_o    => axi4_awready_o,
      axi4_wdata_i      => axi4_wdata_i,
      axi4_wstrb_i      => axi4_wstrb_i,
      axi4_wlast_i      => axi4_wlast_i,
      axi4_wvalid_i     => axi4_wvalid_i,
      axi4_wready_o     => axi4_wready_o,
      axi4_bid_o        => axi4_bid_o,
      axi4_bresp_o      => axi4_bresp_o,
      axi4_bvalid_o     => axi4_bvalid_o,
      axi4_bready_i     => axi4_bready_i,
      axi4_arid_i       => axi4_arid_i,
      axi4_araddr_i     => axi4_araddr_i,
      axi4_arlen_i      => axi4_arlen_i,
      axi4_arsize_i     => axi4_arsize_i,
      axi4_arburst_i    => axi4_arburst_i,
      axi4_arlock_i     => axi4_arlock_i,
      axi4_arcache_i    => axi4_arcache_i,
      axi4_arprot_i     => axi4_arprot_i,
      axi4_arqos_i      => axi4_arqos_i,
      axi4_arvalid_i    => axi4_arvalid_i,
      axi4_arready_o    => axi4_arready_o,
      axi4_rid_o        => axi4_rid_o,
      axi4_rdata_o      => axi4_rdata_o,
      axi4_rresp_o      => axi4_rresp_o,
      axi4_rlast_o      => axi4_rlast_o,
      axi4_rvalid_o     => axi4_rvalid_o,
      axi4_rready_i     => axi4_rready_i,
      int_o             => int_o
    );

  -- Input Control FSM
  p_wr_seq : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      wr_module_state <= STATE_WR_IDLE;
    elsif rising_edge(tck_i) then
      wr_module_state <= wr_module_next_state;
    end if;

  end process p_wr_seq;

  -- Compute wr_module_next_state from the current inputs.
  p_wr_next : process (wr_module_state, module_select_i, update_dr_i, capture_dr_i, wr_bit_count_max, tdi_i)
  begin

    case wr_module_state is

      when STATE_WR_IDLE =>

        if (module_select_i = '1' and capture_dr_i = '1') then
          if (ADBG_JSP_SUPPORT_MULTI /= "NONE") then
            wr_module_next_state <= STATE_WR_WAIT;
          else
            wr_module_next_state <= STATE_WR_COUNTS;
          end if;
        else
          wr_module_next_state <= STATE_WR_IDLE;
        end if;

      when STATE_WR_WAIT =>

        if (update_dr_i = '1') then
          wr_module_next_state <= STATE_WR_IDLE;
        elsif (module_select_i = '1' and tdi_i = '1') then
          wr_module_next_state <= STATE_WR_COUNTS;
        else
          wr_module_next_state <= STATE_WR_WAIT;
        end if;

      when STATE_WR_COUNTS =>

        if (update_dr_i = '1') then
          wr_module_next_state <= STATE_WR_IDLE;
        elsif (wr_bit_count_max = '1') then
          wr_module_next_state <= STATE_WR_XFER;
        else
          wr_module_next_state <= STATE_WR_COUNTS;
        end if;

      when STATE_WR_XFER =>

        if (update_dr_i = '1') then
          wr_module_next_state <= STATE_WR_IDLE;
        else
          wr_module_next_state <= STATE_WR_XFER;
        end if;

      when others =>

        wr_module_next_state <= STATE_WR_IDLE;

    end case;

  end process p_wr_next;

  -- Compute wr_bit_ct_en, wr_bit_ct_rst from the current inputs.
  p_wr_out : process (wr_module_state, wr_module_next_state, shift_dr_i, in_word_count_zero,
                      wr_bit_count_max, user_word_count_zero)
  begin

    wr_bit_ct_en     <= '0';
    wr_bit_ct_rst    <= '0';
    in_word_ct_sel   <= '0';
    user_word_ct_sel <= '0';
    in_word_ct_en    <= '0';
    user_word_ct_en  <= '0';
    biu_wr_strobe    <= '0';

    case wr_module_state is

      when STATE_WR_IDLE =>

        in_word_ct_sel <= '0';

        if (wr_module_next_state /= STATE_WR_IDLE) then
          wr_bit_ct_rst <= '1';
          in_word_ct_en <= '1';
        end if;

      when STATE_WR_WAIT =>

        wr_bit_ct_en <= '0';

      when STATE_WR_COUNTS =>

        if (shift_dr_i = '1') then
          wr_bit_ct_en     <= '1';
          user_word_ct_sel <= '0';
          if (wr_bit_count_max = '1') then
            wr_bit_ct_rst   <= '1';
            user_word_ct_en <= '1';
          end if;
        end if;

      when STATE_WR_XFER =>

        if (shift_dr_i = '1') then
          wr_bit_ct_en     <= '1';
          in_word_ct_sel   <= '1';
          user_word_ct_sel <= '1';
          if (wr_bit_count_max = '1') then
            wr_bit_ct_rst <= '1';
            if (in_word_count_zero = '0' and user_word_count_zero = '0') then
              biu_wr_strobe   <= '1';
              in_word_ct_en   <= '1';
              user_word_ct_en <= '1';
            end if;
          end if;
        end if;

      when others =>

        null;

    end case;

  end process p_wr_out;

  -- Output Control FSM
  p_rd_seq : process (tck_i, rst_i)
  begin

    if (rst_i = '1') then
      rd_module_state <= STATE_RD_IDLE;
    elsif rising_edge(tck_i) then
      rd_module_state <= rd_module_next_state;
    end if;

  end process p_rd_seq;

  -- Compute rd_module_next_state from the current inputs.
  p_rd_next : process (rd_module_state, module_select_i, update_dr_i, capture_dr_i, rd_bit_count_max)
  begin

    case rd_module_state is

      when STATE_RD_IDLE =>

        if (module_select_i = '1' and capture_dr_i = '1') then
          rd_module_next_state <= STATE_RD_COUNTS;
        else
          rd_module_next_state <= STATE_RD_IDLE;
        end if;

      when STATE_RD_COUNTS =>

        if (update_dr_i = '1') then
          rd_module_next_state <= STATE_RD_IDLE;
        elsif (rd_bit_count_max = '1') then
          rd_module_next_state <= STATE_RD_RDACK;
        else
          rd_module_next_state <= STATE_RD_COUNTS;
        end if;

      when STATE_RD_RDACK =>

        if (update_dr_i = '1') then
          rd_module_next_state <= STATE_RD_IDLE;
        else
          rd_module_next_state <= STATE_RD_XFER;
        end if;

      when STATE_RD_XFER =>

        if (update_dr_i = '1') then
          rd_module_next_state <= STATE_RD_IDLE;
        elsif (rd_bit_count_max = '1') then
          rd_module_next_state <= STATE_RD_RDACK;
        else
          rd_module_next_state <= STATE_RD_XFER;
        end if;

      when others =>

        rd_module_next_state <= STATE_RD_IDLE;

    end case;

  end process p_rd_next;

  -- Compute rd_bit_ct_en, rd_bit_ct_rst from the current inputs.
  p_rd_out : process (rd_module_state, rd_module_next_state, shift_dr_i, out_word_count_zero, rd_bit_count_max)
  begin

    rd_bit_ct_en     <= '0';
    rd_bit_ct_rst    <= '0';
    out_word_ct_sel  <= '0';
    out_word_ct_en   <= '0';
    out_reg_ld_en    <= '0';
    out_reg_shift_en <= '0';
    out_reg_data_sel <= '0';
    biu_rd_strobe    <= '0';

    case rd_module_state is

      when STATE_RD_IDLE =>

        out_reg_data_sel <= '1';
        out_word_ct_sel  <= '0';

        if (rd_module_next_state /= STATE_RD_IDLE) then
          out_reg_ld_en  <= '1';
          rd_bit_ct_rst  <= '1';
          out_word_ct_en <= '1';
        end if;

      when STATE_RD_COUNTS =>

        if (shift_dr_i = '1') then
          rd_bit_ct_en     <= '1';
          out_reg_shift_en <= '1';
          if (rd_bit_count_max = '1') then
            rd_bit_ct_rst <= '1';
            if (out_word_count_zero = '0') then
              out_reg_ld_en    <= '1';
              out_reg_shift_en <= '0';
            end if;
          end if;
        end if;

      when STATE_RD_RDACK =>

        if (shift_dr_i = '1') then
          rd_bit_ct_en     <= '1';
          out_reg_shift_en <= '1';
          out_reg_data_sel <= '0';
          if (out_word_count_zero = '0') then
            biu_rd_strobe <= '1';
          end if;
        end if;

      when STATE_RD_XFER =>

        if (shift_dr_i = '1') then
          rd_bit_ct_en     <= '1';
          out_word_ct_sel  <= '1';
          out_reg_shift_en <= '1';
          out_reg_data_sel <= '0';
          if (rd_bit_count_max = '1') then
            rd_bit_ct_rst <= '1';
            if (out_word_count_zero = '0') then
              out_reg_ld_en    <= '1';
              out_reg_shift_en <= '0';
              out_word_ct_en   <= '1';
            end if;
          end if;
        end if;

      when others =>

        null;

    end case;

  end process p_rd_out;

end architecture rtl;
