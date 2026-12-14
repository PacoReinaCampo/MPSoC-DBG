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
--              WishBone Bus Interface                                        --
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
use work.peripheral_dbg_soc_dii_channel.all;

package peripheral_types_model_pkg is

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

  type soc_tx_t is record
    is_write : boolean;
    addr     : std_logic_vector(31 downto 0);
    nwords   : integer;
    data     : word2_t;
  end record;
  type soc_cases_t is array (natural range <>) of soc_tx_t;

  constant SOC_TEST_VECTOR : soc_cases_t(0 to 3) := (
    (true,  X"00000010", 2, (X"11223344", X"55667788")),
    (false, X"00000010", 2, (X"11223344", X"55667788")),
    (true,  X"00000050", 1, (X"A55A1234", X"00000000")),
    (false, X"00000050", 1, (X"A55A1234", X"00000000"))
  );
end package peripheral_types_model_pkg;

package body peripheral_types_model_pkg is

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

end package body peripheral_types_model_pkg;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity peripheral_dbg_ram_b3_wb is
  port (
    wb_clk_i : in  std_logic;
    wb_rst_i : in  std_logic;
    wb_adr_i : in  std_logic_vector(31 downto 0);
    wb_dat_i : in  std_logic_vector(31 downto 0);
    wb_sel_i : in  std_logic_vector(3 downto 0);
    wb_we_i  : in  std_logic;
    wb_bte_i : in  std_logic_vector(1 downto 0);
    wb_cti_i : in  std_logic_vector(2 downto 0);
    wb_cyc_i : in  std_logic;
    wb_stb_i : in  std_logic;
    wb_ack_o : out std_logic;
    wb_err_o : out std_logic;
    wb_rty_o : out std_logic;
    wb_dat_o : out std_logic_vector(31 downto 0)
  );
end entity peripheral_dbg_ram_b3_wb;

architecture rtl of peripheral_dbg_ram_b3_wb is
  type mem_t is array (0 to 255) of std_logic_vector(31 downto 0);
  signal mem   : mem_t := (others => (others => '0'));
  signal ack_r : std_logic := '0';
begin
  wb_ack_o <= ack_r;
  wb_err_o <= '0';
  wb_rty_o <= '0';
  process (wb_clk_i)
    variable idx : integer;
  begin
    if rising_edge(wb_clk_i) then
      if wb_rst_i = '1' then
        ack_r    <= '0';
        wb_dat_o <= (others => '0');
        mem      <= (others => (others => '0'));
      else
        ack_r <= '0';
        if wb_cyc_i = '1' and wb_stb_i = '1' and ack_r = '0' then
          ack_r <= '1';
          idx := to_integer(unsigned(wb_adr_i(9 downto 2)));
          if wb_we_i = '1' then
            if wb_sel_i(0) = '1' then mem(idx)( 7 downto  0) <= wb_dat_i( 7 downto  0); end if;
            if wb_sel_i(1) = '1' then mem(idx)(15 downto  8) <= wb_dat_i(15 downto  8); end if;
            if wb_sel_i(2) = '1' then mem(idx)(23 downto 16) <= wb_dat_i(23 downto 16); end if;
            if wb_sel_i(3) = '1' then mem(idx)(31 downto 24) <= wb_dat_i(31 downto 24); end if;
          else
            wb_dat_o <= mem(idx);
          end if;
        end if;
      end if;
    end if;
  end process;
end architecture rtl;
