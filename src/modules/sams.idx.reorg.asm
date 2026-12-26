* FILE......: sams.idx.reorg.asm
* Purpose...: Multi-pass index slot reorganisation (large editor buffers)

***************************************************************
* The flat index (idx.asm) stores one word per line:
* [MSB: 8-bit SAMS page | LSB: offset x16]. Inserting or
* deleting a line shifts the slot tail by one. The classic
* routines (_idx.entry.insert.reorg / _idx.entry.delete.reorg)
* mapped the first five index pages into >b000->ffff and shifted
* the whole tail inside that window, which caps the buffer at
* 5 x 2048 = 10240 lines - the reorg asserts above that and
* crashes.
*
* This module lifts the cap. The tail is shifted in chunks of at
* most 8192 slots; each chunk lies inside one five-page SAMS
* window that is mapped just before the copy and restored just
* after. The index may then span its full 32-page range (65536
* lines); nothing else in the index format changes.
*
* Chunk fit (insert, shift up by one): with lo = max(parm1,
* cur_hi-8191) and base = lo & >F800, cur_hi - base <= 10238,
* so slots [lo..cur_hi+1] always lie inside the window anchored
* at base. Delete (shift down) is symmetric: hi = min(parm2-1,
* cur_lo+8191) keeps [cur_lo..hi+1] inside the window.
*
* Insert processes chunks top-down (dst = src+1 requires a
* descending copy), delete bottom-up (ascending copy). Both keep
* the property that a destination slot is written only after its
* source has been consumed.
*
* The resident idx.insert/idx.delete stubs (RAM, bank 0 image -
* no room left there) far-jump here via bank 6 slots 23/24.
* Parameters travel in @parm1/@parm2; the drivers re-read them
* from RAM, so only tmp0-tmp3 are used (the convention every
* caller of idx.entry.* keeps).
***************************************************************

***************************************************************
* sams.idx.shift.up
* Insert: shift index slots [parm1..parm2] up by one, then
* clear the insert-point slot (parm1).
***************************************************************
* bl  @sams.idx.shift.up       (called via rom.farjump: bank 6, slot 23)
*--------------------------------------------------------------
* INPUT
* @parm1    = Line number to insert at
* @parm2    = Last line number in editor buffer
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Append (parm2 < parm1): nothing to shift; only the new last
* slot (parm2+1) is cleared - the same slot the classic reorg
* tail cleared, but now correct at any index size.
*
* Appending past slot 65535 and inserting at line 65535 would
* touch editor page >40; the file-load cap (65534 lines) keeps
* both out of reach on current cards.
********|*****|*********************|**************************
sams.idx.shift.up:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack
        mov   tmp0,*stack
        dect  stack
        mov   tmp1,*stack
        dect  stack
        mov   tmp2,*stack
        dect  stack
        mov   tmp3,*stack
        ;------------------------------------------------------
        ; Append fast path: parm2 < parm1
        ;------------------------------------------------------
        mov   @parm1,tmp0
        mov   @parm2,tmp1
        c     tmp1,tmp0             ; parm2 vs parm1
        jlt   _sams.idx.up.append
        ;------------------------------------------------------
        ; Chunked backward shift, top-down.
        ; tmp3 = cur_hi (starts at parm2)
        ;------------------------------------------------------
        mov   tmp1,tmp3
_sams.idx.up.loop:
        mov   @parm1,tmp0
        c     tmp3,tmp0             ; cur_hi >= parm1 ?
        jlt   _sams.idx.up.done
        ;------------------------------------------------------
        ; lo = max(parm1, cur_hi - 8191)  ->  tmp1
        ;------------------------------------------------------
        mov   tmp3,tmp2
        ai    tmp2,-8191
        c     tmp0,tmp2             ; parm1 > candidate ?
        jgt   _sams.idx.up.lop1
        mov   tmp2,tmp1             ; lo = cur_hi - 8191
        b     @_sams.idx.up.havlo
_sams.idx.up.lop1:
        mov   tmp0,tmp1             ; lo = parm1
_sams.idx.up.havlo:
        ;------------------------------------------------------
        ; Map the five-page window for lo. The map helpers use
        ; tmp0-tmp2 only, so spill lo on the stack.
        ;------------------------------------------------------
        dect  stack
        mov   tmp1,*stack           ; [lo]
        mov   tmp1,tmp0
        andi  tmp0,>f800            ; page-aligned window base
        srl   tmp0,11               ; window offset from lopage
        bl    @_sams.idx.mapwindow.on
        ;------------------------------------------------------
        ; Copy slots [lo..cur_hi] up by one (descending):
        ; count = cur_hi - lo + 1. Slot S lives at
        ; idx.top + 2*S - window base, the window base being
        ; the page-aligned lo (lo & >F800): the window maps
        ; index page lopage+Wp to >b000, so slot addresses
        ; shift down by Wp*4096.
        ;------------------------------------------------------
        mov   *stack,tmp1           ; lo (peek)
        mov   tmp3,tmp0
        s     tmp1,tmp0
        inc   tmp0                  ; count
        mov   tmp1,tmp2             ; lo
        andi  tmp2,>f800            ; window base = lo & >F800 (= Wp*2048)
        mov   tmp3,tmp1             ; cur_hi
        s     tmp2,tmp1             ; cur_hi - base
        sla   tmp1,1                ; byte offset of slot cur_hi in window
        ai    tmp1,idx.top          ; src = &slot[cur_hi]
        mov   tmp1,tmp2
        ai    tmp2,2                ; dst = &slot[cur_hi+1]
_sams.idx.up.copy:
        mov   *tmp1,*tmp2           ; slot[i] -> slot[i+1]
        dect  tmp1
        dect  tmp2
        dec   tmp0
        jne   _sams.idx.up.copy
        ;------------------------------------------------------
        ; Next chunk: cur_hi = lo - 1
        ;------------------------------------------------------
        mov   *stack,tmp1           ; lo (peek)
        dec   tmp1
        mov   tmp1,tmp3
        ai    stack,2               ; pop [lo]
        bl    @_sams.idx.mapwindow.off
        b     @_sams.idx.up.loop
        ;------------------------------------------------------
        ; All chunks done: clear the insert-point slot. The
        ; windows are back to normal, so activate the slot's
        ; index page first (same mechanism as the simple path).
        ;------------------------------------------------------
_sams.idx.up.done:
        mov   @parm1,tmp0
        bl    @_idx.samspage.get
        mov   @outparm1,tmp0
        ai    tmp0,idx.top
        clr   *tmp0
        b     @_sams.idx.up.exit
        ;------------------------------------------------------
        ; Append: clear the new last slot (parm2+1)
        ;------------------------------------------------------
_sams.idx.up.append:
        mov   @parm2,tmp0
        inc   tmp0
        bl    @_idx.samspage.get
        mov   @outparm1,tmp0
        ai    tmp0,idx.top
        clr   *tmp0
_sams.idx.up.exit:
        mov   *stack+,tmp3
        mov   *stack+,tmp2
        mov   *stack+,tmp1
        mov   *stack+,tmp0
        mov   *stack+,r11
        b     *r11                  ; Return to caller



***************************************************************
* sams.idx.shift.down
* Delete: shift index slots [parm1+1..parm2] down by one, then
* clear the trailing slot (parm2).
***************************************************************
* bl  @sams.idx.shift.down     (called via rom.farjump: bank 6, slot 24)
*--------------------------------------------------------------
* INPUT
* @parm1    = Line number to delete
* @parm2    = Last line number in editor buffer (> parm1)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* The caller (idx.entry.delete) guarantees parm2 > parm1; the
* delete-last-line case stays O(1) in the resident stub and never
* reaches here.
********|*****|*********************|**************************
sams.idx.shift.down:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack
        mov   tmp0,*stack
        dect  stack
        mov   tmp1,*stack
        dect  stack
        mov   tmp2,*stack
        dect  stack
        mov   tmp3,*stack
        mov   @parm1,tmp3           ; cur_lo = parm1
_sams.idx.down.loop:
        mov   @parm2,tmp0
        c     tmp3,tmp0             ; cur_lo vs parm2
        jlt   _sams.idx.down.chunk  ; Lines left below? Shift them
        b     @_sams.idx.down.done
_sams.idx.down.chunk:
        ;------------------------------------------------------
        ; hi = min(parm2-1, cur_lo + 8191)  ->  tmp2
        ;------------------------------------------------------
        mov   tmp3,tmp1
        ai    tmp1,8191
        dec   tmp0                  ; parm2 - 1
        c     tmp0,tmp1             ; (parm2-1) vs candidate
        jle   _sams.idx.down.hicand
        mov   tmp1,tmp2             ; hi = cur_lo + 8191
        b     @_sams.idx.down.havhi
_sams.idx.down.hicand:
        mov   tmp0,tmp2             ; hi = parm2 - 1
_sams.idx.down.havhi:
        ;------------------------------------------------------
        ; Map the five-page window for cur_lo; spill hi.
        ;------------------------------------------------------
        dect  stack
        mov   tmp2,*stack           ; [hi]
        mov   tmp3,tmp0
        andi  tmp0,>f800
        srl   tmp0,11
        bl    @_sams.idx.mapwindow.on
        ;------------------------------------------------------
        ; Copy slots [cur_lo+1..hi+1] down by one (ascending):
        ; count = hi - cur_lo + 1. Slot S lives at
        ; idx.top + 2*S - window base (see sams.idx.shift.up):
        ; dst = &slot[cur_lo], src = dst + 2.
        ;------------------------------------------------------
        mov   *stack,tmp0           ; hi (peek)
        s     tmp3,tmp0             ; hi - cur_lo
        inc   tmp0                  ; count
        mov   tmp3,tmp1             ; cur_lo
        mov   tmp3,tmp2
        andi  tmp2,>f800            ; window base = cur_lo & >F800
        s     tmp2,tmp1             ; cur_lo - base
        sla   tmp1,1                ; byte offset of slot cur_lo in window
        ai    tmp1,idx.top          ; dst = &slot[cur_lo]
        mov   tmp1,tmp2
        ai    tmp2,2                ; src = &slot[cur_lo+1]
_sams.idx.down.copy:
        mov   *tmp2+,*tmp1+         ; slot[i+1] -> slot[i]
        dec   tmp0
        jne   _sams.idx.down.copy
        ;------------------------------------------------------
        ; Next chunk: cur_lo = hi + 1
        ;------------------------------------------------------
        mov   *stack,tmp1           ; hi (peek)
        inc   tmp1
        mov   tmp1,tmp3
        ai    stack,2               ; pop [hi]
        bl    @_sams.idx.mapwindow.off
        b     @_sams.idx.down.loop
        ;------------------------------------------------------
        ; All chunks done: clear the trailing slot (parm2),
        ; activating its index page first.
        ;------------------------------------------------------
_sams.idx.down.done:
        mov   @parm2,tmp0
        bl    @_idx.samspage.get
        mov   @outparm1,tmp0
        ai    tmp0,idx.top
        clr   *tmp0
_sams.idx.down.exit:
        mov   *stack+,tmp3
        mov   *stack+,tmp2
        mov   *stack+,tmp1
        mov   *stack+,tmp0
        mov   *stack+,r11
        b     *r11                  ; Return to caller



***************************************************************
* sams.idx.clear
* Clear the index pages of the editor buffer being reset
***************************************************************
* bl  @sams.idx.clear         (called via rom.farjump: bank 6, slot 25)
*--------------------------------------------------------------
* INPUT
* none - the caller has set @idx.sams.lopage
*--------------------------------------------------------------
* OUTPUT
* none - @idx.sams.hipage is reset to lopage
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* First call after power-on (magic word missing in
* @idx.booted): clear all 32 index pages - SAMS pages hold
* arbitrary content after power-on and every slot must read
* as empty until idx.entry.update fills it.
*
* Later calls: clear only lopage..hipage+1. @idx.sams.hipage
* tracks every page _idx.samspage.get ever activated, so the
* pages beyond it were either cleared by an earlier full
* clear or never touched. The +1 margin covers the reorg
* drivers above, which shift one slot past the last line and
* can thereby touch the next page without going through
* _idx.samspage.get. The count is clamped to the 32-page
* index range.
*
* This lives in bank 6 because the clear is slow through the
* SAMS window (js99er charges per access) and bank 0 ROM has
* no room for the loop; doing it once per load instead of the
* old fixed five pages keeps small loads fast and big ones
* bounded by what they actually used.
*
* After clearing, the index and editor windows are restored
* from the tv.sams shadow table. tv.reset can run while a
* dialog still has pages >02/>03 mapped into >b000/>c000 (the
* history picker's ENTER starts a load before the dialog is
* torn down), and the file load that follows must find the
* editor page at >c000 - the old mapcolumn.off did the same
* restore as a side effect.
********|*****|*********************|**************************
sams.idx.clear:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack
        mov   tmp0,*stack
        dect  stack
        mov   tmp1,*stack
        dect  stack
        mov   tmp2,*stack
        dect  stack
        mov   tmp3,*stack
        ;------------------------------------------------------
        ; Decide full vs lazy clear
        ;------------------------------------------------------
        mov   @idx.sams.hipage,tmp2 ; Previous top page
        mov   @idx.sams.lopage,tmp1 ; First page
        mov   tmp1,@idx.sams.hipage ; Reset the tracker now
        mov   @idx.booted,tmp0
        li    tmp3,>1234
        c     tmp0,tmp3             ; Booted before?
        jne   _sams.idx.clear.full
        ;------------------------------------------------------
        ; M1 step 4B: one-shot skip flag (edb.file.prepare).
        ; Index runs are per-file now: prepare zeroes the new
        ; slot's run itself (exact range) and sets the flag
        ; before tv.reset, so the single-file range below must
        ; not run - it could wipe other open files' index runs
        ; or leave the new run uncleared. The tracker was reset
        ; above; jump to the window restore. The boot full
        ; clear never sees the flag (RAM garbage after power-on
        ; must not skip it); sams.pool.init seeds it to 0.
        ;------------------------------------------------------
        mov   @idx.clear.skip,tmp0
        ci    tmp0,0
        jeq   _sams.idx.clear.sanity
        clr   @idx.clear.skip           ; Consume the flag
        b     @_sams.idx.clear.restore
_sams.idx.clear.sanity:
        c     tmp2,tmp1             ; Sanity: hipage >= lopage?
        jlt   _sams.idx.clear.full  ; No (garbage) -> full clear
        ;------------------------------------------------------
        ; Lazy: pages used by the previous buffer, plus one
        ; margin page (see remarks), clamped to the range
        ;------------------------------------------------------
        s     tmp1,tmp2             ; hipage - lopage
        inc   tmp2
        inc   tmp2                  ; +2 = used pages + margin
        ci    tmp2,idx.pages
        jle   _sams.idx.clear.count
        li    tmp2,idx.pages
        b     @_sams.idx.clear.count
_sams.idx.clear.full:
        li    tmp2,idx.pages        ; All 32 pages
        li    tmp0,>1234
        mov   tmp0,@idx.booted      ; Remember: boot clear done
        ;------------------------------------------------------
        ; First call after power-on: seed the SAMS page pool
        ; bitmap with the boot state as well (WIP-multi-file-
        ; buffer.md §12.2). Same bank - a direct call, and
        ; pushregs/popregs inside the seed keep tmp0-tmp3
        ; (the clear loop's page counter) intact.
        ;------------------------------------------------------
        bl    @sams.pool.init       ; Seed bitmap + bounds + free.cnt
_sams.idx.clear.count:
        ;------------------------------------------------------
        ; Clear tmp2 pages one at a time through >b000
        ;------------------------------------------------------
        mov   tmp1,tmp3             ; Current SAMS page
        dect  stack
        mov   tmp2,*stack           ; [page count]
_sams.idx.clear.loop:
        mov   tmp3,tmp0             ; Page to clear
        li    tmp1,>b000            ; Index window
        bl    @xsams.page.set       ; Map it
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address
        dect  stack
        mov   tmp3,*stack           ; [page] across film
        bl    @film
              data >b000,>00,idx.size
                                    ; Clear page (clobbers tmp0-tmp3)
        mov   *stack+,tmp3          ; Page
        inc   tmp3                  ; Next SAMS page
        mov   *stack,tmp2           ; Page count (peek)
        dec   tmp2
        mov   tmp2,*stack           ; Store back (same slot)
        jne   _sams.idx.clear.loop
        ai    stack,2               ; Pop page count
        ;------------------------------------------------------
        ; Put the index and editor windows back
        ;------------------------------------------------------
_sams.idx.clear.restore:
        mov   @tv.sams.b000,tmp0
        li    tmp1,>b000
        bl    @xsams.page.set       ; Index window
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address
        mov   @tv.sams.c000,tmp0
        li    tmp1,>c000
        bl    @xsams.page.set       ; Editor window
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,tmp3
        mov   *stack+,tmp2
        mov   *stack+,tmp1
        mov   *stack+,tmp0
        mov   *stack+,r11
        b     *r11                  ; Return to caller



***************************************************************
* _sams.idx.mapwindow.on
* Map five consecutive index pages into >b000->ffff
***************************************************************
* bl  @_sams.idx.mapwindow.on
*--------------------------------------------------------------
* INPUT
* tmp0 = Window offset: map SAMS pages
*        [idx.sams.lopage+tmp0 .. +tmp0+4] to >b000..>f000
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Generalisation of _idx.sams.mapcolumn.on (offset 0). Uses
* tmp0-tmp2 only, so callers can keep state in tmp3.
********|*****|*********************|**************************
_sams.idx.mapwindow.on:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack
        mov   tmp0,*stack
        dect  stack
        mov   tmp1,*stack
        dect  stack
        mov   tmp2,*stack
        mov   @idx.sams.lopage,tmp1
        a     tmp0,tmp1             ; First SAMS page of window
        mov   tmp1,tmp0
        li    tmp1,idx.top          ; First memory window
        li    tmp2,5                ; Five pages
_sams.idx.mapwindow.on.loop:
        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address
        inc   tmp0                  ; Next SAMS index page
        ai    tmp1,>1000            ; Next memory region
        dec   tmp2                  ; Loop counter
        jgt   _sams.idx.mapwindow.on.loop
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,tmp2
        mov   *stack+,tmp1
        mov   *stack+,tmp0
        mov   *stack+,r11
        b     *r11                  ; Return to caller



***************************************************************
* _sams.idx.mapwindow.off
* Restore the normal SAMS window layout (>b000->ffff)
***************************************************************
* bl  @_sams.idx.mapwindow.off
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Same as _idx.sams.mapcolumn.off: reload the five windows from
* the tv.sams shadow table, which always holds the normal
* layout (the map helpers never update it).
********|*****|*********************|**************************
_sams.idx.mapwindow.off:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack
        mov   tmp0,*stack
        dect  stack
        mov   tmp1,*stack
        dect  stack
        mov   tmp2,*stack
        dect  stack
        mov   tmp3,*stack
        li    tmp1,idx.top          ; First memory window
        li    tmp2,5                ; Always five pages
        li    tmp3,tv.sams.b000     ; Shadow table: b000..f000
_sams.idx.mapwindow.off.loop:
        mov   *tmp3+,tmp0           ; Get SAMS page
        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address
        ai    tmp1,>1000            ; Next memory region
        dec   tmp2                  ; Loop counter
        jgt   _sams.idx.mapwindow.off.loop
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,tmp3
        mov   *stack+,tmp2
        mov   *stack+,tmp1
        mov   *stack+,tmp0
        mov   *stack+,r11
        b     *r11                  ; Return to caller