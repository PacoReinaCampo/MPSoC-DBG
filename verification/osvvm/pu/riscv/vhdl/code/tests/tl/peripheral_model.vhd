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
--              PU-RISCV                                                       --
--              TileLink Bus Interface                                        --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2018-2025 by the author(s)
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
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library osvvm;
use osvvm.CoveragePkg.all;

package peripheral_osvvm_model_pkg is

  type word4_t is array (0 to 3) of std_logic_vector(31 downto 0);

  function adbg_crc32(crc_in : std_logic_vector(31 downto 0); data_in : std_logic_vector(31 downto 0); nbits : integer) return std_logic_vector;

  procedure jtag_tick(
    signal tms_s   : out std_logic;
    signal tdi_s   : out std_logic;
    signal tck_s   : out std_logic;
    signal tdo_s   : in  std_logic;
    constant tms_v : in  std_logic;
    constant tdi_v : in  std_logic;
    variable tdo_v : out std_logic
  );

  procedure jtag_init_debug(
    signal tms_s    : out std_logic;
    signal tdi_s    : out std_logic;
    signal tck_s    : out std_logic;
    signal tdo_s    : in  std_logic;
    constant mod_id : in  std_logic_vector(1 downto 0)
  );

  procedure adbg_send_cmd(
    signal tms_s   : out std_logic;
    signal tdi_s   : out std_logic;
    signal tck_s   : out std_logic;
    signal tdo_s   : in  std_logic;
    constant op    : in  std_logic_vector(3 downto 0);
    constant addr  : in  std_logic_vector(31 downto 0);
    constant cnt   : in  std_logic_vector(15 downto 0)
  );

  procedure adbg_burst_write32(
    signal tms_s    : out std_logic;
    signal tdi_s    : out std_logic;
    signal tck_s    : out std_logic;
    signal tdo_s    : in  std_logic;
    constant addr   : in  std_logic_vector(31 downto 0);
    constant words  : in  word4_t;
    constant nwords : in  integer;
    variable crc_ok : out std_logic
  );

  procedure adbg_burst_read32(
    signal tms_s    : out std_logic;
    signal tdi_s    : out std_logic;
    signal tck_s    : out std_logic;
    signal tdo_s    : in  std_logic;
    constant addr   : in  std_logic_vector(31 downto 0);
    variable words  : out word4_t;
    constant nwords : in  integer;
    variable crc_ok : out std_logic
  );

  constant COV_BIN_BURST_WRITE  : natural := 0;
  constant COV_BIN_BURST_READ   : natural := 1;
  constant COV_BIN_SINGLE_WRITE : natural := 2;
  constant COV_BIN_SINGLE_READ  : natural := 3;

  subtype bus_cov_bins_t is CovBinType(0 to 3);

  function init_bus_cov return bus_cov_bins_t;
  procedure mark_bus_bin(variable bins : inout bus_cov_bins_t; constant idx : in natural);
  function all_bus_bins_covered(bins : bus_cov_bins_t) return boolean;
  function next_lfsr32(s : std_logic_vector(31 downto 0)) return std_logic_vector;
end package peripheral_osvvm_model_pkg;

package body peripheral_osvvm_model_pkg is

  function adbg_crc32(crc_in : std_logic_vector(31 downto 0); data_in : std_logic_vector(31 downto 0); nbits : integer) return std_logic_vector is
    variable c  : std_logic_vector(31 downto 0) := crc_in;
    variable fb : std_logic;
  begin
    for i in 0 to nbits - 1 loop
      fb := data_in(i) xor c(0);
      c  := '0' & c(31 downto 1);
      if fb = '1' then
        c := c xor X"EDB88320";
      end if;
    end loop;
    return c;
  end function;

  procedure jtag_tick(
    signal tms_s   : out std_logic;
    signal tdi_s   : out std_logic;
    signal tck_s   : out std_logic;
    signal tdo_s   : in  std_logic;
    constant tms_v : in  std_logic;
    constant tdi_v : in  std_logic;
    variable tdo_v : out std_logic
  ) is
  begin
    tms_s <= tms_v;
    tdi_s <= tdi_v;
    wait for 50 ns;
    tck_s <= '1';
    wait for 1 ns;
    tdo_v := tdo_s;
    wait for 49 ns;
    tck_s <= '0';
  end procedure;

  procedure jtag_init_debug(
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    constant mod_id : in std_logic_vector(1 downto 0)
  ) is
    variable d : std_logic;
    variable ir : std_logic_vector(3 downto 0) := "1000";
    variable sel : std_logic_vector(2 downto 0) := '1' & mod_id;
  begin
    for k in 0 to 5 loop jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d); end loop;
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    -- IR scan DEBUG
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    for k in 0 to 3 loop
      if k = 3 then jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', ir(k), d);
      else          jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', ir(k), d); end if;
    end loop;
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    -- DR scan module select
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    for k in 0 to 2 loop
      if k = 2 then jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', sel(k), d);
      else          jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', sel(k), d); end if;
    end loop;
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
  end procedure;

  procedure adbg_send_cmd(
    signal tms_s   : out std_logic;
    signal tdi_s   : out std_logic;
    signal tck_s   : out std_logic;
    signal tdo_s   : in  std_logic;
    constant op    : in  std_logic_vector(3 downto 0);
    constant addr  : in  std_logic_vector(31 downto 0);
    constant cnt   : in  std_logic_vector(15 downto 0)
  ) is
    variable cmd : std_logic_vector(52 downto 0) := '0' & op & addr & cnt;
    variable d   : std_logic;
  begin
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    for k in 0 to 52 loop
      if k = 52 then jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', cmd(k), d);
      else           jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', cmd(k), d); end if;
    end loop;
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
  end procedure;

  procedure adbg_burst_write32(
    signal tms_s    : out std_logic;
    signal tdi_s    : out std_logic;
    signal tck_s    : out std_logic;
    signal tdo_s    : in  std_logic;
    constant addr   : in  std_logic_vector(31 downto 0);
    constant words  : in  word4_t;
    constant nwords : in  integer;
    variable crc_ok : out std_logic
  ) is
    variable crc : std_logic_vector(31 downto 0) := X"FFFFFFFF";
    variable d   : std_logic;
  begin
    adbg_send_cmd(tms_s, tdi_s, tck_s, tdo_s, X"3", addr, std_logic_vector(to_unsigned(nwords, 16)));
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '1', d); -- start bit
    for w in 0 to nwords - 1 loop
      crc := adbg_crc32(crc, words(w), 32);
      for b in 0 to 31 loop
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', words(w)(b), d);
      end loop;
    end loop;
    for b in 0 to 31 loop
      jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', crc(b), d);
    end loop;
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', crc_ok);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
  end procedure;

  procedure adbg_burst_read32(
    signal tms_s    : out std_logic;
    signal tdi_s    : out std_logic;
    signal tck_s    : out std_logic;
    signal tdo_s    : in  std_logic;
    constant addr   : in  std_logic_vector(31 downto 0);
    variable words  : out word4_t;
    constant nwords : in  integer;
    variable crc_ok : out std_logic
  ) is
    variable crc_calc : std_logic_vector(31 downto 0) := X"FFFFFFFF";
    variable crc_read : std_logic_vector(31 downto 0) := (others => '0');
    variable wtmp     : std_logic_vector(31 downto 0);
    variable d, tb    : std_logic;
    variable wait_c   : integer := 0;
  begin
    words := (others => (others => '0'));
    adbg_send_cmd(tms_s, tdi_s, tck_s, tdo_s, X"7", addr, std_logic_vector(to_unsigned(nwords, 16)));
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    tb := '0';
    while tb /= '1' and wait_c < 128 loop
      jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', tb);
      wait_c := wait_c + 1;
    end loop;
    assert tb = '1' report "Timeout waiting for read status bit" severity failure;
    for w in 0 to nwords - 1 loop
      wtmp := (others => '0');
      for b in 0 to 31 loop
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', tb);
        wtmp(b) := tb;
      end loop;
      words(w) := wtmp;
      crc_calc := adbg_crc32(crc_calc, wtmp, 32);
    end loop;
    for b in 0 to 31 loop
      if b = 31 then jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', tb);
      else           jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', tb); end if;
      crc_read(b) := tb;
    end loop;
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', d);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', d);
    if crc_read = crc_calc then crc_ok := '1'; else crc_ok := '0'; end if;
  end procedure;

  function init_bus_cov return bus_cov_bins_t is
    variable res : bus_cov_bins_t;
  begin
    for i in res'range loop
      res(i) := (BinVal => (1 => (min => i, max => i)), Action => COV_COUNT, Count => 0, AtLeast => 1, Weight => 1);
    end loop;
    return res;
  end function;

  procedure mark_bus_bin(variable bins : inout bus_cov_bins_t; constant idx : in natural) is
  begin
    bins(idx).Count := bins(idx).Count + 1;
  end procedure;

  function all_bus_bins_covered(bins : bus_cov_bins_t) return boolean is
  begin
    for i in bins'range loop
      if bins(i).Count < bins(i).AtLeast then return false; end if;
    end loop;
    return true;
  end function;

  function next_lfsr32(s : std_logic_vector(31 downto 0)) return std_logic_vector is
    variable fb : std_logic;
  begin
    fb := s(31) xor s(21) xor s(1) xor s(0);
    return s(30 downto 0) & fb;
  end function;
end package body peripheral_osvvm_model_pkg;

library ieee;
use ieee.std_logic_1164.all;

entity tap_top is
  port (
    tms_pad_i               : in  std_logic;
    tck_pad_i               : in  std_logic;
    trst_pad_i              : in  std_logic;
    tdi_pad_i               : in  std_logic;
    tdo_pad_o               : out std_logic;
    tdo_padoe_o             : out std_logic;
    shift_dr_o              : out std_logic;
    pause_dr_o              : out std_logic;
    update_dr_o             : out std_logic;
    capture_dr_o            : out std_logic;
    tlr_o                   : out std_logic;
    extest_select_o         : out std_logic;
    sample_preload_select_o : out std_logic;
    mbist_select_o          : out std_logic;
    debug_select_o          : out std_logic;
    tdo_o                   : out std_logic;
    debug_tdi_i             : in  std_logic;
    bs_chain_tdi_i          : in  std_logic;
    mbist_tdi_i             : in  std_logic
  );
end entity tap_top;

architecture rtl of tap_top is
  type tap_state_t is (
    TLR, RTI,
    SEL_DR, CAP_DR, SH_DR, EX1_DR, PAUSE_DR, EX2_DR, UPD_DR,
    SEL_IR, CAP_IR, SH_IR, EX1_IR, PAUSE_IR, EX2_IR, UPD_IR
  );
  signal state      : tap_state_t := TLR;
  signal ir_shift   : std_logic_vector(3 downto 0) := "0010";
  signal ir_latched : std_logic_vector(3 downto 0) := "0010";
  signal bypass_reg : std_logic := '0';
  signal tdo_mux    : std_logic := '0';
begin
  tdo_o                   <= tdi_pad_i;
  tlr_o                   <= '1' when state = TLR      else '0';
  capture_dr_o            <= '1' when state = CAP_DR   else '0';
  shift_dr_o              <= '1' when state = SH_DR    else '0';
  pause_dr_o              <= '1' when state = PAUSE_DR else '0';
  update_dr_o             <= '1' when state = UPD_DR   else '0';
  extest_select_o         <= '1' when ir_latched = "0000" else '0';
  sample_preload_select_o <= '1' when ir_latched = "0001" else '0';
  debug_select_o          <= '1' when ir_latched = "1000" else '0';
  mbist_select_o          <= '1' when ir_latched = "1001" else '0';

  p_fsm : process (tck_pad_i, trst_pad_i)
  begin
    if trst_pad_i = '1' then
      state      <= TLR;
      ir_shift   <= "0010";
      bypass_reg <= '0';
    elsif rising_edge(tck_pad_i) then
      case state is
        when TLR      => if tms_pad_i = '0' then state <= RTI;      end if;
        when RTI      => if tms_pad_i = '1' then state <= SEL_DR;   end if;
        when SEL_DR   => if tms_pad_i = '1' then state <= SEL_IR;   else state <= CAP_DR;   end if;
        when CAP_DR   => if tms_pad_i = '1' then state <= EX1_DR;   else state <= SH_DR;    end if;
        when SH_DR    => if tms_pad_i = '1' then state <= EX1_DR;   end if;
        when EX1_DR   => if tms_pad_i = '1' then state <= UPD_DR;   else state <= PAUSE_DR; end if;
        when PAUSE_DR => if tms_pad_i = '1' then state <= EX2_DR;   end if;
        when EX2_DR   => if tms_pad_i = '1' then state <= UPD_DR;   else state <= SH_DR;    end if;
        when UPD_DR   => if tms_pad_i = '1' then state <= SEL_DR;   else state <= RTI;      end if;
        when SEL_IR   => if tms_pad_i = '1' then state <= TLR;      else state <= CAP_IR;   end if;
        when CAP_IR   => if tms_pad_i = '1' then state <= EX1_IR;   else state <= SH_IR;    end if;
        when SH_IR    => if tms_pad_i = '1' then state <= EX1_IR;   end if;
        when EX1_IR   => if tms_pad_i = '1' then state <= UPD_IR;   else state <= PAUSE_IR; end if;
        when PAUSE_IR => if tms_pad_i = '1' then state <= EX2_IR;   end if;
        when EX2_IR   => if tms_pad_i = '1' then state <= UPD_IR;   else state <= SH_IR;    end if;
        when UPD_IR   => if tms_pad_i = '1' then state <= SEL_DR;   else state <= RTI;      end if;
      end case;

      if state = CAP_IR then
        ir_shift <= "0001";
      elsif state = SH_IR then
        ir_shift <= tdi_pad_i & ir_shift(3 downto 1);
      end if;

      if state = CAP_DR then
        bypass_reg <= '0';
      elsif state = SH_DR then
        bypass_reg <= tdi_pad_i;
      end if;
    end if;
  end process;

  tdo_mux <= ir_shift(0) when state = SH_IR else
             debug_tdi_i when ir_latched = "1000" else
             bypass_reg;

  p_neg : process (tck_pad_i, trst_pad_i)
  begin
    if trst_pad_i = '1' then
      ir_latched  <= "0010";
      tdo_pad_o   <= '0';
      tdo_padoe_o <= '0';
    elsif falling_edge(tck_pad_i) then
      if state = TLR then
        ir_latched <= "0010";
      elsif state = UPD_IR then
        ir_latched <= ir_shift;
      end if;
      tdo_pad_o <= tdo_mux;
      if (state = SH_IR) or (state = SH_DR) then
        tdo_padoe_o <= '1';
      else
        tdo_padoe_o <= '0';
      end if;
    end if;
  end process;
end architecture rtl;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity peripheral_dbg_ram_b3_tl is
  port (
    tl_clk_i       : in  std_logic;
    tl_rst_i       : in  std_logic;
    tl_a_opcode_i  : in  std_logic_vector(2 downto 0);
    tl_a_param_i   : in  std_logic_vector(2 downto 0);
    tl_a_size_i    : in  std_logic_vector(2 downto 0);
    tl_a_source_i  : in  std_logic_vector(3 downto 0);
    tl_a_address_i : in  std_logic_vector(31 downto 0);
    tl_a_mask_i    : in  std_logic_vector(3 downto 0);
    tl_a_data_i    : in  std_logic_vector(31 downto 0);
    tl_a_corrupt_i : in  std_logic;
    tl_a_valid_i   : in  std_logic;
    tl_a_ready_o   : out std_logic;
    tl_d_opcode_o  : out std_logic_vector(2 downto 0);
    tl_d_param_o   : out std_logic_vector(1 downto 0);
    tl_d_size_o    : out std_logic_vector(2 downto 0);
    tl_d_source_o  : out std_logic_vector(3 downto 0);
    tl_d_sink_o    : out std_logic;
    tl_d_denied_o  : out std_logic;
    tl_d_data_o    : out std_logic_vector(31 downto 0);
    tl_d_corrupt_o : out std_logic;
    tl_d_valid_o   : out std_logic;
    tl_d_ready_i   : in  std_logic
  );
end entity peripheral_dbg_ram_b3_tl;

architecture rtl of peripheral_dbg_ram_b3_tl is
  type mem_t is array (0 to 255) of std_logic_vector(31 downto 0);
  signal mem      : mem_t := (others => (others => '0'));
  signal dvalid_r : std_logic := '0';
begin
  tl_a_ready_o <= not dvalid_r;
  tl_d_valid_o <= dvalid_r;
  process (tl_clk_i)
    variable idx : integer;
  begin
    if rising_edge(tl_clk_i) then
      if tl_rst_i = '1' then
        dvalid_r       <= '0';
        tl_d_opcode_o  <= "000";
        tl_d_param_o   <= "00";
        tl_d_size_o    <= "010";
        tl_d_source_o  <= "0000";
        tl_d_sink_o    <= '0';
        tl_d_denied_o  <= '0';
        tl_d_data_o    <= (others => '0');
        tl_d_corrupt_o <= '0';
        mem            <= (others => (others => '0'));
      else
        if dvalid_r = '1' and tl_d_ready_i = '1' then
          dvalid_r <= '0';
        elsif tl_a_valid_i = '1' and dvalid_r = '0' then
          idx := to_integer(unsigned(tl_a_address_i(9 downto 2)));
          tl_d_param_o   <= "00";
          tl_d_size_o    <= tl_a_size_i;
          tl_d_source_o  <= tl_a_source_i;
          tl_d_sink_o    <= '0';
          tl_d_denied_o  <= '0';
          tl_d_corrupt_o <= '0';
          dvalid_r       <= '1';
          if tl_a_opcode_i = "000" or tl_a_opcode_i = "001" then
            if tl_a_mask_i(0) = '1' then mem(idx)( 7 downto  0) <= tl_a_data_i( 7 downto  0); end if;
            if tl_a_mask_i(1) = '1' then mem(idx)(15 downto  8) <= tl_a_data_i(15 downto  8); end if;
            if tl_a_mask_i(2) = '1' then mem(idx)(23 downto 16) <= tl_a_data_i(23 downto 16); end if;
            if tl_a_mask_i(3) = '1' then mem(idx)(31 downto 24) <= tl_a_data_i(31 downto 24); end if;
            tl_d_opcode_o <= "000";
            tl_d_data_o   <= (others => '0');
          else
            tl_d_opcode_o <= "001";
            tl_d_data_o   <= mem(idx);
          end if;
        end if;
      end if;
    end if;
  end process;
end architecture rtl;
