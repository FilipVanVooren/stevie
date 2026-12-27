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
        b       @_edb.file.prepare.fail.noslot ; Table full (the FILES
        ;     cap) - show "Too many files.", not the pool's "Index full.";
        ;     then report >fffe. Nothing was allocated, so no run/slot
        ;     release happens first.
