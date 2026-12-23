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

-- Declare the JTAG debug transaction helpers for the testbench.
package peripheral_osvvm_model_pkg is

  -- Indices of the four traffic categories tracked by the coverage model.
  constant COV_BIN_BURST_WRITE  : natural := 0;
  constant COV_BIN_BURST_READ   : natural := 1;
  constant COV_BIN_SINGLE_WRITE : natural := 2;
  constant COV_BIN_SINGLE_READ  : natural := 3;

  -- Four 32-bit words for single transfers and bursts.

  type word4_t is array (0 to 3) of std_logic_vector(31 downto 0);

  -- Four OSVVM counters indexed by transaction category.

  subtype bus_cov_bins_t is CovBinType(0 to 3);

  -- Compute the reflected CRC over the low bits of a word.

  function adbg_crc32 (
    -- Initial CRC, input word and number of low bits to process.
    crc_in : std_logic_vector(31 downto 0);
    data_in : std_logic_vector(31 downto 0);
    nbits : integer
  ) return std_logic_vector;

  -- Clock one bit through the test access port.

  procedure jtag_tick (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- TMS and TDI values driven before the rising edge.
    constant TMS_V : in  std_logic;
    constant TDI_V : in  std_logic;
    -- TDO sample returned to the caller.
    variable tdo_v : out std_logic
  );

  -- Reset the TAP, load DEBUG and select a debug module.

  procedure jtag_init_debug (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Two-bit module selector sent during the data scan.
    constant MOD_ID : in  std_logic_vector(1 downto 0)
  );

  -- Serialize the debug opcode, byte address and word count.

  procedure adbg_send_cmd (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Command fields in descending order of bit significance.
    constant OP   : in  std_logic_vector(3 downto 0);
    constant ADDR : in  std_logic_vector(31 downto 0);
    constant CNT  : in  std_logic_vector(15 downto 0)
  );

  -- Send a burst of 32-bit words and sample the target CRC status.

  procedure adbg_burst_write32 (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Starting byte address, source buffer and number of words to send.
    constant ADDR   : in  std_logic_vector(31 downto 0);
    constant WORDS  : in  word4_t;
    constant NWORDS : in  integer;
    -- High when the target accepts the write checksum.
    variable crc_ok : out std_logic
  );

  -- Receive a burst of 32-bit words and verify its trailing CRC.

  procedure adbg_burst_read32 (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Starting byte address for the read request.
    constant ADDR : in  std_logic_vector(31 downto 0);
    -- Read buffer filled in transfer order.
    variable words : out word4_t;
    -- Number of 32-bit words to receive.
    constant NWORDS : in  integer;
    -- High when the calculated and received checksums match.
    variable crc_ok : out std_logic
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

-- Implement the JTAG debug transaction helpers for the testbench.

package body peripheral_osvvm_model_pkg is

  -- Feed the least significant bit first and apply the reflected polynomial on feedback.

  function adbg_crc32 (
    -- Initial CRC, input word and number of low bits to process.
    crc_in : std_logic_vector(31 downto 0);
    data_in : std_logic_vector(31 downto 0);
    nbits : integer
  ) return std_logic_vector is

    -- CRC accumulator and feedback bit for the current input bit.
    variable crc_state  : std_logic_vector(31 downto 0) := crc_in;
    variable fb : std_logic;

  begin

    for i in 0 to nbits - 1 loop

      fb        := data_in(i) xor crc_state(0);
      crc_state := '0' & crc_state(31 downto 1);

      if fb = '1' then
        crc_state := crc_state xor X"EDB88320";
      end if;

    end loop;

    return crc_state;

  end function adbg_crc32;

  -- Set up TMS and TDI for 50 ns and sample TDO 1 ns after the rising edge.

  procedure jtag_tick (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- TMS and TDI values driven before the rising edge.
    constant TMS_V : in  std_logic;
    constant TDI_V : in  std_logic;
    -- TDO sample returned to the caller.
    variable tdo_v : out std_logic
  ) is
  begin

    tms_s <= TMS_V;
    tdi_s <= TDI_V;
    wait for 50 ns;
    tck_s <= '1';
    wait for 1 ns;
    tdo_v := tdo_s;
    wait for 49 ns;
    tck_s <= '0';

  end procedure jtag_tick;

  -- Hold TMS high to reach Test-Logic-Reset before shifting the instruction and module ID.

  procedure jtag_init_debug (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Two-bit module selector sent during the data scan.
    constant MOD_ID : in std_logic_vector(1 downto 0)
  ) is

    -- Discarded TDO sample, debug instruction and module selection bits.
    variable unused_tdo : std_logic;
    variable ir : std_logic_vector(3 downto 0)  := "1000";
    variable sel : std_logic_vector(2 downto 0) := '1' & MOD_ID;

  begin

    for k in 0 to 5 loop

      jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);

    end loop;

    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    -- IR scan DEBUG
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);

    for k in 0 to 3 loop

      if k = 3 then
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', ir(k), unused_tdo);
      else
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', ir(k), unused_tdo);
      end if;

    end loop;

    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    -- DR scan module select
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);

    for k in 0 to 2 loop

      if k = 2 then
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', sel(k), unused_tdo);
      else
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', sel(k), unused_tdo);
      end if;

    end loop;

    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);

  end procedure jtag_init_debug;

  -- Shift the 53-bit command from bit zero, exiting Shift-DR on the final bit.

  procedure adbg_send_cmd (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Command fields in descending order of bit significance.
    constant OP   : in  std_logic_vector(3 downto 0);
    constant ADDR : in  std_logic_vector(31 downto 0);
    constant CNT  : in  std_logic_vector(15 downto 0)
  ) is

    -- Command scan register and unused return bit.
    variable cmd : std_logic_vector(52 downto 0) := '0' & OP & ADDR & CNT;
    variable unused_tdo   : std_logic;

  begin

    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);

    for k in 0 to 52 loop

      if k = 52 then
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', cmd(k), unused_tdo);
      else
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', cmd(k), unused_tdo);
      end if;

    end loop;

    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);

  end procedure adbg_send_cmd;

  -- Follow the start bit and payload with the running CRC, then clock out the status bit.

  procedure adbg_burst_write32 (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Starting byte address, source buffer and number of words to send.
    constant ADDR   : in  std_logic_vector(31 downto 0);
    constant WORDS  : in  word4_t;
    constant NWORDS : in  integer;
    -- High when the target accepts the write checksum.
    variable crc_ok : out std_logic
  ) is

    -- Running checksum initialized to all ones and discarded scan output.
    variable crc : std_logic_vector(31 downto 0) := X"FFFFFFFF";
    variable unused_tdo   : std_logic;

  begin

    adbg_send_cmd(tms_s, tdi_s, tck_s, tdo_s, X"3", ADDR, std_logic_vector(to_unsigned(NWORDS, 16)));
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '1', unused_tdo); -- start bit

    for w in 0 to NWORDS - 1 loop

      crc := adbg_crc32(crc, WORDS(w), 32);

      for b in 0 to 31 loop

        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', WORDS(w)(b), unused_tdo);

      end loop;

    end loop;

    for b in 0 to 31 loop

      jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', crc(b), unused_tdo);

    end loop;

    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', crc_ok);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);

  end procedure adbg_burst_write32;

  -- Poll for the ready bit before collecting each word and checking the returned CRC.

  procedure adbg_burst_read32 (
    -- JTAG control and data pins for the scan sequence.
    signal tms_s : out std_logic;
    signal tdi_s : out std_logic;
    signal tck_s : out std_logic;
    signal tdo_s : in  std_logic;
    -- Starting byte address for the read request.
    constant ADDR : in  std_logic_vector(31 downto 0);
    -- Read buffer filled in transfer order.
    variable words : out word4_t;
    -- Number of 32-bit words to receive.
    constant NWORDS : in  integer;
    -- High when the calculated and received checksums match.
    variable crc_ok : out std_logic
  ) is

    -- Calculated and received checksums, word assembly and ready polling state.
    variable crc_calc    : std_logic_vector(31 downto 0) := X"FFFFFFFF";
    variable crc_read    : std_logic_vector(31 downto 0) := (others => '0');
    variable read_word   : std_logic_vector(31 downto 0);
    variable unused_tdo  : std_logic;
    variable sampled_bit : std_logic;
    variable wait_cycles : integer                       := 0;

  begin

    words       := (others => (others => '0'));
    adbg_send_cmd(tms_s, tdi_s, tck_s, tdo_s, X"7", ADDR, std_logic_vector(to_unsigned(NWORDS, 16)));
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);
    sampled_bit := '0';

    while sampled_bit /= '1' and wait_cycles < 128 loop

      jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', sampled_bit);
      wait_cycles := wait_cycles + 1;

    end loop;

    -- The target must signal readiness within 128 shifts.
    a_read_ready : assert sampled_bit = '1'
      report "Timeout waiting for read status bit" severity failure;

    for w in 0 to NWORDS - 1 loop

      read_word := (others => '0');

      for b in 0 to 31 loop

        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', sampled_bit);
        read_word(b) := sampled_bit;

      end loop;

      words(w) := read_word;
      crc_calc := adbg_crc32(crc_calc, read_word, 32);

    end loop;

    for b in 0 to 31 loop

      if b = 31 then
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', sampled_bit);
      else
        jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', sampled_bit);
      end if;

      crc_read(b) := sampled_bit;

    end loop;

    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '1', '0', unused_tdo);
    jtag_tick(tms_s, tdi_s, tck_s, tdo_s, '0', '0', unused_tdo);

    if crc_read = crc_calc then
      crc_ok := '1';
    else
      crc_ok := '0';
    end if;

  end procedure adbg_burst_read32;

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

-- Bridge the JTAG pads and the internal scan chains.

entity tap_top is
  port (
    -- Mode, clock, active-high reset and serial pad signals.
    tms_pad_i   : in    std_logic;
    tck_pad_i   : in    std_logic;
    trst_pad_i  : in    std_logic;
    tdi_pad_i   : in    std_logic;
    tdo_pad_o   : out   std_logic;
    tdo_padoe_o : out   std_logic;
    -- Data scan phase flags and instruction decodes.
    shift_dr_o              : out   std_logic;
    pause_dr_o              : out   std_logic;
    update_dr_o             : out   std_logic;
    capture_dr_o            : out   std_logic;
    tlr_o                   : out   std_logic;
    extest_select_o         : out   std_logic;
    sample_preload_select_o : out   std_logic;
    mbist_select_o          : out   std_logic;
    debug_select_o          : out   std_logic;
    -- Serial connections to the internal scan chains.
    tdo_o          : out   std_logic;
    debug_tdi_i    : in    std_logic;
    bs_chain_tdi_i : in    std_logic;
    mbist_tdi_i    : in    std_logic
  );
end entity tap_top;

-- Model instruction and bypass shifting with separate rising and falling edge behavior.

architecture rtl of tap_top is

  -- JTAG TAP states for the data and instruction scan paths.

  type tap_state_t is (
    STATE_TLR, STATE_RTI,
    STATE_SEL_DR, STATE_CAP_DR, STATE_SH_DR, STATE_EX1_DR, STATE_PAUSE_DR, STATE_EX2_DR, STATE_UPD_DR,
    STATE_SEL_IR, STATE_CAP_IR, STATE_SH_IR, STATE_EX1_IR, STATE_PAUSE_IR, STATE_EX2_IR, STATE_UPD_IR
  );

  -- Current scan state, instruction registers and serial data path.
  signal state      : tap_state_t                  := STATE_TLR;
  signal ir_shift   : std_logic_vector(3 downto 0) := "0010";
  signal ir_latched : std_logic_vector(3 downto 0) := "0010";
  signal bypass_reg : std_logic                    := '0';
  signal tdo_mux    : std_logic                    := '0';

begin

  tdo_o                   <= tdi_pad_i;
  tlr_o                   <= '1' when state = STATE_TLR else '0';
  capture_dr_o            <= '1' when state = STATE_CAP_DR else '0';
  shift_dr_o              <= '1' when state = STATE_SH_DR else '0';
  pause_dr_o              <= '1' when state = STATE_PAUSE_DR else '0';
  update_dr_o             <= '1' when state = STATE_UPD_DR else '0';
  extest_select_o         <= '1' when ir_latched = "0000" else '0';
  sample_preload_select_o <= '1' when ir_latched = "0001" else '0';
  debug_select_o          <= '1' when ir_latched = "1000" else '0';
  mbist_select_o          <= '1' when ir_latched = "1001" else '0';

  -- Advance the TAP on rising TCK edges and reset asynchronously when TRST is high.
  p_fsm : process (tck_pad_i, trst_pad_i)
  begin

    if trst_pad_i = '1' then
      state      <= STATE_TLR;
      ir_shift   <= "0010";
      bypass_reg <= '0';
    elsif rising_edge(tck_pad_i) then

      case state is

        when STATE_TLR =>

          if tms_pad_i = '0' then
            state <= STATE_RTI;
          end if;

        when STATE_RTI =>

          if tms_pad_i = '1' then
            state <= STATE_SEL_DR;
          end if;

        when STATE_SEL_DR =>

          if tms_pad_i = '1' then
            state <= STATE_SEL_IR;
          else
            state <= STATE_CAP_DR;
          end if;

        when STATE_CAP_DR =>

          if tms_pad_i = '1' then
            state <= STATE_EX1_DR;
          else
            state <= STATE_SH_DR;
          end if;

        when STATE_SH_DR =>

          if tms_pad_i = '1' then
            state <= STATE_EX1_DR;
          end if;

        when STATE_EX1_DR =>

          if tms_pad_i = '1' then
            state <= STATE_UPD_DR;
          else
            state <= STATE_PAUSE_DR;
          end if;

        when STATE_PAUSE_DR =>

          if tms_pad_i = '1' then
            state <= STATE_EX2_DR;
          end if;

        when STATE_EX2_DR =>

          if tms_pad_i = '1' then
            state <= STATE_UPD_DR;
          else
            state <= STATE_SH_DR;
          end if;

        when STATE_UPD_DR =>

          if tms_pad_i = '1' then
            state <= STATE_SEL_DR;
          else
            state <= STATE_RTI;
          end if;

        when STATE_SEL_IR =>

          if tms_pad_i = '1' then
            state <= STATE_TLR;
          else
            state <= STATE_CAP_IR;
          end if;

        when STATE_CAP_IR =>

          if tms_pad_i = '1' then
            state <= STATE_EX1_IR;
          else
            state <= STATE_SH_IR;
          end if;

        when STATE_SH_IR =>

          if tms_pad_i = '1' then
            state <= STATE_EX1_IR;
          end if;

        when STATE_EX1_IR =>

          if tms_pad_i = '1' then
            state <= STATE_UPD_IR;
          else
            state <= STATE_PAUSE_IR;
          end if;

        when STATE_PAUSE_IR =>

          if tms_pad_i = '1' then
            state <= STATE_EX2_IR;
          end if;

        when STATE_EX2_IR =>

          if tms_pad_i = '1' then
            state <= STATE_UPD_IR;
          else
            state <= STATE_SH_IR;
          end if;

        when STATE_UPD_IR =>

          if tms_pad_i = '1' then
            state <= STATE_SEL_DR;
          else
            state <= STATE_RTI;
          end if;

      end case;

      if state = STATE_CAP_IR then
        ir_shift <= "0001";
      elsif state = STATE_SH_IR then
        ir_shift <= tdi_pad_i & ir_shift(3 downto 1);
      end if;

      if state = STATE_CAP_DR then
        bypass_reg <= '0';
      elsif state = STATE_SH_DR then
        bypass_reg <= tdi_pad_i;
      end if;
    end if;

  end process p_fsm;

  tdo_mux <= ir_shift(0) when state = STATE_SH_IR else
             debug_tdi_i when ir_latched = "1000" else
             bypass_reg;

  -- Latch the instruction and drive TDO on falling TCK edges, enabling output only during shifts.
  p_neg : process (tck_pad_i, trst_pad_i)
  begin

    if trst_pad_i = '1' then
      ir_latched  <= "0010";
      tdo_pad_o   <= '0';
      tdo_padoe_o <= '0';
    elsif falling_edge(tck_pad_i) then
      if state = STATE_TLR then
        ir_latched <= "0010";
      elsif state = STATE_UPD_IR then
        ir_latched <= ir_shift;
      end if;
      tdo_pad_o <= tdo_mux;
      if (state = STATE_SH_IR) or (state = STATE_SH_DR) then
        tdo_padoe_o <= '1';
      else
        tdo_padoe_o <= '0';
      end if;
    end if;

  end process p_neg;

end architecture rtl;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Serve AXI4 transactions in the debug memory test.

entity peripheral_dbg_ram_b3_axi4 is
  port (
    -- Bus clock, active-low asynchronous reset and memory transfer signals.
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
    axi4_rready_i  : in    std_logic
  );
end entity peripheral_dbg_ram_b3_axi4;

-- Model a zero-initialized, 32-bit memory on the AXI4 bus.

architecture rtl of peripheral_dbg_ram_b3_axi4 is

  -- Address bits 9 through 2 select one of 256 words.

  type mem_t is array (0 to 255) of std_logic_vector(31 downto 0);

  -- RAM contents initialized to zero.
  signal mem : mem_t := (others => (others => '0'));

  -- Outstanding response flags and separately buffered write address and data.
  signal bvalid_r : std_logic                     := '0';
  signal rvalid_r : std_logic                     := '0';
  signal aw_seen  : std_logic                     := '0';
  signal w_seen   : std_logic                     := '0';
  signal w_idx    : integer range 0 to 255        := 0;
  signal w_id     : std_logic_vector(3 downto 0)  := "0000";
  signal w_dat    : std_logic_vector(31 downto 0) := (others => '0');
  signal w_strb   : std_logic_vector(3 downto 0)  := "0000";

begin

  axi4_awready_o <= '1';
  axi4_wready_o  <= '1';
  axi4_arready_o <= '1';
  axi4_bvalid_o  <= bvalid_r;
  axi4_rvalid_o  <= rvalid_r;

  -- Capture address and data independently, then commit the selected byte lanes.
  p_memory : process (axi4_aclk_i, axi4_aresetn_i)

    -- Selected RAM word and write channel payload.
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
        if aw_seen = '1' then
          idx := w_idx;
          idv := w_id;
        else
          idx := to_integer(unsigned(axi4_awaddr_i(9 downto 2)));
          idv := axi4_awid_i;
        end if;
        if w_seen = '1' then
          dat  := w_dat;
          strb := w_strb;
        else
          dat  := axi4_wdata_i;
          strb := axi4_wstrb_i;
        end if;
        if strb(0) = '1' then
          mem(idx)( 7 downto  0) <= dat( 7 downto  0);
        end if;
        if strb(1) = '1' then
          mem(idx)(15 downto  8) <= dat(15 downto  8);
        end if;
        if strb(2) = '1' then
          mem(idx)(23 downto 16) <= dat(23 downto 16);
        end if;
        if strb(3) = '1' then
          mem(idx)(31 downto 24) <= dat(31 downto 24);
        end if;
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

  end process p_memory;

end architecture rtl;
