--
-- eseopll.vhd
-- A simple wrapper module for fitting an OPLL core to ESE-MSX SYSTEM
--
-- The OPLL core is selectable with the use_ikaopll_g generic:
-- true (the default) selects IKAOPLL (a cycle-accurate YM2413
-- core by Raki, BSD 2-Clause, in src/sound/opll/ikaopll/), and
-- false selects VM2413, the core this wrapper was written for.
-- The request buffer and the recovery counter below are common
-- to both cores and keep the original VM2413 wrapper's timing,
-- so the CPU-side wait behaviour is the same in either mode.
-- The VM2413 extension registers (voice patch rewriting) exist
-- only in the VM2413 mode; IKAOPLL has no equivalent.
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
use IEEE.STD_LOGIC_UNSIGNED.ALL;
use IEEE.NUMERIC_STD.ALL;
use WORK.VM2413.ALL;

entity eseopll is
  generic(
    use_ikaopll_g : boolean := true
  );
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

  signal IC_n    : std_logic;
  signal counter : integer range 0 to 72*6;

  -- Request buffer: a capture fills it for the VM2413 branch,
  -- which presents its contents at the next clkena.
  signal A_buf    : std_logic;
  signal dbo_buf  : std_logic_vector(7 downto 0);
  signal CS_n_buf : std_logic;
  signal WE_n_buf : std_logic;

  -- IKAOPLL branch
  signal D      : std_logic_vector(7 downto 0);
  signal A      : std_logic;
  signal CS_n   : std_logic := '1';
  signal WR_n   : std_logic := '1';
  signal PCEN_n : std_logic;

  -- Write presentation (IKAOPLL branch): while hold = '1' the
  -- strobes stay asserted with stable A/D, and pcen_cnt counts the
  -- phiM enables (rtcena pulses) they span. The strobes are
  -- released after the second enable, so the fully synchronous
  -- core samples the write once.
  signal hold     : std_logic := '0';
  signal pcen_cnt : integer range 0 to 1;

  signal acc     : std_logic_vector(15 downto 0);
  signal wav_ika : std_logic_vector(9 downto 0);

  -- VM2413 branch
  signal XIN     : std_logic;
  signal D_vm    : std_logic_vector(7 downto 0);
  signal A_vm    : std_logic;
  signal CS_n_vm : std_logic;
  signal WE_n_vm : std_logic;
  signal MO      : std_logic_vector(9 downto 0);
  signal RO      : std_logic_vector(9 downto 0);
  signal wav_vm  : std_logic_vector(9 downto 0);

begin

  IC_n <= not reset;

  wav <= wav_ika when use_ikaopll_g else wav_vm;

  -- Request capture and recovery counter: common to both cores
  -- and unchanged from the original VM2413 wrapper (address write
  -- 4*6, data write 72*6 clk21m). A capture presents the write to
  -- the IKAOPLL branch at once and also fills the buffer the
  -- VM2413 branch presents at the next clkena; the half a capture
  -- does not use is simply not read in that mode.
  process (reset, clk21m)
  begin

    if reset = '1' then

      counter <= 0;
      hold    <= '0';
      CS_n    <= '1';
      WR_n    <= '1';

    elsif clk21m'event and clk21m = '1' then

      -- Release the IKAOPLL write strobes after the second phiM
      -- enable. A capture below runs after this and wins on
      -- conflict, so a following write simply extends the
      -- assertion with new A/D.
      if hold = '1' and rtcena = '1' then
        if pcen_cnt = 1 then
          hold <= '0';
          CS_n <= '1';
          WR_n <= '1';
        else
          pcen_cnt <= 1;
        end if;
      end if;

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
          A_buf    <= adr(0);
          dbo_buf  <= dbo;
          CS_n_buf <= not req;
          WE_n_buf <= not wrt;
        end if;
        ack <= req;
      end if;

    end if;

  end process;

  gen_ikaopll : if use_ikaopll_g generate

    -- IKAOPLL's reset is synchronous and needs the phiM enable
    -- running while IC_n is asserted. clkena stops during reset,
    -- so the enable comes from rtcena, which is generated without
    -- a reset and never stops. (In the VM2413 branch below the
    -- roles swap: clkena presents the writes there, and rtcena
    -- is not used.)
    PCEN_n <= not rtcena;

    -- wav follows the held accumulated output of the core:
    -- 1/32 (arithmetic shift) plus the 512 offset of the 10-bit
    -- offset-binary path, saturated instead of wrapped so an
    -- over-range sample clips at the rail.
    process (clk21m)

      variable acc_off : signed(16 downto 0);

    begin

      if clk21m'event and clk21m = '1' then

        acc_off := resize(shift_right(signed(acc), 5), 17) + 512;
        if acc_off < 0 then
          wav_ika <= (others => '0');
        elsif acc_off > 1023 then
          wav_ika <= (others => '1');
        else
          wav_ika <= std_logic_vector(acc_off(9 downto 0));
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

  end generate;

  gen_vm2413 : if not use_ikaopll_g generate

    -- The original VM2413 presentation: the buffered write is
    -- latched onto the core at clkena, and wav is the MO/RO mix,
    -- updated at the same clkena.
    process (clk21m)

      variable mix : std_logic_vector(10 downto 0);

    begin

      if clk21m'event and clk21m = '1' then

        if (clkena = '1') then

          A_vm    <= A_buf;
          D_vm    <= dbo_buf;
          CS_n_vm <= CS_n_buf;
          WE_n_vm <= WE_n_buf;
          mix := ('0'&MO) + ('0'&RO) - "01000000000";
          wav_vm <= mix(wav_vm'range);

        end if;

      end if;

    end process;

    U1_vm : opll port map (clk21m, open, clkena, D_vm, A_vm, CS_n_vm, WE_n_vm, IC_n, MO, RO);

  end generate;

end RTL;
