--
-- sysctl.vhd
--   System control registers (split from swioports.vhd in OCB12-PLD step 6a)
--   The write decode stays in swioports.vhd; this module owns the state
--
-- Copyright (c) 2011-2025 KdL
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
    use work.vdp_package.all;

entity sysctl is
    generic(
        use_wifi_g      : boolean := false
    );
    port(
        clk21m          : in    std_logic;
        reset           : in    std_logic;

        ff_dip_req      : in    std_logic_vector(  7 downto 0 );            -- DIP-SW states/reqs
        ff_ldbios_n     : in    std_logic;                                  -- OCM-BIOS loading status

        ctl_wstb        : in    std_logic;                                  -- Write bus from swioports: strobe
        ctl_port        : in    std_logic_vector(  2 downto 0 );            -- Write bus from swioports: 000=$41 ID008, 001=$41 Smart, 010=$42, 011=$43, 100=$44, 101=$45, 110=$46
        ctl_data        : in    std_logic_vector(  7 downto 0 );            -- Write bus from swioports: data (dbo)

        io41_id212_n    : out   std_logic_vector(  7 downto 0 );            -- $41 ID212 states         :   Smart Commands
        io43_id212      : out   std_logic_vector(  7 downto 0 );            -- $43 ID212 states         :   Lock Mask for port $42 functions, CMT and System Reset
        io44_id212      : out   std_logic_vector(  7 downto 0 );            -- $44 ID212 states         :   Lights Mask has the green leds control when Lights Mode is On

        io41_id008_clk  : out   std_logic_vector(  1 downto 0 );            -- $41 ID008 clock select   :   "11"=3.58MHz, "10"=5.37MHz, "01"=7.16MHz, "00"=10.74MHz
        Turbo_sta       : out   std_logic;                                  -- Turbo clock state        :   0=3.58MHz, 1=Faster clock is selected
        swioKmap        : out   std_logic;                                  -- Keyboard layout selector
        LightsMode      : out   std_logic;                                  -- Custom green led states
        LastRst_sta     : out   std_logic;                                  -- Last reset state         :   0=F4 Cold Reset, 1=F4 Warm Reset (MSX2+) / 1=F4 Cold Reset, 0=F4 Warm Reset (MSXtR)
        Blink_ena       : out   std_logic;                                  -- MegaSD blink led enabler

        pseudoStereo    : out   std_logic;                                  -- RCA-LEFT(red)=External Audio Card / RCA-RIGHT(white)=Internal Sounds
        ntsc_pal_type   : out   std_logic;                                  -- NTSC/PAL Type            :   0=Forced, 1=Auto
        forced_v_mode   : out   std_logic;                                  -- Forced Video Mode        :   0=60Hz, 1=50Hz

        right_inverse   : out   std_logic;                                  -- Right Inverse Audio      :   0=Off (normal wave), 1=On (inverse wave)
        centerYJK_R25_n : out   std_logic;                                  -- Centering YJK Modes/R25 Mask (0=centered, 1=shifted to the right)
        legacy_sel      : out   std_logic;                                  -- Legacy Output selector   :   0=Assigned to VGA, 1=Assigned to VGA+

        vga_scanlines   : out   std_logic_vector(  1 downto 0 ) := "00";    -- VGA Scanlines None, Light, Medium or Heavy (default is None)

        xmr_ena         : out   std_logic;                                  -- Extended MegaROM Reading :   0=Off (default for compatibility), 1=On
        OFFSET_Y        : out   std_logic_vector(  6 downto 0 );            -- Vertical Offset ID 16-24

        spMaxSpr        : out   std_logic;                                  -- Sprite Limit             :   0=4/8 (standard), 1=8/8 (enhanced)
        vga_int_field   : out   std_logic;                                  -- VGA Interlace Field      :   0=Single (default), 1=Duplicate
        safe_mode       : out   std_logic;                                  -- Safe Mode                :   0=Off (default), 1=On [Reserved for IPL-ROM]
        portF2_ena      : out   std_logic;                                  -- F2 Device enabler

        Mapper_ack      : out   std_logic;                                  -- Current Mapper state
        MegaSD_ack      : out   std_logic;                                  -- Current MegaSD state

        warmRESET       : out   std_logic                                   -- 0=Cold Reset, 1=Warm Reset
    );
end sysctl;

architecture RTL of sysctl is

    signal  io41_id008_clk_i : std_logic_vector(  1 downto 0 );             -- internal copy of io41_id008_clk (read by Turbo_sta)
    signal  DipTurboClk     : std_logic_vector(  1 downto 0 );              -- Boot time clock          :   DIP_TURBO_CLK if DIP-SW1 is On, 3.58MHz if Off
    signal  warmRESET_i     : std_logic := '0';                             -- internal copy of warmRESET (self-clearing)

    -- CPU clock selected by DIP-SW1 (Turbo) at Cold Reset                  -- "11"=3.58MHz, "10"=5.37MHz, "01"=7.16MHz, "00"=10.74MHz
    constant DIP_TURBO_CLK : std_logic_vector(  1 downto 0 ) :=    "00";    -- 10.74MHz (confirmed on real hardware)

begin

    io41_id008_clk <=  io41_id008_clk_i;
    warmRESET      <=  warmRESET_i;

    Turbo_sta   <=  '0' when( io41_id008_clk_i = "11" )else '1';              -- '1' on any clock faster than 3.58MHz
    DipTurboClk <=  DIP_TURBO_CLK when( ff_dip_req(0) = '1' )else "11";     -- DIP-SW1 sets the boot time clock only

    process( clk21m )
    begin
        if( clk21m'event and clk21m = '1' )then
            if( reset = '1' )then

                -- Cold Reset
                io43_id212      <=  "00X00000";         -- Lock Mask is Full Unlocked
                io44_id212      <=  "00000000";         -- Lights Mask is Full Off / d-ID = $00
                Mapper_ack      <=  ff_dip_req(6);      -- Prevent system crash using DIP-SW7
                MegaSD_ack      <=  ff_dip_req(7);      -- Prevent system crash using DIP-SW8
                io41_id008_clk_i <=  DipTurboClk;       -- CPU Clock is set by DIP-SW1 (Turbo)
                swioKmap        <=  '1';                -- Keyboard Layout to Default
                LightsMode      <=  '0';                -- Lights Mode is Auto
                LastRst_sta     <=  '0';                -- F4 Cold Reset state
                Blink_ena       <=  '1';                -- MegaSD Blink is On
                pseudoStereo    <=  '0';                -- Pseudo-Stereo is Off
                ntsc_pal_type   <=  '1';                -- NTSC/PAL Type is Auto
                forced_v_mode   <=  '0';                -- Manual NTSC/PAL is NTSC
                right_inverse   <=  '0';                -- Right Inverse Audio is Off
                centerYJK_R25_n <=  '1';                -- Centering YJK Modes/R25 Mask is Off
                legacy_sel      <=  '1';                -- Legacy Output is assigned to VGA+
                xmr_ena         <=  '0';                -- Extended MegaROM Reading is Off
                OFFSET_Y        <=  "0010011";          -- Default Vertical Offset
                spMaxSpr        <=  '0';                -- Sprite Limit is 4/8
                vga_int_field   <=  '0';                -- VGA Interlace Single Field
                safe_mode       <=  '0';                -- Safe Mode is Off
                if( use_wifi_g )then
                    portF2_ena  <=  '1';                -- F2 Device is On
                else
                    portF2_ena  <=  '0';                -- F2 Device is Off
                end if;

            else
                if( warmRESET_i /= '0' )then
                    warmRESET_i <=  '0';                    -- End of Warm Reset cycle
                else
                    -- in assignment: 'Port writes' (the decode is done in swioports)
                    if( ctl_wstb = '1' )then
                        case ctl_port is
                            -- Port $41 ID008 BIT[1-0] [CPU Clock select] (write_n only)
                            when "000" =>
                                io41_id008_clk_i <=  ctl_data(1 downto 0);              -- "11"=3.58MHz, "10"=5.37MHz, "01"=7.16MHz, "00"=10.74MHz
                            -- Port $41 ID212 [Smart Commands] (write only)
                            when "001" =>
                                io41_id212_n    <=  not ctl_data;
                                case ctl_data is
                                    -- SMART CODE   #000
--                                  when "00000000" =>                                  -- Null Command $00 (reserved) (default/break code for IGX Smart Profile)
--                                      null;
                                    -- SMART CODES  #001, #002
                                    when "00000001" | "00000010" =>                     -- Null Commands (deleted on this machine)
                                        null;
                                    -- SMART CODES  #003, #004, #005, #006, #007, #008, #009, #010
                                    when "00000011" =>                                  -- Standard         3.58MHz
                                        io41_id008_clk_i  <=  "11";
                                    when "00000100" =>                                  -- Custom Speed #1  4.10MHz -> 3.58MHz (nearest step)
                                        io41_id008_clk_i  <=  "11";
                                    when "00000101" =>                                  -- Custom Speed #2  4.48MHz -> 5.37MHz (nearest step)
                                        io41_id008_clk_i  <=  "10";
                                    when "00000110" =>                                  -- Custom Speed #3  4.90MHz -> 5.37MHz (nearest step)
                                        io41_id008_clk_i  <=  "10";
                                    when "00000111" =>                                  -- Custom Speed #4  5.39MHz -> 5.37MHz (nearest step)
                                        io41_id008_clk_i  <=  "10";
                                    when "00001000" =>                                  -- Custom Speed #5  6.10MHz -> 5.37MHz (nearest step)
                                        io41_id008_clk_i  <=  "10";
                                    when "00001001" =>                                  -- Custom Speed #6  6.96MHz -> 7.16MHz (nearest step)
                                        io41_id008_clk_i  <=  "01";
                                    when "00001010" =>                                  -- Custom Speed #7  8.06MHz -> 7.16MHz (nearest step)
                                        io41_id008_clk_i  <=  "01";
                                    -- SMART CODES  #011, #012
                                    when "00001011" | "00001100" =>                     -- Null Commands (deleted on this machine)
                                        null;
                                    -- SMART CODES  #013, #014, #015, #016, #017, #018, #19, #20
                                    when "00001101" | "00001110" | "00001111" | "00010000"| "00010001"| "00010010" | "00010011"| "00010100" =>
                                        null;                                           -- Null Commands (deleted on this machine)
                                    -- SMART CODES  #021, #022
                                    when "00010101" =>                                  -- Japanese Keyboard Layout
                                        swioKmap        <=  '0';
                                    when "00010110" =>                                  -- Non-Japanese Keyboard Layout
                                        swioKmap        <=  '1';
                                    -- SMART CODES  #023, #024, #025, #026
                                    when "00010111" | "00011000" | "00011001" | "00011010" =>
                                        null;                                           -- Null Commands (deleted on this machine)
                                    -- SMART CODES  #027, #028
                                    when "00011011" | "00011100" =>
                                        null;                                           -- Null Commands (deleted on this machine)
                                    -- SMART CODES  #029, #030
                                    when "00011101" | "00011110" =>                     -- Null Commands (deleted on this machine)
                                        null;
                                    -- SMART CODES  #031, #032, #033, #034, #035
                                    when "00011111" =>                                  -- MegaSD Blink Off + DIP-SW8 State On
                                        Blink_ena       <=  '0';
                                    when "00100000" =>                                  -- MegaSD Blink On  + DIP-SW8 State Off (default)
                                        Blink_ena       <=  '1';                        -- This mode have priority when Lights Mode is On
                                    when "00100001" =>                                  -- Lights Mode      is  Auto (default)
                                        LightsMode      <=  '0';                        -- Red Led          is  Turbo clock state
                                    when "00100010" =>                                  -- Lights Mode      is  On + Red Off
                                        LightsMode      <=  '1';
                                    when "00100011" =>                                  -- Lights Mode      is  On + Red On
                                        LightsMode      <=  '1';
                                    -- SMART CODES  #036, #037, #038
                                    when "00100100" =>                                  -- Internal Audio Preset #1 "Mute Sound"
                                        null;                                           -- executed in swioports (until 6b)
                                    when "00100101" =>                                  -- Internal Audio Preset #2 "Middle Sound"
                                        null;                                           -- executed in swioports (until 6b)
                                    when "00100110" =>                                  -- Internal Audio Preset #3 "High Sound" (default)
                                        null;                                           -- executed in swioports (until 6b)
                                    -- SMART CODES  #039, #040
                                    when "00100111" =>
                                        null;                                           -- executed in swioports (until 6b)
                                    when "00101000" =>
                                        null;                                           -- executed in swioports (until 6b)
                                    -- SMART CODES  #041, #042
                                    when "00101001" =>                                  -- CPU Clock Locked
                                        io43_id212(0)   <=  '1';
                                    when "00101010" =>                                  -- CPU Clock Unlocked
                                        io43_id212(0)   <=  '0';
                                    -- SMART CODES  #043, #044
                                    when "00101011" =>                                  -- Video Output Locked
                                        io43_id212(1)   <=  '1';
                                    when "00101100" =>                                  -- Video Output Unlocked
                                        io43_id212(1)   <=  '0';
                                    -- SMART CODES  #045, #046
                                    when "00101101" =>                                  -- Audio Mixer & CMT Locked
                                        io43_id212(2)   <=  '1';
                                    when "00101110" =>                                  -- Audio Mixer & CMT Unlocked
                                        io43_id212(2)   <=  '0';
                                    -- SMART CODES  #047, #048
                                    when "00101111" =>                                  -- Slot1 Locked
                                        io43_id212(3)   <=  '1';
                                    when "00110000" =>                                  -- Slot1 Unlocked
                                        io43_id212(3)   <=  '0';
                                    -- SMART CODES  #049, #050
                                    when "00110001" =>                                  -- Slot2 Locked
                                        io43_id212(4)   <=  '1';
                                    when "00110010" =>                                  -- Slot2 Unlocked
                                        io43_id212(4)   <=  '0';
                                    -- SMART CODES  #051, #052
                                    when "00110011" =>                                  -- Slot1 + Slot2 Locked
                                        io43_id212(4 downto 3)  <=  "11";
                                    when "00110100" =>                                  -- Slot1 + Slot2 Unlocked
                                        io43_id212(4 downto 3)  <=  "00";
                                    -- SMART CODES  #053, #054
                                    when "00110101" =>                                  -- System Reset Locked (reset combos & hard reset key)
                                        io43_id212(5)   <=  '1';
                                    when "00110110" =>                                  -- System Reset Unlocked (reset combos & hard reset key)
                                        io43_id212(5)   <=  '0';
                                    -- SMART CODES  #055, #056
                                    when "00110111" =>                                  -- Internal Mapper Locked
                                        io43_id212(6)   <=  '1';
                                    when "00111000" =>                                  -- Internal Mapper Unlocked
                                        io43_id212(6)   <=  '0';
                                    -- SMART CODES  #057, #058
                                    when "00111001" =>                                  -- Internal MegaSD Locked
                                        io43_id212(7)   <=  '1';
                                    when "00111010" =>                                  -- Internal MegaSD Unlocked
                                        io43_id212(7)   <=  '0';
                                    -- SMART CODES  #059, #060
                                    when "00111011" =>                                  -- Full Locked
                                        io43_id212      <=  "11111111";
                                    when "00111100" =>                                  -- Full Unlocked
                                        io43_id212      <=  "00000000";
                                    -- SMART CODES  #061, #062
                                    when "00111101" =>                                  -- Pseudo Stereo Off (default)
                                        pseudoStereo    <=  '0';
                                    when "00111110" =>                                  -- Pseudo Stereo On
                                        pseudoStereo    <=  '1';
                                    -- SMART CODES  #063, #064
                                    when "00111111" | "01000000" =>                     -- Null Commands (deleted on this machine)
                                        null;
                                    -- SMART CODE   #065
                                    when "01000001" =>                                  -- Turbo Pana 5.37MHz (alternative mode)
                                        io41_id008_clk_i  <=  "10";
                                    -- SMART CODES  #066, #067
                                    when "01000010" =>                                  -- Right Inverse Audio Off (default)
                                        right_inverse   <=  '0';
                                    when "01000011" =>                                  -- Right Inverse Audio On
                                        right_inverse   <=  '1';
                                    -- SMART CODES  #068, #069, #070
                                    when "01000100" =>                                  -- Internal Audio Preset #4 "Emphasis PSG Sound"
                                        null;                                           -- executed in swioports (until 6b)
                                    when "01000101" =>                                  -- Internal Audio Preset #5 "Emphasis SCC-I Sound"
                                        null;                                           -- executed in swioports (until 6b)
                                    when "01000110" =>                                  -- Internal Audio Preset #6 "Emphasis OPLL Sound"
                                        null;                                           -- executed in swioports (until 6b)
                                    -- SMART CODES  #071, #072, #073, #074, #075, #076, #077, #078, #079
                                    when "01000111" =>                                  -- Vertical Offset 16 (useful for Ark-A-Noah)
                                        OFFSET_Y        <=  "0010000";
                                    when "01001000" =>                                  -- Vertical Offset 17
                                        OFFSET_Y        <=  "0010001";
                                    when "01001001" =>                                  -- Vertical Offset 18
                                        OFFSET_Y        <=  "0010010";
                                    when "01001010" =>                                  -- Vertical Offset 19 (default)
                                        OFFSET_Y        <=  "0010011";
                                    when "01001011" =>                                  -- Vertical Offset 20
                                        OFFSET_Y        <=  "0010100";
                                    when "01001100" =>                                  -- Vertical Offset 21
                                        OFFSET_Y        <=  "0010101";
                                    when "01001101" =>                                  -- Vertical Offset 22
                                        OFFSET_Y        <=  "0010110";
                                    when "01001110" =>                                  -- Vertical Offset 23
                                        OFFSET_Y        <=  "0010111";
                                    when "01001111" =>                                  -- Vertical Offset 24 (useful for Space Manbow)
                                        OFFSET_Y        <=  "0011000";
                                    -- SMART CODES  #080, #081, #082, #083
                                    when "01010000" =>                                  -- VGA Scanlines None (default)
                                        vga_scanlines   <=  "00";
                                    when "01010001" =>                                  -- VGA Scanlines Light
                                        vga_scanlines   <=  "01";
                                    when "01010010" =>                                  -- VGA Scanlines Medium
                                        vga_scanlines   <=  "10";
                                    when "01010011" =>                                  -- VGA Scanlines Heavy
                                        vga_scanlines   <=  "11";
                                    -- SMART CODES  #084, #085
                                    when "01010100" | "01010101" =>                     -- Null Commands (deleted on this machine)
                                        null;
                                    -- SMART CODES  #086, #087
                                    when "01010110" | "01010111" =>                     -- Null Commands (deleted on this machine)
                                        null;
                                    -- SMART CODES  #088, #089
                                    when "01011000" =>                                  -- Extended MegaROM Reading Off (default for compatibility)
                                        xmr_ena         <=  '0';
                                    when "01011001" =>                                  -- Extended MegaROM Reading On (ASCII-8K/16K max size playable)
                                        xmr_ena         <=  '1';
                                    -- SMART CODES  #090, #091
                                    when "01011010" =>                                  -- Sprite Limit 4/8 (standard mode) (default)
                                        spMaxSpr        <=  '0';
                                    when "01011011" =>                                  -- Sprite Limit 8/8 (force MSX1 screens to use 8 sprites per line)
                                        spMaxSpr        <=  '1';
                                    -- SMART CODES  #092, #093
                                    when "01011100" =>                                  -- VGA Interlace Single Field (not affected by scanlines) (default)
                                        vga_int_field   <=  '0';
                                    when "01011101" =>                                  -- VGA Interlace Duplicate Field
                                        vga_int_field   <=  '1';
                                    -- SMART CODES  #094, #..., #125                    -- Free Group
                                    -- SMART CODE   #126
                                    when "01111110" =>                                  -- Null Command (deleted on this machine)
                                        null;
                                    -- SMART CODE   #127
                                    when "01111111" =>                                  -- Null Command (deleted on this machine)
                                        null;
                                    -- SMART CODE   #128
                                    when "10000000" =>                                  -- Null Command $80 (reserved) (useful for programming)
                                        null;
                                    -- SMART CODES  #129, #130
                                    when "10000001" =>                                  -- Legacy Output is assigned to VGA
                                        legacy_sel      <=  '0';
                                    when "10000010" =>                                  -- Legacy Output is assigned to VGA+ (default)
                                        legacy_sel      <=  '1';
                                    -- SMART CODES  #131, #132, #133, #134
                                    when "10000011" =>                                  -- Internal Slot1 Linear Off (default)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10000100" =>                                  -- Internal Slot1 Linear On (requires SCC-I preset)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10000101" =>                                  -- Internal Slot2 Linear Off (default)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10000110" =>                                  -- Internal Slot2 Linear On (requires SCC-I or ASCII-8K/16K preset)
                                        null;                                           -- executed in swioports (until 6b)
        --                          -- SMART CODES  #135, #136
        --                          when "10000111" | "10001000" =>                     -- Null Command (deleted on thid machine)
        --                              null;
                                    -- SMART CODES  #137, #138
                                    when "10001001" =>
                                        if( use_wifi_g )then
                                            portF2_ena      <=  '0';                    -- F2 Device Off (allows I/O access to PlaySoniq cartridge)
                                        else
                                            io41_id212_n    <=  "11111111";
                                        end if;
                                    when "10001010" =>
                                        if( use_wifi_g )then
                                            portF2_ena      <=  '1';                    -- F2 Device On (essential to execute ESP8266 BIOS) (default)
                                        else
                                            io41_id212_n    <=  "11111111";
                                        end if;
                                    -- SMART CODES  #139, #..., #143                    -- Reserved (Ducasp)
                                    -- SMART CODES  #144, #..., #175                    -- Free Group
                                    -- SMART CODES  #176, #177, #178, #179, #180, #181, #182, #183
                                    when "10110000" =>                                  -- Master Volume 0 (mute)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10110001" =>                                  -- Master Volume 1 (min)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10110010" =>                                  -- Master Volume 2
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10110011" =>                                  -- Master Volume 3
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10110100" =>                                  -- Master Volume 4 (middle)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10110101" =>                                  -- Master Volume 5
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10110110" =>                                  -- Master Volume 6
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10110111" =>                                  -- Master Volume 7 (max) (default)
                                        null;                                           -- executed in swioports (until 6b)
                                    -- SMART CODES  #194, #185, #186, #187, #188, #189, #190, #191
                                    when "10111000" =>                                  -- PSG Volume 0 (mute)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10111001" =>                                  -- PSG Volume 1 (min)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10111010" =>                                  -- PSG Volume 2
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10111011" =>                                  -- PSG Volume 3
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10111100" =>                                  -- PSG Volume 4 (middle) (default)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10111101" =>                                  -- PSG Volume 5
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10111110" =>                                  -- PSG Volume 6
                                        null;                                           -- executed in swioports (until 6b)
                                    when "10111111" =>                                  -- PSG Volume 7 (max)
                                        null;                                           -- executed in swioports (until 6b)
                                    -- SMART CODES  #192, #193, #194, #195, #196, #197, #198, #199
                                    when "11000000" =>                                  -- SCC-I Volume 0 (mute)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11000001" =>                                  -- SCC-I Volume 1 (min)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11000010" =>                                  -- SCC-I Volume 2
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11000011" =>                                  -- SCC-I Volume 3
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11000100" =>                                  -- SCC-I Volume 4 (middle) (default)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11000101" =>                                  -- SCC-I Volume 5
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11000110" =>                                  -- SCC-I Volume 6
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11000111" =>                                  -- SCC-I Volume 7 (max)
                                        null;                                           -- executed in swioports (until 6b)
                                    -- SMART CODES  #200, #201, #202, #203, #204, #205, #206, #207
                                    when "11001000" =>                                  -- OPLL Volume 0 (mute)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11001001" =>                                  -- OPLL Volume 1 (min)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11001010" =>                                  -- OPLL Volume 2
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11001011" =>                                  -- OPLL Volume 3
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11001100" =>                                  -- OPLL Volume 4 (middle) (default)
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11001101" =>                                  -- OPLL Volume 5
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11001110" =>                                  -- OPLL Volume 6
                                        null;                                           -- executed in swioports (until 6b)
                                    when "11001111" =>                                  -- OPLL Volume 7 (max)
                                        null;                                           -- executed in swioports (until 6b)
                                    -- SMART CODES  #208, #209, #210
                                    when "11010000" =>                                  -- Force 60Hz       A:\>SETSMART -D0
                                        ntsc_pal_type   <=  '0';
                                        forced_v_mode   <=  '0';
                                    when "11010001" =>                                  -- NTSC/PAL Auto    is bound by Control Register 9 (default)
                                        ntsc_pal_type   <=  '1';
                                    when "11010010" =>                                  -- Force 50Hz       A:\>SETSMART -D2
                                        ntsc_pal_type   <=  '0';
                                        forced_v_mode   <=  '1';
                                    -- SMART CODE   #211
                                    when "11010011" =>                                  -- Restore Default Keyboard Layout
                                        swioKmap        <=  '1';
                                    -- SMART CODE   #212
                                    when "11010100" =>                                  -- Null Command $D4 (reserved)
                                        null;
                                    -- SMART CODE   #213
                                    when "11010101" =>                                  -- Restore Default Turbo Modes
                                        io41_id008_clk_i  <=  DipTurboClk;
                                    -- SMART CODES  #214, #215
                                    when "11010110" =>                                  -- Centering YJK Modes/R25 Mask Off (default)
                                        centerYJK_R25_n <=  '1';
                                    when "11010111" =>                                  -- Centering YJK Modes/R25 Mask On
                                        centerYJK_R25_n <=  '0';
                                    -- SMART CODES  #216, #..., #247                    -- Free Group
                                    -- SMART CODE   #248
                                    when "11111000" =>                                  -- Null Command (deleted this machine)
                                        null;
                                    -- SMART CODE   #249, #250
                                    when "11111001" | "11111010" =>                     -- Null Command (deleted this machine)
                                        null;
                                    -- SMART CODES  #251, #252, #253, #254
                                    when "11111011" =>                                  -- Null Command (deleted this machine)
                                        null;
                                    when "11111100" | "11111101" | "11111110" =>        -- Null Command (deleted this machine)
                                        null;
                                    -- SMART CODE   #255
                                    when "11111111" =>                                  -- Restore All Defaults + Reserve Default Mapper & MegaSD
                                        io43_id212              <=  "00000000";
                                        io44_id212              <=  "00000000";
                                        io41_id008_clk_i          <=  DipTurboClk;
                                        swioKmap                <=  '1';
                                        LightsMode              <=  '0';
                                        Blink_ena               <=  '1';
                                        pseudoStereo            <=  '0';
                                        ntsc_pal_type           <=  '1';
                                        forced_v_mode           <=  '0';
                                        right_inverse           <=  '0';
                                        centerYJK_R25_n         <=  '1';
                                        legacy_sel              <=  '1';
                                        vga_scanlines           <=  "00";
                                        xmr_ena                 <=  '0';
                                        OFFSET_Y                <=  "0010011";
                                        spMaxSpr                <=  '0';
                                        vga_int_field           <=  '0';
                                        if( use_wifi_g )then
                                            portF2_ena          <=  '1';
                                        else
                                            portF2_ena          <=  '0';
                                        end if;
                                        if( ff_ldbios_n = '0' )then                     -- Safe Mode [Reserved for IPL-ROM]
                                            Mapper_ack          <=  ff_dip_req(6);
                                            MegaSD_ack          <=  ff_dip_req(7);
                                            safe_mode           <=  '1';
                                        end if;
                                    -- NULL CODES
                                    when others     =>
                                        io41_id212_n    <=  "11111111";                 -- Not available
                                end case;
                            -- Port $42 ID212 [Virtual DIP-SW] : clock part only (the rest is executed in swioports)
                            when "010" =>
                                if( ctl_data(0) = '0' )then                                  -- Virtual DIP-SW1 On  is the Turbo clock
                                    io41_id008_clk_i <=  DIP_TURBO_CLK;
                                else                                                    -- Virtual DIP-SW1 Off is 3.58MHz
                                    io41_id008_clk_i <=  "11";
                                end if;
                            -- Port $43 ID212 [Lock Mask] (read/write_n)
                            when "011" =>
                                io43_id212      <=  not ctl_data;
                            -- Port $44 ID212 [Green Leds Mask] (read/write_n)
                            when "100" =>
                                io44_id212      <=  not ctl_data;
                            -- Ports $45/$46 are executed in swioports (until 6b)
                            when others =>
                                null;
                        end case;
                    end if;
                end if;
            end if;
        end if;
    end process;

end RTL;
