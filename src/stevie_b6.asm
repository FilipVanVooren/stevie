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
* File: stevie_b6.asm
*
* Bank 6 "Jenifer"
* VDP utility functions and fonts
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
* BANK 6
********|*****|*********************|**************************
bankid  equ   bank6.rom             ; Set bank identifier to current bank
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
        ; Patterns
        ;------------------------------------------------------------------------
        copy  "vdp.dump.patterns.asm"        ; Dump patterns to VDP
        copy  "vdp.dump.font.asm"            ; Dump font to VDP
        copy  "vdp.colors.line.asm"          ; Set color combination for line
        copy  "vdp.cursor.tat.asm"           ; VDP cursor handling
        copy  "vdp.cursor.tat.fb.asm"        ; VDP cursor framebuffer
        copy  "vdp.cursor.tat.cmdb.asm"      ; VDP cursor CMDB
        copy  "vdp.cursor.tat.cmdb.hide.asm" ; VDP cursor CMDB
        copy  "fb.rowdirty.asm"       ; Dirty-row flags, partial VDP dump
        copy  "fb.dumpdirty.asm"      ; Partial VDP dump of flagged rows
        copy  "edb.line.merge.asm"         ; Prefix-merge pack of scrolled rows
        copy  "tv.set.font.asm"              ; Set current font
        ;-----------------------------------------------------------------------
        ; Message-pane cluster - moved here from ceiling-bound bank 4 (and
        ; briefly bank 9) under the rebalancing playbook: the renderer needs
        ; headroom for the info/error pane types + header rows, and bank 6
        ; homes vdp.colors.line so the colour pass stays local - extra bank
        ; switches inside the TMGR key hook proved fatal while the renderer
        ; lived further away (see WIP lore on hook context).
        ;-----------------------------------------------------------------------
        copy  "pane.errline.asm"       ; Message pane show/hide (error + info)
        copy  "error.display.asm"      ; Message-pane entries: error.display / info.display
        ;-----------------------------------------------------------------------
        ; Catalog (filebrowser) navigation
        ;-----------------------------------------------------------------------
        copy  "edk.cmdb.filebrowser.prevcol.asm"
        copy  "edk.cmdb.filebrowser.nextcol.asm"
        copy  "edk.cmdb.filebrowser.prevpage.asm"
        copy  "edk.cmdb.filebrowser.nextpage.asm"
        copy  "edk.cmdb.filebrowser.preview.asm" ; Toggle file preview mode
        copy  "pane.filebrowser.preview.asm" ; Preview pane chrome
        copy  "fm.browse.preview.asm"      ; Preview the selected file
        ;-----------------------------------------------------------------------
        ; Dialog utility (moved from bank 1 for headroom)
        ;-----------------------------------------------------------------------
        ; pane.cursor.blink/hide re-homed to bank 9 (#160 sync overflow): after
        ; the dev-side growth since the branch point (sams.pool.allocg guard,
        ; filebrowser-preview +12 B), this bank's program end landed exactly on
        ; the >7f60 extension-island guard. The pair only calls RAM-resident
        ; mkslot/clslot/task.vdp.cursor and no module here calls it locally,
        ; so it moves via the bank-9 main table (slots 14/15, TRAP-padding
        ; reuse per the cfg.hist.save precedent) - see build/vector-registry.txt.
        ;-----------------------------------------------------------------------
        copy  "cmdb.dialog.close.asm"      ; Close dialog
        ;-----------------------------------------------------------------------
        ; Favorites - files and directories flagged by the user
        ;-----------------------------------------------------------------------
        copy  "cfg.fav.asm"         ; The favorites list and its file
        ;-----------------------------------------------------------------------
        ; SAMS index reorganisation (multi-pass, large editor buffers)
        ;-----------------------------------------------------------------------
        copy  "sams.idx.reorg.asm"  ; Chunked index shift up/down
        ;-----------------------------------------------------------------------
        ; SAMS page pool (byte-per-page free-bitmap allocator)
        ;-----------------------------------------------------------------------
        copy  "sams.pool.asm"       ; Pool init/alloc/free/freecnt
        ;-----------------------------------------------------------------------
        ; Top status line slot tag (M2.1) - bank 6 for the bank-4
        ; stub budget, see the module header
        ;-----------------------------------------------------------------------
        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bank6.asm" ; Bank specific stubs
        copy  "rom.stubs.bankx.asm" ; Stubs to include in all banks > 0
        ;-----------------------------------------------------------------------
        ; Program data
        ;-----------------------------------------------------------------------
        copy  "data.patterns.asm"    ; Pattern definitions
        ;-----------------------------------------------------------------------
        ; Fonts
        ;-----------------------------------------------------------------------        
font1   bcopy "FONTX.bin"            ; Default font as of Stevie 1.4A
font2   bcopy "FONT7.bin"            ; Default font (Stevie 1.0 - 1.3Q)
        ;-----------------------------------------------------------------------
        ; Bank full check - >7f60 because bank 6 carries the vector extension
        ; island (slots 33-52) since the dirty-row redraw work (WIP-dirtyrow-redraw);
        ; slot 35 (edb.line.merge) arrived with the scrolled-row crunch fix (P1-a).
        ;-----------------------------------------------------------------------
        .ifge $, >7f60
              .error 'Aborted. Bank 6 cartridge program too large!'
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
        copy  "rom.vectors.bank6.asm"
                                    ; Vector table bank 6
