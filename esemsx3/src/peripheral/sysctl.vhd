--
-- sysctl.vhd
--   System control registers (split from swioports.vhd in OCB12-PLD step 6a)
--   The write decode stays in swioports.vhd; this module owns the state
--   Step 7b: the ID 212 write paths (Smart Commands and the $42-$46 port
--   writes) were removed with the ID 212 device; the only port write left
--   is the $41 ID008 clock write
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
        disp_init_dip_g : boolean := false    -- Display mode power-on initial: true = DIP-SW2/3 (Video Output) selection, false = fixed VGA
    );
    port(
        clk21m          : in    std_logic;
        reset           : in    std_logic;
        power_on_reset  : in    std_logic;

        ff_dip_req      : in    std_logic_vector(  7 downto 0 );            -- DIP-SW states/reqs

        ctl_wstb        : in    std_logic;                                  -- Write bus from swioports: strobe
        ctl_port        : in    std_logic_vector(  2 downto 0 );            -- Write bus from swioports: port code (only 000=$41 ID008 is generated)
        ctl_data        : in    std_logic_vector(  7 downto 0 );            -- Write bus from swioports: data (dbo)

        Scro            : in    std_logic;
        ff_Scro         : in    std_logic;
        Reso            : in    std_logic;
        ff_Reso         : in    std_logic;
        FKeys           : in    std_logic_vector(  7 downto 0 );
        vFKeys          : in    std_logic_vector(  7 downto 0 );
        full_reset_comb : in    std_logic;                                  -- Full Reset combination

        display_mode_req : out   std_logic_vector(  1 downto 0 );

        PsgVol          : out   std_logic_vector(  2 downto 0 );            -- PSG Volume
        MstrVol         : out   std_logic_vector(  2 downto 0 );            -- Master Volume
        OpllVol         : out   std_logic_vector(  2 downto 0 );            -- OPLL Volume
        SccVol          : out   std_logic_vector(  2 downto 0 );            -- SCC-I Volume

        io41_id008_clk  : out   std_logic_vector(  1 downto 0 );            -- $41 ID008 clock select   :   "11"=3.58MHz, "10"=5.37MHz, "01"=7.16MHz, "00"=10.74MHz
        Turbo_sta       : out   std_logic;                                  -- Turbo clock state        :   0=3.58MHz, 1=Faster clock is selected
        swioKmap        : out   std_logic;                                  -- Keyboard layout selector
        swioCmt         : out   std_logic;                                  -- CMT enabler              :   This toggle is used for the Internal OPL3 on SM-X, SX-2 and SX-E

        LevCtrl         : out   std_logic_vector(  2 downto 0 );            -- Volume and high-speed level
        GreenLvEna      : out   std_logic;

        swioRESET_n     : out   std_logic;                                  -- Reset Pulse

        Mapper_ack      : out   std_logic;                                  -- Current Mapper state
        MegaSD_ack      : out   std_logic                                   -- Current MegaSD state
    );
end sysctl;

architecture RTL of sysctl is

    signal  io41_id008_clk_i : std_logic_vector(  1 downto 0 );             -- internal copy of io41_id008_clk (read by Turbo_sta)
    signal  DipTurboClk     : std_logic_vector(  1 downto 0 );              -- Boot time clock          :   DIP_TURBO_CLK if DIP-SW1 is On, 3.58MHz if Off

    signal  display_mode_req_i : std_logic_vector(  1 downto 0 );           -- internal copy of display_mode_req (read by the PRTSCR selector)
    signal  PsgVol_i        : std_logic_vector(  2 downto 0 );              -- internal copy of PsgVol (read by the volume keys)
    signal  MstrVol_i       : std_logic_vector(  2 downto 0 );              -- internal copy of MstrVol (read by the volume keys)
    signal  OpllVol_i       : std_logic_vector(  2 downto 0 );              -- internal copy of OpllVol (read by the volume keys)
    signal  SccVol_i        : std_logic_vector(  2 downto 0 );              -- internal copy of SccVol (read by the volume keys)
    signal  swioCmt_i       : std_logic;                                    -- internal copy of swioCmt (read by the SCRLK toggle)
    signal  Turbo_sta_i     : std_logic;                                    -- internal copy of Turbo_sta

    -- CPU clock selected by DIP-SW1 (Turbo) at Cold Reset                  -- "11"=3.58MHz, "10"=5.37MHz, "01"=7.16MHz, "00"=10.74MHz
    constant DIP_TURBO_CLK : std_logic_vector(  1 downto 0 ) :=    "00";    -- 10.74MHz (confirmed on real hardware)

begin

    io41_id008_clk  <=  io41_id008_clk_i;
    display_mode_req <=  display_mode_req_i;
    PsgVol          <=  PsgVol_i;
    MstrVol         <=  MstrVol_i;
    OpllVol         <=  OpllVol_i;
    SccVol          <=  SccVol_i;
    swioCmt         <=  swioCmt_i;
    Turbo_sta       <=  Turbo_sta_i;
    swioKmap        <=  ff_dip_req(3);      -- Keyboard Layout is the DIP-SW4 selection ('0' = Japanese-106 / '1' = English-101)

    Turbo_sta_i <=  '0' when( io41_id008_clk_i = "11" )else '1';              -- '1' on any clock faster than 3.58MHz
    DipTurboClk <=  DIP_TURBO_CLK when( ff_dip_req(0) = '1' )else "11";     -- DIP-SW1 sets the boot time clock only

    process( power_on_reset, clk21m )
    begin
        if( power_on_reset = '0' )then
            if( disp_init_dip_g )then
                display_mode_req_i <=  ff_dip_req(2 downto 1);    -- Display mode is the DIP-SW2/3 (Video Output) selection
            else
                display_mode_req_i <=  "01";                      -- Display mode is fixed to VGA
            end if;
        elsif( clk21m'event and clk21m = '1' )then
            if( reset = '1' )then

                -- Cold Reset
                swioRESET_n     <=  '1';                    -- End of Reset pulse
                Mapper_ack      <=  ff_dip_req(6);      -- Prevent system crash using DIP-SW7
                MegaSD_ack      <=  ff_dip_req(7);      -- Prevent system crash using DIP-SW8
                io41_id008_clk_i <=  DipTurboClk;       -- CPU Clock is set by DIP-SW1 (Turbo)
                PsgVol_i        <=  "100";              -- Default PSG Volume
                MstrVol_i       <=  "000";              -- Default Master Volume
                OpllVol_i       <=  "100";              -- Default OPLL Volume
                SccVol_i        <=  "100";              -- Default SCC-I Volume
                swioCmt_i       <=  '0';                -- CMT is Off

            else
                -- in assignment: 'Green Level Enabler'
                GreenLvEna  <=  '0';
                -- in assignment: 'Toggle Keys' (keyboard)
                if( Fkeys(7) = '0' )then                                    -- SHIFT key    is  Off
                    if( Fkeys(5 downto 4) /= vFKeys(5 downto 4) )then
                        GreenLvEna  <=  '1';
                        LevCtrl <= "111";
                    end if;
                    if( Fkeys(4) /= vFkeys(4) )then                     -- PGDOWN       is  Master Volume Down
                        if( MstrVol_i /= "111" )then
                            LevCtrl <= not (MstrVol_i + 1);
                            MstrVol_i <= MstrVol_i + 1;
                        else
                            LevCtrl <= "000";
                        end if;
                    end if;
                    if( Fkeys(5) /= vFkeys(5) )then                     -- PGUP         is  Master Volume Up
                        if( MstrVol_i /= "000" )then
                            LevCtrl <= not (MstrVol_i - 1);
                            MstrVol_i <= MstrVol_i - 1;
                        end if;
                    end if;
                    -- F12 is not assigned : the CPU clock is set by DIP-SW1 at boot time and by the $41 ID008 write
                    if( ff_Reso /= Reso )then                           -- PRTSCR       is  DISPLAY selector (next)
                        case display_mode_req_i(1 downto 0) is
                            when "00"   =>  display_mode_req_i(1)         <=  '1';    --  Y/C     to  RGB
                            when "10"   =>  display_mode_req_i(1 downto 0)  <=  "01";   --  RGB     to  VGA
                            when "01"   =>  display_mode_req_i(1)         <=  '1';    --  VGA     to  VGA+
                            when "11"   =>  display_mode_req_i(1 downto 0)  <=  "00";   --  VGA+    to  Y/C
                        end case;
                    end if;
                    if( Fkeys(3 downto 1) /= vFKeys(3 downto 1) )then
                        GreenLvEna  <=  '1';
                        LevCtrl     <=  "111";
                    end if;
                    if( Fkeys(1) /= vFKeys(1) )then                     -- F11          is  OPLL Volume Up
                        if( OpllVol_i /= "111" )then
                            LevCtrl <= OpllVol_i + 1;
                            OpllVol_i <= OpllVol_i + 1;
                        end if;
                    end if;
                    if( Fkeys(2) /= vFKeys(2) )then                     -- F10          is  SCC-I Volume Up
                        if( SccVol_i /= "111" )then
                            LevCtrl <= SccVol_i + 1;
                            SccVol_i  <= SccVol_i + 1;
                        end if;
                    end if;
                    if( Fkeys(3) /= vFKeys(3) )then                     -- F9           is  PSG Volume Up
                        if( PsgVol_i /= "111" )then
                            LevCtrl <= PsgVol_i + 1;
                            PsgVol_i  <= PsgVol_i + 1;
                        end if;
                    end if;
                    if( ff_Scro /= Scro )then                           -- SCRLK        is  CMT toggle
                        swioCmt_i   <= not swioCmt_i;
                    end if;
                else                                                        -- SHIFT key    is  On (held down)
                    if( Fkeys(5 downto 4) /= vFKeys(5 downto 4) )then
                        GreenLvEna  <=  '1';
                        LevCtrl <= "111";
                    end if;
                    if( Fkeys(4) /= vFkeys(4) )then                     -- SHIFT+PGDOWN is  Master Volume from max to middle, min or mute
                        if( MstrVol_i < "011" )then
                            LevCtrl <= "100";
                            MstrVol_i <= "011";
                        elsif( MstrVol_i < "110" )then
                            LevCtrl <= "001";
                            MstrVol_i <= "110";
                        else
                            LevCtrl <= "000";
                            MstrVol_i <= "111";
                        end if;
                    end if;
                    if( Fkeys(5) /= vFkeys(5) )then                     -- SHIFT+PGUP   is  Master Volume from mute to min, middle or max
                        if( MstrVol_i > "110" )then
                            LevCtrl <= "001";
                            MstrVol_i <= "110";
                        elsif( MstrVol_i > "011" )then
                            LevCtrl <= "100";
                            MstrVol_i <= "011";
                        else
                            MstrVol_i <= "000";
                        end if;
                    end if;
                    if( ff_Reso /= Reso )then                           -- SHIFT+PRTSCR is  DISPLAY selector (previous)
                        case display_mode_req_i(1 downto 0) is
                            when "11"   =>  display_mode_req_i(1)         <=  '0';    --  VGA+    to  VGA
                            when "01"   =>  display_mode_req_i(1 downto 0)  <=  "10";   --  VGA     to  RGB
                            when "10"   =>  display_mode_req_i(1)         <=  '0';    --  RGB     to  Y/C
                            when "00"   =>  display_mode_req_i(1 downto 0)  <=  "11";   --  Y/C     to  VGA+
                        end case;
                    end if;
                    if( Fkeys(3 downto 1) /= vFKeys(3 downto 1) )then
                        GreenLvEna  <=  '1';
                        LevCtrl     <=  "000";
                    end if;
                    if( Fkeys(1) /= vFKeys(1) )then                     -- SHIFT+F11    is  OPLL Volume Down
                        if( OpllVol_i /= "000" )then
                            LevCtrl <= OpllVol_i - 1;
                            OpllVol_i <= OpllVol_i - 1;
                        end if;
                    end if;
                    if( Fkeys(2) /= vFKeys(2) )then                     -- SHIFT+F10    is  SCC-I Volume Down
                        if( SccVol_i /= "000" )then
                            LevCtrl <= SccVol_i - 1;
                            SccVol_i  <= SccVol_i - 1;
                        end if;
                    end if;
                    if( Fkeys(3) /= vFKeys(3) )then                     -- SHIFT+F9     is  PSG Volume Down
                        if( PsgVol_i /= "000" )then
                            LevCtrl <= PsgVol_i - 1;
                            PsgVol_i  <= PsgVol_i - 1;
                        end if;
                    end if;
                end if;
                -- in assignment: 'Port writes' (the decode is done in swioports)
                if( ctl_wstb = '1' )then
                    case ctl_port is
                        -- Port $41 ID008 BIT[1-0] [CPU Clock select] (write_n only)
                        when "000" =>
                            io41_id008_clk_i <=  ctl_data(1 downto 0);              -- "11"=3.58MHz, "10"=5.37MHz, "01"=7.16MHz, "00"=10.74MHz
                        when others =>
                            null;
                    end case;
                end if;
                -- in assignment: 'Full Reset combination'
                if( full_reset_comb = '1' )then
                    swioRESET_n         <=  '0';
                end if;

            end if;
        end if;
    end process;

end RTL;
