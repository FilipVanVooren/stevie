* FILE......: edb.line.merge.asm
* Purpose...: Merge the hidden prefix back into a crunched scrolled row

***************************************************************
* edb.line.merge
* Prefix-merge pack support for scrolled rows
***************************************************************
*  bl   @edb.line.merge
*--------------------------------------------------------------
* INPUT (globals only - @parm does NOT survive the farjump
* boundary, see WIP-dirtyrow-redraw.md section 7 rule L1)
* @fb.vwco       != 0 (checked by the caller in edb.line.pack.fb)
* @rambuf        = saved @fb.column
* @rambuf+2      = frame-buffer row pointer (column cleared -> even)
* @rambuf+4      = frame-buffer scan length (window content, <= 80)
* @fb.topline/@fb.row resolve the editor line number
*--------------------------------------------------------------
* OUTPUT
* @outparm1      = 1 merged, 0 deferred to the classic pack path
* @rambuf+2      = merged record data pointer (S+2)
* @rambuf+4      = merged length (prefix + window), unchanged
* @edb.next_free.ptr = record start D, un-inct'ed, so
*                  edb.line.pack.fb's own finishers write the
*                  length word, re-copy the bytes over themselves
*                  (src == dst identity), update the index and do
*                  the align/count bookkeeping unchanged
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3 (.pushregs 3)
*--------------------------------------------------------------
* Memory usage
* rambuf+6  = stored line pointer
* rambuf+8  = merged record pointer S (= D, natural/unshifted)
* rambuf+12 = prefixLen, parked across the window copy
* rambuf+14 = mergedLen, read back at the handover
* rambuf+22 = stored line's SAMS page id
* rambuf+24 = staged prefix destination
* rambuf+26 = staged window destination
*--------------------------------------------------------------
* Remarks
* The frame buffer holds line[vwco .. vwco+n-1] while the window
* is scrolled (see edb.line.unpack.fb), so packing the row
* verbatim overwrites the part left of the window away
* (WIP-hscroll-pack-data-loss.md). This helper rebuilds the
* record as stored[0 .. min(vwco,L)-1] + frame-buffer content.
*
* Clamp rule (from the WIP doc): when vwco >= the stored length
* the whole line lies left of the window and the prefix is the
* whole line - clamping it to ZERO would blank the row.
*
* Known limitation (documented in the WIP doc): the tail beyond
* vwco + 80 is untouched. Appending it naively would duplicate
* data whenever the user inserted characters, which shifts its
* offset.
*
* Window sequencing: the merge touches three SAMS pages (stored
* line, frame buffer, free space) but only two windows exist.
* edb.line.copy's pointer-shift trick maps the destination over
* >d000 and would blind the frame-buffer read, so the segments
* run in an order that keeps every source mapped while it is
* read; see the comment at the sequencing block below.
*
* Copy safety: xpym2m's odd-address path sets CONFIG bit 0 and
* never clears it (the tv.uint16.unpack incident), and the
* window destination can be odd when prefixLen is odd, so the
* sentinel/exit path clears the bit once for every caller.
********|*****|*********************|**************************
edb.line.merge:
        .pushregs 3
        clr   @outparm1                     ; Verdict: not merged
        ;------------------------------------------------------
        ; Resolve the stored line: same line-number expression
        ; edb.line.pack.fb builds for the index update
        ;------------------------------------------------------
        mov   @fb.topline,tmp0
        a     @fb.row,tmp0
        bl    @edb.line.mappage             ; Activate the stored line's page
                                    ; \ i  tmp0     = Line number (base 0)
                                    ; |  outparm1 = Pointer to line
                                    ; /  outparm2 = SAMS page
        mov   @outparm1,@rambuf+6           ; Remember the stored pointer
        mov   @outparm2,@rambuf+22          ; The stored line's SAMS page
        mov   @outparm1,tmp0
        jeq   edb.line.merge.bail           ; Unwritten line: nothing hidden
        ;------------------------------------------------------
        ; Prefix length = min(@fb.vwco, stored length)
        ;------------------------------------------------------
        mov   *tmp0,tmp1                    ; L = stored line length
        mov   @fb.vwco,tmp2                 ; Candidate prefix length
        c     tmp2,tmp1
        jlt   edb.line.merge.prefix         ; vwco < L: prefix stays vwco
        mov   tmp1,tmp2                     ; vwco >= L: whole line is prefix
                                        ; (clamp rule - never to zero)
edb.line.merge.prefix:
        mov   tmp2,@rambuf+12               ; Park prefixLen (tmp2 dies in the copy)
        ;------------------------------------------------------
        ; Capacity guard: edb.hipage.alloc assumes 82 bytes per
        ; line (80 chars + prefix word) when it checks the 4K
        ; boundary. Keep that assumption true - if the merged
        ; record would not fit the page remainder, defer to the
        ; classic path instead of overflowing into the next slot.
        ;------------------------------------------------------
        mov   @edb.next_free.ptr,tmp0
        andi  tmp0,>0fff                    ; Offset within the page
        mov   @rambuf+4,tmp3                ; Window length (FB scan result)
        a     tmp3,tmp0                     ; + window length
        a     tmp2,tmp0                     ; + prefix length
        ai    tmp0,2                        ; + length word
        ci    tmp0,>1000-16
        jhe   edb.line.merge.bail           ; Defer: classic path takes over
        ;------------------------------------------------------
        ; 1. Map the destination (free-space) page at >c000 and
        ;    keep the shadow registers honest about it.
        ;------------------------------------------------------
        bl    @edb.hipage.alloc             ; Check and increase highest SAMS page
        mov   @edb.sams.hipage,@tv.sams.c000 ; Hardware c000 now shows hipage
        mov   @edb.sams.hipage,@edb.sams.page
        ;------------------------------------------------------
        ; Length word + staging pointers
        ;------------------------------------------------------
        mov   @edb.next_free.ptr,tmp1       ; D = destination record
        mov   @rambuf+4,tmp3                ; Window length
        a     tmp2,tmp3                     ; mergedLen = prefix + window
        mov   tmp3,@rambuf+14               ; Park mergedLen for the handover
        mov   tmp3,*tmp1                    ; [D] = merged length
        ai    tmp1,2                        ; D+2 = first data byte
        mov   tmp1,@rambuf+24               ; Stage: prefix destination
        a     tmp2,tmp1                     ; D+2+prefixLen = window spot
        mov   tmp1,@rambuf+26               ; Stage: window destination
        ;------------------------------------------------------
        ; 2. Segment A: window content, read from the frame-buffer
        ;    row still mapped at >d000, written behind the prefix.
        ;------------------------------------------------------
        mov   @rambuf+4,tmp3
        jeq   edb.line.merge.remap          ; Blank slot: nothing to copy
        mov   @rambuf+26,tmp1
        mov   @rambuf+4,tmp2                ; Copy count = window length
        mov   @rambuf+2,tmp0                ; FB row pointer (column cleared)
        bl    @xpym2m                       ; Copy window
        ;------------------------------------------------------
        ; 3. Map the stored page over >d000 (the frame buffer is
        ;    no longer needed) and 4. copy the hidden prefix
        ;    through the >d000 mirror of its c000-window address.
        ;------------------------------------------------------
edb.line.merge.remap:
        mov   @rambuf+22,tmp0               ; The stored line's SAMS page
        li    tmp1,>d000
        bl    @xsams.page.set               ; >d000 now mirrors the stored page
        mov   @rambuf+12,tmp2               ; prefixLen (parked above)
        jeq   edb.line.merge.restore        ; Empty prefix: copies done
        mov   @rambuf+6,tmp0                ; Stored pointer (c000-window address)
        ai    tmp0,2                        ; Past the stored length word
        a     @w$1000,tmp0                  ; Read it through the >d000 mirror
        mov   @rambuf+24,tmp1               ; Prefix destination = D+2
        bl    @xpym2m                       ; Copy prefix
        ;------------------------------------------------------
        ; 5. Put the frame-buffer page back at >d000.
        ;------------------------------------------------------
edb.line.merge.restore:
        mov   @tv.sams.d000,tmp0
        li    tmp1,>d000
        bl    @xsams.page.set               ; Set SAMS page
        ;------------------------------------------------------
        ; Hand over to edb.line.pack.fb's finishers: they write
        ; the length word again (same value), copy the merged
        ; bytes over themselves (src == dst, identity), record
        ; the pointer in the index and do the align/below-buffer
        ; count bookkeeping unchanged. next_free was never
        ; shifted, so no capture/restore is needed.
        ;------------------------------------------------------
        mov   @edb.next_free.ptr,@rambuf+8  ; Record pointer S (= D, natural)
        mov   @rambuf+8,tmp0
        ai    tmp0,2
        mov   tmp0,@rambuf+2                ; Merged data source = S+2
        mov   @rambuf+14,@rambuf+4          ; Hand over the MERGED length so
                                        ; the finishers write/copy the whole
                                        ; record, not just the window part
        seto  @outparm1                     ; Verdict: merged
; Early exits (unwritten line, capacity guard) land here too via
; the bail label below: nothing was merged, outparm1 stays 0 and
; the classic path takes over byte-identically.
edb.line.merge.bail:
        .popregs 3                          ; Pop registers and return

