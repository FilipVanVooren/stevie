***************************************************************
* FILE......: edb.file.loaddone.asm
* Purpose...: Load epilogue - winrestore + snapshot + rebuild
***************************************************************
* Load epilogue pair: edb.file.winrestore re-points >b000/>c000 from the
* tv.sams shadows (the loader's EOF/abort exit), and edb.file.loaddone
* adds the snapshot into the active slot plus the full bitmap rebuild
* once the load has landed (§23: relocated index marks mid-load are only
* approximate until this runs).
*
* Extracted verbatim from edb.file.asm / edb.file.switch.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §35): pure move,
* no logic changes; routine banners kept as-is.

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

