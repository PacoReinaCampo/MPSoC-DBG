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

-- Bridge the serial port FIFOs to the bus.

entity peripheral_dbg_pu_or1k_jsp_biu is
  port (
    -- Debug interface signals
    tck_i             : in    std_logic;
    rst_i             : in    std_logic;
    data_i            : in    std_logic_vector(7 downto 0);
    data_o            : out   std_logic_vector(7 downto 0);
    bytes_free_o      : out   std_logic_vector(3 downto 0);
    bytes_available_o : out   std_logic_vector(3 downto 0);
    rd_strobe_i       : in    std_logic;
    wr_strobe_i       : in    std_logic;
    debug_select_i    : in    std_logic;

    -- AMBA4 AXI4 Bus Interface slave signals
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
end entity peripheral_dbg_pu_or1k_jsp_biu;

-- Implement the or1k JSP BIU datapath and control.

architecture rtl of peripheral_dbg_pu_or1k_jsp_biu is

  -- State encodings for the transfer sequencer.
  constant STATE_WR_IDLE : std_logic_vector(1 downto 0) := "00";
  constant STATE_WR_PUSH : std_logic_vector(1 downto 0) := "01";
  constant STATE_WR_POP  : std_logic_vector(1 downto 0) := "10";

  -- State encodings for the transfer sequencer.
  constant STATE_RD_IDLE  : std_logic_vector(1 downto 0) := "00";
  constant STATE_RD_PUSH  : std_logic_vector(1 downto 0) := "01";
  constant STATE_RD_POP   : std_logic_vector(1 downto 0) := "10";
  constant STATE_RD_LATCH : std_logic_vector(1 downto 0) := "11";

  component peripheral_dbg_pu_or1k_syncflop is
    port (
      -- Sample the incoming toggle with the destination clock.
      dest_clk  : in    std_logic;
      d_set     : in    std_logic;
      d_rst     : in    std_logic;
      reset     : in    std_logic;
      toggle_in : in    std_logic;
      d_out     : out   std_logic
    );
  end component;

  component peripheral_dbg_pu_or1k_syncreg is
    port (
      -- Clock and reset connections for the transfer logic.
      clk_a    : in    std_logic;
      clk_b    : in    std_logic;
      rst      : in    std_logic;
      data_in  : in    std_logic_vector(3 downto 0);
      data_out : out   std_logic_vector(3 downto 0)
    );
  end component;

  component peripheral_dbg_pu_or1k_bytefifo is
    port (
      -- A high push control writes a byte. A low level removes the oldest byte when enabled.
      clk         : in    std_logic;
      rst         : in    std_logic;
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
  signal bus_clk   : std_logic;
  signal bus_rst   : std_logic;
  signal bus_cyc   : std_logic;
  signal bus_stb   : std_logic;
  signal bus_we    : std_logic;
  signal bus_adr   : std_logic_vector(31 downto 0);
  signal bus_sel   : std_logic_vector(3 downto 0);
  signal bus_wdata : std_logic_vector(31 downto 0);
  signal bus_rdata : std_logic_vector(31 downto 0);
  signal bus_ack   : std_logic;

  -- Latch the request address and associated transfer fields.
  signal axi_s_state   : std_logic_vector(2 downto 0);
  signal axi_id_reg    : std_logic_vector(3 downto 0);
  signal axi_addr_reg  : std_logic_vector(31 downto 0);
  signal axi_wdata_reg : std_logic_vector(31 downto 0);
  signal axi_wstrb_reg : std_logic_vector(3 downto 0);
  signal axi_rdata_reg : std_logic_vector(31 downto 0);

  -- Buffer input data and transfer strobes.
  signal data_in : std_logic_vector(7 downto 0);
  signal rdata   : std_logic_vector(7 downto 0);
  signal wen_tff : std_logic;
  signal ren_tff : std_logic;

  -- A high push control writes a byte. A low level removes the oldest byte when enabled.
  signal bus_fifo_ack            : std_logic;
  signal wr_bytes_free           : std_logic_vector(3 downto 0);
  signal rd_bytes_avail          : std_logic_vector(3 downto 0);
  signal wr_bytes_avail          : std_logic_vector(3 downto 0);
  signal rd_bytes_avail_not_zero : std_logic;
  signal ren_sff_out             : std_logic;
  signal rd_fifo_data_out        : std_logic_vector(7 downto 0);
  signal data_to_bus             : std_logic_vector(7 downto 0);
  signal data_from_bus           : std_logic_vector(7 downto 0);
  signal wr_fifo_not_empty       : std_logic;
  signal rcvr_fifo_rst           : std_logic;
  signal xmit_fifo_rst           : std_logic;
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
  signal bus_rd      : std_logic;
  signal bus_wr      : std_logic;
  signal pop         : std_logic;
  signal rcz         : std_logic;

  -- Current state and decoded transition.
  signal rd_fsm_state      : std_logic_vector(1 downto 0);
  signal next_rd_fsm_state : std_logic_vector(1 downto 0);
  signal wr_fsm_state      : std_logic_vector(1 downto 0);
  signal next_wr_fsm_state : std_logic_vector(1 downto 0);

  -- Low bus byte and FIFO occupancy indicators.
  signal bus_data_lo            : std_logic_vector(31 downto 0);
  signal bus_data_hi            : std_logic_vector(31 downto 0);
  signal bus_reg_ack            : std_logic;
  signal rd_fifo_not_full       : std_logic;
  signal iir_gen                : std_logic_vector(2 downto 0);
  signal rd_fifo_becoming_empty : std_logic;

  -- Select the UART divisor latch or the overlapping data registers.
  signal reg_dlab_bit      : std_logic;
  signal reg_ier           : std_logic_vector(3 downto 0);
  signal reg_iir           : std_logic_vector(2 downto 0);
  signal thr_int_arm       : std_logic;
  signal reg_lsr           : std_logic_vector(7 downto 0);
  signal reg_dlab_bit_wren : std_logic;
  signal reg_ier_wren      : std_logic;
  signal reg_iir_rden      : std_logic;
  signal reg_lcr           : std_logic_vector(7 downto 0);
  signal reg_fcr_wren      : std_logic;

  -- UART modem control and register selection.
  signal reg_mcr     : std_logic_vector(7 downto 0);
  signal reg_msr     : std_logic_vector(7 downto 0);
  signal reg_scr     : std_logic_vector(7 downto 0);
  signal fifo_access : std_logic;
  signal sel_any     : std_logic;

begin

  -- Bus-specific slave bridge
  bus_clk <= axi4_aclk_i;
  bus_rst <= not axi4_aresetn_i;

  -- Update axi_s_state, axi_id_reg on the rising edge of bus_clk.
  p_axi_slave : process (bus_clk, bus_rst)
  begin

    if (bus_rst = '1') then
      axi_s_state   <= STATE_AXI_IDLE;
      axi_id_reg    <= (others => '0');
      axi_addr_reg  <= (others => '0');
      axi_wdata_reg <= (others => '0');
      axi_wstrb_reg <= (others => '0');
      axi_rdata_reg <= (others => '0');
    elsif rising_edge(bus_clk) then

      case axi_s_state is

        when STATE_AXI_IDLE =>

          if (axi4_awvalid_i = '1') then
            axi_id_reg   <= axi4_awid_i;
            axi_addr_reg <= axi4_awaddr_i;
            if (axi4_wvalid_i = '1') then
              axi_wdata_reg <= axi4_wdata_i;
              axi_wstrb_reg <= axi4_wstrb_i;
              if (axi4_wstrb_i = "0000") then
                axi_s_state <= STATE_AXI_BRESP;
              else
                axi_s_state <= STATE_AXI_WEXEC;
              end if;
            else
              axi_s_state <= STATE_AXI_WDATA;
            end if;
          elsif (axi4_arvalid_i = '1') then
            axi_id_reg   <= axi4_arid_i;
            axi_addr_reg <= axi4_araddr_i;
            axi_s_state  <= STATE_AXI_REXEC;
          end if;

        when STATE_AXI_WDATA =>

          if (axi4_wvalid_i = '1') then
            axi_wdata_reg <= axi4_wdata_i;
            axi_wstrb_reg <= axi4_wstrb_i;
            if (axi4_wstrb_i = "0000") then
              axi_s_state <= STATE_AXI_BRESP;
            else
              axi_s_state <= STATE_AXI_WEXEC;
            end if;
          end if;

        when STATE_AXI_WEXEC =>

          if (bus_ack = '1') then
            axi_s_state <= STATE_AXI_BRESP;
          end if;

        when STATE_AXI_BRESP =>

          if (axi4_bready_i = '1') then
            axi_s_state <= STATE_AXI_IDLE;
          end if;

        when STATE_AXI_REXEC =>

          if (bus_ack = '1') then
            axi_rdata_reg <= bus_rdata;
            axi_s_state   <= STATE_AXI_RRESP;
          end if;

        when STATE_AXI_RRESP =>

          if (axi4_rready_i = '1') then
            axi_s_state <= STATE_AXI_IDLE;
          end if;

        when others =>

          axi_s_state <= STATE_AXI_IDLE;

      end case;

    end if;

  end process p_axi_slave;

  bus_cyc   <= '1' when (axi_s_state = STATE_AXI_WEXEC or axi_s_state = STATE_AXI_REXEC) else '0';
  bus_stb   <= '1' when (axi_s_state = STATE_AXI_WEXEC or axi_s_state = STATE_AXI_REXEC) else '0';
  bus_we    <= '1' when (axi_s_state = STATE_AXI_WEXEC) else '0';
  bus_adr   <= axi_addr_reg;
  bus_sel   <= axi_wstrb_reg when (axi_s_state = STATE_AXI_WEXEC) else "1111";
  bus_wdata <= axi_wdata_reg;

  axi4_awready_o <= '1' when (axi_s_state = STATE_AXI_IDLE) else '0';
  axi4_wready_o  <= '1' when ((axi_s_state = STATE_AXI_IDLE and axi4_awvalid_i = '1') or axi_s_state = STATE_AXI_WDATA) else '0';
  axi4_bid_o     <= axi_id_reg;
  axi4_bresp_o   <= "00";
  axi4_bvalid_o  <= '1' when (axi_s_state = STATE_AXI_BRESP) else '0';
  axi4_arready_o <= '1' when (axi_s_state = STATE_AXI_IDLE and axi4_awvalid_i = '0') else '0';
  axi4_rid_o     <= axi_id_reg;
  axi4_rdata_o   <= axi_rdata_reg;
  axi4_rresp_o   <= "00";
  axi4_rlast_o   <= '1';
  axi4_rvalid_o  <= '1' when (axi_s_state = STATE_AXI_RRESP) else '0';

  -- TCK clock domain
  data_o <= rdata;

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

  -- Bus clock domain
  rd_bytes_avail_not_zero <= '1' when (rd_bytes_avail /= X"0") else '0';
  pop                     <= (ren_sff_out or (not debug_select_i)) and rd_bytes_avail_not_zero;
  rcz                     <= not rd_bytes_avail_not_zero;
  bus_fifo_ack            <= r_bus_ack or w_bus_ack;
  wr_fifo_not_empty       <= '1' when (wr_bytes_avail /= X"0") else '0';
  wr_fifo_rst             <= rst_i or rcvr_fifo_rst;
  rd_fifo_rst             <= rst_i or xmit_fifo_rst;

  -- Update rdata on the rising edge of bus_clk.
  p_rdata : process (bus_clk, rst_i)
  begin

    if (rst_i = '1') then
      rdata <= (others => '0');
    elsif rising_edge(bus_clk) then
      if (rdata_en = '1') then
        rdata <= rd_fifo_data_out;
      end if;
    end if;

  end process p_rdata;

  -- Connect the write-enable synchronizer interface.
  u_wen_sff : peripheral_dbg_pu_or1k_syncflop
    port map (
      dest_clk  => bus_clk,
      d_set     => '0',
      d_rst     => wda_rst,
      reset     => rst_i,
      toggle_in => wen_tff,
      d_out     => wdata_avail
    );

  -- Connect the read-enable synchronizer interface.
  u_ren_sff : peripheral_dbg_pu_or1k_syncflop
    port map (
      dest_clk  => bus_clk,
      d_set     => '0',
      d_rst     => ren_rst,
      reset     => rst_i,
      toggle_in => ren_tff,
      d_out     => ren_sff_out
    );

  -- Connect the free-space counter synchronizer interface.
  u_freespace_syncreg : peripheral_dbg_pu_or1k_syncreg
    port map (
      clk_a    => bus_clk,
      clk_b    => tck_i,
      rst      => rst_i,
      data_in  => wr_bytes_free,
      data_out => bytes_free_o
    );

  -- Connect the byte-count synchronizer interface.
  u_bytesavail_syncreg : peripheral_dbg_pu_or1k_syncreg
    port map (
      clk_a    => bus_clk,
      clk_b    => tck_i,
      rst      => rst_i,
      data_in  => rd_bytes_avail,
      data_out => bytes_available_o
    );

  -- Connect the write FIFO interface.
  u_wr_fifo : peripheral_dbg_pu_or1k_bytefifo
    port map (
      clk         => bus_clk,
      rst         => wr_fifo_rst,
      data_in     => data_in,
      data_out    => data_to_bus,
      push_pop_n  => wpp,
      en          => w_fifo_en,
      bytes_avail => wr_bytes_avail,
      bytes_free  => wr_bytes_free
    );

  -- Connect the read FIFO interface.
  u_rd_fifo : peripheral_dbg_pu_or1k_bytefifo
    port map (
      clk         => bus_clk,
      rst         => rd_fifo_rst,
      data_in     => data_from_bus,
      data_out    => rd_fifo_data_out,
      push_pop_n  => rpp,
      en          => r_fifo_en,
      bytes_avail => rd_bytes_avail,
      bytes_free  => open
    );

  -- Read FIFO FSM
  p_rd_seq : process (bus_clk, rst_i)
  begin

    if (rst_i = '1') then
      rd_fsm_state <= STATE_RD_IDLE;
    elsif rising_edge(bus_clk) then
      rd_fsm_state <= next_rd_fsm_state;
    end if;

  end process p_rd_seq;

  -- Compute next_rd_fsm_state from the current inputs.
  p_rd_next : process (rd_fsm_state, bus_wr, pop, rcz)
  begin

    case rd_fsm_state is

      when STATE_RD_IDLE =>

        if (bus_wr = '1') then
          next_rd_fsm_state <= STATE_RD_PUSH;
        elsif (pop = '1') then
          next_rd_fsm_state <= STATE_RD_POP;
        else
          next_rd_fsm_state <= STATE_RD_IDLE;
        end if;

      when STATE_RD_PUSH =>

        if (rcz = '1') then
          next_rd_fsm_state <= STATE_RD_LATCH;
        elsif (pop = '1') then
          next_rd_fsm_state <= STATE_RD_POP;
        else
          next_rd_fsm_state <= STATE_RD_IDLE;
        end if;

      when STATE_RD_POP =>

        next_rd_fsm_state <= STATE_RD_LATCH;

      when STATE_RD_LATCH =>

        if (bus_wr = '1') then
          next_rd_fsm_state <= STATE_RD_PUSH;
        elsif (pop = '1') then
          next_rd_fsm_state <= STATE_RD_POP;
        else
          next_rd_fsm_state <= STATE_RD_IDLE;
        end if;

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

      when STATE_RD_IDLE =>

        null;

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

  -- Write FIFO FSM
  p_wr_seq : process (bus_clk, rst_i)
  begin

    if (rst_i = '1') then
      wr_fsm_state <= STATE_WR_IDLE;
    elsif rising_edge(bus_clk) then
      wr_fsm_state <= next_wr_fsm_state;
    end if;

  end process p_wr_seq;

  -- Compute next_wr_fsm_state from the current inputs.
  p_wr_next : process (wr_fsm_state, bus_rd, wdata_avail)
  begin

    case wr_fsm_state is

      when STATE_WR_IDLE =>

        if (bus_rd = '1') then
          next_wr_fsm_state <= STATE_WR_POP;
        elsif (wdata_avail = '1') then
          next_wr_fsm_state <= STATE_WR_PUSH;
        else
          next_wr_fsm_state <= STATE_WR_IDLE;
        end if;

      when STATE_WR_PUSH =>

        if (bus_rd = '1') then
          next_wr_fsm_state <= STATE_WR_POP;
        else
          next_wr_fsm_state <= STATE_WR_IDLE;
        end if;

      when STATE_WR_POP =>

        if (wdata_avail = '1') then
          next_wr_fsm_state <= STATE_WR_PUSH;
        else
          next_wr_fsm_state <= STATE_WR_IDLE;
        end if;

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

      when STATE_WR_IDLE =>

        null;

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

  -- 16550 UART Register interface
  sel_any     <= bus_sel(3) or bus_sel(2) or bus_sel(1) or bus_sel(0);
  fifo_access <= (not bus_adr(2)) and bus_sel(3);
  bus_rd      <= bus_cyc and bus_stb and (not bus_we) and fifo_access and (not reg_dlab_bit);
  bus_wr      <= bus_cyc and bus_stb and bus_we and fifo_access and (not reg_dlab_bit);
  bus_ack     <= bus_fifo_ack or bus_reg_ack;

  reg_mcr <= X"00";
  reg_msr <= X"B0";
  reg_scr <= X"00";

  rd_fifo_not_full <= '1' when (rd_bytes_avail /= X"8") else '0';
  reg_lcr          <= reg_dlab_bit & "0000011";
  reg_lsr          <= '0' & rd_fifo_not_full & rd_fifo_not_full & "0000" & wr_fifo_not_empty;

  reg_dlab_bit_wren <= bus_cyc and bus_stb and bus_we and bus_sel(0) and (not bus_adr(2));
  reg_ier_wren      <= bus_cyc and bus_stb and bus_we and bus_sel(2) and (not bus_adr(2)) and (not reg_dlab_bit);
  reg_iir_rden      <= bus_cyc and bus_stb and (not bus_we) and bus_sel(1) and (not bus_adr(2));
  bus_reg_ack       <= bus_cyc and bus_stb and sel_any and (reg_dlab_bit or (not fifo_access));
  reg_fcr_wren      <= bus_cyc and bus_stb and bus_we and bus_sel(1) and (not bus_adr(2));

  rcvr_fifo_rst <= reg_fcr_wren and bus_wdata(9);
  xmit_fifo_rst <= reg_fcr_wren and bus_wdata(10);

  -- Update reg_dlab_bit, reg_ier on the rising edge of bus_clk.
  p_regs : process (bus_clk)
  begin

    if rising_edge(bus_clk) then
      if (bus_rst = '1') then
        reg_dlab_bit <= '0';
        reg_ier      <= (others => '0');
        thr_int_arm  <= '0';
      else
        if (reg_dlab_bit_wren = '1') then
          reg_dlab_bit <= bus_wdata(7);
        end if;
        if (reg_ier_wren = '1') then
          reg_ier <= bus_wdata(19 downto 16);
        end if;
        if (bus_wr = '1' or rd_fifo_becoming_empty = '1') then
          thr_int_arm <= '1';
        elsif (reg_iir_rden = '1' and wr_fifo_not_empty = '0') then
          thr_int_arm <= '0';
        end if;
      end if;
    end if;

  end process p_regs;

  rd_fifo_becoming_empty <= '1' when (r_fifo_en = '1' and rpp = '0' and rd_bytes_avail = X"1") else '0';

  -- Compute iir_gen from the current inputs.
  p_iir : process (thr_int_arm, rd_fifo_not_full, wr_fifo_not_empty)
  begin

    if (wr_fifo_not_empty = '1') then
      iir_gen <= "100";
    elsif (thr_int_arm = '1' and rd_fifo_not_full = '1') then
      iir_gen <= "010";
    else
      iir_gen <= "001";
    end if;

  end process p_iir;

  reg_iir       <= iir_gen;
  bus_data_lo   <= data_to_bus & "0000" & reg_ier & "00000" & reg_iir & reg_lcr;
  bus_data_hi   <= reg_mcr & reg_lsr & reg_msr & reg_scr;
  bus_rdata     <= bus_data_hi when (bus_adr(2) = '1') else bus_data_lo;
  data_from_bus <= bus_wdata(31 downto 24);
  int_o         <= (rd_fifo_not_full and thr_int_arm and reg_ier(1)) or (wr_fifo_not_empty and reg_ier(0));

end architecture rtl;
