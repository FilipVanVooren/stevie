* FILE......: rom.stubs.bankc.asm
* Purpose...: Bank C stubs for functions in other banks
*
* GENERATED FILE - DO NOT EDIT. Content and block order are derived
* from build/vector-registry.txt; edit the registry (or re-run
* 'gen_vectors.py extract' after moving code) and regenerate with:
*     python3 build/tools/gen_vectors.py generate
* The build aborts on drift ('gen_vectors.py check'). Exception that
* stays hand-written: rom.stubs.bankx.asm (conditional SAMS stubs).

***************************************************************
* Stub for "fm.directory"
* bank2 vec.6
********|*****|*********************|**************************
fm.directory:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data vec.6            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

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
* Stub for "fm.newfile"
* bank2 vec.5
********|*****|*********************|**************************
fm.newfile:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data vec.5            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fm.run.ea5"
* bank2 vec.3
********|*****|*********************|**************************
fm.run.ea5:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data vec.3            ; | i  p1 = Vector with target address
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
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 2
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank2.rom        ; | i  p0 = bank address
              data vec.4            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.cfg.fname"
* bank3 vec.29
********|*****|*********************|**************************
cmdb.cfg.fname:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.29           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.cmd.clear"
* bank3 vec.22
********|*****|*********************|**************************
cmdb.cmd.clear:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.22           ; | i  p1 = Vector with target address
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
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.26           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.cmd.delete"
* bank3 vec.35
********|*****|*********************|**************************
cmdb.cmd.delete:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data bankx.exttab+4   ; | i  p1 = Vector in bankx.exttab (slot 35)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.cmd.getlength"
* bank3 vec.23
********|*****|*********************|**************************
cmdb.cmd.getlength:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.23           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.cmd.insert"
* bank3 vec.34
********|*****|*********************|**************************
cmdb.cmd.insert:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data bankx.exttab+2   ; | i  p1 = Vector in bankx.exttab (slot 34)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.cmd.preset"
* bank3 vec.24
********|*****|*********************|**************************
cmdb.cmd.preset:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.24           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "cmdb.refresh_prompt"
* bank3 vec.21
********|*****|*********************|**************************
cmdb.refresh_prompt:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.21           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fm.browse.fname.next"
* bank3 vec.41
********|*****|*********************|**************************
fm.browse.fname.next:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data bankx.exttab+16  ; | i  p1 = Vector in bankx.exttab (slot 41)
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
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data bankx.exttab+14  ; | i  p1 = Vector in bankx.exttab (slot 40)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fm.browse.updir"
* bank3 vec.43
********|*****|*********************|**************************
fm.browse.updir:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data bankx.exttab+20  ; | i  p1 = Vector in bankx.exttab (slot 43)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fm.lineterm"
* bank3 vec.30
********|*****|*********************|**************************
fm.lineterm:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.30           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "tibasic.am.toggle"
* bank3 vec.28
********|*****|*********************|**************************
tibasic.am.toggle:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.28           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "tv.autoinsert.toggle"
* bank3 vec.31
********|*****|*********************|**************************
tv.autoinsert.toggle:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.31           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "tv.clock.toggle"
* bank3 vec.32
********|*****|*********************|**************************
tv.clock.toggle:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data vec.32           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "tv.linelen.toggle"
* bank3 vec.33
********|*****|*********************|**************************
tv.linelen.toggle:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 3
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank3.rom        ; | i  p0 = bank address
              data bankx.exttab+0   ; | i  p1 = Vector in bankx.exttab (slot 33)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "fb.keep.cursor"
* bank4 vec.42
********|*****|*********************|**************************
fb.keep.cursor:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 4
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank4.rom        ; | i  p0 = bank address
              data bankx.exttab+18  ; | i  p1 = Vector in bankx.exttab (slot 42)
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
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 4
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank4.rom        ; | i  p0 = bank address
              data vec.7            ; | i  p1 = Vector with target address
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
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 4
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank4.rom        ; | i  p0 = bank address
              data bankx.exttab+6   ; | i  p1 = Vector in bankx.exttab (slot 36)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "pane.cmdb.show"
* bank4 vec.41
********|*****|*********************|**************************
pane.cmdb.show:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 4
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank4.rom        ; | i  p0 = bank address
              data bankx.exttab+16  ; | i  p1 = Vector in bankx.exttab (slot 41)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "pane.filebrowser.hilight"
* bank4 vec.38
********|*****|*********************|**************************
pane.filebrowser.hilight:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 4
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank4.rom        ; | i  p0 = bank address
              data bankx.exttab+10  ; | i  p1 = Vector in bankx.exttab (slot 38)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "edb.find.search"
* bank5 vec.14
********|*****|*********************|**************************
edb.find.search:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 5
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank5.rom        ; | i  p0 = bank address
              data vec.14           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "edb.lock"
* bank5 vec.11
********|*****|*********************|**************************
edb.lock:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 5
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank5.rom        ; | i  p0 = bank address
              data vec.11           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "edb.unlock"
* bank5 vec.12
********|*****|*********************|**************************
edb.unlock:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 5
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank5.rom        ; | i  p0 = bank address
              data vec.12           ; | i  p1 = Vector with target address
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
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data vec.19           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "error.display"
* bank6 vec.36
********|*****|*********************|**************************
error.display:
        .pushregs 0                 ; Push return address and registers on stack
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
error.display.exit:
        .popregs 0                  ; Pop registers and return to caller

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
* Stub for "vdp.cursor.tat"
* bank6 vec.5
********|*****|*********************|**************************
vdp.cursor.tat:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 6
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data vec.5            ; | i  p1 = Vector with target address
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
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Call function in bank 8
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank8.rom        ; | i  p0 = bank address
              data vec.13           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.delfile.guard.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* Stub for "pane.cursor.blink"
* bank9 vec.14
********|*****|*********************|**************************
pane.cursor.blink:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call function in bank 9
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data vec.14           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

***************************************************************
* Stub for "edkey.keyscan.hook.debounce" - tail-safe mirror
* bank1 vec.18
********|*****|*********************|**************************
edkey.keyscan.hook.debounce:
        ;------------------------------------------------------
        ; Tail-safe debounce mirror (S2 wave-1 ALT-1 pilot;
        ; replaces the push-framed inline form at this registry
        ; position): moved bank-C actions reach this local label
        ; by bare tail (b @edkey.keyscan.hook.debounce), so no
        ; frame may be pushed here - the inline form's saved-r11
        ; word stranded on every tail entry (deficit word #5 of
        ; the sealed 9-word arithmetic). The farjump now lands
        ; on bank-1 slot 18 - the SP-repair landing shim - NOT
        ; slot 12/tmgr1 directly: tmgr1 is the immortal kernel
        ; scheduler loop (timers_tmgr.asm tmgr12 -> jmp tmgr1)
        ; and never unwinds through rom.farjump.return, so the
        ; landing shim must restore R9 and the farjump stack
        ; BEFORE the multi-frame kthread walk starts, or the
        ; KSCAN leak assertion fires at the next frame boundary.
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank 1
              data bank1.rom        ; | i  p0 = bank address
              data vec.18           ; | i  p1 = SP-repair landing (slot 18)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.top" - tail-safe mirror (S2 fleet V-a)
* bank1 vec.15
********|*****|*********************|**************************
edk.act.top:
        ;------------------------------------------------------
        ; Tail-safe mirror (S2 fleet V-a; replaces the push-framed
        ; inline form at this registry position): moved bank-C
        ; handlers reach this label by bare tail (b @edk.act.top -
        ; six sites: cfg.clip, file.delete, file.load, file.new,
        ; lock, unlock), so no frame may be pushed here - the
        ; inline form's saved-r11 word would strand on every tail
        ; entry. The farjump lands on bank-1 slot 15 - the SP-repair
        ; landing shim - NOT the resident action directly: the
        ; resident target is a tail-exit callee (never unwinds
        ; through rom.farjump.return), so the landing shim must
        ; restore R9 and the farjump stack BEFORE the action runs,
        ; or the KSCAN leak assertion fires at the next frame
        ; boundary. Resident bank-1 consumers branch to the label
        ; directly and are unaffected (retarget is slot-address
        ; level only; external-name set unchanged).
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank 1
              data bank1.rom        ; | i  p0 = bank address
              data vec.15           ; | i  p1 = SP-repair landing (slot 15)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edkey.fb.goto.toprow" - tail-safe mirror (S2 fleet V-a)
* bank1 vec.16
********|*****|*********************|**************************
edkey.fb.goto.toprow:
        ;------------------------------------------------------
        ; Tail-safe mirror (S2 fleet V-a; replaces the push-framed
        ; inline form at this registry position): moved bank-C
        ; handlers reach this label by bare tail (b @edkey.fb.goto.toprow
        ; - three sites: file.append, file.insert, goto), so no frame
        ; may be pushed here - the inline form's saved-r11 word would
        ; strand on every tail entry. The farjump lands on bank-1 slot
        ; 16 - the SP-repair landing shim - NOT the resident routine
        ; directly: the resident target is a tail-exit callee (never
        ; unwinds through rom.farjump.return), so the landing shim
        ; must restore R9 and the farjump stack BEFORE the routine
        ; runs, or the KSCAN leak assertion fires at the next frame
        ; boundary. Resident bank-1 consumers branch to the label
        ; directly and are unaffected (retarget is slot-address level
        ; only; external-name set unchanged).
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank 1
              data bank1.rom        ; | i  p0 = bank address
              data vec.16           ; | i  p1 = SP-repair landing (slot 16)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edk.act.goto" - tail-safe mirror (S2 fleet V-a)
* bank1 vec.17
********|*****|*********************|**************************
edk.act.goto:
        ;------------------------------------------------------
        ; Tail-safe mirror (S2 fleet V-a; replaces the push-framed
        ; inline form at this registry position): the moved bank-C
        ; find-search handler reaches this label by bare tail (b
        ; @edk.act.goto - one site: find.search no-match path), so
        ; no frame may be pushed here - the inline form's saved-r11
        ; word would strand on every tail entry. The farjump lands
        ; on bank-1 slot 17 - the SP-repair landing shim - NOT the
        ; resident action directly: the resident target is a
        ; tail-exit callee (never unwinds through rom.farjump.return),
        ; so the landing shim must restore R9 and the farjump stack
        ; BEFORE the action runs, or the KSCAN leak assertion fires
        ; at the next frame boundary. Resident bank-1 consumers
        ; branch to the label directly and are unaffected (retarget
        ; is slot-address level only; external-name set unchanged).
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank 1
              data bank1.rom        ; | i  p0 = bank address
              data vec.17           ; | i  p1 = SP-repair landing (slot 17)
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit - unreachable while the hook-exit contract holds
        ;------------------------------------------------------
        b     @cpu.crash            ; Loud failure if the contract breaks

***************************************************************
* Stub for "edb.line.pack.fb"
* bank1 vec.3
********|*****|*********************|**************************
edb.line.pack.fb:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Call function in bank 1
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank1.rom        ; | i  p0 = bank address
              data vec.3            ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.line.pack.fb.exit:
        .popregs 0                  ; Pop registers and return to caller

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
* Stub for "Show buffer list in CMDB pane" - SP-repair shim
* bankc vec.49
********|*****|*********************|**************************
edk.act.cmdb.show.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved show action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 49 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.show       ; Bare-tail to the moved action

***************************************************************
* Stub for "Close dialog" action - SP-repair shim
* bankc vec.9
********|*****|*********************|**************************
edk.act.cmdb.close.dialog.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved close-dialog action
        ; hook-exits (tail -> debounce -> tmgr1) and never
        ; unwinds, so repair both leaks here, then bare-tail to
        ; the real action with a pristine-equivalent stack.
        ; Slot 9 is retargeted from the action label to this
        ; shim via the registry. Sole consumer: the bank-1 raw
        ; tail-safe stub bank1-10-edk.act.cmdb.close.dialog.blk.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.close.dialog ; Bare-tail to the moved action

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
* Stub for "edk.act.cmdb.am.toggle" - SP-repair shim
* bankc vec.1
********|*****|*********************|**************************
edk.act.cmdb.am.toggle.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 1 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.am.toggle       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.append" - SP-repair shim
* bankc vec.2
********|*****|*********************|**************************
edk.act.cmdb.append.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 2 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.append       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.autoinsert" - SP-repair shim
* bankc vec.3
********|*****|*********************|**************************
edk.act.cmdb.autoinsert.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 3 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.autoinsert       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.char" - SP-repair shim
* bankc vec.5
********|*****|*********************|**************************
edk.act.cmdb.char.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 5 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.char       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.clear" - SP-repair shim
* bankc vec.6
********|*****|*********************|**************************
edk.act.cmdb.clear.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 6 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.clear       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.clock" - SP-repair shim
* bankc vec.7
********|*****|*********************|**************************
edk.act.cmdb.clock.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 7 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.clock       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.del_char" - SP-repair shim
* bankc vec.10
********|*****|*********************|**************************
edk.act.cmdb.del_char.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 10 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.del_char       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.end" - SP-repair shim
* bankc vec.11
********|*****|*********************|**************************
edk.act.cmdb.end.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 11 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.end       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.home" - SP-repair shim
* bankc vec.35
********|*****|*********************|**************************
edk.act.cmdb.home.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 35 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.home       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.insert" - SP-repair shim
* bankc vec.36
********|*****|*********************|**************************
edk.act.cmdb.insert.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 36 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.insert       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.left" - SP-repair shim
* bankc vec.37
********|*****|*********************|**************************
edk.act.cmdb.left.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 37 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.left       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.linelen" - SP-repair shim
* bankc vec.38
********|*****|*********************|**************************
edk.act.cmdb.linelen.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 38 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.linelen       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.right" - SP-repair shim
* bankc vec.47
********|*****|*********************|**************************
edk.act.cmdb.right.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 47 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.right       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.pick.next" - SP-repair shim
* bankc vec.43
********|*****|*********************|**************************
edk.act.cmdb.pick.next.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 43 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.pick.next       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.pick.prev" - SP-repair shim
* bankc vec.44
********|*****|*********************|**************************
edk.act.cmdb.pick.prev.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 44 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.pick.prev       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.load.pick" - SP-repair shim
* bankc vec.41
********|*****|*********************|**************************
edk.act.cmdb.load.pick.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 41 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.load.pick       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.1" - SP-repair shim
* bankc vec.13
********|*****|*********************|**************************
edk.act.cmdb.file.directory.1.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 13 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.1       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.2" - SP-repair shim
* bankc vec.14
********|*****|*********************|**************************
edk.act.cmdb.file.directory.2.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 14 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.2       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.3" - SP-repair shim
* bankc vec.15
********|*****|*********************|**************************
edk.act.cmdb.file.directory.3.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 15 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.3       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.4" - SP-repair shim
* bankc vec.16
********|*****|*********************|**************************
edk.act.cmdb.file.directory.4.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 16 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.4       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.5" - SP-repair shim
* bankc vec.17
********|*****|*********************|**************************
edk.act.cmdb.file.directory.5.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 17 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.5       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.6" - SP-repair shim
* bankc vec.18
********|*****|*********************|**************************
edk.act.cmdb.file.directory.6.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 18 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.6       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.7" - SP-repair shim
* bankc vec.19
********|*****|*********************|**************************
edk.act.cmdb.file.directory.7.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 19 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.7       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.8" - SP-repair shim
* bankc vec.20
********|*****|*********************|**************************
edk.act.cmdb.file.directory.8.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 20 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.8       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.9" - SP-repair shim
* bankc vec.21
********|*****|*********************|**************************
edk.act.cmdb.file.directory.9.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 21 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.9       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.ide1" - SP-repair shim
* bankc vec.22
********|*****|*********************|**************************
edk.act.cmdb.file.directory.ide1.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 22 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.ide1       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.ide2" - SP-repair shim
* bankc vec.23
********|*****|*********************|**************************
edk.act.cmdb.file.directory.ide2.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 23 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.ide2       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.ide3" - SP-repair shim
* bankc vec.24
********|*****|*********************|**************************
edk.act.cmdb.file.directory.ide3.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 24 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.ide3       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.scs1" - SP-repair shim
* bankc vec.25
********|*****|*********************|**************************
edk.act.cmdb.file.directory.scs1.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 25 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.scs1       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.scs2" - SP-repair shim
* bankc vec.26
********|*****|*********************|**************************
edk.act.cmdb.file.directory.scs2.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 26 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.scs2       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.scs3" - SP-repair shim
* bankc vec.27
********|*****|*********************|**************************
edk.act.cmdb.file.directory.scs3.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 27 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.scs3       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.directory.tipi" - SP-repair shim
* bankc vec.28
********|*****|*********************|**************************
edk.act.cmdb.file.directory.tipi.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 28 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.directory.tipi       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.updir" - SP-repair shim
* bankc vec.51
********|*****|*********************|**************************
edk.act.cmdb.updir.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 51 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.updir       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.new" - SP-repair shim
* bankc vec.29
********|*****|*********************|**************************
edk.act.cmdb.file.new.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 29 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.new       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.run" - SP-repair shim
* bankc vec.30
********|*****|*********************|**************************
edk.act.cmdb.file.run.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 30 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.run       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.file.delete" - SP-repair shim
* bankc vec.12
********|*****|*********************|**************************
edk.act.cmdb.file.delete.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 12 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.file.delete       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.load" - SP-repair shim
* bankc vec.40
********|*****|*********************|**************************
edk.act.cmdb.load.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 40 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.load       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.cfg.clip" - SP-repair shim
* bankc vec.4
********|*****|*********************|**************************
edk.act.cmdb.cfg.clip.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 4 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.cfg.clip       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.close.about" - SP-repair shim
* bankc vec.8
********|*****|*********************|**************************
edk.act.cmdb.close.about.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 8 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.close.about       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.find.search" - SP-repair shim
* bankc vec.31
********|*****|*********************|**************************
edk.act.cmdb.find.search.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 31 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.find.search       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.font1" - SP-repair shim
* bankc vec.32
********|*****|*********************|**************************
edk.act.cmdb.font1.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 32 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.font1       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.font2" - SP-repair shim
* bankc vec.33
********|*****|*********************|**************************
edk.act.cmdb.font2.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 33 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.font2       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.goto" - SP-repair shim
* bankc vec.34
********|*****|*********************|**************************
edk.act.cmdb.goto.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 34 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.goto       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.lineterm.toggle" - SP-repair shim
* bankc vec.39
********|*****|*********************|**************************
edk.act.cmdb.lineterm.toggle.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 39 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.lineterm.toggle       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.lock" - SP-repair shim
* bankc vec.42
********|*****|*********************|**************************
edk.act.cmdb.lock.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 42 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.lock       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.unlock" - SP-repair shim
* bankc vec.50
********|*****|*********************|**************************
edk.act.cmdb.unlock.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 50 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.unlock       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.print" - SP-repair shim
* bankc vec.45
********|*****|*********************|**************************
edk.act.cmdb.print.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 45 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.print       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.proceed" - SP-repair shim
* bankc vec.46
********|*****|*********************|**************************
edk.act.cmdb.proceed.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 46 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.proceed       ; Bare-tail to the moved action

***************************************************************
* Stub for "edk.act.cmdb.save" - SP-repair shim
* bankc vec.48
********|*****|*********************|**************************
edk.act.cmdb.save.via:
        ;------------------------------------------------------
        ; SP-repair landing shim (S2 wave-1 ALT-1 pilot):
        ; rom.farjump pushes tmp0-tmp3 onto the VALUE stack and
        ; r11+source-bank onto the FARJUMP stack (tv.fj.stackpnt),
        ; expecting an UNWINDING target to pop them via
        ; rom.farjump.return. The moved action hook-exits
        ; (tail -> debounce -> tmgr1) and never unwinds, so
        ; repair both leaks here, then bare-tail to the real
        ; action with a pristine-equivalent stack. Instruction
        ; forms verified against tree idioms: ai r9 (spectra2
        ; fio_dsrlnk.asm:70), @tv.fj.stackpnt access
        ; (rom.farjump.asm:67/72). Slot 48 is retargeted from
        ; the action label to this shim via the registry.
        ;------------------------------------------------------
        ai    r9,>8                    ; Pop the 4 stranded farjump temps
        mov   @tv.fj.stackpnt,tmp0     ; Consume the 2 farjump-stack words
        ai    tmp0,>4                  ;   (r11 + source-bank address)
        mov   tmp0,@tv.fj.stackpnt
        b     @edk.act.cmdb.save       ; Bare-tail to the moved action
