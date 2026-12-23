--
-- swioports.vhd
--   Switched I/O ports ($40-$4F) MSX++ 1st Gen
--   Revision 12
--
-- OCB12-PLD step 7b: the ID 212 device was removed. This module is now
-- the Expanded I/O bus front-end ($40 ID selection, $40-$4F read mux and
-- write strobe distribution); only the ID 008 device is implemented.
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

entity switched_io_ports is
    port(
        clk21m          : in    std_logic;
        reset           : in    std_logic;
        req             : in    std_logic;
        ack             : out   std_logic;
        wrt             : in    std_logic;
        adr             : in    std_logic_vector( 15 downto 0 );
        dbi             : out   std_logic_vector(  7 downto 0 );
        dbo             : in    std_logic_vector(  7 downto 0 );

        io40_n          : inout std_logic_vector(  7 downto 0 );            -- ID Manufacturers/Devices :   $08 (008), $FF (255=null)

        io41_id008_clk  : in    std_logic_vector(  1 downto 0 );            -- $41 ID008 clock select   :   "11"=3.58MHz, "10"=5.37MHz, "01"=7.16MHz, "00"=10.74MHz

        ctl_wstb        : out   std_logic;                                  -- Write bus to sysctl: strobe
        ctl_port        : out   std_logic_vector(  2 downto 0 );            -- Write bus to sysctl: port code (see sysctl.vhd)
        ctl_data        : out   std_logic_vector(  7 downto 0 )             -- Write bus to sysctl: data (dbo)
    );
end switched_io_ports;

architecture RTL of switched_io_ports is

    signal  swio_ack        : std_logic;

begin
    -- out assignment: 'ports $40-$4F'
            -- $40 => read_n/write
    dbi <=  io40_n
                when( (adr(3 downto 0) = "0000") )else
            -- $41 ID008 for compatibility => bit7-2 : read_n only, bit1-0 : read_n/write_n
            "111110" & io41_id008_clk
                when( (adr(3 downto 0) = "0001") and (io40_n = "11110111") )else
            -- $43 ID008 for compatibility => read_n only
            "00000000"
                when( (adr(3 downto 0) = "0011") and (io40_n = "11110111") )else
            -- not available
            "11111111";

    ack <=  swio_ack;

    -- write bus to sysctl: the write decode is done here, the execution is done in sysctl
    ctl_wstb    <=  '1' when( req = '1' and wrt = '1' and (io40_n = "11110111") and (adr(3 downto 0) = "0001") )else
                    '0';
    ctl_port    <=  "000";             -- only the $41 ID008 write is distributed (the code field is kept for future Expanded I/O devices)
    ctl_data    <=  dbo;

    process( clk21m )
    begin
        if( clk21m'event and clk21m = '1' )then
            if( reset = '1' )then

--              io40_n          <=  "11111111";             -- The reset of Port $40 is managed by IPL-ROM

            else
                -- in assignment: 'Port $40 [ID Manufacturers/Devices]' (read_n/write)
                if( req = '1' and wrt = '1' and (adr(3 downto 0) = "0000") )then
                    case dbo is
                        when "00001000" =>  io40_n  <=  "11110111";         -- ID 008 => $08
                        when others     =>  io40_n  <=  "11111111";         -- invalid ID (the ID 212 device is not implemented)
                    end case;
                end if;
            end if;
        end if;
    end process;

    -- detection of main ack signal
    process( reset, clk21m )
    begin
        if( reset = '1' )then
            swio_ack    <= '0';
        elsif( clk21m'event and clk21m = '1' )then
            swio_ack    <= req;
        end if;
    end process;

end RTL;
