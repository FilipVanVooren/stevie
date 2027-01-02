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
* File: stevie_bc.asm
*
* Bank C "Q"
* CMDB keyboard actions (wave-1 cmdb reorg S2: 23 of the 26 edk.cmdb.*
* handler modules moved here from bank 1; bank 1 reaches them through
* the vector stub layer. THREE residents-by-exception stay in bank 1:
* edk.cmdb.file.clip.asm (census miss, WIP-bank-reorg.md §10 addendum),
* edk.cmdb.file.load.asm (F-C nested-farjump ruling) and
* edk.cmdb.dialog.asm (proceed rerun-contract revert —
* delegations/f6-regression/ROOT-CAUSE-REPORT.md). WAVE-2 consolidation:
* edk.cmdb.fav.toggle.asm JOINED here from bank 2 (delegations/favtoggle-move/
* MOVABILITY.md; owner-proposed; recycled extvec.52 under the owner slot-policy
* clearance regime). Banks B and D remain reserved to extend A and C later.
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
* BANK C
********|*****|*********************|**************************
bankid  equ   bankc.rom             ; Set bank identifier to current bank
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
        ; Keyboard actions - Command Buffer
        ; (25 of 26 modules moved from bank 1 in the wave-1 cmdb reorg;
        ; edk.cmdb.file.clip.asm stays behind — WIP-bank-reorg.md §10.
        ; Keymap and other callers resolve the handler labels through the
        ; generated stubs)
        ;-----------------------------------------------------------------------
        copy  "edk.cmdb.mov.asm"          ; Actions for movement keys
        copy  "edk.cmdb.mod.asm"          ; Actions for modifier keys
        copy  "edk.cmdb.misc.asm"         ; Miscelanneous actions
        copy  "edk.cmdb.cfg.clip.asm"     ; Configure clipboard
        copy  "edk.cmdb.file.new.asm"     ; New file
        copy  "edk.cmdb.file.insert.asm"  ; Insert file
        copy  "edk.cmdb.file.append.asm"  ; Append file
        copy  "edk.cmdb.file.save.asm"    ; Save file
        copy  "edk.cmdb.file.print.asm"   ; Print file
        copy  "edk.cmdb.file.delete.asm"  ; Delete file
        copy  "edk.cmdb.file.dir.asm"     ; Drive/Directory listing
        copy  "edk.cmdb.file.run.asm"     ; Run program image (EA5)
        copy  "edk.cmdb.pick.prev.asm"    ; Pick previous file in catalog
        copy  "edk.cmdb.pick.next.asm"    ; Pick next file in catalog
        copy  "edk.cmdb.updir.asm"        ; Go up one directory level
        copy  "edk.cmdb.autoinsert.asm"   ; Auto insert toggle
        copy  "edk.cmdb.linelen.asm"      ; Line length display toggle
        copy  "edk.cmdb.goto.asm"         ; Goto line
        copy  "edk.cmdb.font.asm"         ; Set font
        copy  "edk.cmdb.clock.asm"        ; Show clock
        copy  "edk.cmdb.find.search.asm"  ; Search operation for find dialog
        copy  "edk.cmdb.lock.asm"         ; Lock editor buffer
        copy  "edk.cmdb.unlock.asm"       ; Unlock editor buffer
        ;-----------------------------------------------------------------------
        ; Keyboard actions - Command Buffer (wave-2 consolidation)
        ;-----------------------------------------------------------------------
        ; edk.cmdb.fav.toggle arrives FROM BANK 2 (owner proposal; study:
        ; delegations/favtoggle-move/MOVABILITY.md; verdict PROCEED-SOUND-
        ; WITH-RECYCLE-GATES). Call-form contract preserved verbatim
        ; (.pushregs/.popregs return discipline; keymap ^K inbound-only;
        ; deps cfg.fav.toggle b6 + fm.browse.fname.set b3 re-homed as
        ; caller-side stubs in rom.stubs.bankc via regeneration).
        copy  "edk.cmdb.fav.toggle.asm"   ; Flag file or directory as favorite
        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bankc.asm" ; Bank specific stubs
        copy  "rom.stubs.bankx.asm" ; Stubs to include in all banks > 0
        ;-----------------------------------------------------------------------
        ; Program data
        ;-----------------------------------------------------------------------
        ; copy  "data.bankc.asm"    ; Data for bank C
        ;-----------------------------------------------------------------------
        ; Bank full check
        ;-----------------------------------------------------------------------
        .ifge $, >7f60
              .error 'Aborted. Bank C cartridge program too large!'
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
        copy  "rom.vectors.bankc.asm"
                                    ; Vector table bank C
