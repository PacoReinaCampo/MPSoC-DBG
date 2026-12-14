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

entity peripheral_dbg_pu_riscv_axi4_biu is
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

    -- AMBA4 AXI4 Bus Interface Master signals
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
end entity peripheral_dbg_pu_riscv_axi4_biu;

architecture rtl of peripheral_dbg_pu_riscv_axi4_biu is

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

  constant STATE_IDLE  : std_logic_vector(2 downto 0) := "000";
  constant STATE_WREQ  : std_logic_vector(2 downto 0) := "001";
  constant STATE_WRESP : std_logic_vector(2 downto 0) := "010";
  constant STATE_RREQ  : std_logic_vector(2 downto 0) := "011";
  constant STATE_RRESP : std_logic_vector(2 downto 0) := "100";
  signal axi_state   : std_logic_vector(2 downto 0);
  signal aw_done     : std_logic;
  signal w_done      : std_logic;
  signal axsize      : std_logic_vector(2 downto 0);
  signal awvalid_int : std_logic;
  signal wvalid_int  : std_logic;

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

  axsize      <= "000" when (size_reg = X"1") else
                 "001" when (size_reg = X"2") else
                 "010" when (size_reg = X"4") else "011";
  awvalid_int <= '1' when (axi_state = STATE_WREQ and aw_done = '0') else '0';
  wvalid_int  <= '1' when (axi_state = STATE_WREQ and w_done  = '0') else '0';

  p_rst_sync : process (ACLK, biu_rst)
  begin
    if (biu_rst = '1') then
      bus_rst_sync <= "11";
    elsif rising_edge(ACLK) then
      bus_rst_sync <= '0' & bus_rst_sync(1);
    end if;
  end process;

  bus_rst <= (not ARESETn) or bus_rst_sync(0);

  p_axi : process (ACLK, bus_rst)
  begin
    if (bus_rst = '1') then
      str_sync_bff1  <= '0';
      str_sync_bff2  <= '0';
      str_sync_bff2q <= '0';
      aw_done        <= '0';
      w_done         <= '0';
      biu_err        <= '0';
      biu_do         <= (others => '0');
      rdy_sync       <= '0';
      axi_state      <= STATE_IDLE;
    elsif rising_edge(ACLK) then
      str_sync_bff1  <= str_sync;
      str_sync_bff2  <= str_sync_bff1;
      str_sync_bff2q <= str_sync_bff2;

      if (xfer_ack = '1') then
        biu_err <= xfer_err;
        if (wr_reg = '0') then biu_do <= rdata_aligned; end if;
        rdy_sync <= not rdy_sync;
      end if;

      case axi_state is
        when STATE_IDLE =>
          aw_done <= '0';
          w_done  <= '0';
          if (start_toggle = '1') then
            if (wr_reg = '1') then axi_state <= STATE_WREQ;
            else                   axi_state <= STATE_RREQ; end if;
          end if;
        when STATE_WREQ =>
          if (awvalid_int = '1' and AWREADY = '1') then aw_done <= '1'; end if;
          if (wvalid_int  = '1' and WREADY  = '1') then w_done  <= '1'; end if;
          if ((aw_done = '1' or (awvalid_int = '1' and AWREADY = '1')) and
              (w_done  = '1' or (wvalid_int  = '1' and WREADY  = '1'))) then
            axi_state <= STATE_WRESP;
          end if;
        when STATE_WRESP =>
          if (BVALID = '1') then axi_state <= STATE_IDLE; end if;
        when STATE_RREQ =>
          if (ARREADY = '1') then axi_state <= STATE_RRESP; end if;
        when STATE_RRESP =>
          if (RVALID = '1') then axi_state <= STATE_IDLE; end if;
        when others =>
          axi_state <= STATE_IDLE;
      end case;
    end if;
  end process;

  start_toggle <= '1' when (str_sync_bff2 /= str_sync_bff2q) else '0';
  xfer_ack     <= '1' when ((axi_state = STATE_WRESP and BVALID = '1') or (axi_state = STATE_RRESP and RVALID = '1')) else '0';
  xfer_err     <= '1' when ((axi_state = STATE_WRESP and BRESP /= "00") or (axi_state = STATE_RRESP and RRESP /= "00")) else '0';
  bus_rdata_in <= RDATA;

  AWID    <= X"0";
  AWADDR  <= addr_reg;
  AWLEN   <= X"00";
  AWSIZE  <= axsize;
  AWBURST <= "01";
  AWLOCK  <= '0';
  AWCACHE <= "0000";
  AWPROT  <= "000";
  AWQOS   <= X"0";
  AWVALID <= awvalid_int;

  WDATA   <= wdata_reg;
  WSTRB   <= strb_reg;
  WLAST   <= '1';
  WVALID  <= wvalid_int;

  BREADY  <= '1' when (axi_state = STATE_WRESP) else '0';

  ARID    <= X"0";
  ARADDR  <= addr_reg;
  ARLEN   <= X"00";
  ARSIZE  <= axsize;
  ARBURST <= "01";
  ARLOCK  <= '0';
  ARCACHE <= "0000";
  ARPROT  <= "000";
  ARQOS   <= X"0";
  ARVALID <= '1' when (axi_state = STATE_RREQ) else '0';

  RREADY  <= '1' when (axi_state = STATE_RRESP) else '0';

end architecture rtl;
