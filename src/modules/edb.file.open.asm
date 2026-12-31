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
*          slot (the caller must have verified it free). Two
*          caller classes ride this path: the digit/chord
*          handlers stop after prepare (the slot keeps its
*          [New file] identity), and fm.loadfile.slot (WIP-open-
*          into-buffer.md §4) carries the descriptor in @parm1
*          and LOADS into the carved slot - the tail is
*          slot-agnostic, the caller does the load. Read in the
*          prologue and stashed on the stack: the calls below
*          (flushrow's bank-1 stub alone) clobber @parm2.
*          Callers that do not use a target (fm.loadfile) must
*          set >ffff explicitly.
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
* about a slot the caller verified free. The digit/chord callers
* stop here - the slot keeps its [New file] identity; fm.loadfile.slot
* (WIP-open-into-buffer.md §4) additionally rides the path WITH a
* descriptor and loads into the carved slot (the tail is
* slot-agnostic; the load lives in the caller). There is no second
* copy of the carve algorithm - the tail is reached by label, so
* the entries cannot diverge (the parallel-entry shape of attempt
* #1, WIP §15.2).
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
        ;---- Table exhausted: RECLAIM-AT-THE-DOOR (owner item 3).
        ;     An IN_USE slot whose buffer failed to materialize holds
        ;     its SAMS carve hostage for the rest of the session - the
        ;     historical "too many files while buffers look empty"
        ;     contradiction. Walk the table for those ghosts and
        ;     release them through edb.file.close (#162's rollback
        ;     machinery - same safety pedigree) BEFORE the fail.noslot
        ;     routing decision runs, then retry the allocation ONCE.
        ;     Zero ghosts found (or the retry still failing) falls
        ;     into the UNCHANGED fail.noslot routing: a healthy
        ;     exhaustion behaves exactly as it did before the reclaim
        ;     existed. Anything ambiguous is left untouched by the
        ;     scan's signature (see _edb.file.reclaim) - a wrong free
        ;     of a live slot is data loss and is forbidden by design.
        bl      @_edb.file.reclaim           ; @outparm1 = #ghosts freed
        mov     @outparm1,tmp1               ; CI takes a register/literal,
        ci      tmp1,0                       ; not an address word (find idiom)
        jeq     _edb.file.prepare.noghost    ; No ghosts - today's route
        bl      @edb.table.alloc             ; ONE retry after the reclaim
        mov     @outparm1,tmp4
        ci      tmp4,>ffff
        jne     _edb.file.prepare.newslot.ok ; The reclaimed slot serves
_edb.file.prepare.noghost:
        b       @_edb.file.prepare.fail.noslot ; Table full (the FILES
        ;     cap): the loadbuf reroute in carve.asm decides what the
        ;     user sees; nothing was allocated, so no run/slot release
        ;     happens first.

***************************************************************
* _edb.file.reclaim
* Orphan-slot reclaim at the table-exhaustion door
***************************************************************
*  bl  @_edb.file.reclaim         (private - prepare's newslot
*                                  path only, right after
*                                  edb.table.alloc said >ffff)
*--------------------------------------------------------------
* INPUT
* none - reads the cap from @edb.table.limit and walks the FCB
*          table through the bank-8 window drivers.
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = number of ghost slots released (0 = none found; the
*            caller then routes exactly as before the reclaim ran)
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The walk index rides the stack across
* edb.file.close (balanced inside); the freed counter rides tmp4 -
* close's own .pushregs 4 frame plus its callees' contracts
* (table enter/exit and sams.pool.free document tmp0-tmp3 /
* tmp0-tmp4 clobbers respectively) keep it alive on every path,
* and _edb.table.exit does not touch tmp4 either. The one path
* that could miscount is close case C's tv.reset stub call, which
* no contract pins tmp4 against - case C needs count == 1, and at
* the door the table is FULL (count >= limit), so only the
* degenerate FILES=1 configuration reaches it; there a miscount
* can only spend one extra alloc attempt or lose one retry, and
* both land on the identical fail.noslot routing.
*--------------------------------------------------------------
* Remarks
* GHOST SIGNATURE - a slot below the cap is an orphan only when
* ALL of these hold (any miss leaves the slot untouched; the worst
* case equals today's behaviour):
*   state == >ffff       in use (the alloc/find/name convention);
*   slot != 0            the boot/Q4 seed slot owns the pool's seed
*                        runs (>40/>20) and the Q4 reuse path keys
*                        on it - reclaim never touches slot 0;
*   inline name empty    the [len] byte at slot + edb.fcb.edb +
*                        (edb.filename - edb.struct) is 0 - the
*                        codebase's own "unsaved New file" test (the
*                        buffer-list panel renders an empty name as
*                        txt.newfile; edb.init, abort.name and
*                        edb.file.reseed all clear exactly this byte
*                        so dedupe never matches). Every SUCCESSFULLY
*                        opened buffer carries its staged real name
*                        here once snapshotted, so a named slot is
*                        never a candidate;
*   snapshot clean       edb.dirty == 0 inside the image: a parked
*                        EDITED New file (typed, switched away, never
*                        saved under a name) also shows the empty
*                        name - the dirty flag separates it from a
*                        failed-load ghost, whose prepare-time reset
*                        (prepare clears edb.dirty before the
*                        snapshot) left no edits behind;
*   runs recorded        txstart != 0 and ixstart != 0: every in-use
*                        non-seed slot was carved by prepare before
*                        anything around it could fail, so a zero run
*                        record means an unexplained image -
*                        ambiguous, left untouched.
* Release goes through edb.file.close - the SAME machinery #162's
* loader rollback uses. Case A (inactive ghost) frees the FCB union
* extents and releases the slot; case B (ACTIVE ghost - the shape an
* interrupted load leaves: prepare activated it and nothing since
* deactivated it) activates a successor first, then frees, exactly
* as the rollback does today. Pages an earlier partial free already
* returned are re-freed safely: sams.pool.free counts only marked
* bytes (idempotent), the pedigree #162 ships with. The walk visits
* each index once; close case A/B never changes another slot's state
* bits, so the scan semantics stay stable while it releases.
********|*****|*********************|**************************
_edb.file.reclaim:
        .pushregs 4
        bl      @_edb.table.enter            ; map the table (magic present)
        li      tmp0,0
        dect    stack
        mov     tmp0,*stack                  ; [i] = 0
        clr     tmp4                         ; freed counter
_edb.file.reclaim.scan:
        mov     *stack,tmp1                  ; i
        mov     @edb.table.limit,tmp0
        c       tmp1,tmp0                    ; i - limit (the find idiom)
        jhe     _edb.file.reclaim.done       ; i >= limit -> walk complete
        sla     tmp1,8                       ; i * 256
        li      tmp3,edb.table.win + edb.table.slot0
        a       tmp1,tmp3                    ; &slot (offset rides tmp1,
                                            ; base accumulates - §15.5)
        ;---- In use? ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.state
        mov     *tmp1,tmp1
        ci      tmp1,0
        jeq     _edb.file.reclaim.next       ; Free slot -> skip
        ;---- Not the boot/Q4 seed slot? ----
        mov     *stack,tmp1
        ci      tmp1,0
        jeq     _edb.file.reclaim.next       ; Slot 0 - never reclaim
        ;---- Inline name empty? ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.edb + edb.filename - edb.struct
        movb    *tmp1,tmp1
        srl     tmp1,8                       ; MOVB lands in the high half
        ci      tmp1,0
        jne     _edb.file.reclaim.next       ; Named -> live file, keep
        ;---- Snapshot clean (no unsaved edits)? ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp1,tmp1
        ci      tmp1,0
        jne     _edb.file.reclaim.next       ; Edited New file - keep
        ;---- Runs recorded? ----
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.txstart
        mov     *tmp1,tmp1
        ci      tmp1,0
        jeq     _edb.file.reclaim.next       ; Never-carved image: ambiguous
        mov     tmp3,tmp1
        ai      tmp1,edb.fcb.ixstart
        mov     *tmp1,tmp1
        ci      tmp1,0
        jeq     _edb.file.reclaim.next       ; Ditto
        ;---- GHOST: release through the close machinery ----
        inc     tmp4
        mov     *stack,tmp1
        mov     tmp1,@parm1                  ; The slot index
        bl      @edb.file.close              ; Case A/B per activeness
_edb.file.reclaim.next:
        mov     *stack,tmp1
        inc     tmp1
        mov     tmp1,*stack                  ; i++
        b       @_edb.file.reclaim.scan
_edb.file.reclaim.done:
        mov     tmp4,@outparm1               ; Report before the exit
        ai      stack,2                      ; Pop [i] (balanced frame)
        bl      @_edb.table.exit             ; Restores >b000 from shadow
        .popregs 4
