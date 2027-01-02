* FILE......: rom.stubs.bank9.asm
* Purpose...: Bank 9 stubs for functions in other banks
*
* GENERATED FILE - DO NOT EDIT. Content and block order are derived
* from build/vector-registry.txt; edit the registry (or re-run
* 'gen_vectors.py extract' after moving code) and regenerate with:
*     python3 build/tools/gen_vectors.py generate
* The build aborts on drift ('gen_vectors.py check'). Exception that
* stays hand-written: rom.stubs.bankx.asm (conditional SAMS stubs).

***************************************************************
* Stub for "info.display"
* bank6 vec.37
********|*****|*********************|**************************
info.display:
        mov   @info.display.vector,@trmpvector
        b     @_trampoline.bank6.ret ; FCTN+M save-all result -> info pane (renderer lives in bank 6 with vdp.colors.line)
info.display.vector:
        data  bankx.exttab+8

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
* Stub for "cmdb.cmd.set"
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
* Stub for "cmdb.cmd.getlength"
* bank3 vec.23
********|*****|*********************|**************************
cmdb.cmd.getlength:
        mov   @cmdb.cmd.getlength.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; open-into-buffer parse: how many characters were typed (WIP stage-2b)
cmdb.cmd.getlength.vector:
        data  vec.23

***************************************************************
* Stub for "pane.cmdb.draw"
* bank3 vec.20
********|*****|*********************|**************************
pane.cmdb.draw:
        mov   @pane.cmdb.draw.vector,@trmpvector
        jmp   _trampoline.bank3.ret ; open-into-buffer raise/confirm repaint: paints the pane from the pan* fields, managing the SAMS pages itself (WIP stage-2b)
pane.cmdb.draw.vector:
        data  vec.20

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
* Stub for "fb.cursor.top"
* bank4 vec.15
********|*****|*********************|**************************
fb.cursor.top:
        mov   @fb.cursor.top.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; open-into-buffer proceed: view-sync after the nested load - the classic caller ends via edk.act.top (cursor-top + debounce); replicating just the cursor half keeps the dialog-action return exit (WIP stage-2b)
fb.cursor.top.vector:
        data  vec.15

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
* Stub for "pane.cmdb.show"
* bank4 vec.41
********|*****|*********************|**************************
pane.cmdb.show:
        mov   @pane.cmdb.show.vector,@trmpvector
        b     @_trampoline.bank4.ret ; open-into-buffer raise: re-show the pane after the gate pre-probe hide (WIP stage-2b)
pane.cmdb.show.vector:
        data  bankx.exttab+16

***************************************************************
* Stub for "pane.cmdb.hide"
* bank4 vec.36
********|*****|*********************|**************************
pane.cmdb.hide:
        mov   @pane.cmdb.hide.vector,@trmpvector
        jmp   _trampoline.bank4.ret ; open-into-buffer machinery: hide the picker pane before raising the prompt (WIP stage-2b)
pane.cmdb.hide.vector:
        data  bankx.exttab+6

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
* Stub for "cfg.hist.drop"
* bank5 vec.21
********|*****|*********************|**************************
cfg.hist.drop:
        mov   @cfg.hist.drop.vector,@trmpvector
        jmp   _trampoline.bank5.ret ; Drop history entry
cfg.hist.drop.vector:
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
* Stub for "cfg.fav.drop"
* bank6 vec.13
********|*****|*********************|**************************
cfg.fav.drop:
        mov   @cfg.fav.drop.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; Drop favorite entry
cfg.fav.drop.vector:
        data  vec.13

***************************************************************
* Stub for "cmdb.dialog.close"
* bank6 vec.19
********|*****|*********************|**************************
cmdb.dialog.close:
        mov   @cmdb.dialog.close.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; open-into-buffer cancel action: dismiss the dialog stack of the prompt (WIP stage-2b)
cmdb.dialog.close.vector:
        data  vec.19

***************************************************************
* Stub for "sams.pool.alloc"
* bank6 vec.26
********|*****|*********************|**************************
sams.pool.alloc:
        mov   @sams.pool.alloc.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; GC: allocate a contiguous text block (first-fit ascending)
sams.pool.alloc.vector:
        data  vec.26

***************************************************************
* Stub for "sams.pool.free"
* bank6 vec.27
********|*****|*********************|**************************
sams.pool.free:
        mov   @sams.pool.free.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; GC: return a moved run's old extent
sams.pool.free.vector:
        data  vec.27

***************************************************************
* Stub for "sams.pool.allocg"
* bank6 vec.32
********|*****|*********************|**************************
sams.pool.allocg:
        mov   @sams.pool.allocg.vector,@trmpvector
        jmp   _trampoline.bank6.ret ; GC: allocate a guarded index block (top-down, free page below)
sams.pool.allocg.vector:
        data  vec.32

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
* Stub for "edb.file.name"
* bank8 vec.20
********|*****|*********************|**************************
edb.file.name:
        mov   @edb.file.name.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; open-into-buffer confirm: fetch the outgoing slot's filename
edb.file.name.vector:
        data  vec.20

***************************************************************
* Stub for "edb.file.close"
* bank8 vec.21
********|*****|*********************|**************************
edb.file.close:
        mov   @edb.file.close.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; open-into-buffer replace path: close the outgoing buffer first (D2 confirm-replace)
edb.file.close.vector:
        data  vec.21

***************************************************************
* Stub for "edb.file.slotsDirty"
* bank8 vec.22
********|*****|*********************|**************************
edb.file.slotsDirty:
        mov   @edb.file.slotsDirty.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; open-into-buffer occupied gate: slot state/dirty report
edb.file.slotsDirty.vector:
        data  vec.22

***************************************************************
* Stub for "edb.file.activate"
* bank8 vec.6
********|*****|*********************|**************************
edb.file.activate:
        mov   @edb.file.activate.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; open-into-buffer proceed: activate+redraw the freshly loaded slot - nested callers miss the classic post-action redraw (WIP stage-2b)
edb.file.activate.vector:
        data  vec.6

***************************************************************
* Stub for "edb.file.saveall"
* bank8 vec.26
********|*****|*********************|**************************
edb.file.saveall:
        mov   @edb.file.saveall.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; quit-dialog ENTER: bulk-save core (vectorized for this caller - previously module-internal to bank 8)
edb.file.saveall.vector:
        data  vec.26

***************************************************************
* Stub for "dialog.bufs"
* bank3 vec.51
********|*****|*********************|**************************
dialog.bufs:
        mov   @dialog.bufs.vector,@trmpvector
        b     @_trampoline.bank3.ret ; quit-dialog ENTER retry re-raise: plain call+return form (NOT the bank1 show-stub - its tail edk.act.cmdb.show hook-exits without returning; dialog.bufs draws everything itself and consumes dialog.quitmode on the way)
dialog.bufs.vector:
        data  bankx.exttab+36

***************************************************************
* Stub for "edb.file.dirty.list"
* bank8 vec.24
********|*****|*********************|**************************
edb.file.dirty.list:
        mov   @edb.file.dirty.list.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; quit-dialog ENTER: dirty-slot count after the save-all walk
edb.file.dirty.list.vector:
        data  vec.24

***************************************************************
* Stub for "edb.file.winrestore"
* bank8 vec.10
********|*****|*********************|**************************
edb.file.winrestore:
        mov   @edb.file.winrestore.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; quit-dialog ENTER quit tail: windows to the active file mapping before tv.quit
edb.file.winrestore.vector:
        data  vec.10

***************************************************************
* Stub for "edb.file.prepare"
* bank8 vec.7
********|*****|*********************|**************************
edb.file.prepare:
        mov   @edb.file.prepare.vector,@trmpvector
        jmp   _trampoline.bank8.ret ; Split auto-second-pane: allocate the partner slot before engage re-entry (WIP §15 target path; delegations/split-auto-second/IMPL-DESIGN.md §3) - home vector pre-exists, zero bank-8 additions; shares this helper group (a second helper-bank8 block would duplicate the trampoline def)
edb.file.prepare.vector:
        data  vec.7

***************************************************************
* Stub for "fb.restore"
* bank4 vec.6
********|*****|*********************|**************************
fb.restore:
        mov   @fb.restore.vector,@trmpvector
        b     @_trampoline.bank4.ret ; S1 stage 2: split.paint foreign-activate fallback — full single-view repaint via the standard restore (same bank4 vec.6 target as the existing bank1/3/8 records; multiplicity precedent)
fb.restore.vector:
        data  vec.6

***************************************************************
* Stub for "vdp.colors.line"
* bank6 vec.3
********|*****|*********************|**************************
vdp.colors.line:
        mov   @vdp.colors.line.vector,@trmpvector
        b     @_trampoline.bank6.ret ; split strip/region attribute rows (WIP S1 stage 2; end-of-section + bindirect - the mid-section lean/jmp variant failed trampoline branch range)
vdp.colors.line.vector:
        data  vec.3
