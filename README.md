# OCB12-PLD Firmware

_In-development unofficial MSX2+ firmware for OneChipBook-12 systems._
## Supported Devices

**1st Gen**
- OneChipBook-12 (a.k.a. MSXBOOK)
- 1chipMSX

**Note:** Similar modifications have been made to the source code for 1st Gen models other than OneChipBook-12 and 1chipMSX, but they have not been built or tested.
## About the automatic keymap switching feature

On the OneChipBook-12, the built-in keyboard and an external PS/2 keyboard share a single PS/2 input. The automatic keymap switching feature detects which of the two is in use: while the built-in keyboard is in use, its keymap is fixed, and only the external keyboard follows the keymap selected by the DIP switch (Kmap).

Using this feature requires a hardware modification that brings a signal from the keyboard board to FPGA pin 17, so the firmware can tell which keyboard is in use (for modification instructions, see "docs/hardware patches for OneChipBook-12.pdf").

The feature is configured by two constants in "keymap_package.vhd", which is referenced by both "emsx_top.vhd.onechipbook12" and "keymap.vhd":

- "use_fpga_pin17" enables the feature ('1') or disables it entirely ('0'). Use '0' for machines without the hardware modification, such as the 1chipMSX; the keymap then follows the DIP switch only. The "keymap_package.vhd.onechipbook12" variant, which "1_swap.cmd" swaps in together with "emsx_top.vhd.onechipbook12", sets it to '1'.
- "blt_key_layout" is the fixed layout of the built-in keyboard, applied as Kmap while the built-in keyboard is in use: '1' selects the "rom_int_cnv" table in "keymap.vhd", and '0' selects "rom_int_ntv".

Of the built-in keyboard tables in "keymap.vhd", only the US-JP keymap for the Japanese BIOS is set correctly by the author. If you use a BIOS or a built-in keyboard of another language, you will need to adjust the tables appropriately.
## License

Custom License - see [LICENSE](LICENSE) file for details.
