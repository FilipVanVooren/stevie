***************************************************************
* FILE......: edb.file.switch.asm
* Purpose...: Buffer switching - activate + state-refresh companions
***************************************************************
* Buffer switching and its state-refresh companions. activate swaps
* one open file for another (snapshot out, restore in, remap the
* windows, rebuild the bitmap, redraw); winrestore re-points >b000/
* >c000 from the tv.sams shadows; loaddone is the load epilogue
* (winrestore + snapshot + rebuild); reseed resets a slot's record
* to a clean New file, keeping the growth corridor only while it is
* provably intact (WIP §32 bounded check); syncactive and tablefresh
* refresh the resident mirrors and table-freshness words the dialogs
* read. Activation is flow-level work - never per keystroke - and
* must not run while a SAMS dialog is mapped (§3.2).
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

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

