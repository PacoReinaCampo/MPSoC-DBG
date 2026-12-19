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

entity peripheral_dbg_pu_riscv_jsp_axi4_biu is
  port (
    -- Debug interface signals
    tck_i             : in  std_logic;
    rst_i             : in  std_logic;
    data_i            : in  std_logic_vector(7 downto 0);
    data_o            : out std_logic_vector(7 downto 0);
    bytes_available_o : out std_logic_vector(3 downto 0);
    bytes_free_o      : out std_logic_vector(3 downto 0);
    rd_strobe_i       : in  std_logic;
    wr_strobe_i       : in  std_logic;

    -- AMBA4 AXI4 Bus Interface JSP slave signals
    ACLK             : in  std_logic;
    ARESETn          : in  std_logic;
    AWID             : in  std_logic_vector(3 downto 0);
    AWADDR           : in  std_logic_vector(2 downto 0);
    AWVALID          : in  std_logic;
    AWREADY          : out std_logic;
    WDATA            : in  std_logic_vector(7 downto 0);
    WSTRB            : in  std_logic_vector(0 downto 0);
    WLAST            : in  std_logic;
    WVALID           : in  std_logic;
    WREADY           : out std_logic;
    BID              : out std_logic_vector(3 downto 0);
    BRESP            : out std_logic_vector(1 downto 0);
    BVALID           : out std_logic;
    BREADY           : in  std_logic;
    ARID             : in  std_logic_vector(3 downto 0);
    ARADDR           : in  std_logic_vector(2 downto 0);
    ARVALID          : in  std_logic;
    ARREADY          : out std_logic;
    RID              : out std_logic_vector(3 downto 0);
    RDATA            : out std_logic_vector(7 downto 0);
    RRESP            : out std_logic_vector(1 downto 0);
    RLAST            : out std_logic;
    RVALID           : out std_logic;
    RREADY           : in  std_logic;
    int_o            : out std_logic
  );
end entity peripheral_dbg_pu_riscv_jsp_axi4_biu;

architecture rtl of peripheral_dbg_pu_riscv_jsp_axi4_biu is

  constant RD_IDLE  : std_logic_vector(1 downto 0) := "11";
  constant RD_PUSH  : std_logic_vector(1 downto 0) := "10";
  constant RD_POP   : std_logic_vector(1 downto 0) := "01";
  constant RD_LATCH : std_logic_vector(1 downto 0) := "00";

  constant WR_IDLE  : std_logic_vector(1 downto 0) := "10";
  constant WR_PUSH  : std_logic_vector(1 downto 0) := "01";
  constant WR_POP   : std_logic_vector(1 downto 0) := "00";

  component peripheral_dbg_pu_riscv_syncflop is
    port (
      RESET     : in  std_logic;
      DEST_CLK  : in  std_logic;
      D_SET     : in  std_logic;
      D_RST     : in  std_logic;
      TOGGLE_IN : in  std_logic;
      D_OUT     : out std_logic
    );
  end component;

  component peripheral_dbg_pu_riscv_syncreg is
    port (
      RST      : in  std_logic;
      CLKA     : in  std_logic;
      CLKB     : in  std_logic;
      DATA_IN  : in  std_logic_vector(3 downto 0);
      DATA_OUT : out std_logic_vector(3 downto 0)
    );
  end component;

  component peripheral_dbg_pu_riscv_bytefifo is
    port (
      RST         : in  std_logic;
      CLK         : in  std_logic;
      DATA_IN     : in  std_logic_vector(7 downto 0);
      DATA_OUT    : out std_logic_vector(7 downto 0);
      PUSH_POPn   : in  std_logic;
      EN          : in  std_logic;
      BYTES_AVAIL : out std_logic_vector(3 downto 0);
      BYTES_FREE  : out std_logic_vector(3 downto 0)
    );
  end component;

  signal bus_clk                 : std_logic;
  signal bus_rst                 : std_logic;
  signal bus_req                 : std_logic;
  signal bus_access              : std_logic;
  signal bus_we                  : std_logic;
  signal bus_addr                : std_logic_vector(2 downto 0);
  signal bus_wdata               : std_logic_vector(7 downto 0);
  signal bus_rdata               : std_logic_vector(7 downto 0);

  constant AXI_IDLE  : std_logic_vector(2 downto 0) := "000";
  constant AXI_WDATA : std_logic_vector(2 downto 0) := "001";
  constant AXI_WEXEC : std_logic_vector(2 downto 0) := "010";
  constant AXI_BRESP : std_logic_vector(2 downto 0) := "011";
  constant AXI_REXEC : std_logic_vector(2 downto 0) := "100";
  constant AXI_RRESP : std_logic_vector(2 downto 0) := "101";
  signal axi_s_state   : std_logic_vector(2 downto 0);
  signal axi_id_reg    : std_logic_vector(3 downto 0);
  signal axi_addr_reg  : std_logic_vector(2 downto 0);
  signal axi_wdata_reg : std_logic_vector(7 downto 0);
  signal axi_rdata_reg : std_logic_vector(7 downto 0);

  signal data_in                 : std_logic_vector(7 downto 0);
  signal jtag_rdata              : std_logic_vector(7 downto 0);
  signal wen_tff                 : std_logic;
  signal ren_tff                 : std_logic;

  signal fifo_ack                : std_logic;
  signal wr_bytes_free           : std_logic_vector(3 downto 0);
  signal rd_bytes_avail          : std_logic_vector(3 downto 0);
  signal wr_bytes_avail          : std_logic_vector(3 downto 0);
  signal rd_bytes_avail_not_zero : std_logic;
  signal ren_sff_out             : std_logic;
  signal rd_fifo_data_out        : std_logic_vector(7 downto 0);
  signal data_to_extbus          : std_logic_vector(7 downto 0);
  signal data_from_extbus        : std_logic_vector(7 downto 0);
  signal wr_fifo_not_empty       : std_logic;
  signal rx_fifo_rst             : std_logic;
  signal tx_fifo_rst             : std_logic;
  signal wr_fifo_rst             : std_logic;
  signal rd_fifo_rst             : std_logic;

  signal wda_rst                 : std_logic;
  signal wpp                     : std_logic;
  signal w_fifo_en               : std_logic;
  signal ren_rst                 : std_logic;
  signal rdata_en                : std_logic;
  signal rpp                     : std_logic;
  signal r_fifo_en               : std_logic;
  signal r_bus_ack               : std_logic;
  signal w_bus_ack               : std_logic;

  signal wdata_avail             : std_logic;
  signal fifo_rd                 : std_logic;
  signal fifo_wr                 : std_logic;
  signal pop                     : std_logic;
  signal rcz                     : std_logic;

  signal rd_fsm_state            : std_logic_vector(1 downto 0);
  signal next_rd_fsm_state       : std_logic_vector(1 downto 0);
  signal wr_fsm_state            : std_logic_vector(1 downto 0);
  signal next_wr_fsm_state       : std_logic_vector(1 downto 0);

  signal ier                     : std_logic_vector(3 downto 0);
  signal iir                     : std_logic_vector(7 downto 0);
  signal lcr                     : std_logic_vector(7 downto 0);
  signal mcr                     : std_logic_vector(4 downto 0);
  signal lsr                     : std_logic_vector(7 downto 0);
  signal msr                     : std_logic_vector(7 downto 0);
  signal scr                     : std_logic_vector(7 downto 0);

  signal reg_ack                 : std_logic;
  signal rd_fifo_not_full        : std_logic;
  signal rd_fifo_becoming_empty  : std_logic;
  signal thr_int_arm             : std_logic;
  signal iir_read                : std_logic;

begin

  bus_clk <= ACLK;
  bus_rst <= not ARESETn;

  p_axi_s : process (bus_clk, bus_rst)
  begin
    if (bus_rst = '1') then
      axi_s_state   <= AXI_IDLE;
      axi_id_reg    <= (others => '0');
      axi_addr_reg  <= (others => '0');
      axi_wdata_reg <= (others => '0');
      axi_rdata_reg <= (others => '0');
    elsif rising_edge(bus_clk) then
      case axi_s_state is
        when AXI_IDLE =>
          if (AWVALID = '1') then
            axi_id_reg   <= AWID;
            axi_addr_reg <= AWADDR;
            if (WVALID = '1') then
              axi_wdata_reg <= WDATA;
              if (WSTRB(0) = '0') then
                axi_s_state <= AXI_BRESP;
              else
                axi_s_state <= AXI_WEXEC;
              end if;
            else
              axi_s_state <= AXI_WDATA;
            end if;
          elsif (ARVALID = '1') then
            axi_id_reg   <= ARID;
            axi_addr_reg <= ARADDR;
            axi_s_state  <= AXI_REXEC;
          end if;
        when AXI_WDATA =>
          if (WVALID = '1') then
            axi_wdata_reg <= WDATA;
            if (WSTRB(0) = '0') then
              axi_s_state <= AXI_BRESP;
            else
              axi_s_state <= AXI_WEXEC;
            end if;
          end if;
        when AXI_WEXEC =>
          if (fifo_ack = '1' or reg_ack = '1') then axi_s_state <= AXI_BRESP; end if;
        when AXI_BRESP =>
          if (BREADY = '1') then axi_s_state <= AXI_IDLE; end if;
        when AXI_REXEC =>
          if (fifo_ack = '1' or reg_ack = '1') then
            axi_rdata_reg <= bus_rdata;
            axi_s_state   <= AXI_RRESP;
          end if;
        when AXI_RRESP =>
          if (RREADY = '1') then axi_s_state <= AXI_IDLE; end if;
        when others =>
          axi_s_state <= AXI_IDLE;
      end case;
    end if;
  end process;

  bus_req    <= '1' when (axi_s_state = AXI_WEXEC or axi_s_state = AXI_REXEC) else '0';
  bus_access <= '1' when (axi_s_state = AXI_WEXEC or axi_s_state = AXI_REXEC) else '0';
  bus_we     <= '1' when (axi_s_state = AXI_WEXEC) else '0';
  bus_addr   <= axi_addr_reg;
  bus_wdata  <= axi_wdata_reg;

  AWREADY    <= '1' when (axi_s_state = AXI_IDLE) else '0';
  WREADY     <= '1' when ((axi_s_state = AXI_IDLE and AWVALID = '1') or axi_s_state = AXI_WDATA) else '0';
  BID        <= axi_id_reg;
  BRESP      <= "00";
  BVALID     <= '1' when (axi_s_state = AXI_BRESP) else '0';
  ARREADY    <= '1' when (axi_s_state = AXI_IDLE and AWVALID = '0') else '0';
  RID        <= axi_id_reg;
  RDATA      <= axi_rdata_reg;
  RRESP      <= "00";
  RLAST      <= '1';
  RVALID     <= '1' when (axi_s_state = AXI_RRESP) else '0';


  data_o <= jtag_rdata;

  p_tck : process (tck_i, rst_i)
  begin
    if (rst_i = '1') then
      wen_tff <= '0';
      ren_tff <= '0';
      data_in <= (others => '0');
    elsif rising_edge(tck_i) then
      if (wr_strobe_i = '1') then
        wen_tff <= not wen_tff;
        data_in <= data_i;
      end if;
      if (rd_strobe_i = '1') then
        ren_tff <= not ren_tff;
      end if;
    end if;
  end process;

  rd_bytes_avail_not_zero <= reduce_or(rd_bytes_avail);
  pop                     <= ren_sff_out and rd_bytes_avail_not_zero;
  rcz                     <= not rd_bytes_avail_not_zero;
  fifo_ack                <= r_bus_ack or w_bus_ack;
  wr_fifo_not_empty       <= reduce_or(wr_bytes_avail);
  wr_fifo_rst             <= rst_i or rx_fifo_rst;
  rd_fifo_rst             <= rst_i or tx_fifo_rst;

  p_rdata : process (bus_clk, bus_rst)
  begin
    if (bus_rst = '1') then
      jtag_rdata <= (others => '0');
    elsif rising_edge(bus_clk) then
      if (rdata_en = '1') then
        jtag_rdata <= rd_fifo_data_out;
      end if;
    end if;
  end process;

  wen_sff : peripheral_dbg_pu_riscv_syncflop
    port map (
      RESET     => rst_i,
      DEST_CLK  => bus_clk,
      D_SET     => '0',
      D_RST     => wda_rst,
      TOGGLE_IN => wen_tff,
      D_OUT     => wdata_avail
    );

  ren_sff : peripheral_dbg_pu_riscv_syncflop
    port map (
      RESET     => rst_i,
      DEST_CLK  => bus_clk,
      D_SET     => '0',
      D_RST     => ren_rst,
      TOGGLE_IN => ren_tff,
      D_OUT     => ren_sff_out
    );

  freespace_syncreg : peripheral_dbg_pu_riscv_syncreg
    port map (
      RST      => rst_i,
      CLKA     => bus_clk,
      CLKB     => tck_i,
      DATA_IN  => wr_bytes_free,
      DATA_OUT => bytes_free_o
    );

  bytesavail_syncreg : peripheral_dbg_pu_riscv_syncreg
    port map (
      RST      => rst_i,
      CLKA     => bus_clk,
      CLKB     => tck_i,
      DATA_IN  => rd_bytes_avail,
      DATA_OUT => bytes_available_o
    );

  wr_fifo : peripheral_dbg_pu_riscv_bytefifo
    port map (
      RST         => wr_fifo_rst,
      CLK         => bus_clk,
      DATA_IN     => data_in,
      DATA_OUT    => data_to_extbus,
      PUSH_POPn   => wpp,
      EN          => w_fifo_en,
      BYTES_AVAIL => wr_bytes_avail,
      BYTES_FREE  => wr_bytes_free
    );

  rd_fifo : peripheral_dbg_pu_riscv_bytefifo
    port map (
      RST         => rd_fifo_rst,
      CLK         => bus_clk,
      DATA_IN     => data_from_extbus,
      DATA_OUT    => rd_fifo_data_out,
      PUSH_POPn   => rpp,
      EN          => r_fifo_en,
      BYTES_AVAIL => rd_bytes_avail,
      BYTES_FREE  => open
    );

  p_rd_seq : process (bus_clk, bus_rst)
  begin
    if (bus_rst = '1') then rd_fsm_state <= RD_IDLE;
    elsif rising_edge(bus_clk) then rd_fsm_state <= next_rd_fsm_state; end if;
  end process;

  p_rd_next : process (rd_fsm_state, fifo_wr, pop, rcz)
  begin
    case rd_fsm_state is
      when RD_IDLE =>
        if (fifo_wr = '1') then next_rd_fsm_state <= RD_PUSH;
        elsif (pop = '1')  then next_rd_fsm_state <= RD_POP;
        else                    next_rd_fsm_state <= RD_IDLE; end if;
      when RD_PUSH =>
        if (rcz = '1')     then next_rd_fsm_state <= RD_LATCH;
        elsif (pop = '1')  then next_rd_fsm_state <= RD_POP;
        else                    next_rd_fsm_state <= RD_IDLE; end if;
      when RD_POP =>
        next_rd_fsm_state <= RD_LATCH;
      when RD_LATCH =>
        if (fifo_wr = '1') then next_rd_fsm_state <= RD_PUSH;
        elsif (pop = '1')  then next_rd_fsm_state <= RD_POP;
        else                    next_rd_fsm_state <= RD_IDLE; end if;
      when others =>
        next_rd_fsm_state <= RD_IDLE;
    end case;
  end process;

  p_rd_out : process (rd_fsm_state)
  begin
    ren_rst   <= '0';
    rpp       <= '0';
    r_fifo_en <= '0';
    rdata_en  <= '0';
    r_bus_ack <= '0';
    case rd_fsm_state is
      when RD_PUSH =>
        rpp       <= '1';
        r_fifo_en <= '1';
        r_bus_ack <= '1';
      when RD_POP =>
        ren_rst   <= '1';
        r_fifo_en <= '1';
      when RD_LATCH =>
        rdata_en <= '1';
      when others =>
        null;
    end case;
  end process;

  p_wr_seq : process (bus_clk, bus_rst)
  begin
    if (bus_rst = '1') then wr_fsm_state <= WR_IDLE;
    elsif rising_edge(bus_clk) then wr_fsm_state <= next_wr_fsm_state; end if;
  end process;

  p_wr_next : process (wr_fsm_state, fifo_rd, wdata_avail)
  begin
    case wr_fsm_state is
      when WR_IDLE =>
        if (fifo_rd = '1')        then next_wr_fsm_state <= WR_POP;
        elsif (wdata_avail = '1') then next_wr_fsm_state <= WR_PUSH;
        else                           next_wr_fsm_state <= WR_IDLE; end if;
      when WR_PUSH =>
        if (fifo_rd = '1')        then next_wr_fsm_state <= WR_POP;
        else                           next_wr_fsm_state <= WR_IDLE; end if;
      when WR_POP =>
        if (wdata_avail = '1')    then next_wr_fsm_state <= WR_PUSH;
        else                           next_wr_fsm_state <= WR_IDLE; end if;
      when others =>
        next_wr_fsm_state <= WR_IDLE;
    end case;
  end process;

  p_wr_out : process (wr_fsm_state)
  begin
    wda_rst   <= '0';
    wpp       <= '0';
    w_fifo_en <= '0';
    w_bus_ack <= '0';
    case wr_fsm_state is
      when WR_PUSH =>
        wda_rst   <= '1';
        wpp       <= '1';
        w_fifo_en <= '1';
      when WR_POP =>
        w_bus_ack <= '1';
        w_fifo_en <= '1';
      when others =>
        null;
    end case;
  end process;

  mcr              <= (others => '0');
  msr              <= X"0b";
  rd_fifo_not_full <= '1' when (rd_bytes_avail /= X"8") else '0';
  lsr              <= '0' & rd_fifo_not_full & rd_fifo_not_full & "0000" & wr_fifo_not_empty;

  p_regs : process (bus_clk, bus_rst)
  begin
    if (bus_rst = '1') then
      ier     <= (others => '0');
      lcr     <= (others => '0');
      scr     <= (others => '0');
      reg_ack <= '0';
    elsif rising_edge(bus_clk) then
      if (bus_req = '1' and (lcr(7) = '1' or bus_addr /= "000")) then
        reg_ack <= '1';
      else
        reg_ack <= '0';
      end if;
      if (bus_access = '1' and bus_we = '1') then
        case bus_addr is
          when "001" => if (lcr(7) = '0') then ier <= bus_wdata(3 downto 0); end if;
          when "011" => lcr <= bus_wdata;
          when "111" => scr <= bus_wdata;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  fifo_rd                <= '1' when (bus_req = '1' and bus_we = '0' and bus_addr = "000" and lcr(7) = '0') else '0';
  fifo_wr                <= '1' when (bus_req = '1' and bus_we = '1' and bus_addr = "000" and lcr(7) = '0') else '0';
  rx_fifo_rst            <= '1' when (bus_access = '1' and bus_we = '1' and bus_addr = "010" and bus_wdata(1) = '1') else '0';
  tx_fifo_rst            <= '1' when (bus_access = '1' and bus_we = '1' and bus_addr = "010" and bus_wdata(2) = '1') else '0';
  rd_fifo_becoming_empty <= '1' when (r_fifo_en = '1' and rpp = '0' and rd_bytes_avail = X"1") else '0';
  iir_read               <= '1' when (bus_access = '1' and bus_we = '0' and bus_addr = "010") else '0';

  p_thr_arm : process (bus_clk, bus_rst)
  begin
    if (bus_rst = '1') then
      thr_int_arm <= '0';
    elsif rising_edge(bus_clk) then
      if (fifo_wr = '1' or rd_fifo_becoming_empty = '1') then
        thr_int_arm <= '1';
      elsif (iir_read = '1' and wr_fifo_not_empty = '0') then
        thr_int_arm <= '0';
      end if;
    end if;
  end process;

  p_iir : process (wr_fifo_not_empty, thr_int_arm, rd_fifo_not_full)
  begin
    if (wr_fifo_not_empty = '1') then
      iir <= X"04";
    elsif (thr_int_arm = '1' and rd_fifo_not_full = '1') then
      iir <= X"02";
    else
      iir <= X"01";
    end if;
  end process;

  p_rdata_mux : process (bus_addr, data_to_extbus, ier, iir, lcr, mcr, lsr, msr, scr)
  begin
    case bus_addr is
      when "000"  => bus_rdata <= data_to_extbus;
      when "001"  => bus_rdata <= X"0" & ier;
      when "010"  => bus_rdata <= iir;
      when "011"  => bus_rdata <= lcr;
      when "100"  => bus_rdata <= "000" & mcr;
      when "101"  => bus_rdata <= lsr;
      when "110"  => bus_rdata <= msr;
      when "111"  => bus_rdata <= scr;
      when others => bus_rdata <= (others => '0');
    end case;
  end process;

  data_from_extbus <= bus_wdata;
  int_o            <= (rd_fifo_not_full and thr_int_arm and ier(1)) or (wr_fifo_not_empty and ier(0));

end architecture rtl;
