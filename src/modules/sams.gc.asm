***************************************************************
* FILE......: sams.gc.asm
* Purpose...: SAMS pool compaction - full text+index repair pass
***************************************************************
* Garbage collection for the shared SAMS pool (GC Phase 2, the
* design the Phase-0 report locked: FULL text+index compaction,
* triggered repair-and-retry on allocation refusal - eager
* thresholds were proven unsound, failures measured at freecnt
* 161-185). The pool's physics fragment it even while mostly
* free: text carves ascend first-fit and drain trenches tight,
* index runs cluster top-down and grow upward, every non-Q4 load
* relocates its index (want = max(needed, 2*ixlen)), and closed
* buffers leave mid-pool holes. A load can then die against a
* wall of foreign marks with ~180 pages free. Compaction moves
* EVERY live slot's runs - text over the UNION extent (used
* pages + growth corridor, the edb.file.close rule) and the full
* index extent - into freshly allocated blocks, then re-derives
* the bitmap ledger from the committed records.
*
* Placement policy reuses the pool's own dynamics instead of
* inventing geometry: text blocks go through sams.pool.alloc
* (first-fit ascending - they pack the low holes), index blocks
* through sams.pool.allocg (top-down with the free-page-below
* guard - the §11.12 adjacency rule stays alive). The leftover
* free space coalesces into one large central run that every
* growth path can consume before meeting a foreign mark.
*
* Per-run contract (the §7 invariant checklist, ixreloc/loaddone
* precedents - honored in THIS order for every run):
*   alloc-new -> byte-exact copy -> free-old -> shift mirrors ->
*   commit FCB fields. Failure BEFORE a run's commit leaves the
*   old run fully intact (records + marks), so an aborted pass
*   leaves a mixture of moved and untouched slots - each
*   internally consistent - and the trigger reports honestly.
* Committed fields: text txstart / txlen(=moved extent, corridor
* and grown pages included) / txend(used depth preserved) /
* nfpge (absolute page shifted by delta; nfoff is a within-page
* offset and cannot move); index ixstart / idxlo / idxpg / idxhi
* (shifted by delta; ixlen stays the committed run length - the
* sweep marks [ixstart,ixlen-1] AND [ixstart,idxhi], so an
* over-committed tail stays covered). Resident mirrors of the
* ACTIVE slot shift with its runs: edb.sams.page/lopage/hipage +
* tv.sams.c000 for text; idx.sams.lopage/hipage/page +
* tv.sams.b000 + idx.run.end for index. Dirty flags and view
* state (topline/column/vwco/fbrow) are NEVER touched.
* edb.next_free.ptr and edb.top.ptr are window-form (>c000-based)
* pointers - the wholesale page copy preserves within-page
* offsets, so they need no shift.
*
* Terminal sweep (ALWAYS runs, success or honest failure): the
* bitmap is cleared and re-marked from the committed FCB records
* (the _edb.file.rebuild scheme: soft corridor reservation +
* hard used extents + both index extents, §36 clamps included),
* free.cnt is recomputed as count - marked, and edb.block.end is
* REBUILT here - GC's duty per the ruling (ixreloc defers it to
* loaddone; compaction has no loaddone coming): the first marked
* page above the ACTIVE slot's max(txend+1, txstart+txlen), else
* the pool end. cur = >ffff (no active slot) -> pool end.
*
* Calling convention
*  bl/farjump @sams.gc.compact   (bank 9 - entry slot 16, re-minted
*                                 from slot 12 in the dev sync: the
*                                 post-#160/#154-era canon claimed
*                                 slots 12-15)
* INPUT
* none (acts on the whole table)
* OUTPUT
* @outparm1 = 1 - every live slot's runs moved and the ledger
*              rebuilt; 0 - the pass could not complete (an
*              allocation was refused or a run record looked
*              corrupt): the state is consistent (the sweep ran;
*              committed runs stay committed; the failing run's
*              old run is intact) and the caller must report the
*              original failure honestly.
* Register usage
* tmp4 carries the slot index across the whole pass. The
* contracts that make that sound: the bank-6 pool stubs preserve
* tmp0-tmp4 (the sams.pool.asm module convention), _gc.copy
* clobbers only tmp0-tmp3 (the ixmove interface), and
* _gc.ton/_gc.toff clobber only tmp0-tmp1 - narrower than the
* bank-8 drivers' tmp0-tmp3, deliberately, so the slot carrier
* survives a table round. _gc.mark/_gc.markresv clobber tmp0-tmp4
* and are sweep-phase only, where the slot pointer rides the
* stack (the rebuild pattern). Everything else rides the working
* stack, LIFO, with the layout noted at each stage.
* Remarks
* PLATFORM HAZARDS carried forward (Phase-0/1 lessons - do not
* "simplify" past these):
*  (i)   xpym2m's aligned-copy path returns via scratchpad code
*        that DOES NOT PRESERVE r11 (measured +0x26 drift; the
*        info-pane keyboard-hook lesson). This module never uses
*        xpym2m: the page copy is the flat ixmove-style 2048-word
*        loop, and no body here may be merged with another that
*        relies on cross-call registers.
*  (ii)  bank-9 -> bank-8 stub round trips EAT tmp4 despite
*        rom.farjump shielding only tmp0-3 (the slotpanel
*        lesson). This module calls NO bank-8 entries - table
*        access, window fixup and the marking primitives are
*        self-contained - and its only far calls are the bank-6
*        pool stubs, whose documented contract preserves tmp0-4.
*        Any future bank-8 call here must reload tmp4 after.
*  (iii) any windowed partial copier variant follows the
*        seed=rows+1 countdown convention (#151 lesson). The
*        copier below is a WHOLESALE page copier (fixed 2048-word
*        body, count-driven outer loop), not a windowed variant -
*        noted so a future windowed sibling does not silently
*        inherit the wrong convention.
*  Branch forms: the xas99 J-forms are SHORT-range only (no long
*        conditional exists in the instruction set - the house
*        engineers around it, cf. carve.asm's "the trampoline
*        keeps the jeq in range"). Every far decision here uses
*        the invert-near-jump + b @label idiom; labels sit at
*        column 0, label-only (xas99 rejects indented/annotated
*        label lines).
* Preconditions (the trigger context guarantees all three):
*  - the FCB table is initialized (magic present): compaction is
*    reachable only from a load/open failure path, long after
*    boot seeding;
*  - NO SAMS dialog is mapped: dialogs.on points >b000 at the
*    dialog page without updating the shadow, and this module
*    maps the table + run pages through >b000 (the same rule the
*    bank-8 table drivers carry - the mem.sams.dialogs.on/off
*    interplay is the caller's responsibility);
*  - the editor is quiescent for the burst (flow-level work, no
*    interrupt polling inside; the pass copies the live set
*    wholesale and returns).
* Limitation (honest, by construction): a run's new block is
* allocated while its old run is still marked (copy-before-free),
* so compaction needs each new block to fit somewhere free at
* its move time - effectively free >= the largest single run. A
* near-maximal single-huge-buffer session therefore fails the
* pass honestly (0) instead of attempting an overlap move this
* module does not implement.
*
* Provenance of cloned bodies (keep in sync if the originals
* change): _gc.copy <- _edb.file.ixmove (edb.file.ixrun.asm);
* _gc.ton/_gc.toff <- _edb.table.enter/_edb.table.exit minus the
* lazy init (edb.table.asm); _gc.mark/_gc.markresv <- the
* identically named helpers (edb.file.bitmap.asm); the sweep's
* marking walk + block.end scan + free.cnt recount <-
* _edb.file.rebuild (edb.file.bitmap.asm). They are cloned, not
* called, because the originals are private to bank 8 - which
* sits at its ceiling (16 B spare) and cannot host GC code.
********|*****|*********************|**************************
sams.gc.compact:
        .pushregs 4
        ;------------------------------------------------------
        ; Result flag rides the deepest stack slot: 1 = compacted,
        ; 0 = honest failure. Every fail exit is reached at a
        ; uniform depth and with the table UNMAPPED (the corrupt-
        ; record guards take the toff detour first), so _gc.fail
        ; just clears the word and falls into the sweep.
        ;------------------------------------------------------
        ; Result contract: @outparm1 = 1 compacted / 0 honest failure.
        ; NO stack-resident flag word: the success marker is stored at
        ; passB.done (with a jump over the fail-clear) and gc.fail clears
        ; it; pool calls stomp @outparm1 mid-pass, so neither store may
        ; happen earlier.
        clr   tmp4                        ; slot i = 0
        ;======================================================
        ; PASS A: text runs (union extent = used + corridor)
        ;======================================================
_gc.passA.loop:
        mov   @edb.table.limit,tmp0
        c     tmp4,tmp0                   ; i - limit (the operand order matters:
        jlt   _gc.passA.body               ; the compare reads i against the cap)
        b     @_gc.passA.done             ; i >= limit -> pass complete
_gc.passA.body:
        ;---- read + allocate ----
        bl    @_gc.ton
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,0
        jne   _gc.passA.r1                 ; in use -> proceed (near)
        b     @_gc.passA.next             ; free slot -> skip (the J-forms are
_gc.passA.r1:
        bl    @_gc.txN                    ; "the trampoline keeps the jeq in range")
        ci    tmp2,0
        jne   _gc.passA.r2
        b     @_gc.passA.bad              ; corrupt record -> honest failure
_gc.passA.r2:
        mov   tmp2,@parm1
        bl    @_gc.toff
        bl    @sams.pool.alloc            ; i @parm1 = N; o @outparm1 (preserves tmp0-4)
        mov   @outparm1,tmp1
        ci    tmp1,0
        jne   _gc.passA.r3
        b     @_gc.fail                   ; refused -> honest failure, old run intact
_gc.passA.r3:
        ;---- copy stage: stack [flag][new_tx] ----
        dect  stack
        mov   tmp1,*stack                 ; [new_tx] across the copier (which eats tmp0-3)
        bl    @_gc.ton
        bl    @_gc.txN                    ; tmp2 = N again (fields still old/pre-commit)
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov   *tmp0,tmp3                  ; old txstart (survives toff: tmp0-1 only)
        bl    @_gc.toff
        mov   *stack,tmp1                 ; new_tx (peek; stays for the later stages)
        mov   tmp3,tmp0                   ; src
        bl    @_gc.copy                   ; i tmp0=src tmp1=dst tmp2=count; clobbers tmp0-3
        ;---- free stage: return the OLD union extent ----
        bl    @_gc.ton
        bl    @_gc.txN                    ; tmp2 = N
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov   *tmp0,tmp0
        mov   tmp0,@parm1                 ; start = old txstart (set BEFORE toff: it eats tmp0)
        mov   tmp2,@parm2                 ; count = N
        bl    @_gc.toff
        bl    @sams.pool.free             ; Preserves tmp0-tmp4
        ;---- mirror stage: ACTIVE slot's resident text state ----
        bl    @_gc.ton
        mov   @edb.tbl.cur,tmp0           ; LEGAL read: the table is mapped (the C1
        c     tmp0,tmp4                   ; gate-4 lesson: unmapped it samples >b000)
        jeq   _gc.passA.mir                ; active -> shift the resident mirrors
        bl    @_gc.toff                   ; inactive -> nothing resident to shift
        b     @_gc.passA.commit
_gc.passA.mir:
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov   *tmp0,tmp0                  ; old txstart
        mov   *stack,tmp1                 ; new_tx (peek)
        mov   tmp1,tmp2
        s     tmp0,tmp2                   ; d = new - old (signed) -> tmp2
        bl    @_gc.toff
        mov   @edb.sams.page,tmp0
        a     tmp2,tmp0
        mov   tmp0,@edb.sams.page
        mov   @edb.sams.lopage,tmp0
        a     tmp2,tmp0
        mov   tmp0,@edb.sams.lopage
        mov   @edb.sams.hipage,tmp0
        a     tmp2,tmp0
        mov   tmp0,@edb.sams.hipage
        mov   @tv.sams.c000,tmp0
        a     tmp2,tmp0
        mov   tmp0,@tv.sams.c000
        ;---- commit stage: stack [flag][new_tx] ----
_gc.passA.commit:
        bl    @_gc.ton
        bl    @_gc.txN                    ; tmp2 = N (the moved extent)
        mov   *stack,tmp1                ; new_tx (peek)
        ; d = new - old txstart, rel = old txend - old txstart;
        ; spill order [d][rel] so the use order (txend' takes
        ; rel, nfpge' takes d) matches LIFO.
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov   *tmp0,tmp3                  ; old txstart
        mov   tmp1,tmp0
        s     tmp3,tmp0                   ; d -> tmp0
        dect  stack
        mov   tmp0,*stack                 ; [d]
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov   *tmp0,tmp0                  ; old txend
        s     tmp3,tmp0                   ; rel -> tmp0
        dect  stack
        mov   tmp0,*stack                 ; [d][rel] (rel top)
        ; W1: txstart' = new
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov   tmp1,*tmp0
        ; W2: txlen' = N (the moved extent - rebuild's resv+used
        ; marking then covers exactly the pages this run holds)
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov   tmp2,*tmp0
        ; W3: txend' = new + rel
        mov   *stack,tmp3                  ; rel (peek; [d][rel], rel on top)
        mov   tmp1,tmp2                    ; new (N was consumed by W2)
        a     tmp3,tmp2                    ; val = new + rel
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov   tmp2,*tmp0
        ai    stack,2                      ; pop [rel] -> top=[d]
        ; W4: nfpge' = *nfpge + d (the absolute page rides the run;
        ; nfoff is a within-page offset and cannot move)
        mov   *stack,tmp3                  ; d (peek)
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.nfpge
        mov   *tmp0,tmp2                   ; current nfpge
        a     tmp3,tmp2
        mov   tmp2,*tmp0
        ai    stack,2                      ; pop [d]
        bl    @_gc.toff
        ai    stack,2                     ; pop [new_tx] (end of slot)
        inc   tmp4
        b     @_gc.passA.loop
_gc.passA.bad:
        bl    @_gc.toff
        b     @_gc.fail
_gc.passA.next:
        bl    @_gc.toff
        inc   tmp4
        b     @_gc.passA.loop
_gc.passA.done:
        ;======================================================
        ; PASS B: index runs (full allocated extent)
        ;======================================================
        clr   tmp4
_gc.passB.loop:
        mov   @edb.table.limit,tmp0
        c     tmp4,tmp0                   ; i - limit (see passA's operand note)
        jlt   _gc.passB.body
        b     @_gc.passB.done             ; pass complete
_gc.passB.body:
        bl    @_gc.ton
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,0
        jne   _gc.passB.r1
        b     @_gc.passB.next             ; free slot -> skip
_gc.passB.r1:
        bl    @_gc.ixN                    ; tmp2 = N_ix (0 = corrupt record)
        ci    tmp2,0
        jne   _gc.passB.r2
        b     @_gc.passB.bad
_gc.passB.r2:
        mov   tmp2,@parm1
        bl    @_gc.toff
        bl    @sams.pool.allocg           ; i @parm1 = N; o @outparm1 (top-down, guarded)
        mov   @outparm1,tmp1
        ci    tmp1,0
        jne   _gc.passB.r3
        b     @_gc.fail
_gc.passB.r3:
        ;---- copy stage: stack [flag][new_ix] ----
        dect  stack
        mov   tmp1,*stack                 ; [new_ix] across the copier
        bl    @_gc.ton
        bl    @_gc.ixN                    ; tmp2 = N
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov   *tmp0,tmp3                  ; old ixstart (survives toff)
        bl    @_gc.toff
        mov   *stack,tmp1                 ; new_ix (peek)
        mov   tmp3,tmp0                   ; src
        bl    @_gc.copy
        ;---- free stage: return the OLD index extent ----
        bl    @_gc.ton
        bl    @_gc.ixN                    ; tmp2 = N
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov   *tmp0,tmp0
        mov   tmp0,@parm1
        mov   tmp2,@parm2
        bl    @_gc.toff
        bl    @sams.pool.free
        ;---- mirror stage: ACTIVE slot's resident index state ----
        bl    @_gc.ton
        mov   @edb.tbl.cur,tmp0
        c     tmp0,tmp4
        jeq   _gc.passB.mir
        bl    @_gc.toff
        b     @_gc.passB.commit
_gc.passB.mir:
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov   *tmp0,tmp0                  ; old ixstart
        mov   *stack,tmp1                 ; new_ix (peek)
        mov   tmp1,tmp2
        s     tmp0,tmp2                   ; d = new - old (signed) -> tmp2
        bl    @_gc.toff
        mov   @idx.sams.lopage,tmp0
        a     tmp2,tmp0
        mov   tmp0,@idx.sams.lopage
        mov   @idx.sams.hipage,tmp0
        a     tmp2,tmp0
        mov   tmp0,@idx.sams.hipage
        mov   @idx.sams.page,tmp0
        a     tmp2,tmp0
        mov   tmp0,@idx.sams.page
        mov   tmp0,@tv.sams.b000          ; Shadow follows the resident (ixreloc
                                          ; idiom: ONE store of the shifted page -
                                          ; an earlier draft re-added delta here
                                          ; and doubled the shadow out of the card,
                                          ; crashing the next page.set guard)
        mov   @idx.run.end,tmp0           ; Exclusive end shifts with the run
        a     tmp2,tmp0
        mov   tmp0,@idx.run.end
        ;---- commit stage: stack [flag][new_ix] ----
_gc.passB.commit:
        bl    @_gc.ton
        mov   *stack,tmp1                ; new_ix (peek)
        ; d = new - old ixstart (ixlen is NOT rewritten: the run
        ; length stays the committed value; the sweep's dual index
        ; marks cover any over-committed tail via idxhi).
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov   *tmp0,tmp3                  ; old ixstart
        mov   tmp1,tmp2
        s     tmp3,tmp2                   ; d -> tmp2
        ; W1: ixstart' = new
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov   tmp1,*tmp0
        ; W2: idxlo' = new (the mirror invariant idxlo == ixstart)
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.idxlo
        mov   tmp1,*tmp0
        ; W3: idxpg' += d (current page rides the run)
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.idxpg
        mov   *tmp0,tmp3
        a     tmp2,tmp3
        mov   tmp3,*tmp0
        ; W4: idxhi' += d
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.idxhi
        mov   *tmp0,tmp3
        a     tmp2,tmp3
        mov   tmp3,*tmp0
        bl    @_gc.toff
        ai    stack,2                     ; pop [new_ix] (end of slot)
        inc   tmp4
        b     @_gc.passB.loop
_gc.passB.bad:
        bl    @_gc.toff
        b     @_gc.fail
_gc.passB.next:
        bl    @_gc.toff
        inc   tmp4
        b     @_gc.passB.loop
_gc.passB.done:
        ; Success marker LAST: every pool call inside the pass returns
        ; its result through @outparm1 and would stomp an earlier store
        ; (measured: the result read back 0 with a full pass completed).
        li    tmp0,1
        mov   tmp0,@outparm1
        b     @_gc.sweep                  ; SUCCESS SKIPS THE FAIL-CLEAR BELOW -
                                          ; falling through it zeroed the result
                                          ; on every completed pass (measured:
                                          ; result read 0 with all runs moved and
                                          ; the ledger clean; an earlier draft's
                                          ; "stack-corrupted flag word" theory was
                                          ; this fall-through all along)
        ;======================================================
        ; TERMINAL SWEEP: re-derive bitmap / free.cnt / block.end
        ; from the committed records. Runs on BOTH exits.
        ;======================================================
_gc.fail:
        clr   @outparm1                   ; honest failure marker
_gc.sweep:                                 ; table UNMAPPED at entry
        bl    @_gc.ton
        ;---- clear the bitmap (every page free) ----
        li    tmp0,sams.pool.count
        li    tmp1,sams.pool.bitmap
        clr   tmp2
_gc.sw.clear:
        movb  tmp2,*tmp1+
        dec   tmp0
        jne   _gc.sw.clear
        ;---- walk the slots, marking from the run records ----
        ; (&slot rides the stack: the mark helpers eat tmp0-4)
        li    tmp0,edb.table.win + edb.table.slot0
        dect  stack
        mov   tmp0,*stack                 ; [&slot]
_gc.sw.slot:
        mov   *stack,tmp0                 ; &slot (peek)
        ; bound = slot0base + limit*256, re-derived per step (the
        ; limit is a RAM word - CI compares literals only)
        mov   @edb.table.limit,tmp1
        sla   tmp1,8
        li    tmp2,edb.table.win + edb.table.slot0
        a     tmp1,tmp2                   ; bound (sum -> op2)
        c     tmp0,tmp2                   ; &slot - bound (the pointer walks
        jlt   _gc.sw.inbody               ; against the cap - operand order matters)
        b     @_gc.sw.block               ; walk done
_gc.sw.inbody:
        ; Is the slot in use? (state word: >ffff in use, 0 free)
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.state
        mov   *tmp1,tmp1
        ci    tmp1,0
        jne   _gc.sw.s1
        b     @_gc.sw.next                ; free slot -> skip
_gc.sw.s1:
        ;---- text reservation (txend, txstart+txlen-1] - SOFT ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.txlen
        mov   *tmp0,tmp2                  ; tmp2 = txlen
        ai    tmp1,edb.fcb.txstart
        mov   *tmp1,tmp1                  ; tmp1 = txstart
        a     tmp1,tmp2                   ; tmp2 = txstart+txlen (excl)
        dec   tmp2                        ; tmp2 = allocation top (incl)
        mov   *stack,tmp1
        ai    tmp1,edb.fcb.txend
        mov   *tmp1,tmp0                  ; tmp0 = txend
        inc   tmp0                        ; tmp0 = resv start = txend+1
        mov   tmp2,tmp1                   ; tmp1 = resv end = alloc top
        bl    @_gc.markresv               ; inverted ranges skip themselves
        ;---- text used extent [txstart, txend] - HARD ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.txstart
        mov   *tmp0,tmp0
        ai    tmp1,edb.fcb.txend
        mov   *tmp1,tmp1
        bl    @_gc.mark
        ;---- index run [ixstart, ixstart+ixlen-1] - HARD ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.ixstart
        mov   *tmp0,tmp0
        ai    tmp1,edb.fcb.ixlen
        mov   *tmp1,tmp1
        dec   tmp1
        a     tmp0,tmp1                   ; tmp1 = ixstart+ixlen-1
        bl    @_gc.mark
        ;---- index used extent [ixstart, idxhi] - HARD ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.ixstart
        mov   *tmp0,tmp0
        ai    tmp1,edb.fcb.idxhi
        mov   *tmp1,tmp1
        bl    @_gc.mark
_gc.sw.next:
        mov   *stack,tmp1
        ai    tmp1,edb.table.slotsize
        mov   tmp1,*stack                 ; &slot += slotsize
        b     @_gc.sw.slot
        ;---- edb.block.end: the highest page the active file's
        ; resident bump may grow into (exclusive), rebuilt here as
        ; GC's duty: the first pool page marked above the ACTIVE
        ; slot's saved top OR reserved-corridor top (whichever is
        ; higher), or the pool end when nothing is marked above.
        ; cur = >ffff (no active slot) -> the pool end.
_gc.sw.block:
        ai    stack,2                     ; pop [&slot]
        mov   @edb.tbl.cur,tmp1           ; Active slot (mapped - legal read)
        ci    tmp1,>ffff
        jne   _gc.sw.s2
        b     @_gc.sw.blocknone           ; no active slot -> the pool end
_gc.sw.s2:
        mov   tmp1,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov   *tmp0,tmp4                  ; tmp4 = ACTIVE slot's txend
        mov   tmp1,tmp2
        sla   tmp2,8
        ai    tmp2,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov   *tmp2,tmp2                  ; tmp2 = txstart
        mov   tmp1,tmp3
        sla   tmp3,8
        ai    tmp3,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov   *tmp3,tmp3                  ; tmp3 = txlen
        a     tmp2,tmp3                   ; tmp3 = txstart+txlen (excl)
        inc   tmp4                        ; txend+1
        c     tmp4,tmp3                   ; candidates (flags tmp4-tmp3)
        jhe   _gc.sw.blockorg              ; txend+1 already higher
        mov   tmp3,tmp4                   ; candidate = allocation top
_gc.sw.blockorg:
        ; &bitmap[index] = candidate + (bitmap - base): the folded
        ; constant rides tmp1 and A's sum (op2) lands the POINTER
        ; back in tmp1 where the scan expects it (the rebuild's
        ; operand-order lesson, verbatim).
        li    tmp1,sams.pool.bitmap - sams.pool.base
        a     tmp4,tmp1                   ; tmp1 = &bitmap[index]
        li    tmp0,sams.pool.bitmap + sams.pool.count
        s     tmp1,tmp0                   ; tmp0 = count - index = pages left
        ci    tmp0,0                      ; S's sign flags are unreliable - refresh
        jeq   _gc.sw.blocklast             ; candidate at the pool edge
_gc.sw.blockscan:
        movb  *tmp1,tmp2                  ; byte (high half)
        ci    tmp2,0
        jne   _gc.sw.blockfound
        inc   tmp1
        dec   tmp0
        jne   _gc.sw.blockscan
_gc.sw.blocklast:
        li    tmp1,sams.pool.last         ; nothing marked above
        b     @_gc.sw.blockend
_gc.sw.blockfound:
        li    tmp2,sams.pool.bitmap
        s     tmp2,tmp1                   ; index
        li    tmp2,sams.pool.base
        a     tmp2,tmp1                   ; page = base + index
_gc.sw.blockend:
        mov   tmp1,@edb.block.end
        b     @_gc.sw.count
_gc.sw.blocknone:
        li    tmp1,sams.pool.last
        mov   tmp1,@edb.block.end
        ;---- free.cnt = count - marked (independent recount) ----
_gc.sw.count:
        li    tmp0,sams.pool.count
        li    tmp1,sams.pool.bitmap
        clr   tmp2                        ; Marked count
        clr   tmp3                        ; Byte scratch (low byte 0)
_gc.sw.scan:
        movb  *tmp1,tmp3                  ; tmp3 high byte = bitmap byte
        ci    tmp3,0
        jeq   _gc.sw.scan.free
        inc   tmp2                        ; marked -> count it
_gc.sw.scan.free:
        inc   tmp1
        dec   tmp0
        jne   _gc.sw.scan
        li    tmp1,sams.pool.count
        s     tmp2,tmp1
        mov   tmp1,@sams.pool.free.cnt
        bl    @_gc.toff
        ;---- final window fixup: the shifted shadows are canonical ----
        mov   @tv.sams.b000,tmp0
        li    tmp1,>b000
        bl    @xsams.page.set
        mov   @tv.sams.c000,tmp0
        li    tmp1,>c000
        bl    @xsams.page.set
        ;---- exit: restore the frame (@outparm1 holds the result) ----
        .popregs 4

***************************************************************
* _gc.ton / _gc.toff  (private)
* Map / unmap the FCB table page through >b000
***************************************************************
*  bl  @_gc.ton / bl @_gc.toff   (private - this module only)
*--------------------------------------------------------------
* INPUT / OUTPUT
* ton:   the table page (>1f) is mapped at edb.table.win
* toff:  >b000 is re-mapped from the tv.sams.b000 shadow
*--------------------------------------------------------------
* Register usage
* Clobber tmp0-tmp1 ONLY (narrower than the bank-8 drivers'
* tmp0-tmp3 - deliberate: tmp2-tmp4, above all the slot carrier
* tmp4, survive a table round). r11 rides the stack around the
* page-set call (a bare BL would clobber the caller's return
* address - the _edb.table.enter discipline).
*--------------------------------------------------------------
* Remarks
* The lazy-init seeding of _edb.table.enter is deliberately
* absent: compaction is reachable only from a load/open failure,
* where the table has been live since boot. No magic check - an
* unreachable path stays unreachable and the bytes stay in bank
* 9's budget.
********|*****|*********************|**************************
_gc.ton:
        dect  stack
        mov   r11,*stack                  ; Save return address
        li    tmp0,edb.table.page
        li    tmp1,edb.table.win
        bl    @xsams.page.set             ; Map table page -> >b000
        mov   *stack+,r11                 ; Restore return address
        b     *r11
_gc.toff:
        dect  stack
        mov   r11,*stack
        mov   @tv.sams.b000,tmp0
        li    tmp1,edb.table.win
        bl    @xsams.page.set             ; Restore index window from the shadow
        mov   *stack+,r11
        b     *r11

***************************************************************
* _gc.txN / _gc.ixN  (private)
* Run-extent sizes from the FCB records
***************************************************************
*  bl  @_gc.txN            (private - this module only)
*  bl  @_gc.ixN            (private - this module only)
*--------------------------------------------------------------
* INPUT
* The table is MAPPED; tmp4 = slot index.
*--------------------------------------------------------------
* OUTPUT
* tmp2 = the extent size in pages, or 0 when the record looks
* corrupt (extent < 1 or >= sams.pool.count) - the callers turn
* a 0 into the honest-failure exit.
*--------------------------------------------------------------
* Register usage
* Clobber tmp0-tmp3 (tmp4 = the slot survives). Leaf routines:
* they return through r11 untouched.
*--------------------------------------------------------------
* Remarks
* txN: N = max(txend, txstart+txlen-1) - txstart + 1 - the UNION
* extent edb.file.close frees (the loader grows the run through
* sams.pool.extend without committing txlen, so neither field
* alone is safe). ixN: N = max(ixlen, idxhi-ixstart+1) - the
* allocated extent, covering the idxhi lag/over-commit cases the
* Phase-0 layout model documents.
********|*****|*********************|**************************
_gc.txN:
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov   *tmp0,tmp1                  ; txlen
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov   *tmp0,tmp3                  ; txend
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov   *tmp0,tmp2                  ; txstart
        mov   tmp2,tmp0
        a     tmp1,tmp0
        dec   tmp0                        ; carve top = txstart+txlen-1
        c     tmp3,tmp0                   ; txend vs carve top
        jlt   _gc.txN.maxed                ; txend below -> the carve top rules
        mov   tmp3,tmp0                   ; union top = txend
_gc.txN.maxed:
        s     tmp2,tmp0                   ; N = top - txstart
        inc   tmp0                        ; +1 (the base page counts)
        ci    tmp0,1
        jle   _gc.txN.zero                 ; < 1: corrupt record
        mov   tmp0,tmp1
        ci    tmp1,sams.pool.count
        jlt   _gc.txN.ok                   ; < the whole pool: sound
        b     @_gc.txN.zero                 ; >= the whole pool: corrupt
_gc.txN.ok:
        mov   tmp1,tmp2                   ; result
        b     *r11
_gc.txN.zero:
        clr   tmp2
        b     *r11
_gc.ixN:
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        mov   *tmp0,tmp1                  ; ixlen
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.idxhi
        mov   *tmp0,tmp3                  ; idxhi
        mov   tmp4,tmp0
        sla   tmp0,8
        ai    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov   *tmp0,tmp2                  ; ixstart
        mov   tmp3,tmp0
        s     tmp2,tmp0                   ; idxhi - ixstart
        inc   tmp0                        ; candidate extent
        c     tmp0,tmp1                   ; candidate - ixlen
        jle   _gc.ixN.use_ixlen           ; signed <= (a garbage-negative
        b     @_gc.ixN.maxed               ; candidate also lands here)
_gc.ixN.use_ixlen:
        mov   tmp1,tmp0                   ; N = ixlen
_gc.ixN.maxed:
        ci    tmp0,1
        jle   _gc.ixN.zero
        mov   tmp0,tmp1
        ci    tmp1,sams.pool.count
        jlt   _gc.ixN.ok
        b     @_gc.ixN.zero
_gc.ixN.ok:
        mov   tmp0,tmp2
        b     *r11
_gc.ixN.zero:
        clr   tmp2
        b     *r11

***************************************************************
* _gc.copy  (private)
* Copy whole SAMS pages from one run to another (window
* ping-pong) - the _edb.file.ixmove body, cloned for bank-9
* reachability
***************************************************************
*  bl  @_gc.copy           (private - this module only)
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
* tmp0-tmp3 only; tmp4 and up survive (the GC slot carrier).
* One stack slot carries the paired running page numbers packed
* as (old<<8)|new - both <= >f2, so the per-iteration >0101
* increment can never carry from the low byte into the high.
*--------------------------------------------------------------
* Remarks
* Per page: map the source into >b000 (idx.top) and the
* destination into >c000 - borrowing the TEXT window - and copy
* 4 KB word-wise (the 2048-word loop precedent). xsams.page.set
* takes its inputs in tmp0/tmp1 and preserves tmp2+. The borrow
* is invisible outside this routine: mapping calls never update
* the shadow table, and >c000 is reloaded from tv.sams.c000
* before returning. >b000 is left on the last source page; the
* callers re-point the windows (the GC terminal fixup / the next
* _gc.ton). HAZARD (i): this body is FLAT - it must never be
* merged with another copier relying on cross-call registers
* (the xpym2m r11 lesson). r11 rides the stack because the
* page-set BLs below overwrite it (the ixmove discipline).
********|*****|*********************|**************************
_gc.copy:
        dect  stack
        mov   r11,*stack                  ; [r11] - the page-set BLs
                                            ; overwrite it
        sla   tmp0,8
        a     tmp1,tmp0                   ; tmp0 = (old<<8)|new (sum -> op2)
        dect  stack
        mov   tmp0,*stack                 ; [packed]
_gc.copy.loop:
        ;---- Map the source page -> >b000 ----
        mov   *stack,tmp0
        srl   tmp0,8                      ; tmp0 = old page number
        li    tmp1,idx.top                ; >b000
        bl    @xsams.page.set
        ;---- Map the destination page -> >c000 (borrowed) ----
        mov   *stack,tmp0
        sla   tmp0,8                      ; Low byte -> high
        swpb  tmp0                        ; tmp0 = new page number
        li    tmp1,>c000
        bl    @xsams.page.set
        ;---- Copy 4 KB: >b000 -> >c000, 2048 words ----
        li    tmp0,idx.top
        li    tmp1,>c000
        li    tmp3,>800                   ; 2048 words
_gc.copy.cp:
        mov   *tmp0,*tmp1
        ai    tmp0,2
        ai    tmp1,2
        dec   tmp3
        jne   _gc.copy.cp
        ;---- Advance both page numbers; next page ----
        mov   *stack,tmp3
        ai    tmp3,>0101                  ; +1 to each byte (no cross-carry)
        mov   tmp3,*stack
        dec   tmp2
        jne   _gc.copy.loop
        ;---- Restore the borrowed text window from the shadow ----
        ai    stack,2                     ; Pop [packed]
        mov   @tv.sams.c000,tmp0
        li    tmp1,>c000
        bl    @xsams.page.set
        mov   *stack+,r11                 ; Real return address
        b     *r11

***************************************************************
* _gc.mark / _gc.markresv  (private)
* Mark a range of pool pages - the edb.file.bitmap helpers,
* cloned for bank-9 reachability (sweep phase only)
***************************************************************
*  bl  @_gc.mark          (private - this module only)
*  bl  @_gc.markresv      (private - this module only)
*--------------------------------------------------------------
* INPUT
* tmp0 = First page, tmp1 = Last page (both inclusive)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp4 (leaf - no stack, no pushregs). The sweep
* keeps the slot pointer on the stack across these calls (the
* rebuild pattern).
*--------------------------------------------------------------
* Remarks
* _gc.mark stores >0100 (allocated), _gc.markresv >0200
* (reserved-but-uncommitted - the growth corridor). An empty or
* inverted range is skipped, so callers may pass the used extent
* unconditionally; marking is idempotent. The §36 range clamp
* lives here too: a stale FCB field can hand us a page outside
* the pool; clamp into the pool instead of skipping, so live
* pages stay reserved. Cloned verbatim - keep in sync with
* edb.file.bitmap.asm if the originals change.
********|*****|*********************|**************************
_gc.mark:
        c     tmp1,tmp0                   ; end - start
        jlt   _gc.mark.exit               ; end < start -> empty range
        li    tmp3,sams.pool.base
        c     tmp3,tmp0                   ; base - start
        jgt   _gc.mark.ca                 ; start below pool -> clamp up
        b     @_gc.mark.cb
_gc.mark.ca:
        mov   tmp3,tmp0
_gc.mark.cb:
        li    tmp3,sams.pool.last - 1
        c     tmp3,tmp1                   ; last-1 - end
        jlt   _gc.mark.cc                 ; end above pool -> clamp down
        b     @_gc.mark.cd
_gc.mark.cc:
        mov   tmp3,tmp1
_gc.mark.cd:
        c     tmp1,tmp0                   ; clamp can invert an
        jlt   _gc.mark.exit               ; end-below-pool range
        mov   tmp1,tmp2
        s     tmp0,tmp2                   ; tmp2 = end - start
        inc   tmp2                        ; tmp2 = page count (>= 1)
        li    tmp3,sams.pool.base
        s     tmp3,tmp0                   ; tmp0 = start - base (index)
        li    tmp3,sams.pool.bitmap
        a     tmp3,tmp0                   ; tmp0 = &bitmap[index]
        li    tmp4,>0100                  ; Allocated mark
_gc.mark.loop:
        movb  tmp4,*tmp0+
        dec   tmp2
        jne   _gc.mark.loop
_gc.mark.exit:
        b     *r11
_gc.markresv:
        c     tmp1,tmp0
        jlt   _gc.markresv.exit
        li    tmp3,sams.pool.base
        c     tmp3,tmp0
        jgt   _gc.markresv.ca
        b     @_gc.markresv.cb
_gc.markresv.ca:
        mov   tmp3,tmp0
_gc.markresv.cb:
        li    tmp3,sams.pool.last - 1
        c     tmp3,tmp1
        jlt   _gc.markresv.cc
        b     @_gc.markresv.cd
_gc.markresv.cc:
        mov   tmp3,tmp1
_gc.markresv.cd:
        c     tmp1,tmp0
        jlt   _gc.markresv.exit
        mov   tmp1,tmp2
        s     tmp0,tmp2
        inc   tmp2
        li    tmp3,sams.pool.base
        s     tmp3,tmp0
        li    tmp3,sams.pool.bitmap
        a     tmp3,tmp0
        li    tmp4,>0200                  ; Reserved mark
_gc.markresv.loop:
        movb  tmp4,*tmp0+
        dec   tmp2
        jne   _gc.markresv.loop
_gc.markresv.exit:
        b     *r11