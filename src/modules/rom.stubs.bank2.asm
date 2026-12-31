* FILE......: rom.stubs.bank2.asm
* Purpose...: Bank 2 stubs for functions in other banks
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
* Stub for "pane.errline.hide"
* bank1 vec.8
********|*****|*********************|**************************
pane.errline.hide:
        mov   @pane.errline.hide.vector,@trmpvector
        jmp   _trampoline.bank1.ret ; Longjump
pane.errline.hide.vector:
        data  vec.8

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
* Stub for "dialog.fav.to.open"
* bank9 vec.6
********|*****|*********************|**************************
dialog.fav.to.open:
        mov   @dialog.fav.to.open.vector,@trmpvector
        jmp   _trampoline.bank9.ret ; Hand a directory catalog over to the file dialog
dialog.fav.to.open.vector:
        data  vec.6

***************************************************************
* Stub for "sams.gc.compact"
* bank9 vec.16
********|*****|*********************|**************************
sams.gc.compact:
        mov   @sams.gc.compact.vector,@trmpvector
        jmp   _trampoline.bank9.ret ; GC Phase-2 trigger: one compaction pass on a pool-side load failure (repair-and-retry)
sams.gc.compact.vector:
        data  vec.16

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
* Stub for "pane.cmdb.show"
* bank4 vec.41
********|*****|*********************|**************************
pane.cmdb.show:
        mov   @pane.cmdb.show.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.cmdb.show.vector:
        data  bankx.exttab+16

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
* Stub for "pane.filebrowser.colbar"
* bank4 vec.39
********|*****|*********************|**************************
pane.filebrowser.colbar:
        mov   @pane.filebrowser.colbar.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.filebrowser.colbar.vector:
        data  bankx.exttab+12

***************************************************************
* Stub for "pane.filebrowser.colbar.remove"
* bank4 vec.40
********|*****|*********************|**************************
pane.filebrowser.colbar.remove:
        mov   @pane.filebrowser.colbar.remove.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; Longjump
pane.filebrowser.colbar.remove.vector:
        data  bankx.exttab+14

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
* Stub for "edb.clear.sams"
* bank5 vec.1
********|*****|*********************|**************************
edb.clear.sams:
        mov   @edb.clear.sams.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
edb.clear.sams.vector:
        data  vec.1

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
* Stub for "fm.clock.off"
* bank5 vec.16
********|*****|*********************|**************************
fm.clock.off:
        mov   @fm.clock.off.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
fm.clock.off.vector:
        data  vec.16

***************************************************************
* Stub for "cfg.hist.add"
* bank5 vec.20
********|*****|*********************|**************************
cfg.hist.add:
        mov   @cfg.hist.add.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Longjump
cfg.hist.add.vector:
        data  vec.20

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
* Stub for "vdp.dump.patterns"
* bank6 vec.1
********|*****|*********************|**************************
vdp.dump.patterns:
        mov   @vdp.dump.patterns.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
vdp.dump.patterns.vector:
        data  vec.1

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
* Stub for "vdp.cursor.tat.cmdb.hide"
* bank6 vec.6
********|*****|*********************|**************************
vdp.cursor.tat.cmdb.hide:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data vec.6            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
vdp.cursor.tat.cmdb.hide.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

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
tv.set.font.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cfg.fav.toggle"
* bank6 vec.12
********|*****|*********************|**************************
cfg.fav.toggle:
        mov   @cfg.fav.toggle.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Flag or unflag a favorite
cfg.fav.toggle.vector:
        data  vec.12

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
* Stub for "mem.run.ea5"
* bank7 vec.6
********|*****|*********************|**************************
mem.run.ea5:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 7
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank7.rom        ; | i  p0 = bank address
              data vec.6            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
mem.run.ea5.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "sams.pool.extend"
* bank6 vec.29
********|*****|*********************|**************************
sams.pool.extend:
        mov   @sams.pool.extend.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Longjump
sams.pool.extend.vector:
        data  vec.29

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
* Stub for "edb.file.ixensure"
* bank8 vec.8
********|*****|*********************|**************************
edb.file.ixensure:
        mov   @edb.file.ixensure.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Index run growth at page boundaries (loader)
edb.file.ixensure.vector:
        data  vec.8

***************************************************************
* Stub for "edb.file.prepare"
* bank8 vec.7
********|*****|*********************|**************************
edb.file.prepare:
        mov   @edb.file.prepare.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Open flow: prepare the target slot (dedupe/Q4/runs/reset)
edb.file.prepare.vector:
        data  vec.7

***************************************************************
* Stub for "edb.file.winrestore"
* bank8 vec.10
********|*****|*********************|**************************
edb.file.winrestore:
        mov   @edb.file.winrestore.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Windows to the active file's mapping (load/save exits)
edb.file.winrestore.vector:
        data  vec.10

***************************************************************
* Stub for "edb.file.loaddone"
* bank8 vec.11
********|*****|*********************|**************************
edb.file.loaddone:
        mov   @edb.file.loaddone.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Load epilogue: winrestore + FCB snapshot (EOF)
edb.file.loaddone.vector:
        data  vec.11

***************************************************************
* Stub for "edb.file.close"
* bank8 vec.21
********|*****|*********************|**************************
edb.file.close:
        mov   @edb.file.close.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Orphan rollback: failed load releases its prepared slot (close case B)
edb.file.close.vector:
        data  vec.21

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
* Stub for "fm.browse.fname.set"
* bank3 vec.42
********|*****|*********************|**************************
fm.browse.fname.set:
        mov   @fm.browse.fname.set.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; catalog filename preset - residual bank-2 caller (edk.cmdb.fav.toggle) after the browse quartet moved to bank 3 (WIP-open-into-buffer rebalance)
fm.browse.fname.set.vector:
        data  bankx.exttab+18
