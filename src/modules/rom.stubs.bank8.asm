* FILE......: rom.stubs.bank8.asm
* Purpose...: Bank 8 stubs for functions in other banks
*
* GENERATED FILE - DO NOT EDIT. Content and block order are derived
* from build/vector-registry.txt; edit the registry (or re-run
* 'gen_vectors.py extract' after moving code) and regenerate with:
*     python3 build/tools/gen_vectors.py generate
* The build aborts on drift ('gen_vectors.py check'). Exception that
* stays hand-written: rom.stubs.bankx.asm (conditional SAMS stubs).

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
* Stub for "fb.restore"
* bank4 vec.6
********|*****|*********************|**************************
fb.restore:
        mov   @fb.restore.vector,@trmpvector
        b     @_trampoline.bank4.ret ; Longjump
fb.restore.vector:
        data  vec.6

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
* Stub for "sams.pool.alloc"
* bank6 vec.26
********|*****|*********************|**************************
sams.pool.alloc:
        mov   @sams.pool.alloc.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; edb.file.prepare: carve a file's text/index runs
sams.pool.alloc.vector:
        data  vec.26

***************************************************************
* Stub for "sams.pool.free"
* bank6 vec.27
********|*****|*********************|**************************
sams.pool.free:
        mov   @sams.pool.free.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; edb.file.prepare: return the text run if the index alloc fails
sams.pool.free.vector:
        data  vec.27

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
* Stub for "sams.pool.extend"
* bank6 vec.29
********|*****|*********************|**************************
sams.pool.extend:
        mov   @sams.pool.extend.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; edb.file.ixensure: grow the index run one page
sams.pool.extend.vector:
        data  vec.29

***************************************************************
* Stub for "sams.pool.allocix"
* bank6 vec.30
********|*****|*********************|**************************
sams.pool.allocix:
        mov   @sams.pool.allocix.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; edb.file.prepare: index run from the pool top
sams.pool.allocix.vector:
        data  vec.30

***************************************************************
* Stub for "error.display"
* bank4 vec.35
********|*****|*********************|**************************
error.display:
        mov   @error.display.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; edb.file.prepare: resource-full message
error.display.vector:
        data  bankx.exttab+4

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
        jmp   _trampoline.bank1.ret ; edb.file.flushrow: pack the uncommitted framebuffer row before the FCB snapshot
edb.line.pack.fb.vector:
        data  vec.3
