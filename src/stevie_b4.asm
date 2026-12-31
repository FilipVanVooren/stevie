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
* File: stevie_b4.asm
*
* Bank 4 "Janine"
* Delegated Frame Buffer methods & Pane utilities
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
* BANK 4
********|*****|*********************|**************************
bankid  equ   bank4.rom             ; Set bank identifier to current bank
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
        ; Logic for Framebuffer
        ;-----------------------------------------------------------------------
        copy  "fb.cursor.top.asm"     ; Cursor top of file
        copy  "fb.cursor.topscr.asm"  ; Cursor top of screen
        copy  "fb.cursor.bot.asm"     ; Cursor bottom of file        
        copy  "fb.cursor.botscr.asm"  ; Cursor bottom of screen        
        copy  "fb.cursor.up.asm"      ; Cursor up
        copy  "fb.cursor.down.asm"    ; Cursor down
        copy  "fb.cursor.home.asm"    ; Cursor home        
        copy  "fb.insert.line.asm"    ; Insert new line
        copy  "fb.insert.char.asm"    ; Insert character
        copy  "fb.replace.char.asm"   ; Replace character
        copy  "fb.null2char.asm"      ; Replace null characters in framebuf row
        copy  "fb.tab.prev.asm"       ; Move cursor to previous tab position
        copy  "fb.tab.next.asm"       ; Move cursor to next tab position
        copy  "fb.goto.toprow.asm"    ; Refresh FB with top-row and row offset
        copy  "fb.goto.nextmatch.asm" ; Goto next search match
        copy  "fb.goto.prevmatch.asm" ; Goto previous search match
        copy  "fb.ruler.asm"          ; Setup ruler with tab positions in memory
        copy  "fb.colorlines.asm"     ; Colorize lines in framebuffer
        copy  "fb.vdpdump.asm"        ; Dump framebuffer to VDP SIT
        copy  "fb.linenum.asm"        ; Dump framebuffer with line number gutter
        ; fb.scan.fname moved to bank 9 (dump-flag reclaim: bank 4 had 8 B
        ; spare, the markall dispatch needs ~16 B); file-dialog callers in
        ; bank 3 reach it through the regenerated vec.10 stub.
        copy  "fb.restore.asm"        ; Restore framebuffer to normal opr.
        copy  "fb.refresh.asm"        ; Refresh framebuffer
        copy  "edb.find.replace.asm"  ; Replace search matches
        copy  "fb.keep.cursor.asm"    ; Keep view and cursor across file ops
        ;-----------------------------------------------------------------------
        ; Command buffer handling
        ;-----------------------------------------------------------------------
        copy  "pane.cmdb.hide.asm"      ; Hide command buffer pane        
        copy  "pane.cmdb.show.asm"      ; Show command buffer pane
        ;-----------------------------------------------------------------------
        ; Screen panes
        ;-----------------------------------------------------------------------        
        copy  "pane.topline.asm"      ; Top line
        copy  "pane.botline.asm"      ; Bottom line
        copy  "pane.botline.busy.asm" ; Bottom line busy indicator        
        copy  "pane.botline.keycolor.asm" 
                                      ; Colorize key markers for bottom line
        ;-----------------------------------------------------------------------
        ; The message-pane renderer (pane.errline.asm + error.display.asm) moved
        ; to bank 9 with edk.act.save.all - bank 4 sits at its ceiling (the
        ; rebalancing playbook). pane.colorscheme.load reaches the recolour hook
        ; through its bank-9 stub; external callers keep their existing stubs.
        ;-----------------------------------------------------------------------
        ;-----------------------------------------------------------------------
        ; Screen pane utilities
        ;-----------------------------------------------------------------------
        copy  "pane.colorscheme.cycle.asm"   ; Cycle through color schemes        
        copy  "pane.colorscheme.index.asm"   ; Get address of color scheme
        copy  "pane.colorscheme.load.asm"    ; Load color scheme        
        copy  "pane.colorscheme.botline.asm" ; Set colors for bottom line
        ;-----------------------------------------------------------------------
        ; Dialogs & filebrowser
        ;-----------------------------------------------------------------------                
        copy  "pane.filebrowser.asm"         ; File browser
        copy  "pane.filebrowser.hilight.asm" ; Highlight entry in filename list
        copy  "pane.filebrowser.colbar.asm"  ; Draw color bar in file browser
        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bank4.asm"          ; Bank specific stubs
        copy  "rom.stubs.bankx.asm"          ; Stubs to include in all banks
        ;-----------------------------------------------------------------------
        ; Program data
        ;-----------------------------------------------------------------------
        copy  "data.colorscheme.asm"         ; Colorscheme data table
        ;-----------------------------------------------------------------------
        ; Bank full check
        ;-----------------------------------------------------------------------
        .ifge $, >7f60
              .error 'Aborted. Bank 4 cartridge program too large!'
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
        copy  "rom.vectors.bank4.asm"
                                    ; Vector table bank 4
