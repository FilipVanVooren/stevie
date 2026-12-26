***************************************************************
* FILE......: edb.file.asm
* Purpose...: Multi-file buffer management - file activation
*              and open preparation
***************************************************************
* M1 step 4B (WIP-multi-file-buffer.md §3.5): switching the
* editor between up to ten open files. Each open file owns an
* FCB slot (edb.table.asm) holding a snapshot of the resident
* editor state plus its text/index page runs. Activation swaps
* one file for another:
*
*   1. Snapshot the resident (active) file into its slot.
*   2. Restore the target slot into the resident state.
*   3. Rebuild the SAMS page pool bitmap from the FCB run table
*      (§12.7 4B addendum): the bitmap becomes a derived cache
*      of the run records, so the resident bump and
*      _idx.samspage.get never have to mark pages themselves.
*   4. Map the target's current text page at >c000 and its
*      current index page at >b000, keeping the tv.sams.*
*      shadows in sync (the next table access restores >b000
*      from the shadow, so it must name the new index page).
*   5. Redraw the framebuffer for the new file.
*
* The redraw (fb.restore) lives in bank 4; a bank-8 stub
* (rom.stubs.bank8.asm, registry @stubs bank8) trampolines to it
* through the shared bank-4 tail-jump helper, so activate stays
* self-contained. @parm1 carries the cursor position - RAM that
* survives the farjump.
*
* Activation walks the FCB table, so it is a flow-level
* operation (open/close/switch) - never per keystroke - and
* must not run while a SAMS dialog is mapped (§3.2: dialogs.on
* points >b000 at the dialog page without updating the shadow,
* which a table remap + shadow restore would clobber).
***************************************************************
***************************************************************
* edb.file.activate
* Switch the editor to another open file (FCB slot)
***************************************************************
*  bl  @edb.file.activate       (called via rom.farjump: bank 8, slot 6)
*--------------------------------------------------------------
* INPUT
* @parm1 = Target slot index (0-9)
*--------------------------------------------------------------
* OUTPUT
* Resident editor state, the >b000/>c000 windows, the pool
* bitmap and the framebuffer all describe the target file.
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The target slot is held in tmp4,
* which _edb.table.enter/exit and edb.table.save/load leave
* untouched (they only clobber tmp0-tmp3); the active slot
* index travels through @parm1 (RAM) across the enter/exit
* pair, since enter clobbers the tmp registers.
***************************************************************
edb.file.activate:
        .pushregs 4
        mov   @parm1,tmp4                   ; tmp4 = target slot (survives)
        ;------------------------------------------------------
        ; 0. Flush the uncommitted framebuffer row into the SAMS
        ;    text run before anything snapshots (see
        ;    _edb.file.flushrow). prepare flushes too - this copy
        ;    covers direct callers (the M2 buffer-list dialog);
        ;    the second flush is a no-op.
        ;------------------------------------------------------
        bl      @_edb.file.flushrow
        ;------------------------------------------------------
        ; Read the active slot index from the table header.
        ; enter also lazily seeds slot 0 on first access.
        ;------------------------------------------------------
        bl    @_edb.table.enter
        mov   @edb.tbl.cur,@parm1           ; @parm1 = active slot (RAM)
        bl    @_edb.table.exit
        ;------------------------------------------------------
        ; 1. Snapshot the resident file into its own slot,
        ;    2. restore the target slot into the resident state.
        ;------------------------------------------------------
        bl    @edb.table.save               ; save(@parm1 = active slot)
        mov   tmp4,@parm1                   ; @parm1 = target slot
        bl    @edb.table.load               ; load(target)
        ;------------------------------------------------------
        ; 3. Rebuild the pool bitmap from the FCB run table so
        ;    it matches the runs every open file owns.
        ;------------------------------------------------------
        bl    @_edb.file.rebuild
        ;------------------------------------------------------
        ; 4. Map the target's windows. >b000 shows the current
        ;    index page, >c000 the current text page. The
        ;    shadows must follow or the next _edb.table.exit
        ;    would restore the previous file's index page.
        ;------------------------------------------------------
        mov   @idx.sams.page,tmp0
        mov   tmp0,@tv.sams.b000            ; Sync index window shadow
        li    tmp1,>b000
        bl    @xsams.page.set               ; \ i  tmp0 = SAMS page
                                    ; / i  tmp1 = Memory window
        mov   @edb.sams.page,tmp0
        mov   tmp0,@tv.sams.c000            ; Sync text window shadow
        li    tmp1,>c000
        bl    @xsams.page.set
        ;------------------------------------------------------
        ; 5. Redraw for the new file. fb.restore is bank 4 - the
        ;    bank-8 stub trampolines to it. @parm1 carries the
        ;    cursor YX (RAM survives the farjump). The YX is
        ;    REBUILT from the restored view state (WIP §24): the
        ;    slot now carries fb.row (+250) beside fb.column (+234),
        ;    and carrying @wyx over instead would place the cursor
        ;    at the OUTGOING buffer's position. The invariant is
        ;    @wyx = fb.row<<8 | fb.column (the fb.keep.cursor
        ;    formula; the same rebuild the free-slot carve paths
        ;    use); fb.restore writes @parm1 back to @wyx.
        ;------------------------------------------------------
        mov   @fb.row,tmp0                  ; \ rebuild the cursor YX
        sla   tmp0,8
        a     @fb.column,tmp0               ; / A leaves the sum in op2
        mov   tmp0,@parm1                   ; @parm1 = cursor YX
        bl    @fb.restore                   ; Redraw the framebuffer
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        .popregs 4

***************************************************************
* _edb.file.claim
* Claim a specific free slot: state => in use, count++
***************************************************************
*  bl  @_edb.file.claim         (private - prepare's target path)
*--------------------------------------------------------------
* INPUT
* tmp4    = Slot index (0..limit-1); the caller verified the slot
*          free (slotsDirty / the table read).
*--------------------------------------------------------------
* OUTPUT
* tmp3    = 0 - the slot is claimed (state => >ffff, count++);
*          >ffff - the slot is in use, nothing was claimed.
*--------------------------------------------------------------
* Register usage
* One table window; clobbers tmp0-tmp3 (the helpers' contract).
* tmp4 (the slot) survives. r11 does NOT survive the table
* exit: exit is a tail return (it restores r11 and jumps
* through it), so a bl @_edb.table.exit inside this helper
* overwrites r11 with the post-bl address - the same trap
* edb.table.alloc dodges with its .popregs epilogue. Here the
* helper carries r11 and the result on the stack across the
* exit instead: exit tail-calls into the two pops below, which
* reload both and return to the real caller. (The first cut of
* this helper ended "bl exit / b *r11" and spun forever: r11
* pointed back at the b itself - WIP §15.6.)
*--------------------------------------------------------------
* Remarks
* The marker writes mirror edb.table.alloc's found branch word
* for word; the slot addressing is the shared tail's proven
* single-pointer idiom (mov/sla/ai - WIP §15.5), NOT the
* A-instruction form attempt #1 used (§15.2): A leaves its sum
* in the second operand, and the wrong operand order here is the
* corruption class this codebase has hit twice before (the
* dedupe-find draft, the allocix scan).
********|*****|*********************|**************************
_edb.file.claim:
        dect    stack
        mov     r11,*stack                  ; [r11] - survives the exit tail-call
        bl      @_edb.table.enter           ; enter saves/restores r11 itself
        mov     tmp4,tmp0
        sla     tmp0,8                       ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.state
        mov     *tmp0,tmp3                   ; state word
        ci      tmp3,0
        jeq     _edb.file.claim.mark         ; Free: claim it
        li      tmp3,>ffff                   ; In use: claim nothing
        b       @_edb.file.claim.done
_edb.file.claim.mark:
        li      tmp3,>ffff
        mov     tmp3,*tmp0                   ; state = in use
        mov     @edb.tbl.count,tmp3
        inc     tmp3
        mov     tmp3,@edb.tbl.count          ; count++
        clr     tmp3                         ; success
_edb.file.claim.done:
        dect    stack
        mov     tmp3,*stack                  ; [result] - exit clobbers tmp0-tmp3
        bl      @_edb.table.exit             ; tail-calls into the pops below
        mov     *stack+,tmp3                 ; the result
        mov     *stack+,r11                  ; the real return address
        b       *r11

***************************************************************
* edb.file.prepare
* Prepare a slot for opening a file (dedupe, Q4, runs, reset)
***************************************************************
*  bl  @edb.file.prepare       (called via rom.farjump: bank 8, slot 7)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to the length-prefixed filename descriptor
*          (device + filename), as fm.loadfile receives it.
*          Carve callers have no descriptor: the word is
*          carried on the stack and restored at exit, unused.
* @parm2 = Target-slot request (WIP §15): >ffff - no target,
*          the normal open flow; < edb.table.limit - carve that
*          slot as a New file (the caller must have verified it
*          free). Read in the prologue and stashed on the stack:
*          the calls below (flushrow's bank-1 stub alone)
*          clobber @parm2. Callers that do not use a target
*          (fm.loadfile) must set >ffff explicitly.
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Slot index (0..limit-1) of a freshly prepared
*            slot - the caller proceeds with the load into it;
*            >ffff  the file is already open: its slot is
*                   activated (full switch, redraw included),
*                   the caller skips the load;
*            >fffe  prepare failed (table full or the pool is
*                   exhausted) - nothing was allocated, the
*                   caller shows the memory-full message.
* @outparm2 = 0 (reserved; the action fits in @outparm1 for v1)
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). tmp4 carries the slot index (cur /
* the new slot) across every call - the table helpers, the
* bank-6 stubs and film clobber only tmp0-tmp3. The caller's
* filename descriptor is saved on the stack and restored at
* exit (the pool stubs use @parm1 as scratch).
*--------------------------------------------------------------
* Remarks
* The open flow of WIP-multi-file-buffer.md §12.5, minus the
* load itself (the caller does it):
*
*   1. Flush the uncommitted framebuffer row into the text run,
*      then snapshot the outgoing buffer into its slot - its edits
*      are preserved, not destroyed (the point of multi-file; the
*      row flush is what makes the snapshot complete - without it
*      the typed-but-unpacked row dies with the framebuffer,
*      WIP §11.15).
*   2. Dedupe: an already-open file is activated instead
*      (_edb.file.find + edb.file.activate); the caller then
*      skips the load.
*   3. Q4: an untouched "New file" in slot 0 - the only slot in
*      the table, resident not dirty, filename still the
*      "[New file]" pointer edb.init stores - is reused; its
*      boot runs {>20}/{>40} grow into the new file. Otherwise
*      take a free slot (edb.table.alloc).
*   4. Carve a text run of 1 + edb.text.resv pages (ascending
*      first fit - the extra pages are the WIP §32 growth
*      corridor, soft-marked by the rebuild so neighbours stay
*      clear of it; under pool pressure the corridor degrades to
*      the bare page and tight packing returns - honest) + a
*      1-page index run (sams.pool.allocix - from the pool top,
*      clear of the text growth path) and record them in the slot
*      (the run record is written once at open; edb.table.save
*      never touches it). If the index run fails, the text run
*      goes back (sams.pool.free, full allocated extent) and the
*      slot is released.
*   5. Point the resident state at the new slot's runs (>b000/
*      >c000 windows, tv.sams shadows, edb.sams.*), then zero
*      the slot's index run through >b000 - the per-file
*      replacement for sams.idx.clear's single-file range, which
*      must not run for a new slot (it could wipe other open
*      files' runs). The idx.clear.skip one-shot makes tv.reset's
*      idx.init respect that. Order matters: idx.init derives
*      idx.sams.lopage from the tv.sams.b000 shadow, and the
*      zeroing loop's film clobbers tmp0-tmp3.
*   6. tv.reset for the fresh editor. The fresh buffer is clean
*      (edb.init leaves edb.dirty alone; its other callers gate
*      dirty upstream, but prepare may run with the outgoing
*      buffer dirty).
*   7. Snapshot the fresh state into the slot, mark it active
*      (edb.table.save/load) and rebuild the pool bitmap from
*      the run table (_edb.file.rebuild) - the bitmap stays a
*      derived cache of the FCB records (§12.7).
*
* The text run carries no content yet: the caller's load grows
* it through sams.pool.extend; index-run growth (ixlen
* maintenance) arrives with the loader rework.
*
* Target-slot requests (WIP §15, Shape A): @parm2 = >ffff means
* "no target" - the normal flow above runs (dedupe -> Q4 ->
* edb.table.alloc, the FIRST FREE slot). @parm2 <
* edb.table.limit names a SPECIFIC slot: the prologue validates
* it and stashes it on the stack; after the outgoing buffer is
* preserved (steps 0/1) and the bitmap rebuilt (step 1b), step
* 1c claims the target (_edb.file.claim) and runs the shared
* carve tail from .newslot.ok. Dedupe and Q4 have nothing to say
* about a slot the caller verified free, and no file loads into
* it - the slot keeps its [New file] identity. The digit/chord
* handlers are the callers; there is no second copy of the carve
* algorithm - the tail is reached by label, so the entries cannot
* diverge (the parallel-entry shape of attempt #1, WIP §15.2).
********|*****|*********************|**************************
edb.file.prepare:
        .pushregs 4
        ;------------------------------------------------------
        ; 0z. Read + validate the target request NOW (WIP §15):
        ;     the calls below clobber @parm2 (flushrow's bank-1
        ;     stub alone writes it), so the request cannot be
        ;     honoured later from the parm word. >ffff or a slot
        ;     >= edb.table.limit: no target - step 1c runs the
        ;     normal open flow. The validated word rides the
        ;     stack ABOVE the descriptor (pushed second): step
        ;     1c peeks and pops it before the dedupe peeks the
        ;     descriptor, so both paths continue with the frame
        ;     exactly as before and every epilogue stays put.
        ;------------------------------------------------------
        mov     @parm2,tmp0
        ci      tmp0,>ffff
        jeq     _edb.file.prepare.0z.done
        c       @edb.table.limit,tmp0       ; target >= limit? (the cfg.fav
        jle     _edb.file.prepare.0z.none   ; drop idiom: not addressable)
        b       @_edb.file.prepare.0z.done
_edb.file.prepare.0z.none:
        li      tmp0,>ffff
_edb.file.prepare.0z.done:
        dect  stack
        mov   @parm1,*stack                  ; [descriptor] - restore at exit
        dect  stack
        mov     tmp0,*stack                  ; [target] (>ffff = none)
        ;------------------------------------------------------
        ; 0. Flush the uncommitted framebuffer row into the SAMS
        ;    text run before the snapshot: the FCB carries
        ;    pointers, view state and bounds - not the row - and
        ;    the target's fb.restore redraw rebuilds the
        ;    framebuffer from the target's text, so an unflushed
        ;    row would be silently lost (WIP §11.15).
        ;------------------------------------------------------
        bl      @_edb.file.flushrow
        ;------------------------------------------------------
        ; 1. Snapshot the outgoing buffer into its slot (its
        ;    edits are preserved). cur = >ffff (no active slot)
        ;    -> nothing to save.
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp4            ; tmp4 = cur (survives exit)
        bl      @_edb.table.exit
        mov     tmp4,@parm1
        ci      tmp4,>ffff
        jeq     _edb.file.prepare.snapdone   ; No active slot
        bl      @edb.table.save              ; save(cur)
_edb.file.prepare.snapdone:
        ;------------------------------------------------------
        ; 1b. Rebuild the pool bitmap BEFORE any allocation.
        ;     save(cur) refreshed the active slot's txend/idxhi
        ;     to the true tops - the bitmap is the allocator's
        ;     only source of truth, and the resident bump and
        ;     _idx.samspage.get consume pages without marking
        ;     them (the 4A model), so the rebuild is what keeps
        ;     a later pool.alloc from handing out pages the
        ;     active buffer already grew into.
        ;------------------------------------------------------
        bl      @_edb.file.rebuild
        ;------------------------------------------------------
        ; 1c. Target-slot request? (WIP §15, Shape A) - the
        ;     prologue validated @parm2 and stashed the result;
        ;     the outgoing buffer is preserved (steps 0/1) and
        ;     the bitmap rebuilt (step 1b), so the carve can run.
        ;     Pop [target] first: both paths continue with the
        ;     descriptor on top, exactly as the frame was before
        ;     the prologue's extra push.
        ;------------------------------------------------------
        mov     *stack,tmp0                 ; [target] peek
        ai      stack,2                      ; pop it
        ci      tmp0,>ffff
        jeq     _edb.file.prepare.normal     ; No target: the open flow
        mov     tmp0,tmp4                   ; target slot survives the helpers
        bl      @_edb.file.claim            ; state => in use, count++
        ci      tmp3,>ffff
        jeq     _edb.file.prepare.fail.busy ; In use: contract violation -
        ;     the callers gate on the slot state (slotsDirty /
        ;     the table read), so this cannot fire in practice.
        ;     Report resource-full; nothing was claimed. (The
        ;     trampoline keeps the jeq in range - fail.out sits
        ;     past the whole tail.)
        b       @_edb.file.prepare.newslot.ok
_edb.file.prepare.fail.busy:
        b       @_edb.file.prepare.fail.out
_edb.file.prepare.normal:
        ;------------------------------------------------------
        ; 2. Dedupe: is the file already open? (find assumes
        ;    every in-use slot carries a valid edb image - the
        ;    save above guarantees it for the active slot, and
        ;    the lazy table init zeroes slot 0's image.)
        ;------------------------------------------------------
        mov     *stack,@parm1                ; descriptor
        bl      @_edb.file.find              ; @outparm1 = slot / >ffff
        mov     @outparm1,tmp0
        ci      tmp0,>ffff
        jne     _edb.file.prepare.switch     ; Open -> activate it
        ;------------------------------------------------------
        ; rebuild (through _edb.file.mark) clobbers tmp0-tmp4,
        ; so tmp4 no longer holds the active slot the prologue
        ; loaded. Reload cur before the Q4 check - the reuse
        ; path and the shared tail both index the FCB by tmp4.
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp4            ; tmp4 = cur (reload)
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; 3. Q4: reuse an untouched "New file" slot?
        ;------------------------------------------------------
        ci      tmp4,0
        jne     _edb.file.prepare.newslot    ; Active slot != 0
        mov     @edb.dirty,tmp0
        ci      tmp0,0
        jne     _edb.file.prepare.newslot    ; Edited New file
        li      tmp0,txt.newfile
        c       tmp0,@edb.filename.ptr
        jne     _edb.file.prepare.newslot    ; A loaded buffer
        bl      @_edb.table.enter
        mov     @edb.tbl.count,tmp0
        ci      tmp0,1
        jeq     _edb.file.prepare.reuse.mapped ; Slot 0 alone -> reuse
        bl      @_edb.table.exit
        b       @_edb.file.prepare.newslot
_edb.file.prepare.reuse.mapped:
        bl      @_edb.table.exit
_edb.file.prepare.reuse:
        ;------------------------------------------------------
        ; Reuse slot 0 (tmp4 = cur = 0): its boot runs grow into
        ; the new file. The shared tail reads the run record -
        ; the authority for the clear and the window setup -
        ; from the slot's FCB image (tmp4 names the slot and
        ; survives the table helpers, unlike tmp1/tmp2).
        ;------------------------------------------------------
        b       @_edb.file.prepare.windows
_edb.file.prepare.switch:
        ;------------------------------------------------------
        ; Already open: activate that slot (save cur -> load
        ; target -> rebuild -> remap -> redraw) and tell the
        ; caller to skip the load.
        ;------------------------------------------------------
        mov     tmp0,@parm1                  ; target slot
        bl      @edb.file.activate
        li      tmp1,>ffff
        mov     tmp1,@outparm1               ; Switched - skip the load
        clr     @outparm2
        mov     *stack+,@parm1               ; Restore the descriptor
        .popregs 4
_edb.file.prepare.newslot:
        ;------------------------------------------------------
        ; Take a free slot (the default: no target was given).
        ;------------------------------------------------------
        bl      @edb.table.alloc             ; @outparm1 = slot / >ffff
        mov     @outparm1,tmp4
        ci      tmp4,>ffff
        jne     _edb.file.prepare.newslot.ok
        b       @_edb.file.prepare.fail.noslot ; Table full (the FILES
        ;     cap) - show "Too many files.", not the pool's "Index full.";
        ;     then report >fffe. Nothing was allocated, so no run/slot
        ;     release happens first.
_edb.file.prepare.newslot.ok:
        ;------------------------------------------------------
        ; 4. Carve the runs: text of 1 + edb.text.resv pages
        ;    (ascending first fit - the extra pages are the WIP
        ;    §32 growth corridor; under pool pressure degrade to
        ;    the bare 1 page and tight packing returns - honest),
        ;    then 1-page index (allocix - from the pool TOP, so
        ;    the index run never sits directly above the text
        ;    run's growth path; see sams.pool.allocix).
        ;------------------------------------------------------
        li      tmp0,1 + edb.text.resv
        mov     tmp0,@parm1                  ; N = 1 + corridor
        bl      @sams.pool.alloc             ; @outparm1 = start / 0
        mov     @outparm1,tmp1               ; tmp1 = txstart
        ci      tmp1,0
        jne     _edb.file.prepare.tx.full    ; Corridor fit - the
        ;---- degrade: retry the bare 1 page under pressure ----
        li      tmp0,1
        mov     tmp0,@parm1
        bl      @sams.pool.alloc
        mov     @outparm1,tmp1
        ci      tmp1,0
        jne     _edb.file.prepare.deg.ok     ; bare page got
        b       @_edb.file.prepare.fail.tx   ; pool exhausted (the
                                            ; fail handlers sit past
                                            ; the tail - b @ only)
_edb.file.prepare.deg.ok:
        li      tmp3,1                       ; allocated extent
        b       @_edb.file.prepare.tx.ok
_edb.file.prepare.tx.full:
        li      tmp3,1 + edb.text.resv       ; allocated extent
_edb.file.prepare.tx.ok:
        ;---- N rides the stack across allocix + table.enter ----
        dect    stack
        mov     tmp3,*stack                  ; [N] (deepest)
        bl      @sams.pool.allocix           ; @outparm1 = page / 0
        mov     @outparm1,tmp2               ; tmp2 = ixstart
        ci      tmp2,0
        jne     _edb.file.prepare.ix.ok      ; Return the text run
        b       @_edb.file.prepare.fail.ix
_edb.file.prepare.ix.ok:
        ;------------------------------------------------------
        ; Record the runs in the slot (slot i at win + 8 + i*256).
        ; table.enter clobbers tmp0-tmp3, so the run values ride
        ; the stack across it (tmp4 = the slot survives).
        ;------------------------------------------------------
        dect    stack
        mov     tmp2,*stack                  ; [ixstart]
        dect    stack
        mov     tmp1,*stack                  ; [txstart] (top)
        bl      @_edb.table.enter
        mov     *stack+,tmp1                 ; txstart
        mov     *stack+,tmp2                 ; ixstart
        mov     *stack+,tmp3                 ; N (WIP §32)
        mov     tmp4,tmp0
        sla     tmp0,8                       ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     tmp1,*tmp0                   ; txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     tmp3,*tmp0                   ; txlen = allocated extent
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov     tmp1,*tmp0                   ; txend = txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     tmp2,*tmp0                   ; ixstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        li      tmp3,1
        mov     tmp3,*tmp0                   ; ixlen = 1
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.idxhi
        mov     tmp2,*tmp0                   ; idxhi = ixstart
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; 5. Shared tail: window setup + zero the index run.
        ;    The tail reads the run record from the slot's FCB.
        ;------------------------------------------------------
        b       @_edb.file.prepare.windows
_edb.file.prepare.windows:
        ;------------------------------------------------------
        ; 5/6. Shared tail (tmp4 = slot): read the run record
        ;      from the slot's FCB image, point the resident at
        ;      the runs, then zero the index run. The FCB is the
        ;      authority (the reuse path's seed and the newslot
        ;      path's recording both land there), and tmp4 -
        ;      unlike tmp1/tmp2 - survives the table helpers.
        ;      The helpers clobber tmp0-tmp3, so the run values
        ;      ride a stack frame across the exit. The window
        ;      setup comes after: ixclear's film clobbers
        ;      tmp0-tmp3, and the shadows must name the new
        ;      pages before tv.reset anyway - idx.init derives
        ;      lopage from tv.sams.b000, and the skip-path
        ;      window restore re-points >b000 after ixclear
        ;      left it on the last cleared page.
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     *tmp0,tmp1                   ; tmp1 = txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp0,tmp2                   ; tmp2 = ixstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        mov     *tmp0,tmp3                   ; tmp3 = ixlen
        mov     tmp4,tmp0
        sla     tmp0,8                       ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     *tmp0,tmp0                   ; tmp0 = txlen
        dect    stack
        mov     tmp0,*stack                  ; [txlen] (deepest of the four)
        dect    stack
        mov     tmp3,*stack                  ; [ixlen]
        dect    stack
        mov     tmp2,*stack                  ; [ixstart]
        dect    stack
        mov     tmp1,*stack                  ; [txstart] (top)
        bl      @_edb.table.exit
        mov     *stack+,tmp1                 ; txstart
        mov     *stack+,tmp2                 ; ixstart
        mov     tmp2,@tv.sams.b000           ; Shadow: index window = ixstart
        mov     tmp1,@tv.sams.c000           ; Shadow: text window = txstart
        ; Map the windows. Each page is reloaded from its shadow
        ; right before the mapping, so a page.set that clobbers
        ; tmp0 cannot leak into the next mapping (the old
        ; `mov tmp1,tmp0` chained them through the wrong
        ; register and pointed >c000 at the index base / 0).
        mov     @tv.sams.b000,tmp0           ; tmp0 = ixstart
        li      tmp1,>b000
        bl      @xsams.page.set              ; >b000 <- index run base
        mov     @tv.sams.c000,tmp0           ; tmp0 = txstart
        mov     tmp0,@edb.sams.page          ; \ The resident buffer
        mov     tmp0,@edb.sams.lopage        ; |  bounds point at
        mov     tmp0,@edb.sams.hipage        ; /  the text run base
        li      tmp1,>c000
        bl      @xsams.page.set              ; >c000 <- text run base
        ;---- zero the index run ([ixlen] pages from ixstart) ----
        mov     *stack,tmp0                  ; [ixlen] peek
        ci      tmp0,0
        jeq     _edb.file.prepare.windows.noclear
        mov     @tv.sams.b000,tmp3           ; page runner = ixstart
        bl      @_edb.file.prepare.ixclear   ; pops [ixlen]
        b       @_edb.file.prepare.windows.txzero
_edb.file.prepare.windows.noclear:
        ai      stack,2                      ; pop [ixlen] (unreachable: >= 1)
_edb.file.prepare.windows.txzero:
        ;---- zero the text page through >c000 ----
        ; A freshly prepared slot starts empty. The open flow's
        ; DSR read overwrites the page anyway, but the carve flow
        ; (a digit/chord on a free slot, WIP §15) has no load: an
        ; unowned page can hold a previous tenant's tail, and a
        ; New file must start empty - the discipline the chord's
        ; private path carried (§14), now shared by every flow.
        ; txlen is 1 at record time in every flow (the record
        ; step writes 1; the reuse path only reaches an untouched
        ; boot slot), so one page suffices; the 0 guard mirrors
        ; ixclear's. film clobbers r11, but prepare's .popregs 4
        ; restores the link from its frame - the inline-film
        ; discipline the module already uses.
        mov     *stack,tmp0                  ; [txlen] peek
        ci      tmp0,0
        jeq     _edb.file.prepare.windows.txdone
        bl      @film
              data >c000,>00,idx.size
_edb.file.prepare.windows.txdone:
        ai      stack,2                      ; pop [txlen]
        ;------------------------------------------------------
        ; The one-shot skip: tv.reset's idx.init -> sams.idx.clear
        ; must not run its single-file range clear (it could wipe
        ; other open files' index runs); the run is already
        ; zeroed above.
        ;------------------------------------------------------
_edb.file.prepare.skipflag:
        seto    tmp0
        mov     tmp0,@idx.clear.skip
        ;------------------------------------------------------
        ; Fresh editor reset for the new slot (bank 7 stub).
        ; idx.init derives lopage from the shadow (= ixstart);
        ; edb.init's next_free.ptr = edb.top lands on the text
        ; run base mapped at >c000.
        ;------------------------------------------------------
        bl      @tv.reset
        ;------------------------------------------------------
        ; The fresh buffer is clean: edb.init leaves edb.dirty
        ; (and autoinsert) alone - its other callers gate them
        ; upstream, but prepare may run with the outgoing buffer
        ; dirty/inserting. The snapshot below must not carry
        ; that over.
        ;------------------------------------------------------
        clr     @edb.dirty
        clr     @edb.autoinsert
        ;------------------------------------------------------
        ; 7. Snapshot the fresh state into the slot, mark it
        ;    active, rebuild the pool bitmap from the run table.
        ;------------------------------------------------------
        mov     tmp4,@parm1
        bl      @edb.table.save              ; save(slot)
        mov     tmp4,@parm1
        bl      @edb.table.load              ; load(slot): cur, slot.num
        bl      @_edb.file.rebuild           ; Mark the new slot's runs
        ;------------------------------------------------------
        ; 8. Resync the loader's text-run top to the freshly
        ;    activated buffer. fh.file.read.edb sizes its grow
        ;    calls as fh.sams.hipage - edb.sams.lopage + 1, but
        ;    indicator1 copies edb.sams.hipage into
        ;    fh.sams.hipage BEFORE this switch runs - so without
        ;    this the first grow of a multi-file load asked for
        ;    (stale_top - new_base + 1) pages, found them taken,
        ;    and died with "Index full." two records in (WIP §23).
        ;------------------------------------------------------
        mov     @edb.sams.hipage,tmp0
        mov     tmp0,@fh.sams.hipage
        ;------------------------------------------------------
        ; Report: fresh slot prepared - the caller loads into it.
        ;------------------------------------------------------
        mov     tmp4,@outparm1
        clr     @outparm2
        mov     *stack+,@parm1               ; Restore the descriptor
        .popregs 4
_edb.file.prepare.fail.tx:
        ;------------------------------------------------------
        ; The pool could not provide a text run: release the
        ; slot and report failure.
        ;------------------------------------------------------
        mov     tmp4,@parm1
        bl      @edb.table.free
        b       @_edb.file.prepare.fail.out
_edb.file.prepare.fail.ix:
        ;------------------------------------------------------
        ; No room for the index run: return the text run - the
        ; FULL allocated extent, corridor included (WIP §32; [N]
        ; rides on top of the descriptor, so popping it here also
        ; restores the frame fail.out expects) - then the slot.
        ;------------------------------------------------------
        mov     *stack+,tmp0                 ; N = allocated extent
        mov     tmp1,@parm1                  ; start = txstart
        mov     tmp0,@parm2                  ; count = N
        bl      @sams.pool.free
        mov     tmp4,@parm1
        bl      @edb.table.free
_edb.file.prepare.fail.out:
        ;---- Pool exhausted (a text or index run could not be had):
        ;     the loader's "Index full." (txt.memfull.load).
        li      tmp1,txt.memfull.load
        b       @_edb.file.prepare.failmsg
_edb.file.prepare.fail.noslot:
        ;---- Open-file table full (edb.table.limit / STEVCFG FILES
        ;     reached): "Too many files." - a file-COUNT limit, not SAMS
        ;     exhaustion, so it names itself instead of reusing the pool's
        ;     "Index full." (the dedicated string the old note anticipated).
        li      tmp1,txt.err.toomany
_edb.file.prepare.failmsg:
        mov     tmp1,@parm1
        bl      @error.display
        li      tmp1,>fffe
        mov     tmp1,@outparm1
        clr     @outparm2
        mov     *stack+,@parm1               ; Restore the descriptor
        .popregs 4
***************************************************************
* _edb.file.prepare.ixclear
* Zero the pages of a fresh index run through >b000
***************************************************************
*  bl  @_edb.file.prepare.ixclear  (private - prepare only)
*--------------------------------------------------------------
* INPUT
* tmp3    = First page of the run
* [ixlen] = Page count, on the stack (top)
*--------------------------------------------------------------
* OUTPUT
* The run's pages are zeroed; [ixlen] is popped - the caller's
* frame ([descriptor]) is on top afterwards. >b000 is left
* mapped at the last cleared page; the caller's resident setup
* (and the idx.clear.skip window restore inside tv.reset)
* re-points it.
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp3 (film's contract) and the stack it pushes
* itself; tmp4 (the slot) survives film and belongs to the
* caller.
*--------------------------------------------------------------
* Remarks
* The per-file replacement for sams.idx.clear's single-file
* range: exactly the run's pages - no margin page (which could
* belong to another open file) and no full-clear fallback.
* The loop discipline mirrors sams.idx.clear's: the page runner
* is saved on the stack across film (which clobbers tmp0-tmp3),
* the count is peeked and stored back per iteration. ixlen is
* >= 1 at every call site (the seed and prepare write 1; save
* never touches it); a 0 count would loop forever, so the
* reuse path guards it. film also clobbers R11 - it reads its
* parameters through *r11+ and returns through the incremented
* register - so the return address is saved on entry and
* restored on exit exactly like sams.idx.clear does; without
* it the closing b *r11 would land mid-data-words and re-enter
* the loop with a corrupted stack. The entry pops the caller's
* [ixlen] and keeps its own [count] slot; the loop head is a
* separate label (xas99 allows label-only lines as long as two
* are not adjacent).
********|*****|*********************|**************************
_edb.file.prepare.ixclear:
        mov     *stack,tmp0                 ; tmp0 = ixlen (caller's slot)
        ai      stack,2                     ; pop [ixlen]
        dect    stack
        mov     r11,*stack                  ; Save the return address -
                                            ; bl @film clobbers R11
        dect    stack
        mov     tmp0,*stack                 ; [count]
_edb.file.prepare.ixclear.loop:
        mov     tmp3,tmp0                   ; Page to clear
        li      tmp1,>b000                  ; Index window
        bl      @xsams.page.set
        dect    stack
        mov     tmp3,*stack                 ; [page] across film
        bl      @film
              data >b000,>00,idx.size
        mov     *stack+,tmp3                ; Page
        inc     tmp3                        ; Next SAMS page
        mov     *stack,tmp0                 ; Page count (peek)
        dec     tmp0
        mov     tmp0,*stack                 ; Store back (same slot)
        jne     _edb.file.prepare.ixclear.loop
        ai      stack,2                     ; Pop [count]
        mov     *stack+,r11                 ; Restore the return address
        b       *r11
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
* _edb.file.ixreloc
* Relocate the active slot's index run when it cannot grow
***************************************************************
*  bl  @_edb.file.ixreloc       (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = current ixstart of the active slot's index run
* tmp1 = pages needed (the caller's needed count)
* tmp2 = current ixlen (pages to copy)
* The table is MAPPED (the caller's invariant from
* _edb.table.enter).
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = 1 - run relocated: FCB (ixstart/ixlen/idxhi), the
*             resident idx.sams.*, tv.sams.b000 and idx.run.end
*             are committed; the table is left UNMAPPED and
*             shadow-consistent (>b000 shows the run's new
*             current page)
*            0 - no guarded block fits; nothing changed
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 only (the table-driver convention); temporaries ride
* the working stack and are popped before returning. The caller's
* [needed]/[&ixlen] slots are untouched.
*--------------------------------------------------------------
* Remarks
* Why relocate (WIP §23): sams.pool.allocix packs index runs down
* from the pool TOP and runs grow UPWARD through extend - the page
* above an allocix run is out-of-pool (>f3) or another file's run,
* so a fresh-slot run is capped at one page and a file crossing
* 2048 lines died with "Index full." (before the operand fix it
* grew SLOT 0's run instead of its own). The fix: on extend
* failure take a fresh contiguous block of max(needed, 2*ixlen)
* pages - doubling amortises repeat moves - through
* sams.pool.allocg, which additionally requires the page BELOW the
* block to be free, so a relocated run never lands directly above
* anyone's run top and caps its growth (the §11.12 adjacency
* pathology). Then: copy the pages wholesale (>b000 source /
* >c000 destination ping-pong, text window borrowed and restored
* from the shadow), free the old run, shift idx.sams.* /
* tv.sams.b000 / idx.run.end by the delta, and commit the FCB.
* idxhi commits as the run end (new+want-1): over-marking the
* unused tail is harmless (the run is allocated whole anyway) and
* edb.table.save re-establishes the true used top at the next
* snapshot. edb.block.end is NOT refreshed here - loaddone runs a
* full rebuild once the load lands.
* Failure is honest: no guarded block of the requested size fits
* (exhaustion or fragmentation) -> 0, and the caller shows
* "Index full."; compaction is B3/GC territory.
********|*****|*********************|**************************
_edb.file.ixreloc:
        ; r11 rides the frame: the allocg/free calls below leave
        ; the pool module's return point in r11 (the far-stub
        ; convention), so the exits must restore it from the stack -
        ; the bare 'b *r11' form jumped back into the middle of the
        ; allocg continuation and spun there (WIP §23).
        .pushregs 3
        ;---- want = max(needed, 2*ixlen) ----
        mov     tmp2,tmp3
        sla     tmp3,1                      ; 2 * ixlen
        c       tmp1,tmp3                   ; needed vs 2x (flags: needed-2x)
        jlt     _edb.file.ixreloc.want      ; needed < 2x -> want = 2x
        mov     tmp1,tmp3                   ; want = needed
_edb.file.ixreloc.want:
        dect    stack
        mov     tmp3,*stack                 ; [want] across everything below
        bl      @_edb.table.exit            ; Free >b000 for the move (shadow-consistent)
        mov     tmp3,@parm1
        bl      @sams.pool.allocg           ; @outparm1 = start / 0
        mov     @outparm1,tmp1              ; tmp1 = newstart
        ci      tmp1,0
        jeq     _edb.file.ixreloc.fail      ; No guarded block fits
        ;---- Copy the pages, then free the old run. The three
        ; values spill across ixmove (which clobbers tmp0-tmp3);
        ; the pops are LIFO: pages/new/old.
        dect    stack
        mov     tmp0,*stack                 ; [old]
        dect    stack
        mov     tmp1,*stack                 ; [new]
        dect    stack
        mov     tmp2,*stack                 ; [pages]
        bl      @_edb.file.ixmove           ; tmp0=old tmp1=new tmp2=pages
        mov     *stack+,tmp2                ; pages
        mov     *stack+,tmp1                ; new
        mov     *stack+,tmp0                ; old
        ;---- The old run goes back to the pool (marked pages only
        ; count - it was marked when carved).
        mov     tmp0,@parm1
        mov     tmp2,@parm2
        bl      @sams.pool.free             ; Preserves tmp0-tmp2
        ;---- Shift the resident index state + shadow by
        ; delta = new - old (signed word arithmetic; pages fit).
        mov     tmp1,tmp3
        s       tmp0,tmp3                   ; tmp3 = delta (dst-src, dst=op2)
        mov     @idx.sams.lopage,tmp0
        a       tmp3,tmp0                   ; lopage + delta (sum -> op2)
        mov     tmp0,@idx.sams.lopage
        mov     @idx.sams.hipage,tmp0
        a       tmp3,tmp0
        mov     tmp0,@idx.sams.hipage
        mov     @idx.sams.page,tmp0
        a       tmp3,tmp0
        mov     tmp0,@idx.sams.page         ; New current index page
        mov     tmp0,@tv.sams.b000          ; Shadow follows the resident
        ;---- idx.run.end = new + want (exclusive end, the
        ; pool.init/sams.idx.clear semantics).
        mov     *stack,tmp0                ; want (peek; [want] is top)
        a       tmp1,tmp0                   ; tmp0 = new + want (sum -> op2)
        mov     tmp0,@idx.run.end
        ;---- Commit the FCB: ixstart=new, ixlen=want,
        ; idxhi=end-1. [new] spills across table.enter (which
        ; clobbers tmp0-tmp3); [want] stays under it.
        dect    stack
        mov     tmp1,*stack                 ; [new] above [want]
        bl      @_edb.table.enter           ; Map >1f
        mov     *stack+,tmp1                ; new (top=[want])
        mov     *stack,tmp0                ; want (peek)
        mov     @edb.tbl.cur,tmp2
        sla     tmp2,8                      ; cur * 256
        ai      tmp2,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     tmp1,*tmp2                  ; ixstart = new
        ai      tmp2,2                      ; -> ixlen field
        mov     tmp0,*tmp2                  ; ixlen = want
        ai      tmp2,-18                    ; -> idxhi field (offset 228)
        mov     tmp1,tmp3
        a       tmp0,tmp3                   ; tmp3 = new + want
        dec     tmp3
        mov     tmp3,*tmp2                  ; idxhi = run end - 1 (inclusive)
        bl      @_edb.table.exit            ; >b000 <- shadow = new current page
        ai      stack,2                     ; Pop [want]
        li      tmp1,1
        mov     tmp1,@outparm1
        .popregs 3
_edb.file.ixreloc.fail:
        ai      stack,2                     ; Pop [want]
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
***************************************************************
* edb.file.reseed
* Reset the active slot's FCB to a clean New file
***************************************************************
*  bl  @edb.file.reseed        (called via rom.farjump: bank 8, slot 12)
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
* edb.clear.sams (^N / new file) calls this after edb.file.ixfree
* has returned the index run. The slot keeps its base pages but
* must stop identifying as the file it held: otherwise the next
* open of that file dedupes onto the stale slot and "switches"
* to an emptied buffer instead of loading fresh. Clear the inline
* filename (the length byte _edb.file.eqname compares), shrink
* the text run back to its base (txend = txstart, txlen = 1) and
* the index run to its base (idxhi = ixstart, ixlen = 1),
* mirroring the boot seed so the rebuild and the Q4 reuse path
* see a first-class New file. cur = >ffff -> nothing to do.
********|*****|*********************|**************************
edb.file.reseed:
        .pushregs 3
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp0
        ci      tmp0,>ffff
        jeq     _edb.file.reseed.exit       ; No active slot
        ; AI-idiom addressing - same inverted-operand defect as ixfree:
        ; reseed reset SLOT 0's record no matter which slot was active
        ; (WIP §23).
        mov     tmp0,tmp3
        sla     tmp3,8                      ; cur * 256
        ai      tmp3,edb.table.win + edb.table.slot0
        ;---- Clear the inline filename: length byte -> 0 ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.edb + edb.filename - edb.struct
        clr     *tmp1                       ; find never matches an empty name
        ;---- Text run back to base; txlen keeps the corridor ONLY
        ; while it is provably intact (WIP §32): scan the bounded
        ; (<= edb.text.resv) pages above txstart - every one still
        ; marked means the reservation survived edb.clear.sams, keep
        ; txlen; any gap falls back to the bare base page. An earlier
        ; draft counted held pages with an UNBOUNDED walk and
        ; committed a garbage txlen (470!) when its scan ran across
        ; foreign memory - a bounded check cannot run away, and the
        ; fallback equals the historical unconditional reset.
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.txstart
        mov     *tmp1,tmp2                  ; tmp2 = txstart
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.txend
        mov     tmp2,*tmp1                  ; txend = txstart
        ;---- intact check: tmp1 = candidate, tmp0 = countdown,
        ; tmp2 = bitmap-address scratch (tmp3 = &slot stays locked) ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.txlen
        mov     *tmp1,tmp0                  ; tmp0 = old txlen
        dec     tmp0                        ; pages to check above base
        jeq     _edb.file.reseed.txlen.one  ; nothing reserved -> bare page
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.txstart
        mov     *tmp1,tmp1                  ; tmp1 = txstart
_edb.file.reseed.check:
        inc     tmp1                        ; next candidate page
        li      tmp2,sams.pool.bitmap - sams.pool.base
        a       tmp1,tmp2                   ; tmp2 = &bitmap[candidate]
        movb    *tmp2,tmp2                  ; byte (high half)
        ci      tmp2,0
        jeq     _edb.file.reseed.txlen.one  ; gap -> reservation broken
        dec     tmp0
        jne     _edb.file.reseed.check
        ;---- every reserved page survived: keep the old txlen ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.txlen
        mov     *tmp1,tmp2                  ; tmp2 = old txlen (untouched)
        b       @_edb.file.reseed.txlen.write
_edb.file.reseed.txlen.one:
        li      tmp2,1                      ; bare base page
_edb.file.reseed.txlen.write:
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.txlen
        mov     tmp2,*tmp1                  ; commit txlen
        ;---- Index run back to base: idxhi = ixstart, ixlen = 1 ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.ixstart
        mov     *tmp1,tmp2                  ; tmp2 = ixstart
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.idxhi
        mov     tmp2,*tmp1                  ; idxhi = ixstart
        li      tmp2,1
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.ixlen
        mov     tmp2,*tmp1                  ; ixlen = 1
_edb.file.reseed.exit:
        bl      @_edb.table.exit
        .popregs 3
***************************************************************
* edb.file.winrestore
* Restore the editor windows to the active file's mapping
***************************************************************
*  bl  @edb.file.winrestore     (called via rom.farjump: bank 8, slot 10)
*--------------------------------------------------------------
* INPUT
* none (reads the resident idx.sams.page / edb.sams.page)
*--------------------------------------------------------------
* OUTPUT
* none - >b000 shows the active file's current index page and
*         >c000 its current text page; the tv.sams.b000/c000
*         shadows follow, so the next table access restores the
*         right pages.
*--------------------------------------------------------------
* Register usage
* tmp0-tmp1 (.pushregs 2).
*--------------------------------------------------------------
* Remarks
* The per-file replacement for mem.sams.setup.stevie's boot
* layout restore on the load's EOF/abort exits: once files can
* load at txstart != >40, mapping the boot layout (>b000<->>20,
* >c000<->>40) would point the windows at slot 0's pages. Only
* >b000/>c000 are restored: the load flow disturbs nothing else
* (dialogs remap exactly these two windows, and >a000->f000 keep
* their boot pages throughout). The edb.sams.hipage finalization
* stays with the caller (the loader's prexit / the EOF path).
********|*****|*********************|**************************
edb.file.winrestore:
        .pushregs 2
        mov     @idx.sams.page,tmp0
        mov     tmp0,@tv.sams.b000          ; Shadow: index window
        li      tmp1,>b000
        bl      @xsams.page.set
        mov     @edb.sams.page,tmp0
        mov     tmp0,@tv.sams.c000          ; Shadow: text window
        li      tmp1,>c000
        bl      @xsams.page.set
        .popregs 2
***************************************************************
* edb.file.loaddone
* Load epilogue: winrestore + snapshot into the active slot
***************************************************************
*  bl  @edb.file.loaddone       (called via rom.farjump: bank 8, slot 11)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 (.pushregs 3 - the table-driver convention; the
* enter/exit helpers clobber tmp0-tmp3).
*--------------------------------------------------------------
* Remarks
* The fh.file.read.edb EOF path calls this in place of
* mem.sams.setup.stevie: restore the windows to the active
* file's mapping, then snapshot the state into the active slot's
* FCB (table.save(cur)) - the switcher (M2) and activate (save ->
* load) both need an up-to-date FCB; without the save,
* activating a loaded-but-never-saved slot would restore its
* prepare-time fresh state. The caller finalizes
* edb.sams.hipage first (the snapshot's txend reads it).
* cur = >ffff skips the save. The abort path calls winrestore
* only (the aborted slot keeps its prepare-time FCB - coherent;
* reclaim rides with close/reload).
********|*****|*********************|**************************
edb.file.loaddone:
        .pushregs 3
        bl      @edb.file.winrestore
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp1
        ci      tmp1,>ffff
        jeq     _edb.file.loaddone.exit
        mov     tmp1,@parm1
        bl      @edb.table.save              ; save(cur)
_edb.file.loaddone.exit:
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; Recompute the pool bitmap, freecnt and the resident bump
        ; bound from the authoritative run records now that the load
        ; has landed (WIP §23): a relocated index run changed the
        ; marks mid-load, and the loader's per-page block.end bumps
        ; only approximate the true bound until the next prepare.
        ; rebuild is self-contained (own table enter/exit) and cheap
        ; at flow level.
        ;------------------------------------------------------
        bl      @_edb.file.rebuild
        .popregs 3
***************************************************************
* fm.delfile.guard
* Delete a file - refuse when it is open in a buffer (Q3)
***************************************************************
*  bl  @fm.delfile.guard       (called via rom.farjump: bank 8, slot 13)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to the length-prefixed file descriptor
*          (device + filename), exactly as fm.delfile receives
*          it
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = fm.delfile's result passed through (0 success,
*            >ffff failed); >ffff also when the file is open in
*            a buffer - the refusal is messaged and the delete
*            never runs
*--------------------------------------------------------------
* Remarks
* Decision Q3 (WIP-multi-file-buffer.md §3.6/§9): a file that
* is open in a buffer cannot be deleted - the buffer would keep
* a copy of a file that is gone from the disk. The check is the
* open flow's dedupe lookup (_edb.file.find, case-insensitive),
* and the refusal names the buffer by its slot number (Q10):
* "File is open in buffer #N" on the error line.
*
* The guard lives in bank 8 rather than next to fm.delfile in
* bank 2 (~10 B free) because the lookup is edb.file machinery
* and the message build needs room. The proceed path calls
* fm.delfile through a bank-2 stub; the descriptor rides the
* stack across the lookup because the table helpers clobber
* @parm1 (edb.file.prepare saves it the same way).
*
* Message build: the prefix string is RAM-resident (data.strings
* lives in the resident runtime), the digits are appended by hand
* (slot numbers run 1..edb.table.max, so one or two), and the
* length byte is fixed up last. The slot number rides the stack
* across the prefix copy (xpym2m clobbers tmp0-tmp2); the message
* spans rambuf[0..26] at most.
********|*****|*********************|**************************
fm.delfile.guard:
        .pushregs 2
        ;------------------------------------------------------
        ; Open in a buffer? The table helpers clobber @parm1
        ; (xsams.page.set under _edb.table.enter/exit), so the
        ; descriptor rides the stack across the lookup -
        ; edb.file.prepare saves it the same way.
        ;------------------------------------------------------
        dect    stack
        mov     @parm1,*stack               ; [descriptor]
        bl      @_edb.file.find             ; @outparm1 = slot / >ffff
        mov     @outparm1,tmp0
        ci      tmp0,>ffff
        jeq     fm.delfile.guard.proceed    ; Not open -> delete
        ;------------------------------------------------------
        ; Refuse: "File is open in buffer #N" (N = slot + 1, Q10).
        ; The descriptor is not needed here - drop the slot so
        ; both exits leave the stack balanced.
        ;------------------------------------------------------
        ai      stack,2                     ; Discard [descriptor]
        inc     tmp0                        ; Slot number, 1-based
        dect    stack
        mov     tmp0,*stack                 ; [N] - xpym2m clobbers tmp0-tmp2
        li      tmp0,txt.err.openbuf        ; Prefix (RAM-resident)
        li      tmp1,rambuf                 ; Copy destination
        li      tmp2,25                     ; [len] + 24 chars
        bl      @xpym2m                     ; Copy the prefix
        mov     *stack,tmp0                 ; N
        ai      stack,2                     ; Pop [N]
        ;---- Append the digit(s) at rambuf+25 ----
        ; Characters are MSB-aligned and movb stores the high byte, so the
        ; digit is built as '0' + (N << 8). A leaves its sum in the second
        ; operand (edb.line.pack.fb's align16 relies on that).
        li      tmp1,rambuf+25
        ci      tmp0,>000a
        jhe     fm.delfile.guard.two
        sla     tmp0,8                  ; N into the high byte
        li      tmp2,>3000              ; '0'
        a       tmp0,tmp2               ; tmp2 <- '0' + N
        movb    tmp2,*tmp1
        li      tmp2,>1A00              ; Length 26 = 25 chars + 1
                                        ; (error.display copies len bytes
                                        ;  total: the length byte + len-1
                                        ;  chars - the digit is the 26th)
        li      tmp0,rambuf
        movb    tmp2,*tmp0
        jmp     fm.delfile.guard.messaged
fm.delfile.guard.two:
        li      tmp2,>3100              ; '1'
        movb    tmp2,*tmp1
        inc     tmp1
        ai      tmp0,-10                ; Unit digit 0
        sla     tmp0,8
        li      tmp2,>3000              ; '0'
        a       tmp0,tmp2               ; tmp2 <- '0' + unit
        movb    tmp2,*tmp1
        li      tmp2,>1B00              ; Length 27 = 26 chars + 1
        li      tmp0,rambuf
        movb    tmp2,*tmp0
fm.delfile.guard.messaged:
        li      tmp1,rambuf
        mov     tmp1,@parm1
        bl      @error.display              ; bank-4 stub: to the error line
        li      tmp0,>ffff
        mov     tmp0,@outparm1              ; Refused = delete failed
        jmp     fm.delfile.guard.exit
fm.delfile.guard.proceed:
        mov     *stack+,@parm1              ; Restore the descriptor
        bl      @fm.delfile                 ; bank-2 stub: parm1 passes through
fm.delfile.guard.exit:
        .popregs 2
***************************************************************
* edb.file.bufrow
* Format one buffer-list dialog row (M2.2)
***************************************************************
*  bl  @edb.file.bufrow        (farjump: bank 8, slot 19)
*--------------------------------------------------------------
* INPUT
* @parm2 = Slot index (0-based). The row buffer is the fixed
*          edb.diag.rowbuf (fb tail) - no pointer parameter.
*--------------------------------------------------------------
* OUTPUT
* edb.diag.rowbuf = [78][chars...]: a fixed-column row spanning the
* full 80-column screen (drawn at column 2). The length byte is
* always 78; fields are space-padded, and trailing spaces are
* invisible on screen - so the fixed layout needs no character
* counter and assembles field by field:
*   [1]     '#'
*   [2..3]  slot number, left-aligned ("1 " / "10")
*   [4]     ' '
*   [5..64] filename, truncated to edb.diag.namemax (60, for long paths)
*   [65..66]" *" when dirty, else "  "
*   [67..68]" L" when locked, else "  "
*   [69..73] spaces - separator before the count column
*   [74..78]line count (edb.lines + 1), right-aligned at the far
*            right; no " lines" suffix (the header labels the column)
* Free slots show "#N (free)" and leave the rest blank. An in-use
* slot with an empty name (an unsaved New file) shows "[New file]"
* in the name field - txt.newfile, the same string the top status
* line uses for it.
*--------------------------------------------------------------
* Register discipline
* tmp4 = &slot, recomputed after every call (the table helpers
* and film keep @parm but clobber tmp0-tmp3); @parm2 survives
* everything except the SAMS pool stubs, which this path never
* touches. tv.uint16.unpack takes the number in @parm1 (bufrow
* does not use it as input) and leaves [len][digits] in
* uint16.unpacked; the digits are copied right-aligned into
* [38..42] with a byte loop.
*--------------------------------------------------------------
* Remarks
* The name is copied while the table window is mapped - the
* FCB's inline filename dies with the window - and the line
* count rides the stack across the table exit. film clears the
* row to spaces first, so the buffer is reusable across rows.
********|*****|*********************|**************************
edb.file.bufrow:
        .pushregs 4
        bl      @_edb.table.enter
        ;------------------------------------------------------
        ; tmp4 = &slot
        ;------------------------------------------------------
        mov     @parm2,tmp4
        sla     tmp4,8
        li      tmp0,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; tmp4 = &slot
        ;------------------------------------------------------
        ; Clear the row to spaces (79 bytes: length + 78 chars)
        ;------------------------------------------------------
        bl      @film
              data edb.diag.rowbuf,>20,79
        ;------------------------------------------------------
        ; "#N " prefix - both paths need it, and it reads no
        ; slot fields, so it runs before the state branch.
        ;------------------------------------------------------
        mov     @parm2,tmp3
        inc     tmp3                       ; N = idx + 1 (1..10)
        li      tmp1,edb.diag.rowbuf+1
        li      tmp2,>2300                 ; '#'
        movb    tmp2,*tmp1
        inc     tmp1
        ci      tmp3,>000a
        jhe     edb.file.bufrow.twodigits
        sla     tmp3,8
        li      tmp2,>3000                 ; '0'
        a       tmp3,tmp2                  ; tmp2 <- '0' + N
        movb    tmp2,*tmp1
        inc     tmp1
        li      tmp2,>2000                 ; ' '
        movb    tmp2,*tmp1
        jmp     edb.file.bufrow.prefixdone
edb.file.bufrow.twodigits:
        li      tmp2,>3100                 ; '1' (N is 10)
        movb    tmp2,*tmp1
        inc     tmp1
        ai      tmp3,-10
        sla     tmp3,8
        li      tmp2,>3000
        a       tmp3,tmp2
        movb    tmp2,*tmp1
edb.file.bufrow.prefixdone:
        li      tmp1,edb.diag.rowbuf+4
        li      tmp2,>2000                 ; ' '
        movb    tmp2,*tmp1
        ;------------------------------------------------------
        ; State: free slots show "#N (free)" and nothing else
        ;------------------------------------------------------
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jeq     edb.file.bufrow.inuse
        bl      @_edb.table.exit
        li      tmp0,txt.bufs.free+1       ; skip the length byte
        li      tmp1,edb.diag.rowbuf+5
        li      tmp2,6
        bl      @xpym2m
        jmp     edb.file.bufrow.done
        ;------------------------------------------------------
        ; In use: name + markers (mapped), line count on the
        ; stack across the table exit.
        ;------------------------------------------------------
edb.file.bufrow.inuse:
        ;---- filename -> [5..32], truncated ----
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.filename - edb.struct + 1 ; +1 skips the length
        mov     tmp4,tmp1
        ai      tmp1,edb.fcb.edb + edb.filename - edb.struct ; length byte
        movb    *tmp1,tmp1
        srl     tmp1,8                     ; name length
        ci      tmp1,edb.diag.namemax
        jhe     edb.file.bufrow.nameclamp
        jmp     edb.file.bufrow.namecopy
edb.file.bufrow.nameclamp:
        li      tmp1,edb.diag.namemax
edb.file.bufrow.namecopy:
        mov     tmp1,tmp2                  ; copy counter
        li      tmp1,edb.diag.rowbuf+5     ; dst (tmp1 held the length)
        ci      tmp2,0
        jne     edb.file.bufrow.namecopyloop ; named buffer: copy the name
        ;---- Empty name: an unsaved New file. Show the buffer's
        ; own name ('[New file]' - the resident string the top
        ; status line uses for it) instead of a blank field. ----
        li      tmp0,txt.newfile+1         ; source (skip the length byte)
        li      tmp2,txt.newfile           ; the length byte lives there
        movb    *tmp2,tmp2
        srl     tmp2,8                     ; name length
edb.file.bufrow.namecopyloop:
        movb    *tmp0+,tmp3                ; char (plain byte)
        movb    tmp3,*tmp1
        inc     tmp1
        dec     tmp2
        jne     edb.file.bufrow.namecopyloop
edb.file.bufrow.aftername:
        ;---- dirty -> " *" at [65..66] ----
        mov     tmp4,tmp0
        ai      tmp0,edb.dirty - edb.struct
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.bufrow.notdirty
        li      tmp1,edb.diag.rowbuf+65
        li      tmp2,>2000
        movb    tmp2,*tmp1
        inc     tmp1
        li      tmp2,>2a00                 ; '*'
        movb    tmp2,*tmp1
edb.file.bufrow.notdirty:
        ;---- locked -> " L" at [67..68] ----
        mov     tmp4,tmp0
        ai      tmp0,edb.locked - edb.struct
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.bufrow.notlocked
        li      tmp1,edb.diag.rowbuf+67
        li      tmp2,>2000
        movb    tmp2,*tmp1
        inc     tmp1
        li      tmp2,>1D00                 ; 'L'
        movb    tmp2,*tmp1
edb.file.bufrow.notlocked:
        ;---- lines + 1 -> stack, then unmap ----
        mov     tmp4,tmp0
        ai      tmp0,edb.lines - edb.struct
        mov     *tmp0,tmp0
        inc     tmp0
        dect    stack
        mov     tmp0,*stack
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; Unmapped: line count (right-aligned at the far right),
        ; length byte. No " lines" suffix - the count is the column
        ; and the header labels it.
        ;------------------------------------------------------
        mov     *stack+,tmp0
        mov     tmp0,@parm1                ; tv.uint16.unpack input
        bl      @tv.uint16.unpack          ; uint16.unpacked = [len][digits]
        li      tmp1,uint16.unpacked
        movb    *tmp1,tmp0
        srl     tmp0,8                     ; digit count (1..5)
        li      tmp2,5
        s       tmp0,tmp2                  ; 5 - len
        li      tmp1,edb.diag.rowbuf+74
        a       tmp2,tmp1                  ; dst = [74 + 5 - len]
        li      tmp2,uint16.unpacked
        inc     tmp2                       ; src = digits
edb.file.bufrow.countloop:
        movb    *tmp2+,tmp3
        movb    tmp3,*tmp1
        inc     tmp1
        dec     tmp0
        jne     edb.file.bufrow.countloop
edb.file.bufrow.done:
        ;---- length byte = 78 (constant) ----
        li      tmp1,edb.diag.rowbuf
        li      tmp2,>4e00
        movb    tmp2,*tmp1
        .popregs 4

***************************************************************
* edb.file.showfooter
* Show the free SAMS page count at the foot of the buffer list
***************************************************************
*  bl  @edb.file.showfooter     (generated stub: bank 8, slot 27)
*--------------------------------------------------------------
* INPUT
* none (reads sams.pool.free.cnt)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3 (.pushregs 3 - the table-driver convention)
*--------------------------------------------------------------
* Remarks
* Moved here from dialog.bufs.asm (bank 3) under the rebalancing
* playbook: the footer is the last piece of the buffer-list dialog's
* fixed layout, and bank 3 sat at its bin limit (the digit-on-a-free-
* slot work of WIP §15 needed the room).
*
* Fixed 21-char layout in rambuf, length byte constant: the count is
* right-aligned in a 4-char field, so no character counter is needed
* (the pool tops out at 1024 pages - SAMS4M/16M - four digits always
* suffice). Same trick as edb.file.bufrow's row. rambuf[0..23] is
* mknum's digit scratch (see the file header of the callers), so the
* footer string lives at rambuf+24.
********|*****|*********************|**************************
edb.file.showfooter:
        .pushregs 3
        mov   @sams.pool.free.cnt,tmp0
        mov   tmp0,@parm1           ; tv.uint16.unpack takes the value
        bl    @tv.uint16.unpack     ; uint16.unpacked = [len][digits]
        ;------------------------------------------------------
        ; rambuf = [21]['SAMS free: '[11]][count 4 right-aligned][' pages']
        ;------------------------------------------------------
        ; rambuf+24 = the footer string (rambuf[0..23] is mknum's
        ; digit scratch)
        bl    @film
              data rambuf+24,>20,22 ; spaces - the count's right-align
                                    ; pad must not be stale rambuf
        li    tmp1,rambuf+24
        li    tmp2,>1500            ; length 21 (>15 hex), MSB-aligned
        movb  tmp2,*tmp1
        li    tmp0,txt.bufs.fpre+1         ; skip the length byte
        li    tmp1,rambuf+25
        li    tmp2,11
        bl    @xpym2m               ; Prefix (clobbers tmp0-tmp2)
        ;---- count right-aligned in [36..39] ----
        li    tmp1,uint16.unpacked
        movb  *tmp1,tmp0
        srl   tmp0,8                ; digit count (1..4)
        li    tmp2,4
        s     tmp0,tmp2             ; 4 - len
        li    tmp1,rambuf+36
        a     tmp2,tmp1             ; dst = [36 + 4 - len]
        li    tmp2,uint16.unpacked
        inc   tmp2                  ; src = digits
edb.file.showfooter.loop:
        movb  *tmp2+,tmp3
        movb  tmp3,*tmp1
        inc   tmp1
        dec   tmp0
        jne   edb.file.showfooter.loop
        ;---- suffix ----
        li    tmp0,txt.bufs.fpost+1        ; skip the length byte
        li    tmp1,rambuf+40
        li    tmp2,6
        bl    @xpym2m
        ;---- show ----
        bl    @putat
              byte edb.diag.footrow,2
              data rambuf+24
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* edb.file.name
* Copy a slot's full filename out of the FCB table (M2.2)
***************************************************************
*  bl  @edb.file.name         (farjump: bank 8, slot 20)
*--------------------------------------------------------------
* INPUT
* @parm2 = Slot index (0-based)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = 0      rambuf+32 holds the slot's [len][filename]
*            >ffff   the slot is free (rambuf untouched)
* (rambuf[0..23] is reserved: tv.uint16.unpack hands rambuf to
* mknum as its digit scratch buffer.)
*--------------------------------------------------------------
* Remarks
* The buffer-list dialog needs the full name (the row shows a
* 28-char truncation) for the command line, and the FCB's inline
* name is only readable through the table window. The name is
* copied while mapped; the window discipline is the same as
* edb.file.bufrow's (contract note in edb.table.asm).
********|*****|*********************|**************************
edb.file.name:
        .pushregs 2
        bl      @_edb.table.enter
        ;------------------------------------------------------
        ; tmp4 = &slot
        ;------------------------------------------------------
        mov     @parm2,tmp4
        sla     tmp4,8
        li      tmp0,edb.table.win + edb.table.slot0
        a       tmp0,tmp4
        ;------------------------------------------------------
        ; Free slot -> >ffff, nothing copied. state >ffff = in
        ; use (the edb.fcb.state convention, same test as
        ; edb.file.bufrow) - the first draft had jne here, which
        ; inverted the paths: an in-use slot reported >ffff and
        ; the buffer dialog's command line stayed empty.
        ;------------------------------------------------------
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jeq     edb.file.name.inuse
        seto    @outparm1
        bl      @_edb.table.exit
        jmp     edb.file.name.exit
        ;------------------------------------------------------
        ; Copy [len][chars] (len + 1 bytes, at most 81) to rambuf
        ;------------------------------------------------------
edb.file.name.inuse:
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.filename - edb.struct ; length byte
        movb    *tmp0,tmp0
        srl     tmp0,8                     ; name length
        ci      tmp0,80
        jle     edb.file.name.copy
        li      tmp0,80
edb.file.name.copy:
        inc     tmp0                       ; count the length byte too
        mov     tmp0,tmp3                  ; copy counter
        mov     tmp4,tmp1
        ai      tmp1,edb.fcb.edb + edb.filename - edb.struct
        li      tmp2,rambuf+32             ; not rambuf[0]: mknum scratch
edb.file.name.copyloop:
        movb    *tmp1+,tmp0                ; byte (plain)
        movb    tmp0,*tmp2
        inc     tmp2
        dec     tmp3
        jne     edb.file.name.copyloop
        clr     @outparm1
        bl      @_edb.table.exit
edb.file.name.exit:
        .popregs 2
        b       *r11

***************************************************************
* edb.file.slotsDirty
* Report a slot's state for the close prompt (M2.4)
***************************************************************
*  bl  @edb.file.slotsDirty       (farjump: bank 8, slot 22)
*--------------------------------------------------------------
* INPUT
* @parm2 = Slot index (0-based)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >ffff   in use and dirty
*            0        in use and clean
*            >fffe    free (nothing to close)
*--------------------------------------------------------------
* Remarks
* The close prompt is per-slot (WIP M2.4): an inactive slot's dirty
* flag lives in its FCB snapshot, not in the resident edb.dirty, so
* the prompt has to ask the table. state >ffff = in use (the
* edb.fcb.state convention, same test as edb.file.bufrow).
*
* The ACTIVE slot is the exception: its snapshot is only as fresh as
* the last save, so typing since then would read clean - the resident
* edb.dirty is its truth (M2.4b: the first live test caught this, the
* active dirty buffer closed straight away instead of confirming).
********|*****|*********************|**************************
edb.file.slotsDirty:
        .pushregs 2
        bl      @_edb.table.enter
        mov     @parm2,tmp4
        sla     tmp4,8
        li      tmp0,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; sum -> tmp4 = &slot
        ;---- state: >ffff = in use ----
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.slotsDirty.free
        ;---- dirty: resident flag for the active slot (the snapshot
        ; would be stale), snapshot for an inactive one (edb image
        ; offset 6 = edb.dirty) ----
        mov     @edb.tbl.cur,tmp0
        c       tmp0,@parm2                ; Z=1 when the slot is active
        jeq     edb.file.slotsDirty.resident
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     edb.file.slotsDirty.test
edb.file.slotsDirty.resident:
        mov     @edb.dirty,tmp0
edb.file.slotsDirty.test:
        ci      tmp0,>ffff
        jeq     edb.file.slotsDirty.dirty
        clr     @outparm1                  ; in use, clean
        bl      @_edb.table.exit
        jmp     edb.file.slotsDirty.exit
edb.file.slotsDirty.dirty:
        seto    @outparm1                  ; in use, dirty
        bl      @_edb.table.exit
        jmp     edb.file.slotsDirty.exit
edb.file.slotsDirty.free:
        li      tmp0,>fffe
        mov     tmp0,@outparm1
        bl      @_edb.table.exit
edb.file.slotsDirty.exit:
        .popregs 2
        b       *r11

***************************************************************
* edb.file.close
* Close a buffer slot (M2.4): free its SAMS runs, release it, and
* keep the editor showing something - the next open buffer, or a
* New file when it was the last.
***************************************************************
*  bl  @edb.file.close            (farjump: bank 8, slot 21)
*--------------------------------------------------------------
* INPUT
* @parm1 = Slot index (0-based)
*--------------------------------------------------------------
* Remarks
* Three cases (WIP M2.4 / §3.6):
*   A. the slot is not active   -> free its runs, release it; the
*      active buffer is untouched (no switch at all).
*   B. active, others remain    -> activate the next in-use slot
*      FIRST (edb.table.save has no >ffff guard, so the active slot
*      must not be released before the next one is in), then free
*      the closed slot's runs and release it.
*   C. active and the last slot -> a New file: edb.clear.sams frees
*      the runs and reseeds the FCB, tv.reset re-initialises; the
*      slot stays as the clean New-file buffer.
* The case flags ride the stack across the table exit and the pool
* calls (which clobber tmp0-tmp3 and @parm1/2); the run values are
* read fresh in the frees - the text free spans the union of the used
* extent and the carve-time allocation (WIP §32: either alone strands
* pages - the grown ones, or the corridor reservation). tmp4 (the
* slot) survives everything; the stack is popped balanced on every
* path.
********|*****|*********************|**************************
edb.file.close:
        .pushregs 4
        mov     @parm1,tmp4                  ; tmp4 = slot to close
        ;=== phase 1: read state + case flags (mapped) ===
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.close.free_slot     ; in use -> proceed
        bl      @_edb.table.exit             ; free slot: nothing to do
        b       @edb.file.close.exit         ; (b @ - the routine outgrew
                                            ;  the short jmp range)
edb.file.close.free_slot:
        ;---- case flags: tmp1 = was_active, tmp2 = is_last ----
        mov     @edb.tbl.cur,tmp0
        c       tmp0,@parm1                  ; Z=1 when the slot is active
        jne     edb.file.close.flag_zero     ; not active -> both 0
        seto    tmp1                         ; was_active = >ffff
        mov     @edb.tbl.count,tmp0
        ci      tmp0,1
        jgt     edb.file.close.flag_notlast  ; others remain -> is_last = 0
        seto    tmp2                         ; is_last = >ffff (the last slot)
        jmp     edb.file.close.flag_push
edb.file.close.flag_notlast:
        clr     tmp2
        jmp     edb.file.close.flag_push
edb.file.close.flag_zero:
        clr     tmp1
        clr     tmp2
edb.file.close.flag_push:
        ;---- push the case flags. Stack (bottom->top):
        ;     [was_active][is_last] - pop order: is_last, was_active.
        ;     The run values are NOT pushed: the frees read them fresh
        ;     from the FCB, after the case-B activate has refreshed
        ;     txend (see the frees). tmp4 (the slot) survives.----
        dect    stack
        mov     tmp1,*stack                  ; [was_active]
        dect    stack
        mov     tmp2,*stack                  ; [is_last] (top)
        bl      @_edb.table.exit
        ;=== phase 2: act on the case ===
        mov     *stack+,tmp1                 ; is_last
        ci      tmp1,0
        jne     edb.file.close.newfile       ; case C: New file
        mov     *stack+,tmp1                 ; was_active
        ci      tmp1,0
        jeq     edb.file.close.frees         ; case A: inactive -> free directly
        ;=== case B: active - activate the next in-use slot FIRST ===
        ; edb.table.save has no >ffff guard, so the active slot must not be
        ; released before the next one is in; and activate's flushrow/save
        ; still touch this slot's runs, so they must not be freed yet either.
        dect    stack
        mov     tmp4,*stack                  ; [closed slot] across the scan
        bl      @_edb.table.enter
        li      tmp1,0                       ; i = 0
edb.file.close.scan:
        mov     tmp1,tmp0
        sla     tmp0,8                       ; tmp0 = i*256
        li      tmp3,edb.table.win + edb.table.slot0
        a       tmp0,tmp3                    ; sum -> tmp3 = &slot i
        ai      tmp3,edb.fcb.state
        mov     *tmp3,tmp3
        ci      tmp3,>ffff
        jne     edb.file.close.scan.next     ; free slot, keep looking
        mov     *stack,tmp0                 ; closed slot (peek)
        c       tmp1,tmp0
        jeq     edb.file.close.scan.next     ; it is the closed slot, skip
        ;---- found the next slot: activate it. The target rides
        ; @parm1 - activate's documented input (it reads @parm1 into
        ; tmp4 on entry; the old "target rides tmp4" note was wrong and
        ; made activate self-activate the closed slot). table.enter/exit
        ; clobber only tmp0-tmp3, so @parm1 survives the exit. ----
        mov     tmp1,@parm1                  ; @parm1 = target slot
        bl      @_edb.table.exit
        bl      @edb.file.activate
        mov     *stack+,tmp4                 ; tmp4 = closed slot (restore)
        jmp     edb.file.close.frees
edb.file.close.scan.next:
        inc     tmp1
        c       @edb.table.limit,tmp1       ; i != limit -> keep looking.
        jne     edb.file.close.scan         ; NB: CI is literal-only - it
                                            ; would compare i against the
                                            ; ADDRESS >a6e4, not its value
                                            ; (WIP §13.5 runaway walk).
                                            ; i counts up from 0 by 1, so
                                            ; != is equivalent to <.
        ;---- defensive: no other slot (is_last was 0, so unreachable) ----
        bl      @_edb.table.exit
        mov     *stack+,tmp4
        jmp     edb.file.close.frees
edb.file.close.frees:
        ;---- Read the run record from the slot's FCB. It is current
        ; on both paths: case A (an inactive slot - nothing touched it
        ; since the save that deactivated it), case B (the activate
        ; above ran flushrow + save(cur), so txend is the resident
        ; top). The text free spans the UNION of the used extent
        ; [txstart, txend] and the carve-time allocation [txstart,
        ; txstart+txlen-1]: neither alone is safe - txlen stays the
        ; carve-time value because the loader grows the run through
        ; sams.pool.extend without committing it (bank 2 has no room
        ; for a table write), so freeing by txlen alone would strand
        ; the grown pages, and freeing by the used extent alone would
        ; strand the WIP §32 corridor reservation above it. The
        ; helpers clobber tmp0-tmp3, so the values ride the stack
        ; across the exit; tmp4 (the slot) survives.
        ;----------------------------------------------------------
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [ixlen] (bottom)
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [ixstart]
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [txlen] (WIP §32: the
                                            ; allocated extent - the
                                            ; corridor rides with it)
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [txend]
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [txstart] (top)
        bl      @_edb.table.exit
        mov     *stack+,tmp1                 ; txstart
        mov     *stack+,tmp2                 ; txend
        mov     *stack+,tmp3                 ; txlen (WIP §32)
        mov     *stack+,tmp0                 ; ixstart
        ;---- free the text run FIRST, over the UNION extent
        ; [txstart, max(txend, txstart+txlen-1)] - the used pages
        ; plus the carve-time corridor (WIP §32). Freeing the old
        ; used extent alone would strand the reservation: the pages
        ; stay marked forever and the pool shrinks by edb.text.resv
        ; per closed buffer.
        dec     tmp3                         ; txlen-1
        a       tmp1,tmp3                    ; tmp3 = txstart+txlen-1 = top
        c       tmp2,tmp3                    ; txend vs allocation top
        jhe     edb.file.close.frees.keep    ; txend already higher
        mov     tmp3,tmp2                    ; tmp2 = allocation top
edb.file.close.frees.keep:
        s       tmp1,tmp2                    ; tmp2 = extent end - txstart
        inc     tmp2                         ; +1 (the base page counts)
        mov     tmp1,@parm1
        mov     tmp2,@parm2
        bl      @sams.pool.free              ; Preserves tmp0-tmp4
        ;---- free the index run: sams.pool.free(ixstart, ixlen).
        ; ixlen is the deepest word - pop it into the dead txstart
        ; register; tmp0 (ixstart) and tmp4 (the slot) survive.
        mov     *stack+,tmp1                 ; ixlen
        mov     tmp0,@parm1
        mov     tmp1,@parm2
        bl      @sams.pool.free
edb.file.close.release:
        mov     tmp4,@parm1                  ; slot
        bl      @edb.table.free              ; clear state, count--, deactivate if cur
        jmp     edb.file.close.exit
edb.file.close.newfile:
        ;=== case C: the last slot - a New file ===
        ; Drop the remaining was_active word (is_last was popped; the run
        ; values never rode the stack). edb.clear.sams frees the runs from
        ; the resident state and reseeds the FCB, tv.reset re-initialises;
        ; the slot stays the clean New-file.
        ai      stack,2
        bl      @edb.clear.sams              ; free runs + reseed (bank 5 stub)
        bl      @tv.reset                    ; re-initialise the editor (bank 7 stub)
edb.file.close.exit:
        .popregs 4
        b       *r11
***************************************************************
* _edb.file.flushrow
* Pack the uncommitted framebuffer row into the SAMS text run
***************************************************************
*  bl  @_edb.file.flushrow       (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* none (reads fb.row.dirty and the live framebuffer view state)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Remarks
* fb.insert.char edits only the framebuffer and marks the row
* dirty (fb.row.dirty = >ffff); the row reaches the SAMS text run
* through edb.line.pack.fb when the cursor leaves it (or a
* save/print/find flow packs it first). A buffer switch must do
* the same before edb.table.save: the FCB snapshot carries the
* edb image, the index state and the view state - not the row -
* and the activated slot's fb.restore -> fb.refresh rebuilds the
* framebuffer from the target's text, overwriting the uncommitted
* row (the edit-preservation blocker, WIP §11.15).
*
* The pack runs against the outgoing buffer's live state: the
* windows still show its text/index pages (the open dialogs
* restore them from the shadow before fm.loadfile runs), and
* edb.hipage.alloc inside pack.fb is the same bounded resident
* bump any cursor-leave pack uses. pack.fb does not clear the
* flag - every caller does, and so does this helper.
********|*****|*********************|**************************
_edb.file.flushrow:
        dect  stack
        mov   r11,*stack                    ; Save return address
        c     @fb.row.dirty,@w$ffff         ; Uncommitted row?
        jne   _edb.file.flushrow.exit       ; No, nothing to flush
        bl    @edb.line.pack.fb             ; Pack row into the text run
        clr   @fb.row.dirty                 ; Row no longer dirty
_edb.file.flushrow.exit:
        mov   *stack+,r11                   ; Restore return address
        b     *r11                          ; Return to caller
***************************************************************
* _edb.file.rebuild
* Rebuild the SAMS page pool bitmap from the FCB run table
***************************************************************
*  bl  @_edb.file.rebuild       (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* none (reads the FCB table through the >b000 window)
*--------------------------------------------------------------
* OUTPUT
* The bitmap marks exactly the pages the in-use slots own:
* each slot's text run [txstart, txstart+txlen-1] plus its used
* extent [txstart, txend], and its index run [ixstart,
* ixstart+ixlen-1] plus [ixstart, idxhi]. free.cnt is
* recomputed as count - marked. edb.block.end is recomputed as
* the first marked page above the active slot's txend (the
* resident bump's growth limit), or the pool end. After a
* rebuild the bitmap agrees with the run records by construction,
* so neither the resident bump nor _idx.samspage.get has to mark
* pages themselves (§12.7 4B addendum).
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The slot pointer lives on the stack
* across the _edb.file.mark calls, which clobber every tmp.
*--------------------------------------------------------------
* Remarks
* A slot is marked in-use by a non-zero state word (>ffff set
* by edb.table.alloc / the slot-0 seed). Free slots (state 0)
* are skipped, so their uninitialised run fields are never
* read. The used extents (txend, idxhi) are only meaningful
* once a slot has been saved or seeded; slot 0's seed sets
* them, and every other in-use slot has been through
* edb.table.save at least once before activate rebuilds.
***************************************************************
_edb.file.rebuild:
        .pushregs 4
        bl    @_edb.table.enter             ; Map table -> >b000
        ;------------------------------------------------------
        ; Clear the bitmap (every page free)
        ;------------------------------------------------------
        li    tmp0,sams.pool.count          ; 211 pool pages
        li    tmp1,sams.pool.bitmap
        clr   tmp2
_edb.file.rebuild.clear:
        movb  tmp2,*tmp1+                   ; Stored byte = high byte = 0
        dec   tmp0
        jne   _edb.file.rebuild.clear
        ;------------------------------------------------------
        ; Walk the ten slots, marking the runs of in-use slots.
        ; The slot pointer lives on the stack because
        ; _edb.file.mark clobbers tmp0-tmp4.
        ;------------------------------------------------------
        li    tmp0,edb.table.win + edb.table.slot0
        dect  stack
        mov   tmp0,*stack                   ; [&slot]
_edb.file.rebuild.slot:
        mov   *stack,tmp1                   ; tmp1 = &slot
        ; Past the last slot? (the walk covers every physical slot)
        ci    tmp1,edb.table.win + edb.table.slot0 + edb.table.size
        jhe   _edb.file.rebuild.block       ; Yes -> block end + free.cnt
        ; Is the slot in use? (state word: >ffff in use, 0 free)
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,0
        jeq   _edb.file.rebuild.next        ; Free slot -> skip
        ;---- Text reservation (txend, txstart+txlen-1] - SOFT
        ; (§32): the carve-time corridor beyond the used extent.
        ; markresv skips the inverted range itself when the run
        ; grew past its allocation (the loader extends without
        ; committing txlen); the used-extent mark below covers
        ; those pages as hard.
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.txlen
        mov   *tmp0,tmp2                    ; tmp2 = txlen
        ai    tmp1,edb.fcb.txstart
        mov   *tmp1,tmp1                    ; tmp1 = txstart
        a     tmp1,tmp2                     ; tmp2 = txstart+txlen (excl)
        dec   tmp2                          ; tmp2 = allocation top (incl)
        mov   *stack,tmp1
        ai    tmp1,edb.fcb.txend
        mov   *tmp1,tmp0                    ; tmp0 = txend
        inc   tmp0                          ; tmp0 = resv start = txend+1
        mov   tmp2,tmp1                     ; tmp1 = resv end = alloc top
        bl    @_edb.file.markresv
        ;---- Text used extent [txstart, txend] ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.txstart
        mov   *tmp0,tmp0                    ; tmp0 = txstart
        ai    tmp1,edb.fcb.txend
        mov   *tmp1,tmp1                    ; tmp1 = txend
        bl    @_edb.file.mark
        ;---- Index run [ixstart, ixstart+ixlen-1] ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.ixstart
        mov   *tmp0,tmp0                    ; tmp0 = ixstart
        ai    tmp1,edb.fcb.ixlen
        mov   *tmp1,tmp1                    ; tmp1 = ixlen
        dec   tmp1
        a     tmp0,tmp1                     ; tmp1 = ixstart+ixlen-1
        bl    @_edb.file.mark
        ;---- Index used extent [ixstart, idxhi] ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.ixstart
        mov   *tmp0,tmp0                    ; tmp0 = ixstart
        ai    tmp1,edb.fcb.idxhi
        mov   *tmp1,tmp1                    ; tmp1 = idxhi
        bl    @_edb.file.mark
_edb.file.rebuild.next:
        mov   *stack,tmp1
        ai    tmp1,edb.table.slotsize
        mov   tmp1,*stack                   ; &slot += slotsize
        b     @_edb.file.rebuild.slot
        ;------------------------------------------------------
        ; edb.block.end: the highest page the active file's
        ; resident bump may grow into (exclusive). The bump is
        ; bounded by the first pool page marked above the active
        ; slot's saved top OR reserved-corridor top (WIP §32,
        ; whichever is higher) - another open file's run - or
        ; the pool end when nothing is marked above. The pages
        ; the bump itself consumed stay unmarked (the 4A model);
        ; the next save+rebuild pair captures them (save
        ; refreshes txend to edb.sams.hipage), and every
        ; pool.alloc is preceded by exactly that pair (edb.file.
        ; prepare steps 1/1b), so an alloc can never hand out a
        ; bumped page. cur = >ffff (no active slot) -> the pool
        ; end, today's bound.
        ;------------------------------------------------------
_edb.file.rebuild.block:
        mov     @edb.tbl.cur,tmp1           ; Active slot (>ffff = none)
        ci      tmp1,>ffff
        jeq     _edb.file.rebuild.blocknone
        mov     tmp1,tmp0
        sla     tmp0,8                      ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov     *tmp0,tmp4                  ; tmp4 = ACTIVE slot's txend
        ;---- WIP §32: start the scan above the WHOLE reserved
        ; allocation, corridor included. The slot's own soft marks
        ; sit between txend and the allocation top; starting at
        ; txend+1 would bound the bump at the saved top and every
        ; edit past it would crash into its own reservation.
        ; Candidate = max(txend+1, txstart+txlen); the extra reads
        ; happen inside the table window (tmp2/tmp3 survive the
        ; exit - only tmp0-1 are documented clobbers).
        mov     tmp1,tmp2
        sla     tmp2,8                      ; slot * 256
        ai      tmp2,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     *tmp2,tmp2                  ; tmp2 = txstart
        mov     tmp1,tmp3
        sla     tmp3,8
        ai      tmp3,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     *tmp3,tmp3                  ; tmp3 = txlen
        a       tmp2,tmp3                   ; tmp3 = txstart+txlen (excl)
        inc     tmp4                        ; txend+1
        c       tmp4,tmp3                   ; candidates (flags tmp4-tmp3)
        jhe     _edb.file.rebuild.blockorg  ; txend+1 already higher
        mov     tmp3,tmp4                   ; candidate = allocation top
_edb.file.rebuild.blockorg:
        bl      @_edb.table.exit            ; (clobbers tmp0-1 only)
        ; &bitmap[index] = (txend+1) + (bitmap - base): the folded
        ; constant rides tmp1 and A's sum (op2) lands the POINTER back
        ; in tmp1 where the scan expects it. The old form put the sum
        ; in the wrong register twice over - the scan started at
        ; bitmap[0], immediately hit slot 0's always-marked index base,
        ; and set edb.block.end to >20 for EVERY active slot: below the
        ; text run itself, a latent crash-on-edit-growth via
        ; edb.hipage.alloc (WIP §22.1/§23).
        li      tmp1,sams.pool.bitmap - sams.pool.base
        a       tmp4,tmp1                   ; tmp1 = &bitmap[index] (sum -> op2)
        li      tmp0,sams.pool.bitmap + sams.pool.count
        s       tmp1,tmp0                   ; tmp0 = count - index = pages left
        ci      tmp0,0                      ; S's sign flags are unreliable - refresh
        jeq     _edb.file.rebuild.blocklast ; txend at the pool edge
_edb.file.rebuild.blockscan:
        movb    *tmp1,tmp2                  ; byte (high half)
        ci      tmp2,0
        jne     _edb.file.rebuild.blockfound
        inc     tmp1
        dec     tmp0
        jne     _edb.file.rebuild.blockscan
_edb.file.rebuild.blocklast:
        li      tmp1,sams.pool.last         ; nothing marked above
        b       @_edb.file.rebuild.blockend
_edb.file.rebuild.blockfound:
        li      tmp2,sams.pool.bitmap
        s       tmp2,tmp1                   ; index
        li      tmp2,sams.pool.base
        a       tmp2,tmp1                   ; page = base + index
_edb.file.rebuild.blockend:
        mov     tmp1,@edb.block.end
        b       @_edb.file.rebuild.count
_edb.file.rebuild.blocknone:
        bl      @_edb.table.exit
        li      tmp1,sams.pool.last
        mov     tmp1,@edb.block.end
        ;------------------------------------------------------
        ; free.cnt = count - marked pages
        ;------------------------------------------------------
_edb.file.rebuild.count:
        li    tmp0,sams.pool.count
        li    tmp1,sams.pool.bitmap
        clr   tmp2                          ; Marked count
        clr   tmp3                          ; Byte scratch (low byte 0)
_edb.file.rebuild.scan:
        movb  *tmp1,tmp3                    ; tmp3 high byte = bitmap byte
        ci    tmp3,0
        jeq   _edb.file.rebuild.scan.free
        inc   tmp2                          ; Marked -> count it
_edb.file.rebuild.scan.free:
        inc   tmp1
        dec   tmp0
        jne   _edb.file.rebuild.scan
        li    tmp1,sams.pool.count
        s     tmp2,tmp1                     ; tmp1 = count - marked
        mov   tmp1,@sams.pool.free.cnt
        ai    stack,2                       ; Pop [&slot]
        .popregs 4
***************************************************************
* _edb.file.mark
* Mark a range of pool pages allocated in the bitmap
***************************************************************
*  bl  @_edb.file.mark          (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = First page, tmp1 = Last page (both inclusive)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp4
*--------------------------------------------------------------
* Remarks
* Stores >0100 (a 1 in the HIGH byte - the MOVB convention of
* sams.pool.asm) over bitmap[start-base .. end-base]. An empty
* or inverted range (end < start, e.g. an uninitialised used
* extent of 0) is skipped, so callers may pass the used extent
* unconditionally. Marking is idempotent - overlapping ranges
* (a run and its used extent) are harmless.
***************************************************************
_edb.file.mark:
        c     tmp1,tmp0                     ; end - start
        jlt   _edb.file.mark.exit           ; end < start -> empty range
        mov   tmp1,tmp2
        s     tmp0,tmp2                     ; tmp2 = end - start
        inc   tmp2                          ; tmp2 = page count (>= 1)
        li    tmp3,sams.pool.base
        s     tmp3,tmp0                     ; tmp0 = start - base (index)
        li    tmp3,sams.pool.bitmap
        a     tmp3,tmp0                     ; tmp0 = &bitmap[index]
        li    tmp4,>0100                    ; Allocated mark (byte = 1)
_edb.file.mark.loop:
        movb  tmp4,*tmp0+
        dec   tmp2
        jne   _edb.file.mark.loop
_edb.file.mark.exit:
        b     *r11
***************************************************************
* _edb.file.markresv
* Soft-mark a reserved range in the pool bitmap (WIP §32)
***************************************************************
*  bl  @_edb.file.markresv     (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = Start page
* tmp1 = End page (inclusive)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp4 (leaf - no stack, no pushregs), like
* _edb.file.mark.
*--------------------------------------------------------------
* Remarks
* Identical to _edb.file.mark except the stored byte: >0200 (a 2
* in the HIGH byte) marks the range RESERVED-but-uncommitted -
* the carve-time text corridor beyond txend. Every allocator
* (alloc/allocix/allocg) treats any non-zero byte as taken, so
* the reservation holds; sams.pool.extend alone distinguishes the
* tiers (hard refuses, the run's own loader walks soft); and
* _edb.file.rebuild re-derives every mark from the run records
* each cycle, so a stray soft byte never outlives its record.
* Same empty/inverted-range skip and idempotence as mark.
***************************************************************
_edb.file.markresv:
        c     tmp1,tmp0                     ; end - start
        jlt   _edb.file.markresv.exit       ; end < start -> empty range
        mov   tmp1,tmp2
        s     tmp0,tmp2                     ; tmp2 = end - start
        inc   tmp2                          ; tmp2 = page count (>= 1)
        li    tmp3,sams.pool.base
        s     tmp3,tmp0                     ; tmp0 = start - base (index)
        li    tmp3,sams.pool.bitmap
        a     tmp3,tmp0                     ; tmp0 = &bitmap[index]
        li    tmp4,>0200                    ; Reserved mark (byte = 2)
_edb.file.markresv.loop:
        movb  tmp4,*tmp0+
        dec   tmp2
        jne   _edb.file.markresv.loop
_edb.file.markresv.exit:
        b     *r11
***************************************************************
* _edb.file.eqname
* Compare two length-prefixed filenames, case-insensitive
***************************************************************
*  bl  @_edb.file.eqname         (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = Pointer to the first length-prefixed filename
* tmp1 = Pointer to the second length-prefixed filename
*--------------------------------------------------------------
* OUTPUT
* tmp2 = >ffff when the names are the same, 0 when they differ
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp4 (leaf - no stack, no pushregs)
*--------------------------------------------------------------
* Remarks
* Modelled on cfg.hist.equal. The first byte is the length; a
* MOVB'd byte lands in the register's HIGH half, so it is right
* aligned with SRL 8 before the compare. Characters are folded
* to upper case (subtract >20 in the high half = >2000 in the
* register) so DSK1.a and DSK1.A dedupe together.
***************************************************************
_edb.file.eqname:
        clr   tmp2                          ; Assume the names differ
        ;---- Both names must have the same length ----
        clr   tmp3
        movb  *tmp0,tmp3                    ; Length of the first name
        srl   tmp3,8                        ; Right align
        clr   tmp4
        movb  *tmp1,tmp4                    ; Length of the second name
        srl   tmp4,8
        c     tmp3,tmp4                     ; Same character count?
        jne   _edb.file.eqname.fail         ; No -> differ
        ai    tmp0,1                        ; First character of the first
        ai    tmp1,1                        ; First character of the second
_edb.file.eqname.loop:
        ci    tmp3,0                        ; All characters compared?
        jeq   _edb.file.eqname.same         ; Yes -> same
        clr   tmp2
        movb  *tmp0+,tmp2                   ; Character of the first
        ci    tmp2,>6100                    ; At or above lower 'a'?
        jlt   _edb.file.eqname.second       ; No -> compare as is
        ci    tmp2,>7a00                    ; At or below lower 'z'?
        jgt   _edb.file.eqname.second       ; No -> compare as is
        ai    tmp2,->2000                   ; Fold to upper case
_edb.file.eqname.second:
        clr   tmp4
        movb  *tmp1+,tmp4                   ; Character of the second
        ci    tmp4,>6100
        jlt   _edb.file.eqname.check
        ci    tmp4,>7a00
        jgt   _edb.file.eqname.check
        ai    tmp4,->2000
_edb.file.eqname.check:
        cb    tmp2,tmp4                     ; Same character?
        jne   _edb.file.eqname.fail         ; No -> differ
        dec   tmp3                          ; One character less
        jne   _edb.file.eqname.loop
_edb.file.eqname.same:
        seto  tmp2                          ; >ffff = same
        b     @_edb.file.eqname.exit
_edb.file.eqname.fail:
        clr   tmp2                          ; 0 = differ
_edb.file.eqname.exit:
        b     *r11
***************************************************************
* _edb.file.find
* Find an already-open file by name (dedupe on open)
***************************************************************
*  bl  @_edb.file.find           (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to the length-prefixed filename descriptor
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Slot index (0..limit-1) of the open file carrying
*            that name, or >ffff when the file is not open
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The slot index lives on the stack
* across _edb.file.eqname, which clobbers every tmp register;
* &slot itself lives in tmp3, rebuilt from the stack index at
* the head of each block (eqname destroys it).
*--------------------------------------------------------------
* Remarks
* Walks the in-use slots 0..edb.table.limit-1 and compares each
* one's filename - the copy inside its edb.struct snapshot at
* slot + edb.fcb.edb + (edb.filename - edb.struct) - against the
* target. The table is mapped by _edb.table.enter and restored
* by _edb.table.exit.
*
* ASSUMPTION: every in-use slot's edb image is valid when this
* runs. The open flow (edb.file.prepare) snapshots the resident
* into the current slot BEFORE deduping, so slot 0's boot image
* is never compared against uninitialized bytes.
***************************************************************
_edb.file.find:
        .pushregs 4
        bl    @_edb.table.enter             ; Map the table -> >b000
        clr   tmp0
        dect  stack
        mov   tmp0,*stack                   ; [i = 0]
_edb.file.find.loop:
        mov   *stack,tmp1                  ; tmp1 = i
        mov   @edb.table.limit,tmp0
        c     tmp1,tmp0                    ; i - limit
        jhe   _edb.file.find.notfound       ; i >= limit -> not open
        ;---- &slot = slot0 + i * slotsize (held in tmp3) ----
        ; A leaves its sum in the SECOND operand, so the offset rides
        ; tmp1 and the base accumulates into tmp3. An earlier draft had
        ; the operands the other way round, which left the bare base in
        ; the runner: every iteration compared against slot 0's name and
        ; the dedupe missed any file not living in slot 0 (caught by the
        ; M2.1 case: digit jump + ENTER duplicated the file into a fresh
        ; slot instead of activating it).
        sla   tmp1,8                        ; tmp1 = i * 256
        li    tmp3,edb.table.win + edb.table.slot0
        a       tmp1,tmp3                     ; tmp3 = &slot
        ;---- In use? (state word != 0) ----
        mov   tmp3,tmp1                     ; tmp1 = &slot
        ai    tmp1,edb.fcb.state
        mov   *tmp1,tmp1
        ci    tmp1,0
        jeq   _edb.file.find.next           ; Free slot -> skip
        ;---- eqname(target, slot.filename) ----
        mov   tmp3,tmp1                     ; tmp1 = &slot
        ai    tmp1,edb.fcb.edb + edb.filename - edb.struct
        mov   @parm1,tmp0                   ; tmp0 = target name
        bl    @_edb.file.eqname             ; tmp2 = >ffff same / 0 differ
        ci    tmp2,0
        jeq   _edb.file.find.next           ; Differ -> next slot
        ;---- Match: report the slot index ----
        mov   *stack,tmp1
        mov   tmp1,@outparm1
        b     @_edb.file.find.exit
_edb.file.find.next:
        mov   *stack,tmp1
        inc   tmp1
        mov   tmp1,*stack                   ; i++
        b     @_edb.file.find.loop
_edb.file.find.notfound:
        seto  tmp1
        mov   tmp1,@outparm1                ; >ffff = not open
_edb.file.find.exit:
        ai    stack,2                       ; Pop [i]
        bl    @_edb.table.exit              ; Restore >b000 from shadow
        .popregs 4

***************************************************************
* edb.file.syncactive
* Refresh the active slot's FCB snapshot from resident state
***************************************************************
*  bl  @edb.file.syncactive      (farjump: bank 8, slot 30;
*                                 bank-8 callers bl the label)
*--------------------------------------------------------------
* INPUT / OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0-tmp1 (.pushregs 3 - the module convention).
*--------------------------------------------------------------
* Remarks
* While a slot is active its FCB snapshot is stale: the typed row,
* the dirty flag, the lock flag and the line count live in the
* resident structures, not in the table. flushrow packs the current
* framebuffer row, table.save writes the FCB (dirty.list's §11.21
* head, lifted into its own entry so the buffer-list dialog can
* refresh on open too - WIP §24 bug 2), and every table reader -
* bufrow's * / L markers and count column, the quit gate's message,
* the close prompt - sees the live buffer. The dialog must call this
* BEFORE mapping the dialog pages: the save remaps >b000 and the
* shadow restore would clobber mapped dialog strings.
********|*****|*********************|**************************
edb.file.syncactive:
        .pushregs 3
        bl      @_edb.file.flushrow           ; pack the uncommitted row first
        mov     @edb.slot.num,tmp0
        dec     tmp0                          ; 0-based slot index
        mov     tmp0,@parm1
        bl      @edb.table.save               ; same-bank label (bank 8)
        .popregs 3

***************************************************************
* edb.file.tablefresh
* Force the FCB table back to its lazy-init state
***************************************************************
*  bl  @edb.file.tablefresh      (farjump: bank 8, slot 31;
*                                 bank-1 boot caller via stub)
*--------------------------------------------------------------
* INPUT / OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* (.pushregs 3 - the enter/exit helpers clobber tmp0-tmp3)
*--------------------------------------------------------------
* Remarks
* SAMS persists across a quit-to-monitor or any soft re-entry while
* the machine stays powered, and the table header is magic-marked:
* the lazy init in _edb.table.enter runs ONCE per power cycle. A
* previous session's slots would therefore survive as phantom
* buffers (find() activates them) with shrunken capacity (WIP §24
* bug 3). Boot calls this before anything touches the table: the
* magic goes absent and the first access reseeds slot 0 exactly
* like power-on. Slot images stay but go invisible - every walk
* gates on the state word. The pool ledger follows through the
* idx.booted clear in main.asm (tv.reset then runs the full index
* clear + sams.pool.init reseed, the power-on path).
*
* Why not clean at quit instead (the first attempt, §24.5): a
* cleanup running inside the quit-key hand-off parked the CPU in
* testing - the tv.quit/set.legacy boundary is hostile territory -
* while the boot-side clear covers crashes and kills too, which a
* quit-time hook never sees. Same guarantee, safer ground.
********|*****|*********************|**************************
edb.file.tablefresh:
        .pushregs 3
        bl      @_edb.table.enter             ; map the table page
        clr     @edb.tbl.magic                ; absent -> lazy reseed on first use
        bl      @_edb.table.exit
        .popregs 3

***************************************************************
* edb.file.dirty.list
* Compose the multi-buffer unsaved-changes message (M2.5)
***************************************************************
*  bl  @edb.file.dirty.list        (farjump: bank 8, slot 24)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* rambuf+32 = [len][chars] message listing every dirty buffer by
*            slot number, e.g.:
*              "#2 DSK1.A, #5 DSK1.B have unsaved changes"
* @outparm1 = number of dirty slots (0 = none)
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The walk index, the dirty count and
* the write pointer ride the stack across the copy calls, which
* clobber tmp0-tmp2; only tmp4 survives them by convention, and
* even that is re-derived each iteration.
*--------------------------------------------------------------
* Remarks
* Two passes over the table inside ONE mapped window (the spec's
* "one temporary map"): pass 1 counts the dirty slots and measures
* the message they would produce, which picks the form; pass 2
* writes it. An inactive slot's dirty flag lives in its FCB
* snapshot, the active slot's in the resident edb.dirty - the same
* dual source as edb.file.slotsDirty (M2.4b).
*
* Form 1 (default) lists every dirty slot with its name. When that
* would not fit the 76-char info line, the message degrades to
* numbers only ("#1, #2, #3 have unsaved changes"); if even that
* overflows (13+ dirty slots, which takes a raised FILES cap), the
* list simply stops at whatever fits - the buffer dialog remains
* the way to see the rest.
*
* The message is built in rambuf+32, the same [len][filename] copy
* area edb.file.name uses (rambuf[0..23] stays reserved as mknum
* scratch). The length byte goes in last, once the total is known.
********|*****|*********************|**************************
edb.file.dirty.list:
        .pushregs 4
        ;------------------------------------------------------
        ; Refresh the active slot's snapshot first (§11.21):
        ; while a slot is active its FCB snapshot is stale -
        ; the typed text and the dirty flag live in the resident
        ; structures, not in the table. flushrow packs the
        ; current row and table.save writes the FCB, so
        ; edb.file.bufrow's * marker - which reads the snapshot -
        ; is true for the active buffer too. The count walk
        ; below already reads the resident flag for the active
        ; slot, so this is purely to make the row display
        ; correct: the quit dialog is drawn right after this
        ; routine returns (the gate), and it lists the slots
        ; through bufrow.
        ;------------------------------------------------------
        bl      @edb.file.syncactive          ; §11.21 refresh - the lifted head
                                              ; (WIP §24): flushrow + save(cur)
        bl      @_edb.table.enter
        ;------------------------------------------------------
        ; Pass 1: count the dirty slots and measure the message
        ;------------------------------------------------------
        clr     tmp3                          ; tmp3 = dirty count
        clr     tmp2                          ; tmp2 = measured total
        clr     tmp1                          ; tmp1 = slot index i
p1loop:
        mov     tmp1,tmp0
        sla     tmp0,8                    ; tmp0 = i * 256
        li      tmp4,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; sum -> tmp4 = &slot
        ;---- state: >ffff = in use ----
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     p1loop.next
        ;---- dirty: resident flag for the active slot (the snapshot
        ; would be stale), snapshot bit for an inactive one - the
        ; same test as edb.file.slotsDirty ----
        mov     @edb.tbl.cur,tmp0
        c       tmp0,tmp1                  ; Z=1 when the slot is active
        jeq     p1loop.resident
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     p1loop.test
p1loop.resident:
        mov     @edb.dirty,tmp0
p1loop.test:
        ci      tmp0,>ffff
        jne     p1loop.next
        ;---- dirty: measure this entry ("#N NAME") ----
        inc     tmp3                          ; count++
        mov     tmp1,tmp0
        inc     tmp0                          ; N = i + 1
        ci      tmp0,>000a
        jhe     p1loop.2dig
        li      tmp2,3                     ; "#N " = 3 chars
        jmp     p1loop.sum
p1loop.2dig:
        li      tmp2,4                     ; "#NN " = 4 chars
p1loop.sum:
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.filename - edb.struct
        movb    *tmp0,tmp0
        srl     tmp0,8                    ; name length
        a       tmp0,tmp2                  ; tmp2 += namelen (sum -> op2)
p1loop.next:
        inc     tmp1
        mov     tmp1,tmp0
        c       @edb.table.limit,tmp0       ; i != limit -> next slot
        jne     p1loop                      ; (CI is literal-only; i
                                            ; counts up from 0 by 1)
        ;---- separators + suffix ----
        ; total += 2 * (C - 1) + suffix (20 singular / 21 plural)
        mov     tmp3,tmp0
        dec     tmp0                          ; C - 1
        sla     tmp0,1                     ; 2 * (C - 1)
        a       tmp0,tmp2                  ; tmp2 += separators
        mov     tmp3,tmp0
        ci      tmp0,1
        jne     p1loop.plur
        li      tmp0,20                      ; " has unsaved changes"
        jmp     p1loop.suf
p1loop.plur:
        li      tmp0,21                      ; " have unsaved changes"
p1loop.suf:
        a       tmp0,tmp2                  ; tmp2 = total message length
        ;------------------------------------------------------
        ; Tier decision: does the full form fit on the info line?
        ;------------------------------------------------------
        ci      tmp2,>004c                 ; 76 = info line width
        jle     p2.form1                   ; fits -> form 1 (with names)
        ;------------------------------------------------------
        ; Form 2: numbers only - the full form would overflow the
        ; 76-char info line. Entries "#N" joined by ", "; the
        ; budget cap is 55 so the worst-case suffix (" have
        ; unsaved changes", 21) always fits after it. When the
        ; entries themselves exhaust the cap, the list stops there
        ; (the buffer dialog remains the way to see the rest).
        ;------------------------------------------------------
p2.form2:
        ;---- frame: [C][i][wp] ----
        dect  stack
        mov   tmp3,*stack                  ; [C]
        clr   tmp1                          ; i = 0
        dect  stack
        mov   tmp1,*stack                  ; [i]
        li    tmp2,rambuf+33               ; wp = base
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
w2loop:
        mov   *stack+,tmp2                 ; pop wp
        mov   *stack+,tmp3                ; pop i
        ;---- done? ----
        mov   tmp3,tmp0
        c     @edb.table.limit,tmp0        ; i >= limit -> done (the
        jle   w2.done                      ; cfg.fav drop idiom; CI is
                                           ; literal-only and would
                                           ; compare i against >a6e4)
        ;---- &slot ----
        mov   tmp3,tmp0
        sla   tmp0,8
        li    tmp4,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; tmp4 = &slot
        ;---- in use? ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   w2.adv
        ;---- dirty? ----
        mov   @edb.tbl.cur,tmp0
        c       tmp0,tmp3                  ; Z=1 when the slot is active
        jeq     w2.resident
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     w2.test
w2.resident:
        mov   @edb.dirty,tmp0
w2.test:
        ci    tmp0,>ffff
        jne   w2.adv
        ;=== dirty: write "#N" ===
        ;---- budget: n = wp - base (tmp2 = wp survives) ----
        mov   tmp2,tmp0
        li    tmp1,rambuf+33
        s       tmp1,tmp0                  ; tmp0 = n (diff -> op2)
        ;---- the first entry always fits; later ones need room
        ; for the separator plus "#N" (2 or 3 chars) ----
        ci    tmp0,0
        jeq     w2.write
        mov   tmp3,tmp1
        inc   tmp1                          ; N = i + 1
        ci    tmp1,>000a
        jhe     w2.3dig
        ;---- entrylen = 2: fits while n <= 51 ----
        ci    tmp0,51
        jgt     w2.done
        jmp     w2.write
w2.3dig:
        ;---- entrylen = 3: fits while n <= 50 ----
        ci    tmp0,50
        jgt     w2.done
w2.write:
        ;---- separator? (wp != base -> not the first entry) ----
        li    tmp0,rambuf+33
        c       tmp0,tmp2
        jeq     w2.nosep
        li    tmp1,>2c00                  ; ','
        movb  tmp1,*tmp2
        inc   tmp2
        li    tmp1,>2000                  ; ' '
        movb  tmp1,*tmp2
        inc   tmp2
w2.nosep:
        ;---- "#N" ----
        li    tmp1,>2300                  ; '#'
        movb  tmp1,*tmp2
        inc   tmp2
        mov   tmp3,tmp0
        inc   tmp0                          ; N = i + 1
        ci    tmp0,>000a
        jhe     w2.2dig
        sla   tmp0,8
        li    tmp1,>3000                   ; '0'
        a       tmp0,tmp1                  ; tmp1 = '0' + N
        movb  tmp1,*tmp2
        inc   tmp2
        jmp     w2.adv
w2.2dig:
        li    tmp1,>3100                  ; '1' (N is 10)
        movb  tmp1,*tmp2
        inc   tmp2
        ai    tmp0,-10
        sla   tmp0,8
        li    tmp1,>3000
        a       tmp0,tmp1
        movb  tmp1,*tmp2
        inc   tmp2
w2.adv:
        inc   tmp3                          ; i++
        dect  stack
        mov   tmp3,*stack                  ; [i]
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
        jmp   w2loop
w2.done:
        jmp   wdone
        ;------------------------------------------------------
        ; Form 1: every dirty slot with its name. Entries "#N NAME"
        ; joined by ", "; the name is copied with xpym2m, which
        ; clobbers tmp0-tmp2, so the updated [i][wp] rides the
        ; stack across the call.
        ;------------------------------------------------------
p2.form1:
        ;---- frame: [C][i][wp] ----
        dect  stack
        mov   tmp3,*stack                  ; [C]
        clr   tmp1                          ; i = 0
        dect  stack
        mov   tmp1,*stack                  ; [i]
        li    tmp2,rambuf+33               ; wp = base
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
w1loop:
        mov   *stack+,tmp2                 ; pop wp
        mov   *stack+,tmp3                ; pop i
        ;---- done? ----
        mov   tmp3,tmp0
        c     @edb.table.limit,tmp0        ; i >= limit -> done (the
        jle   w1.done                      ; cfg.fav drop idiom; CI is
                                           ; literal-only and would
                                           ; compare i against >a6e4)
        ;---- &slot ----
        mov   tmp3,tmp0
        sla   tmp0,8
        li    tmp4,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; tmp4 = &slot
        ;---- in use? ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   w1.skip
        ;---- dirty? ----
        mov   @edb.tbl.cur,tmp0
        c       tmp0,tmp3                  ; Z=1 when the slot is active
        jeq     w1.resident
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     w1.test
w1.resident:
        mov   @edb.dirty,tmp0
w1.test:
        ci    tmp0,>ffff
        jne   w1.skip
        ;=== dirty: write "#N NAME" ===
        ;---- separator? (wp != base -> not the first entry) ----
        li    tmp0,rambuf+33
        c       tmp0,tmp2
        jeq     w1.hdr
        li    tmp1,>2c00                  ; ','
        movb  tmp1,*tmp2
        inc   tmp2
        li    tmp1,>2000                  ; ' '
        movb  tmp1,*tmp2
        inc   tmp2
w1.hdr:
        ;---- "#N " ----
        inc   tmp3                          ; tmp3 = N = i + 1
        li    tmp1,>2300                  ; '#'
        movb  tmp1,*tmp2
        inc   tmp2
        mov   tmp3,tmp0
        ci    tmp0,>000a
        jhe     w1.2dig
        sla   tmp0,8
        li    tmp1,>3000                  ; '0'
        a       tmp0,tmp1                  ; tmp1 = '0' + N
        movb  tmp1,*tmp2
        inc   tmp2
        jmp     w1.sp
w1.2dig:
        li    tmp1,>3100                  ; '1' (N is 10)
        movb  tmp1,*tmp2
        inc   tmp2
        ai    tmp0,-10
        sla   tmp0,8
        li    tmp1,>3000
        a       tmp0,tmp1
        movb  tmp1,*tmp2
        inc   tmp2
w1.sp:
        li    tmp1,>2000                  ; ' '
        movb  tmp1,*tmp2
        inc   tmp2
        ;---- name: read the length byte, then copy the chars ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.filename - edb.struct
        movb  *tmp0,tmp0
        srl   tmp0,8                    ; tmp0 = namelen
        ;---- keep the name's start position for the copy call;
        ; wp' = wp + namelen is what the NEXT entry starts after
        mov   tmp2,tmp1                  ; tmp1 = wp (copy dst)
        a       tmp0,tmp2                  ; tmp2 = wp' (sum -> op2)
        ;---- stash [i'][wp'] before the copy call (it clobbers
        ; tmp0-tmp2) ----
        dect  stack
        mov   tmp3,*stack                  ; [i'] (= N = i + 1)
        dect  stack
        mov   tmp2,*stack                  ; [wp'] (top)
        ;---- rotate: tmp0 = src, tmp1 = dst, tmp2 = count ----
        mov   tmp0,tmp2                  ; count = namelen
        mov   tmp4,tmp0                  ; &slot -> tmp0
        ai    tmp0,edb.fcb.edb + edb.filename - edb.struct + 1
        ci    tmp2,0
        jeq     w1.after                  ; empty name (defensive)
        bl    @xpym2m                    ; copy the name into the message
w1.after:
        ;---- next slot (the head pops the stashed frame) ----
        jmp   w1loop
w1.skip:
        inc   tmp3                          ; i++
        dect  stack
        mov   tmp3,*stack                  ; [i]
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
        jmp   w1loop
w1.done:
        jmp   wdone
        ;------------------------------------------------------
        ; Epilogue: verb suffix, length byte, count, window exit
        ;------------------------------------------------------
wdone:
        mov   *stack+,tmp3                  ; pop C
        ;---- verb: C == 1 -> "has", else -> "have" ----
        ci    tmp3,1
        jne   wdone.plur
        ; " has unsaved changes" (20 chars)
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6800                  ; 'h'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7300                  ; 's'
        movb  tmp0,*tmp2
        inc   tmp2
        jmp   wdone.mid
wdone.plur:
        ; " have unsaved changes" (21 chars)
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6800                  ; 'h'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7600                  ; 'v'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6500                  ; 'e'
        movb  tmp0,*tmp2
        inc   tmp2
wdone.mid:
        ; " unsaved changes" (15 chars, shared by both forms)
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7500                  ; 'u'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6e00                  ; 'n'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7300                  ; 's'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7600                  ; 'v'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6500                  ; 'e'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6400                  ; 'd'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6300                  ; 'c'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6800                  ; 'h'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6e00                  ; 'n'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6700                  ; 'g'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6500                  ; 'e'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7300                  ; 's'
        movb  tmp0,*tmp2
        inc   tmp2
        ;---- length byte = n = wp - base ----
        mov   tmp2,tmp0
        li    tmp1,rambuf+33
        s       tmp1,tmp0                  ; tmp0 = n (diff -> op2)
        sla   tmp0,8                    ; MSB-aligned length word
        li    tmp1,rambuf+32
        movb  tmp0,*tmp1
        ;---- count ----
        mov   tmp3,@outparm1
        bl      @_edb.table.exit              ; Restore >b000 from shadow
        .popregs 4

***************************************************************
* edb.file.saveall
* Save every dirty, savable buffer - the Save All core (WIP §17)
***************************************************************
*  bl  @edb.file.saveall        (module-internal: edk.act.save.all
*                               and the quit dialog's ENTER reach
*                               it directly - no vector)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = number of buffers saved
* @outparm2 = number skipped - dirty but not savable silently:
*             a New file without a name (it needs the Save
*             dialog), or a special file (read-only / TI Basic -
*             a TI Basic buffer is uncrunched, never written
*             back as DV80)
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The walk index rides the stack for
* the whole iteration - every call below clobbers tmp0-tmp3 -
* and is reloaded after each one, the w2loop discipline.
*--------------------------------------------------------------
* Remarks
* One walk over the table, one verdict per slot. The active
* slot's truth is the resident state (dirty/special/name), an
* inactive slot's is its FCB snapshot - the dual source of
* edb.file.slotsDirty and edb.file.dirty.list. A savable slot
* is activated (the outgoing buffer is flushed and snapshotted
* first), its uncommitted framebuffer row packed (flushrow -
* a no-op for a freshly activated slot, essential for the
* already-active one), saved under its own descriptor
* (edb.filename, [len][device.name]), and the clean state
* snapshotted back (table.save refreshes dirty and txend).
*
* I/O errors: fm.savefile shows the fioerr message and clears
* edb.dirty unconditionally (pre-existing single-file
* semantics - a failed save reads clean afterwards), so a
* failed save counts as saved here. Skipped buffers stay
* dirty; the caller decides what they mean (the quit dialog
* re-scans and re-raises while any remain.
*
* The counters ride core1.free1 (>a04a, declared free) - NOT the
* outparm words: the save chain clobbers them (fh.file.common
* returns its result in @outparm1, and idx.pointer - the line
* access hot path every saved line runs through - returns the
* resolved SAMS page in @outparm2). The private words are copied
* to @outparm1/@outparm2 only after the walk ends, when nothing
* clobbers them any more.
********|*****|*********************|**************************
sa.cnt.saved  equ  core1.free1
sa.cnt.skip   equ  core1.free1 + 2
edb.file.saveall:
        .pushregs 4
        clr   @sa.cnt.saved             ; saved = 0
        clr   @sa.cnt.skip              ; skipped = 0
        clr   tmp1
        dect  stack
        mov   tmp1,*stack               ; [i]
sa.loop:
        mov   *stack,tmp1               ; i (peek)
        ;---- active slot: the resident state is the truth. The
        ; active index comes from the resident mirror edb.slot.num
        ; (= cur+1, refreshed by every table.load) - edb.tbl.cur
        ; itself is a table-header field behind the >b000 window
        ; and only readable while the table is mapped, which this
        ; verdict runs outside of ----
        mov   @edb.slot.num,tmp0
        dec   tmp0
        c     tmp0,tmp1
        jeq   sa.active
        ;---- inactive: one table map reads the verdict ----
        bl      @_edb.table.enter
        mov   *stack,tmp1               ; reload i (enter clobbers)
        mov   tmp1,tmp0
        sla   tmp0,8
        li    tmp4,edb.table.win + edb.table.slot0
        a     tmp0,tmp4                 ; tmp4 = &slot (sum -> op2)
        ;---- in use? (state >ffff = in use) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   sa.free
        ;---- dirty? (snapshot word >ffff - the slotsDirty
        ; source for an inactive slot) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   sa.free
        ;---- special file? (0 normal / 2 read-only / 3 TI
        ; Basic - never savable silently) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.special.file - edb.struct
        mov   *tmp0,tmp0
        ci    tmp0,0
        jne   sa.skipped
        ;---- named? (inline name length byte; 0 = New file) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.filename - edb.struct
        movb  *tmp0,tmp0
        srl   tmp0,8
        ci    tmp0,0
        jeq   sa.skipped
        bl      @_edb.table.exit
        ;---- savable: switch to the slot (redraw included),
        ; then save ----
        mov   *stack,tmp1               ; reload i (exit clobbers)
        mov   tmp1,@parm1
        bl    @edb.file.activate
        jmp   sa.save
sa.free:
        bl      @_edb.table.exit
        jmp   sa.next
sa.skipped:
        bl      @_edb.table.exit
        inc   @sa.cnt.skip
        jmp   sa.next
sa.active:
        ;---- resident verdict: no map (the active slot is
        ; resident) ----
        mov   @edb.dirty,tmp0
        ci    tmp0,>ffff
        jne   sa.next                   ; clean
        mov   @edb.special.file,tmp0
        ci    tmp0,0
        jne   sa.skipped.r              ; special file
        li    tmp0,edb.filename
        movb  *tmp0,tmp0
        srl   tmp0,8
        ci    tmp0,0
        jeq   sa.skipped.r              ; New file without a name
        jmp   sa.save
sa.skipped.r:
        inc   @sa.cnt.skip
        jmp   sa.next
sa.save:
        ;---- pack the uncommitted framebuffer row (a no-op for
        ; a freshly activated slot; essential for the
        ; already-active one - typed text never reaches the SAMS
        ; run until the row packs, WIP §11.16), save under the
        ; slot's own descriptor, snapshot the clean state back ----
        bl    @_edb.file.flushrow
        li    tmp0,edb.filename
        mov   tmp0,@parm1               ; [len][device.name]
        clr   @parm2                    ; first line
        mov   @edb.lines,tmp0
        mov   tmp0,@parm3               ; last line
        li    tmp0,id.file.savefile
        mov   tmp0,@parm4
        bl    @fm.savefile              ; bank-2 stub
        inc   @sa.cnt.saved
        mov   *stack,tmp1               ; reload i (save clobbers)
        mov   tmp1,@parm1
        bl    @edb.table.save           ; dirty=0 + txend refreshed
sa.next:
        mov   *stack,tmp1               ; i
        inc   tmp1
        mov   tmp1,*stack               ; [i] in place
        mov   tmp1,tmp0
        c     @edb.table.limit,tmp0     ; i != limit -> next slot
        jne   sa.loop                   ; (the cfg.fav drop idiom;
                                        ; CI is literal-only)
        ;---- hand the counts over: the walk is done, nothing
        ; clobbers the outparm words any more ----
        mov   @sa.cnt.saved,tmp0
        mov   tmp0,@outparm1            ; saved
        mov   @sa.cnt.skip,tmp0
        mov   tmp0,@outparm2            ; skipped
        ai    stack,2                   ; pop [i] - balance
        .popregs 4

***************************************************************
* edk.act.save.all
* Save every dirty buffer - the FCTN+M chord (WIP §17). The
* editor scope and the Save dialog share the chord; the quit
* dialog's ENTER reaches the same core (edb.file.saveall).
***************************************************************
*  b   @edk.act.save.all        (keyboard action, via vector;
*                               bank 8, slot 28 - the rebalancing
*                               playbook: bank 1 sits at the
*                               ceiling, the action lives with
*                               the file machinery)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none - the message "<saved> saved[, <skipped> skipped]"
* reports the outcome on the error line
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1 (.pushregs 2); the counts ride the outparm words
* across the copies (xpym2m clobbers tmp0-tmp2 and advances
* tmp0/tmp1 by the byte count)
********|*****|*********************|**************************
edk.act.save.all:
        .pushregs 2
        bl    @edb.file.saveall         ; same module
        ;---- message at rambuf+24 (length byte +24, chars
        ; +25.. - rambuf[0..23] stays the mknum scratch) ----
        li    tmp1,rambuf+25            ; wp
        mov   @outparm1,tmp0
        bl    @_sa.num                  ; the digit(s)
        li    tmp0,txt.saveall.saved+1  ; ' saved' (skip the
        li    tmp2,6                    ; length byte)
        bl    @xpym2m                   ; tmp1 advances by 6
        mov   @outparm2,tmp0
        ci    tmp0,0
        jeq   _sa.msg.done
        li    tmp0,txt.saveall.comma+1  ; ', '
        li    tmp2,2
        bl    @xpym2m
        mov   @outparm2,tmp0
        bl    @_sa.num
        li    tmp0,txt.saveall.skipped+1 ; ' skipped'
        li    tmp2,8
        bl    @xpym2m
_sa.msg.done:
        ;---- length byte = chars + 1: error.display copies len
        ; bytes total (the length byte + len-1 chars, WIP §11.17
        ; trap 1) ----
        mov   tmp1,tmp0
        li    tmp2,rambuf+25
        s     tmp2,tmp0                 ; chars (diff -> op2)
        inc   tmp0
        sla   tmp0,8
        li    tmp1,rambuf+24
        movb  tmp0,*tmp1
        ;---- the odd-source copies above set CONFIG bit 0 and
        ; never clear it (spectra2's cpyodd word-copy flag, WIP
        ; §11.19 bug 2) - clear it before anything reads it
        ; (the pane.topline idiom) ----
        andi  config,>7fff
        li    tmp0,rambuf+24
        mov   tmp0,@parm1
        bl    @error.display            ; bank-8 stub (trmp form)
        .popregs 2

***************************************************************
* _sa.num
* Append the decimal digits of N (0..10) at *tmp1, advance tmp1
***************************************************************
*  bl  @_sa.num                 (private - module callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = N (0..10), tmp1 = write pointer
*--------------------------------------------------------------
* Notes
* Characters are MSB-aligned and movb stores the high byte, so
* the digit is built as '0' + (N << 8); A leaves its sum in the
* second operand (the guard/bufrow idiom). N <= 10, so one or
* two digits.
********|*****|*********************|**************************
_sa.num:
        ci    tmp0,>000a
        jlt   _sa.num.one               ; (xas99 has no JGE)
        li    tmp2,>3100                ; '1'
        movb  tmp2,*tmp1
        inc   tmp1
        li    tmp2,>3000                ; '0'
        movb  tmp2,*tmp1
        inc   tmp1
        b     *r11
_sa.num.one:
        sla   tmp0,8                    ; N into the high byte
        li    tmp2,>3000                ; '0'
        a     tmp0,tmp2                 ; tmp2 <- '0' + N
        movb  tmp2,*tmp1
        inc   tmp1
        b     *r11

***************************************************************
* Save All message fragments - the module's own data in bank 8
* (the resident string segment has no headroom, WIP §11.20)
***************************************************************
txt.saveall.saved   stri ' saved'
txt.saveall.comma   stri ', '
txt.saveall.skipped stri ' skipped'

***************************************************************
* edk.act.quit.key
* Quit dialog keys (WIP §17.5)
***************************************************************
*  b   @edk.act.quit.key        (keyboard action, via vector;
*                               bank 8, slot 29)
*--------------------------------------------------------------
* INPUT
* @keycode1 = the scanned key (plain byte)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1 (.pushregs 2)
*--------------------------------------------------------------
* Remarks
* ENTER: save all dirty buffers, then re-scan - none dirty ->
* quit (winrestore + tv.quit, the quit.final body); any remain
* (a nameless New file, a special file) -> re-raise with the
* updated list. F6/SPACE: discard and quit - straight to
* winrestore + tv.quit, no proceed re-execution (SAMS is
* volatile; §11.20's resident-dirty-clear trap does not apply).
* F9: back to the editor (cmdb.dialog.close restores the view
* over the rows, the buffer dialog's F9 proves the mechanism).
* Everything else is swallowed.
********|*****|*********************|**************************
edk.act.quit.key:
        .pushregs 2
        mov   @keycode1,tmp0
        ci    tmp0,key.enter
        jeq   edk.act.quit.key.enter
        ci    tmp0,key.fctn.6
        jeq   edk.act.quit.key.discard
        ci    tmp0,key.space
        jeq   edk.act.quit.key.discard
        ci    tmp0,key.fctn.9
        jeq   edk.act.quit.key.back
        b     @edk.act.quit.key.exit
edk.act.quit.key.discard:
        bl    @edb.file.winrestore      ; same module
        b     @tv.quit                  ; resident - leave for the monitor
edk.act.quit.key.back:
        bl    @cmdb.dialog.close        ; bank 6 stub
        b     @edk.act.quit.key.exit
edk.act.quit.key.enter:
        bl    @edb.file.saveall         ; same module
        bl    @edb.file.dirty.list      ; same module - outparm1 = dirty count
        mov   @outparm1,tmp0
        ci    tmp0,0
        jne   edk.act.quit.key.raise
        bl    @edb.file.winrestore
        b     @tv.quit
edk.act.quit.key.raise:
        ; Some buffers could not be saved - a nameless New
        ; file or a special file, which saveall skips. The
        ; list would need a redraw to clear the saved
        ; buffers' marks; that is deferred (it needs a
        ; bank-8 -> bank-3 stub for dialog.bufs, and the
        ; bank-8 stub area is range-tight - WIP §17.5). The
        ; dialog stays as it is - F6/SPACE discard and quit,
        ; F9 goes back - and the saved buffers are saved
        ; either way; only their marks are stale.
edk.act.quit.key.exit:
        .popregs 2
