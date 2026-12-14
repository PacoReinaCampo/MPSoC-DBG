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
--              AMBA4 AHB-Lite Bus Interface                    --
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

entity peripheral_dbg_pu_riscv_ahb4_biu is
  generic (
    LITTLE_ENDIAN : std_logic := '1';
    ADDR_WIDTH    : integer   := 32;
    DATA_WIDTH    : integer   := 32
  );
  port (
    -- Debug interface signals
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

    -- AMBA4 AHB-Lite Bus Interface Master signals
    HCLK             : in  std_logic;
    HRESETn          : in  std_logic;
    HSEL             : out std_logic;
    HADDR            : out std_logic_vector(ADDR_WIDTH-1 downto 0);
    HWDATA           : out std_logic_vector(DATA_WIDTH-1 downto 0);
    HRDATA           : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    HWRITE           : out std_logic;
    HSIZE            : out std_logic_vector(2 downto 0);
    HBURST           : out std_logic_vector(2 downto 0);
    HPROT            : out std_logic_vector(3 downto 0);
    HTRANS           : out std_logic_vector(1 downto 0);
    HMASTLOCK        : out std_logic;
    HREADY           : in  std_logic;
    HRESP            : in  std_logic
  );
end entity peripheral_dbg_pu_riscv_ahb4_biu;

architecture rtl of peripheral_dbg_pu_riscv_ahb4_biu is

  signal addr_reg       : std_logic_vector(ADDR_WIDTH-1 downto 0);
  signal wdata_reg      : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal strb_reg       : std_logic_vector(DATA_WIDTH/8-1 downto 0);
  signal size_reg       : std_logic_vector(3 downto 0);
  signal wr_reg         : std_logic;
  signal str_sync       : std_logic;
  signal rdy_sync       : std_logic;
  signal biu_rdy_int    : std_logic;

  signal bus_rst_sync   : std_logic_vector(1 downto 0);
  signal bus_rst        : std_logic;
  signal rdy_sync_tff1  : std_logic;
  signal rdy_sync_tff2  : std_logic;
  signal rdy_sync_tff2q : std_logic;
  signal str_sync_bff1  : std_logic;
  signal str_sync_bff2  : std_logic;
  signal str_sync_bff2q : std_logic;

  signal start_toggle   : std_logic;
  signal xfer_ack       : std_logic;
  signal xfer_err       : std_logic;
  signal bus_rdata_in   : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal be_dec         : std_logic_vector(DATA_WIDTH/8-1 downto 0);
  signal wdata_aligned  : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal rdata_aligned  : std_logic_vector(DATA_WIDTH-1 downto 0);

  constant IDLE    : std_logic_vector(1 downto 0) := "10";
  constant ADDRESS : std_logic_vector(1 downto 0) := "01";
  constant DATA    : std_logic_vector(1 downto 0) := "00";
  signal ahb_fsm_state     : std_logic_vector(1 downto 0);
  signal start_toggle_hold : std_logic;

begin

  gen_align32 : if (DATA_WIDTH = 32) generate
    p_align_in32 : process (biu_word_size, biu_addr, biu_di)
    begin
      case biu_word_size is
        when X"1" =>
          wdata_aligned <= biu_di(31 downto 24) & biu_di(31 downto 24) & biu_di(31 downto 24) & biu_di(31 downto 24);
          if (LITTLE_ENDIAN = '1') then
            be_dec <= std_logic_vector(shift_left(to_unsigned(1, 4), to_integer(unsigned(biu_addr(1 downto 0)))));
          else
            be_dec <= std_logic_vector(shift_right(to_unsigned(8, 4), to_integer(unsigned(biu_addr(1 downto 0)))));
          end if;
        when X"2" =>
          wdata_aligned <= biu_di(31 downto 16) & biu_di(31 downto 16);
          if (LITTLE_ENDIAN = '1') then
            if (biu_addr(1) = '1') then be_dec <= "1100"; else be_dec <= "0011"; end if;
          else
            if (biu_addr(1) = '1') then be_dec <= "0011"; else be_dec <= "1100"; end if;
          end if;
        when others =>
          wdata_aligned <= biu_di;
          be_dec        <= (others => '1');
      end case;
    end process;

    p_align_out32 : process (size_reg, addr_reg, bus_rdata_in)
    begin
      case size_reg is
        when X"1" =>
          case addr_reg(1 downto 0) is
            when "00" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000" & bus_rdata_in( 7 downto  0);
              else                          rdata_aligned <= X"000000" & bus_rdata_in(31 downto 24); end if;
            when "01" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000" & bus_rdata_in(15 downto  8);
              else                          rdata_aligned <= X"000000" & bus_rdata_in(23 downto 16); end if;
            when "10" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000" & bus_rdata_in(23 downto 16);
              else                          rdata_aligned <= X"000000" & bus_rdata_in(15 downto  8); end if;
            when others =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000" & bus_rdata_in(31 downto 24);
              else                          rdata_aligned <= X"000000" & bus_rdata_in( 7 downto  0); end if;
          end case;
        when X"2" =>
          if (addr_reg(1) = '0') then
            if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"0000" & bus_rdata_in(15 downto  0);
            else                          rdata_aligned <= X"0000" & bus_rdata_in(31 downto 16); end if;
          else
            if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"0000" & bus_rdata_in(31 downto 16);
            else                          rdata_aligned <= X"0000" & bus_rdata_in(15 downto  0); end if;
          end if;
        when others =>
          rdata_aligned <= bus_rdata_in;
      end case;
    end process;
  end generate;

  gen_align64 : if (DATA_WIDTH = 64) generate
    p_align_in64 : process (biu_word_size, biu_addr, biu_di)
    begin
      case biu_word_size is
        when X"1" =>
          wdata_aligned <= biu_di(63 downto 56) & biu_di(63 downto 56) & biu_di(63 downto 56) & biu_di(63 downto 56) &
                           biu_di(63 downto 56) & biu_di(63 downto 56) & biu_di(63 downto 56) & biu_di(63 downto 56);
          if (LITTLE_ENDIAN = '1') then
            be_dec <= std_logic_vector(shift_left(to_unsigned(1, 8), to_integer(unsigned(biu_addr(2 downto 0)))));
          else
            be_dec <= std_logic_vector(shift_right(to_unsigned(128, 8), to_integer(unsigned(biu_addr(2 downto 0)))));
          end if;
        when X"2" =>
          wdata_aligned <= biu_di(63 downto 48) & biu_di(63 downto 48) & biu_di(63 downto 48) & biu_di(63 downto 48);
          if (LITTLE_ENDIAN = '1') then
            be_dec <= std_logic_vector(shift_left(to_unsigned(3, 8), 2 * to_integer(unsigned(biu_addr(2 downto 1)))));
          else
            be_dec <= std_logic_vector(shift_right(to_unsigned(192, 8), 2 * to_integer(unsigned(biu_addr(2 downto 1)))));
          end if;
        when X"4" =>
          wdata_aligned <= biu_di(63 downto 32) & biu_di(63 downto 32);
          if (LITTLE_ENDIAN = '1') then
            if (biu_addr(2) = '1') then be_dec <= X"F0"; else be_dec <= X"0F"; end if;
          else
            if (biu_addr(2) = '1') then be_dec <= X"0F"; else be_dec <= X"F0"; end if;
          end if;
        when others =>
          wdata_aligned <= biu_di;
          be_dec        <= (others => '1');
      end case;
    end process;

    p_align_out64 : process (size_reg, addr_reg, bus_rdata_in)
    begin
      case size_reg is
        when X"1" =>
          case addr_reg(2 downto 0) is
            when "000" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in( 7 downto  0);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in(63 downto 56); end if;
            when "001" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in(15 downto  8);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in(55 downto 48); end if;
            when "010" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in(23 downto 16);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in(47 downto 40); end if;
            when "011" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in(31 downto 24);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in(39 downto 32); end if;
            when "100" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in(39 downto 32);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in(31 downto 24); end if;
            when "101" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in(47 downto 40);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in(23 downto 16); end if;
            when "110" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in(55 downto 48);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in(15 downto  8); end if;
            when others =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000000000" & bus_rdata_in(63 downto 56);
              else                          rdata_aligned <= X"00000000000000" & bus_rdata_in( 7 downto  0); end if;
          end case;
        when X"2" =>
          case addr_reg(2 downto 1) is
            when "00" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000000000" & bus_rdata_in(15 downto  0);
              else                          rdata_aligned <= X"000000000000" & bus_rdata_in(63 downto 48); end if;
            when "01" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000000000" & bus_rdata_in(31 downto 16);
              else                          rdata_aligned <= X"000000000000" & bus_rdata_in(47 downto 32); end if;
            when "10" =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000000000" & bus_rdata_in(47 downto 32);
              else                          rdata_aligned <= X"000000000000" & bus_rdata_in(31 downto 16); end if;
            when others =>
              if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"000000000000" & bus_rdata_in(63 downto 48);
              else                          rdata_aligned <= X"000000000000" & bus_rdata_in(15 downto  0); end if;
          end case;
        when X"4" =>
          if (addr_reg(2) = '0') then
            if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000" & bus_rdata_in(31 downto  0);
            else                          rdata_aligned <= X"00000000" & bus_rdata_in(63 downto 32); end if;
          else
            if (LITTLE_ENDIAN = '1') then rdata_aligned <= X"00000000" & bus_rdata_in(63 downto 32);
            else                          rdata_aligned <= X"00000000" & bus_rdata_in(31 downto  0); end if;
          end if;
        when others =>
          rdata_aligned <= bus_rdata_in;
      end case;
    end process;
  end generate;

  p_tck : process (biu_clk, biu_rst)
  begin
    if (biu_rst = '1') then
      addr_reg       <= (others => '0');
      wdata_reg      <= (others => '0');
      strb_reg       <= (others => '0');
      size_reg       <= X"4";
      wr_reg         <= '0';
      str_sync       <= '0';
      rdy_sync_tff1  <= '0';
      rdy_sync_tff2  <= '0';
      rdy_sync_tff2q <= '0';
      biu_rdy_int    <= '1';
    elsif rising_edge(biu_clk) then
      rdy_sync_tff1  <= rdy_sync;
      rdy_sync_tff2  <= rdy_sync_tff1;
      rdy_sync_tff2q <= rdy_sync_tff2;
      if (biu_strb = '1' and biu_rdy_int = '1') then
        addr_reg    <= biu_addr;
        wdata_reg   <= wdata_aligned;
        strb_reg    <= be_dec;
        size_reg    <= biu_word_size;
        wr_reg      <= not biu_rw;
        str_sync    <= not str_sync;
        biu_rdy_int <= '0';
      elsif (rdy_sync_tff2 /= rdy_sync_tff2q) then
        biu_rdy_int <= '1';
      end if;
    end if;
  end process;

  biu_rdy <= biu_rdy_int;

  p_rst_sync : process (HCLK, biu_rst)
  begin
    if (biu_rst = '1') then
      bus_rst_sync <= "11";
    elsif rising_edge(HCLK) then
      bus_rst_sync <= '0' & bus_rst_sync(1);
    end if;
  end process;

  bus_rst <= (not HRESETn) or bus_rst_sync(0);

  p_ahb : process (HCLK, bus_rst)
  begin
    if (bus_rst = '1') then
      str_sync_bff1     <= '0';
      str_sync_bff2     <= '0';
      str_sync_bff2q    <= '0';
      start_toggle_hold <= '0';
      biu_err           <= '0';
      biu_do            <= (others => '0');
      rdy_sync          <= '0';
      ahb_fsm_state     <= IDLE;
    elsif rising_edge(HCLK) then
      str_sync_bff1     <= str_sync;
      str_sync_bff2     <= str_sync_bff1;
      str_sync_bff2q    <= str_sync_bff2;
      start_toggle_hold <= (not xfer_ack) and (start_toggle or start_toggle_hold);

      if (xfer_ack = '1') then
        biu_err  <= xfer_err;
        biu_do   <= rdata_aligned;
        rdy_sync <= not rdy_sync;
      end if;

      case ahb_fsm_state is
        when IDLE =>
          if (start_toggle = '1' or start_toggle_hold = '1') then
            ahb_fsm_state <= ADDRESS;
          end if;
        when ADDRESS =>
          if (HREADY = '1') then
            ahb_fsm_state <= DATA;
          end if;
        when DATA =>
          if (HREADY = '1') then
            ahb_fsm_state <= IDLE;
          end if;
        when others =>
          ahb_fsm_state <= IDLE;
      end case;
    end if;
  end process;

  start_toggle <= '1' when (str_sync_bff2 /= str_sync_bff2q) else '0';
  xfer_ack     <= '1' when (HREADY = '1' and ahb_fsm_state = DATA) else '0';
  xfer_err     <= HRESP;
  bus_rdata_in <= HRDATA;

  HSEL      <= '1';
  HADDR     <= addr_reg;
  HWDATA    <= wdata_reg;
  HWRITE    <= wr_reg;
  HSIZE     <= HSIZE_BYTE  when (size_reg = X"1") else
               HSIZE_HWORD when (size_reg = X"2") else
               HSIZE_WORD  when (size_reg = X"4") else HSIZE_DWORD;
  HBURST    <= HBURST_SINGLE;
  HPROT     <= HPROT_DATA or HPROT_PRIVILEGED or HPROT_NON_BUFFERABLE or HPROT_NON_CACHEABLE;
  HTRANS    <= HTRANS_NONSEQ when (ahb_fsm_state = ADDRESS) else HTRANS_IDLE;
  HMASTLOCK <= '0';

end architecture rtl;
