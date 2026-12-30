--
-- eseopll.vhd
-- A simple wrapper module for fitting IKAOPLL to ESE-MSX SYSTEM
--
-- The core was VM2413 until 2026-12-30 and is IKAOPLL now
-- (a cycle-accurate YM2413 core by Raki, BSD 2-Clause).
-- The request buffer and the recovery counter below keep the
-- original VM2413 wrapper's timing, so the CPU-side wait
-- behaviour is unchanged. The VM2413 extension registers
-- (voice patch rewriting) have no equivalent in IKAOPLL.
--
-- Copyright (c) 2006 Mitsutaka Okazaki (brezza@pokipoki.org)
-- All rights reserved.
--
-- Redistribution and use of this source code or any derivative works, are
-- permitted provided that the following conditions are met:
--
-- 1. Redistributions of source code must retain the above copyright notice,
--    this list of conditions and the following disclaimer.
-- 2. Redistributions in binary form must reproduce the above copyright
--    notice, this list of conditions and the following disclaimer in the
--    documentation and/or other materials provided with the distribution.
-- 3. Redistributions may not be sold, nor may they be used in a commercial
--    product or activity without specific prior written permission.
--
-- THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
-- "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED
-- TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR
-- PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR
-- CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
-- EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
-- PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS;
-- OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
-- WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR
-- OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF
-- ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
--
--
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity eseopll is
  port(
    clk21m  : in std_logic;
    reset   : in std_logic;
    clkena  : in std_logic;
    rtcena  : in std_logic;
    enawait : in std_logic;
    req     : in std_logic;
    ack     : out std_logic;
    wrt     : in std_logic;
    adr     : in std_logic_vector(15 downto 0);
    dbo     : in std_logic_vector(7 downto 0);
    wav     : out std_logic_vector(9 downto 0)
 );
end eseopll;

architecture RTL of eseopll is

  component IKAOPLL
    generic(
      FULLY_SYNCHRONOUS        : integer := 1;
      FAST_RESET               : integer := 0;
      ALTPATCH_CONFIG_MODE     : integer := 0;
      USE_PIPELINED_MULTIPLIER : integer := 0
    );
    port(
      i_XIN_EMUCLK         : in  std_logic;
      o_XOUT               : out std_logic;
      i_phiM_PCEN_n        : in  std_logic;
      i_IC_n               : in  std_logic;
      i_ALTPATCH_EN        : in  std_logic;
      i_CS_n               : in  std_logic;
      i_WR_n               : in  std_logic;
      i_A0                 : in  std_logic;
      i_D                  : in  std_logic_vector( 7 downto 0 );
      o_D                  : out std_logic_vector( 1 downto 0 );
      o_D_OE               : out std_logic;
      o_DAC_EN_MO          : out std_logic;
      o_DAC_EN_RO          : out std_logic;
      o_IMP_NOFLUC_SIGN    : out std_logic;
      o_IMP_NOFLUC_MAG     : out std_logic_vector( 7 downto 0 );
      o_IMP_FLUC_SIGNED_MO : out std_logic_vector( 9 downto 0 );
      o_IMP_FLUC_SIGNED_RO : out std_logic_vector( 9 downto 0 );
      i_ACC_SIGNED_MOVOL   : in  std_logic_vector( 4 downto 0 );
      i_ACC_SIGNED_ROVOL   : in  std_logic_vector( 4 downto 0 );
      o_ACC_SIGNED_STRB    : out std_logic;
      o_ACC_SIGNED         : out std_logic_vector( 15 downto 0 )
    );
  end component;

  signal D       : std_logic_vector(7 downto 0);
  signal A       : std_logic;
  signal CS_n    : std_logic := '1';
  signal WR_n    : std_logic := '1';
  signal IC_n    : std_logic;
  signal PCEN_n  : std_logic;

  signal counter : integer range 0 to 72*6;

  -- Write presentation: while hold = '1' the strobes stay asserted
  -- with stable A/D, and pcen_cnt counts the phiM enables (rtcena
  -- pulses) they span. The strobes are released after the second
  -- enable, so the fully synchronous core samples the write once.
  signal hold     : std_logic := '0';
  signal pcen_cnt : integer range 0 to 1;

  signal acc      : std_logic_vector(15 downto 0);

begin

  IC_n   <= not reset;
  -- IKAOPLL's reset is synchronous and needs the phiM enable running
  -- while IC_n is asserted. clkena stops during reset, so the enable
  -- comes from rtcena, which is generated without a reset and never
  -- stops. clkena is kept in the port list for interface
  -- compatibility and is not used here.
  PCEN_n <= not rtcena;

  process (reset, clk21m)

    variable acc_off : signed(16 downto 0);

  begin

    if reset = '1' then

      counter <= 0;
      hold    <= '0';
      CS_n    <= '1';
      WR_n    <= '1';

    elsif clk21m'event and clk21m = '1' then

      -- Release the write strobes after the second phiM enable.
      -- A capture below runs after this and wins on conflict, so a
      -- following write simply extends the assertion with new A/D.
      if hold = '1' and rtcena = '1' then
        if pcen_cnt = 1 then
          hold <= '0';
          CS_n <= '1';
          WR_n <= '1';
        else
          pcen_cnt <= 1;
        end if;
      end if;

      -- Request capture and recovery counter: unchanged from the
      -- VM2413 wrapper (address write 4*6, data write 72*6 clk21m).
      if counter /= 0 then
        counter <= counter - 1;
        ack <= '0';
      else
        if req = '1' then
          if enawait = '1' then
            if adr(0) = '0' then
              counter <= 4*6;
            else
              counter <= 72*6;
            end if;
          end if;
          A    <= adr(0);
          D    <= dbo;
          CS_n <= '0';
          WR_n <= not wrt;
          hold <= '1';
          pcen_cnt <= 0;
        end if;
        ack <= req;
      end if;

      -- wav follows the held accumulated output of the core:
      -- 1/32 (arithmetic shift) plus the 512 offset of the 10-bit
      -- offset-binary path, saturated instead of wrapped so an
      -- over-range sample clips at the rail.
      acc_off := resize(shift_right(signed(acc), 5), 17) + 512;
      if acc_off < 0 then
        wav <= (others => '0');
      elsif acc_off > 1023 then
        wav <= (others => '1');
      else
        wav <= std_logic_vector(acc_off(9 downto 0));
      end if;

    end if;

  end process;

  U1 : IKAOPLL
    generic map(
      FULLY_SYNCHRONOUS        => 1,
      FAST_RESET               => 1,
      ALTPATCH_CONFIG_MODE     => 0,
      USE_PIPELINED_MULTIPLIER => 1
    )
    port map(
      i_XIN_EMUCLK         => clk21m,
      o_XOUT               => open,
      i_phiM_PCEN_n        => PCEN_n,
      i_IC_n               => IC_n,
      i_ALTPATCH_EN        => '0',
      i_CS_n               => CS_n,
      i_WR_n               => WR_n,
      i_A0                 => A,
      i_D                  => D,
      o_D                  => open,
      o_D_OE               => open,
      o_DAC_EN_MO          => open,
      o_DAC_EN_RO          => open,
      o_IMP_NOFLUC_SIGN    => open,
      o_IMP_NOFLUC_MAG     => open,
      o_IMP_FLUC_SIGNED_MO => open,
      o_IMP_FLUC_SIGNED_RO => open,
      i_ACC_SIGNED_MOVOL   => "00010",          -- +2 (core default)
      i_ACC_SIGNED_ROVOL   => "00011",          -- +3 (core default)
      o_ACC_SIGNED_STRB    => open,
      o_ACC_SIGNED         => acc
    );

end RTL;
