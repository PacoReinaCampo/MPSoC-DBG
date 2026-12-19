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
--              MPSoC-DBG CPU                                                 --
--              Debug Interface                                               --
--              AMBA4 AXI4 Bus Interface                                      --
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
use work.peripheral_dbg_pu_riscv_pkg.all;

entity peripheral_dbg_pu_riscv_axi4_vhdl is
  port (
    -- JTAG Signals
    tck_i            : in  std_logic;
    tdi_i            : in  std_logic;
    tdo_o            : out std_logic;
    tlr_i            : in  std_logic;
    shift_dr_i       : in  std_logic;
    pause_dr_i       : in  std_logic;
    update_dr_i      : in  std_logic;
    capture_dr_i     : in  std_logic;
    debug_select_i   : in  std_logic;

    -- AXI4 Master Interface
    m_axi_aclk       : in  std_logic;
    m_axi_aresetn    : in  std_logic;
    m_axi_awid       : out std_logic_vector(3 downto 0);
    m_axi_awaddr     : out std_logic_vector(31 downto 0);
    m_axi_awlen      : out std_logic_vector(7 downto 0);
    m_axi_awsize     : out std_logic_vector(2 downto 0);
    m_axi_awburst    : out std_logic_vector(1 downto 0);
    m_axi_awlock     : out std_logic;
    m_axi_awcache    : out std_logic_vector(3 downto 0);
    m_axi_awprot     : out std_logic_vector(2 downto 0);
    m_axi_awqos      : out std_logic_vector(3 downto 0);
    m_axi_awvalid    : out std_logic;
    m_axi_awready    : in  std_logic;
    m_axi_wdata      : out std_logic_vector(31 downto 0);
    m_axi_wstrb      : out std_logic_vector(3 downto 0);
    m_axi_wlast      : out std_logic;
    m_axi_wvalid     : out std_logic;
    m_axi_wready     : in  std_logic;
    m_axi_bid        : in  std_logic_vector(3 downto 0);
    m_axi_bresp      : in  std_logic_vector(1 downto 0);
    m_axi_bvalid     : in  std_logic;
    m_axi_bready     : out std_logic;
    m_axi_arid       : out std_logic_vector(3 downto 0);
    m_axi_araddr     : out std_logic_vector(31 downto 0);
    m_axi_arlen      : out std_logic_vector(7 downto 0);
    m_axi_arsize     : out std_logic_vector(2 downto 0);
    m_axi_arburst    : out std_logic_vector(1 downto 0);
    m_axi_arlock     : out std_logic;
    m_axi_arcache    : out std_logic_vector(3 downto 0);
    m_axi_arprot     : out std_logic_vector(2 downto 0);
    m_axi_arqos      : out std_logic_vector(3 downto 0);
    m_axi_arvalid    : out std_logic;
    m_axi_arready    : in  std_logic;
    m_axi_rid        : in  std_logic_vector(3 downto 0);
    m_axi_rdata      : in  std_logic_vector(31 downto 0);
    m_axi_rresp      : in  std_logic_vector(1 downto 0);
    m_axi_rlast      : in  std_logic;
    m_axi_rvalid     : in  std_logic;
    m_axi_rready     : out std_logic;

    -- AXI4 JSP Slave Interface
    s_axi_aclk       : in  std_logic;
    s_axi_aresetn    : in  std_logic;
    s_axi_awid       : in  std_logic_vector(3 downto 0);
    s_axi_awaddr     : in  std_logic_vector(11 downto 0);
    s_axi_awvalid    : in  std_logic;
    s_axi_awready    : out std_logic;
    s_axi_wdata      : in  std_logic_vector(31 downto 0);
    s_axi_wstrb      : in  std_logic_vector(3 downto 0);
    s_axi_wlast      : in  std_logic;
    s_axi_wvalid     : in  std_logic;
    s_axi_wready     : out std_logic;
    s_axi_bid        : out std_logic_vector(3 downto 0);
    s_axi_bresp      : out std_logic_vector(1 downto 0);
    s_axi_bvalid     : out std_logic;
    s_axi_bready     : in  std_logic;
    s_axi_arid       : in  std_logic_vector(3 downto 0);
    s_axi_araddr     : in  std_logic_vector(11 downto 0);
    s_axi_arvalid    : in  std_logic;
    s_axi_arready    : out std_logic;
    s_axi_rid        : out std_logic_vector(3 downto 0);
    s_axi_rdata      : out std_logic_vector(31 downto 0);
    s_axi_rresp      : out std_logic_vector(1 downto 0);
    s_axi_rlast      : out std_logic;
    s_axi_rvalid     : out std_logic;
    s_axi_rready     : in  std_logic;

    -- Interrupt
    int_o            : out std_logic;

    -- CPU Signals
    cpu_clk_i        : in  std_logic;
    cpu_rstn_i       : in  std_logic;
    cpu_addr_o       : out std_logic_vector(255 downto 0);
    cpu_data_i       : in  std_logic_vector(255 downto 0);
    cpu_data_o       : out std_logic_vector(255 downto 0);
    cpu_bp_i         : in  std_logic_vector(7 downto 0);
    cpu_stall_o      : out std_logic_vector(7 downto 0);
    cpu_stb_o        : out std_logic_vector(7 downto 0);
    cpu_we_o         : out std_logic_vector(7 downto 0);
    cpu_ack_i        : in  std_logic_vector(7 downto 0)
  );
end entity peripheral_dbg_pu_riscv_axi4_vhdl;

architecture rtl of peripheral_dbg_pu_riscv_axi4_vhdl is

  signal cpu_addr_o_int   : xyz_std_logic_matrix(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_data_i_int   : xyz_std_logic_matrix(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_data_o_int   : xyz_std_logic_matrix(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0)(31 downto 0);
  signal cpu_bp_i_int     : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_stall_o_int  : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_stb_o_int    : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_we_o_int     : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);
  signal cpu_ack_i_int    : xyz_std_logic_vector(1 downto 0, 1 downto 0, 1 downto 0)(0 downto 0);

begin

  -- The JSP occupies the low byte of each 32-bit register.
  s_axi_rdata(31 downto 8) <= (others => '0');

  gen_x : for i in 0 to 1 generate
    gen_y : for j in 0 to 1 generate
      gen_z : for k in 0 to 1 generate
        constant n : integer := 4*i + 2*j + k;
      begin
        cpu_addr_o(32*n+31 downto 32*n)  <= cpu_addr_o_int(i, j, k)(0);
        cpu_data_i_int(i, j, k)(0)       <= cpu_data_i(32*n+31 downto 32*n);
        cpu_data_o(32*n+31 downto 32*n)  <= cpu_data_o_int(i, j, k)(0);
        cpu_bp_i_int(i, j, k)(0)         <= cpu_bp_i(n);
        cpu_stall_o(n)                   <= cpu_stall_o_int(i, j, k)(0);
        cpu_stb_o(n)                     <= cpu_stb_o_int(i, j, k)(0);
        cpu_we_o(n)                      <= cpu_we_o_int(i, j, k)(0);
        cpu_ack_i_int(i, j, k)(0)        <= cpu_ack_i(n);
      end generate;
    end generate;
  end generate;

  u_dbg : entity work.peripheral_dbg_pu_riscv_top_axi4
    port map (
      tck_i                => tck_i,
      tdi_i                => tdi_i,
      tdo_o                => tdo_o,
      tlr_i                => tlr_i,
      shift_dr_i           => shift_dr_i,
      pause_dr_i           => pause_dr_i,
      update_dr_i          => update_dr_i,
      capture_dr_i         => capture_dr_i,
      debug_select_i       => debug_select_i,
      ACLK                 => m_axi_aclk,
      ARESETn              => m_axi_aresetn,
      dbg_AWID             => m_axi_awid,
      dbg_AWADDR           => m_axi_awaddr,
      dbg_AWLEN            => m_axi_awlen,
      dbg_AWSIZE           => m_axi_awsize,
      dbg_AWBURST          => m_axi_awburst,
      dbg_AWLOCK           => m_axi_awlock,
      dbg_AWCACHE          => m_axi_awcache,
      dbg_AWPROT           => m_axi_awprot,
      dbg_AWQOS            => m_axi_awqos,
      dbg_AWVALID          => m_axi_awvalid,
      dbg_AWREADY          => m_axi_awready,
      dbg_WDATA            => m_axi_wdata,
      dbg_WSTRB            => m_axi_wstrb,
      dbg_WLAST            => m_axi_wlast,
      dbg_WVALID           => m_axi_wvalid,
      dbg_WREADY           => m_axi_wready,
      dbg_BID              => m_axi_bid,
      dbg_BRESP            => m_axi_bresp,
      dbg_BVALID           => m_axi_bvalid,
      dbg_BREADY           => m_axi_bready,
      dbg_ARID             => m_axi_arid,
      dbg_ARADDR           => m_axi_araddr,
      dbg_ARLEN            => m_axi_arlen,
      dbg_ARSIZE           => m_axi_arsize,
      dbg_ARBURST          => m_axi_arburst,
      dbg_ARLOCK           => m_axi_arlock,
      dbg_ARCACHE          => m_axi_arcache,
      dbg_ARPROT           => m_axi_arprot,
      dbg_ARQOS            => m_axi_arqos,
      dbg_ARVALID          => m_axi_arvalid,
      dbg_ARREADY          => m_axi_arready,
      dbg_RID              => m_axi_rid,
      dbg_RDATA            => m_axi_rdata,
      dbg_RRESP            => m_axi_rresp,
      dbg_RLAST            => m_axi_rlast,
      dbg_RVALID           => m_axi_rvalid,
      dbg_RREADY           => m_axi_rready,
      jsp_ACLK             => s_axi_aclk,
      jsp_ARESETn          => s_axi_aresetn,
      jsp_AWID             => s_axi_awid,
      jsp_AWADDR           => s_axi_awaddr(4 downto 2),
      jsp_AWVALID          => s_axi_awvalid,
      jsp_AWREADY          => s_axi_awready,
      jsp_WDATA            => s_axi_wdata(7 downto 0),
      jsp_WSTRB            => s_axi_wstrb(0 downto 0),
      jsp_WLAST            => s_axi_wlast,
      jsp_WVALID           => s_axi_wvalid,
      jsp_WREADY           => s_axi_wready,
      jsp_BID              => s_axi_bid,
      jsp_BRESP            => s_axi_bresp,
      jsp_BVALID           => s_axi_bvalid,
      jsp_BREADY           => s_axi_bready,
      jsp_ARID             => s_axi_arid,
      jsp_ARADDR           => s_axi_araddr(4 downto 2),
      jsp_ARVALID          => s_axi_arvalid,
      jsp_ARREADY          => s_axi_arready,
      jsp_RID              => s_axi_rid,
      jsp_RDATA            => s_axi_rdata(7 downto 0),
      jsp_RRESP            => s_axi_rresp,
      jsp_RLAST            => s_axi_rlast,
      jsp_RVALID           => s_axi_rvalid,
      jsp_RREADY           => s_axi_rready,
      int_o                => int_o,
      cpu_clk_i            => cpu_clk_i,
      cpu_rstn_i           => cpu_rstn_i,
      cpu_addr_o           => cpu_addr_o_int,
      cpu_data_i           => cpu_data_i_int,
      cpu_data_o           => cpu_data_o_int,
      cpu_bp_i             => cpu_bp_i_int,
      cpu_stall_o          => cpu_stall_o_int,
      cpu_stb_o            => cpu_stb_o_int,
      cpu_we_o             => cpu_we_o_int,
      cpu_ack_i            => cpu_ack_i_int
    );

end architecture rtl;
