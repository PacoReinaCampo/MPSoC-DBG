-- Memory-mapped on-chip debugger reference model for Wishbone.
-- The debug target port uses the bus clock and shares its reset.

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Implement the WB debug register interface.

entity peripheral_dbg_wb is
  generic (
    -- Select byte or word addressing for Wishbone transactions.
    WB_WORD_ADDRESSING : integer               := 0;
    BASE_ADDR          : unsigned(31 downto 0) := x"00000000"
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk_i : in    std_logic;
    rst_i : in    std_logic;

    -- Level interrupt from enabled completion, error, or breakpoint flags.
    irq : out   std_logic;

    -- Wishbone bus interface.
    adr_i : in    std_logic_vector(31 downto 0);
    dat_i : in    std_logic_vector(31 downto 0);
    sel_i : in    std_logic_vector(3 downto 0);
    we_i  : in    std_logic;
    cyc_i : in    std_logic;
    stb_i : in    std_logic;
    dat_o : out   std_logic_vector(31 downto 0);
    ack_o : out   std_logic;
    err_o : out   std_logic;

    -- Synchronous core state and instruction-address observation.
    core_halted   : in    std_logic;
    core_pc_valid : in    std_logic;
    core_pc       : in    std_logic_vector(31 downto 0);

    -- Hold responses valid until ready. Respond after the requested operation
    -- finishes and update core_halted before or with a successful response.
    -- Reset the peer with the bus interface to discard an outstanding command.
    dbg_req_valid : out   std_logic;
    dbg_req_ready : in    std_logic;
    dbg_req_op    : out   std_logic_vector(2 downto 0);
    dbg_req_addr  : out   std_logic_vector(31 downto 0);
    dbg_req_wdata : out   std_logic_vector(31 downto 0);
    dbg_rsp_valid : in    std_logic;
    dbg_rsp_ready : out   std_logic;
    dbg_rsp_rdata : in    std_logic_vector(31 downto 0);
    dbg_rsp_error : in    std_logic
  );
end entity;

-- Implement the WB datapath and control.

architecture rtl of peripheral_dbg_wb is

  -- Memory window length in bytes.
  constant WINDOW_SIZE : positive := 36;

  -- Byte offsets from BASE_ADDR. COMMAND reads as zero and accepts an opcode in byte 0.
  -- STATUS bits 0 and 1 report busy and halted; bits 2 through 4 are sticky and W1C.
  constant REG_COMMAND    : integer := 0;
  constant REG_STATUS     : integer := 4;  -- Busy, halted, done, error, breakpoint hit.
  constant REG_ADDR       : integer := 8;  -- Target-defined debug register address.
  constant REG_WDATA      : integer := 12;
  constant REG_RDATA      : integer := 16; -- Last successful read result.
  constant REG_IRQ_ENABLE : integer := 20; -- Bits 0 through 2 enable done, error, breakpoint.
  constant REG_BREAK_ADDR : integer := 24;
  constant REG_BREAK_CTRL : integer := 28; -- Bit 0 enables the instruction-address comparator.
  constant REG_PC         : integer := 32; -- Last valid instruction address observed.

  subtype word_t is unsigned(31 downto 0);

  -- Data representation for opcode.

  subtype opcode_t is unsigned(2 downto 0);

  -- Opcode values also appear on dbg_req_op. Zero is a no-op in COMMAND.
  constant OPCODE_HALT   : opcode_t := "001";
  constant OPCODE_RESUME : opcode_t := "010";
  constant OPCODE_STEP   : opcode_t := "011";
  constant OPCODE_READ   : opcode_t := "100";
  constant OPCODE_WRITE  : opcode_t := "101";

  -- Bus responses for successful, failed and unmapped accesses.
  constant RESP_OKAY   : integer := 0;
  constant RESP_SLVERR : integer := 2;
  constant RESP_DECERR : integer := 3;

  -- Data representation for phase.

  type phase_t is (STATE_IDLE, STATE_REQUEST, STATE_RESPONSE);

  -- Data representation for state.

  type state_t is record
    -- Record fields for address stage and associated status.
    address_stage : word_t;
    data_stage    : word_t;
    read_data     : word_t;
    break_addr    : word_t;
    last_pc       : word_t;
    irq_enable    : unsigned(2 downto 0);
    break_enabled : boolean;
    break_seen    : boolean;
    break_pending : boolean;
    break_hit     : boolean;
    done          : boolean;
    failed        : boolean;
    phase         : phase_t;
    opcode        : opcode_t;
    request_addr  : word_t;
    request_data  : word_t;
  end record;

  -- Data representation for result.

  type result_t is record
    -- Record fields for data and associated status.
    data : word_t;
    err  : integer;
  end record;

  -- Convert the input to the bus word representation.

  function word (
    -- Integer input to the calculation.
    n : integer
  ) return word_t is
  begin

    return to_unsigned(n, 32);

  end function;

  -- Shift a word left by the requested count.

  function shl (
    -- Value to shift or decode.
    v : word_t;
    n : integer
  ) return word_t is
  begin

    return shift_left(v, n);

  end function;

  -- Raise two to the specified exponent.

  function pow2 (
    -- Integer input to the calculation.
    n : integer
  ) return integer is
  begin

    return to_integer(shift_left(to_unsigned(1, 32), n));

  end function;

  -- Extract a contiguous bit field.

  function field (
    -- Value to shift or decode.
    v : word_t;
    lo : integer;
    width : integer
  ) return integer is
  begin

    return to_integer(shift_right(v, lo) and to_unsigned(pow2(width) - 1, 32));

  end function;

  -- Extract one bit as an integer.

  function bitval (
    -- Integer input to the calculation.
    n : integer;
    k : integer
  ) return integer is
  begin

    return to_integer(shift_right(to_unsigned(n, 32), k) and to_unsigned(1, 32));

  end function;

  -- Test the selected bit.

  function has (
    -- Integer input to the calculation.
    n : integer;
    k : integer
  ) return boolean is
  begin

    return bitval(n, k) = 1;

  end function;

  -- Expand lane enables into a word mask.

  function byte_mask (
    -- Mask of enabled byte lanes.
    m : integer
  ) return word_t is

    -- Working values for v.
    variable v : word_t;

  begin

    v := word(0);

    for k in 0 to 4 - 1 loop

      if has(m, k) then
        v := (v or shl(word(255), (8 * k)));
      end if;

    end loop;

    return v;

  end function;

  -- Apply a bitwise AND to two integer operands.

  function iand (
    -- Operands to compare or combine.
    a : integer;
    b : integer
  ) return integer is
  begin

    return to_integer(to_unsigned(a, 32) and to_unsigned(b, 32));

  end function;

  -- Decode the active byte lanes.

  function lanes (
    -- Byte address and associated transfer fields.
    addr : word_t;
    size : integer
  ) return integer is

    -- First active lane and transfer length in bytes.
    variable lo : integer;
    variable n  : integer;

  begin

    if ((size < 0) or (size > 2)) then
      return 0;
    end if;

    lo := field(addr, 0, 2);
    n  := pow2(size);

    if (iand(lo, (n - 1)) /= 0) then
      return 0;
    end if;

    return ((pow2(n) - 1) * pow2(lo));

  end function;

  -- Compute the bit in result.

  function bit_in (
    -- Value to shift or decode.
    v : std_logic
  ) return integer is
  begin

    if v = '1' then
      return 1;
    end if;

    return 0;

  end function;

  -- Compute the bit out result.

  function bit_out (
    -- Value to shift or decode.
    v : integer
  ) return std_logic is
  begin

    if v /= 0 then
      return '1';
    end if;

    return '0';

  end function;

  -- Decode byte addresses inside the entire register window.

  function decode (
    -- Byte address and associated transfer fields.
    addr : word_t
  ) return integer is

    -- Byte offset from the configured base address.
    variable delta : word_t;

  begin

    delta := addr - BASE_ADDR;

    if delta >= word(WINDOW_SIZE) then
      return -1;
    end if;

    return (to_integer(delta) / 4) * 4;

  end function;

  -- Compute the IRQ active result.

  function irq_active (
    -- Controller state for the requested operation.
    s : state_t
  ) return boolean is
  begin

    return (s.done and s.irq_enable(0) = '1') or
           (s.failed and s.irq_enable(1) = '1') or
           (s.break_hit and s.irq_enable(2) = '1');

  end function;

  -- Read the addressed debug register without staging a write.

  function peek_reg (
    -- Controller state for the requested operation.
    s : state_t;
    halted : std_logic;
    offset : integer
  ) return word_t is
  begin

    case offset is

      when REG_STATUS =>

        return word(boolean'pos(s.phase /= STATE_IDLE) + 2 * bit_in(halted) +
          4 * boolean'pos(s.done) + 8 * boolean'pos(s.failed) + 16 * boolean'pos(s.break_hit));

      when REG_ADDR => return s.address_stage;

      when REG_WDATA => return s.data_stage;

      when REG_RDATA => return s.read_data;

      when REG_IRQ_ENABLE => return resize(s.irq_enable, word_t'length);

      when REG_BREAK_ADDR => return s.break_addr;

      when REG_BREAK_CTRL => return word(boolean'pos(s.break_enabled));

      when REG_PC => return s.last_pc;

      when others => return word(0);

    end case;

  end function;

  -- Capture the request payload so later writes to the staging registers cannot change it.

  procedure start_command (
    -- Temporary controller state for this operation.
    variable s : inout state_t;
    -- Operation to issue to the processor.
    opcode : in opcode_t
  ) is
  begin

    s.phase        := STATE_REQUEST;
    s.opcode       := opcode;
    s.done         := false;
    s.failed       := false;
    s.request_addr := word(0);
    s.request_data := word(0);

    if opcode = OPCODE_READ or opcode = OPCODE_WRITE then
      s.request_addr := s.address_stage;
    end if;

    if opcode = OPCODE_WRITE then
      s.request_data := s.data_stage;
    end if;

  end procedure;

  -- Merge the selected byte lanes. Commands that cannot execute return an access error.

  procedure access_reg (
    -- Temporary controller state for this operation.
    variable s : inout state_t;
    -- Processor halt and program counter status.
    halted : in std_logic;
    addr   : in word_t;
    wr     : in integer;
    data   : in word_t;
    mask   : in integer;
    -- Result of the current operation.
    variable result : out result_t
  ) is

    -- Decoded register offset, enabled bytes and command fields.
    variable offset  : integer;
    variable enabled : word_t;
    variable value   : word_t;
    variable command : unsigned(7 downto 0);

  begin

    result := (data => word(0), err => RESP_OKAY);
    offset := decode(addr);

    if offset < 0 then
      result.err := RESP_DECERR;
      return;
    end if;

    enabled := byte_mask(mask);

    if wr = 0 then
      result.data := peek_reg(s, halted, offset) and enabled;
      return;
    end if;

    if mask = 0 then
      return;
    end if;

    value := (peek_reg(s, halted, offset) and not enabled) or (data and enabled);

    case offset is

      when REG_COMMAND =>

        command := value(7 downto 0);

        if command /= 0 then
          if s.phase /= STATE_IDLE or command > resize(OPCODE_WRITE, 8) or
             ((halted = '1') = (command = resize(OPCODE_HALT, 8))) then
            result.err := RESP_SLVERR;
          else
            start_command(s, command(2 downto 0));
          end if;
        end if;

      when REG_STATUS =>

        if mask mod 2 = 1 then
          if data(2) = '1' then s.done := false; end if;
          if data(3) = '1' then s.failed := false; end if;
          if data(4) = '1' then s.break_hit := false; end if;
        end if;

      when REG_ADDR => s.address_stage := value;

      when REG_WDATA => s.data_stage := value;

      when REG_IRQ_ENABLE => s.irq_enable := value(2 downto 0);

      when REG_BREAK_ADDR =>

        if s.break_addr /= value then
          s.break_seen    := false;
          s.break_pending := false;
        end if;

        s.break_addr := value;

      when REG_BREAK_CTRL => s.break_enabled := value(0) = '1';

      when others => result.err := RESP_SLVERR;

    end case;

  end procedure;

  -- Advance only on handshakes driven by the current state. A newly accepted
  -- host command cannot consume a request handshake until the following cycle.

  procedure tick_debugger (
    -- Temporary controller state for this operation.
    variable s : inout state_t;
    -- State registered on the previous clock edge.
    current   : in state_t;
    halted    : in std_logic;
    pc_valid  : in std_logic;
    pc        : in word_t;
    req_ready : in std_logic;
    rsp_valid : in std_logic;
    rsp_error : in std_logic;
    rsp_data  : in word_t
  ) is

    -- Detect a valid program counter match.
    variable pc_match : boolean;

  begin

    if pc_valid = '1' then
      s.last_pc := pc;
    end if;

    case current.phase is

      when STATE_REQUEST =>

        if req_ready = '1' then
          s.phase := STATE_RESPONSE;
        end if;

      when STATE_RESPONSE =>

        if rsp_valid = '1' then
          s.phase  := STATE_IDLE;
          s.failed := rsp_error = '1';
          s.done   := rsp_error = '0';
          if rsp_error = '0' and current.opcode = OPCODE_READ then
            s.read_data := rsp_data;
          end if;
        end if;

      when STATE_IDLE => null;

    end case;

    -- Latch a new match while the core runs. A match held high does not retrigger.
    -- A queued halt waits for the active command; a new host command has priority.
    pc_match := s.break_enabled and pc_valid = '1' and pc = s.break_addr;

    if halted = '0' and pc_match and not s.break_seen then
      s.break_hit     := true;
      s.break_pending := true;
    end if;

    s.break_seen := pc_match;

    if halted = '1' or not s.break_enabled then
      s.break_pending := false;
    elsif current.phase = STATE_IDLE and s.phase = STATE_IDLE and s.break_pending then
      s.break_pending := false;
      start_command(s, OPCODE_HALT);
    end if;

  end procedure;

  -- Construct the initial controller state.

  function reset_state return state_t is

    -- Temporary controller state for this operation.
    variable s : state_t;

  begin

    s.address_stage := word(0);
    s.data_stage    := word(0);
    s.read_data     := word(0);
    s.break_addr    := word(0);
    s.last_pc       := word(0);
    s.request_addr  := word(0);
    s.request_data  := word(0);
    s.break_enabled := false;
    s.break_seen    := false;
    s.break_pending := false;
    s.break_hit     := false;
    s.done          := false;
    s.failed        := false;
    s.phase         := STATE_IDLE;
    s.opcode        := "000";
    s.irq_enable    := "000";
    return s;

  end function;

  -- Registered state and the next values computed from the current transaction.
  signal q          : state_t := reset_state;
  signal next_state : state_t := reset_state;

begin

  -- Validate the complete debug register window.
  a_base_alignment : assert BASE_ADDR(1 downto 0) = "00"
    report "BASE_ADDR must be word aligned" severity failure;
  -- Check the address range constraint.
  a_address_range : assert BASE_ADDR <= unsigned'(x"FFFFFFFF") - word(WINDOW_SIZE - 1)
    report "debug register window exceeds the address space" severity failure;
  -- Check the WB word addressing range constraint.
  a_wb_word_addressing_range : assert WB_WORD_ADDRESSING = 0 or WB_WORD_ADDRESSING = 1
    report "WB_WORD_ADDRESSING must be 0 or 1" severity failure;

  -- Drive the processor handshake from registered state. The request remains
  -- stable under backpressure and there can be only one outstanding command.
  p_debug_port : process (all)
  begin

    dbg_req_valid <= '0';
    dbg_req_op    <= (others => '0');
    dbg_req_addr  <= (others => '0');
    dbg_req_wdata <= (others => '0');
    dbg_rsp_ready <= '0';

    if rst_i = '0' then
      if q.phase = STATE_REQUEST then
        dbg_req_valid <= '1';
        dbg_req_op    <= std_logic_vector(q.opcode);
        dbg_req_addr  <= std_logic_vector(q.request_addr);
        dbg_req_wdata <= std_logic_vector(q.request_data);
      elsif q.phase = STATE_RESPONSE then
        dbg_rsp_ready <= '1';
      end if;
    end if;

  end process p_debug_port;

  -- Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  p_next_logic : process (all)

    -- Temporary controller state for this operation.
    variable s       : state_t;
    variable res     : result_t;
    variable addr    : word_t;
    variable valid   : boolean;
    variable p_rst_i : integer;
    variable p_irq   : integer;
    variable p_adr_i : word_t;
    variable p_dat_i : word_t;
    variable p_sel_i : integer;
    variable p_we_i  : integer;
    variable p_cyc_i : integer;
    variable p_stb_i : integer;
    variable p_dat_o : word_t;
    variable p_ack_o : integer;
    variable p_err_o : integer;

  begin

    p_rst_i  := bit_in(rst_i);
    p_irq    := 0;
    p_adr_i  := unsigned(adr_i);
    p_dat_i  := unsigned(dat_i);
    p_sel_i  := to_integer(unsigned(sel_i));
    p_we_i   := bit_in(we_i);
    p_cyc_i  := bit_in(cyc_i);
    p_stb_i  := bit_in(stb_i);
    p_dat_o  := word(0);
    p_ack_o  := 0;
    p_err_o  := 0;
    s        := q;
    res.data := word(0);
    res.err  := RESP_OKAY;

    if (p_rst_i = 1) then
      s := reset_state;
    else
      p_irq := boolean'pos(irq_active(s));

      -- Classic Wishbone: ACK or ERR terminates the selected transfer at the edge.
      if ((p_cyc_i = 1) and (p_stb_i = 1)) then
        addr     := p_adr_i;
        res.err  := RESP_SLVERR;
        res.data := word(0);
        valid    := true;
        -- Convert a word address to bytes and reject overflow.
        if (WB_WORD_ADDRESSING = 1) then
          if (field(addr, 30, 2) /= 0) then
            valid := false;
          end if;
          addr := shl(addr, 2);
        end if;
        if (valid and (lanes(addr, 2) /= 0)) then
          access_reg(s, core_halted, addr, p_we_i, p_dat_i, p_sel_i, res);
        end if;
        p_dat_o := res.data;
        if (res.err = RESP_OKAY) then
          p_ack_o := 1;
        else
          p_err_o := 1;
        end if;
      end if;

      -- Advance the debug target handshake and sample the instruction address.
      tick_debugger(s, q, core_halted, core_pc_valid, unsigned(core_pc),
                    dbg_req_ready, dbg_rsp_valid, dbg_rsp_error, unsigned(dbg_rsp_rdata));
    end if;

    -- Publish the updated state and interface outputs.
    next_state <= s;
    irq        <= bit_out(p_irq);
    dat_o      <= std_logic_vector(p_dat_o);
    ack_o      <= bit_out(p_ack_o);
    err_o      <= bit_out(p_err_o);

  end process p_next_logic;

  -- Commit the next state on the clock edge and apply the interface reset.
  p_registers : process (clk_i)
  begin

    if rising_edge(clk_i) then
      if rst_i = '1' then q <= reset_state;
      else q <= next_state; end if;
    end if;

  end process p_registers;

end architecture;
