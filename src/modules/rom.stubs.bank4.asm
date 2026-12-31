* FILE......: rom.stubs.bank4.asm
* Purpose...: Bank 4 stubs for functions in other banks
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
* Stub for "edb.line.pack.fb"
* bank1 vec.3
********|*****|*********************|**************************
edb.line.pack.fb:
        mov   @edb.line.pack.fb.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
edb.line.pack.fb.vector:
        data  vec.3

***************************************************************
* Stub for "edb.line.unpack.fb"
* bank1 vec.4
********|*****|*********************|**************************
edb.line.unpack.fb:
        mov   @edb.line.unpack.fb.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
edb.line.unpack.fb.vector:
        data  vec.4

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
* Stub for "edb.line.unpack"
* bank1 vec.4
********|*****|*********************|**************************
edb.line.unpack:
        mov   @edb.line.unpack.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
edb.line.unpack.vector:
        data  vec.4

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
* Stub for "cmdb.cmd.cursor_eol"
* bank3 vec.26
********|*****|*********************|**************************
cmdb.cmd.cursor_eol:
        mov   @cmdb.cmd.cursor_eol.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.cursor_eol.vector:
        data  vec.26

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
* Stub for "pane.errline.drawcolor"
* bank6 vec.40
********|*****|*********************|**************************
pane.errline.drawcolor:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data bankx.exttab+14  ; | i  p1 = Vector in bankx.exttab (slot 40)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "pane.errline.hide"
* bank6 vec.39
********|*****|*********************|**************************
pane.errline.hide:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data bankx.exttab+12  ; | i  p1 = Vector in bankx.exttab (slot 39)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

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
* Stub for "vdp.cursor.tat.fb"
* bank6 vec.4
********|*****|*********************|**************************
vdp.cursor.tat.fb:
        mov   @vdp.cursor.tat.fb.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
vdp.cursor.tat.fb.vector:
        data  vec.4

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
* Stub for "pane.filebrowser.preview"
* bank6 vec.22
********|*****|*********************|**************************
pane.filebrowser.preview:
        mov   @pane.filebrowser.preview.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
pane.filebrowser.preview.vector:
        data  vec.22

***************************************************************
* Stub for "edb.file.slottag"
* bank9 vec.12
********|*****|*********************|**************************
edb.file.slottag:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 9
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data vec.12           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fb.dumpdirty"
* bank6 vec.33
********|*****|*********************|**************************
fb.dumpdirty:
        mov   @fb.dumpdirty.vector,@trmpvector
        b     @_trampoline.bank6.ret ; fb.vdpdump: try a partial dump of the flagged rows first (WIP-dirtyrow-redraw)
fb.dumpdirty.vector:
        data  bankx.exttab+0

***************************************************************
* Stub for "fb.markrow"
* bank6 vec.34
********|*****|*********************|**************************
fb.markrow:
        mov   @fb.markrow.vector,@trmpvector
        b     @_trampoline.bank6.ret ; fb.insert.char/fb.replace.char: flag the edited row for the partial VDP dump (WIP-dirtyrow-redraw)
fb.markrow.vector:
        data  bankx.exttab+2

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
* Stub for "tv.flash.screen"
* bank5 vec.17
********|*****|*********************|**************************
tv.flash.screen:
        mov   @tv.flash.screen.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
tv.flash.screen.vector:
        data  vec.17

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
* Stub for "edb.find.scan"
* bank5 vec.22
********|*****|*********************|**************************
edb.find.scan:
        mov   @edb.find.scan.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.find.scan.vector:
        data  vec.22
