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
* File: stevie_b1.asm
*
* Bank 1 "James"
* Editor core
********************************************************************************
        copy  "buildinfo.asm"       ; "build/.buildinfo/buildinfo.asm"
        copy  "equ.rom.build.asm"   ; Cartridge build options
        copy  "equ.romseq.asm"      ; ROM bank order "non-inverted"
        ;-----------------------------------------------------------------------
        ; Equates
        ;-----------------------------------------------------------------------    
        copy  "equ.vdp.asm"         ; VDP configuration (F18a/9938/...)
        copy  "equ.asm"             ; Stevie main configuration
        copy  "equ.c99.asm"         ; Classic99 emulator configuration
        copy  "equ.keys.asm"        ; Equates for keyboard mapping
        ;-----------------------------------------------------------------------
        ; Macros 
        ;-----------------------------------------------------------------------    
        copy  "macros/pushregs.mac"  ; Push registers macro
        copy  "macros/popregs.mac"   ; Pop registers macro
        copy  "macros/pushparms.mac" ; Push parameters macro
        copy  "macros/popparms.mac"  ; Pop parameters macro
***************************************************************
* BANK 1
********|*****|*********************|**************************
bankid  equ   bank1.rom             ; Set bank identifier to current bank
        aorg  >6000
        save  >6000,>8000           ; Save bank
***************************************************************
* Step 1: Satisfy assembler, must know relocated code
********|*****|*********************|**************************
        aorg  >2000                 ; Relocate to >2000
        copy  "runlib.asm"
        copy  "ram.resident.asm"
        ;------------------------------------------------------
        ; Activate bank 1 and branch to  >6036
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
        b     @main.stevie          ; Start editor
        ;-----------------------------------------------------------------------
        ; Include files
        ;-----------------------------------------------------------------------
        copy  "main.asm"                  ; Main file (entrypoint)
        ;-----------------------------------------------------------------------
        ; Low-level modules
        ;-----------------------------------------------------------------------
        copy  "mem.sams.setup.asm"        ; SAMS memory setup for Stevie
        copy  "fb.hscroll.asm"           ; Horizontal scroll frame buffer
        ;-----------------------------------------------------------------------
        ; Keyboard actions
        ;-----------------------------------------------------------------------
        copy  "edk.key.hook.asm"          ; SP2 user hook: keyboard scanning
        copy  "edk.key.process.asm"       ; Process keyboard actions
        ;-----------------------------------------------------------------------
        ; Keyboard actions - Framebuffer (1)
        ;-----------------------------------------------------------------------
        copy  "edk.fb.mov.leftright.asm"  ; Move left / right / home / end
        copy  "edk.fb.mov.hscroll.asm"    ; Scroll left / right
        copy  "edk.fb.mov.paging.asm"     ; Move page up / down
        copy  "edk.fb.mov.topbot.asm"     ; Move file top / bottom
        copy  "edk.fb.goto.asm"           ; Goto line in editor buffer
        copy  "edk.fb.ins.asm"            ; Insert characters or lines
        copy  "edk.fb.mod.asm"            ; Actions for modifier keys
        copy  "edk.fb.ruler.asm"          ; Toggle ruler on/off
        copy  "edk.fb.linenum.asm"        ; Toggle line numbers on/off
        copy  "edk.fb.misc.asm"           ; Miscelanneous actions
        copy  "edk.fb.file.load.asm"      ; Load file into editor
        copy  "edk.fb.block.asm"          ; Actions block move/copy/delete...
        copy  "edk.fb.tabs.asm"           ; tab-key related actions
        copy  "edk.fb.clip.asm"           ; Clipboard actions
        copy  "edk.fb.mov.match.asm"      ; Goto search matches
        copy  "edk.fb.find.reset.asm"     ; Reset results of find operation
        copy  "edk.fb.char.asm"           ; Process character
        ;-----------------------------------------------------------------------
        ; Keyboard actions - Command Buffer (wave-1 exception)
        ;-----------------------------------------------------------------------
        ; The 25 sibling edk.cmdb.* modules moved to bank C in the wave-1
        ; cmdb reorg; this leaf stays. Census miss cause + proof + slot
        ; ledger: WIP-bank-reorg.md §10 addendum. Its three colon-less alias
        ; labels (edk.act.cmdb.clip.1/2/3) are keymap-bound and the bank-C
        ; vector island has no free slots for them (54 externals vs 52);
        ; inbound is keymap-only, deps are common-lib routines + equates.
        copy  "edk.cmdb.file.clip.asm"    ; Copy clipboard to line
        ;-----------------------------------------------------------------------
        ; Keyboard actions - Command Buffer (wave-1 exception #2 - F-C ruling)
        ;-----------------------------------------------------------------------
        ; edk.cmdb.file.load RETURNS TO RESIDENT bank 1 per orchestrator ruling
        ; seq-37 OPTION F-C. Cause (BATTERY-RECEIPT.md section 15): its load.pick
        ; handler nests rom.farjump with a bankid return (data bank9.rom,vec.8,
        ; bankid) - the ONE such site among the moved cmdb modules (nesting
        ; census, section 15.3 item 6) - and the .via SP-repair shim-mediated
        ; entry is design-class unsound for nested-farjump consumers (static link
        ; verification + empirical bisect + exhaustive 4-corner constant matrix;
        ; crash at rom.farjump.bankswitch.failed2 on the return-path asserts).
        ; Resident placement restores the mechanics proven green at 7466c218
        ; byte-for-byte (placement-only law held both directions; every code ref
        ; to this module's labels is keymap data-word-bound in THIS bank).
        ; Precedent shape: cfg.clip above (WIP-bank-reorg.md section 10 addendum);
        ; cause differs - demonstrated nested-farjump unsoundness vs the earlier
        ; census-miss slot exhaustion. Vindicated coverage-limit disclosure:
        ; FLEET-REVIEW-PACKAGE item 7 (picker/directory/file-op runtime coverage
        ; had been "the uniformity argument + build gates" only).
        copy  "edk.cmdb.file.load.asm"    ; Open file (+ FCTN/B explicit picker raise)
        ;-----------------------------------------------------------------------
        ; Keyboard actions - Command Buffer (wave-1 exception #3 - proceed
        ; rerun contract; delegations/f6-regression/ROOT-CAUSE-REPORT.md)
        ;-----------------------------------------------------------------------
        ; edk.cmdb.dialog.asm RETURNS TO RESIDENT bank 1 per orchestrator ruling
        ; seq-49 OPTION A. Cause: proceed is the product's ONLY save-and-rerun
        ; handler - the bank-1 dispatcher stores the pending action as a bank-1
        ; address (edk.key.process.asm:166) and proceed re-executes it with a
        ; bare cross-bank `b *tmp0` (edk.cmdb.dialog.asm:35). From bank C that
        ; branch lands in the bank's zero-padding gap (measured target >74EC
        ; vs program end >6F76) -> silent residue (multifile.test.cjs:1417 red
        ; since the #192 merge; standalone pin tests/cases/unsaved-proceed
        ; .test.cjs committed ahead of this fix per pins-first). Resident
        ; placement restores the mechanics proven green pre-move byte-for-byte
        ; (placement-only law, third application; every code ref to this
        ; module's labels is keymap data-word- or bank-1-code-bound in THIS
        ; bank - inbound census: ROOT-CAUSE-REPORT.md E11 + OPTION-A-DESIGN.md
        ; §2). Precedent shape: cfg.clip (census-miss) and file.load (F-C
        ; nesting) above; cause differs - invalidated cross-bank rerun
        ; contract. Dead label rides along, flagged NOT deleted:
        ; edk.act.cmdb.preset (zero tree-wide refs; future cleanup candidate).
        copy  "edk.cmdb.dialog.asm"       ; Dialog specific actions (proceed etc.)
        ;-----------------------------------------------------------------------
        ; Logic for Editor Buffer
        ;-----------------------------------------------------------------------
        copy  "edb.line.pack.fb.asm"        ; Pack line into editor buffer
        copy  "edb.line.unpack.fb.asm"      ; Unpack line from editor buffer
        ;-----------------------------------------------------------------------
        ; Background tasks
        ;-----------------------------------------------------------------------
        copy  "task.vdp.panes.asm"          ; Draw editor panes in VDP
        copy  "task.clock.asm"              ; Update clock date/time in pane
        copy  "tv.clock.start.asm"          ; Start clock task
        ;-----------------------------------------------------------------------
        ; Screen panes
        ;-----------------------------------------------------------------------
        copy  "pane.vdpdump.asm"            ; Dump panes to VDP memory
        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bank1.asm"         ; Bank specific stubs
        copy  "rom.stubs.bankx.asm"         ; Stubs to include in all banks
        ;-----------------------------------------------------------------------
        ; Program data
        ;-----------------------------------------------------------------------
        copy  "data.keymap.actions.asm"     ; Keyboard actions
        ; Colorscheme table lives in bank 4 (owner of pane.colorscheme.index);
        ; all other banks reach it through the vector stub. Do not re-include.
        ;-----------------------------------------------------------------------
        ; Bank full check
        ;-----------------------------------------------------------------------
        .ifge $, >7f88
              .error 'Aborted. Bank 1 cartridge program too large!'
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
        copy  "rom.vectors.bank1.asm"
                                    ; Vector table bank 1
