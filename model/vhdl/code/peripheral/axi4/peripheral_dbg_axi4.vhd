-- Memory-mapped on-chip debugger reference model for AXI4.
-- The debug target port uses the bus clock and shares its reset.

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Implement the AXI4 debug register interface.

entity peripheral_dbg_axi4 is
  generic (
    -- Number of bits in a transaction identifier.
    ID_WIDTH  : integer               := 4;
    BASE_ADDR : unsigned(31 downto 0) := x"00000000"
  );
  port (
    -- Clock and reset connections for the transfer logic.
    aclk    : in    std_logic;
    aresetn : in    std_logic;

    -- Level interrupt from enabled completion, error, or breakpoint flags.
    irq : out   std_logic;

    -- AXI4 write address channel (AW).
    awid     : in    std_logic_vector(ID_WIDTH - 1 downto 0);
    awaddr   : in    std_logic_vector(31 downto 0);
    awlen    : in    std_logic_vector(7 downto 0);
    awsize   : in    std_logic_vector(2 downto 0);
    awburst  : in    std_logic_vector(1 downto 0);
    awlock   : in    std_logic;
    awcache  : in    std_logic_vector(3 downto 0);
    awprot   : in    std_logic_vector(2 downto 0);
    awqos    : in    std_logic_vector(3 downto 0);
    awregion : in    std_logic_vector(3 downto 0);
    awvalid  : in    std_logic;
    awready  : out   std_logic;

    -- AXI4 write data channel (W).
    wdata  : in    std_logic_vector(31 downto 0);
    wstrb  : in    std_logic_vector(3 downto 0);
    wlast  : in    std_logic;
    wvalid : in    std_logic;
    wready : out   std_logic;

    -- AXI4 write response channel (B).
    bid    : out   std_logic_vector(ID_WIDTH - 1 downto 0);
    bresp  : out   std_logic_vector(1 downto 0);
    bvalid : out   std_logic;
    bready : in    std_logic;

    -- AXI4 read address channel (AR).
    arid     : in    std_logic_vector(ID_WIDTH - 1 downto 0);
    araddr   : in    std_logic_vector(31 downto 0);
    arlen    : in    std_logic_vector(7 downto 0);
    arsize   : in    std_logic_vector(2 downto 0);
    arburst  : in    std_logic_vector(1 downto 0);
    arlock   : in    std_logic;
    arcache  : in    std_logic_vector(3 downto 0);
    arprot   : in    std_logic_vector(2 downto 0);
    arqos    : in    std_logic_vector(3 downto 0);
    arregion : in    std_logic_vector(3 downto 0);
    arvalid  : in    std_logic;
    arready  : out   std_logic;

    -- AXI4 read data channel (R).
    rid    : out   std_logic_vector(ID_WIDTH - 1 downto 0);
    rdata  : out   std_logic_vector(31 downto 0);
    rresp  : out   std_logic_vector(1 downto 0);
    rlast  : out   std_logic;
    rvalid : out   std_logic;
    rready : in    std_logic;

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

-- Implement the AXI4 datapath and control.

architecture rtl of peripheral_dbg_axi4 is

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

  -- Bus protocol encodings.
  constant AXI_FIXED : integer := 0;
  constant AXI_INCR  : integer := 1;
  constant AXI_WRAP  : integer := 2;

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

    -- Transaction state for the bus interface.
    -- AXI4 write burst address, beat counters, ID, and accumulated response.
    aw_active  : integer;
    aw_address : word_t;
    aw_count   : integer;
    aw_left    : integer;
    aw_size    : integer;
    aw_burst   : integer;
    aw_ident   : integer;
    aw_error   : integer;
    aw_bad     : integer;

    -- Buffered AXI4 write-data beat and byte strobes.
    w_pending : integer;
    w_value   : word_t;
    w_mask    : integer;
    w_last    : integer;

    -- Buffered AXI4 write response.
    b_pending : integer;
    b_ident   : integer;
    b_error   : integer;

    -- AXI4 read burst address, beat counters, and ID.
    ar_active  : integer;
    ar_address : word_t;
    ar_count   : integer;
    ar_left    : integer;
    ar_size    : integer;
    ar_burst   : integer;
    ar_ident   : integer;
    ar_bad     : integer;

    -- Buffered AXI4 read response beat.
    r_pending : integer;
    r_value   : word_t;
    r_ident   : integer;
    r_error   : integer;
    r_last    : integer;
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

  -- Check whether the requested burst is supported.

  function burst_ok (
    -- Byte address and associated transfer fields.
    addr : word_t;
    count : integer;
    size : integer;
    burst : integer;
    lock_bit : integer
  ) return boolean is

    -- Transfer stride and burst address limits.
    variable step : integer;
    variable low  : integer;

  begin

    if ((lanes(addr, size) = 0) or (lock_bit /= 0) or (burst > 2)) then
      return false;
    end if;

    step := pow2(size);
    low  := field(addr, 0, 12);

    if (burst = AXI_FIXED) then
      return ((count <= 16) and ((low + step) <= 4096));
    end if;

    if (burst = AXI_INCR) then
      return ((low + (count * step)) <= 4096);
    end if;

    return ((count = 2) or (count = 4) or (count = 8) or (count = 16));

  end function;

  -- Compute the address for the next burst beat.

  function burst_next (
    -- Byte address and associated transfer fields.
    addr : word_t;
    count : integer;
    size : integer;
    burst : integer
  ) return word_t is

    -- Transfer stride and burst address limits.
    variable step : integer;
    variable span : integer;

  begin

    if ((burst = AXI_FIXED) or (size > 2)) then
      return addr;
    end if;

    step := pow2(size);
    span := (count * step);

    if ((burst = AXI_WRAP) and (span > 0)) then
      if (iand(field(addr, 0, 12), (span - 1)) = (span - step)) then
        return (addr - word((span - step)));
      end if;
    end if;

    return (addr + word(step));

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
    s.aw_active     := 0;
    s.aw_address    := word(0);
    s.aw_count      := 0;
    s.aw_left       := 0;
    s.aw_size       := 0;
    s.aw_burst      := 0;
    s.aw_ident      := 0;
    s.aw_error      := 0;
    s.aw_bad        := 0;
    s.w_pending     := 0;
    s.w_value       := word(0);
    s.w_mask        := 0;
    s.w_last        := 0;
    s.b_pending     := 0;
    s.b_ident       := 0;
    s.b_error       := 0;
    s.ar_active     := 0;
    s.ar_address    := word(0);
    s.ar_count      := 0;
    s.ar_left       := 0;
    s.ar_size       := 0;
    s.ar_burst      := 0;
    s.ar_ident      := 0;
    s.ar_bad        := 0;
    s.r_pending     := 0;
    s.r_value       := word(0);
    s.r_ident       := 0;
    s.r_error       := 0;
    s.r_last        := 0;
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
  -- Check the ID width range constraint.
  a_id_width_range : assert ID_WIDTH >= 1 and ID_WIDTH <= 16
    report "ID_WIDTH must be between 1 and 16" severity failure;

  -- Drive the processor handshake from registered state. The request remains
  -- stable under backpressure and there can be only one outstanding command.
  p_debug_port : process (all)
  begin

    dbg_req_valid <= '0';
    dbg_req_op    <= (others => '0');
    dbg_req_addr  <= (others => '0');
    dbg_req_wdata <= (others => '0');
    dbg_rsp_ready <= '0';

    if aresetn = '1' then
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

    -- AXI address, data and response handshakes.
    variable s          : state_t;
    variable res        : result_t;
    variable expected   : integer;
    variable mask       : integer;
    variable p_aresetn  : integer;
    variable p_irq      : integer;
    variable p_awid     : integer;
    variable p_awaddr   : word_t;
    variable p_awlen    : integer;
    variable p_awsize   : integer;
    variable p_awburst  : integer;
    variable p_awlock   : integer;
    variable p_awcache  : integer;
    variable p_awprot   : integer;
    variable p_awqos    : integer;
    variable p_awregion : integer;
    variable p_awvalid  : integer;
    variable p_awready  : integer;
    variable p_wdata    : word_t;
    variable p_wstrb    : integer;
    variable p_wlast    : integer;
    variable p_wvalid   : integer;
    variable p_wready   : integer;
    variable p_bid      : integer;
    variable p_bresp    : integer;
    variable p_bvalid   : integer;
    variable p_bready   : integer;
    variable p_arid     : integer;
    variable p_araddr   : word_t;
    variable p_arlen    : integer;
    variable p_arsize   : integer;
    variable p_arburst  : integer;
    variable p_arlock   : integer;
    variable p_arcache  : integer;
    variable p_arprot   : integer;
    variable p_arqos    : integer;
    variable p_arregion : integer;
    variable p_arvalid  : integer;
    variable p_arready  : integer;
    variable p_rid      : integer;
    variable p_rdata    : word_t;
    variable p_rresp    : integer;
    variable p_rlast    : integer;
    variable p_rvalid   : integer;
    variable p_rready   : integer;

  begin

    p_aresetn  := bit_in(aresetn);
    p_irq      := 0;
    p_awid     := to_integer(unsigned(awid));
    p_awaddr   := unsigned(awaddr);
    p_awlen    := to_integer(unsigned(awlen));
    p_awsize   := to_integer(unsigned(awsize));
    p_awburst  := to_integer(unsigned(awburst));
    p_awlock   := bit_in(awlock);
    p_awcache  := to_integer(unsigned(awcache));
    p_awprot   := to_integer(unsigned(awprot));
    p_awqos    := to_integer(unsigned(awqos));
    p_awregion := to_integer(unsigned(awregion));
    p_awvalid  := bit_in(awvalid);
    p_awready  := 0;
    p_wdata    := unsigned(wdata);
    p_wstrb    := to_integer(unsigned(wstrb));
    p_wlast    := bit_in(wlast);
    p_wvalid   := bit_in(wvalid);
    p_wready   := 0;
    p_bid      := 0;
    p_bresp    := 0;
    p_bvalid   := 0;
    p_bready   := bit_in(bready);
    p_arid     := to_integer(unsigned(arid));
    p_araddr   := unsigned(araddr);
    p_arlen    := to_integer(unsigned(arlen));
    p_arsize   := to_integer(unsigned(arsize));
    p_arburst  := to_integer(unsigned(arburst));
    p_arlock   := bit_in(arlock);
    p_arcache  := to_integer(unsigned(arcache));
    p_arprot   := to_integer(unsigned(arprot));
    p_arqos    := to_integer(unsigned(arqos));
    p_arregion := to_integer(unsigned(arregion));
    p_arvalid  := bit_in(arvalid);
    p_arready  := 0;
    p_rid      := 0;
    p_rdata    := word(0);
    p_rresp    := 0;
    p_rlast    := 0;
    p_rvalid   := 0;
    p_rready   := bit_in(rready);
    s          := q;
    res.data   := word(0);
    res.err    := RESP_OKAY;

    if (p_aresetn = 0) then
      s := reset_state;
    else
      p_irq := boolean'pos(irq_active(s));

      -- Independent address and data buffers feed a register port that gives writes priority.
      -- The model accepts cache, protection, QoS, and region attributes as sideband inputs.
      if ((s.aw_active = 0) and (s.b_pending = 0)) then
        p_awready := 1;
      end if;
      if ((s.w_pending = 0) and (s.b_pending = 0)) then
        p_wready := 1;
      end if;
      if ((s.ar_active = 0) and (s.r_pending = 0)) then
        p_arready := 1;
      end if;

      -- Hold B and R responses until their respective handshakes.
      p_bvalid := s.b_pending;
      p_bid    := s.b_ident;
      p_bresp  := s.b_error;
      p_rvalid := s.r_pending;
      p_rid    := s.r_ident;
      p_rdata  := s.r_value;
      p_rresp  := s.r_error;
      p_rlast  := s.r_last;
      if ((p_bvalid = 1) and (p_bready = 1)) then
        s.b_pending := 0;
      end if;
      if ((p_rvalid = 1) and (p_rready = 1)) then
        s.r_pending := 0;
      end if;

      -- Capture independent AW, W, and AR handshakes.
      if ((p_awready = 1) and (p_awvalid = 1)) then
        s.aw_active  := 1;
        s.aw_address := p_awaddr;
        s.aw_count   := (p_awlen + 1);
        s.aw_left    := s.aw_count;
        s.aw_size    := p_awsize;
        s.aw_burst   := p_awburst;
        s.aw_ident   := p_awid;
        s.aw_error   := RESP_OKAY;
        s.aw_bad     := 0;
        if (not burst_ok(p_awaddr, s.aw_count, p_awsize, p_awburst, p_awlock)) then
          s.aw_bad   := 1;
          s.aw_error := RESP_SLVERR;
        end if;
      end if;
      if ((p_wready = 1) and (p_wvalid = 1)) then
        s.w_pending := 1;
        s.w_value   := p_wdata;
        s.w_mask    := p_wstrb;
        s.w_last    := p_wlast;
      end if;
      if ((p_arready = 1) and (p_arvalid = 1)) then
        s.ar_active  := 1;
        s.ar_address := p_araddr;
        s.ar_count   := (p_arlen + 1);
        s.ar_left    := s.ar_count;
        s.ar_size    := p_arsize;
        s.ar_burst   := p_arburst;
        s.ar_ident   := p_arid;
        s.ar_bad     := 0;
        if (not burst_ok(p_araddr, s.ar_count, p_arsize, p_arburst, p_arlock)) then
          s.ar_bad := 1;
        end if;
      end if;

      -- Service one write beat, checking WLAST and byte strobes before register access.
      if ((s.aw_active = 1) and (s.w_pending = 1)) then
        expected := 0;
        if (s.aw_left = 1) then
          expected := 1;
        end if;
        mask := lanes(s.aw_address, s.aw_size);
        if ((s.w_last /= expected) or (iand(s.w_mask, (15 - mask)) /= 0)) then
          if (s.aw_error < RESP_SLVERR) then
            s.aw_error := RESP_SLVERR;
          end if;
        else
          if (s.aw_bad = 0) then
            access_reg(s, core_halted, s.aw_address, 1, s.w_value, s.w_mask, res);
            if (res.err > s.aw_error) then
              s.aw_error := res.err;
            end if;
          end if;
        end if;
        s.w_pending := 0;
        s.aw_left   := (s.aw_left - 1);
        if ((expected = 1) or (s.w_last = 1)) then
          s.b_pending := 1;
          s.b_ident   := s.aw_ident;
          s.b_error   := s.aw_error;
          s.aw_active := 0;
        else
          s.aw_address := burst_next(s.aw_address, s.aw_count, s.aw_size, s.aw_burst);
        end if;
      else
        -- Fill a free R response slot when the register port is available.
        if ((s.ar_active = 1) and (s.r_pending = 0)) then
          s.r_value := word(0);
          s.r_error := RESP_SLVERR;
          if (s.ar_bad = 0) then
            access_reg(s, core_halted, s.ar_address, 0, word(0), lanes(s.ar_address, s.ar_size), res);
            s.r_value := res.data;
            s.r_error := res.err;
          end if;
          s.r_ident   := s.ar_ident;
          s.r_pending := 1;
          s.r_last    := 0;
          s.ar_left   := (s.ar_left - 1);
          if (s.ar_left = 0) then
            s.r_last    := 1;
            s.ar_active := 0;
          else
            s.ar_address := burst_next(s.ar_address, s.ar_count, s.ar_size, s.ar_burst);
          end if;
        end if;
      end if;

      -- Advance the debug target handshake and sample the instruction address.
      tick_debugger(s, q, core_halted, core_pc_valid, unsigned(core_pc),
                    dbg_req_ready, dbg_rsp_valid, dbg_rsp_error, unsigned(dbg_rsp_rdata));
    end if;

    -- Publish the updated state and interface outputs.
    next_state <= s;
    irq        <= bit_out(p_irq);
    awready    <= bit_out(p_awready);
    wready     <= bit_out(p_wready);
    bid        <= std_logic_vector(to_unsigned(p_bid, ID_WIDTH));
    bresp      <= std_logic_vector(to_unsigned(p_bresp, 2));
    bvalid     <= bit_out(p_bvalid);
    arready    <= bit_out(p_arready);
    rid        <= std_logic_vector(to_unsigned(p_rid, ID_WIDTH));
    rdata      <= std_logic_vector(p_rdata);
    rresp      <= std_logic_vector(to_unsigned(p_rresp, 2));
    rlast      <= bit_out(p_rlast);
    rvalid     <= bit_out(p_rvalid);

  end process p_next_logic;

  -- Commit the next state on the clock edge and apply the interface reset.
  p_registers : process (aclk, aresetn)
  begin

    if aresetn = '0' then
      q <= reset_state;
    elsif rising_edge(aclk) then
      q <= next_state;
    end if;

  end process p_registers;

end architecture;
