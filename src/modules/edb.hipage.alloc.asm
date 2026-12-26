* FILE......: edb.hipage.alloc.asm
* Purpose...: Editor buffer utilities


***************************************************************
* edb.hipage.alloc
* Check and increase highest SAMS page of editor buffer
***************************************************************
*  bl   @edb.hipage.alloc
*--------------------------------------------------------------
* INPUT
* @edb.next_free.ptr = Pointer to next free line
*--------------------------------------------------------------
* OUTPUT
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
********|*****|*********************|**************************
edb.hipage.alloc:
        .pushregs 1                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; 1a. Check if highest SAMS page needs to be increased
        ;------------------------------------------------------
edb.hipage.alloc.check_setpage:
        mov   @edb.next_free.ptr,tmp0
                                    ;--------------------------
                                    ; Check for page overflow
                                    ;--------------------------
        andi  tmp0,>0fff            ; Get rid of highest nibble
        ai    tmp0,82               ; Assume line of 80 chars (+2 bytes prefix)
        ci    tmp0,>1000 - 16       ; 4K boundary reached?
        jlt   edb.hipage.alloc.setpage
                                    ; Not yet, don't increase SAMS page
        ;------------------------------------------------------
        ; 1b. Increase highest SAMS page (copy-on-write!)
        ;------------------------------------------------------
        inc   @edb.sams.hipage      ; Set highest SAMS page
        ;------------------------------------------------------
        ; M1 step 3/4B: bound the resident bump. The buffer must
        ; never grow into the TI-Basic dump region (>f3->ff,
        ; reserved in M1 step 1) nor into pages another open file
        ; owns. edb.block.end carries the bound: the first pool
        ; page marked above the active file's saved text top
        ; (another file's run), or the pool end when nothing is
        ; marked above - _edb.file.rebuild computes it on every
        ; activate/prepare; sams.pool.init and edb.clear.sams
        ; seed the pool end. Single-file the bound is the pool
        ; end, so behaviour is unchanged. The C workspace form
        ; is the same 4 bytes as the CI immediate it replaces -
        ; the resident segment sits at its 8K bin limit and
        ; cannot grow. Exhaustion takes the crash path below -
        ; today's behavior for a pathological buffer. The check
        ; sits before any BL in this call, so r11 still holds
        ; the caller address the crash path saves.
        ;------------------------------------------------------
        mov   @edb.sams.hipage,tmp0
        c     tmp0,@edb.block.end   ; Grew past the block's end?
        jhe   edb.hipage.alloc.crash
        mov   @edb.top.ptr,@edb.next_free.ptr
                                    ; Start at top of SAMS page again
        ;------------------------------------------------------
        ; 1c. Switch to SAMS page and exit
        ;------------------------------------------------------
edb.hipage.alloc.setpage:
        mov   @edb.sams.hipage,tmp0
        mov   @edb.top.ptr,tmp1
        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address

        jmp   edb.hipage.alloc.exit
        ;------------------------------------------------------
        ; Check failed, crash CPU!
        ;------------------------------------------------------
edb.hipage.alloc.crash:
        mov   r11,@>ffce            ; \ Save caller address
        bl    @cpu.crash            ; / Crash and halt system
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.hipage.alloc.exit:
        .popregs 1                  ; Pop registers and return to caller        
