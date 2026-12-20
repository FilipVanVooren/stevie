* FILE......: rom.stubs.bank5.asm
* Purpose...: Bank 5 stubs for functions in other banks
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
* Stub for "edb.line.unpack"
* bank1 vec.4
********|*****|*********************|**************************
edb.line.unpack:
        mov   @edb.line.unpack.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
edb.line.unpack.vector:
        data  vec.4

***************************************************************
* Stub for "fb.vdpdump"
* bank1 vec.7
********|*****|*********************|**************************
fb.vdpdump:
        mov   @fb.vdpdump.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
fb.vdpdump.vector:
        data  vec.7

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
* Stub for "cmdb.dialog.close"
* bank6 vec.19
********|*****|*********************|**************************
cmdb.dialog.close:
        mov   @cmdb.dialog.close.vector,@trmpvector
        b     @_trampoline.bank6.ret ; Longjump
cmdb.dialog.close.vector:
        data  vec.19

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
* Stub for "fm.savefile"
* bank2 vec.4
********|*****|*********************|**************************
fm.savefile:
        mov   @fm.savefile.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fm.savefile.vector:
        data  vec.4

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
* Stub for "fh.file.write.rec"
* bank2 vec.16
********|*****|*********************|**************************
fh.file.write.rec:
        mov   @fh.file.write.rec.vector,@trmpvector
        jmp   _trampoline.bank2.ret ; Longjump
fh.file.write.rec.vector:
        data  vec.16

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
* Stub for "fb.goto.nextmatch"
* bank4 vec.22
********|*****|*********************|**************************
fb.goto.nextmatch:
        mov   @fb.goto.nextmatch.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
fb.goto.nextmatch.vector:
        data  vec.22

***************************************************************
* Stub for "pane.botline.busy.on"
* bank4 vec.28
********|*****|*********************|**************************
pane.botline.busy.on:
        mov   @pane.botline.busy.on.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.botline.busy.on.vector:
        data  vec.28

***************************************************************
* Stub for "pane.botline.busy.off"
* bank4 vec.29
********|*****|*********************|**************************
pane.botline.busy.off:
        mov   @pane.botline.busy.off.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.botline.busy.off.vector:
        data  vec.29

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
* Stub for "pane.colorscheme.botline"
* bank4 vec.32
********|*****|*********************|**************************
pane.colorscheme.botline:
        mov   @pane.colorscheme.botline.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.colorscheme.botline.vector:
        data  vec.32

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
* Stub for "tv.set.font"
* bank6 vec.7
********|*****|*********************|**************************
tv.set.font:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data vec.7            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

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
* Stub for "cfg.fav.init"
* bank6 vec.14
********|*****|*********************|**************************
cfg.fav.init:
        mov   @cfg.fav.init.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
cfg.fav.init.vector:
        data  vec.14

***************************************************************
* Stub for "cfg.fav.load"
* bank6 vec.15
********|*****|*********************|**************************
cfg.fav.load:
        mov   @cfg.fav.load.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
cfg.fav.load.vector:
        data  vec.15

***************************************************************
* Stub for "sams.pool.free"
* bank6 vec.27
********|*****|*********************|**************************
sams.pool.free:
        mov   @sams.pool.free.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
sams.pool.free.vector:
        data  vec.27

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
* Stub for "edb.file.ixfree"
* bank8 vec.9
********|*****|*********************|**************************
edb.file.ixfree:
        mov   @edb.file.ixfree.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Return the index run above its base on new file
edb.file.ixfree.vector:
        data  vec.9

***************************************************************
* Stub for "edb.file.reseed"
* bank8 vec.12
********|*****|*********************|**************************
edb.file.reseed:
        mov   @edb.file.reseed.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Reset the active slot to a clean New file on new file
edb.file.reseed.vector:
        data  vec.12
