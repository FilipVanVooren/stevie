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
        b     @_trampoline.bank6.ret ; edb.file.prepare: carve a file's text/index runs
sams.pool.alloc.vector:
        data  vec.26

***************************************************************
* Stub for "sams.pool.free"
* bank6 vec.27
********|*****|*********************|**************************
sams.pool.free:
        mov   @sams.pool.free.vector,@trmpvector
        b     @_trampoline.bank6.ret ; edb.file.prepare: return the text run if the index alloc fails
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
        b     @_trampoline.bank6.ret ; edb.file.ixensure: grow the index run one page
sams.pool.extend.vector:
        data  vec.29

***************************************************************
* Stub for "sams.pool.allocix"
* bank6 vec.30
********|*****|*********************|**************************
sams.pool.allocix:
        mov   @sams.pool.allocix.vector,@trmpvector
        b     @_trampoline.bank6.ret ; edb.file.prepare: index run from the pool top
sams.pool.allocix.vector:
        data  vec.30

***************************************************************
* Stub for "sams.pool.allocg"
* bank6 vec.32
********|*****|*********************|**************************
sams.pool.allocg:
        mov   @sams.pool.allocg.vector,@trmpvector
        b     @_trampoline.bank6.ret ; edb.file.ixreloc: guarded block for a relocated index run (WIP §23)
sams.pool.allocg.vector:
        data  vec.32

***************************************************************
* Stub for "cmdb.dialog.close"
* bank6 vec.19
********|*****|*********************|**************************
cmdb.dialog.close:
        mov   @cmdb.dialog.close.vector,@trmpvector
        b     @_trampoline.bank6.ret ; quit dialog F9: back to the editor (WIP §17.5)
cmdb.dialog.close.vector:
        data  vec.19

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
        b     @_trampoline.bank1.ret ; edb.file.flushrow: pack the uncommitted framebuffer row before the FCB snapshot
edb.line.pack.fb.vector:
        data  vec.3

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
* Stub for "fm.delfile"
* bank2 vec.12
********|*****|*********************|**************************
fm.delfile:
        mov   @fm.delfile.vector,@trmpvector
        b     @_trampoline.bank2.ret ; fm.delfile.guard: proceed path - the file is not open, delete it
fm.delfile.vector:
        data  vec.12

***************************************************************
* Stub for "fm.savefile"
* bank2 vec.4
********|*****|*********************|**************************
fm.savefile:
        mov   @fm.savefile.vector,@trmpvector
        b     @_trampoline.bank2.ret ; edb.file.saveall: save one buffer under its own descriptor
fm.savefile.vector:
        data  vec.4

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
* Stub for "edk.act.home"
* bank1 vec.13
********|*****|*********************|**************************
edk.act.home:
        mov   @edk.act.home.vector,@trmpvector
        b     @_trampoline.bank1.ret ; edk.fb.del: cursor home after a line delete
edk.act.home.vector:
        data  vec.13

***************************************************************
* Stub for "edk.act.up"
* bank1 vec.14
********|*****|*********************|**************************
edk.act.up:
        mov   @edk.act.up.vector,@trmpvector
        b     @_trampoline.bank1.ret ; edk.fb.del: cursor up after a line delete
edk.act.up.vector:
        data  vec.14

***************************************************************
* Stub for "fb.refresh"
* bank4 vec.7
********|*****|*********************|**************************
fb.refresh:
        mov   @fb.refresh.vector,@trmpvector
        b     @_trampoline.bank4.ret ; edk.fb.del: refresh after deleting at end of buffer (bindirect: the jmp form fell out of trampoline range once the §24 stubs shifted the section)
fb.refresh.vector:
        data  vec.7

***************************************************************
* Stub for "edb.line.del"
* bank5 vec.9
********|*****|*********************|**************************
edb.line.del:
        mov   @edb.line.del.vector,@trmpvector
        b     @_trampoline.bank5.ret ; edk.fb.del: delete the line in the editor buffer
edb.line.del.vector:
        data  vec.9

***************************************************************
* Stub for "edb.clear.sams"
* bank5 vec.1
********|*****|*********************|**************************
edb.clear.sams:
        mov   @edb.clear.sams.vector,@trmpvector
        b     @_trampoline.bank5.ret ; edb.file.close: the last buffer closed becomes a New file
edb.clear.sams.vector:
        data  vec.1

***************************************************************
* Stub for "vdp.cursor.tat"
* bank6 vec.5
********|*****|*********************|**************************
vdp.cursor.tat:
        mov   @vdp.cursor.tat.vector,@trmpvector
        b     @_trampoline.bank6.ret ; edk.fb.mov.word: cursor shape after a word step (not @task.vdp.cursor - its farjump carries a fixed bankid)
vdp.cursor.tat.vector:
        data  vec.5

***************************************************************
* Stub for "fb.markrow"
* bank6 vec.34
********|*****|*********************|**************************
fb.markrow:
        mov   @fb.markrow.vector,@trmpvector
        b     @_trampoline.bank6.ret ; edk.fb.del: flag the edited row for the partial VDP dump (WIP-dirtyrow-redraw)
fb.markrow.vector:
        data  bankx.exttab+2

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
* Stub for "edk.act.quit.enter"
* bank9 vec.10
********|*****|*********************|**************************
edk.act.quit.enter:
        mov   @edk.act.quit.enter.vector,@trmpvector
        jmp   _trampoline.bank9.ret ; quit-dialog ENTER body (save-all/rescan/restore/retry re-raise) - bank 8 sits at its headroom ceiling, the flow lives in bank 9 (seq 33c precedent)
edk.act.quit.enter.vector:
        data  vec.10
