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
        ; sams.pool.asm): >41..hipage (the base page >40 stays
        ; with the buffer). Consecutive loads accumulate pages -
        ; this is the only place they are returned; the bitmap
        ; has no run list, so adjacent freed ranges simply become
        ; one longer zero stretch. The index range >20->3f stays
        ; statically reserved in 4A (seeded allocated, never
        ; freed - M0 semantics); per-file index runs arrive with
        ; 4B.
        ;------------------------------------------------------
edb.clear.sams.free:
        mov   @edb.sams.hipage,tmp0
        ci    tmp0,sams.tx.base     ; Text pages above the base?
        jle   edb.clear.sams.free.bounds
                                    ; No - hipage is at the base page
        li    tmp1,sams.tx.base
        inc   tmp1
        mov   tmp1,@parm1           ; Start = >41
        mov   @edb.sams.hipage,tmp0
        li    tmp1,sams.tx.base
        s     tmp1,tmp0             ; tmp0 = hipage - >40 = page count
        mov   tmp0,@parm2
        bl    @sams.pool.free       ; \ i  @parm1 = start page
                                    ; /    i  @parm2 = page count
        ;------------------------------------------------------
        ; Reset the resident bounds to the boot runs:
        ; text {>40,1}, index {>20,1}
        ;------------------------------------------------------
edb.clear.sams.free.bounds:
        li    tmp1,sams.tx.base + 1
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
