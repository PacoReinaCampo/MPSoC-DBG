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

-- Connect the bus to the JTAG serial port.

entity peripheral_dbg_pu_riscv_jsp_axi4_biu is
  port (
    -- Debug interface signals
    tck_i             : in    std_logic;
    rst_i             : in    std_logic;
    data_i            : in    std_logic_vector(7 downto 0);
    data_o            : out   std_logic_vector(7 downto 0);
    bytes_available_o : out   std_logic_vector(3 downto 0);
    bytes_free_o      : out   std_logic_vector(3 downto 0);
    rd_strobe_i       : in    std_logic;
    wr_strobe_i       : in    std_logic;

    -- AMBA4 AXI4 Bus Interface JSP slave signals
    aclk     : in    std_logic;
    areset_n : in    std_logic;
    awid     : in    std_logic_vector(3 downto 0);
    awaddr   : in    std_logic_vector(2 downto 0);
    awvalid  : in    std_logic;
    awready  : out   std_logic;
    wdata    : in    std_logic_vector(7 downto 0);
    wstrb    : in    std_logic_vector(0 downto 0);
    wlast    : in    std_logic;
    wvalid   : in    std_logic;
    wready   : out   std_logic;
    bid      : out   std_logic_vector(3 downto 0);
    bresp    : out   std_logic_vector(1 downto 0);
    bvalid   : out   std_logic;
    bready   : in    std_logic;
    arid     : in    std_logic_vector(3 downto 0);
    araddr   : in    std_logic_vector(2 downto 0);
    arvalid  : in    std_logic;
    arready  : out   std_logic;
    rid      : out   std_logic_vector(3 downto 0);
    rdata    : out   std_logic_vector(7 downto 0);
    rresp    : out   std_logic_vector(1 downto 0);
    rlast    : out   std_logic;
    rvalid   : out   std_logic;
    rready   : in    std_logic;
    int_o    : out   std_logic
  );
end entity peripheral_dbg_pu_riscv_jsp_axi4_biu;

-- Implement the riscv JSP AXI4 BIU datapath and control.

architecture rtl of peripheral_dbg_pu_riscv_jsp_axi4_biu is

  -- State encodings for reads from the serial FIFO.
  constant STATE_RD_IDLE  : std_logic_vector(1 downto 0) := "11";
  constant STATE_RD_PUSH  : std_logic_vector(1 downto 0) := "10";
  constant STATE_RD_POP   : std_logic_vector(1 downto 0) := "01";
  constant STATE_RD_LATCH : std_logic_vector(1 downto 0) := "00";

  -- State encodings for writes to the serial FIFO.
  constant STATE_WR_IDLE : std_logic_vector(1 downto 0) := "10";
  constant STATE_WR_PUSH : std_logic_vector(1 downto 0) := "01";
  constant STATE_WR_POP  : std_logic_vector(1 downto 0) := "00";

  component peripheral_dbg_pu_riscv_syncflop is
    port (
      -- Sample the incoming toggle with the destination clock.
      reset     : in    std_logic;
      dest_clk  : in    std_logic;
      d_set     : in    std_logic;
      d_rst     : in    std_logic;
      toggle_in : in    std_logic;
      d_out     : out   std_logic
    );
  end component;

  component peripheral_dbg_pu_riscv_syncreg is
    port (
      -- Clock and reset connections for the transfer logic.
      rst      : in    std_logic;
      clk_a    : in    std_logic;
      clk_b    : in    std_logic;
      data_in  : in    std_logic_vector(3 downto 0);
      data_out : out   std_logic_vector(3 downto 0)
    );
  end component;

  component peripheral_dbg_pu_riscv_bytefifo is
    port (
      -- A high push control writes a byte. A low level removes the oldest byte when enabled.
      rst         : in    std_logic;
      clk         : in    std_logic;
      data_in     : in    std_logic_vector(7 downto 0);
      data_out    : out   std_logic_vector(7 downto 0);
      push_pop_n  : in    std_logic;
      en          : in    std_logic;
      bytes_avail : out   std_logic_vector(3 downto 0);
      bytes_free  : out   std_logic_vector(3 downto 0)
    );
  end component;

  -- State encodings for the transfer sequencer.
  constant STATE_AXI_IDLE  : std_logic_vector(2 downto 0) := "000";
  constant STATE_AXI_WDATA : std_logic_vector(2 downto 0) := "001";
  constant STATE_AXI_WEXEC : std_logic_vector(2 downto 0) := "010";
  constant STATE_AXI_BRESP : std_logic_vector(2 downto 0) := "011";
  constant STATE_AXI_REXEC : std_logic_vector(2 downto 0) := "100";
  constant STATE_AXI_RRESP : std_logic_vector(2 downto 0) := "101";

  -- Clock and reset connections for the transfer logic.
  signal bus_clk    : std_logic;
  signal bus_rst    : std_logic;
  signal bus_req    : std_logic;
  signal bus_access : std_logic;
  signal bus_we     : std_logic;
  signal bus_addr   : std_logic_vector(2 downto 0);
  signal bus_wdata  : std_logic_vector(7 downto 0);
  signal bus_rdata  : std_logic_vector(7 downto 0);

  -- Latch the request address and associated transfer fields.
  signal axi_s_state   : std_logic_vector(2 downto 0);
  signal axi_id_reg    : std_logic_vector(3 downto 0);
  signal axi_addr_reg  : std_logic_vector(2 downto 0);
  signal axi_wdata_reg : std_logic_vector(7 downto 0);
  signal axi_rdata_reg : std_logic_vector(7 downto 0);

  -- Buffer input data and transfer strobes.
  signal data_in    : std_logic_vector(7 downto 0);
  signal jtag_rdata : std_logic_vector(7 downto 0);
  signal wen_tff    : std_logic;
  signal ren_tff    : std_logic;

  -- A high push control writes a byte. A low level removes the oldest byte when enabled.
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

  -- Control serial FIFO transfers and issue bus acknowledgments.
  signal wda_rst   : std_logic;
  signal wpp       : std_logic;
  signal w_fifo_en : std_logic;
  signal ren_rst   : std_logic;
  signal rdata_en  : std_logic;
  signal rpp       : std_logic;
  signal r_fifo_en : std_logic;
  signal r_bus_ack : std_logic;
  signal w_bus_ack : std_logic;

  -- Track queued write data and the remaining receive count.
  signal wdata_avail : std_logic;
  signal fifo_rd     : std_logic;
  signal fifo_wr     : std_logic;
  signal pop         : std_logic;
  signal rcz         : std_logic;

  -- Current state and decoded transition.
  signal rd_fsm_state      : std_logic_vector(1 downto 0);
  signal next_rd_fsm_state : std_logic_vector(1 downto 0);
  signal wr_fsm_state      : std_logic_vector(1 downto 0);
  signal next_wr_fsm_state : std_logic_vector(1 downto 0);

  -- UART control, status and scratch registers.
  signal ier : std_logic_vector(3 downto 0);
  signal iir : std_logic_vector(7 downto 0);
  signal lcr : std_logic_vector(7 downto 0);
  signal mcr : std_logic_vector(4 downto 0);
  signal lsr : std_logic_vector(7 downto 0);
  signal msr : std_logic_vector(7 downto 0);
  signal scr : std_logic_vector(7 downto 0);

  -- Register access completion and UART read strobes.
  signal reg_ack                : std_logic;
  signal rd_fifo_not_full       : std_logic;
  signal rd_fifo_becoming_empty : std_logic;
  signal thr_int_arm            : std_logic;
  signal iir_read               : std_logic;

begin

  bus_clk <= aclk;
  bus_rst <= not areset_n;

  -- Update axi_s_state, axi_id_reg on the rising edge of bus_clk.
  p_axi_s : process (bus_clk, bus_rst)
  begin

    if (bus_rst = '1') then
      axi_s_state   <= STATE_AXI_IDLE;
      axi_id_reg    <= (others => '0');
      axi_addr_reg  <= (others => '0');
      axi_wdata_reg <= (others => '0');
      axi_rdata_reg <= (others => '0');
    elsif rising_edge(bus_clk) then

      case axi_s_state is

        when STATE_AXI_IDLE =>

          if (awvalid = '1') then
            axi_id_reg   <= awid;
            axi_addr_reg <= awaddr;
            if (wvalid = '1') then
              axi_wdata_reg <= wdata;
              if (wstrb(0) = '0') then
                axi_s_state <= STATE_AXI_BRESP;
              else
                axi_s_state <= STATE_AXI_WEXEC;
              end if;
            else
              axi_s_state <= STATE_AXI_WDATA;
            end if;
          elsif (arvalid = '1') then
            axi_id_reg   <= arid;
            axi_addr_reg <= araddr;
            axi_s_state  <= STATE_AXI_REXEC;
          end if;

        when STATE_AXI_WDATA =>

          if (wvalid = '1') then
            axi_wdata_reg <= wdata;
            if (wstrb(0) = '0') then
              axi_s_state <= STATE_AXI_BRESP;
            else
              axi_s_state <= STATE_AXI_WEXEC;
            end if;
          end if;

        when STATE_AXI_WEXEC =>

          if (fifo_ack = '1' or reg_ack = '1') then axi_s_state <= STATE_AXI_BRESP; end if;

        when STATE_AXI_BRESP =>

          if (bready = '1') then axi_s_state <= STATE_AXI_IDLE; end if;

        when STATE_AXI_REXEC =>

          if (fifo_ack = '1' or reg_ack = '1') then
            axi_rdata_reg <= bus_rdata;
            axi_s_state   <= STATE_AXI_RRESP;
          end if;

        when STATE_AXI_RRESP =>

          if (rready = '1') then axi_s_state <= STATE_AXI_IDLE; end if;

        when others =>

          axi_s_state <= STATE_AXI_IDLE;

      end case;

    end if;

  end process p_axi_s;

  bus_req    <= '1' when (axi_s_state = STATE_AXI_WEXEC or axi_s_state = STATE_AXI_REXEC) else '0';
  bus_access <= '1' when (axi_s_state = STATE_AXI_WEXEC or axi_s_state = STATE_AXI_REXEC) else '0';
  bus_we     <= '1' when (axi_s_state = STATE_AXI_WEXEC) else '0';
  bus_addr   <= axi_addr_reg;
  bus_wdata  <= axi_wdata_reg;

  awready <= '1' when (axi_s_state = STATE_AXI_IDLE) else '0';
  wready  <= '1' when ((axi_s_state = STATE_AXI_IDLE and awvalid = '1') or axi_s_state = STATE_AXI_WDATA) else '0';
  bid     <= axi_id_reg;
  bresp   <= "00";
  bvalid  <= '1' when (axi_s_state = STATE_AXI_BRESP) else '0';
  arready <= '1' when (axi_s_state = STATE_AXI_IDLE and awvalid = '0') else '0';
  rid     <= axi_id_reg;
  rdata   <= axi_rdata_reg;
  rresp   <= "00";
  rlast   <= '1';
  rvalid  <= '1' when (axi_s_state = STATE_AXI_RRESP) else '0';

  data_o <= jtag_rdata;

  -- Update wen_tff, ren_tff on the rising edge of tck_i.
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

  end process p_tck;

  rd_bytes_avail_not_zero <= reduce_or(rd_bytes_avail);
  pop                     <= ren_sff_out and rd_bytes_avail_not_zero;
  rcz                     <= not rd_bytes_avail_not_zero;
  fifo_ack                <= r_bus_ack or w_bus_ack;
  wr_fifo_not_empty       <= reduce_or(wr_bytes_avail);
  wr_fifo_rst             <= rst_i or rx_fifo_rst;
  rd_fifo_rst             <= rst_i or tx_fifo_rst;

  -- Update jtag_rdata on the rising edge of bus_clk.
  p_rdata : process (bus_clk, bus_rst)
  begin

    if (bus_rst = '1') then
      jtag_rdata <= (others => '0');
    elsif rising_edge(bus_clk) then
      if (rdata_en = '1') then
        jtag_rdata <= rd_fifo_data_out;
      end if;
    end if;

  end process p_rdata;

  -- Connect the write-enable synchronizer interface.
  u_wen_sff : peripheral_dbg_pu_riscv_syncflop
    port map (
      reset     => rst_i,
      dest_clk  => bus_clk,
      d_set     => '0',
      d_rst     => wda_rst,
      toggle_in => wen_tff,
      d_out     => wdata_avail
    );

  -- Connect the read-enable synchronizer interface.
  u_ren_sff : peripheral_dbg_pu_riscv_syncflop
    port map (
      reset     => rst_i,
      dest_clk  => bus_clk,
      d_set     => '0',
      d_rst     => ren_rst,
      toggle_in => ren_tff,
      d_out     => ren_sff_out
    );

  -- Connect the free-space counter synchronizer interface.
  u_freespace_syncreg : peripheral_dbg_pu_riscv_syncreg
    port map (
      rst      => rst_i,
      clk_a    => bus_clk,
      clk_b    => tck_i,
      data_in  => wr_bytes_free,
      data_out => bytes_free_o
    );

  -- Connect the byte-count synchronizer interface.
  u_bytesavail_syncreg : peripheral_dbg_pu_riscv_syncreg
    port map (
      rst      => rst_i,
      clk_a    => bus_clk,
      clk_b    => tck_i,
      data_in  => rd_bytes_avail,
      data_out => bytes_available_o
    );

  -- Connect the write FIFO interface.
  u_wr_fifo : peripheral_dbg_pu_riscv_bytefifo
    port map (
      rst         => wr_fifo_rst,
      clk         => bus_clk,
      data_in     => data_in,
      data_out    => data_to_extbus,
      push_pop_n  => wpp,
      en          => w_fifo_en,
      bytes_avail => wr_bytes_avail,
      bytes_free  => wr_bytes_free
    );

  -- Connect the read FIFO interface.
  u_rd_fifo : peripheral_dbg_pu_riscv_bytefifo
    port map (
      rst         => rd_fifo_rst,
      clk         => bus_clk,
      data_in     => data_from_extbus,
      data_out    => rd_fifo_data_out,
      push_pop_n  => rpp,
      en          => r_fifo_en,
      bytes_avail => rd_bytes_avail,
      bytes_free  => open
    );

  -- Update rd seq on the rising edge of bus_clk.
  p_rd_seq : process (bus_clk, bus_rst)
  begin

    if (bus_rst = '1') then rd_fsm_state <= STATE_RD_IDLE;
    elsif rising_edge(bus_clk) then rd_fsm_state <= next_rd_fsm_state; end if;

  end process p_rd_seq;

  -- Compute next_rd_fsm_state from the current inputs.
  p_rd_next : process (rd_fsm_state, fifo_wr, pop, rcz)
  begin

    case rd_fsm_state is

      when STATE_RD_IDLE =>

        if (fifo_wr = '1') then next_rd_fsm_state <= STATE_RD_PUSH;
        elsif (pop = '1') then next_rd_fsm_state <= STATE_RD_POP;
        else                    next_rd_fsm_state <= STATE_RD_IDLE; end if;

      when STATE_RD_PUSH =>

        if (rcz = '1') then next_rd_fsm_state <= STATE_RD_LATCH;
        elsif (pop = '1') then next_rd_fsm_state <= STATE_RD_POP;
        else                    next_rd_fsm_state <= STATE_RD_IDLE; end if;

      when STATE_RD_POP =>

        next_rd_fsm_state <= STATE_RD_LATCH;

      when STATE_RD_LATCH =>

        if (fifo_wr = '1') then next_rd_fsm_state <= STATE_RD_PUSH;
        elsif (pop = '1') then next_rd_fsm_state <= STATE_RD_POP;
        else                    next_rd_fsm_state <= STATE_RD_IDLE; end if;

      when others =>

        next_rd_fsm_state <= STATE_RD_IDLE;

    end case;

  end process p_rd_next;

  -- Compute ren_rst, rpp from the current inputs.
  p_rd_out : process (rd_fsm_state)
  begin

    ren_rst   <= '0';
    rpp       <= '0';
    r_fifo_en <= '0';
    rdata_en  <= '0';
    r_bus_ack <= '0';

    case rd_fsm_state is

      when STATE_RD_PUSH =>

        rpp       <= '1';
        r_fifo_en <= '1';
        r_bus_ack <= '1';

      when STATE_RD_POP =>

        ren_rst   <= '1';
        r_fifo_en <= '1';

      when STATE_RD_LATCH =>

        rdata_en <= '1';

      when others =>

        null;

    end case;

  end process p_rd_out;

  -- Update wr seq on the rising edge of bus_clk.
  p_wr_seq : process (bus_clk, bus_rst)
  begin

    if (bus_rst = '1') then wr_fsm_state <= STATE_WR_IDLE;
    elsif rising_edge(bus_clk) then wr_fsm_state <= next_wr_fsm_state; end if;

  end process p_wr_seq;

  -- Evaluate the wr next logic.
  p_wr_next : process (wr_fsm_state, fifo_rd, wdata_avail)
  begin

    case wr_fsm_state is

      when STATE_WR_IDLE =>

        if (fifo_rd = '1') then next_wr_fsm_state <= STATE_WR_POP;
        elsif (wdata_avail = '1') then next_wr_fsm_state <= STATE_WR_PUSH;
        else                           next_wr_fsm_state <= STATE_WR_IDLE; end if;

      when STATE_WR_PUSH =>

        if (fifo_rd = '1') then next_wr_fsm_state <= STATE_WR_POP;
        else                           next_wr_fsm_state <= STATE_WR_IDLE; end if;

      when STATE_WR_POP =>

        if (wdata_avail = '1') then next_wr_fsm_state <= STATE_WR_PUSH;
        else                           next_wr_fsm_state <= STATE_WR_IDLE; end if;

      when others =>

        next_wr_fsm_state <= STATE_WR_IDLE;

    end case;

  end process p_wr_next;

  -- Compute wda_rst, wpp from the current inputs.
  p_wr_out : process (wr_fsm_state)
  begin

    wda_rst   <= '0';
    wpp       <= '0';
    w_fifo_en <= '0';
    w_bus_ack <= '0';

    case wr_fsm_state is

      when STATE_WR_PUSH =>

        wda_rst   <= '1';
        wpp       <= '1';
        w_fifo_en <= '1';

      when STATE_WR_POP =>

        w_bus_ack <= '1';
        w_fifo_en <= '1';

      when others =>

        null;

    end case;

  end process p_wr_out;

  mcr              <= (others => '0');
  msr              <= X"0b";
  rd_fifo_not_full <= '1' when (rd_bytes_avail /= X"8") else '0';
  lsr              <= '0' & rd_fifo_not_full & rd_fifo_not_full & "0000" & wr_fifo_not_empty;

  -- Update ier, lcr on the rising edge of bus_clk.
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

  end process p_regs;

  fifo_rd                <= '1' when (bus_req = '1' and bus_we = '0' and bus_addr = "000" and lcr(7) = '0') else '0';
  fifo_wr                <= '1' when (bus_req = '1' and bus_we = '1' and bus_addr = "000" and lcr(7) = '0') else '0';
  rx_fifo_rst            <= '1' when (bus_access = '1' and bus_we = '1' and bus_addr = "010" and bus_wdata(1) = '1') else '0';
  tx_fifo_rst            <= '1' when (bus_access = '1' and bus_we = '1' and bus_addr = "010" and bus_wdata(2) = '1') else '0';
  rd_fifo_becoming_empty <= '1' when (r_fifo_en = '1' and rpp = '0' and rd_bytes_avail = X"1") else '0';
  iir_read               <= '1' when (bus_access = '1' and bus_we = '0' and bus_addr = "010") else '0';

  -- Update thr_int_arm on the rising edge of bus_clk.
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

  end process p_thr_arm;

  -- Compute iir from the current inputs.
  p_iir : process (wr_fifo_not_empty, thr_int_arm, rd_fifo_not_full)
  begin

    if (wr_fifo_not_empty = '1') then
      iir <= X"04";
    elsif (thr_int_arm = '1' and rd_fifo_not_full = '1') then
      iir <= X"02";
    else
      iir <= X"01";
    end if;

  end process p_iir;

  -- Evaluate the rdata mux logic.
  p_rdata_mux : process (bus_addr, data_to_extbus, ier, iir, lcr, mcr, lsr, msr, scr)
  begin

    case bus_addr is

      when "000" => bus_rdata <= data_to_extbus;

      when "001" => bus_rdata <= X"0" & ier;

      when "010" => bus_rdata <= iir;

      when "011" => bus_rdata <= lcr;

      when "100" => bus_rdata <= "000" & mcr;

      when "101" => bus_rdata <= lsr;

      when "110" => bus_rdata <= msr;

      when "111" => bus_rdata <= scr;

      when others => bus_rdata <= (others => '0');

    end case;

  end process p_rdata_mux;

  data_from_extbus <= bus_wdata;
  int_o            <= (rd_fifo_not_full and thr_int_arm and ier(1)) or (wr_fifo_not_empty and ier(0));

end architecture rtl;
