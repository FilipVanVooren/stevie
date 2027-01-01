* FILE......: rom.stubs.bank1.asm
* Purpose...: Bank 1 stubs for functions in other banks
*
* GENERATED FILE - DO NOT EDIT. Content and block order are derived
* from build/vector-registry.txt; edit the registry (or re-run
* 'gen_vectors.py extract' after moving code) and regenerate with:
*     python3 build/tools/gen_vectors.py generate
* The build aborts on drift ('gen_vectors.py check'). Exception that
* stays hand-written: rom.stubs.bankx.asm (conditional SAMS stubs).

***************************************************************
* Stub for "fm.loadfile"
* bank2 vec.1
********|*****|*********************|**************************
fm.loadfile:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Call function in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data vec.1            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.loadfile.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* Stub for "fm.loadfile.slot"
* bank2 vec.20
********|*****|*********************|**************************
fm.loadfile.slot:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Call function in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data vec.20           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.loadfile.slot.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* Stub for "fm.insertfile"
* bank2 vec.2
********|*****|*********************|**************************
fm.insertfile:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Call function in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data vec.2            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.insertfile.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* Stub for "fm.run.ea5"
* bank2 vec.3
********|*****|*********************|**************************
fm.run.ea5:
        mov   @fm.run.ea5.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fm.run.ea5.vector:
        data  vec.3

***************************************************************
* Stub for "fm.savefile"
* bank2 vec.4
********|*****|*********************|**************************
fm.savefile:
        mov   @fm.savefile.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fm.savefile.vector:
        data  vec.4

***************************************************************
* Stub for "fm.newfile"
* bank2 vec.5
********|*****|*********************|**************************
fm.newfile:
        mov   @fm.newfile.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fm.newfile.vector:
        data  vec.5

***************************************************************
* Stub for "fm.directory"
* bank2 vec.6
********|*****|*********************|**************************
fm.directory:
        mov   @fm.directory.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fm.directory.vector:
        data  vec.6

***************************************************************
* Trampoline bank 8 with return
********|*****|*********************|**************************
_trampoline.bank8.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 8
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank8.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Trampoline bank 9 with return
********|*****|*********************|**************************
_trampoline.bank9.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 9
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fm.delfile.guard"
* bank8 vec.13
********|*****|*********************|**************************
fm.delfile.guard:
        mov   @fm.delfile.guard.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; edk.act.cmdb.file.delete: refuse when the file is open in a buffer (Q3)
fm.delfile.guard.vector:
        data  vec.13

***************************************************************
* Stub for "edk.act.del_char"
* bank8 vec.14
********|*****|*********************|**************************
edk.act.del_char:
        mov   @edk.act.del_char.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; keymap: delete character (moved to bank 8)
edk.act.del_char.vector:
        data  vec.14

***************************************************************
* Stub for "edk.act.del_eol"
* bank8 vec.15
********|*****|*********************|**************************
edk.act.del_eol:
        mov   @edk.act.del_eol.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; keymap: delete to end of line (moved to bank 8)
edk.act.del_eol.vector:
        data  vec.15

***************************************************************
* Stub for "edk.act.del_line"
* bank8 vec.16
********|*****|*********************|**************************
edk.act.del_line:
        mov   @edk.act.del_line.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; keymap: delete line (moved to bank 8)
edk.act.del_line.vector:
        data  vec.16

***************************************************************
* Stub for "edk.act.pword"
* bank8 vec.17
********|*****|*********************|**************************
edk.act.pword:
        mov   @edk.act.pword.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; keymap: previous word (moved to bank 8)
edk.act.pword.vector:
        data  vec.17

***************************************************************
* Stub for "edk.act.nword"
* bank8 vec.18
********|*****|*********************|**************************
edk.act.nword:
        mov   @edk.act.nword.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; keymap: next word (moved to bank 8)
edk.act.nword.vector:
        data  vec.18

***************************************************************
* Stub for "edb.file.dirty.list"
* bank8 vec.24
********|*****|*********************|**************************
edb.file.dirty.list:
        mov   @edb.file.dirty.list.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Quit gate M2.5: walk the FCB table, compose the confirmation message listing every dirty buffer by slot number
edb.file.dirty.list.vector:
        data  vec.24

***************************************************************
* Stub for "edb.file.winrestore"
* bank8 vec.10
********|*****|*********************|**************************
edb.file.winrestore:
        mov   @edb.file.winrestore.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Quit gate: re-sync the windows to the active file's mapping before tv.quit hands the machine over
edb.file.winrestore.vector:
        data  vec.10

***************************************************************
* Stub for "edk.act.buf.jump"
* bank8 vec.25
********|*****|*********************|**************************
edk.act.buf.jump:
        mov   @edk.act.buf.jump.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; keymap: Ctrl+digit buffer jump (§3.8 refinement)
edk.act.buf.jump.vector:
        data  vec.25

***************************************************************
* Stub for "edk.act.save.all"
* bank9 vec.13
********|*****|*********************|**************************
edk.act.save.all:
        mov   @edk.act.save.all.vector,@trmpvector
        b     @_trampoline.bank9.ret ; keymap: FCTN+M Save all buffers (editor + Save dialog, WIP §17) - moved to bank 9 with the message machinery (rebalancing playbook)
edk.act.save.all.vector:
        data  vec.13

***************************************************************
* Stub for "edk.act.quit.key"
* bank8 vec.29
********|*****|*********************|**************************
edk.act.quit.key:
        mov   @edk.act.quit.key.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; keymap: quit dialog keys - ENTER/F6/F9 (SPACE bound only to be swallowed) (WIP §17.5)
edk.act.quit.key.vector:
        data  vec.29

***************************************************************
* Stub for "edb.file.tablefresh"
* bank8 vec.31
********|*****|*********************|**************************
edb.file.tablefresh:
        mov   @edb.file.tablefresh.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; boot: power-on-parity buffer tracking - drop the FCB table magic (WIP §24)
edb.file.tablefresh.vector:
        data  vec.31

***************************************************************
* Stub for "edk.act.loadbuf.key"
* bank9 vec.9
********|*****|*********************|**************************
edk.act.loadbuf.key:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 9
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data vec.9            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Trampoline bank 2 with return
********|*****|*********************|**************************
_trampoline.bank2.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for dialog "Help (next)"
* bank3 vec.1
********|*****|*********************|**************************
dialog.help.next:
        inc   @cmdb.dialog.var      ; Adjust page table index for next page
        jmp   dialog.help

***************************************************************
* Stub for dialog "Help"
* bank3 vec.1
********|*****|*********************|**************************
dialog.help:
        mov   @dialog.help.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.help.vector:
        data  vec.1

***************************************************************
* Stub for dialog "Open file"
* bank3 vec.2
********|*****|*********************|**************************
dialog.open:
        mov   @dialog.open.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.open.vector:
        data  vec.2

***************************************************************
* Stub for dialog "Save file"
* bank3 vec.3
********|*****|*********************|**************************
dialog.save:
        mov   @dialog.save.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.save.vector:
        data  vec.3

***************************************************************
* Stub for dialog "Insert file at line"
* bank3 vec.4
********|*****|*********************|**************************
dialog.insert:
        mov   @dialog.insert.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.insert.vector:
        data  vec.4

***************************************************************
* Stub for dialog "Print file"
* bank3 vec.5
********|*****|*********************|**************************
dialog.print:
        mov   @dialog.print.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.print.vector:
        data  vec.5

***************************************************************
* Stub for dialog "File"
* bank3 vec.6
********|*****|*********************|**************************
dialog.file:
        mov   @dialog.file.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.file.vector:
        data  vec.6

***************************************************************
* Stub for dialog "Unsaved Changes"
* bank3 vec.7
********|*****|*********************|**************************
dialog.unsaved:
        clr   @cmdb.panmarkers      ; No key markers
        mov   @dialog.unsaved.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.unsaved.vector:
        data  vec.7

***************************************************************
* Stub for dialog "Copy clipboard to line ..."
* bank3 vec.8
********|*****|*********************|**************************
dialog.clipboard:
        mov   @dialog.clipboard.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.clipboard.vector:
        data  vec.8

***************************************************************
* Stub for dialog "Configure clipboard device"
* bank3 vec.9
********|*****|*********************|**************************
dialog.clipdev:
        mov   @dialog.clipdev.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.clipdev.vector:
        data  vec.9

***************************************************************
* Stub for dialog "Configure"
* bank3 vec.10
********|*****|*********************|**************************
dialog.config:
        mov   @dialog.config.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.config.vector:
        data  vec.10

***************************************************************
* Stub for dialog "Append file"
* bank3 vec.11
********|*****|*********************|**************************
dialog.append:
        mov   @dialog.append.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.append.vector:
        data  vec.11

***************************************************************
* Stub for dialog "Cartridge"
* bank3 vec.12
********|*****|*********************|**************************
dialog.cartridge:
        mov   @dialog.cartridge.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.cartridge.vector:
        data  vec.12

***************************************************************
* Stub for dialog "Basic"
* bank3 vec.13
********|*****|*********************|**************************
dialog.basic:
        mov   @dialog.basic.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.basic.vector:
        data  vec.13

***************************************************************
* Stub for dialog "Shortcuts"
* bank3 vec.14
********|*****|*********************|**************************
dialog.shortcuts:
        mov   @dialog.shortcuts.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.shortcuts.vector:
        data  vec.14

***************************************************************
* Stub for dialog "Go to line"
* bank3 vec.16
********|*****|*********************|**************************
dialog.goto:
        mov   @dialog.goto.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.goto.vector:
        data  vec.16

***************************************************************
* Stub for dialog "Configure font"
* bank3 vec.17
********|*****|*********************|**************************
dialog.font:
        mov   @dialog.font.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.font.vector:
        data  vec.17

***************************************************************
* Stub for dialog "Run"
* bank3 vec.18
********|*****|*********************|**************************
dialog.run:
        mov   @dialog.run.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.run.vector:
        data  vec.18

***************************************************************
* Stub for dialog "Main Menu"
* bank3 vec.27
********|*****|*********************|**************************
dialog.main:
        ;------------------------------------------------------
        ; Check if block mode is active
        ;------------------------------------------------------
        mov   @edb.block.m2,tmp0    ; \
        inc   tmp0                  ; | Skip if M2 unset (>ffff)
                                    ; /
        jeq   !                     ; Block mode inactive, show dialog
        ;------------------------------------------------------
        ; Special treatment for block mode
        ;------------------------------------------------------
        b     @edk.act.block.reset
                                    ; Reset block mode
        ;------------------------------------------------------
        ; Show dialog
        ;------------------------------------------------------
!       mov   @dialog.main.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.main.vector:
        data  vec.27

***************************************************************
* Stub for dialog "Find"
* bank3 vec.37
********|*****|*********************|**************************
dialog.find:
        mov   @dialog.find.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.find.vector:
        data  bankx.exttab+8

***************************************************************
* Stub for dialog "Delete File"
* bank3 vec.38
********|*****|*********************|**************************
dialog.delete:
        mov   @dialog.delete.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.delete.vector:
        data  bankx.exttab+10

***************************************************************
* Stub for dialog "FinalGROM 99 Cartridge"
* bank3 vec.39
********|*****|*********************|**************************
dialog.cart.fg99:
        mov   @dialog.cart.fg99.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.cart.fg99.vector:
        data  bankx.exttab+12

***************************************************************
* Trampoline 1 (bank 3, dialog)
********|*****|*********************|**************************
_trampoline.bank3:
        bl    @pane.cursor.hide     ; Hide cursor
        ;------------------------------------------------------
        ; Call routine in specified bank
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        b     @edk.act.cmdb.show
                                    ; Show dialog in CMDB pane

***************************************************************
* Trampoline 1 (bank 9, dialog)
********|*****|*********************|**************************
_trampoline.bank9:
        bl    @pane.cursor.hide     ; Hide cursor
        ;------------------------------------------------------
        ; Call routine in specified bank
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        b     @edk.act.cmdb.show
                                    ; Show dialog in CMDB pane

***************************************************************
* Stub for dialog "File history"
* bank9 vec.1
********|*****|*********************|**************************
dialog.hist:
        mov   @dialog.hist.vector,@trmpvector
        jmp   _trampoline.bank9     ; Show dialog
dialog.hist.vector:
        data  vec.1

***************************************************************
* Stub for "dialog.hist.prev"
* bank9 vec.2
********|*****|*********************|**************************
dialog.hist.prev:
        mov   @dialog.hist.prev.vector,@trmpvector
        jmp   _trampoline.bank9     ; Select file
dialog.hist.prev.vector:
        data  vec.2

***************************************************************
* Stub for "dialog.hist.next"
* bank9 vec.3
********|*****|*********************|**************************
dialog.hist.next:
        mov   @dialog.hist.next.vector,@trmpvector
        jmp   _trampoline.bank9     ; Select file
dialog.hist.next.vector:
        data  vec.3

***************************************************************
* Stub for "dialog.hist.delete"
* bank9 vec.4
********|*****|*********************|**************************
dialog.hist.delete:
        mov   @dialog.hist.delete.vector,@trmpvector
        jmp   _trampoline.bank9     ; Drop history entry
dialog.hist.delete.vector:
        data  vec.4

***************************************************************
* Stub for dialog "Favorites"
* bank9 vec.5
********|*****|*********************|**************************
dialog.fav:
        mov   @dialog.fav.vector,@trmpvector
        jmp   _trampoline.bank9     ; Show dialog
dialog.fav.vector:
        data  vec.5

***************************************************************
* Stub for dialog "File Buffers"
* bank3 vec.51
********|*****|*********************|**************************
dialog.bufs:
        mov   @dialog.bufs.vector,@trmpvector
        jmp   _trampoline.bank3     ; Show dialog
dialog.bufs.vector:
        data  bankx.exttab+36

***************************************************************
* Stub for "dialog.bufs.key"
* bank3 vec.52
********|*****|*********************|**************************
dialog.bufs.key:
        mov   @dialog.bufs.key.vector,@trmpvector
        b     @_trampoline.bank3.ret ; Dialog key dispatch: FCTN E/X select, digits jump, F6 close, F9 back - plain return trampoline: the dialog-show trampoline's trailing pane.cmdb.show would re-show the pane after F9 closed it (and pane.vdpdump skips the framebuffer dump while the pane is visible, stranding the dialog rows on screen)
dialog.bufs.key.vector:
        data  bankx.exttab+38

***************************************************************
* Stub for "edk.act.cmdb.fav.toggle"
* bank2 vec.18
********|*****|*********************|**************************
edk.act.cmdb.fav.toggle:
        mov   @edk.act.cmdb.fav.toggle.vector,@trmpvector
        b     @_trampoline.bank2.ret ; Flag or unflag a favorite
edk.act.cmdb.fav.toggle.vector:
        data  vec.18

***************************************************************
* Stub for "fm.resume"
* bank2 vec.19
********|*****|*********************|**************************
fm.resume:
        mov   @fm.resume.vector,@trmpvector
        b     @_trampoline.bank2.ret ; RESUME boot load
fm.resume.vector:
        data  vec.19

***************************************************************
* Stub for "pane.show_hintx"
* bank3 vec.19
********|*****|*********************|**************************
pane.show_hintx:
        mov   @pane.show_hintx.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
pane.show_hintx.vector:
        data  vec.19

***************************************************************
* Stub for "pane.cmdb.show"
* bank4 vec.41
********|*****|*********************|**************************
pane.cmdb.show:
        mov   @pane.cmdb.show.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.cmdb.show.vector:
        data  bankx.exttab+16

***************************************************************
* Stub for "pane.cmdb.draw"
* bank3 vec.20
********|*****|*********************|**************************
pane.cmdb.draw:
        mov   @pane.cmdb.draw.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
pane.cmdb.draw.vector:
        data  vec.20

***************************************************************
* Stub for "cmdb.refresh_prompt"
* bank3 vec.21
********|*****|*********************|**************************
cmdb.refresh_prompt:
        mov   @cmdb.refresh_prompt.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.refresh_prompt.vector:
        data  vec.21

***************************************************************
* Stub for "cmdb.cmd.clear"
* bank3 vec.22
********|*****|*********************|**************************
cmdb.cmd.clear:
        mov   @cmdb.cmd.clear.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.clear.vector:
        data  vec.22

***************************************************************
* Stub for "cmdb.cmdb.getlength"
* bank3 vec.23
********|*****|*********************|**************************
cmdb.cmd.getlength:
        mov   @cmdb.cmd.getlength.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.getlength.vector:
        data  vec.23

***************************************************************
* Stub for "cmdb.cmdb.preset"
* bank3 vec.24
********|*****|*********************|**************************
cmdb.cmd.preset:
        mov   @cmdb.cmd.preset.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.preset.vector:
        data  vec.24

***************************************************************
* Stub for "cmdb.cmdb.set"
* bank3 vec.25
********|*****|*********************|**************************
cmdb.cmd.set:
        mov   @cmdb.cmd.set.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.set.vector:
        data  vec.25

***************************************************************
* Stub for "cmdb.cmd.cursor_eol"
* bank3 vec.26
********|*****|*********************|**************************
cmdb.cmd.cursor_eol:
        mov   @cmdb.cmd.cursor_eol.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.cursor_eol.vector:
        data  vec.26

***************************************************************
* Stub for "cmdb.cmd.insert"
* bank3 vec.34
********|*****|*********************|**************************
cmdb.cmd.insert:
        mov   @cmdb.cmd.insert.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.insert.vector:
        data  bankx.exttab+2

***************************************************************
* Stub for "cmdb.cmd.delete"
* bank3 vec.35
********|*****|*********************|**************************
cmdb.cmd.delete:
        mov   @cmdb.cmd.delete.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.delete.vector:
        data  bankx.exttab+4

***************************************************************
* Stub for "tibasic.am.toggle"
* bank3 vec.28
********|*****|*********************|**************************
tibasic.am.toggle:
        mov   @tibasic.am.toggle.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
tibasic.am.toggle.vector:
        data  vec.28

***************************************************************
* Stub for "cmdb.cfg.fname"
* bank3 vec.29
********|*****|*********************|**************************
cmdb.cfg.fname:
        mov   @cmdb.cfg.fname.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cfg.fname.vector:
        data  vec.29

***************************************************************
* Stub for "fm.lineterm"
* bank3 vec.30
********|*****|*********************|**************************
fm.lineterm:
        mov   @fm.lineterm.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
fm.lineterm.vector:
        data  vec.30

***************************************************************
* Stub for "tv.autoinsert.toggle"
* bank3 vec.31
********|*****|*********************|**************************
tv.autoinsert.toggle:
        mov   @tv.autoinsert.toggle.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
tv.autoinsert.toggle.vector:
        data  vec.31

***************************************************************
* Stub for "tv.clock.toggle"
* bank3 vec.32
********|*****|*********************|**************************
tv.clock.toggle:
        mov   @tv.clock.toggle.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
tv.clock.toggle.vector:
        data  vec.32

***************************************************************
* Stub for "tv.linelen.toggle"
* bank3 vec.33
********|*****|*********************|**************************
tv.linelen.toggle:
        mov   @tv.linelen.toggle.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
tv.linelen.toggle.vector:
        data  bankx.exttab+0

***************************************************************
* Stub for "dialog"
* bank3 vec.36
********|*****|*********************|**************************
dialog:
        mov   @dialog.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
dialog.vector:
        data  bankx.exttab+6

***************************************************************
* Stub for "edk.act.cmdb.replace.enter"
* bank3 vec.44
********|*****|*********************|**************************
edk.act.cmdb.replace.enter:
        mov   @edk.act.cmdb.replace.enter.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
edk.act.cmdb.replace.enter.vector:
        data  bankx.exttab+22

***************************************************************
* Stub for "edk.act.cmdb.replace.one"
* bank3 vec.45
********|*****|*********************|**************************
edk.act.cmdb.replace.one:
        mov   @edk.act.cmdb.replace.one.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
edk.act.cmdb.replace.one.vector:
        data  bankx.exttab+24

***************************************************************
* Stub for "edk.act.cmdb.replace.skip"
* bank3 vec.46
********|*****|*********************|**************************
edk.act.cmdb.replace.skip:
        mov   @edk.act.cmdb.replace.skip.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
edk.act.cmdb.replace.skip.vector:
        data  bankx.exttab+26

***************************************************************
* Stub for "edk.act.cmdb.replace.all"
* bank3 vec.47
********|*****|*********************|**************************
edk.act.cmdb.replace.all:
        mov   @edk.act.cmdb.replace.all.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
edk.act.cmdb.replace.all.vector:
        data  bankx.exttab+28

***************************************************************
* Stub for "edk.act.cmdb.case.toggle"
* bank3 vec.48
********|*****|*********************|**************************
edk.act.cmdb.case.toggle:
        mov   @edk.act.cmdb.case.toggle.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
edk.act.cmdb.case.toggle.vector:
        data  bankx.exttab+30

***************************************************************
* Stub for "error.display"
* bank6 vec.36
********|*****|*********************|**************************
error.display:
        mov   @error.display.vector,@trmpvector
        b     @_trampoline.bank6.ret ; edk.cmdb.file.save/print, edk.fb.file.load: message-pane renderer moved to bank 6 (from ceiling-bound bank 4)
error.display.vector:
        data  bankx.exttab+6

***************************************************************
* Trampoline bank 3 with return
********|*****|*********************|**************************
_trampoline.bank3.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fm.browse.fname.prev"
* bank3 vec.40
********|*****|*********************|**************************
fm.browse.fname.prev:
        mov   @fm.browse.fname.prev.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
fm.browse.fname.prev.vector:
        data  bankx.exttab+14

***************************************************************
* Stub for "fm.browse.fname.next"
* bank3 vec.41
********|*****|*********************|**************************
fm.browse.fname.next:
        mov   @fm.browse.fname.next.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
fm.browse.fname.next.vector:
        data  bankx.exttab+16

***************************************************************
* Stub for "fm.browse.fname.set"
* bank3 vec.42
********|*****|*********************|**************************
fm.browse.fname.set:
        mov   @fm.browse.fname.set.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
fm.browse.fname.set.vector:
        data  bankx.exttab+18

***************************************************************
* Stub for "fm.browse.updir"
* bank3 vec.43
********|*****|*********************|**************************
fm.browse.updir:
        mov   @fm.browse.updir.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
fm.browse.updir.vector:
        data  bankx.exttab+20

***************************************************************
* Stub for "fb.ruler.init"
* bank4 vec.1
********|*****|*********************|**************************
fb.ruler.init:
        mov   @fb.ruler.init.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
fb.ruler.init.vector:
        data  vec.1

***************************************************************
* Stub for "fb.colorlines"
* bank4 vec.2
********|*****|*********************|**************************
fb.colorlines:
        mov   @fb.colorlines.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
fb.colorlines.vector:
        data  vec.2

***************************************************************
* Stub for "fb.vdpdump"
* bank4 vec.3
********|*****|*********************|**************************
fb.vdpdump:
        mov   @fb.vdpdump.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
fb.vdpdump.vector:
        data  vec.3

***************************************************************
* Stub for "fb.restore"
* bank4 vec.6
********|*****|*********************|**************************
fb.restore:
        mov   @fb.restore.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
fb.restore.vector:
        data  vec.6

***************************************************************
* Stub for "fb.refresh"
* bank4 vec.7
********|*****|*********************|**************************
fb.refresh:
        mov   @fb.refresh.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
fb.refresh.vector:
        data  vec.7

***************************************************************
* Stub for "fb.keep.cursor"
* bank4 vec.42
********|*****|*********************|**************************
fb.keep.cursor:
        mov   @fb.keep.cursor.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
fb.keep.cursor.vector:
        data  bankx.exttab+18

***************************************************************
* Stub for "fb.get.nonblank"
* bank9 vec.17
********|*****|*********************|**************************
fb.get.nonblank:
        mov   @fb.get.nonblank.vector,@trmpvector
        b     @_trampoline.bank9.ret ; Longjump
fb.get.nonblank.vector:
        data  vec.17

***************************************************************
* Stub for "fb.tab.prev"
* bank4 vec.9
********|*****|*********************|**************************
fb.tab.prev:
        mov   @fb.tab.prev.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.tab.prev.vector:
        data  vec.9

***************************************************************
* Stub for "fb.tab.next"
* bank4 vec.10
********|*****|*********************|**************************
fb.tab.next:
        mov   @fb.tab.next.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.tab.next.vector:
        data  vec.10

***************************************************************
* Stub for "fb.cursor.up"
* bank4 vec.11
********|*****|*********************|**************************
fb.cursor.up:
        mov   @fb.cursor.up.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.cursor.up.vector:
        data  vec.11

***************************************************************
* Stub for "fb.cursor.down"
* bank4 vec.12
********|*****|*********************|**************************
fb.cursor.down:
        mov   @fb.cursor.down.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.cursor.down.vector:
        data  vec.12

***************************************************************
* Stub for "fb.cursor.home"
* bank4 vec.13
********|*****|*********************|**************************
fb.cursor.home:
        mov   @fb.cursor.home.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.cursor.home.vector:
        data  vec.13

***************************************************************
* Stub for "fb.insert.line"
* bank4 vec.14
********|*****|*********************|**************************
fb.insert.line:
        mov   @fb.insert.line.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.insert.line.vector:
        data  vec.14

***************************************************************
* Stub for "fb.cursor.top"
* bank4 vec.15
********|*****|*********************|**************************
fb.cursor.top:
        mov   @fb.cursor.top.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.cursor.top.vector:
        data  vec.15

***************************************************************
* Stub for "fb.cursor.topscr"
* bank4 vec.16
********|*****|*********************|**************************
fb.cursor.topscr:
        mov   @fb.cursor.topscr.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.cursor.topscr.vector:
        data  vec.16

***************************************************************
* Stub for "fb.cursor.bot"
* bank4 vec.17
********|*****|*********************|**************************
fb.cursor.bot:
        mov   @fb.cursor.bot.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.cursor.bot.vector:
        data  vec.17

***************************************************************
* Stub for "fb.cursor.botscr"
* bank4 vec.18
********|*****|*********************|**************************
fb.cursor.botscr:
        mov   @fb.cursor.botscr.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.cursor.botscr.vector:
        data  vec.18

***************************************************************
* Stub for "fb.insert.char"
* bank4 vec.19
********|*****|*********************|**************************
fb.insert.char:
        mov   @fb.insert.char.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.insert.char.vector:
        data  vec.19

***************************************************************
* Stub for "fb.replace.char"
* bank4 vec.20
********|*****|*********************|**************************
fb.replace.char:
        mov   @fb.replace.char.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.replace.char.vector:
        data  vec.20

***************************************************************
* Stub for "fb.goto.prevmatch"
* bank4 vec.21
********|*****|*********************|**************************
fb.goto.prevmatch:
        mov   @fb.goto.prevmatch.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.goto.prevmatch.vector:
        data  vec.21

***************************************************************
* Stub for "fb.goto.nextmatch"
* bank4 vec.22
********|*****|*********************|**************************
fb.goto.nextmatch:
        mov   @fb.goto.nextmatch.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.goto.nextmatch.vector:
        data  vec.22

***************************************************************
* Stub for "pane.topline"
* bank4 vec.23
********|*****|*********************|**************************
pane.topline:
        mov   @pane.topline.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.topline.vector:
        data  vec.23

***************************************************************
* Stub for "pane.botline"
* bank4 vec.24
********|*****|*********************|**************************
pane.botline:
        mov   @pane.botline.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.botline.vector:
        data  vec.24

***************************************************************
* Stub for "pane.errline.show"
* bank6 vec.38
********|*****|*********************|**************************
pane.errline.show:
        mov   @pane.errline.show.vector,@trmpvector
        b     @_trampoline.bank6.ret ; bank-1 mirror (vec.11) relay - message pane moved to bank 6
pane.errline.show.vector:
        data  bankx.exttab+10

***************************************************************
* Stub for "pane.errline.hide"
* bank6 vec.39
********|*****|*********************|**************************
pane.errline.hide:
        mov   @pane.errline.hide.vector,@trmpvector
        b     @_trampoline.bank6.ret ; bank-1 mirror (vec.8) relay - message pane moved to bank 6
pane.errline.hide.vector:
        data  bankx.exttab+12

***************************************************************
* Stub for "pane.errline.drawcolor"
* bank6 vec.40
********|*****|*********************|**************************
pane.errline.drawcolor:
        mov   @pane.errline.drawcolor.vector,@trmpvector
        b     @_trampoline.bank6.ret ; message pane moved to bank 6
pane.errline.drawcolor.vector:
        data  bankx.exttab+14

***************************************************************
* Stub for "pane.colorscheme.cycle"
* bank4 vec.30
********|*****|*********************|**************************
pane.colorscheme.cycle:
        mov   @pane.colorscheme.cycle.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.colorscheme.cycle.vector:
        data  vec.30

***************************************************************
* Stub for "pane.colorscheme.load"
* bank4 vec.31
********|*****|*********************|**************************
pane.colorscheme.load:
        mov   @pane.colorscheme.load.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.colorscheme.load.vector:
        data  vec.31

***************************************************************
* Stub for "pane.botline.keycolor"
* bank4 vec.34
********|*****|*********************|**************************
pane.botline.keycolor:
        mov   @pane.botline.keycolor.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.botline.keycolor.vector:
        data  bankx.exttab+2

***************************************************************
* Stub for "pane.cmdb.hide"
* bank4 vec.36
********|*****|*********************|**************************
pane.cmdb.hide:
        mov   @pane.cmdb.hide.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.cmdb.hide.vector:
        data  bankx.exttab+6

***************************************************************
* Stub for "pane.filebrowser"
* bank4 vec.37
********|*****|*********************|**************************
pane.filebrowser:
        mov   @pane.filebrowser.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.filebrowser.vector:
        data  bankx.exttab+8

***************************************************************
* Stub for "pane.filebrowser.hilight"
* bank4 vec.38
********|*****|*********************|**************************
pane.filebrowser.hilight:
        mov   @pane.filebrowser.hilight.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.filebrowser.hilight.vector:
        data  bankx.exttab+10

***************************************************************
* Trampoline bank 4 with return
********|*****|*********************|**************************
_trampoline.bank4.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 4
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank4.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "edb.clear.sams"
* bank5 vec.1
********|*****|*********************|**************************
edb.clear.sams:
        mov   @edb.clear.sams.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.clear.sams.vector:
        data  vec.1

***************************************************************
* Stub for "edb.block.mark"
* bank5 vec.2
********|*****|*********************|**************************
edb.block.mark:
        mov   @edb.block.mark.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.block.mark.vector:
        data  vec.2

***************************************************************
* Stub for "edb.block.mark.m1"
* bank5 vec.3
********|*****|*********************|**************************
edb.block.mark.m1:
        mov   @edb.block.mark.m1.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.block.mark.m1.vector:
        data  vec.3

***************************************************************
* Stub for "edb.block.mark.m2"
* bank5 vec.4
********|*****|*********************|**************************
edb.block.mark.m2:
        mov   @edb.block.mark.m2.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.block.mark.m2.vector:
        data  vec.4

***************************************************************
* Stub for "edb.block.clip"
* bank5 vec.5
********|*****|*********************|**************************
edb.block.clip:
        mov   @edb.block.clip.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.block.clip.vector:
        data  vec.5

***************************************************************
* Stub for "edb.block.reset"
* bank5 vec.6
********|*****|*********************|**************************
edb.block.reset:
        mov   @edb.block.reset.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.block.reset.vector:
        data  vec.6

***************************************************************
* Stub for "edb.block.delete"
* bank5 vec.7
********|*****|*********************|**************************
edb.block.delete:
        mov   @edb.block.delete.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.block.delete.vector:
        data  vec.7

***************************************************************
* Stub for "edb.block.copy"
* bank5 vec.8
********|*****|*********************|**************************
edb.block.copy:
        mov   @edb.block.copy.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.block.copy.vector:
        data  vec.8

***************************************************************
* Stub for "edb.line.del"
* bank5 vec.9
********|*****|*********************|**************************
edb.line.del:
        mov   @edb.line.del.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.line.del.vector:
        data  vec.9

***************************************************************
* Stub for "edb.lock"
* bank5 vec.11
********|*****|*********************|**************************
edb.lock:
        mov   @edb.lock.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.lock.vector:
        data  vec.11

***************************************************************
* Stub for "edb.unlock"
* bank5 vec.12
********|*****|*********************|**************************
edb.unlock:
        mov   @edb.unlock.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.unlock.vector:
        data  vec.12

***************************************************************
* Stub for "edb.find.init"
* bank5 vec.13
********|*****|*********************|**************************
edb.find.init:
        mov   @edb.find.init.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.find.init.vector:
        data  vec.13

***************************************************************
* Stub for "edb.find.search"
* bank5 vec.14
********|*****|*********************|**************************
edb.find.search:
        mov   @edb.find.search.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.find.search.vector:
        data  vec.14

***************************************************************
* Stub for "tv.flash.screen"
* bank5 vec.17
********|*****|*********************|**************************
tv.flash.screen:
        mov   @tv.flash.screen.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
tv.flash.screen.vector:
        data  vec.17

***************************************************************
* Stub for "cfg.load"
* bank5 vec.18
********|*****|*********************|**************************
cfg.load:
        mov   @cfg.load.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
cfg.load.vector:
        data  vec.18

***************************************************************
* Stub for "edk.act.cmdb.cfg.save"
* bank5 vec.19
********|*****|*********************|**************************
edk.act.cmdb.cfg.save:
        mov   @edk.act.cmdb.cfg.save.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edk.act.cmdb.cfg.save.vector:
        data  vec.19

***************************************************************
* Trampoline bank 5 with return
********|*****|*********************|**************************
_trampoline.bank5.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 5
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank5.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "vdp.dump.patterns"
* bank6 vec.1
********|*****|*********************|**************************
vdp.dump.patterns:
        mov   @vdp.dump.patterns.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
vdp.dump.patterns.vector:
        data  vec.1

***************************************************************
* Stub for "vdp.dump.font"
* bank6 vec.2
********|*****|*********************|**************************
vdp.dump.font:
        mov   @vdp.dump.font.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
vdp.dump.font.vector:
        data  vec.2

***************************************************************
* Stub for "vdp.colors.line"
* bank6 vec.3
********|*****|*********************|**************************
vdp.colors.line:
        mov   @vdp.colors.line.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
vdp.colors.line.vector:
        data  vec.3

***************************************************************
* Stub for "vdp.cursor.tat"
* bank6 vec.5
********|*****|*********************|**************************
vdp.cursor.tat:
        mov   @vdp.cursor.tat.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
vdp.cursor.tat.vector:
        data  vec.5

***************************************************************
* Stub for "tv.set.font"
* bank6 vec.7
********|*****|*********************|**************************
tv.set.font:
        mov   @tv.set.font.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
tv.set.font.vector:
        data  vec.7

***************************************************************
* Stub for "edk.act.filebrowser.prevcol"
* bank6 vec.8
********|*****|*********************|**************************
edk.act.filebrowser.prevcol:
        mov   @edk.act.filebrowser.prevcol.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
edk.act.filebrowser.prevcol.vector:
        data  vec.8

***************************************************************
* Stub for "edk.act.filebrowser.nextcol"
* bank6 vec.9
********|*****|*********************|**************************
edk.act.filebrowser.nextcol:
        mov   @edk.act.filebrowser.nextcol.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
edk.act.filebrowser.nextcol.vector:
        data  vec.9

***************************************************************
* Stub for "edk.act.filebrowser.prevpage"
* bank6 vec.10
********|*****|*********************|**************************
edk.act.filebrowser.prevpage:
        mov   @edk.act.filebrowser.prevpage.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
edk.act.filebrowser.prevpage.vector:
        data  vec.10

***************************************************************
* Stub for "edk.act.filebrowser.nextpage"
* bank6 vec.11
********|*****|*********************|**************************
edk.act.filebrowser.nextpage:
        mov   @edk.act.filebrowser.nextpage.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
edk.act.filebrowser.nextpage.vector:
        data  vec.11

***************************************************************
* Stub for "pane.cursor.blink"
* bank9 vec.14
********|*****|*********************|**************************
pane.cursor.blink:
        mov   @pane.cursor.blink.vector,@trmpvector
        b     @_trampoline.bank9.ret ; Longjump
pane.cursor.blink.vector:
        data  vec.14

***************************************************************
* Stub for "pane.cursor.hide"
* bank9 vec.15
********|*****|*********************|**************************
pane.cursor.hide:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 9
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data vec.15           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.dialog.close"
* bank6 vec.19
********|*****|*********************|**************************
cmdb.dialog.close:
        mov   @cmdb.dialog.close.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
cmdb.dialog.close.vector:
        data  vec.19

***************************************************************
* Stub for "edk.act.filebrowser.preview"
* bank6 vec.21
********|*****|*********************|**************************
edk.act.filebrowser.preview:
        mov   @edk.act.filebrowser.preview.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
edk.act.filebrowser.preview.vector:
        data  vec.21

***************************************************************
* Trampoline bank 6 with return
********|*****|*********************|**************************
_trampoline.bank6.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "edb.line.merge"
* bank6 vec.35
********|*****|*********************|**************************
edb.line.merge:
        mov   @edb.line.merge.vector,@trmpvector
        b     @_trampoline.bank6.ret ; edb.line.pack.fb: scrolled rows need the prefix merge (WIP-hscroll-pack-data-loss P1-a)
edb.line.merge.vector:
        data  bankx.exttab+4

***************************************************************
* Stub for "tibasic"
* bank7 vec.4
********|*****|*********************|**************************
tibasic1:
        mov   @const.1,@tib.session
        jmp   tibasic
tibasic2:
        mov   @const.2,@tib.session
        jmp   tibasic
tibasic3:
        mov   @const.3,@tib.session
tibasic:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack
        mov   tmp0,*stack           ; Push tmp0
        ;------------------------------------------------------
        ; Exit early if no TI Basic session
        ;------------------------------------------------------
        mov   @tib.session,tmp0     ; Get session ID
        jeq   tibasic.exit          ; Exit early if no session
        ;------------------------------------------------------
        ; Run TI Basic session
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank7.rom        ; | i  p0 = bank address
              data vec.4            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return

        mov   @tib.autounpk,tmp0    ; AutoUnpack flag set?
        jeq   tibasic.exit          ; No, skip uncrunching

        bl    @tibasic.uncrunch     ; Uncrunch TI Basic program
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
tibasic.exit:
        seto  @fb.status.dirty      ; Trigger status lines update
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* Stub for "tibasic.uncrunch"
* bank7 vec.5
********|*****|*********************|**************************
tibasic.uncrunch:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Uncrunch TI basic program
        ;------------------------------------------------------
        mov   @tib.session,@parm1   ; Get current session
        jeq   tibasic.uncrunch.exit ; Exit early if no session

        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank7.rom        ; | i  p0 = bank address
              data vec.5            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
tibasic.uncrunch.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "tv.reset"
* bank7 vec.7
********|*****|*********************|**************************
tv.reset:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 7
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank7.rom        ; | i  p0 = bank address
              data vec.7            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
tv.reset.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cart.fg99.mgr"
* bank7 vec.8
********|*****|*********************|**************************
cart.fg99.mgr:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 7
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank7.rom        ; | i  p0 = bank address
              data vec.8            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cart.fg99.mgr.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "rom.dialogs2ram"
* banke vec.1
********|*****|*********************|**************************
rom.dialogs2ram:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank E
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data banke.rom        ; | i  p0 = bank address
              data vec.1            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
rom.dialogs2ram.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fb.dumpdirty"
* bank6 vec.33
********|*****|*********************|**************************
fb.dumpdirty:
        mov   @fb.dumpdirty.vector,@trmpvector
        b     @_trampoline.bank6.ret ; pane.vdpdump: try a partial dump of the flagged rows before falling back to the full dump (WIP-dirtyrow-redraw)
fb.dumpdirty.vector:
        data  bankx.exttab+0

***************************************************************
* Stub for "edk.act.cmdb.am.toggle"
* bankc vec.1
********|*****|*********************|**************************
edk.act.cmdb.am.toggle:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.1            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.append"
* bankc vec.2
********|*****|*********************|**************************
edk.act.cmdb.append:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.2            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.autoinsert"
* bankc vec.3
********|*****|*********************|**************************
edk.act.cmdb.autoinsert:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.3            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.cfg.clip"
* bankc vec.4
********|*****|*********************|**************************
edk.act.cmdb.cfg.clip:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.4            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.char"
* bankc vec.5
********|*****|*********************|**************************
edk.act.cmdb.char:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.5            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.clear"
* bankc vec.6
********|*****|*********************|**************************
edk.act.cmdb.clear:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.6            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.clock"
* bankc vec.7
********|*****|*********************|**************************
edk.act.cmdb.clock:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.7            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.close.about"
* bankc vec.8
********|*****|*********************|**************************
edk.act.cmdb.close.about:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.8            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "Close dialog" action
* bankc vec.9
********|*****|*********************|**************************
edk.act.cmdb.close.dialog:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.9            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.del_char"
* bankc vec.10
********|*****|*********************|**************************
edk.act.cmdb.del_char:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.10            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.end"
* bankc vec.11
********|*****|*********************|**************************
edk.act.cmdb.end:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.11            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.delete"
* bankc vec.12
********|*****|*********************|**************************
edk.act.cmdb.file.delete:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.12            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.1"
* bankc vec.13
********|*****|*********************|**************************
edk.act.cmdb.file.directory.1:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.13            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.2"
* bankc vec.14
********|*****|*********************|**************************
edk.act.cmdb.file.directory.2:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.14            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.3"
* bankc vec.15
********|*****|*********************|**************************
edk.act.cmdb.file.directory.3:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.15            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.4"
* bankc vec.16
********|*****|*********************|**************************
edk.act.cmdb.file.directory.4:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.16            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.5"
* bankc vec.17
********|*****|*********************|**************************
edk.act.cmdb.file.directory.5:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.17            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.6"
* bankc vec.18
********|*****|*********************|**************************
edk.act.cmdb.file.directory.6:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.18            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.7"
* bankc vec.19
********|*****|*********************|**************************
edk.act.cmdb.file.directory.7:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.19            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.8"
* bankc vec.20
********|*****|*********************|**************************
edk.act.cmdb.file.directory.8:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.20            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.9"
* bankc vec.21
********|*****|*********************|**************************
edk.act.cmdb.file.directory.9:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.21            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.ide1"
* bankc vec.22
********|*****|*********************|**************************
edk.act.cmdb.file.directory.ide1:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.22            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.ide2"
* bankc vec.23
********|*****|*********************|**************************
edk.act.cmdb.file.directory.ide2:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.23            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.ide3"
* bankc vec.24
********|*****|*********************|**************************
edk.act.cmdb.file.directory.ide3:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.24            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.scs1"
* bankc vec.25
********|*****|*********************|**************************
edk.act.cmdb.file.directory.scs1:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.25            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.scs2"
* bankc vec.26
********|*****|*********************|**************************
edk.act.cmdb.file.directory.scs2:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.26            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.scs3"
* bankc vec.27
********|*****|*********************|**************************
edk.act.cmdb.file.directory.scs3:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.27            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.directory.tipi"
* bankc vec.28
********|*****|*********************|**************************
edk.act.cmdb.file.directory.tipi:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.28            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.new"
* bankc vec.29
********|*****|*********************|**************************
edk.act.cmdb.file.new:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.29            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.file.run"
* bankc vec.30
********|*****|*********************|**************************
edk.act.cmdb.file.run:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.30            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.find.search"
* bankc vec.31
********|*****|*********************|**************************
edk.act.cmdb.find.search:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.31            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.font1"
* bankc vec.32
********|*****|*********************|**************************
edk.act.cmdb.font1:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data vec.32            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.font2"
* bankc vec.33
********|*****|*********************|**************************
edk.act.cmdb.font2:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+0  ; | i  p1 = Vector in bankx.exttab (slot 33)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.goto"
* bankc vec.34
********|*****|*********************|**************************
edk.act.cmdb.goto:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+2  ; | i  p1 = Vector in bankx.exttab (slot 34)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.home"
* bankc vec.35
********|*****|*********************|**************************
edk.act.cmdb.home:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+4  ; | i  p1 = Vector in bankx.exttab (slot 35)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.insert"
* bankc vec.36
********|*****|*********************|**************************
edk.act.cmdb.insert:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+6  ; | i  p1 = Vector in bankx.exttab (slot 36)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.left"
* bankc vec.37
********|*****|*********************|**************************
edk.act.cmdb.left:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+8  ; | i  p1 = Vector in bankx.exttab (slot 37)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.linelen"
* bankc vec.38
********|*****|*********************|**************************
edk.act.cmdb.linelen:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+10  ; | i  p1 = Vector in bankx.exttab (slot 38)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.lineterm.toggle"
* bankc vec.39
********|*****|*********************|**************************
edk.act.cmdb.lineterm.toggle:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+12  ; | i  p1 = Vector in bankx.exttab (slot 39)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.load"
* bankc vec.40
********|*****|*********************|**************************
edk.act.cmdb.load:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+14  ; | i  p1 = Vector in bankx.exttab (slot 40)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.load.pick"
* bankc vec.41
********|*****|*********************|**************************
edk.act.cmdb.load.pick:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+16  ; | i  p1 = Vector in bankx.exttab (slot 41)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.lock"
* bankc vec.42
********|*****|*********************|**************************
edk.act.cmdb.lock:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+18  ; | i  p1 = Vector in bankx.exttab (slot 42)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.pick.next"
* bankc vec.43
********|*****|*********************|**************************
edk.act.cmdb.pick.next:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+20  ; | i  p1 = Vector in bankx.exttab (slot 43)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.pick.prev"
* bankc vec.44
********|*****|*********************|**************************
edk.act.cmdb.pick.prev:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+22  ; | i  p1 = Vector in bankx.exttab (slot 44)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.print"
* bankc vec.45
********|*****|*********************|**************************
edk.act.cmdb.print:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+24  ; | i  p1 = Vector in bankx.exttab (slot 45)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.proceed"
* bankc vec.46
********|*****|*********************|**************************
edk.act.cmdb.proceed:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+26  ; | i  p1 = Vector in bankx.exttab (slot 46)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.right"
* bankc vec.47
********|*****|*********************|**************************
edk.act.cmdb.right:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+28  ; | i  p1 = Vector in bankx.exttab (slot 47)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.save"
* bankc vec.48
********|*****|*********************|**************************
edk.act.cmdb.save:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+30  ; | i  p1 = Vector in bankx.exttab (slot 48)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "Show buffer list in CMDB pane"
* bankc vec.49
********|*****|*********************|**************************
edk.act.cmdb.show:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; every caller reaches the moved action by bare tail
        ; (keymap data-word dispatch through `b *tmp2`, and the
        ; dialog trampolines' trailing branch), and the moved
        ; action hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+32  ; | i  p1 = Vector in bankx.exttab (slot 49)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.unlock"
* bankc vec.50
********|*****|*********************|**************************
edk.act.cmdb.unlock:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+34  ; | i  p1 = Vector in bankx.exttab (slot 50)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.cmdb.updir"
* bankc vec.51
********|*****|*********************|**************************
edk.act.cmdb.updir:
        ;------------------------------------------------------
        ; Tail-safe cross-bank entry (S2 wave-1 cmdb reorg):
        ; the keymap reaches this action as a data-word through
        ; the bare-tail dispatcher (`b *tmp2`), and the moved
        ; handler hook-exits without returning - so no frame may
        ; be pushed here. The call-completing generated stub
        ; forms invert that contract; this raw block restores
        ; the pre-move resident-label behaviour exactly.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank C
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+36  ; | i  p1 = Vector in bankx.exttab (slot 51)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "debounce SP-repair landing" - S2 ALT-1 pilot
* bank1 vec.18
********|*****|*********************|**************************
edk.act.cmdb.debounce.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot): the
        ; bank-C tail-safe debounce mirror farjmps HERE instead
        ; of straight at tmgr1 (bank-1 slot 12). tmgr1 never
        ; unwinds - it is the immortal kernel scheduler loop -
        ; so repair the value-stack temps (+8) and consume the
        ; farjump-stack words (+4) BEFORE the multi-frame
        ; kthread walk starts; then bare-tail to the resident
        ; debounce entry (edk.key.hook.asm equ chain
        ; hookok -> tmgr1, >2F2E) with pristine-equivalent
        ; stack state. Slot 18 was TRAP before this pilot.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edkey.keyscan.hook.debounce ; equ -> hookok -> tmgr1

***************************************************************
* Stub for "edk.act.top SP-repair landing" - S2 fleet V-a
* bank1 vec.15
********|*****|*********************|**************************
edk.act.top.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 fleet V-a; ALT-1 pilot pattern):
        ; the bank-C tail-safe mirror for edk.act.top (goto top of
        ; file) farjmps HERE instead of straight at the resident
        ; action. The resident target never unwinds through
        ; rom.farjump.return (tail-exit class), so repair the
        ; value-stack temps (+8) and consume the farjump-stack words
        ; (+4) BEFORE the action runs; then bare-tail to the resident
        ; label with pristine-equivalent stack state. Slot 15 was
        ; retargeted from the resident label to this shim via the
        ; registry (address level; resident bank-1 consumers branch
        ; by label and are unaffected).
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.top             ; Bare-tail to the resident action

***************************************************************
* Stub for "edkey.fb.goto.toprow SP-repair landing" - S2 fleet V-a
* bank1 vec.16
********|*****|*********************|**************************
edkey.fb.goto.toprow.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 fleet V-a; ALT-1 pilot pattern):
        ; the bank-C tail-safe mirror for edkey.fb.goto.toprow
        ; (position cursor at @parm1 line/@parm2 row) farjmps HERE
        ; instead of straight at the resident routine. The resident
        ; target never unwinds through rom.farjump.return (tail-exit
        ; class), so repair the value-stack temps (+8) and consume
        ; the farjump-stack words (+4) BEFORE the routine runs; then
        ; bare-tail to the resident label with pristine-equivalent
        ; stack state. Slot 16 was retargeted from the resident label
        ; to this shim via the registry (address level; resident
        ; bank-1 consumers branch by label and are unaffected).
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edkey.fb.goto.toprow    ; Bare-tail to the resident routine

***************************************************************
* Stub for "edk.act.goto SP-repair landing" - S2 fleet V-a
* bank1 vec.17
********|*****|*********************|**************************
edk.act.goto.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 fleet V-a; ALT-1 pilot pattern):
        ; the bank-C tail-safe mirror for edk.act.goto (goto the line
        ; numbered in @parm1; find-search no-match path) farjmps HERE
        ; instead of straight at the resident action. The resident
        ; target never unwinds through rom.farjump.return (tail-exit
        ; class), so repair the value-stack temps (+8) and consume the
        ; farjump-stack words (+4) BEFORE the action runs; then
        ; bare-tail to the resident label with pristine-equivalent
        ; stack state. Slot 17 was retargeted from the resident label
        ; to this shim via the registry (address level; resident
        ; bank-1 consumers branch by label and are unaffected).
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.goto            ; Bare-tail to the resident action
