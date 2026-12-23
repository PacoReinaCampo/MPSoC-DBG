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
--              AMBA4 AHB-Lite Bus Interface                                  --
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
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Declare the DII memory and UART transaction helpers for the testbench.
package peripheral_types_model_pkg is

  -- Two 32-bit words for single transfers and bursts.

  type word2_t is array (0 to 1) of std_logic_vector(31 downto 0);

  -- One read or write with its reference payload.

  type soc_tx_t is record
    -- Direction, byte address, transfer length in words and expected values.
    is_write : boolean;
    addr     : std_logic_vector(31 downto 0);
    nwords   : integer;
    data     : word2_t;
  end record;

  -- Ordered sequence of typed memory accesses.

  type soc_cases_t is array (natural range <>) of soc_tx_t;

  -- Pair each write with a read at the same address to check the stored words.
  constant SOC_TEST_VECTOR : soc_cases_t(0 to 3) := ((true,  X"00000010", 2, (X"11223344", X"55667788")), (false, X"00000010", 2, (X"11223344", X"55667788")), (true,  X"00000050", 1, (X"A55A1234", X"00000000")), (false, X"00000050", 1, (X"A55A1234", X"00000000")));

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

end package peripheral_types_model_pkg;

-- Implement the DII memory and UART transaction helpers for the testbench.

package body peripheral_types_model_pkg is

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
    variable last_flag     : std_logic;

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

end package body peripheral_types_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Serve AHB-Lite transactions in the debug memory test.

entity peripheral_dbg_ram_b3_ahb4 is
  port (
    -- Bus clock, active-low asynchronous reset and memory transfer signals.
    ahb4_clk_i       : in    std_logic;
    ahb4_rstn_i      : in    std_logic;
    ahb4_hsel_i      : in    std_logic;
    ahb4_haddr_i     : in    std_logic_vector(31 downto 0);
    ahb4_hwdata_i    : in    std_logic_vector(31 downto 0);
    ahb4_hrdata_o    : out   std_logic_vector(31 downto 0);
    ahb4_hwrite_i    : in    std_logic;
    ahb4_hsize_i     : in    std_logic_vector(2 downto 0);
    ahb4_hburst_i    : in    std_logic_vector(2 downto 0);
    ahb4_hprot_i     : in    std_logic_vector(3 downto 0);
    ahb4_htrans_i    : in    std_logic_vector(1 downto 0);
    ahb4_hmastlock_i : in    std_logic;
    ahb4_hready_o    : out   std_logic;
    ahb4_hresp_o     : out   std_logic
  );
end entity peripheral_dbg_ram_b3_ahb4;

-- Model a zero-initialized, 32-bit memory on the AHB-Lite bus.

architecture rtl of peripheral_dbg_ram_b3_ahb4 is

  -- Address bits 9 through 2 select one of 256 words.

  type mem_t is array (0 to 255) of std_logic_vector(31 downto 0);

  -- RAM contents initialized to zero.
  signal mem : mem_t := (others => (others => '0'));

  -- Write address retained until the data phase.
  signal wr_phase : std_logic              := '0';
  signal wr_idx   : integer range 0 to 255 := 0;

begin

  ahb4_hready_o <= '1';
  ahb4_hresp_o  <= '0';
  -- Save the write address for the following data phase and register read data.
  p_memory : process (ahb4_clk_i, ahb4_rstn_i)
  begin

    if ahb4_rstn_i = '0' then
      wr_phase      <= '0';
      wr_idx        <= 0;
      ahb4_hrdata_o <= (others => '0');
      mem           <= (others => (others => '0'));
    elsif rising_edge(ahb4_clk_i) then
      if wr_phase = '1' then
        mem(wr_idx) <= ahb4_hwdata_i;
      end if;
      wr_phase <= '0';
      if ahb4_hsel_i = '1' and ahb4_htrans_i(1) = '1' then
        if ahb4_hwrite_i = '1' then
          wr_phase <= '1';
          wr_idx   <= to_integer(unsigned(ahb4_haddr_i(9 downto 2)));
        else
          ahb4_hrdata_o <= mem(to_integer(unsigned(ahb4_haddr_i(9 downto 2))));
        end if;
      end if;
    end if;

  end process p_memory;

end architecture rtl;
