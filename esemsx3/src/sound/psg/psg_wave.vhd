--
-- psg_wave.vhd
--   Programmable Sound Generator (AY-3-8910/YM2149)
--   Revision 1.00
--
-- Copyright (c) 2006 Kazuhiro Tsujikawa (ESE Artists' factory)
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

library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

entity psg_wave is
  generic(
    use_ym2149_g : boolean := true
  );
  port(
    clk21m  : in  std_logic;
    reset   : in  std_logic;
    clkena  : in  std_logic;
    req     : in  std_logic;
    ack     : out std_logic;
    wrt     : in  std_logic;
    adr     : in  std_logic_vector( 15 downto 0 );
    dbi     : out std_logic_vector(  7 downto 0 );
    dbo     : in  std_logic_vector(  7 downto 0 );
    wave    : out std_logic_vector(  7 downto 0 )
  );
end psg_wave;

architecture rtl of psg_wave is

  signal PsgClkEna   : std_logic_vector(  4 downto 0 );
  signal PsgRegPtr   : std_logic_vector(  3 downto 0 );

  signal PsgEdgeChA  : std_logic;
  signal PsgEdgeChB  : std_logic;
  signal PsgEdgeChC  : std_logic;
  signal PsgNoise    : std_logic;
  signal PsgVolEnv   : std_logic_vector(  3 downto 0 );
  signal PsgVolEnvYm : std_logic_vector(  4 downto 0 );
  signal PsgEnvReq   : std_logic;
  signal PsgEnvAck   : std_logic;
  signal PsgEnvAckYm : std_logic;

  signal PsgFreqChA  : std_logic_vector( 11 downto 0 );
  signal PsgFreqChB  : std_logic_vector( 11 downto 0 );
  signal PsgFreqChC  : std_logic_vector( 11 downto 0 );
  signal PsgFreqNoise: std_logic_vector(  4 downto 0 );
  signal PsgChanSel  : std_logic_vector(  5 downto 0 );
  signal PsgVolChA   : std_logic_vector(  4 downto 0 );
  signal PsgVolChB   : std_logic_vector(  4 downto 0 );
  signal PsgVolChC   : std_logic_vector(  4 downto 0 );
  signal PsgFreqEnv  : std_logic_vector( 15 downto 0 );
  signal PsgShapeEnv : std_logic_vector(  3 downto 0 );

  alias hold   : std_logic is PsgShapeEnv(0);
  alias alter  : std_logic is PsgShapeEnv(1);
  alias attack : std_logic is PsgShapeEnv(2);
  alias cont   : std_logic is PsgShapeEnv(3);

begin

  ----------------------------------------------------------------
  -- Miscellaneous control / clock enable (divider)
  ----------------------------------------------------------------
  process (reset, clk21m)

  begin

    if (reset = '1') then

      PsgClkEna <= (others => '0');

    elsif (clk21m'event and clk21m = '1') then

      if (clkena = '1') then
        PsgClkEna <= PsgClkEna - 1;
      end if;

    end if;

  end process;

  ack <= req;

  ----------------------------------------------------------------
  -- PSG register read
  ----------------------------------------------------------------
  dbi <=          PsgFreqChA( 7 downto 0) when PsgRegPtr = "0000" and adr(1 downto 0) = "10" else   -- R#0
         "0000" & PsgFreqChA(11 downto 8) when PsgRegPtr = "0001" and adr(1 downto 0) = "10" else   -- R#1
                  PsgFreqChB( 7 downto 0) when PsgRegPtr = "0010" and adr(1 downto 0) = "10" else   -- R#2
         "0000" & PsgFreqChB(11 downto 8) when PsgRegPtr = "0011" and adr(1 downto 0) = "10" else   -- R#3
                  PsgFreqChC( 7 downto 0) when PsgRegPtr = "0100" and adr(1 downto 0) = "10" else   -- R#4
         "0000" & PsgFreqChC(11 downto 8) when PsgRegPtr = "0101" and adr(1 downto 0) = "10" else   -- R#5
         "000"  & PsgFreqNoise            when PsgRegPtr = "0110" and adr(1 downto 0) = "10" else   -- R#6
         "10"   & PsgChanSel              when PsgRegPtr = "0111" and adr(1 downto 0) = "10" else   -- R#7
         "000"  & PsgVolChA               when PsgRegPtr = "1000" and adr(1 downto 0) = "10" else   -- R#8
         "000"  & PsgVolChB               when PsgRegPtr = "1001" and adr(1 downto 0) = "10" else   -- R#9
         "000"  & PsgVolChC               when PsgRegPtr = "1010" and adr(1 downto 0) = "10" else   -- R#10
                  PsgFreqEnv( 7 downto 0) when PsgRegPtr = "1011" and adr(1 downto 0) = "10" else   -- R#11
                  PsgFreqEnv(15 downto 8) when PsgRegPtr = "1100" and adr(1 downto 0) = "10" else   -- R#12
         "0000" & PsgShapeEnv             when PsgRegPtr = "1101" and adr(1 downto 0) = "10" else   -- R#13
         (others => '1');

  ----------------------------------------------------------------
  -- PSG register write
  ----------------------------------------------------------------
  process (reset, clk21m)

  begin

    if (reset = '1') then

      -- Fixed by KdL, 02nd/Jan/2025, PSG registers initialization
      PsgRegPtr    <= (others => '0');
      PsgFreqChA   <= (others => '0');  -- 12bits R#1 .. R#0
      PsgFreqChB   <= (others => '0');  -- 12bits R#3 .. R#2
      PsgFreqChC   <= (others => '0');  -- 12bits R#5 .. R#4
      PsgFreqNoise <= (others => '0');  --  5bits R#6
      PsgChanSel   <= (others => '1');  --  6bits R#7
      PsgVolChA    <= (others => '0');  --  5bits R#8
      PsgVolChB    <= (others => '0');  --  5bits R#9
      PsgVolChC    <= (others => '0');  --  5bits R#10
      PsgFreqEnv   <= (others => '0');  -- 16bits R#12 .. R#11
      PsgShapeEnv  <= (others => '0');  --  4bits R#13
      PsgEnvReq    <= '0';

    elsif (clk21m'event and clk21m = '1') then

      if (req = '1' and wrt = '1') then
        case adr(1 downto 0) is
          -- register pointer
          when "00" =>
            PsgRegPtr <= dbo(3 downto 0);
          -- PSG registers
          when "01" =>
            case PsgRegPtr is
              when "0000" => PsgFreqChA( 7 downto 0) <= dbo;
              when "0001" => PsgFreqChA(11 downto 8) <= dbo(3 downto 0);
              when "0010" => PsgFreqChB( 7 downto 0) <= dbo;
              when "0011" => PsgFreqChB(11 downto 8) <= dbo(3 downto 0);
              when "0100" => PsgFreqChC( 7 downto 0) <= dbo;
              when "0101" => PsgFreqChC(11 downto 8) <= dbo(3 downto 0);
              when "0110" => PsgFreqNoise            <= dbo(4 downto 0);
              when "0111" => PsgChanSel              <= dbo(5 downto 0);
              when "1000" => PsgVolChA               <= dbo(4 downto 0);
              when "1001" => PsgVolChB               <= dbo(4 downto 0);
              when "1010" => PsgVolChC               <= dbo(4 downto 0);
              when "1011" => PsgFreqEnv( 7 downto 0) <= dbo;
              when "1100" => PsgFreqEnv(15 downto 8) <= dbo;
              when "1101" => PsgShapeEnv             <= dbo(3 downto 0); PsgEnvReq <= not PsgEnvAck;
              when others => null;
            end case;
          when others =>
            null;
        end case;
      end if;

    end if;

  end process;

  ----------------------------------------------------------------
  -- Tone generator
  ----------------------------------------------------------------
  process (reset, clk21m)

    variable PsgCntChA : std_logic_vector(11 downto 0);
    variable PsgCntChB : std_logic_vector(11 downto 0);
    variable PsgCntChC : std_logic_vector(11 downto 0);

  begin

    if (reset = '1') then

      PsgEdgeChA <= '0';
      PsgCntChA  := (others => '0');
      PsgEdgeChB <= '0';
      PsgCntChB  := (others => '0');
      PsgEdgeChC <= '0';
      PsgCntChC  := (others => '0');

    elsif (clk21m'event and clk21m = '1') then

      -- Base frequency : 112kHz = 3.58MHz / 16 / 2
      if (PsgClkEna(3 downto 0) = "0000" and clkena = '1') then

        if (PsgCntChA /= X"000") then
          PsgCntChA := PsgCntChA - 1;
        elsif (PsgFreqChA /= X"000") then
          PsgCntChA := PsgFreqChA - 1;
        end if;
        if (PsgCntChA = X"000") then
          PsgEdgeChA <= not PsgEdgeChA;
        end if;

        if (PsgCntChB /= X"000") then
          PsgCntChB := PsgCntChB - 1;
        elsif (PsgFreqChB /= X"000") then
          PsgCntChB := PsgFreqChB - 1;
        end if;
        if (PsgCntChB = X"000") then
          PsgEdgeChB <= not PsgEdgeChB;
        end if;

        if (PsgCntChC /= X"000") then
          PsgCntChC := PsgCntChC - 1;
        elsif (PsgFreqChC /= X"000") then
          PsgCntChC := PsgFreqChC - 1;
        end if;
        if (PsgCntChC = X"000") then
          PsgEdgeChC <= not PsgEdgeChC;
        end if;

      end if;

    end if;

  end process;

  ----------------------------------------------------------------
  -- Noise generator
  ----------------------------------------------------------------
  process (reset, clk21m)

    variable PsgCntNoise : std_logic_vector( 4 downto 0);
    variable PsgGenNoise : std_logic_vector(17 downto 0);

  begin

    if (reset = '1') then

      PsgCntNoise := (others => '0');
      PsgGenNoise := (others => '1');

    elsif (clk21m'event and clk21m = '1') then

      -- Base frequency : 112kHz = 3.58MHz / 16 / 2
      if (PsgClkEna(4 downto 0) = "00000" and clkena = '1') then

        -- Noise frequency counter
        if (PsgCntNoise /= "00000") then
          PsgCntNoise := PsgCntNoise - 1;
        elsif (PsgFreqNoise /= "00000") then
          PsgCntNoise := PsgFreqNoise - 1;
        end if;

        -- (Maximum-length linear shift register sequence)
        -- f(x) = x^17 + x^14 + 1
        if (PsgCntNoise = "00000") then

          for I in 17 downto 1 loop
            PsgGenNoise(I) := PsgGenNoise(I - 1);
          end loop;

          if (PsgGenNoise = "000000000000000000") then
            PsgGenNoise(0) := '1';                                          -- Error trap
          else
            PsgGenNoise(0) := PsgGenNoise(17) xor PsgGenNoise(14);          -- Normal work
          end if;

        end if;

      end if;

    end if;

    PsgNoise <= PsgGenNoise(17);

  end process;

  ----------------------------------------------------------------
  -- Envelope generator (AY-3-8910 form: 16 amplitude steps)
  ----------------------------------------------------------------
  gen_env_ay : if (not use_ym2149_g) generate

  process (reset, clk21m)

    variable PsgCntEnv : std_logic_vector(15 downto 0);
    variable PsgPtrEnv : std_logic_vector( 4 downto 0);

  begin

    if (reset = '1') then

      PsgCntEnv := (others => '0');
      PsgPtrEnv := (others => '1');
      PsgVolEnv <= (others => '0');
      PsgEnvAck <= '0';

    elsif (clk21m'event and clk21m = '1') then

      -- Envelope base frequency : 56kHz = 3.58MHz / 8 / 2
      if (PsgClkEna(4 downto 0) = "00000" and clkena = '1') then

        -- Envelope period counter
        if (PsgCntEnv /= X"0000" and PsgEnvReq = PsgEnvAck) then
          PsgCntEnv := PsgCntEnv - 1;
        elsif (PsgFreqEnv /= X"0000") then
          PsgCntEnv := PsgFreqEnv - 1;
        end if;

        -- Envelope phase counter
        if (PsgEnvReq /= PsgEnvAck) then
          PsgPtrEnv := (others => '1');
        elsif (PsgCntEnv = X"0000" and (PsgPtrEnv(4) = '1' or (hold = '0' and cont = '1'))) then
          PsgPtrEnv := PsgPtrEnv - 1;
        end if;

        -- Envelope amplitude control
        for I in 3 downto 0 loop
          if (PsgPtrEnv(4) = '0' and cont = '0') then
            PsgVolEnv(I) <= '0';
          elsif (PsgPtrEnv(4) = '1' or (alter xor hold) = '0') then
            PsgVolEnv(I) <= PsgPtrEnv(I) xor attack;
          else
            PsgVolEnv(I) <= PsgPtrEnv(I) xor attack xor '1';
          end if;
        end loop;

        PsgEnvAck <= PsgEnvReq;

      end if;

    end if;

  end process;

  end generate;

  ----------------------------------------------------------------
  -- Envelope generator (YM2149 form: 32 amplitude steps)
  -- The same state machine as the AY form, with the half-cycle
  -- marker moved from bit 4 to bit 5 of the phase counter and the
  -- amplitude taken from all 5 low bits. The step tick runs at
  -- twice the AY rate, so one full 64-phase cycle takes the same
  -- time as the AY form's 32-phase cycle.
  ----------------------------------------------------------------
  gen_env_ym : if (use_ym2149_g) generate

  process (reset, clk21m)

    variable PsgCntEnv : std_logic_vector(15 downto 0);
    variable PsgPtrEnv : std_logic_vector( 5 downto 0);

  begin

    if (reset = '1') then

      PsgCntEnv := (others => '0');
      PsgPtrEnv := (others => '1');
      PsgVolEnvYm <= (others => '0');
      PsgEnvAckYm <= '0';

    elsif (clk21m'event and clk21m = '1') then

      -- Envelope base frequency : 112kHz = 3.58MHz / 16 / 2
      if (PsgClkEna(3 downto 0) = "0000" and clkena = '1') then

        -- Envelope period counter
        if (PsgCntEnv /= X"0000" and PsgEnvReq = PsgEnvAckYm) then
          PsgCntEnv := PsgCntEnv - 1;
        elsif (PsgFreqEnv /= X"0000") then
          PsgCntEnv := PsgFreqEnv - 1;
        end if;

        -- Envelope phase counter
        if (PsgEnvReq /= PsgEnvAckYm) then
          PsgPtrEnv := (others => '1');
        elsif (PsgCntEnv = X"0000" and (PsgPtrEnv(5) = '1' or (hold = '0' and cont = '1'))) then
          PsgPtrEnv := PsgPtrEnv - 1;
        end if;

        -- Envelope amplitude control
        for I in 4 downto 0 loop
          if (PsgPtrEnv(5) = '0' and cont = '0') then
            PsgVolEnvYm(I) <= '0';
          elsif (PsgPtrEnv(5) = '1' or (alter xor hold) = '0') then
            PsgVolEnvYm(I) <= PsgPtrEnv(I) xor attack;
          else
            PsgVolEnvYm(I) <= PsgPtrEnv(I) xor attack xor '1';
          end if;
        end loop;

        PsgEnvAckYm <= PsgEnvReq;

      end if;

    end if;

  end process;

  end generate;

  ----------------------------------------------------------------
  -- Mixer control
  ----------------------------------------------------------------
  process (reset, clk21m)

    variable PsgEnaNoise : std_logic;
    variable PsgEnaTone  : std_logic;
    variable PsgEdge     : std_logic;
    variable PsgVol      : std_logic_vector(4 downto 0);
    variable PsgIndex    : std_logic_vector(4 downto 0);
    variable PsgTable    : std_logic_vector(7 downto 0);
    variable PsgMix      : std_logic_vector(9 downto 0);

  begin

    if (reset = '1') then

      PsgMix := (others => '0');
      wave   <= (others => '0');

    elsif (clk21m'event and clk21m = '1') then

      case PsgClkEna(1 downto 0) is
        when "11"   =>
          PsgEnaTone  := PsgChanSel(0); PsgEdge  := PsgEdgeChA;
          PsgEnaNoise := PsgChanSel(3); PsgVol   := PsgVolChA;
        when "10"   =>
          PsgEnaTone  := PsgChanSel(1); PsgEdge  := PsgEdgeChB;
          PsgEnaNoise := PsgChanSel(4); PsgVol   := PsgVolChB;
        when "01"   =>
          PsgEnaTone  := PsgChanSel(2); PsgEdge  := PsgEdgeChC;
          PsgEnaNoise := PsgChanSel(5); PsgVol   := PsgVolChC;
        when others =>
          PsgEnaTone  := '1';           PsgEdge  := '1';
          PsgEnaNoise := '1';           PsgVol   := "00000";
      end case;

      if (((PsgEnaTone or PsgEdge) and (PsgEnaNoise or PsgNoise)) = '0') then
        PsgIndex := (others => '0');
      elsif (PsgVol(4) = '0') then
        if (use_ym2149_g) then
          PsgIndex := PsgVol(3 downto 0) & '1';
        else
          PsgIndex := '0' & PsgVol(3 downto 0);
        end if;
      else
        if (use_ym2149_g) then
          PsgIndex := PsgVolEnvYm;
        else
          PsgIndex := '0' & PsgVolEnv;
        end if;
      end if;

      if (use_ym2149_g) then
        -- YM2149 volume table (32 steps): voltbl[0] of emu2149
        -- (digital-sound-antiques). A fixed volume v is index 2v+1
        -- (see the index selection above); the envelope uses
        -- all 32 indices.
        case PsgIndex is
          when "11111" => PsgTable := "11111111";  -- 255
          when "11110" => PsgTable := "11111111";  -- 255
          when "11101" => PsgTable := "11010110";  -- 214
          when "11100" => PsgTable := "10110100";  -- 180
          when "11011" => PsgTable := "10010111";  -- 151
          when "11010" => PsgTable := "01111111";  -- 127
          when "11001" => PsgTable := "01101010";  -- 106
          when "11000" => PsgTable := "01011010";  -- 90
          when "10111" => PsgTable := "01001100";  -- 76
          when "10110" => PsgTable := "00111111";  -- 63
          when "10101" => PsgTable := "00110101";  -- 53
          when "10100" => PsgTable := "00101101";  -- 45
          when "10011" => PsgTable := "00100101";  -- 37
          when "10010" => PsgTable := "00011111";  -- 31
          when "10001" => PsgTable := "00011010";  -- 26
          when "10000" => PsgTable := "00010110";  -- 22
          when "01111" => PsgTable := "00010010";  -- 18
          when "01110" => PsgTable := "00001111";  -- 15
          when "01101" => PsgTable := "00001101";  -- 13
          when "01100" => PsgTable := "00001011";  -- 11
          when "01011" => PsgTable := "00001001";  -- 9
          when "01010" => PsgTable := "00000111";  -- 7
          when "01001" => PsgTable := "00000110";  -- 6
          when "01000" => PsgTable := "00000101";  -- 5
          when "00111" => PsgTable := "00000100";  -- 4
          when "00110" => PsgTable := "00000011";  -- 3
          when "00101" => PsgTable := "00000011";  -- 3
          when "00100" => PsgTable := "00000010";  -- 2
          when "00011" => PsgTable := "00000010";  -- 2
          when "00010" => PsgTable := "00000001";  -- 1
          when "00001" => PsgTable := "00000001";  -- 1
          when others  => PsgTable := "00000000";  -- 0
        end case;
      else
        -- Fixed by KdL, 14th/Dec/2024, see 'Logarithmic volume scale' at https://map.grauw.nl/articles/psg_sample.php
        case PsgIndex(3 downto 0) is
          when "1111" => PsgTable := "11111111";  -- 255
          when "1110" => PsgTable := "10110100";  -- 180
          when "1101" => PsgTable := "10000000";  -- 128
          when "1100" => PsgTable := "01011010";  -- 90
          when "1011" => PsgTable := "01000000";  -- 64
          when "1010" => PsgTable := "00101101";  -- 45
          when "1001" => PsgTable := "00100000";  -- 32
          when "1000" => PsgTable := "00010111";  -- 23
          when "0111" => PsgTable := "00010000";  -- 16
          when "0110" => PsgTable := "00001011";  -- 11
          when "0101" => PsgTable := "00001000";  -- 8
          when "0100" => PsgTable := "00000110";  -- 6
          when "0011" => PsgTable := "00000100";  -- 4
          when "0010" => PsgTable := "00000011";  -- 3
          when "0001" => PsgTable := "00000010";  -- 2
          when others => PsgTable := "00000000";  -- 0
        end case;
      end if;

      if (clkena = '1') then
        case PsgClkEna(1 downto 0) is
          when "00"   => wave   <= PsgMix(9 downto 2);
                         PsgMix(9 downto 2) := (others => '0');
          when others => PsgMix := "00" & PsgTable + PsgMix;
        end case;
      end if;

    end if;

  end process;

end rtl;
