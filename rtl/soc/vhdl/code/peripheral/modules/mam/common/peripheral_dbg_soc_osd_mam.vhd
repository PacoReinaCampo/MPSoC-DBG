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
--              Debug on Chip Interface                                       --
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
--   Stefan Wallentowitz <stefan.wallentowitz@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_dbg_soc_pkg.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Transfer memory requests and data between debug packets and the bus.

entity peripheral_dbg_soc_osd_mam is
  generic (
    DATA_WIDTH  : integer := 16; -- data width in bits, must be multiple of 16
    ADDR_WIDTH  : integer := 32; -- address width in bits
    MAX_PKT_LEN : integer := 12;
    REGIONS     : integer := 1;
    MEM_SIZE0   : integer := 0;
    BASE_ADDR0  : integer := 0;
    MEM_SIZE1   : integer := 0;
    BASE_ADDR1  : integer := 0;
    MEM_SIZE2   : integer := 0;
    BASE_ADDR2  : integer := 0;
    MEM_SIZE3   : integer := 0;
    BASE_ADDR3  : integer := 0;
    MEM_SIZE4   : integer := 0;
    BASE_ADDR4  : integer := 0;
    MEM_SIZE5   : integer := 0;
    BASE_ADDR5  : integer := 0;
    MEM_SIZE6   : integer := 0;
    BASE_ADDR6  : integer := 0;
    MEM_SIZE7   : integer := 0;
    BASE_ADDR7  : integer := 0;
    ENDIAN      : integer := 1
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk : in    std_logic;
    rst : in    std_logic;

    -- Debug interconnect flits and backpressure.
    debug_in  : in    dii_flit_t;
    debug_out : out   dii_flit_t;

    -- Debug interconnect flits and backpressure.
    debug_in_ready  : out   std_logic;
    debug_out_ready : in    std_logic;

    -- Module identifier used to address debug packets.
    id : in    std_logic_vector(15 downto 0);

    -- Flow control and payload for the transfer handshake.
    req_valid : out   std_logic;
    req_ready : in    std_logic;
    req_we    : out   std_logic;
    req_addr  : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    req_burst : out   std_logic;
    req_beats : out   std_logic_vector(12 downto 0);
    req_sync  : out   std_logic;

    -- Flow control and payload for the transfer handshake.
    write_valid : out   std_logic;
    write_data  : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    write_strb  : out   std_logic_vector(DATA_WIDTH / 8 - 1 downto 0);
    write_ready : in    std_logic;

    -- Completion indication for a memory write.
    write_complete : in    std_logic;

    -- Flow control and payload for the transfer handshake.
    read_valid : in    std_logic;
    read_data  : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    read_ready : out   std_logic
  );
end entity peripheral_dbg_soc_osd_mam;

-- Implement the soc OSD mam datapath and control.

architecture rtl of peripheral_dbg_soc_osd_mam is

  -- Define addr words and related encodings.
  constant ADDR_WORDS : integer := ADDR_WIDTH / 16;
  constant DATA_WORDS : integer := DATA_WIDTH / 16;
  constant SW         : integer := DATA_WIDTH / 8;
  constant CNT_WIDTH  : integer := clog2(MAX_PKT_LEN);

  -- Ensure that the word counter has at least one bit.

  function calc_wcounter_width (
    -- Transfer width in bits.
    dw : integer
  ) return integer is
  begin

    if dw = 16 then
      return 1;
    else
      return clog2(dw);
    end if;

  end function;

  -- Size the internal fields for wcounter width.
  constant WCOUNTER_WIDTH : integer := calc_wcounter_width(DATA_WIDTH);

  -- Data representation for slv64 arr8.

  type slv64_arr8_t is array (0 to 7) of std_logic_vector(63 downto 0);

  -- Data representation for state.

  type state_t is (
    STATE_INACTIVE,
    STATE_DI_SRC,
    STATE_DI_FLAGS,
    STATE_HDR,
    STATE_ADDR,
    STATE_REQUEST,
    STATE_WRITE_PACKET,
    STATE_WRITE,
    STATE_WRITE_WAIT,
    STATE_READ_PACKET,
    STATE_READ,
    STATE_READ_WAIT,
    STATE_WRITE_SINGLE,
    STATE_WRITE_SINGLE_WAIT,
    STATE_SYNC_WAIT,
    STATE_SYNC_PACKET
  );

  -- Bus words after byte-order conversion.
  signal read_data_m  : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal write_data_m : std_logic_vector(DATA_WIDTH - 1 downto 0);

  -- Debug register access request and response fields.
  signal reg_request : std_logic;
  signal reg_write   : std_logic;
  signal reg_addr    : std_logic_vector(15 downto 0);
  signal reg_size    : std_logic_vector(1 downto 0);
  signal reg_wdata   : std_logic_vector(15 downto 0);
  signal reg_ack     : std_logic;
  signal reg_err     : std_logic;
  signal reg_rdata   : std_logic_vector(15 downto 0);
  signal stall       : std_logic;

  -- Packets exchanged with the debug port.
  signal dp_out       : dii_flit_t;
  signal dp_in        : dii_flit_t;
  signal dp_out_ready : std_logic;
  signal dp_in_ready  : std_logic;

  -- Base and size of each host-visible memory region.
  signal base_addr : slv64_arr8_t;
  signal mem_size  : slv64_arr8_t;

  -- Current state and decoded transition.
  signal state            : state_t;
  signal nxt_state        : state_t;
  signal counter          : unsigned(CNT_WIDTH - 1 downto 0);
  signal nxt_counter      : unsigned(CNT_WIDTH - 1 downto 0);
  signal wcounter         : unsigned(WCOUNTER_WIDTH - 1 downto 0);
  signal nxt_wcounter     : unsigned(WCOUNTER_WIDTH - 1 downto 0);
  signal in_packet        : std_logic;
  signal nxt_in_packet    : std_logic;
  signal is_last_flit     : std_logic;
  signal nxt_is_last_flit : std_logic;

  -- Capture the remaining beats, request mode and return destination.
  signal req_beats_r        : unsigned(12 downto 0);
  signal nxt_req_beats      : unsigned(12 downto 0);
  signal req_we_r           : std_logic;
  signal nxt_req_we         : std_logic;
  signal req_burst_r        : std_logic;
  signal nxt_req_burst      : std_logic;
  signal req_sync_r         : std_logic;
  signal nxt_req_sync       : std_logic;
  signal req_addr_r         : std_logic_vector(ADDR_WIDTH - 1 downto 0);
  signal nxt_req_addr       : std_logic_vector(ADDR_WIDTH - 1 downto 0);
  signal write_strb_r       : std_logic_vector(SW - 1 downto 0);
  signal nxt_write_strb     : std_logic_vector(SW - 1 downto 0);
  signal write_data_reg     : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal nxt_write_data_reg : std_logic_vector(DATA_WIDTH - 1 downto 0);
  signal req_di_src         : std_logic_vector(15 downto 0);
  signal nxt_req_di_src     : std_logic_vector(15 downto 0);

  -- Compute the endian conv result.

  function endian_conv (
    -- Input word for byte-order conversion.
    din : std_logic_vector
  ) return std_logic_vector is

    -- Number of byte lanes in the input word.
    constant NBYTES : integer := din'length / 8;

    -- Accumulate the return value.
    variable res   : std_logic_vector(din'length - 1 downto 0);
    variable din_n : std_logic_vector(din'length - 1 downto 0);

  begin

    din_n := din;

    for i in 0 to NBYTES - 1 loop

      res(i * 8 + 7 downto i * 8) := din_n((NBYTES - i - 1) * 8 + 7 downto (NBYTES - i - 1) * 8);

    end loop;

    return res;

  end function;

begin

  -- Check the data width range constraint.
  a_data_width_range : assert (DATA_WIDTH mod 8) = 0
    report "datawidth of MAM read/write port must be times of bytes!"
    severity failure;

  read_data_m <= read_data when ENDIAN /= 0 else endian_conv(read_data);
  write_data  <= write_data_m when ENDIAN /= 0 else endian_conv(write_data_m);

  req_we     <= req_we_r;
  req_addr   <= req_addr_r;
  req_burst  <= req_burst_r;
  req_beats  <= std_logic_vector(req_beats_r);
  req_sync   <= req_sync_r;
  write_strb <= write_strb_r;

  -- Connect the regaccess interface.
  u_regaccess : entity work.peripheral_dbg_soc_osd_regaccess_layer
    generic map (
      MOD_VENDOR             => X"0001",
      MOD_TYPE               => X"0003",
      MOD_VERSION            => X"0000",
      MOD_EVENT_DEST_DEFAULT => X"0000",
      MAX_REG_SIZE           => 16,
      CAN_STALL              => 0
    )
    port map (
      clk              => clk,
      rst              => rst,
      id               => id,
      debug_in         => debug_in,
      debug_in_ready   => debug_in_ready,
      debug_out        => debug_out,
      debug_out_ready  => debug_out_ready,
      module_in        => dp_out,
      module_in_ready  => dp_out_ready,
      module_out       => dp_in,
      module_out_ready => dp_in_ready,
      reg_request      => reg_request,
      reg_write        => reg_write,
      reg_addr         => reg_addr,
      reg_size         => reg_size,
      reg_wdata        => reg_wdata,
      reg_ack          => reg_ack,
      reg_err          => reg_err,
      reg_rdata        => reg_rdata,
      stall            => stall,
      event_dest       => open
    );

  reg_ack <= '1';

  base_addr(0) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR0, 32)), 64));
  base_addr(1) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR1, 32)), 64));
  base_addr(2) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR2, 32)), 64));
  base_addr(3) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR3, 32)), 64));
  base_addr(4) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR4, 32)), 64));
  base_addr(5) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR5, 32)), 64));
  base_addr(6) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR6, 32)), 64));
  base_addr(7) <= std_logic_vector(resize(unsigned(to_signed(BASE_ADDR7, 32)), 64));

  mem_size(0) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE0, 32)), 64));
  mem_size(1) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE1, 32)), 64));
  mem_size(2) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE2, 32)), 64));
  mem_size(3) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE3, 32)), 64));
  mem_size(4) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE4, 32)), 64));
  mem_size(5) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE5, 32)), 64));
  mem_size(6) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE6, 32)), 64));
  mem_size(7) <= std_logic_vector(resize(unsigned(to_signed(MEM_SIZE7, 32)), 64));

  -- Compute reg_err, reg_rdata from the current inputs.
  p_reg_read : process (all)

    -- Working values for ridx.
    variable ridx : integer range 0 to 7;

  begin

    reg_err   <= '0';
    reg_rdata <= (others => '0');
    ridx      := to_integer(unsigned(reg_addr(6 downto 4)));

    if reg_addr(15 downto 7) = "000000100" then -- 0x200

      case reg_addr is

        when X"0200" => reg_rdata <= std_logic_vector(to_unsigned(DATA_WIDTH, 16));

        when X"0201" => reg_rdata <= std_logic_vector(to_unsigned(ADDR_WIDTH, 16));

        when X"0202" => reg_rdata <= std_logic_vector(to_unsigned(REGIONS, 16));

        when others => reg_err <= '1';

      end case;

    elsif reg_addr(15 downto 7) = "000000101" then -- 0x280-0x300
      if reg_addr(3) = '1' then
        reg_err <= '1';
      elsif ridx > REGIONS then
        reg_err <= '1';
      elsif reg_addr(2) = '0' then

        case reg_addr(1 downto 0) is

          when "00" => reg_rdata <= base_addr(ridx)(15 downto 0);

          when "01" => reg_rdata <= base_addr(ridx)(31 downto 16);

          when "10" => reg_rdata <= base_addr(ridx)(47 downto 32);

          when others => reg_rdata <= base_addr(ridx)(63 downto 48);

        end case;

      else

        case reg_addr(1 downto 0) is

          when "00" => reg_rdata <= mem_size(ridx)(15 downto 0);

          when "01" => reg_rdata <= mem_size(ridx)(31 downto 16);

          when "10" => reg_rdata <= mem_size(ridx)(47 downto 32);

          when others => reg_rdata <= mem_size(ridx)(63 downto 48);

        end case;

      end if;
    end if;

  end process p_reg_read;

  -- Update state, req_beats_r on the rising edge of clk.
  p_seq : process (clk)
  begin

    if rising_edge(clk) then
      if rst = '1' then
        state <= STATE_INACTIVE;
      else
        state <= nxt_state;
      end if;

      req_beats_r    <= nxt_req_beats;
      req_we_r       <= nxt_req_we;
      req_burst_r    <= nxt_req_burst;
      req_addr_r     <= nxt_req_addr;
      req_sync_r     <= nxt_req_sync;
      req_di_src     <= nxt_req_di_src;
      counter        <= nxt_counter;
      write_data_reg <= nxt_write_data_reg;
      wcounter       <= nxt_wcounter;
      in_packet      <= nxt_in_packet;
      is_last_flit   <= nxt_is_last_flit;
      write_strb_r   <= nxt_write_strb;
    end if;

  end process p_seq;

  -- Compute nxt_state, nxt_counter from the current inputs.
  p_comb : process (all)

    -- Working values for cnt_i through hi_bit.
    variable cnt_i  : integer;
    variable wcnt_i : integer;
    variable hi_bit : integer;

  begin

    nxt_state          <= state;
    nxt_counter        <= counter;
    nxt_req_beats      <= req_beats_r;
    nxt_write_data_reg <= write_data_reg;
    nxt_wcounter       <= wcounter;
    nxt_in_packet      <= in_packet;
    nxt_is_last_flit   <= is_last_flit;
    nxt_write_strb     <= write_strb_r;
    nxt_req_we         <= req_we_r;
    nxt_req_burst      <= req_burst_r;
    nxt_req_sync       <= req_sync_r;
    nxt_req_addr       <= req_addr_r;
    nxt_req_di_src     <= req_di_src;

    dp_in_ready  <= '0';
    dp_out.valid <= '0';
    dp_out.data  <= (others => '0');
    dp_out.last  <= '0';
    req_valid    <= '0';
    write_valid  <= '0';
    write_data_m <= write_data_reg;
    read_ready   <= '0';

    cnt_i  := to_integer(counter);
    wcnt_i := to_integer(wcounter);

    case state is

      when STATE_INACTIVE =>

        dp_in_ready <= '1';

        if dp_in.valid = '1' then
          nxt_state <= STATE_DI_SRC;
        end if;

      when STATE_DI_SRC =>

        dp_in_ready    <= '1';
        nxt_req_di_src <= dp_in.data;

        if dp_in.valid = '1' then
          nxt_state <= STATE_DI_FLAGS;
        end if;

      when STATE_DI_FLAGS =>

        dp_in_ready <= '1';

        if dp_in.valid = '1' then
          nxt_state <= STATE_HDR;
        end if;

      when STATE_HDR =>

        dp_in_ready    <= '1';
        nxt_req_we     <= dp_in.data(15);
        nxt_req_burst  <= dp_in.data(14);
        nxt_req_sync   <= dp_in.data(13);
        nxt_write_strb <= std_logic_vector(resize(unsigned(dp_in.data), SW));

        if dp_in.data(14) = '1' then
          nxt_req_beats <= resize(unsigned(dp_in.data(7 downto 0)), 13);
        else
          nxt_req_beats <= to_unsigned(1, 13);
        end if;

        if dp_in.valid = '1' then
          nxt_state   <= STATE_ADDR;
          nxt_counter <= (others => '0');
        end if;

      when STATE_ADDR =>

        dp_in_ready <= '1';

        if cnt_i < ADDR_WORDS then
          hi_bit                                  := ADDR_WIDTH - cnt_i * 16 - 1;
          nxt_req_addr(hi_bit downto hi_bit - 15) <= dp_in.data;
        end if;

        if dp_in.valid = '1' then
          nxt_counter <= counter + 1;
          if cnt_i = ADDR_WORDS - 1 then
            nxt_is_last_flit <= dp_in.last;
            nxt_state        <= STATE_REQUEST;
          end if;
        end if;

      when STATE_REQUEST =>

        req_valid <= '1';

        if req_ready = '1' then
          nxt_is_last_flit <= '0';
          if req_we_r = '1' then
            if req_burst_r = '1' then
              if is_last_flit = '1' then
                nxt_state <= STATE_WRITE_PACKET;
              else
                nxt_state <= STATE_WRITE;
              end if;
            else
              nxt_state <= STATE_WRITE_SINGLE;
            end if;
          else
            nxt_state <= STATE_READ_PACKET;
          end if;
          nxt_wcounter  <= (others => '0');
          nxt_counter   <= (others => '0');
          nxt_in_packet <= '0';
        end if;

      when STATE_WRITE_PACKET =>

        dp_in_ready <= '1';

        if dp_in.valid = '1' then
          nxt_counter <= counter + 1;
          if cnt_i = 2 then
            nxt_state <= STATE_WRITE;
          end if;
        end if;

      when STATE_WRITE =>

        if wcnt_i < DATA_WORDS then
          hi_bit                                        := (DATA_WORDS - wcnt_i) * 16 - 1;
          nxt_write_data_reg(hi_bit downto hi_bit - 15) <= dp_in.data;
          write_data_m(hi_bit downto hi_bit - 15)       <= dp_in.data;
        end if;

        dp_in_ready <= '1';

        if dp_in.valid = '1' then
          nxt_wcounter <= wcounter + 1;
          if wcnt_i = DATA_WORDS - 1 then
            write_valid <= '1';
            if write_ready = '0' then
              nxt_state     <= STATE_WRITE_WAIT;
              nxt_in_packet <= not dp_in.last;
            else
              nxt_req_beats <= req_beats_r - 1;
              if req_beats_r = 1 then
                if req_sync_r = '0' then
                  nxt_state <= STATE_INACTIVE;
                else
                  if write_complete = '0' then
                    nxt_state <= STATE_SYNC_WAIT;
                  else
                    nxt_state   <= STATE_SYNC_PACKET;
                    nxt_counter <= (others => '0');
                  end if;
                end if;
              elsif dp_in.last = '1' then
                nxt_counter <= (others => '0');
                nxt_state   <= STATE_WRITE_PACKET;
              end if;
            end if;
            nxt_wcounter <= (others => '0');
          else
            if dp_in.last = '1' then
              nxt_counter <= (others => '0');
              nxt_state   <= STATE_WRITE_PACKET;
            end if;
          end if;
        end if;

      when STATE_WRITE_WAIT =>

        write_valid <= '1';

        if write_ready = '1' then
          nxt_req_beats <= req_beats_r - 1;
          if req_beats_r = 1 then
            if req_sync_r = '0' then
              nxt_state <= STATE_INACTIVE;
            else
              if write_complete = '0' then
                nxt_state <= STATE_SYNC_WAIT;
              else
                nxt_state   <= STATE_SYNC_PACKET;
                nxt_counter <= (others => '0');
              end if;
            end if;
          else
            if in_packet = '1' then
              nxt_state <= STATE_WRITE;
            else
              nxt_counter <= (others => '0');
              nxt_state   <= STATE_WRITE_PACKET;
            end if;
          end if;
        end if;

      when STATE_WRITE_SINGLE =>

        if wcnt_i < DATA_WORDS then
          hi_bit                                        := (DATA_WORDS - wcnt_i) * 16 - 1;
          nxt_write_data_reg(hi_bit downto hi_bit - 15) <= dp_in.data;
          write_data_m(hi_bit downto hi_bit - 15)       <= dp_in.data;
        end if;

        dp_in_ready <= '1';

        if dp_in.valid = '1' then
          nxt_wcounter <= wcounter + 1;
          if wcnt_i = DATA_WORDS - 1 then
            write_valid <= '1';
            if write_ready = '0' then
              nxt_state <= STATE_WRITE_SINGLE_WAIT;
            else
              if req_sync_r = '0' then
                nxt_state <= STATE_INACTIVE;
              else
                if write_complete = '0' then
                  nxt_state <= STATE_SYNC_WAIT;
                else
                  nxt_state   <= STATE_SYNC_PACKET;
                  nxt_counter <= (others => '0');
                end if;
              end if;
            end if;
          end if;
        end if;

      when STATE_WRITE_SINGLE_WAIT =>

        write_valid <= '1';

        if write_ready = '1' then
          if req_sync_r = '0' then
            nxt_state <= STATE_INACTIVE;
          else
            if write_complete = '0' then
              nxt_state <= STATE_SYNC_WAIT;
            else
              nxt_state   <= STATE_SYNC_PACKET;
              nxt_counter <= (others => '0');
            end if;
          end if;
        end if;

      when STATE_SYNC_WAIT =>

        if write_complete = '1' then
          nxt_state <= STATE_SYNC_PACKET;
        end if;

      when STATE_SYNC_PACKET =>

        dp_out.valid <= '1';

        if cnt_i = 0 then
          dp_out.data <= req_di_src;
        elsif cnt_i = 1 then
          dp_out.data <= id;
        else
          dp_out.data(15 downto 14) <= "10";
          dp_out.data(13 downto 10) <= "0000";
          dp_out.data(9 downto 0)   <= (others => '0');
          dp_out.last               <= '1';
        end if;

        if dp_out_ready = '1' then
          nxt_counter <= counter + 1;
          if cnt_i = 2 then
            nxt_state <= STATE_INACTIVE;
          end if;
        end if;

      when STATE_READ_PACKET =>

        dp_out.valid <= '1';

        if cnt_i = 0 then
          dp_out.data <= req_di_src;
        elsif cnt_i = 1 then
          dp_out.data <= id;
        else
          dp_out.data(15 downto 14) <= "10";
          dp_out.data(13 downto 10) <= "0000";
          dp_out.data(9 downto 0)   <= (others => '0');
        end if;

        if dp_out_ready = '1' then
          nxt_counter <= counter + 1;
          if cnt_i = 2 then
            nxt_state <= STATE_READ;
          end if;
        end if;

      when STATE_READ =>

        if read_valid = '1' then
          dp_out.valid <= '1';
          if (cnt_i = MAX_PKT_LEN - 2) or ((wcnt_i = DATA_WORDS - 1) and (req_beats_r = 1)) then
            dp_out.last <= '1';
          else
            dp_out.last <= '0';
          end if;
          if wcnt_i < DATA_WORDS then
            hi_bit      := (DATA_WORDS - wcnt_i) * 16 - 1;
            dp_out.data <= read_data_m(hi_bit downto hi_bit - 15);
          end if;
          if dp_out_ready = '1' then
            nxt_wcounter <= wcounter + 1;
            if wcnt_i = DATA_WORDS - 1 then
              nxt_req_beats <= req_beats_r - 1;
              nxt_wcounter  <= (others => '0');
              read_ready    <= '1';
              if req_beats_r = 1 then
                nxt_state <= STATE_INACTIVE;
              else
                if cnt_i = MAX_PKT_LEN - 2 then
                  nxt_state   <= STATE_READ_PACKET;
                  nxt_counter <= (others => '0');
                else
                  nxt_counter <= counter + 1;
                end if;
              end if;
            else
              if cnt_i = MAX_PKT_LEN - 2 then
                nxt_state   <= STATE_READ_PACKET;
                nxt_counter <= (others => '0');
              else
                nxt_counter <= counter + 1;
              end if;
            end if;
          end if;
        end if;

      when others =>

        nxt_state <= STATE_INACTIVE;

    end case;

  end process p_comb;

end architecture rtl;
