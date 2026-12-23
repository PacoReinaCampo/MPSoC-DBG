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
--   Stefan Wallentowitz <stefan@wallentowitz.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Capture core execution events for tracing.

entity peripheral_dbg_soc_osd_ctm is
  generic (
    -- Address width and transfer field sizes in bits.
    ADDR_WIDTH  : integer := 32;
    DATA_WIDTH  : integer := 32;
    MAX_PKT_LEN : integer := 12
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk             : in    std_logic;
    rst             : in    std_logic;
    id              : in    std_logic_vector(15 downto 0);
    debug_in        : in    dii_flit_t;
    debug_in_ready  : out   std_logic;
    debug_out       : out   dii_flit_t;
    debug_out_ready : in    std_logic;
    trace_valid     : in    std_logic;
    trace_pc        : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
    trace_npc       : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
    trace_jal       : in    std_logic;
    trace_jalr      : in    std_logic;
    trace_branch    : in    std_logic;
    trace_load      : in    std_logic;
    trace_store     : in    std_logic;
    trace_trap      : in    std_logic;
    trace_xcpt      : in    std_logic;
    trace_mem       : in    std_logic;
    trace_csr       : in    std_logic;
    trace_br_taken  : in    std_logic;
    trace_prv       : in    std_logic_vector(1 downto 0);
    trace_addr      : in    std_logic_vector(ADDR_WIDTH - 1 downto 0);
    trace_rdata     : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    trace_wdata     : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    trace_time      : in    std_logic_vector(DATA_WIDTH - 1 downto 0)
  );
end entity peripheral_dbg_soc_osd_ctm;

-- Implement the soc OSD ctm datapath and control.

architecture rtl of peripheral_dbg_soc_osd_ctm is

  -- Define ew.
  constant EW : integer := 32 + 2 * ADDR_WIDTH + 2;

  component peripheral_dbg_soc_osd_regaccess_layer is
    generic (
      -- Module identity and register interface limits reported over the debug network.
      MOD_VENDOR             : std_logic_vector(15 downto 0) := X"0000";
      MOD_TYPE               : std_logic_vector(15 downto 0) := X"0000";
      MOD_VERSION            : std_logic_vector(15 downto 0) := X"0000";
      MAX_REG_SIZE           : integer                       := 16;
      CAN_STALL              : integer                       := 0;
      MOD_EVENT_DEST_DEFAULT : std_logic_vector(15 downto 0) := X"0000"
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk              : in    std_logic;
      rst              : in    std_logic;
      id               : in    std_logic_vector(15 downto 0);
      debug_in         : in    dii_flit_t;
      debug_in_ready   : out   std_logic;
      debug_out        : out   dii_flit_t;
      debug_out_ready  : in    std_logic;
      module_in        : in    dii_flit_t;
      module_in_ready  : out   std_logic;
      module_out       : out   dii_flit_t;
      module_out_ready : in    std_logic;
      reg_request      : out   std_logic;
      reg_write        : out   std_logic;
      reg_addr         : out   std_logic_vector(15 downto 0);
      reg_size         : out   std_logic_vector(1 downto 0);
      reg_wdata        : out   std_logic_vector(MAX_REG_SIZE - 1 downto 0);
      reg_ack          : in    std_logic;
      reg_err          : in    std_logic;
      reg_rdata        : in    std_logic_vector(MAX_REG_SIZE - 1 downto 0);
      stall            : out   std_logic;
      event_dest       : out   std_logic_vector(15 downto 0)
    );
  end component;

  component peripheral_dbg_soc_osd_timestamp is
    generic (
      -- Number of bits in each stored or transferred word.
      WIDTH : integer := 32
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk       : in    std_logic;
      rst       : in    std_logic;
      enable    : in    std_logic;
      timestamp : out   std_logic_vector(WIDTH - 1 downto 0)
    );
  end component;

  component peripheral_dbg_soc_osd_tracesample is
    generic (
      -- Number of bits in each stored or transferred word.
      WIDTH : integer := 32
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk           : in    std_logic;
      rst           : in    std_logic;
      sample_data   : in    std_logic_vector(WIDTH - 1 downto 0);
      sample_valid  : in    std_logic;
      fifo_data     : out   std_logic_vector(WIDTH - 1 downto 0);
      fifo_overflow : out   std_logic;
      fifo_valid    : out   std_logic;
      fifo_ready    : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_osd_fifo is
    generic (
      -- Word width in bits and number of storage locations.
      WIDTH : integer := 16;
      DEPTH : integer := 4
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk       : in    std_logic;
      rst       : in    std_logic;
      in_data   : in    std_logic_vector(WIDTH - 1 downto 0);
      in_valid  : in    std_logic;
      in_ready  : out   std_logic;
      out_data  : out   std_logic_vector(WIDTH - 1 downto 0);
      out_valid : out   std_logic;
      out_ready : in    std_logic
    );
  end component;

  component peripheral_dbg_soc_osd_event_packetization_fixedwidth is
    generic (
      -- Data width and related transfer limits.
      DATA_WIDTH  : integer := 64;
      MAX_PKT_LEN : integer := 12
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk             : in    std_logic;
      rst             : in    std_logic;
      debug_out       : out   dii_flit_t;
      debug_out_ready : in    std_logic;
      id              : in    std_logic_vector(15 downto 0);
      dest            : in    std_logic_vector(15 downto 0);
      overflow        : in    std_logic;
      event_available : in    std_logic;
      event_consumed  : out   std_logic;
      data            : in    std_logic_vector(DATA_WIDTH - 1 downto 0)
    );
  end component;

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
  signal event_dest  : std_logic_vector(15 downto 0);

  -- Packets exchanged with the debug port.
  signal dp_out       : dii_flit_t;
  signal dp_out_ready : std_logic;

  -- Flow control and payload for the transfer handshake.
  signal timestamp      : std_logic_vector(31 downto 0);
  signal sample_data    : std_logic_vector(EW - 1 downto 0);
  signal sample_valid   : std_logic;
  signal fifo_in_data   : std_logic_vector(EW - 1 downto 0);
  signal fifo_in_ov     : std_logic;
  signal fifo_in_valid  : std_logic;
  signal fifo_in_ready  : std_logic;
  signal fifo_pack_in   : std_logic_vector(EW downto 0);
  signal fifo_pack_out  : std_logic_vector(EW downto 0);
  signal fifo_out_valid : std_logic;
  signal fifo_out_ready : std_logic;

begin

  -- Connect the regaccess interface.
  u_regaccess : peripheral_dbg_soc_osd_regaccess_layer
    generic map (
      MOD_VENDOR             => X"0001",
      MOD_TYPE               => X"0005",
      MOD_VERSION            => X"0000",
      MAX_REG_SIZE           => 16,
      CAN_STALL              => 1,
      MOD_EVENT_DEST_DEFAULT => X"0000"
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
      module_out       => open,
      module_out_ready => '1',
      reg_request      => reg_request,
      reg_write        => reg_write,
      reg_addr         => reg_addr,
      reg_size         => reg_size,
      reg_wdata        => reg_wdata,
      reg_ack          => reg_ack,
      reg_err          => reg_err,
      reg_rdata        => reg_rdata,
      stall            => stall,
      event_dest       => event_dest
    );

  -- Compute reg_ack, reg_err from the current inputs.
  p_reg : process (reg_request, reg_write, reg_addr)
  begin

    reg_ack   <= '0';
    reg_err   <= '0';
    reg_rdata <= (others => '0');

    if (reg_request = '1') then

      case reg_addr is

        when X"0200" =>

          reg_ack   <= not reg_write;
          reg_err   <= reg_write;
          reg_rdata <= std_logic_vector(to_unsigned(ADDR_WIDTH, 16));

        when X"0201" =>

          reg_ack   <= not reg_write;
          reg_err   <= reg_write;
          reg_rdata <= std_logic_vector(to_unsigned(DATA_WIDTH, 16));

        when others =>

          reg_err <= '1';

      end case;

    end if;

  end process p_reg;

  -- Connect the ts interface.
  u_ts : peripheral_dbg_soc_osd_timestamp
    generic map (WIDTH => 32)
    port map (clk => clk, rst => rst, enable => '1', timestamp => timestamp);

  sample_valid <= trace_valid and (not stall);
  sample_data  <= trace_jal & trace_jalr & trace_npc & trace_pc & timestamp;

  -- Connect the sample interface.
  u_sample : peripheral_dbg_soc_osd_tracesample
    generic map (WIDTH => EW)
    port map (
      clk           => clk,
      rst           => rst,
      sample_data   => sample_data,
      sample_valid  => sample_valid,
      fifo_data     => fifo_in_data,
      fifo_overflow => fifo_in_ov,
      fifo_valid    => fifo_in_valid,
      fifo_ready    => fifo_in_ready
    );

  fifo_pack_in <= fifo_in_ov & fifo_in_data;

  -- Connect the FIFO interface.
  u_fifo : peripheral_dbg_soc_osd_fifo
    generic map (WIDTH => EW + 1, DEPTH => 8)
    port map (
      clk       => clk,
      rst       => rst,
      in_data   => fifo_pack_in,
      in_valid  => fifo_in_valid,
      in_ready  => fifo_in_ready,
      out_data  => fifo_pack_out,
      out_valid => fifo_out_valid,
      out_ready => fifo_out_ready
    );

  -- Connect the pkt interface.
  u_pkt : peripheral_dbg_soc_osd_event_packetization_fixedwidth
    generic map (DATA_WIDTH => EW, MAX_PKT_LEN => MAX_PKT_LEN)
    port map (
      clk             => clk,
      rst             => rst,
      debug_out       => dp_out,
      debug_out_ready => dp_out_ready,
      id              => id,
      dest            => event_dest,
      overflow        => fifo_pack_out(EW),
      event_available => fifo_out_valid,
      event_consumed  => fifo_out_ready,
      data            => fifo_pack_out(EW - 1 downto 0)
    );

end architecture rtl;
