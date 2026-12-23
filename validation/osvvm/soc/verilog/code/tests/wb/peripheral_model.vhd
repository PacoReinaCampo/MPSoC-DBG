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

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Declare the DII memory and UART transaction helpers for the testbench.
package peripheral_osvvm_model_pkg is

  -- Indices of the four traffic categories tracked by the coverage model.
  constant COV_BIN_MAM_REG    : natural := 0;
  constant COV_BIN_MAM_BURST  : natural := 1;
  constant COV_BIN_MAM_SINGLE : natural := 2;
  constant COV_BIN_UART_REG   : natural := 3;

  -- Two 32-bit words for single transfers and bursts.

  type word2_t is array (0 to 1) of std_logic_vector(31 downto 0);

  -- Four OSVVM counters indexed by transaction category.

  subtype bus_cov_bins_t is CovBinType(0 to 3);

  -- Send one 16-bit flit on the debug interconnect.

  procedure dii_send_flit (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s  : in  std_logic;
    signal flit_o : out dii_flit_t;
    signal rdy_i  : in  std_logic;
    -- Payload and final-flit indicator for this transfer.
    constant D_VAL : in  std_logic_vector(15 downto 0);
    constant L_VAL : in  std_logic
  );

  -- Receive one debug flit and its end-of-packet flag.

  procedure dii_recv_flit (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s  : in  std_logic;
    signal flit_i : in  dii_flit_t;
    signal rdy_o  : out std_logic;
    -- Received payload and end-of-packet marker.
    variable d_val : out std_logic_vector(15 downto 0);
    variable l_val : out std_logic
  );

  -- Read a 16-bit register from the addressed debug module.

  procedure dii_reg_read16 (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit_t;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit_t;
    signal out_rdy_o : out std_logic;
    -- Destination module and register address.
    constant DEST_ID : in  std_logic_vector(15 downto 0);
    constant REG_ADR : in  std_logic_vector(15 downto 0);
    -- Register value from the response payload.
    variable rdata : out std_logic_vector(15 downto 0)
  );

  -- Write 32-bit words through the memory access module.

  procedure dii_mam_write (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit_t;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit_t;
    signal out_rdy_o : out std_logic;
    -- Starting byte address, source buffer and number of words to send.
    constant ADDR   : in  std_logic_vector(31 downto 0);
    constant WORDS  : in  word2_t;
    constant NWORDS : in  integer
  );

  -- Read 32-bit words through the memory access module.

  procedure dii_mam_read (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit_t;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit_t;
    signal out_rdy_o : out std_logic;
    -- Starting byte address for the read request.
    constant ADDR : in  std_logic_vector(31 downto 0);
    -- Read buffer filled in transfer order.
    variable words : out word2_t;
    -- Number of 32-bit words to receive.
    constant NWORDS : in  integer
  );

  -- Create one coverage bin per transfer category.

  function init_bus_cov return bus_cov_bins_t;

  -- Record a completed operation in the selected bin.

  procedure mark_bus_bin (
    -- Mutable counters for this test run.
    variable bins : inout bus_cov_bins_t;
    -- Index of the completed operation.
    constant IDX : in natural
  );

  -- Check whether all transfer categories reached their targets.

  function all_bus_bins_covered (
    -- Coverage counts and required hit thresholds.
    bins : bus_cov_bins_t
  ) return boolean;

  -- Generate the next deterministic test pattern.

  function next_lfsr32 (
    -- Current 32-bit shift register value.
    lfsr_state : std_logic_vector(31 downto 0)
  ) return std_logic_vector;

end package peripheral_osvvm_model_pkg;

-- Implement the DII memory and UART transaction helpers for the testbench.

package body peripheral_osvvm_model_pkg is

  -- Drive valid on a falling edge and hold the flit until ready is sampled high.

  procedure dii_send_flit (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s  : in  std_logic;
    signal flit_o : out dii_flit_t;
    signal rdy_i  : in  std_logic;
    -- Payload and final-flit indicator for this transfer.
    constant D_VAL : in  std_logic_vector(15 downto 0);
    constant L_VAL : in  std_logic
  ) is

    -- Count additional rising edges while waiting for the handshake.
    variable guard : integer := 0;

  begin

    wait until falling_edge(clk_s);
    flit_o.data  <= D_VAL;
    flit_o.last  <= L_VAL;
    flit_o.valid <= '1';
    wait until rising_edge(clk_s);

    while rdy_i /= '1' and guard < 200 loop

      wait until rising_edge(clk_s);
      guard := guard + 1;

    end loop;

    -- Bound the wait for the receiver to accept a flit.
    a_send_ready : assert rdy_i = '1'
      report "DII send timeout" severity failure;
    wait until falling_edge(clk_s);
    flit_o.valid <= '0';

  end procedure dii_send_flit;

  -- Assert ready on a falling edge and sample the payload when valid goes high.

  procedure dii_recv_flit (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s  : in  std_logic;
    signal flit_i : in  dii_flit_t;
    signal rdy_o  : out std_logic;
    -- Received payload and end-of-packet marker.
    variable d_val : out std_logic_vector(15 downto 0);
    variable l_val : out std_logic
  ) is

    -- Count additional rising edges while waiting for the handshake.
    variable guard : integer := 0;

  begin

    wait until falling_edge(clk_s);
    rdy_o <= '1';
    wait until rising_edge(clk_s);

    while flit_i.valid /= '1' and guard < 200 loop

      wait until rising_edge(clk_s);
      guard := guard + 1;

    end loop;

    -- Bound the wait for the next response flit.
    a_receive_valid : assert flit_i.valid = '1'
      report "DII recv timeout" severity failure;
    d_val := flit_i.data;
    l_val := flit_i.last;
    wait until falling_edge(clk_s);
    rdy_o <= '0';

  end procedure dii_recv_flit;

  -- Issue the register request and skip three header flits before returning the value.

  procedure dii_reg_read16 (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit_t;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit_t;
    signal out_rdy_o : out std_logic;
    -- Destination module and register address.
    constant DEST_ID : in  std_logic_vector(15 downto 0);
    constant REG_ADR : in  std_logic_vector(15 downto 0);
    -- Register value from the response payload.
    variable rdata : out std_logic_vector(15 downto 0)
  ) is

    -- Header words and last flag consumed before reading the register value.
    variable header_flit_0 : std_logic_vector(15 downto 0);
    variable header_flit_1 : std_logic_vector(15 downto 0);
    variable header_flit_2 : std_logic_vector(15 downto 0);
    variable last_flag          : std_logic;

  begin

    dii_send_flit(clk_s, flit_o, in_rdy_i, DEST_ID, '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, REG_ADR, '1');
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_0, last_flag);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_1, last_flag);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_2, last_flag);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, rdata, last_flag);

  end procedure dii_reg_read16;

  -- Send the address and words high half first, marking the final low half as last.

  procedure dii_mam_write (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit_t;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit_t;
    signal out_rdy_o : out std_logic;
    -- Starting byte address, source buffer and number of words to send.
    constant ADDR   : in  std_logic_vector(31 downto 0);
    constant WORDS  : in  word2_t;
    constant NWORDS : in  integer
  ) is

    -- Memory command header and scratch storage for response flits.
    variable hdr           : std_logic_vector(15 downto 0);
    variable header_flit_0 : std_logic_vector(15 downto 0);
    variable header_flit_1 : std_logic_vector(15 downto 0);
    variable header_flit_2 : std_logic_vector(15 downto 0);
    variable last_flag     : std_logic;

  begin

    if NWORDS > 1 then
      hdr := X"E0" & std_logic_vector(to_unsigned(NWORDS, 8));
    else
      hdr := X"A00F";
    end if;

    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0001", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"8000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, hdr, '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, ADDR(31 downto 16), '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, ADDR(15 downto 0),  '0');

    for w in 0 to NWORDS - 1 loop

      dii_send_flit(clk_s, flit_o, in_rdy_i, WORDS(w)(31 downto 16), '0');

      if w = NWORDS - 1 then
        dii_send_flit(clk_s, flit_o, in_rdy_i, WORDS(w)(15 downto 0), '1');
      else
        dii_send_flit(clk_s, flit_o, in_rdy_i, WORDS(w)(15 downto 0), '0');
      end if;

    end loop;

    -- Receive 3-flit sync ACK
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_0, last_flag);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_1, last_flag);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_2, last_flag);

  end procedure dii_mam_write;

  -- Discard the response header and assemble each word from two 16-bit flits.

  procedure dii_mam_read (
    -- Clock, packet data and ready/valid handshake.
    signal clk_s     : in  std_logic;
    signal flit_o    : out dii_flit_t;
    signal in_rdy_i  : in  std_logic;
    signal flit_i    : in  dii_flit_t;
    signal out_rdy_o : out std_logic;
    -- Starting byte address for the read request.
    constant ADDR : in  std_logic_vector(31 downto 0);
    -- Read buffer filled in transfer order.
    variable words : out word2_t;
    -- Number of 32-bit words to receive.
    constant NWORDS : in  integer
  ) is

    -- Memory command header and scratch storage for response flits.
    variable hdr           : std_logic_vector(15 downto 0);
    variable header_flit_0 : std_logic_vector(15 downto 0);
    variable header_flit_1 : std_logic_vector(15 downto 0);
    variable header_flit_2 : std_logic_vector(15 downto 0);
    variable hi            : std_logic_vector(15 downto 0);
    variable lo            : std_logic_vector(15 downto 0);
    variable last_flag     : std_logic;

  begin

    words := (others => (others => '0'));

    if NWORDS > 1 then
      hdr := X"40" & std_logic_vector(to_unsigned(NWORDS, 8));
    else
      hdr := X"0000";
    end if;

    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0001", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"0000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, X"8000", '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, hdr, '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, ADDR(31 downto 16), '0');
    dii_send_flit(clk_s, flit_o, in_rdy_i, ADDR(15 downto 0),  '1');
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_0, last_flag);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_1, last_flag);
    dii_recv_flit(clk_s, flit_i, out_rdy_o, header_flit_2, last_flag);

    for w in 0 to NWORDS - 1 loop

      dii_recv_flit(clk_s, flit_i, out_rdy_o, hi, last_flag);
      dii_recv_flit(clk_s, flit_i, out_rdy_o, lo, last_flag);
      words(w) := hi & lo;

    end loop;

  end procedure dii_mam_read;

  -- Initialize each bin with zero hits and a target of one hit.

  function init_bus_cov return bus_cov_bins_t is

    -- Bin array returned to the calling testbench.
    variable res : bus_cov_bins_t;

  begin

    for i in res'range loop

      res(i) := (BinVal => (1 => (min => i, max => i)), Action => COV_COUNT, Count => 0, AtLeast => 1, Weight => 1);

    end loop;

    return res;

  end function init_bus_cov;

  -- Increment the hit count without modifying the coverage goal.

  procedure mark_bus_bin (
    -- Mutable counters for this test run.
    variable bins : inout bus_cov_bins_t;
    -- Index of the completed operation.
    constant IDX : in natural
  ) is
  begin

    bins(IDX).Count := bins(IDX).Count + 1;

  end procedure mark_bus_bin;

  -- Return false on the first bin below its minimum count.

  function all_bus_bins_covered (
    -- Coverage counts and required hit thresholds.
    bins : bus_cov_bins_t
  ) return boolean is
  begin

    for i in bins'range loop

      if bins(i).Count < bins(i).AtLeast then
        return false;
      end if;

    end loop;

    return true;

  end function all_bus_bins_covered;

  -- Shift in the XOR feedback from bits 31, 21, 1 and 0.

  function next_lfsr32 (
    -- Current 32-bit shift register value.
    lfsr_state : std_logic_vector(31 downto 0)
  ) return std_logic_vector is

    -- Feedback bit inserted at the low end of the shift register.
    variable fb : std_logic;

  begin

    fb := lfsr_state(31) xor lfsr_state(21) xor lfsr_state(1) xor lfsr_state(0);
    return lfsr_state(30 downto 0) & fb;

  end function next_lfsr32;

end package body peripheral_osvvm_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Serve Wishbone transactions in the debug memory test.

entity peripheral_dbg_ram_b3_wb is
  port (
    -- Bus clock, active-high synchronous reset and memory transfer signals.
    wb_clk_i : in    std_logic;
    wb_rst_i : in    std_logic;
    wb_adr_i : in    std_logic_vector(31 downto 0);
    wb_dat_i : in    std_logic_vector(31 downto 0);
    wb_sel_i : in    std_logic_vector(3 downto 0);
    wb_we_i  : in    std_logic;
    wb_bte_i : in    std_logic_vector(1 downto 0);
    wb_cti_i : in    std_logic_vector(2 downto 0);
    wb_cyc_i : in    std_logic;
    wb_stb_i : in    std_logic;
    wb_ack_o : out   std_logic;
    wb_err_o : out   std_logic;
    wb_rty_o : out   std_logic;
    wb_dat_o : out   std_logic_vector(31 downto 0)
  );
end entity peripheral_dbg_ram_b3_wb;

-- Model a zero-initialized, 32-bit memory on the Wishbone bus.

architecture rtl of peripheral_dbg_ram_b3_wb is

  -- Address bits 9 through 2 select one of 256 words.

  type mem_t is array (0 to 255) of std_logic_vector(31 downto 0);

  -- RAM contents initialized to zero.
  signal mem : mem_t := (others => (others => '0'));

  -- Registered acknowledgment for the active bus cycle.
  signal ack_r : std_logic := '0';

begin

  wb_ack_o <= ack_r;
  wb_err_o <= '0';
  wb_rty_o <= '0';
  -- Acknowledge active requests for one cycle and apply byte selects on writes.
  p_memory : process (wb_clk_i)

    -- Word index decoded from address bits 9 through 2.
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
          idx   := to_integer(unsigned(wb_adr_i(9 downto 2)));
          if wb_we_i = '1' then
            if wb_sel_i(0) = '1' then
              mem(idx)( 7 downto  0) <= wb_dat_i( 7 downto  0);
            end if;
            if wb_sel_i(1) = '1' then
              mem(idx)(15 downto  8) <= wb_dat_i(15 downto  8);
            end if;
            if wb_sel_i(2) = '1' then
              mem(idx)(23 downto 16) <= wb_dat_i(23 downto 16);
            end if;
            if wb_sel_i(3) = '1' then
              mem(idx)(31 downto 24) <= wb_dat_i(31 downto 24);
            end if;
          else
            wb_dat_o <= mem(idx);
          end if;
        end if;
      end if;
    end if;

  end process p_memory;

end architecture rtl;
