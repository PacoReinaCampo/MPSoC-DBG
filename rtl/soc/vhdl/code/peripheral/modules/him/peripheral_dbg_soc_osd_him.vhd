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
  use work.peripheral_dbg_soc_pkg.all;
  use work.peripheral_dbg_soc_dii_channel_pkg.all;

-- Bridge the host stream and debug interconnect.

entity peripheral_dbg_soc_osd_him is
  generic (
    -- Maximum packet length in debug flits.
    MAX_PKT_LEN : integer := 12
  );
  port (
    -- Clock and reset connections for the transfer logic.
    clk            : in    std_logic;
    rst            : in    std_logic;
    glip_in_data   : in    std_logic_vector(15 downto 0);
    glip_in_valid  : in    std_logic;
    glip_in_ready  : out   std_logic;
    glip_out_data  : out   std_logic_vector(15 downto 0);
    glip_out_valid : out   std_logic;
    glip_out_ready : in    std_logic;
    dii_out        : out   dii_flit_t;
    dii_out_ready  : in    std_logic;
    dii_in         : in    dii_flit_t;
    dii_in_ready   : out   std_logic
  );
end entity peripheral_dbg_soc_osd_him;

-- Implement the soc OSD him datapath and control.

architecture rtl of peripheral_dbg_soc_osd_him is

  -- Define cnt w.
  constant CNT_W : integer := clog2(MAX_PKT_LEN + 1);

  component peripheral_dbg_soc_dii_buffer is
    generic (
      -- Buffer depth in flits and packet buffering mode.
      BUF_SIZE   : integer := 4;
      FULLPACKET : integer := 0
    );
    port (
      -- Clock and reset connections for the transfer logic.
      clk            : in    std_logic;
      rst            : in    std_logic;
      packet_size    : out   std_logic_vector(clog2(BUF_SIZE + 1) - 1 downto 0);
      flit_in        : in    dii_flit_t;
      flit_in_ready  : out   std_logic;
      flit_out       : out   dii_flit_t;
      flit_out_ready : in    std_logic
    );
  end component;

  -- Track an incoming packet and its flit handshake.
  signal ingress_active   : std_logic;
  signal ingress_size     : unsigned(15 downto 0);
  signal ingress_flit     : dii_flit_t;
  signal ingress_flit_rdy : std_logic;

  -- Track an outgoing packet and its size.
  signal egress_active   : std_logic;
  signal egress_flit     : dii_flit_t;
  signal egress_flit_rdy : std_logic;
  signal egress_pkt_size : std_logic_vector(CNT_W - 1 downto 0);

begin

  -- Ingress: GLIP -> DII (length-prefixed stream into full-packet DII buffer)
  p_ingress_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        ingress_active <= '0';
        ingress_size   <= (others => '0');
      else
        if (ingress_active = '0') then
          if (glip_in_valid = '1' and unsigned(glip_in_data) > 0) then
            ingress_size   <= unsigned(glip_in_data);
            ingress_active <= '1';
          end if;
        else
          if (glip_in_valid = '1' and ingress_flit_rdy = '1') then
            if (ingress_size = to_unsigned(1, 16)) then
              ingress_active <= '0';
            else
              ingress_size <= ingress_size - 1;
            end if;
          end if;
        end if;
      end if;
    end if;

  end process p_ingress_seq;

  glip_in_ready      <= '1' when (ingress_active = '0') else ingress_flit_rdy;
  ingress_flit.valid <= glip_in_valid when (ingress_active = '1') else '0';
  ingress_flit.last  <= '1' when (ingress_active = '1' and ingress_size = to_unsigned(1, 16)) else '0';
  ingress_flit.data  <= glip_in_data;

  -- Connect the ingress buf interface.
  u_ingress_buf : peripheral_dbg_soc_dii_buffer
    generic map (BUF_SIZE => MAX_PKT_LEN, FULLPACKET => 1)
    port map (
      clk            => clk,
      rst            => rst,
      packet_size    => open,
      flit_in        => ingress_flit,
      flit_in_ready  => ingress_flit_rdy,
      flit_out       => dii_out,
      flit_out_ready => dii_out_ready
    );

  -- Egress: DII -> GLIP (full-packet DII buffer -> length-prefixed GLIP stream)
  u_egress_buf : peripheral_dbg_soc_dii_buffer
    generic map (BUF_SIZE => MAX_PKT_LEN, FULLPACKET => 1)
    port map (
      clk            => clk,
      rst            => rst,
      packet_size    => egress_pkt_size,
      flit_in        => dii_in,
      flit_in_ready  => dii_in_ready,
      flit_out       => egress_flit,
      flit_out_ready => egress_flit_rdy
    );

  -- Update egress_active on the rising edge of clk.
  p_egress_seq : process (clk)
  begin

    if rising_edge(clk) then
      if (rst = '1') then
        egress_active <= '0';
      else
        if (egress_active = '0') then
          if (egress_flit.valid = '1' and glip_out_ready = '1') then
            egress_active <= '1';
          end if;
        else
          if (egress_flit.valid = '1' and egress_flit.last = '1' and glip_out_ready = '1') then
            egress_active <= '0';
          end if;
        end if;
      end if;
    end if;

  end process p_egress_seq;

  -- Compute glip_out_valid, glip_out_data from the current inputs.
  p_egress_comb : process (egress_active, egress_flit, egress_pkt_size, glip_out_ready)
  begin

    if (egress_active = '0') then
      glip_out_valid  <= egress_flit.valid;
      glip_out_data   <= std_logic_vector(resize(unsigned(egress_pkt_size), 16));
      egress_flit_rdy <= '0';
    else
      glip_out_valid  <= egress_flit.valid;
      glip_out_data   <= egress_flit.data;
      egress_flit_rdy <= glip_out_ready;
    end if;

  end process p_egress_comb;

end architecture rtl;
