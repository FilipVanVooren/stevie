***************************************************************
* FILE......: edb.file.open.asm
* Purpose...: Open preparation - dedupe/Q4/slot, corridor carve, windows
***************************************************************
* prepare is the open-flow spine (WIP-multi-file-buffer.md §12.5):
* flush + snapshot the outgoing buffer, dedupe against the open
* slots (_edb.file.find, edb.file.lookup.asm), Q4-reuse an untouched
* New file, else claim a free slot and carve its text run (1 page +
* the edb.text.resv growth corridor, WIP §32) and index run, point
* the >b000/>c000 windows at the runs, zero the index run, tv.reset,
* snapshot and rebuild the bitmap. _edb.file.claim validates a
* digit-key target slot (WIP §15); _edb.file.prepare.ixclear zeroes
* a fresh index run through >b000. The fail paths degrade honestly
* ("Index full." / "Too many files.").
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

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
