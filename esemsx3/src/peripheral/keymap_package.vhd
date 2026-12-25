--
-- keymap_package
--
-- Build-time configuration of the built-in keyboard layout mechanism.
-- use_fpga_pin17 selects whether the layout-detect signal on FPGA pin 17
-- (brought in from the keyboard board) is used: on machines without that
-- modification there is no signal to use, so the mechanism is disabled
-- here and the keyboard layout follows the DIP switch as usual.
-- blt_key_layout is the layout forced for the built-in keyboard while
-- the pin 17 signal is active.
--
-- The OneChipBook variant of this file (keymap_package.vhd.onechipbook12)
-- enables the mechanism; it is swapped in by '1_swap.cmd' together with
-- emsx_top.
--

library ieee;
    use ieee.std_logic_1164.all;

package keymap_package is

    constant use_fpga_pin17     : std_logic := '0';
    constant blt_key_layout     : std_logic := '1';

end keymap_package;
