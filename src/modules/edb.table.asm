***************************************************************
* FILE......: edb.table.asm
* Purpose...: File control block (FCB) table - per-file editor
*              state snapshot on SAMS page >1f          (bank 8)
***************************************************************
* The multi-file buffer keeps up to edb.table.limit files open at once
* (boot default 10, maximum edb.table.max). Each open file gets one 256-byte FCB slot
* in the table: a 222-byte byte image of edb.struct (including
* the inline filename buffer at edb.filename), the per-file index
* state (idx.sams.*), the view state (fb.topline/column/vwco) and
* SAMS page-run bookkeeping. Slot i is buffer #(i+1) (decision
* Q10); numbers are runtime-only - SAMS is volatile, so the table
* is rebuilt as files are opened.
*
* The table lives on SAMS page >1f (edb.table.page), outside the
* page pool (which starts at >20). It is reached through a
* temporary remap of the >b000 index window (edb.table.win): map
* the table in, operate on window-relative offsets, then restore
* >b000 from the tv.sams.b000 shadow. This mirrors the reorg
* window discipline (_sams.idx.mapwindow.on/off).
*
* Table operations are flow-level (open / close / switch), never
* per-keystroke. They must NOT run while a SAMS dialog is mapped
* (dialogs.on points >b000 at the dialog page without updating the
* shadow, so a table remap + shadow restore would clobber the
* dialog). M1 callers (boot load, menu close/quit, open-after-
* dialog-close) all satisfy this; the M2 buffer-list dialog must
* close before it triggers a switch.
*
* The header is lazily initialized (magic-marked): the first
* access creates the table (all slots free, count 0, cur >ffff),
* so there is no boot-ordering coupling and no bank-1 init change.
*
* Calling convention: parameters in @parm1.., results in @outparm1
* (the farjump contract - RAM survives bank switches). Only
* tmp0-tmp3 are used (.pushregs 3), the convention every caller of
* a bank-6/8 driver keeps. Internal enter/exit helpers save r11 on
* the stack around their xsams.page.set calls, since a bare BL
* would otherwise clobber the caller's return address.
*
* Vector slots (bank 8): 2-5
*   2 edb.table.alloc  allocate a free slot
*   3 edb.table.free   release a slot
*   4 edb.table.save   snapshot resident state into a slot
*   5 edb.table.load   restore a slot into resident state
***************************************************************
***************************************************************
* _edb.table.enter
* Map the table page into >b000 and lazily initialize it
***************************************************************
*  bl  @_edb.table.enter        (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* Table page >1f is mapped at edb.table.win (>b000). On first
* access the header is created: count = 0, cur = >ffff, every
* slot state = 0 (free), magic = edb.table.magic.val.
*--------------------------------------------------------------
* Remarks
* Clobbers tmp0-tmp3 (callers run under .pushregs 3). Saves r11
* on the stack around the page-set call and returns to the
* caller's BL.
********|*****|*********************|**************************
_edb.table.enter:
        dect  stack
        mov   r11,*stack                    ; Save return address
        ;------------------------------------------------------
        ; Map table page (>1f) -> >b000
        ;------------------------------------------------------
        li    tmp0,edb.table.page
        li    tmp1,edb.table.win
        bl    @xsams.page.set
        ;------------------------------------------------------
        ; Lazy init when the magic is absent
        ;------------------------------------------------------
        mov   @edb.tbl.magic,tmp3
        ci    tmp3,edb.table.magic.val
        jeq   _edb.table.enter.exit         ; Already initialized
        ;------------------------------------------------------
        ; Zero slot 0's edb image first: the seed below marks
        ; slot 0 in use, and _edb.file.find compares every
        ; in-use slot's inline filename against the open target
        ; - an uninitialised image could "match" on garbage.
        ; A zeroed length byte (0) never matches a real
        ; filename. film clobbers tmp0-tmp3; the seeding below
        ; re-loads them. (M1 step 4B, edb.file.prepare.)
        ;------------------------------------------------------
        bl    @film
              data edb.table.win + edb.table.slot0,>00,edb.fcb.edbsize
        ;------------------------------------------------------
        ; Zero every slot's state field (slot+edb.fcb.state)
        ;------------------------------------------------------
        li    tmp1,edb.table.max            ; all physical slots (not the cap)
        li    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.state
_edb.table.enter.zero:
        clr   *tmp0                         ; state = 0 (free)
        ai    tmp0,edb.table.slotsize
        dec   tmp1
        jne   _edb.table.enter.zero
        ;------------------------------------------------------
        ; Seed slot 0 as the boot buffer (M1 step 4B). It owns
        ; the text base page >40 and the index base page >20
        ; that sams.pool.init marks at power-on, so these run
        ; records mirror that seed and _edb.file.rebuild
        ; reproduces it exactly. The text run starts at the base
        ; page plus the WIP §32 corridor (edb.text.resv) and grows
        ; through extend; the index run stays a single page.
        ; The used extents (txend, idxhi) are seeded too:
        ; rebuild reads them, and an uninitialised 0 would mark
        ; a bogus range.
        ;------------------------------------------------------
        li    tmp0,edb.table.win + edb.table.slot0   ; tmp0 = &slot 0
        li    tmp3,>ffff                         ; state = in use
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.state
        mov   tmp3,*tmp1
        li    tmp3,sams.tx.base                  ; >40
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.txstart
        mov   tmp3,*tmp1                         ; txstart = >40
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.txend
        mov   tmp3,*tmp1                         ; txend = >40 (base page)
        li    tmp3,1 + edb.text.resv             ; txlen = 1 + corridor
                                                ; (WIP §32: the boot run
                                                ;  reserves its growth
                                                ;  headroom up front - the
                                                ;  Q4 reuse path keeps these
                                                ;  records as-is, so the
                                                ;  corridor must live here)
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.txlen
        mov   tmp3,*tmp1
        li    tmp3,sams.pool.base                ; >20
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.ixstart
        mov   tmp3,*tmp1                         ; ixstart = >20
        li    tmp3,1                             ; per-file index run (4B)
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.ixlen
        mov   tmp3,*tmp1                         ; ixlen = 1
        li    tmp3,sams.pool.base                ; >20
        mov   tmp0,tmp1
        ai    tmp1,edb.fcb.idxhi
        mov   tmp3,*tmp1                         ; idxhi = >20 (1 page)
        ; count = 1, cur = 0 (slot 0 is the active boot buffer)
        li    tmp3,1
        mov   tmp3,@edb.tbl.count
        clr   tmp3
        mov   tmp3,@edb.tbl.cur
        ; Stamp the magic so this runs once
        li    tmp3,edb.table.magic.val
        mov   tmp3,@edb.tbl.magic
_edb.table.enter.exit:
        mov   *stack+,r11                   ; Restore return address
        b     *r11                          ; Return to caller
***************************************************************
* _edb.table.exit
* Restore >b000 from the tv.sams.b000 shadow
***************************************************************
*  bl  @_edb.table.exit         (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* >b000 is re-mapped to whatever the shadow says it should hold
* (the index page), undoing the enter remap.
********|*****|*********************|**************************
_edb.table.exit:
        dect  stack
        mov   r11,*stack                    ; Save return address
        mov   @tv.sams.b000,tmp0
        li    tmp1,edb.table.win
        bl    @xsams.page.set               ; Restore index window
        mov   *stack+,r11                   ; Restore return address
        b     *r11                          ; Return to caller
***************************************************************
* edb.table.alloc
* Allocate a free FCB slot (dense numbering, decision Q10)
***************************************************************
*  bl  @edb.table.alloc         (called via rom.farjump: bank 8, slot 2)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Slot index (0-9) of the first free slot, or >ffff
*            when the table is full. The slot is marked in use
*            (state = >ffff) and the header count is bumped; its
*            contents stay undefined until edb.table.save.
********|*****|*********************|**************************
edb.table.alloc:
        .pushregs 3
        bl    @_edb.table.enter
        ;------------------------------------------------------
        ; Walk slots 0..9, first with state == 0 wins. tmp0 =
        ; running slot address, tmp1 = countdown (10..1); the
        ; index of the hit is edb.table.limit - tmp1.
        ;------------------------------------------------------
        mov   @edb.table.limit,tmp1         ; countdown = open-file cap (limit)
        li    tmp0,edb.table.win + edb.table.slot0
_edb.table.alloc.loop:
        mov   tmp0,tmp2
        ai    tmp2,edb.fcb.state            ; &slot.state
        mov   *tmp2,tmp3
        ci    tmp3,0
        jeq   _edb.table.alloc.found        ; Free slot
        ai    tmp0,edb.table.slotsize
        dec   tmp1
        jne   _edb.table.alloc.loop
        li    tmp3,>ffff                    ; Table full
        b     @_edb.table.alloc.out
_edb.table.alloc.found:
        li    tmp3,>ffff
        mov   tmp3,*tmp2                    ; state = in use
        mov   @edb.tbl.count,tmp3
        inc   tmp3
        mov   tmp3,@edb.tbl.count           ; count++
        mov   @edb.table.limit,tmp3
        s     tmp1,tmp3                     ; index = limit - countdown
_edb.table.alloc.out:
        mov   tmp3,@outparm1
        bl    @_edb.table.exit
        .popregs 3
***************************************************************
* edb.table.free
* Release an FCB slot
***************************************************************
*  bl  @edb.table.free          (called via rom.farjump: bank 8, slot 3)
*--------------------------------------------------------------
* INPUT
* @parm1    = Slot index (0-9)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Remarks
* Clears the slot state and decrements the header count. When the
* freed slot was the active one, cur is reset to >ffff; the close
* path is then responsible for activating another slot (which sets
* cur and edb.slot.num via edb.table.load).
********|*****|*********************|**************************
edb.table.free:
        .pushregs 3
        bl    @_edb.table.enter
        mov   @parm1,tmp1                   ; i
        li    tmp0,edb.table.win + edb.table.slot0
        mov   tmp1,tmp2
        jeq   _edb.table.free.skip          ; i == 0 -> slot 0
_edb.table.free.loop:
        ai    tmp0,edb.table.slotsize
        dec   tmp2
        jne   _edb.table.free.loop
_edb.table.free.skip:
        ; tmp0 = slot address; clear state
        ai    tmp0,edb.fcb.state
        clr   *tmp0                         ; state = 0 (free)
        ; count--
        mov   @edb.tbl.count,tmp3
        dec   tmp3
        mov   tmp3,@edb.tbl.count
        ; If cur == i, deactivate
        mov   @edb.tbl.cur,tmp2
        mov   @parm1,tmp3
        c     tmp2,tmp3
        jne   _edb.table.free.exit
        li    tmp2,>ffff
        mov   tmp2,@edb.tbl.cur             ; cur = >ffff (none active)
_edb.table.free.exit:
        bl    @_edb.table.exit
        .popregs 3
***************************************************************
* edb.table.save
* Snapshot resident editor state into an FCB slot
***************************************************************
*  bl  @edb.table.save          (called via rom.farjump: bank 8, slot 4)
*--------------------------------------------------------------
* INPUT
* @parm1    = Slot index (0-9)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Remarks
* Copies the 222-byte edb.struct image (which carries next_free,
* sams.page/lopage/hipage, dirty, locked, special.file and the
* inline filename), plus the idx.sams.* and fb view state that
* live outside the edb struct, plus the text-block end (txend) for
* the resident bound check. The page-run fields (txstart/txlen/
* ixstart/ixlen) are written once at open and are NOT touched
* here. nfpge/nfoff are redundant with the snapshot and left to
* the run bookkeeping.
********|*****|*********************|**************************
edb.table.save:
        .pushregs 3
        bl    @_edb.table.enter
        mov   @parm1,tmp1                   ; i
        li    tmp0,edb.table.win + edb.table.slot0
        mov   tmp1,tmp2
        jeq   _edb.table.save.skip          ; i == 0 -> slot 0
_edb.table.save.loop:
        ai    tmp0,edb.table.slotsize
        dec   tmp2
        jne   _edb.table.save.loop
_edb.table.save.skip:
        mov   tmp0,tmp3                     ; tmp3 = slot base (keep)
        ;------------------------------------------------------
        ; edb.struct image: RAM >a500 -> window slot+0
        ;------------------------------------------------------
        li    tmp1,edb.struct
        li    tmp2,edb.fcb.edbsize
_edb.table.save.copy:
        movb  *tmp1+, *tmp0
        inc   tmp0
        dec   tmp2
        jne   _edb.table.save.copy
        ;------------------------------------------------------
        ; idx.sams.* (outside the edb struct) -> slot+226/228/230
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.idxlo
        mov   @idx.sams.lopage,tmp2
        mov   tmp2,*tmp1
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.idxhi
        mov   @idx.sams.hipage,tmp2
        mov   tmp2,*tmp1
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.idxpg
        mov   @idx.sams.page,tmp2
        mov   tmp2,*tmp1
        ;------------------------------------------------------
        ; fb view state -> slot+232/234/236
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.topline
        mov   @fb.topline,tmp2
        mov   tmp2,*tmp1
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.column
        mov   @fb.column,tmp2
        mov   tmp2,*tmp1
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.vwco
        mov   @fb.vwco,tmp2
        mov   tmp2,*tmp1
        ;------------------------------------------------------
        ; Cursor row -> slot+250 (WIP §24): the column rides the
        ; +234 field above; @wyx itself is rebuilt from fb.row +
        ; fb.column on activate, so the pair is all a slot needs.
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.fbrow
        mov   @fb.row,tmp2
        mov   tmp2,*tmp1
        ;------------------------------------------------------
        ; Text-block end for the resident bound check -> slot+242
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.txend
        mov   @edb.sams.hipage,tmp2
        mov   tmp2,*tmp1
        bl    @_edb.table.exit
        .popregs 3
***************************************************************
* edb.table.load
* Restore resident editor state from an FCB slot
***************************************************************
*  bl  @edb.table.load          (called via rom.farjump: bank 8, slot 5)
*--------------------------------------------------------------
* INPUT
* @parm1    = Slot index (0-9)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Remarks
* Restores the edb.struct image, idx.sams.* and fb view state, and
* marks the slot active (cur = i, edb.slot.num = i+1). It does NOT
* map the text/index windows - the activate sequence (M1 step 4)
* maps the file's text page at edb.sams.page into >c000 and the
* index run into >b000 after this, then redraws the framebuffer.
* next_free.ptr and edb.sams.* come back from the snapshot as the
* file's own values; they are valid once the windows are mapped.
********|*****|*********************|**************************
edb.table.load:
        .pushregs 3
        bl    @_edb.table.enter
        mov   @parm1,tmp1                   ; i
        li    tmp0,edb.table.win + edb.table.slot0
        mov   tmp1,tmp2
        jeq   _edb.table.load.skip          ; i == 0 -> slot 0
_edb.table.load.loop:
        ai    tmp0,edb.table.slotsize
        dec   tmp2
        jne   _edb.table.load.loop
_edb.table.load.skip:
        mov   tmp0,tmp3                     ; tmp3 = slot base (keep)
        ;------------------------------------------------------
        ; edb.struct image: window slot+0 -> RAM >a500
        ;------------------------------------------------------
        mov   tmp3,tmp1                     ; src runner (slot base)
        li    tmp0,edb.struct               ; dst runner
        li    tmp2,edb.fcb.edbsize
_edb.table.load.copy:
        movb  *tmp1+, *tmp0
        inc   tmp0
        dec   tmp2
        jne   _edb.table.load.copy
        ;------------------------------------------------------
        ; idx.sams.* <- slot+226/228/230
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.idxlo
        mov   *tmp1,tmp2
        mov   tmp2,@idx.sams.lopage
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.idxhi
        mov   *tmp1,tmp2
        mov   tmp2,@idx.sams.hipage
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.idxpg
        mov   *tmp1,tmp2
        mov   tmp2,@idx.sams.page
        ;------------------------------------------------------
        ; fb view state <- slot+232/234/236
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.topline
        mov   *tmp1,tmp2
        mov   tmp2,@fb.topline
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.column
        mov   *tmp1,tmp2
        mov   tmp2,@fb.column
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.vwco
        mov   *tmp1,tmp2
        mov   tmp2,@fb.vwco
        ;------------------------------------------------------
        ; Cursor row <- slot+250 (WIP §24); activate rebuilds
        ; @wyx from fb.row + fb.column after this.
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,edb.fcb.fbrow
        mov   *tmp1,tmp2
        mov   tmp2,@fb.row
        ;------------------------------------------------------
        ; Mark active: cur = i, resident slot number = i+1
        ;------------------------------------------------------
        mov   @parm1,tmp2
        mov   tmp2,@edb.tbl.cur
        inc   tmp2
        mov   tmp2,@edb.slot.num
        bl    @_edb.table.exit
        .popregs 3