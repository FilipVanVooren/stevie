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
        ; Return the pool-managed pages (>41..hipage) to the SAMS
        ; page pool (bank 6, sams.pool.asm). Page >40 is the
        ; buffer's fixed base page and stays with the buffer - the
        ; reset below restarts at lopage. The pool coalesces the
        ; prefix back into its free run, so the next allocations
        ; reuse the pages.
        ;------------------------------------------------------
edb.clear.sams.free:
        mov   @edb.sams.hipage,tmp0
        ci    tmp0,sams.pool.base   ; Pages >41 allocated?
        jlt   edb.clear.sams.reset  ; No - hipage is at the base page
        li    tmp1,sams.pool.base
        mov   tmp1,@parm1           ; Start = >41
        li    tmp1,sams.pool.base
        dec   tmp1                  ; >40
        s     tmp1,tmp0             ; tmp0 = hipage - >40 = page count
        mov   tmp0,@parm2
        bl    @sams.pool.free       ; \ i  @parm1 = start page
                                    ; /    i  @parm2 = page count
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
