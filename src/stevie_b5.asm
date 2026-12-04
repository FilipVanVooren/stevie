********************************************************************************
*   Stevie
*   Modern Programming Editor for the Texas Instruments TI-99/4a Home Computer.
*   Copyright (C) 2018-2026 / Filip van Vooren
*
*   This program is free software: you can redistribute it and/or modify
*   it under the terms of the GNU General Public License as published by
*   the Free Software Foundation, either version 3 of the License, or
*   (at your option) any later version.
*
*   This program is distributed in the hope that it will be useful,
*   but WITHOUT ANY WARRANTY; without even the implied warranty of
*   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
*   GNU General Public License for more details.
*
*   You should have received a copy of the GNU General Public License
*   along with this program.  If not, see <https://www.gnu.org/licenses/>.
********************************************************************************
* File: stevie_b5.asm
*
* Bank 5 "Jumbo"
* Methods delegated from banks 1 and 2
********************************************************************************
        copy  "buildinfo.asm"       ; "build/.buildinfo/buildinfo.asm"
        ;-----------------------------------------------------------------------
        ; Equates
        ;-----------------------------------------------------------------------          
        copy  "equ.rom.build.asm"   ; Cartridge build options
        copy  "equ.romseq.asm"      ; ROM bank order "non-inverted"
        copy  "equ.vdp.asm"         ; VDP configuration (F18a/9938/...)
        copy  "equ.asm"             ; Stevie main configuration
        copy  "equ.c99.asm"         ; Classic99 emulator configuration
        copy  "equ.tib.asm"         ; Equates related to TI Basic session
        copy  "equ.keys.asm"        ; Equates for keyboard mapping
        ;-----------------------------------------------------------------------
        ; Macros 
        ;-----------------------------------------------------------------------    
        copy  "macros/pushregs.mac" ; Push registers macro
        copy  "macros/popregs.mac"  ; Pop registers macro                
***************************************************************
* BANK 5
********|*****|*********************|**************************
bankid  equ   bank5.rom             ; Set bank identifier to current bank
        aorg  >6000
        save  >6000,>8000           ; Save bank
***************************************************************
* Step 1: Satisfy assembler, must know relocated code
********|*****|*********************|**************************
        aorg  >2000                 ; Relocate to >2000
        copy  "runlib.asm"
        copy  "ram.resident.asm"
        ;------------------------------------------------------
        ; Activate bank 1
        ;------------------------------------------------------
        clr   @bank1.rom            ; Activate bank 1 "James" ROM

        .ifeq device.fg99.mode.adv,1
        clr   @bank1.ram            ; Activate bank 1 "James" RAM
        .endif

        b     @kickstart.code2      ; Jump to entry routine
***************************************************************
* Step 2: Include main editor modules
********|*****|*********************|**************************
main:
        aorg  kickstart.code2       ; >6000
        bl    @cpu.crash            ; Should never get here
        ;-----------------------------------------------------------------------
        ; Logic for Editor Buffer
        ;-----------------------------------------------------------------------
        copy  "edb.clear.sams.asm"  ; Clear SAMS pages of editor buffer
        copy  "edb.line.del.asm"    ; Delete line
        copy  "edb.line.copy.asm"   ; Copy line
        copy  "edb.block.mark.asm"  ; Mark code block
        copy  "edb.block.clip.asm"  ; Save code block to clipboard
        copy  "edb.block.reset.asm" ; Reset markers
        copy  "edb.block.del.asm"   ; Delete code block
        copy  "edb.block.copy.asm"  ; Copy code block
        copy  "edb.block.match.asm" ; Check if within marked block
        copy  "edb.lock.asm"        ; Lock editor buffer
        copy  "edb.unlock.asm"      ; Unlock editor buffer    
        copy  "edb.find.asm"        ; Initialize for find function
        copy  "edb.find.search.asm" ; Find functionality
        copy  "edb.find.scan.asm"   ; Scan editor buffer for matches
        ;-----------------------------------------------------------------------
        ; Clock device support
        ;-----------------------------------------------------------------------                    
        copy  "pane.clock.time.asm" ; Read date/time from clock and display
        copy  "fm.clock.on.asm"     ; Turn clock reading/display on
        copy  "fm.clock.off.asm"    ; Turn clock reading/display off
        ;-----------------------------------------------------------------------
        ; Miscelaneous functions
        ;-----------------------------------------------------------------------         
        copy  "tv.flash.screen.asm" ; Flash screen for visual feedback
        ;-----------------------------------------------------------------------
        ; Settings file DSK1.STEVCFG
        ;-----------------------------------------------------------------------
        copy  "cfg.line.asm"        ; Work line for the settings file
        copy  "cfg.file.asm"        ; Open/close the settings file
        copy  "cfg.save.asm"        ; Save options to the settings file
        copy  "cfg.load.asm"        ; Load options from the settings file
        copy  "cfg.apply.asm"       ; Apply an option read from the settings file
        copy  "cfg.hist.asm"        ; History of the files loaded and saved
        copy  "edk.cmdb.cfg.save.asm" ; Action "Save options to settings file"
        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bank5.asm" ; Bank specific stubs
        copy  "rom.stubs.bankx.asm" ; Stubs to include in all banks
        ;-----------------------------------------------------------------------
        ; Program data
        ;-----------------------------------------------------------------------
        copy  "data.cfg.asm"        ; Settings file DSK1.STEVCFG definitions
        ;-----------------------------------------------------------------------
        ; Bank full check
        ;-----------------------------------------------------------------------
        .ifge $, >7f88
              .error 'Aborted. Bank 5 cartridge program too large!'
        .endif
        ;-----------------------------------------------------------------------
        ; Show ROM bank in CPU crash screen
        ;-----------------------------------------------------------------------
        copy  "rom.crash.asm"
        ;-----------------------------------------------------------------------
        ; Table for VDP modes
        ;-----------------------------------------------------------------------
        copy  "data.vdpmodes.asm"   ; Table for VDP modes        
        ;-----------------------------------------------------------------------
        ; Vector table
        ;-----------------------------------------------------------------------
        copy  "rom.vectors.bank5.asm"
                                    ; Vector table bank 5
