* FILE......: edb.clear.sams.asm
* Purpose...: Clear SAMS pages of editor buffer

***************************************************************
* edb.clear
* Clear SAMS pages of editor buffer
***************************************************************
*  bl   @edb.clear.sams
*--------------------------------------------------------------
* INPUT
* NONE
*--------------------------------------------------------------
* OUTPUT
* NONE
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
edb.clear.sams:
        .pushregs 3                 ; Push return address and registers on stack
        ;------------------------------------------------------        
        ; Initialize
        ;------------------------------------------------------     
        mov   @edb.sams.hipage,tmp2 ; Highest SAMS page used
        ;------------------------------------------------------        
        ; Clear SAMS memory
        ;------------------------------------------------------             
edb.clear.sams.loop:
        mov   tmp2,tmp0             ; SAMS page
        li    tmp1,>c000            ; Memory region to map

        bl    @xsams.page.set       ; Switch SAMS memory page
                                    ; \ i  tmp0 = SAMS page
                                    ; / i  tmp1 = Memory address

        dect  stack
        mov   tmp2,*stack           ; Push tmp2

        bl    @film                 ; \ Clear memory
              data >c000,0,4096     ; / Overwrites tmp0-tmp3 (!)

        mov   *stack+,tmp2          ; Pop tmp2

        dec   tmp2 
        c     tmp2,@edb.sams.lopage ; First page reached?
        jlt   edb.clear.sams.free   ; Yes, return pool pages
        jmp   edb.clear.sams.loop   ; No, next iteration
        ;------------------------------------------------------
        ; Return the text pages to the SAMS page pool (bank 6,
        ; sams.pool.asm): base+1..hipage (the base page stays
        ; with the buffer - edb.sams.lopage, >40 in the
        ; single-file model, the slot's txstart once multi-file
        ; runs). The bitmap has no run list, so adjacent freed
        ; ranges simply become one longer zero stretch. The
        ; index run (per-file, M1 step 4B) is not freed here
        ; yet - that arrives with the fm.newfile Q4 / close
        ; wiring.
        ;------------------------------------------------------
edb.clear.sams.free:
        mov   @edb.sams.hipage,tmp0
        mov   @edb.sams.lopage,tmp1 ; Base = lowest buffer page
        c     tmp0,tmp1             ; Text pages above the base?
        jle   edb.clear.sams.free.bounds
                                    ; No - hipage is at the base page
        inc   tmp1
        mov   tmp1,@parm1           ; Start = base+1
        mov   @edb.sams.hipage,tmp0
        dec   tmp1
        s     tmp1,tmp0             ; tmp0 = hipage - base = page count
        mov   tmp0,@parm2
        bl    @sams.pool.free       ; \ i  @parm1 = start page
                                    ; /    i  @parm2 = page count
        ;------------------------------------------------------
        ; Reset the resident bounds: the bump is unbounded
        ; above the (now empty) buffer up to the pool end -
        ; the single-file model; once multi-file runs are live,
        ; fm.newfile's Q4 path rebuilds the bound from the run
        ; table instead (a stale >f3 would let the bump grow
        ; into another file's run).
        ;------------------------------------------------------
edb.clear.sams.free.bounds:
        ;------------------------------------------------------
        ; Return the index run above its base page too (bank 8
        ; helper): the run shrinks to ixlen = 1, mirroring the
        ; boot seed - the rebuild reproduces it exactly. Runs
        ; on both paths (text freed above, or hipage already at
        ; the base).
        ;------------------------------------------------------
        bl    @edb.file.ixfree
        bl    @edb.file.reseed         ; Reset the slot's FCB to a clean New file
        li    tmp1,sams.pool.last
        mov   tmp1,@edb.block.end
        li    tmp1,sams.tx.base
        mov   tmp1,@idx.run.end
        ;------------------------------------------------------
        ; Reset boundaries and current SAMS page
        ;------------------------------------------------------
edb.clear.sams.reset:
        mov   @edb.sams.lopage,tmp0 ; \
        mov   tmp0,@edb.sams.page   ; | Boundaries
        mov   tmp0,@edb.sams.hipage ; / 

        mov   @edb.top.ptr,tmp1
        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address

        mov   @edb.sams.hipage,@tv.sams.c000
                                    ; Sync SAMS window. Important!      
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------      
edb.clear.sams.exit:
        .popregs 3                  ; Pop registers and return to caller        
