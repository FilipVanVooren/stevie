* FILE......: idx.asm
* Purpose...: Index management

***************************************************************
*  Size of index page is 4K and allows indexing of 2048 lines
*  per page.
* 
*  Each index slot (word) has the format:
*    +-----+-----+
*    | MSB | LSB |   
*    +-----|-----+   LSB = Pointer offset 00-ff.
*                      
*  MSB = SAMS Page 40-ff
*        Allows addressing of up to 256 4K SAMS pages (1024 KB)
*    
*  LSB = Pointer offset in range 00-ff
*
*        To calculate pointer to line in Editor buffer:
*        Pointer address = edb.top + (LSB * 16)
*
*        Note that the editor buffer itself resides in own 4K memory range
*        starting at edb.top
*
*        All support routines must assure that length-prefixed string in
*        Editor buffer always start on a 16 byte boundary for being
*        accessible via index.
*
*
* The index starts at SAMS page >20 and can allocate up to page >3f 
* for a total of 32 pages (128 K). With that up to 65536 lines of text 
* can be addressed.
***************************************************************


***************************************************************
* idx.init
* Initialize index
***************************************************************
* bl @idx.init
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
idx.init:
        .pushregs 1                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Initialize
        ;------------------------------------------------------
        li    tmp0,idx.top
        mov   tmp0,@edb.index.ptr   ; Set pointer to index in editor structure

        mov   @tv.sams.b000,tmp0    
        mov   tmp0,@idx.sams.page   ; Set current SAMS page
        mov   tmp0,@idx.sams.lopage ; Set 1st SAMS page
        ;------------------------------------------------------
        ; Clear the index pages
        ;------------------------------------------------------
        ; The clearing itself lives in bank 6 (sams.idx.clear):
        ; it clears all 32 pages on the first call after
        ; power-on and only lopage..hipage+1 afterwards - the
        ; pages the previous buffer actually used. Clearing the
        ; full range on every load cost about a second per
        ; file open through the SAMS window. @idx.sams.hipage
        ; is left alone here: the helper reads it before
        ; resetting it. Bank 0 ROM has no room for the loop.
        ;
        ; The far jump returns to bank 7: idx.init is only ever
        ; called from tv.reset, which lives in bank 7.
        ;------------------------------------------------------
        li    tmp0,bank6.rom        ; \ Target: bank 6 clear helper
        li    tmp1,vec.25           ; | sams.idx.clear
        li    tmp2,bank7.rom        ; | Return to bank 7 (tv.reset)
        bl    @xrom.farjump         ; /
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
idx.init.exit:
        .popregs 1                  ; Pop registers and return to caller        


***************************************************************
* _idx.samspage.get
* Get SAMS page for index
***************************************************************
* bl @_idx.samspage.get
*--------------------------------------------------------------
* INPUT
* tmp0 = Line number
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Offset for index entry in index SAMS page
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
*  Remarks
*  Private, only to be called from inside idx module.
*  Activates SAMS page containing required index slot entry.
********|*****|*********************|**************************
_idx.samspage.get:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack
        mov   tmp0,*stack           ; Push tmp0        
        dect  stack
        mov   tmp1,*stack           ; Push tmp1
        dect  stack
        mov   tmp2,*stack           ; Push tmp2
        ;------------------------------------------------------
        ; Determine SAMS index page
        ;------------------------------------------------------
        mov   tmp0,tmp2             ; Line number
        clr   tmp1                  ; MSW (tmp1) = 0 / LSW (tmp2) = Line number
        li    tmp0,2048             ; Index entries in 4K SAMS page

        div   tmp0,tmp1             ; \ Divide 32 bit value by 2048
                                    ; | tmp1 = quotient  (SAMS page offset)
                                    ; / tmp2 = remainder

        sla   tmp2,1                ; line number * 2                                    
        mov   tmp2,@outparm1        ; Offset index entry

        a     @idx.sams.lopage,tmp1 ; Add SAMS page base
        c     tmp1,@idx.sams.page   ; Page already active?

        jeq   _idx.samspage.get.exit
                                    ; Yes, so exit
        ;------------------------------------------------------
        ; Activate SAMS index page
        ;------------------------------------------------------
        mov   tmp1,@idx.sams.page   ; Set current SAMS page
        mov   tmp1,@tv.sams.b000    ; Also keep SAMS window synced in Stevie
        mov   tmp1,tmp0             ; Destination SAMS page

        li    tmp1,>b000            ; Memory window for index page

        bl    @xsams.page.set       ; Switch to SAMS page
                                    ; \ i  tmp0 = SAMS page
                                    ; / i  tmp1 = Memory address
        ;------------------------------------------------------
        ; Check if new highest SAMS index page
        ;------------------------------------------------------
        c     tmp0,@idx.sams.hipage ; New highest page?        
        jle   _idx.samspage.get.exit 
                                    ; No, exit
        mov   tmp0,@idx.sams.hipage ; Yes, set highest SAMS index page        
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
_idx.samspage.get.exit:
        .popregs 2                  ; Pop registers and return to caller
