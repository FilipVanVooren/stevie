* FILE......: rom.stubs.bank6.asm
* Purpose...: Bank 6 stubs for functions in other banks
*
* GENERATED FILE - DO NOT EDIT. Content and block order are derived
* from build/vector-registry.txt; edit the registry (or re-run
* 'gen_vectors.py extract' after moving code) and regenerate with:
*     python3 build/tools/gen_vectors.py generate
* The build aborts on drift ('gen_vectors.py check'). Exception that
* stays hand-written: rom.stubs.bankx.asm (conditional SAMS stubs).

***************************************************************
* Stub for "pane.colorscheme.index"
* bank4 vec.33
********|*****|*********************|**************************
pane.colorscheme.index:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 4
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank4.rom        ; | i  p0 = bank address
              data bankx.exttab+0   ; | i  p1 = Vector in bankx.exttab (slot 33)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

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
* Stub for "edkey.keyscan.hook.debounce"
* bank1 vec.12
********|*****|*********************|**************************
edkey.keyscan.hook.debounce:
        mov   @edkey.keyscan.hook.debounce.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
edkey.keyscan.hook.debounce.vector:
        data  vec.12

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
* Stub for "file.vmem"
* bank2 vec.13
********|*****|*********************|**************************
file.vmem:
        mov   @file.vmem.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
file.vmem.vector:
        data  vec.13

***************************************************************
* Stub for "fh.file.open"
* bank2 vec.14
********|*****|*********************|**************************
fh.file.open:
        mov   @fh.file.open.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fh.file.open.vector:
        data  vec.14

***************************************************************
* Stub for "fh.file.read.rec"
* bank2 vec.15
********|*****|*********************|**************************
fh.file.read.rec:
        mov   @fh.file.read.rec.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fh.file.read.rec.vector:
        data  vec.15

***************************************************************
* Stub for "fh.file.close"
* bank2 vec.17
********|*****|*********************|**************************
fh.file.close:
        mov   @fh.file.close.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fh.file.close.vector:
        data  vec.17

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
* Stub for "cmdb.cmd.cursor_eol"
* bank3 vec.26
********|*****|*********************|**************************
cmdb.cmd.cursor_eol:
        mov   @cmdb.cmd.cursor_eol.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
cmdb.cmd.cursor_eol.vector:
        data  vec.26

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
* Stub for "fm.browse.fname.set"
* bank3 vec.42
********|*****|*********************|**************************
fm.browse.fname.set:
        mov   @fm.browse.fname.set.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; Longjump
fm.browse.fname.set.vector:
        data  bankx.exttab+18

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
* Stub for "pane.cmdb.hide"
* bank4 vec.36
********|*****|*********************|**************************
pane.cmdb.hide:
        mov   @pane.cmdb.hide.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
pane.cmdb.hide.vector:
        data  bankx.exttab+6

***************************************************************
* Stub for "edb.block.match"
* bank5 vec.10
********|*****|*********************|**************************
edb.block.match:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 5
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank5.rom        ; | i  p0 = bank address
              data vec.10           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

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
* Stub for "cfg.line.read"
* bank5 vec.23
********|*****|*********************|**************************
cfg.line.read:
        mov   @cfg.line.read.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
cfg.line.read.vector:
        data  vec.23

***************************************************************
* Stub for "cfg.line.clear"
* bank5 vec.24
********|*****|*********************|**************************
cfg.line.clear:
        mov   @cfg.line.clear.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
cfg.line.clear.vector:
        data  vec.24

***************************************************************
* Stub for "cfg.file.open"
* bank5 vec.26
********|*****|*********************|**************************
cfg.file.open:
        mov   @cfg.file.open.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
cfg.file.open.vector:
        data  vec.26

***************************************************************
* Stub for "cfg.file.close"
* bank5 vec.27
********|*****|*********************|**************************
cfg.file.close:
        mov   @cfg.file.close.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
cfg.file.close.vector:
        data  vec.27

***************************************************************
* Stub for "cfg.save.record"
* bank5 vec.28
********|*****|*********************|**************************
cfg.save.record:
        mov   @cfg.save.record.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
cfg.save.record.vector:
        data  vec.28
