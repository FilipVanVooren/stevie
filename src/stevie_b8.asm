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
* File: stevie_b8.asm
*
* Bank 8 "Q"
* Keyboard autorepeat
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
* BANK 8
********|*****|*********************|**************************
bankid  equ   bank8.rom             ; Set bank identifier to current bank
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
        copy  "edk.key.repeat.asm"  ; Frame-paced keyboard autorepeat
        copy  "edb.table.asm"       ; FCB table - per-file editor state (slots 2-5)
        copy  "edb.file.open.asm"    ; Open prep: dedupe/Q4/slot claim
        copy  "edb.file.carve.asm"   ; Shared carve tail: corridor, windows, fails
        copy  "edb.file.lookup.asm"  ; FCB name utilities (eqname/find/name)
        copy  "edb.file.ixrun.asm"   ; Index-run lifecycle: ensure/move/free
        copy  "edb.file.ixreloc.asm" ; Index-run relocation (§23)
        copy  "edb.file.bitmap.asm"  ; Bitmap derivation + hard/soft marks
        copy  "edb.file.switch.asm"  ; activate + reseed + mirror refreshers
        copy  "edb.file.loaddone.asm"; Load epilogue: winrestore + rebuild
        copy  "edb.file.close.asm"   ; close + flushrow
        copy  "edb.file.dirty.asm"   ; slotsDirty + dirty.list message builder
        copy  "edb.file.bufinfo.asm" ; bufrow/showfooter/name dialog formatting
        copy  "edb.file.saveall.asm" ; bulk-save core (FCTN+M)
        ; edk.act.save.all moved to bank 9 with the message-pane machinery it
        ; reports through (rebalancing playbook; seq 33c precedent) - the keymap
        ; reaches it through the retargeted bank-1 stub.
        copy  "edk.act.quit.key.asm" ; quit-confirm key routing
        copy  "edk.act.loadbuf.probe.asm" ; open-into-buffer pristine probe (stage-2b WIP §6)
        copy  "fm.delfile.guard.asm" ; refuse deleting an open file (Q3)
        ;------------------------------------------------------
        ; Editor keyboard actions - moved from bank 1 (the
        ; rebalancing playbook, function-bank-overview.md): bank 1
        ; sits at the ceiling and the multi-file buffer-list
        ; dialog needs keymap headroom. These two modules are
        ; referenced from the bank 1 keymap only, through the
        ; generated bank 1 stubs (bank 8 vec.14-18); their own
        ; cross-bank references get stubs below.
        ;------------------------------------------------------
        copy  "edk.fb.mov.word.asm"       ; Move previous / next word (vec.17-18)
        copy  "edk.fb.del.asm"            ; Delete characters or lines (vec.14-16)
        ;------------------------------------------------------
        ; fb.get.nonblank moved from bank 4 (same playbook): bank 4
        ; sits at the ceiling. Referenced from the bank 1 keymap
        ; actions only, through the generated bank 1 stubs (bank 8
        ; vec.23); its own cross-bank references get stubs here.
        ;------------------------------------------------------
        copy  "fb.get.nonblank.asm"       ; Get column of first non-blank char (vec.23)
        ;------------------------------------------------------
        ; Buffer access action - the Ctrl+digit chords (§3.8
        ; refinement): referenced from the bank 1 keymap through
        ; the generated bank 1 stubs (bank 8 vec.25); its own
        ; cross-bank references get stubs below.
        ;------------------------------------------------------
        copy  "edk.act.buf.jump.asm"     ; Jump to the numbered buffer (vec.25)
        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bank8.asm" ; Bank specific stubs
        copy  "rom.stubs.bankx.asm" ; Stubs to include in all banks > 0
        ;-----------------------------------------------------------------------
        ; Program data
        ;-----------------------------------------------------------------------
        ; copy  "data.bank8.asm"    ; Data for bank 8
        ;-----------------------------------------------------------------------
        ; Bank full check
        ;-----------------------------------------------------------------------
        .ifge $, >7f88
              .error 'Aborted. Bank 8 cartridge program too large!'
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
        copy  "rom.vectors.bank8.asm"
                                    ; Vector table bank 8
