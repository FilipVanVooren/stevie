* FILE......: rom.stubs.bank3.asm
* Purpose...: Bank 3 stubs for functions in other banks
*
* GENERATED FILE - DO NOT EDIT. Content and block order are derived
* from build/vector-registry.txt; edit the registry (or re-run
* 'gen_vectors.py extract' after moving code) and regenerate with:
*     python3 build/tools/gen_vectors.py generate
* The build aborts on drift ('gen_vectors.py check'). Exception that
* stays hand-written: rom.stubs.bankx.asm (conditional SAMS stubs).

***************************************************************
* Trampoline bank 1 with return
********|*****|*********************|**************************
_trampoline.bank1.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank 1
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank1.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "tv.clock.start"
* bank1 vec.2
********|*****|*********************|**************************
tv.clock.start:
        mov   @tv.clock.start.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
tv.clock.start.vector:
        data  vec.2

***************************************************************
* Stub for "edb.line.pack"
* bank1 vec.3
********|*****|*********************|**************************
edb.line.pack:
        mov   @edb.line.pack.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
edb.line.pack.vector:
        data  vec.3

***************************************************************
* Stub for "edk.act.cmdb.show"
* bankc vec.49
********|*****|*********************|**************************
edk.act.cmdb.show:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank C
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bankc.rom        ; | i  p0 = bank address
              data bankx.exttab+32  ; | i  p1 = Vector in bankx.exttab (slot 49)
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
        b     @_trampoline.bank6.ret ; Longjump
cmdb.dialog.close.vector:
        data  vec.19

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
* Stub for "fb.refresh"
* bank4 vec.7
********|*****|*********************|**************************
fb.refresh:
        mov   @fb.refresh.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.refresh.vector:
        data  vec.7

***************************************************************
* Stub for "pane.cmdb.show"
* bank4 vec.41
********|*****|*********************|**************************
pane.cmdb.show:
        mov   @pane.cmdb.show.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.cmdb.show.vector:
        data  bankx.exttab+16

***************************************************************
* Stub for "pane.errline.hide"
* bank1 vec.8
********|*****|*********************|**************************
pane.errline.hide:
        mov   @pane.errline.hide.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
pane.errline.hide.vector:
        data  vec.8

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
        mov   @pane.cursor.hide.vector,@trmpvector
        b     @_trampoline.bank9.ret ; Longjump
pane.cursor.hide.vector:
        data  vec.15

***************************************************************
* Stub for "pane.errline.show"
* bank1 vec.11
********|*****|*********************|**************************
pane.errline.show:
        mov   @pane.errline.show.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
pane.errline.show.vector:
        data  vec.11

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
* Stub for "fm.directory"
* bank2 vec.6
********|*****|*********************|**************************
fm.directory:
        mov   @fm.directory.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fm.directory.vector:
        data  vec.6

***************************************************************
* Stub for "fm.clock.read"
* bank2 vec.11
********|*****|*********************|**************************
fm.clock.read:
        mov   @fm.clock.read.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fm.clock.read.vector:
        data  vec.11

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
* Stub for "fb.scan.fname"
* bank9 vec.11
********|*****|*********************|**************************
fb.scan.fname:
        mov   @fb.scan.fname.vector,@trmpvector
        jmp   _trampoline.bank9.ret ; file dialogs (bank 3): default-filename scan - impl moved bank4->bank9 for the bank-4 reclaim; slot bumped 10->11 when #147 took vec.10
fb.scan.fname.vector:
        data  vec.11

***************************************************************
* Stub for "pane.colorscheme.load"
* bank4 vec.31
********|*****|*********************|**************************
pane.colorscheme.load:
        mov   @pane.colorscheme.load.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.colorscheme.load.vector:
        data  vec.31

***************************************************************
* Stub for "pane.botline.keycolor"
* bank4 vec.34
********|*****|*********************|**************************
pane.botline.keycolor:
        mov   @pane.botline.keycolor.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.botline.keycolor.vector:
        data  bankx.exttab+2

***************************************************************
* Stub for "error.display"
* bank6 vec.36
********|*****|*********************|**************************
error.display:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data bankx.exttab+6   ; | i  p1 = Vector in bankx.exttab (slot 36)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "pane.cmdb.hide"
* bank4 vec.36
********|*****|*********************|**************************
pane.cmdb.hide:
        mov   @pane.cmdb.hide.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.cmdb.hide.vector:
        data  bankx.exttab+6

***************************************************************
* Stub for "pane.filebrowser"
* bank4 vec.37
********|*****|*********************|**************************
pane.filebrowser:
        mov   @pane.filebrowser.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.filebrowser.vector:
        data  bankx.exttab+8

***************************************************************
* Stub for "pane.filebrowser.hilight"
* bank4 vec.38
********|*****|*********************|**************************
pane.filebrowser.hilight:
        mov   @pane.filebrowser.hilight.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.filebrowser.hilight.vector:
        data  bankx.exttab+10

***************************************************************
* Stub for "pane.filebrowser.colbar"
* bank4 vec.39
********|*****|*********************|**************************
pane.filebrowser.colbar:
        mov   @pane.filebrowser.colbar.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.filebrowser.colbar.vector:
        data  bankx.exttab+12

***************************************************************
* Stub for "pane.filebrowser.colbar.remove"
* bank4 vec.40
********|*****|*********************|**************************
pane.filebrowser.colbar.remove:
        mov   @pane.filebrowser.colbar.remove.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.filebrowser.colbar.remove.vector:
        data  bankx.exttab+14

***************************************************************
* Stub for "edb.find.replace.start"
* bank4 vec.43
********|*****|*********************|**************************
edb.find.replace.start:
        mov   @edb.find.replace.start.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
edb.find.replace.start.vector:
        data  bankx.exttab+20

***************************************************************
* Stub for "edb.find.replace.one"
* bank4 vec.44
********|*****|*********************|**************************
edb.find.replace.one:
        mov   @edb.find.replace.one.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
edb.find.replace.one.vector:
        data  bankx.exttab+22

***************************************************************
* Stub for "edb.find.replace.skip"
* bank4 vec.45
********|*****|*********************|**************************
edb.find.replace.skip:
        mov   @edb.find.replace.skip.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
edb.find.replace.skip.vector:
        data  bankx.exttab+24

***************************************************************
* Stub for "edb.find.replace.all"
* bank4 vec.46
********|*****|*********************|**************************
edb.find.replace.all:
        mov   @edb.find.replace.all.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
edb.find.replace.all.vector:
        data  bankx.exttab+26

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
* Stub for "pane.clock.time"
* bank5 vec.15
********|*****|*********************|**************************
pane.clock.time:
        mov   @pane.clock.time.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
pane.clock.time.vector:
        data  vec.15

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
* Stub for "vdp.cursor.tat.fb"
* bank6 vec.4
********|*****|*********************|**************************
vdp.cursor.tat.fb:
        mov   @vdp.cursor.tat.fb.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
vdp.cursor.tat.fb.vector:
        data  vec.4

***************************************************************
* Trampoline bank E with return
********|*****|*********************|**************************
_trampoline.banke.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank E
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data banke.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "mem.sams.dialogs.on"
* banke vec.2
********|*****|*********************|**************************
mem.sams.dialogs.on:
        mov   @mem.sams.dialogs.on.vector,@trmpvector
        jmp   _trampoline.banke.ret ; Longjump
mem.sams.dialogs.on.vector:
        data  vec.2

***************************************************************
* Stub for "mem.sams.dialogs.off"
* banke vec.3
********|*****|*********************|**************************
mem.sams.dialogs.off:
        mov   @mem.sams.dialogs.off.vector,@trmpvector
        jmp   _trampoline.banke.ret ; Longjump
mem.sams.dialogs.off.vector:
        data  vec.3

***************************************************************
* Trampoline bank F with return
********|*****|*********************|**************************
_trampoline.bankf.ret:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call routine in bank F
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bankf.rom        ; | i  p0 = bank address
              data >ffff            ; | i  p1 = Vector with target address
                                    ; |         (deref @trmpvector)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "dialog.help.content"
* bankf vec.1
********|*****|*********************|**************************
dialog.help.content:
        mov   @dialog.help.content.vector,@trmpvector
        jmp   _trampoline.bankf.ret ; Longjump
dialog.help.content.vector:
        data  vec.1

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
* Stub for "edb.file.bufrow"
* bank8 vec.19
********|*****|*********************|**************************
edb.file.bufrow:
        mov   @edb.file.bufrow.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Longjump
edb.file.bufrow.vector:
        data  vec.19

***************************************************************
* Stub for "edb.file.name"
* bank8 vec.20
********|*****|*********************|**************************
edb.file.name:
        mov   @edb.file.name.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Longjump
edb.file.name.vector:
        data  vec.20

***************************************************************
* Stub for "edb.file.close"
* bank8 vec.21
********|*****|*********************|**************************
edb.file.close:
        mov   @edb.file.close.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Longjump
edb.file.close.vector:
        data  vec.21

***************************************************************
* Stub for "edb.file.slotsDirty"
* bank8 vec.22
********|*****|*********************|**************************
edb.file.slotsDirty:
        mov   @edb.file.slotsDirty.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Longjump
edb.file.slotsDirty.vector:
        data  vec.22

***************************************************************
* Stub for "edb.file.dirty.list"
* bank8 vec.24
********|*****|*********************|**************************
edb.file.dirty.list:
        mov   @edb.file.dirty.list.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Unsaved-changes dialog: dynamic pending list reuses the M2.5 composer (user prompt enrichment). NOT a duplicate of the bank1 record above: bank1 retains the quit-gate caller (trmp form), this lean record feeds the bank3 dialog stub - both are live, reap neither
edb.file.dirty.list.vector:
        data  vec.24

***************************************************************
* Stub for "edb.file.prepare"
* bank8 vec.7
********|*****|*********************|**************************
edb.file.prepare:
        mov   @edb.file.prepare.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Dialog digit on a free slot: carve it as a New file (target path, WIP §15)
edb.file.prepare.vector:
        data  vec.7

***************************************************************
* Stub for "edb.file.activate"
* bank8 vec.6
********|*****|*********************|**************************
edb.file.activate:
        mov   @edb.file.activate.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; ENTER on an in-use slot: pure activate - the dialog has no command line (WIP dialog rework)
edb.file.activate.vector:
        data  vec.6

***************************************************************
* Stub for "edb.file.showfooter"
* bank8 vec.27
********|*****|*********************|**************************
edb.file.showfooter:
        mov   @edb.file.showfooter.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Buffer-list footer: free SAMS page count (moved from bank 3 - rebalancing playbook)
edb.file.showfooter.vector:
        data  vec.27

***************************************************************
* Stub for "edb.file.syncactive"
* bank8 vec.30
********|*****|*********************|**************************
edb.file.syncactive:
        mov   @edb.file.syncactive.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Buffer dialog opens on live data: refresh the active slot's snapshot first (WIP §24)
edb.file.syncactive.vector:
        data  vec.30

***************************************************************
* Stub for "fb.restore"
* bank4 vec.6
********|*****|*********************|**************************
fb.restore:
        mov   @fb.restore.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Carve redraw: fb.restore after prepare's target path (bindirect: the jmp form is out of trampoline range at the section's tail)
fb.restore.vector:
        data  vec.6
