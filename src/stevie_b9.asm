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
* File: stevie_b9.asm
*
* Bank 9 "Q"
* File-history and favorites pickers (moved from bank 3 for headroom)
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
* BANK 9
********|*****|*********************|**************************
bankid  equ   bank9.rom             ; Set bank identifier to current bank
        aorg  >6000
        save  >6000,>8000           ; Save bank
***************************************************************
* Step 1: Satisfy assembler, must know relocated code
********|*****|*********************|**************************
        aorg  >2000                 ; Relocate to >2000
        copy  "runlib.asm"
        copy  "ram.resident.asm"
        aorg  >b000
        copy  "data.dialogs.asm"   ; Relocate to >b000 (labels only; the
                                   ; runtime copy lives in SAMS #2/#3)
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
        ;------------------------------------------------------
        ; Extended boot stub
        ; Entered from bank 0's trampoline with r11 = runlib RAM address.
        ; Once the resident expansion region (future code, xorg >3E70)
        ; exists it gets copied into the RAM window here. It is empty
        ; today, so hand straight back to runlib. A future copy would use
        ; r0-r2 only, preserving r11.
        ;------------------------------------------------------
        b     *r11                  ; Hand off to runlib (RAM)
        ;-----------------------------------------------------------------------
        ; Dialog pickers - moved from bank 3 to relieve it (4880/6080
        ; overflow; see docs/devs/function-bank-overview.md playbook)
        ;-----------------------------------------------------------------------
        copy  "dialog.hist.asm"         ; Dialog "Recent files"
        copy  "dialog.fav.asm"          ; Dialog "Favorites"
        copy  "dialog.loadbuf.fields.asm" ; Open-into-buffer prompt fields (WIP stage-2b)
        copy  "dialog.loadbuf.panel.asm"  ; Slot panel above the prompt's pane (slot-panel lane)
        copy  "edk.act.cmdb.load.buf.asm" ; open-into-buffer prompt machinery (stage-2b WIP §6;
                                           ; moved from bank 8, ruling seq 33c)
        copy  "edk.act.quit.enter.asm"   ; quit-confirm dialog ENTER body (save-all/rescan/
                                           ; restore/retry re-raise; moved out of ceiling-bound
                                           ; bank 8, seq 33c precedent)
        ;-----------------------------------------------------------------------
        ; edk.act.save.all moved here from ceiling-bound bank 8 (seq 33c
        ; precedent): the FCTN+M action reports its result through the
        ; message-pane machinery in bank 6 (info.display via stub) and saves
        ; through the existing edb.file.saveall lean stub below.
        ;-----------------------------------------------------------------------
        copy  "edk.act.save.all.asm"   ; FCTN+M key action + result message
        copy  "edb.file.slottag.asm"   ; top-line slot tag "#N" (moved from bank 6:
                                       ; the message-pane cluster's room came out of
                                       ; bank 6's program segment; slottag is the
                                       ; cheapest cohesive mover - position-independent,
                                       ; single external caller via its own stub)
        ;-----------------------------------------------------------------------
        ; Cursor utilities - moved here from bank 6 (#160 sync overflow): the
        ; message-pane cluster plus the post-sync dev growth left bank 6 ending
        ; exactly on its >7f60 extension-island guard. The pair is self-contained
        ; (only calls RAM-resident mkslot/clslot/task.vdp.cursor) and no bank-6
        ; module calls it locally, so it re-homes here via main-table slots
        ; 14/15 (TRAP-padding reuse per the cfg.hist.save precedent).
        ;-----------------------------------------------------------------------
        copy  "pane.cursor.blink.asm"      ; Cursor blink
        copy  "pane.cursor.hide.asm"       ; Cursor hide
        ;-----------------------------------------------------------------------
        ; fb.get.nonblank - moved here from bank 8 (table-exhaustion reclaim lane):
        ; the orphan-reclaim scan overflowed bank 8's >7f88 guard by 20 B and the
        ; house rule relocates a small neighbor rather than overflows. The mover
        ; is the cheapest cohesive candidate: self-contained (only calls the
        ; RAM-resident fb.calc.pointer / edb.line.getlength2), no bank-8 module
        ; calls it locally, and its single consumer (the bank-1 keymap action
        ; edk.fb.mod) reaches it through the retargeted generated bank-1 stub.
        ; Re-homes via main-table slot 17 (TRAP-padding reuse per the
        ; cfg.hist.save precedent); bank-8 slot 23 stays TRAP for ladder
        ; stability (pane.cursor.blink/hide precedent).
        ;-----------------------------------------------------------------------
        copy  "fb.get.nonblank.asm"       ; Get column of first non-blank char (vec.17)
        ;-----------------------------------------------------------------------
        ; SAMS pool compaction (GC Phase 2) - bank 9 hosts it because banks 6/8
        ; are at/near their ceilings; pool primitives are reached through the
        ; bank-6 stubs minted for this module (registry: helper bank6 + alloc/
        ; free/allocg records), entered via bank-9 entry slot 16 (re-minted
        ; from slot 12 in the dev sync: the post-#160/#154-era canon claimed
        ; slots 12-15).
        ;-----------------------------------------------------------------------
        copy  "sams.gc.asm"             ; Full text+index compaction pass
        ;-----------------------------------------------------------------------
        ; Split-view engine (WIP-split-view.md S1) — bank 9 hosts it per the S0
        ; residency plan (§15.8): the only roomy stub-capable bank. The budget
        ; calculator FIRST tried the ram.resident chain (callable from any bank
        ; for free) and CRASHED THE BOOT there — mid-list AND tail-append alike
        ; (rom.farjump assert near >3148, measured twice at S1 stage 1): the
        ; resident window is frozen against new code tonight, so everything
        ; split-owned lives here instead. No vector slot / caller stub yet —
        ; registry wiring rides with the first external caller (stage 2,
        ; registry-last-commit strategy). Until then the module assembles local
        ; only; nothing calls it.
        ;-----------------------------------------------------------------------
        copy  "split.calc.budget.asm"   ; Per-pane text budgets (P1 derivation)
        copy  "split.engine.asm"        ; Engage / lens paint / identity strips
                                        ; (WIP S1 stage 2; faces: bank-1 stub
                                        ; split.engage slot 18, bank-8 stub
                                        ; split.paint slot 19)
        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bank9.asm" ; Bank specific stubs
        copy  "rom.stubs.bankx.asm" ; Stubs to include in all banks > 0
        ;-----------------------------------------------------------------------
        ; Program data
        ;-----------------------------------------------------------------------
        ; copy  "data.bank9.asm"    ; Data for bank 9
        ;-----------------------------------------------------------------------
        ; Bank full check
        ;-----------------------------------------------------------------------
        .ifge $, >7f88
              .error 'Aborted. Bank A cartridge program too large!'
        .endif
        ;-----------------------------------------------------------------------
        ;-----------------------------------------------------------------------
        ; Filename-scan machinery (moved from bank 4 - dump-flag reclaim: bank 4
        ; had 8 B spare and the fb.refresh markall dispatch needs ~16 B there).
        ; def.devices resolves through the resident chain (ram.resident.asm
        ; copies data.defaults.asm into every bank) - no data moves with this.
        ;-----------------------------------------------------------------------
        copy  "fb.scan.fname.asm"     ; Scan line for device & filename (vec.10)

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
        copy  "rom.vectors.bank9.asm"
                                    ; Vector table bank 9