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
--              SoC OpenSoCDebug                                              --
--              AMBA4 AXI4 Bus Interface                                      --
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
use work.peripheral_dbg_soc_dii_channel.all;

package peripheral_osvvm_model_pkg is

  type word2_t is array (0 to 1) of std_logic_vector(31 downto 0);

  procedure dii_send_flit(
    signal clk_s   : in  std_logic;
    signal flit_o  : out dii_flit;
    signal rdy_i   : in  std_logic;
    constant d_val : in  std_logic_vector(15 downto 0);
    constant l_val : in  std_logic
  );

  procedure dii_recv_flit(
    signal clk_s   : in  std_logic;
    signal flit_i  : in  dii_flit;
    signal rdy_o   : out std_logic;
    variable d_val : out std_logic_vector(15 downto 0);
    variable l_val : out std_logic
  );

  procedure dii_reg_read16(
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit;
    signal out_rdy_o : out std_logic;
    constant dest_id : in  std_logic_vector(15 downto 0);
    constant reg_adr : in  std_logic_vector(15 downto 0);
    variable rdata   : out std_logic_vector(15 downto 0)
  );

  procedure dii_mam_write(
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit;
    signal out_rdy_o : out std_logic;
    constant addr    : in  std_logic_vector(31 downto 0);
    constant words   : in  word2_t;
    constant nwords  : in  integer
  );

  procedure dii_mam_read(
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit;
    signal out_rdy_o : out std_logic;
    constant addr    : in  std_logic_vector(31 downto 0);
    variable words   : out word2_t;
    constant nwords  : in  integer
  );

  constant COV_BIN_MAM_REG    : natural := 0;
  constant COV_BIN_MAM_BURST  : natural := 1;
  constant COV_BIN_MAM_SINGLE : natural := 2;
  constant COV_BIN_UART_REG   : natural := 3;

  subtype bus_cov_bins_t is CovBinType(0 to 3);

  function init_bus_cov return bus_cov_bins_t;
  procedure mark_bus_bin(variable bins : inout bus_cov_bins_t; constant idx : in natural);
  function all_bus_bins_covered(bins : bus_cov_bins_t) return boolean;
  function next_lfsr32(s : std_logic_vector(31 downto 0)) return std_logic_vector;
end package peripheral_osvvm_model_pkg;

package body peripheral_osvvm_model_pkg is

  procedure dii_send_flit(
    signal clk_s   : in  std_logic;
    signal flit_o  : out dii_flit;
    signal rdy_i   : in  std_logic;
    constant d_val : in  std_logic_vector(15 downto 0);
    constant l_val : in  std_logic
  ) is
    variable guard : integer := 0;
  begin
    wait until falling_edge(clk_s);
    flit_o.data  <= d_val;
    flit_o.last  <= l_val;
    flit_o.valid <= '1';
    wait until rising_edge(clk_s);
    while rdy_i /= '1' and guard < 200 loop
      wait until rising_edge(clk_s);
      guard := guard + 1;
    end loop;
    assert rdy_i = '1' report "DII send timeout" severity failure;
    wait until falling_edge(clk_s);
    flit_o.valid <= '0';
  end procedure;

  procedure dii_recv_flit(
    signal clk_s   : in  std_logic;
    signal flit_i  : in  dii_flit;
    signal rdy_o   : out std_logic;
    variable d_val : out std_logic_vector(15 downto 0);
    variable l_val : out std_logic
  ) is
    variable guard : integer := 0;
  begin
    wait until falling_edge(clk_s);
    rdy_o <= '1';
    wait until rising_edge(clk_s);
    while flit_i.valid /= '1' and guard < 200 loop
      wait until rising_edge(clk_s);
      guard := guard + 1;
    end loop;
    assert flit_i.valid = '1' report "DII recv timeout" severity failure;
    d_val := flit_i.data;
    l_val := flit_i.last;
    wait until falling_edge(clk_s);
    rdy_o <= '0';
  end procedure;

  procedure dii_reg_read16(
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit;
    signal out_rdy_o : out std_logic;
    constant dest_id : in  std_logic_vector(15 downto 0);
    constant reg_adr : in  std_logic_vector(15 downto 0);
    variable rdata   : out std_logic_vector(15 downto 0)
  ) is
    variable t0, t1, t2 : std_logic_vector(15 downto 0);
    variable l          : std_logic;
  begin
    dii_send_flit(clk_s, flit_o, in_rdy_i, dest_id, '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, reg_adr, '1');
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t0, l);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t1, l);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t2, l);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, rdata, l);
  end procedure;

  procedure dii_mam_write(
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit;
    signal out_rdy_o : out std_logic;
    constant addr    : in  std_logic_vector(31 downto 0);
    constant words   : in  word2_t;
    constant nwords  : in  integer
  ) is
    variable hdr        : std_logic_vector(15 downto 0);
    variable t0, t1, t2 : std_logic_vector(15 downto 0);
    variable l          : std_logic;
  begin
    if nwords > 1 then
      hdr := X"E0" & std_logic_vector(to_unsigned(nwords, 8));
    else
      hdr := X"A00F";
    end if;
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0001", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"8000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, hdr, '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, addr(31 downto 16), '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, addr(15 downto 0),  '0');
    for w in 0 to nwords - 1 loop
      dii_send_flit(clk_s, flit_o, in_rdy_i, words(w)(31 downto 16), '0');
      if w = nwords - 1 then
        dii_send_flit(clk_s, flit_o, in_rdy_i, words(w)(15 downto 0), '1');
      else
        dii_send_flit(clk_s, flit_o, in_rdy_i, words(w)(15 downto 0), '0');
      end if;
    end loop;
    -- Receive 3-flit sync ACK
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t0, l);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t1, l);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t2, l);
  end procedure;

  procedure dii_mam_read(
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit;
    signal out_rdy_o : out std_logic;
    constant addr    : in  std_logic_vector(31 downto 0);
    variable words   : out word2_t;
    constant nwords  : in  integer
  ) is
    variable hdr        : std_logic_vector(15 downto 0);
    variable t0, t1, t2 : std_logic_vector(15 downto 0);
    variable hi, lo     : std_logic_vector(15 downto 0);
    variable l          : std_logic;
  begin
    words := (others => (others => '0'));
    if nwords > 1 then
      hdr := X"40" & std_logic_vector(to_unsigned(nwords, 8));
    else
      hdr := X"0000";
    end if;
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0001", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"8000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, hdr, '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, addr(31 downto 16), '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, addr(15 downto 0),  '1');
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t0, l);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t1, l);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, t2, l);
    for w in 0 to nwords - 1 loop
      dii_recv_flit(clk_s, flit_i, out_rdy_o, hi, l);
      dii_recv_flit(clk_s, flit_i, out_rdy_o, lo, l);
      words(w) := hi & lo;
    end loop;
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
use ieee.numeric_std.all;

entity peripheral_dbg_ram_b3_axi4 is
  port (
    axi4_aclk_i    : in  std_logic;
    axi4_aresetn_i : in  std_logic;
    axi4_awid_i    : in  std_logic_vector(3 downto 0);
    axi4_awaddr_i  : in  std_logic_vector(31 downto 0);
    axi4_awlen_i   : in  std_logic_vector(7 downto 0);
    axi4_awsize_i  : in  std_logic_vector(2 downto 0);
    axi4_awburst_i : in  std_logic_vector(1 downto 0);
    axi4_awlock_i  : in  std_logic;
    axi4_awcache_i : in  std_logic_vector(3 downto 0);
    axi4_awprot_i  : in  std_logic_vector(2 downto 0);
    axi4_awqos_i   : in  std_logic_vector(3 downto 0);
    axi4_awvalid_i : in  std_logic;
    axi4_awready_o : out std_logic;
    axi4_wdata_i   : in  std_logic_vector(31 downto 0);
    axi4_wstrb_i   : in  std_logic_vector(3 downto 0);
    axi4_wlast_i   : in  std_logic;
    axi4_wvalid_i  : in  std_logic;
    axi4_wready_o  : out std_logic;
    axi4_bid_o     : out std_logic_vector(3 downto 0);
    axi4_bresp_o   : out std_logic_vector(1 downto 0);
    axi4_bvalid_o  : out std_logic;
    axi4_bready_i  : in  std_logic;
    axi4_arid_i    : in  std_logic_vector(3 downto 0);
    axi4_araddr_i  : in  std_logic_vector(31 downto 0);
    axi4_arlen_i   : in  std_logic_vector(7 downto 0);
    axi4_arsize_i  : in  std_logic_vector(2 downto 0);
    axi4_arburst_i : in  std_logic_vector(1 downto 0);
    axi4_arlock_i  : in  std_logic;
    axi4_arcache_i : in  std_logic_vector(3 downto 0);
    axi4_arprot_i  : in  std_logic_vector(2 downto 0);
    axi4_arqos_i   : in  std_logic_vector(3 downto 0);
    axi4_arvalid_i : in  std_logic;
    axi4_arready_o : out std_logic;
    axi4_rid_o     : out std_logic_vector(3 downto 0);
    axi4_rdata_o   : out std_logic_vector(31 downto 0);
    axi4_rresp_o   : out std_logic_vector(1 downto 0);
    axi4_rlast_o   : out std_logic;
    axi4_rvalid_o  : out std_logic;
    axi4_rready_i  : in  std_logic
  );
end entity peripheral_dbg_ram_b3_axi4;

architecture rtl of peripheral_dbg_ram_b3_axi4 is
  type mem_t is array (0 to 255) of std_logic_vector(31 downto 0);
  signal mem      : mem_t := (others => (others => '0'));
  signal bvalid_r : std_logic := '0';
  signal rvalid_r : std_logic := '0';
  signal aw_seen  : std_logic := '0';
  signal w_seen   : std_logic := '0';
  signal w_idx    : integer range 0 to 255 := 0;
  signal w_id     : std_logic_vector(3 downto 0) := "0000";
  signal w_dat    : std_logic_vector(31 downto 0) := (others => '0');
  signal w_strb   : std_logic_vector(3 downto 0) := "0000";
begin
  axi4_awready_o <= '1';
  axi4_wready_o  <= '1';
  axi4_arready_o <= '1';
  axi4_bvalid_o  <= bvalid_r;
  axi4_rvalid_o  <= rvalid_r;

  process (axi4_aclk_i, axi4_aresetn_i)
    variable idx  : integer;
    variable dat  : std_logic_vector(31 downto 0);
    variable strb : std_logic_vector(3 downto 0);
    variable idv  : std_logic_vector(3 downto 0);
  begin
    if axi4_aresetn_i = '0' then
      bvalid_r     <= '0';
      rvalid_r     <= '0';
      axi4_bid_o   <= "0000";
      axi4_bresp_o <= "00";
      axi4_rid_o   <= "0000";
      axi4_rdata_o <= (others => '0');
      axi4_rresp_o <= "00";
      axi4_rlast_o <= '0';
      aw_seen      <= '0';
      w_seen       <= '0';
      mem          <= (others => (others => '0'));
    elsif rising_edge(axi4_aclk_i) then
      if bvalid_r = '1' and axi4_bready_i = '1' then
        bvalid_r <= '0';
      end if;

      if (aw_seen = '1' or axi4_awvalid_i = '1') and (w_seen = '1' or axi4_wvalid_i = '1') then
        if aw_seen = '1' then idx := w_idx; idv := w_id;
        else idx := to_integer(unsigned(axi4_awaddr_i(9 downto 2))); idv := axi4_awid_i; end if;
        if w_seen = '1' then dat := w_dat; strb := w_strb;
        else dat := axi4_wdata_i; strb := axi4_wstrb_i; end if;
        if strb(0) = '1' then mem(idx)( 7 downto  0) <= dat( 7 downto  0); end if;
        if strb(1) = '1' then mem(idx)(15 downto  8) <= dat(15 downto  8); end if;
        if strb(2) = '1' then mem(idx)(23 downto 16) <= dat(23 downto 16); end if;
        if strb(3) = '1' then mem(idx)(31 downto 24) <= dat(31 downto 24); end if;
        axi4_bid_o   <= idv;
        axi4_bresp_o <= "00";
        bvalid_r     <= '1';
        aw_seen      <= '0';
        w_seen       <= '0';
      else
        if axi4_awvalid_i = '1' then
          aw_seen <= '1';
          w_idx   <= to_integer(unsigned(axi4_awaddr_i(9 downto 2)));
          w_id    <= axi4_awid_i;
        end if;
        if axi4_wvalid_i = '1' then
          w_seen <= '1';
          w_dat  <= axi4_wdata_i;
          w_strb <= axi4_wstrb_i;
        end if;
      end if;

      if rvalid_r = '1' and axi4_rready_i = '1' then
        rvalid_r     <= '0';
        axi4_rlast_o <= '0';
      elsif axi4_arvalid_i = '1' then
        axi4_rid_o   <= axi4_arid_i;
        axi4_rdata_o <= mem(to_integer(unsigned(axi4_araddr_i(9 downto 2))));
        axi4_rresp_o <= "00";
        axi4_rlast_o <= '1';
        rvalid_r     <= '1';
      end if;
    end if;
  end process;
end architecture rtl;
