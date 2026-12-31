***************************************************************
* FILE......: sams.pool.asm
* Purpose...: SAMS page pool - byte-per-page free bitmap
***************************************************************
* The editor buffer and the per-file index/text runs need SAMS
* pages from a managed pool instead of the static partition and
* the bare bump pointer (edb.hipage.alloc). This module is the
* allocator core (wip-sams-scaling.md §6/§13.3, WIP-multi-file-
* buffer.md stage M0/M1 §12).
*
* M1 step 4 representation - byte-per-page free bitmap:
*   base  >20   first pool page. The pool is the shared editor
*               range >20->f2; every open file owns a contiguous
*               index run + text run carved out of it.
*   last  >f3   one past the last pool page (>f2). Pages >f3->ff
*               stay reserved for the TI-Basic dump region.
*   count >d3   211 pool pages (sams.pool.count).
*
* The free state is one RAM byte per pool page in sams.pool.bitmap
* (>a60a, 211 bytes): 0 = free, >0 = allocated. bitmap[page->20]
* is the byte for `page`. There is NO run list, NO sorted-run
* invariant and NO runmax ceiling: alloc scans for N consecutive
* zero bytes, free clears a range, extend checks the single page
* above a run. Fragmentation is absorbed inherently, so ten open
* files cannot overflow the bookkeeping (the M0 run list's
* runmax=8 would). free.cnt is still maintained for the O(1)
* "SAMS: N free" display.
*
* Consistency model - the struct is authoritative: no resync, no
* edb.sams.hipage side effect. sams.pool.init (called from the
* first-boot branch of sams.idx.clear) seeds the bitmap for the
* 4B per-file model: slot 0's index base >20 and text base >40
* allocated (2 pages), everything else free, free.cnt = 209.
* Each file's runs start at one page and grow through extend -
* the index range is no longer statically reserved. edb.clear.sams
* returns the text run through free, which counts only marked
* pages - the resident bump consumes pages without marking them,
* and that keeps free.cnt exact across the load/clear cycle.
*
* TMS9900 MOVB note: a byte operand in a register is its HIGH
* byte. Byte loads therefore go through a scratch register that is
* cleared first (so the untouched byte stays 0 and `ci tmp,0` is a
* valid "is the byte zero?" test); a stored 1 is >0100.
*
* Calling convention: parameters in @parm1.., results in
* @outparm1 (the farjump contract - RAM survives bank switches).
* These routines use tmp0-tmp4 (.pushregs 4); callers keep
* tmp0-tmp4 live across the call, which .pushregs 4 guarantees.
***************************************************************
***************************************************************
* sams.pool.alloc
* Allocate a contiguous run of N free SAMS pages
***************************************************************
*  bl  @sams.pool.alloc         (called via rom.farjump: bank 6, slot 26)
*--------------------------------------------------------------
* INPUT
* @parm1    = Number of pages to allocate (1..255)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Start page of the allocated run, or 0 when the
*             pool cannot satisfy the request
*--------------------------------------------------------------
* Remarks
* First-fit scan over the bitmap for N consecutive zero bytes.
* The matched pages are marked allocated (>0), free.cnt drops by
* N, and the run's start page is returned. No hipage side effect -
* the caller records the allocation in its own FCB run.
********|*****|*********************|**************************
sams.pool.alloc:
        .pushregs 4
        mov   @parm1,tmp0                   ; tmp0 = N
        jeq   sams.pool.alloc.none          ; N == 0 -> fail
        clr   tmp1                          ; tmp1 = consecutive-free count
        li    tmp2,sams.pool.bitmap         ; tmp2 = scan pointer
        clr   tmp4                          ; tmp4 = byte scratch (both bytes 0)
sams.pool.alloc.loop:
        ci    tmp2,sams.pool.bitmap + sams.pool.count ; pointer past the end?
        jhe   sams.pool.alloc.none          ; yes -> no fit
        movb  *tmp2,tmp4                    ; tmp4 = byte (low byte stays 0)
        ci    tmp4,0                        ; page free?
        jne   sams.pool.alloc.reset         ; allocated -> restart the run
        ;---- free byte ----
        ci    tmp1,0                        ; first byte of a new run?
        jne   sams.pool.alloc.cont
        mov   tmp2,tmp3                     ; yes -> remember run start
sams.pool.alloc.cont:
        inc   tmp1
        c     tmp1,tmp0                     ; count >= N?
        jhe   sams.pool.alloc.found         ; yes -> allocate it
        inc   tmp2
        b     @sams.pool.alloc.loop
sams.pool.alloc.reset:
        clr   tmp1                          ; run broken: count = 0
        inc   tmp2
        b     @sams.pool.alloc.loop
sams.pool.alloc.found:
        ; tmp3 = run start pointer, tmp0 = N
        ; result page = sams.pool.base + (run_start - sams.pool.bitmap)
        mov   tmp3,tmp1
        li    tmp4,sams.pool.bitmap
        s     tmp4,tmp1                     ; tmp1 = index = run_start - bitmap
        li    tmp4,sams.pool.base
        a     tmp4,tmp1                     ; tmp1 = page
        mov   tmp1,@outparm1                ; result = start page
        ; free.cnt -= N
        mov   @sams.pool.free.cnt,tmp1
        s     tmp0,tmp1
        mov   tmp1,@sams.pool.free.cnt
        ; mark the N pages allocated: store >0100 (high byte = 1)
        li    tmp4,>0100
sams.pool.alloc.mark:
        movb  tmp4,*tmp3
        inc   tmp3
        dec   tmp0
        jne   sams.pool.alloc.mark
        .popregs 4
sams.pool.alloc.none:
        clr   @outparm1
        .popregs 4
***************************************************************
* sams.pool.free
* Return a contiguous range of SAMS pages to the pool
***************************************************************
*  bl  @sams.pool.free          (called via rom.farjump: bank 6, slot 27)
*--------------------------------------------------------------
* INPUT
* @parm1    = Start page of the range being freed
* @parm2    = Number of pages
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Remarks
* Clears the bitmap bytes for [fstart, fstart+flen) back to 0.
* free.cnt rises only by the pages that were actually marked:
* the resident bump consumes pages without marking them (4A),
* so a freed range may contain unmarked bytes - counting only
* the marked ones keeps free.cnt exact across the load/clear
* cycle instead of inflating it. No coalescing needed - the
* bitmap has no run list to merge; adjacent freed ranges simply
* become one longer zero stretch automatically.
********|*****|*********************|**************************
sams.pool.free:
        .pushregs 4
        mov   @parm2,tmp1                   ; tmp1 = flen
        jeq   sams.pool.free.exit           ; flen == 0 -> nothing
        mov   @parm1,tmp0                   ; tmp0 = fstart
        ; addr = sams.pool.bitmap + (fstart - sams.pool.base)
        mov   tmp0,tmp3
        li    tmp4,sams.pool.base
        s     tmp4,tmp3                     ; tmp3 = index
        li    tmp4,sams.pool.bitmap
        a     tmp4,tmp3                     ; tmp3 = &bitmap[index]
        clr   tmp0                          ; tmp0 = byte scratch (low 0)
        clr   tmp2                          ; tmp2 = marked count
        clr   tmp4                          ; tmp4 = clear value (0)
sams.pool.free.clear:
        movb  *tmp3,tmp0                    ; tmp0 high = current byte
        ci    tmp0,0
        jeq   sams.pool.free.next           ; unmarked -> not counted
        inc   tmp2                          ; marked -> count it
sams.pool.free.next:
        movb  tmp4,*tmp3+                   ; back to free (0)
        dec   tmp1
        jne   sams.pool.free.clear
        ; free.cnt += marked count
        mov   @sams.pool.free.cnt,tmp0
        a     tmp2,tmp0
        mov   tmp0,@sams.pool.free.cnt
sams.pool.free.exit:
        .popregs 4
***************************************************************
* sams.pool.extend
* Try to grow a run by one page (take the page above it if free)
***************************************************************
*  bl  @sams.pool.extend        (called via rom.farjump: bank 6, slot 29)
*--------------------------------------------------------------
* INPUT
* @parm1    = Start page of the existing run
* @parm2    = Length of the existing run
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = 1 if the next page (start+len) was free and is now
*             taken (caller grows its run by one), 0 if that page
*             is not free (nothing changed)
*--------------------------------------------------------------
* Remarks
* Target page = start + len. Tier check (WIP §32 corridors):
* only a HARD mark (>0100 - somebody's committed run) refuses the
* extend; a SOFT mark (>0200 - this run's own carve-time corridor
* reservation, re-derived by _edb.file.rebuild from txlen) is
* walkable, because the bank-2 loader grows blindly through pages
* its FCB already reserves. Free (0) takes as before. Taken pages
* are upgraded to hard; free.cnt drops ONLY for a genuinely free
* page - a soft page was already counted marked, so skipping the
* decrement keeps the free.cnt + marked-bytes ledger exact
* mid-load. Returns 1 (Z clear) / 0 (Z set) per the status
* contract below.
* Used by the editor bump path to grow a file's text run page by
* page without a full alloc.
********|*****|*********************|**************************
sams.pool.extend:
        .pushregs 4
        mov   @parm1,tmp0                   ; tmp0 = run start
        mov   @parm2,tmp1                   ; tmp1 = run len
        a     tmp1,tmp0                     ; tmp0 = target = start + len
        ; Hard pool bound: the target must be a real pool page.
        ; Without this, an over-long run would compute a bitmap index
        ; past the array and mark unrelated RAM.
        ci    tmp0,sams.pool.last           ; target past the last page?
        jhe   sams.pool.extend.fail         ; yes -> nothing to take
        ; addr = sams.pool.bitmap + (target - sams.pool.base)
        li    tmp1,sams.pool.base
        s     tmp1,tmp0                     ; tmp0 = index
        li    tmp1,sams.pool.bitmap
        a     tmp1,tmp0                     ; tmp0 = &bitmap[index]
        ; Target-page tier check (WIP §32 corridors): only a HARD
        ; mark (>0100) refuses; SOFT (>0200, this run's own
        ; reservation) and free (0) take. No foreign run can reach
        ; a soft page without crossing the owner's hard body first
        ; (geometrically excluded - see the module Remarks).
        clr   tmp2                          ; tmp2 = byte scratch
        movb  *tmp0,tmp2                    ; tmp2 = byte (high half)
        ci    tmp2,>0100
        jeq   sams.pool.extend.fail         ; hard mark -> owned, cannot extend
        ; take the page: upgrade the mark to hard (>0100). free.cnt
        ; drops only for a genuinely free page (ledger exactness,
        ; module Remarks).
        li    tmp3,>0100
        movb  tmp3,*tmp0
        ci    tmp2,0
        jeq   sams.pool.extend.take_free    ; was free -> cnt -= 1
        b     @sams.pool.extend.taken       ; was soft  -> cnt untouched
sams.pool.extend.take_free:
        mov   @sams.pool.free.cnt,tmp2
        dec   tmp2
        mov   tmp2,@sams.pool.free.cnt
sams.pool.extend.taken:
        li    tmp2,1
        mov   tmp2,@outparm1                ; result = 1 (extended)
        sla   tmp2,1                        ; STATUS CONTRACT: leave Z clear -
                                            ; callers may test the result with a
                                            ; bare JEQ/JNE straight after the
                                            ; call (fh.file.read.edb's memfull
                                            ; branch), and MOV stores no flags
                                            ; (WIP §26 fix 2)
        .popregs 4
sams.pool.extend.fail:
        clr   @outparm1
        c     tmp3,tmp3                     ; STATUS CONTRACT: leave Z set on the
        .popregs 4                          ; refusal path (same reason as above)
***************************************************************
* sams.pool.freecnt
* Free page count (for the "SAMS: N free" display)
***************************************************************
*  bl  @sams.pool.freecnt       (called via rom.farjump: bank 6, slot 28)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Free pages in the pool
*--------------------------------------------------------------
* Remarks
* free.cnt is maintained by alloc/free/extend, so this is a plain
* read - no resync (the M0 resync adapter is gone).
********|*****|*********************|**************************
sams.pool.freecnt:
        .pushregs 0
        mov   @sams.pool.free.cnt,tmp0
        mov   tmp0,@outparm1
        .popregs 0
***************************************************************
* sams.pool.allocix
* Allocate one free SAMS page from the TOP of the pool
***************************************************************
*  bl  @sams.pool.allocix       (called via rom.farjump: bank 6, slot 30)
*--------------------------------------------------------------
* INPUT
* none (one page only - the index-run open allocation)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Start page of the allocated page, or 0 when the
*             pool cannot satisfy the request
*--------------------------------------------------------------
* Remarks
* Descending first-fit: the scan runs from the pool's last page
* down, the mirror image of sams.pool.alloc. Index runs use it
* so they cluster at the top of the pool while text runs ascend
* from the bottom: both run types grow UPWARD through extend, so
* a run allocated directly above another's growth path would cap
* it at one page (first-fit packs runs tight - the adjacency the
* plain alloc creates between a file's own text and index runs).
* With index runs at the top, a text run's upward growth meets
* free pages until the pool nearly fills - the graceful
* exhaustion the multi-file plan accepts (risk (i)). When the
* top pages are all allocated the scan returns 0 and the caller
* fails gracefully. free.cnt drops by one.
********|*****|*********************|**************************
sams.pool.allocix:
        .pushregs 4
        ;---- scan from the last pool page down ----
        ; A leaves the sum in op2, so the operands are ordered
        ; to land bitmap+count in tmp1 (the scan pointer). The
        ; reversed order left tmp1 at bitmap[0]-1 and the scan
        ; walked the free.cnt word instead - "finding" a free
        ; page below the pool (M2.2b probe).
        li      tmp0,sams.pool.count          ; pages to examine
        li      tmp1,sams.pool.bitmap
        a       tmp0,tmp1                     ; one past the last byte (in tmp1)
        dec     tmp1                          ; &bitmap[count-1] (last page)
        clr     tmp4                          ; byte scratch (both bytes 0)
_sams.pool.allocix.loop:
        movb    *tmp1,tmp4                    ; byte (high half)
        ci      tmp4,0
        jeq     _sams.pool.allocix.found      ; free -> take it
        dec     tmp1                          ; next byte down
        dec     tmp0
        jne     _sams.pool.allocix.loop
        clr     @outparm1                     ; no free page
        .popregs 4
_sams.pool.allocix.found:
        ; tmp1 = &bitmap[index]; page = base + index.
        ; Mirror sams.pool.alloc's found path: keep the bitmap
        ; pointer in tmp1 for the mark, compute the page into
        ; tmp0 (the scan count is dead here) and store tmp0.
        mov     tmp1,tmp0                     ; tmp0 = bitmap pointer
        li      tmp2,sams.pool.bitmap
        s       tmp2,tmp0                     ; tmp0 = index = pointer - bitmap
        li      tmp2,sams.pool.base
        a       tmp2,tmp0                     ; tmp0 = page = base + index
        mov     tmp0,@outparm1                ; result = start page
        ; mark allocated (>0100), free.cnt -= 1
        li      tmp3,>0100
        movb    tmp3,*tmp1                    ; mark the bitmap byte (tmp1 = pointer)
        mov     @sams.pool.free.cnt,tmp3
        dec     tmp3
        mov     tmp3,@sams.pool.free.cnt
        .popregs 4
***************************************************************
* sams.pool.allocg
* Allocate N contiguous free pages, TOP-DOWN, with a FREE page below
***************************************************************
*  bl  @sams.pool.allocg        (called via rom.farjump: bank 6, slot 32)
*--------------------------------------------------------------
* INPUT
* @parm1    = Number of pages to allocate (1..255)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Start (lowest) page of the allocated run, or 0 when
*             the pool cannot satisfy the request
*--------------------------------------------------------------
* Remarks
* The scan runs from the pool TOP down - the mirror image of
* sams.pool.allocix and for the same reason: text runs ascend from
* their bases while index runs grow upward through extend, so an
* index block placed in the middle of the pool sits directly in a
* text run's growth corridor and caps it at whatever headroom is
* left (the §11.12 adjacency pathology - a relocated 1-page run at
* the bottom killed a 2200-line load at line ~500 when the text
* run reached it). Top-down placement keeps index runs clustered
* above everyone's text until the pool nears exhaustion, where
* "Index full." is then honest. One extra rule on top of alloc's
* placement: the page DIRECTLY BELOW the run (start-1; waived when
* the run starts at the pool base) must be free, so a moved run
* never lands directly above another run's top and caps ITS growth.
* A rejected candidate resumes the scan one page below its start,
* so overlapping lower runs stay in play. Same marking as alloc:
* >0100 bytes over the run, free.cnt -= N. Uses tmp0-tmp4
* (.pushregs 4), the pool-module convention. Register discipline
* inside the scan: tmp0 = N until the guard check sacrifices it;
* the reject path RELOADS N from @parm1 (input-only - allocg
* writes @outparm1 exclusively) because the same path clears
* tmp1, the old recovery home; without the reload the resumed
* loop compares the free-run count against the guard's stale
* pointer (>>a6xx), never reaches N, scans to the bitmap base
* and reports no-fit although valid placements remain below.
* tmp1 = consecutive-free count, tmp2 = scan pointer,
* tmp3 = top page of the current candidate, tmp4 = clean byte
* scratch (the loop's free test compares the whole word!).
********|*****|*********************|**************************
sams.pool.allocg:
        .pushregs 4
        mov   @parm1,tmp0                   ; tmp0 = N
        ci    tmp0,0                        ; MOV leaves the flags stale - compare
                                            ; for real before testing N (WIP §23)
        jeq   sams.pool.allocg.none         ; N == 0 -> fail
        clr   tmp1                          ; tmp1 = consecutive-free count
        li    tmp2,sams.pool.bitmap + sams.pool.count
        dec   tmp2                          ; topmost bitmap byte (page >f2)
        clr   tmp4                          ; byte scratch (high byte stays 0)
sams.pool.allocg.loop:
        ci    tmp2,sams.pool.bitmap         ; pointer past the bottom?
        jlt   sams.pool.allocg.none         ; yes -> no fit
        movb  *tmp2,tmp4                    ; tmp4 = byte
        ci    tmp4,0                        ; page free?
        jne   sams.pool.allocg.reset        ; allocated -> step down, restart
        ;---- free byte ----
        ci    tmp1,0                        ; first byte of a new run?
        jne   sams.pool.allocg.cont
        mov   tmp2,tmp3                     ; yes -> remember the run top
sams.pool.allocg.cont:
        inc   tmp1
        c     tmp1,tmp0                     ; count >= N?
        jhe   sams.pool.allocg.found        ; yes -> placement check
        dec   tmp2
        b     @sams.pool.allocg.loop
sams.pool.allocg.reset:
        clr   tmp1                          ; run broken: count = 0
        dec   tmp2
        b     @sams.pool.allocg.loop
sams.pool.allocg.found:
        ;---- Candidate = [low .. top]: tmp3 = top byte, count = N.
        ; Recover low = top - (N-1) into tmp2; tmp1 keeps N.
        mov   tmp3,tmp2
        mov   tmp0,tmp4
        dec   tmp4                          ; N-1 (tmp4 dies here anyway)
        s     tmp4,tmp2                     ; tmp2 = top - (N-1) = low
        ;---- Guard: the page below the run must be free, unless the
        ; run starts at the pool base. Scratch: tmp0 (N, spent) and
        ; tmp4 - tmp1 (count) and the ends must survive a reject.
        ci    tmp2,sams.pool.bitmap         ; Run at the pool base?
        jeq   sams.pool.allocg.accept       ; Yes -> nothing to check
        mov   tmp2,tmp0
        dec   tmp0                          ; &bitmap[low-1]
        clr   tmp4
        movb  *tmp0,tmp4                    ; Below-page byte
        ci    tmp4,0
        jne   sams.pool.allocg.reject       ; Occupied -> bad placement
sams.pool.allocg.accept:
        ; tmp2 = low pointer, tmp1 = N
        mov   tmp2,tmp4                     ; page = base + (low - bitmap)
        li    tmp0,sams.pool.bitmap
        s     tmp0,tmp4
        ai    tmp4,sams.pool.base
        mov   tmp4,@outparm1                ; result = start page
        ; free.cnt -= N
        mov   @sams.pool.free.cnt,tmp4
        s     tmp1,tmp4
        mov   tmp4,@sams.pool.free.cnt
        ; Mark the N pages allocated: store >0100 (high byte = 1)
        mov   tmp1,tmp0
        li    tmp4,>0100
sams.pool.allocg.mark:
        movb  tmp4,*tmp2
        inc   tmp2
        dec   tmp0
        jne   sams.pool.allocg.mark
        .popregs 4
sams.pool.allocg.reject:
        ; Free run, occupied page below: resume scanning one page
        ; below the rejected start so lower runs stay in play. TWO
        ; restorations are needed here (the WIP §23 tmp4 trap plus
        ; the N-loss poison): the guard check left a POINTER in
        ; tmp4 (the loop's 'ci tmp4,0' free test would then read
        ; every page as allocated) and in tmp0 (the loop
        ; continuation 'c tmp1,tmp0' and the found block's low
        ; recovery both read N from tmp0), while 'clr tmp1'
        ; destroys the once-documented recovery home for N.
        ; Reload N from @parm1 (input-only: allocg stores its
        ; result in @outparm1 exclusively), then reset the scratch
        ; and the count and resume at low-1.
        mov   @parm1,tmp0                   ; N = requested pages (restore)
        clr   tmp4                          ; clean byte scratch again
        clr   tmp1                          ; count = 0
        dec   tmp2                          ; Resume at low-1
        b     @sams.pool.allocg.loop
sams.pool.allocg.none:
        clr   @outparm1
        .popregs 4
********|*****|*********************|**************************
sams.pool.init:
        .pushregs 2
        ;------------------------------------------------------
        ; Clear the whole bitmap (every page free)
        ;------------------------------------------------------
        li    tmp0,sams.pool.count          ; 211 pages
        li    tmp1,sams.pool.bitmap
        clr   tmp2
sams.pool.init.clear:
        movb  tmp2,*tmp1+
        dec   tmp0
        jne   sams.pool.init.clear
        ;------------------------------------------------------
        ; Mark the two boot pages (4B per-file model, §12.5 /
        ; §12.7): slot 0's index base >20 (bitmap[0]) and text
        ; base >40 (bitmap[>40 - >20] = bitmap[32]). Each run
        ; starts at a single page and grows through extend -
        ; the index range is no longer statically reserved (the
        ; 4A M0 semantics are gone). A stored 1 is >0100 (byte
        ; in the register's HIGH byte).
        ;------------------------------------------------------
        li    tmp2,>0100
        li    tmp1,sams.pool.bitmap
        movb  tmp2,*tmp1                    ; bitmap[0]  = index base >20
        li    tmp1,sams.pool.bitmap + 32
        movb  tmp2,*tmp1                    ; bitmap[32] = text base >40
        ;------------------------------------------------------
        ; free.cnt = count - 2 = 209 (index base + text base)
        ;------------------------------------------------------
        li    tmp1,sams.pool.count - 2
        mov   tmp1,@sams.pool.free.cnt
        ;------------------------------------------------------
        ; Resident bounds: edb.block.end = the pool end - the
        ; bump is unbounded above the boot buffer up to the pool
        ; edge (single-file semantics; _edb.file.rebuild narrows
        ; it to the first marked page above the active top once
        ; files are switched/prepared). idx.run.end: index run
        ; {>20,1}, end exclusive = >21 (not read yet - the
        ; index-run bound arrives with the ixensure wiring).
        ;------------------------------------------------------
        li    tmp1,sams.pool.last
        mov   tmp1,@edb.block.end
        li    tmp1,sams.pool.base + 1
        mov   tmp1,@idx.run.end
        ;------------------------------------------------------
        ; FCB table buffer cap (FILES): seed the runtime limit
        ; to its boot default. sams.pool.init is the established
        ; "seed resident multi-file state at boot" point (it
        ; seeds the bound words above); the slot-walk loops read
        ; edb.table.limit. The FILES=X config option (data.cfg.asm)
        ; overrides this word at boot, clamped 1..edb.table.max.
        ;------------------------------------------------------
        li    tmp1,edb.table.limit.def
        mov   tmp1,@edb.table.limit
        ;------------------------------------------------------
        ; Active slot number for the top status line tag (M2.1,
        ; Q10): the boot buffer is slot 0 = buffer #1. Every
        ; switch/open refreshes the mirror through edb.table.load;
        ; edb.file.slottag refuses out-of-range values, so a path
        ; that never runs this seed draws no tag rather than a
        ; garbage one.
        ;------------------------------------------------------
        li    tmp1,1
        mov   tmp1,@edb.slot.num
        ;------------------------------------------------------
        ; idx.clear.skip: 0 at boot. sams.idx.clear only reads
        ; the flag after the booted test (the power-on full
        ; clear must never be skipped), but the first post-boot
        ; lazy clear would - seed it so RAM garbage cannot skip
        ; a legitimate clear. edb.file.prepare sets it as a
        ; one-shot before tv.reset (M1 step 4B).
        ;------------------------------------------------------
        clr   @idx.clear.skip
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
sams.pool.init.exit:
        .popregs 2