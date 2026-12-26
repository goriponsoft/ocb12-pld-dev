; ==============================================================================
;   IPL-ROM v3.00 for OCM-PLD v3.9.1 or later
; ------------------------------------------------------------------------------
;   Initial Program Loader for Cyclone & EPCS (Altera)
;   Revision 3.00
;
; Copyright (c) 2021-2025 Takayuki Hara
; All rights reserved.
;
; Redistribution and use of this source code or any derivative works, are
; permitted provided that the following conditions are met:
;
; 1. Redistributions of source code must retain the above copyright notice,
;	 this list of conditions and the following disclaimer.
; 2. Redistributions in binary form must reproduce the above copyright
;	 notice, this list of conditions and the following disclaimer in the
;	 documentation and/or other materials provided with the distribution.
; 3. Redistributions may not be sold, nor may they be used in a commercial
;	 product or activity without specific prior written permission.
;
; THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
; "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED
; TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR
; PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR
; CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
; EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
; PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS;
; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
; WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR
; OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF
; ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
; ------------------------------------------------------------------------------
; IPL-ROM Revision 2.00 for 512 KB unpacked with Dual-EPBIOS support
; EPCS16 [or higher] start adr 100000h - Optimized by KdL 2020.01.09
;
; Coded in TASM80 v3.2ud w/ TWZ'CA3 for OCM-PLD Pack v3.4 or later
; TASM is at https://www.ticalc.org
;
; SDHC support by Yuukun-OKEI, thanks to MAX
; ------------------------------------------------------------------------------
; History:
;   2022/Oct/22nd  v3.00  t.hara  Overall revision.  Coded in ZMA v1.0.15
;   2024/Jan/21st         KdL     Added C-BIOS support and other features.
;   2025/Jan/20th         KdL     Added smart profile management routine.
; ==============================================================================

; ------------------------------------------------------------------------------
;   OneChipBook-12 variant for OCB12-PLD:
;   The SDRAM content survives a power-off for a long time on this
;   machine, so a BIOS image left in ESE-RAM cannot be trusted to
;   match the SD card. This variant therefore skips the "AB" mark
;   check and loads the BIOS set from scratch at every start.
;   Everything else is identical to hex_iplrom_304k_rev300.asm.
; ------------------------------------------------------------------------------

; --------------------------------------------------------------------
;	EPBIOS address
; --------------------------------------------------------------------
epcs_bios1_start_address				:= 0x34000 >> 9

; --------------------------------------------------------------------
;	HEX-file location
; --------------------------------------------------------------------
destination_address						:= 0xB400		; B400h~BFFFh, 3072 bytes

; --------------------------------------------------------------------
;	MegaSD Information
; --------------------------------------------------------------------
megasd_sd_register						:= 0x4000		; Command register for read/write access of SD/SDHC/MMC/EPCS Controller (4000h-57FFh)
megasd_mode_register					:= 0x5800		; Mode register for write access of SD/SDHC/MMC/EPCS Controller (5800h-5FFFh)
megasd_status_register					:= 0x5800		; status register for read access of SD/SDHC/MMC/EPCS Controller (5800h-5BFFh)
megasd_last_data_register				:= 0x5C00		; last data register for read access of SD/SDHC/MMC/EPCS Controller (5C00h-5FFFh)

eseram8k_bank0							:= 0x6000		; 4000h~5FFFh bank selector
eseram8k_bank1							:= 0x6800		; 6000h~7FFFh bank selector
eseram8k_bank2							:= 0x7000		; 8000h~9FFFh bank selector
eseram8k_bank3							:= 0x7800		; A000h~BFFFh bank selector

; --------------------------------------------------------------------
;	I/O
; --------------------------------------------------------------------
primary_slot_register					:= 0xA8

; --------------------------------------------------------------------
;	Expanded I/O
; --------------------------------------------------------------------
exp_io_vendor_id_port					:= 0x40			; Vendor ID register for Expanded I/O

; --------------------------------------------------------------------
;	Work area
; --------------------------------------------------------------------
buffer									:= 0xC000		; read buffer (!! Expect the lower 8 bits to be 0 !!)
fat_buffer								:= 0xC200		; read buffer for FAT entry
dram_code_address						:= 0xF000		; program code address on DRAM (!! Expect the lower 8 bits to be 0 !!)

; --------------------------------------------------------------------
			org			dram_code_address
begin_of_code:											; !!!! Address 0xB400 and ROM !!!!

			di
;			ld			a, 0x40							; commented out if handled by the preloader
;			ld			[eseram8k_bank0], a				; BANK 40h
;			ld			a, [megasd_status_register]
			rrca										; Is the activation this time PowerOnReset?
			jr			nc, not_power_on_reset
			ld			[bios_updating], a				; Delete the bios_updating flag
not_power_on_reset:

self_copy::
			ld			sp, 0xFFFF
			ld			bc, end_of_code - init_stack
			ld			de, init_stack
			ld			hl, init_stack - begin_of_code + destination_address		; HL = B417h
			push		de
			ldir
			ret											; jump to PAGE3

; --------------------------------------------------------------------
init_stack::
			include		"../subroutine/ocm_iplrom_vdp.asm"


			call		sd_initialize

check_already_loaded::
			; No quick boot on OneChipBook-12: the BIOS set is always
			; loaded from scratch (see the note at the top of this file).
			; The bios_updating flag is not tested here. The flag byte
			; sits in SDRAM, whose content survives a power-off on this
			; machine, and the flag is cleared at IPL start only on a
			; PowerOnReset, which a surviving FPGA configuration does
			; not produce: once set, the flag would force EPBIOS boots
			; forever. An interrupted load needs no guard here, because
			; every start loads from scratch anyway, and a failed SD
			; load still falls back to EPBIOS below.
			jr			force_bios_load_from_sdcard

force_bios_load_from_sdcard::
			call		load_from_sdcard				; load BIOS from SD card
force_bios_load_from_epbios::
			call		load_from_epcs					; load BIOS from EPCS serial ROM

			ld			a, ICON_ERROR
stop_with_error::
			call		vdp_put_icon
			ld			[bios_updating], a				; Delete the bios_updating flag
			halt										; stop

; --------------------------------------------------------------------
;	[C][C][B][B][B][B][B][B]
epbios_image_table::
			db			4								; MEGASDHC 4BANK
			db			4 | 0b10000000					; Fill 0x00
			db			7								; MAIN-ROM, XBASIC2, MSX-MUSIC, SUB-ROM, KANJI
			db			0b01000000						; Fill 0xFF or 0xC9
			db			8								; JIS1-KANJI
			db			0xFE							; END MARK

sdbios_image_table::
			db			32								; ALL
			db			0xFF							; END MARK

; --------------------------------------------------------------------
			include		"../subroutine/ocm_iplrom_serial_rom.asm"
			include		"../subroutine/ocm_iplrom_fat_driver.asm"
			include		"../subroutine/ocm_iplrom_serial_rom_304k.asm"		; Assuming load_bios is immediately next.
			include		"../subroutine/ocm_iplrom_load_bios.asm"
			include		"../subroutine/ocm_iplrom_sd_driver.asm"
			include		"../subroutine/ocm_iplrom_vdp_standard_icon_single_epbios.asm"
end_of_code:
	remain_fat_sectors	:= $							; 2 bytes
	root_entries		:= $ + 2						; 3 bytes
	data_area			:= $ + 5						; 3 bytes
	bank_id				:= $ + 8						; 1 byte
	bios_updating		:= $ + 9						; 1 byte	0xD4: Updating now, the others: Not loaded
	animation_id		:= $ + 10						; 3 bytes

			if (end_of_code - begin_of_code) > (3072 - 128)	; the last 128 bytes of the IPL-ROM area are reserved
				error "The size is too BIG. (" + (end_of_code - begin_of_code) + "byte)"
			else
				message "Size is not a problem. (" + (end_of_code - begin_of_code) + "byte)"
			endif
