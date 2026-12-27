***************************************************************
* FILE......: edb.file.ixrun.asm
* Purpose...: Index-run lifecycle - ensure, move, free
***************************************************************
* Index-run lifecycle minus relocation: ixensure keeps the active file's
* index run growing (extend, or hand off to edb.file.ixreloc.asm when the
* page above is taken), ixmove copies pages wholesale (>b000 src / >c000
* dst ping-pong), ixfree returns a run to its base page. Relocation lives
* in edb.file.ixreloc.asm; the bitmap machinery in edb.file.bitmap.asm.
*
* Extracted verbatim from edb.file.asm / edb.file.runs.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §35): pure move,
* no logic changes; routine banners kept as-is.

***************************************************************
* edb.file.ixensure
* Grow the active slot's index run to cover a line's page
***************************************************************
*  bl  @edb.file.ixensure      (called via rom.farjump: bank 8, slot 8)
*--------------------------------------------------------------
* INPUT
* @parm1 = Line number whose index slot is about to be written
*         (the loader calls it at every 2048-line boundary)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = 1 - the run covers the line's page (+ margin)
*             0 - the pool is exhausted (caller: "Index full.")
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 (.pushregs 3 - the table-driver convention). The
* bank-6 extend stub preserves tmp0-tmp3 for the caller. The
* needed count and the ixlen field address ride the stack: the
* table remap clobbers tmp0-tmp3.
*--------------------------------------------------------------
* Remarks
* The index resolves page = lopage + line/2048, so the run must
* be contiguous and cover every page the line count reaches.
* Needed pages = line/2048 + 2: the page holding the line, the
* pages below it, and one margin page - the reorg drivers shift
* one slot past the last line and can thereby touch the page
* above the last used one when the line count is an exact
* multiple of 2048 (sams.idx.clear's +1 margin, per file). The
* growth is sams.pool.extend (contiguous: the page above the run
* end, if free) page by page, and ixlen is committed to the FCB
* slot - the run record stays the authority the rebuild marks
* from. cur = >ffff (no active slot) fails: there is no run to
* grow.
********|*****|*********************|**************************
edb.file.ixensure:
        .pushregs 3
        ;------------------------------------------------------
        ; needed = line/2048 + 2 - computed BEFORE the table
        ; remap: _edb.table.enter clobbers tmp0-tmp3, and the
        ; DIV pattern needs tmp0-tmp2 (same registers as
        ; _idx.samspage.get: the quotient lands in tmp1).
        ;------------------------------------------------------
        mov     @parm1,tmp2                 ; line number (LSW)
        clr     tmp1                        ; MSW = 0
        li      tmp0,2048
        div     tmp0,tmp1                   ; tmp1 = line/2048
        inc     tmp1                        ; + the page holding the line
        inc     tmp1                        ; + reorg margin page
        dect    stack
        mov     tmp1,*stack                 ; [needed] across the remap
        ;------------------------------------------------------
        ; The active slot's index run.
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp0
        ci      tmp0,>ffff
        jeq     _edb.file.ixensure.fail     ; No active slot ([needed] only)
        ; Addressing: AI-idiom (the find/bufrow pattern) - the OLD
        ; 'li tmp3,win+slot0; a tmp3,tmp2' left the bare base in tmp3
        ; (A's sum lands in the SECOND operand, §11.12), so every slot
        ; but 0 read slot 0's run and grew THE WRONG FILE'S index (and
        ; on a full pool reported "Index full." for this file) -
        ; WIP §22.1/§23.
        mov     tmp0,tmp3
        sla     tmp3,8                      ; cur * 256
        ai      tmp3,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp3,tmp0                  ; tmp0 = ixstart
        ai      tmp3,2                      ; -> ixlen field
        mov     *stack,tmp1                 ; tmp1 = needed (peek)
        dect    stack
        mov     tmp3,*stack                 ; [&ixlen] across the loop
        mov     *tmp3,tmp2                  ; tmp2 = ixlen
_edb.file.ixensure.loop:
        c       tmp2,tmp1                   ; ixlen vs needed
        jhe     _edb.file.ixensure.done     ; Covered -> commit
        mov     tmp0,@parm1                 ; Run start
        mov     tmp2,@parm2                 ; Run length
        bl      @sams.pool.extend           ; @outparm1 = 1 taken / 0 none
        mov     @outparm1,tmp3
        ci      tmp3,0
        jne     _edb.file.ixensure.extok    ; Page taken
        ;------------------------------------------------------
        ; Extend failed - the page above the run is taken or past
        ; the pool edge (the allocix top-pack guarantees this for
        ; fresh slots). RELOCATE (§23): a bigger guarded block
        ; elsewhere, pages copied wholesale, FCB + resident state
        ; committed. ixreloc leaves the table UNMAPPED and its own
        ; stack frame balanced; on success coverage is satisfied
        ; (want >= needed), so straight to the report.
        ;------------------------------------------------------
        bl      @_edb.file.ixreloc          ; tmp0=old tmp1=needed tmp2=ixlen
        mov     @outparm1,tmp3
        ci      tmp3,0
        jeq     _edb.file.ixensure.fail2    ; No guarded block fits
        ai      stack,4                     ; Pop [&ixlen] + [needed]
        li      tmp1,1
        mov     tmp1,@outparm1
        .popregs 3
_edb.file.ixensure.extok:
        inc     tmp2                        ; The run grew by one page
        b       @_edb.file.ixensure.loop
_edb.file.ixensure.done:
        mov     *stack,tmp3                 ; &ixlen (peek)
        mov     tmp2,*tmp3                  ; Commit ixlen (mapped)
        bl      @_edb.table.exit
        ai      stack,4                     ; Pop [&ixlen] + [needed]
        li      tmp1,1
        mov     tmp1,@outparm1
        .popregs 3
_edb.file.ixensure.fail:                    ; cur = >ffff: [needed] only
        bl      @_edb.table.exit
        ai      stack,2
        clr     @outparm1
        .popregs 3
_edb.file.ixensure.fail2:                   ; extend/relocate failed: [needed][&ixlen]
        bl      @_edb.table.exit            ; (ixreloc already exited - idempotent)
        ai      stack,4
        clr     @outparm1
        .popregs 3

***************************************************************
* _edb.file.ixmove
* Copy whole SAMS pages from one run to another (window ping-pong)
***************************************************************
*  bl  @_edb.file.ixmove        (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = source run start page
* tmp1 = destination run start page
* tmp2 = number of pages to copy (>= 1)
*--------------------------------------------------------------
* OUTPUT
* none - each destination page holds a byte-exact copy of its
* source counterpart
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 only (the caller's frame is .pushregs 3); one stack
* slot carries the paired running page numbers packed as
* (old<<8)|new. Both numbers stay <= >f2, so the per-iteration
* >0101 increment can never carry from the low byte into the high.
*--------------------------------------------------------------
* Remarks
* Per page: map the source into >b000 (idx.top) and the destination
* into >c000 - borrowing the TEXT window - and copy 4 KB word-wise.
* xsams.page.set takes its inputs in tmp0/tmp1 and preserves tmp2+
* (the reorg's mapwindow loop relies on exactly that), so the page
* counter survives the calls. The borrow is invisible outside this
* routine: mapping calls never update the shadow table, and >c000
* is reloaded from tv.sams.c000 before returning (the same
* discipline as mem.sams.dialogs.on/off and the reorg window). The
* caller must guarantee nothing touches the text window between the
* call and the restore - true on the only path (the loader's
* ixensure): the line's record already sits in the text page and the
* next text access happens after ixensure returns. >b000 is left on
* the last source page; the caller re-points it through the shadow
* (ixreloc's table.exit).
********|*****|*********************|**************************
_edb.file.ixmove:
        dect    stack
        mov     r11,*stack                 ; [r11] - the xsams.page.set BLs
                                           ; below are plain calls into the
                                           ; RAM library (>25d6): each one
                                           ; overwrites r11 with its own
                                           ; return point, so the real
                                           ; return address must ride the
                                           ; stack (WIP §23)
        sla     tmp0,8
        a       tmp1,tmp0                   ; tmp0 = (old<<8)|new (sum -> op2)
        dect    stack
        mov     tmp0,*stack                 ; [packed]
_edb.file.ixmove.loop:
        ;---- Map the source page -> >b000 ----
        mov     *stack,tmp0
        srl     tmp0,8                      ; tmp0 = old page number
        li      tmp1,idx.top                ; >b000
        bl      @xsams.page.set
        ;---- Map the destination page -> >c000 (borrowed) ----
        mov     *stack,tmp0
        sla     tmp0,8                      ; Low byte -> high
        swpb    tmp0                        ; tmp0 = new page number
        li      tmp1,>c000
        bl      @xsams.page.set
        ;---- Copy 4 KB: >b000 -> >c000, 2048 words ----
        li      tmp0,idx.top
        li      tmp1,>c000
        li      tmp3,>800                   ; 2048 words
_edb.file.ixmove.cp:
        mov     *tmp0,*tmp1
        ai      tmp0,2
        ai      tmp1,2
        dec     tmp3
        jne     _edb.file.ixmove.cp
        ;---- Advance both page numbers; next page ----
        mov     *stack,tmp3
        ai      tmp3,>0101                  ; +1 to each byte (no cross-carry)
        mov     tmp3,*stack
        dec     tmp2
        jne     _edb.file.ixmove.loop
        ;---- Restore the borrowed text window from the shadow ----
        ai      stack,2                     ; Pop [packed]
        mov     @tv.sams.c000,tmp0
        li      tmp1,>c000
        bl      @xsams.page.set
        mov     *stack+,r11                 ; Real return address (the BL
                                            ; above left its own in r11)
        b       *r11

***************************************************************
* edb.file.ixfree
* Free the active slot's index run above its base page
***************************************************************
*  bl  @edb.file.ixfree        (called via rom.farjump: bank 8, slot 9)
*--------------------------------------------------------------
* INPUT
* none (acts on the active slot)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 (.pushregs 3 - the table-driver convention).
*--------------------------------------------------------------
* Remarks
* edb.clear.sams (^N / new file) calls this after returning the
* text run: the index run shrinks back to its base page (ixlen =
* 1 in the FCB), mirroring the boot seed so the rebuild
* reproduces it exactly. Pages [ixstart+1 .. ixstart+ixlen-1]
* go back to the pool (sams.pool.free counts marked pages, so
* the ledger stays exact even past pages the resident paths
* consumed unmarked). cur = >ffff -> nothing to do. The text run
* is NOT touched here (clear.sams frees it); the multi-file
* newfile Q4 / close paths reuse this for per-slot reclaim.
********|*****|*********************|**************************
edb.file.ixfree:
        .pushregs 3
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp0
        ci      tmp0,>ffff
        jeq     _edb.file.ixfree.exit       ; No active slot
        ; AI-idiom addressing - the old 'li/a' pair left the bare base
        ; in tmp3 (sum lands in op2), freeing SLOT 0's run however many
        ; slots were active: ^N on any buffer but #1 corrupted the boot
        ; buffer's record and leaked its pages (WIP §23).
        mov     tmp0,tmp3
        sla     tmp3,8                      ; cur * 256
        ai      tmp3,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp3,tmp0                  ; tmp0 = ixstart
        ai      tmp3,2                      ; -> ixlen field
        mov     *tmp3,tmp1                  ; tmp1 = ixlen
        ci      tmp1,1
        jhe     _edb.file.ixfree.free       ; ixlen >= 1 (count 0: no-op)
        li      tmp1,1                      ; ixlen = 0 (unreachable): -> 1
        b       @_edb.file.ixfree.reset
_edb.file.ixfree.free:
        dec     tmp1                        ; count = ixlen - 1 (>= 0)
        inc     tmp0                        ; start = ixstart + 1
        mov     tmp0,@parm1
        mov     tmp1,@parm2
        bl      @sams.pool.free             ; count 0 = harmless no-op
_edb.file.ixfree.reset:
        li      tmp2,1
        mov     tmp2,*tmp3                  ; ixlen = 1 (mapped)
_edb.file.ixfree.exit:
        bl      @_edb.table.exit
        .popregs 3

