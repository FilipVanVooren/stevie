* FILE......: fm.callbacks.edb.asm
* Purpose...: File Manager - Callbacks for editor buffer file I/O

*---------------------------------------------------------------
* Callback function "Show loading indicator 1"
* Open file
*---------------------------------------------------------------
* INPUT
* @parm1 = Pointer to length-prefixed filname descriptor
*---------------------------------------------------------------
* Registered as pointer in @fh.callback1
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*---------------------------------------------------------------
fm.loadsave.cb.indicator1:
        .pushregs 1                 ; Push return address and registers on stack
        dect  stack        
        mov   @parm1,*stack         ; Push @parm1
        ;------------------------------------------------------
        ; Check if reading or writing file
        ;------------------------------------------------------
        mov   @fh.fopmode,tmp0      ; Check file operation mode
        ci    tmp0,fh.fopmode.readfile 
        jne   fm.loadsave.cb.indicator1.check.mode
                                    ; Not reading file, check other modes
        ;------------------------------------------------------
        ; Check if inserting into existing file or loading new
        ;------------------------------------------------------
        mov   @fh.line,tmp0
        ci    tmp0,>ffff            ; Loading file into clean editor buffer?
        jeq   fm.loadsave.cb.indicator1.newfile
                                    ; Yes, reset flags
        clr   @fh.temp1             ; Set flag "insert file"
        jmp   fm.loadsave.cb.indicator1.sams
        ;------------------------------------------------------
        ; Prepare flags
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.newfile:
        clr   @fh.line              ; New file 
        seto  @fh.temp1             ; Set flag "load file"
fm.loadsave.cb.indicator1.sams:        
        clr   @fh.temp2             ; Not used
        clr   @fh.temp3             ; Not used
        ;------------------------------------------------------
        ; Switch to highest SAMS page used by editor buffer
        ;------------------------------------------------------        
        mov   @edb.top.ptr,tmp0
        bl    @xsams.page.get       ; Get SAMS page
                                    ; \ i  tmp0  = Memory address
                                    ; | o  waux1 = SAMS page number
                                    ; / o  waux2 = Address of SAMS register
                                    
        mov   @edb.sams.hipage,tmp0 ; \
        mov   tmp0,@fh.sams.hipage  ; | Set current SAMS page to highest page 
                                    ; / used by Editor Buffer
  
        mov   tmp0,@tv.sams.c000    ; Sync SAMS window. Important!                                    
  
        mov   @edb.top.ptr,tmp1
        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address      
                                    ; / i  tmp1 = Memory address        
        ;------------------------------------------------------
        ; Check file operation mode
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.check.mode:        
        bl    @hchar
              byte 0,0,32,80        ; Remove any left-over junk on top line
              data eol    

        bl    @pane.botline.busy.on ; \ Put busy indicator on
                                    ; /

        mov   @fh.fopmode,tmp0      ; Check file operation mode
        ci    tmp0,fh.fopmode.writefile
        jeq   fm.loadsave.cb.indicator1.check.saving
                                    ; Saving file?

        ci    tmp0,fh.fopmode.readfile
        jeq   fm.loadsave.cb.indicator1.loading
                                    ; Loading file?
        ;------------------------------------------------------
        ; Check saving mode
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.check.saving:
        li    tmp0,id.file.savefile
        c     @fh.workmode,tmp0     ; Saving all of file
        jeq   fm.loadsave.cb.indicator1.savefile

        li    tmp0,id.file.saveblock
        c     @fh.workmode,tmp0     ; Saving code block M1-M2 ?
        jeq   fm.loadsave.cb.indicator1.saveblock

        li    tmp0,id.file.printfile
        c     @fh.workmode,tmp0     ; Printing all of file
        jeq   fm.loadsave.cb.indicator1.printfile

        li    tmp0,id.file.printblock
        c     @fh.workmode,tmp0     ; Printing code block M1-M2 ?
        jeq   fm.loadsave.cb.indicator1.printblock

        li    tmp0,id.file.clipblock
        c     @fh.workmode,tmp0     ; Saving block to clipboard ?
        jeq   fm.loadsave.cb.indicator1.clipblock

        ;------------------------------------------------------
        ; Unknown save mode. Stop here
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.panic:
        mov   r11,@>ffce            ; \ Save caller address        
        bl    @cpu.crash            ; / Crash and halt system                                    
        ;------------------------------------------------------
        ; Display Saving....
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.savefile:
        bl    @putat
              byte pane.botrow,0
              data txt.saving       ; Display "Saving...."
        jmp   fm.loadsave.cb.indicator1.filename
        ;------------------------------------------------------
        ; Display Saving block to file....
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.saveblock:        
        bl    @putat
              byte pane.botrow,0
              data txt.block.save   ; Display "Saving block...."

        jmp   fm.loadsave.cb.indicator1.exit
        ;------------------------------------------------------
        ; Display Printing....
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.printfile:
        bl    @putat
              byte pane.botrow,0
              data txt.printing    ; Display "Printing...."
        jmp   fm.loadsave.cb.indicator1.exit
        ;------------------------------------------------------
        ; Display Printing block....
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.printblock:
        bl    @putat
              byte pane.botrow,0
              data txt.block.print  ; Display "Printing block...."
        jmp   fm.loadsave.cb.indicator1.exit
        ;------------------------------------------------------
        ; Display Copying to clipboard....
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.clipblock:
        bl    @putat
              byte pane.botrow,0
              data txt.block.clip  ; Display "Copying to clipboard...."
        jmp   fm.loadsave.cb.indicator1.exit

        ;------------------------------------------------------
        ; Display Loading....
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.loading:        
        bl    @putat
              byte pane.botrow,0
              data txt.loading      ; Display "Loading file...."

        mov   @fh.temp1,tmp0
        ci    tmp0,>ffff
        jne   fm.loadsave.cb.indicator1.filename
                                    ; Skip if inserting file

        bl    @hchar
              byte 0,0,32,50
              data EOL              ; Clear filename
        ;------------------------------------------------------
        ; Display device/filename
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.filename:        
        bl    @at
              byte pane.botrow,11   ; Cursor YX position

        mov   @parm1,tmp1           ; Get pointer to file descriptor
        bl    @xutst0               ; Display device/filename  
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.loadsave.cb.indicator1.exit:
        mov   *stack+,@parm1        ; Pop @parm1
        .popregs 1                  ; Pop registers and return to caller                        


*---------------------------------------------------------------
* Callback function "Show loading indicator 2"
* Read line from file / Write line to file
*---------------------------------------------------------------
* Registered as pointer in @fh.callback2
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------- 
fm.loadsave.cb.indicator2:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Check if first page processed (speedup impression)
        ;------------------------------------------------------
fm.loadsave.cb.indicator2.loadsave:
        c     @fh.records,@fb.scrrows.max
        jne   fm.loadsave.cb.indicator2.kb
                                    ; Skip framebuffer refresh

        mov   @fh.fopmode,tmp0      ; Check file operation mode
        ci    tmp0,fh.fopmode.writefile
        jeq   fm.loadsave.cb.indicator2.topline
                                    ; Saving file

        mov   @fh.temp1,tmp0
        ci    tmp0,>ffff            ; Loading file in clean editor buffer?
        jne   fm.loadsave.cb.indicator2.topline
                                    ; No, inserting file

        clr   @parm1                ; Line to start with, "load" operation
        jmp   fm.loadsave.cb.indicator2.refresh        

fm.loadsave.cb.indicator2.topline:
        mov   @fb.topline,@parm1    ; Line to start with, other operations       
        ;------------------------------------------------------
        ; Refresh framebuffer if 1st page processed, runs once
        ;------------------------------------------------------     
fm.loadsave.cb.indicator2.refresh:
        bl    @fb.refresh           ; Refresh frame buffer
                                    ; \ i  @parm1 = Line to start with
                                    ; /

        bl    @fb.calc.scrrows      ; Calculate number of rows 
                                    ; \ i  @tv.ruler.visible = Ruler visible
                                    ; | i  @edb.special.file = Special file flag
                                    ; / i  @tv.error.visible = Error visible

        mov   @fb.scrrows,@parm1
        bl    @fb.vdpdump           ; Dump frame buffer to VDP SIT                                    
                                    ; \ i  @parm1 = number of lines to dump
                                    ; /  
        ;------------------------------------------------------
        ; Check if updated counters should be displayed
        ;------------------------------------------------------
fm.loadsave.cb.indicator2.kb:
        c     @fh.kilobytes,@fh.kilobytes.prev
        jeq   fm.loadsave.cb.indicator2.exit
        ;------------------------------------------------------
        ; Only show updated KB if loading/saving/printing file
        ;------------------------------------------------------
        li    tmp0,id.file.savefile
        c     @fh.workmode,tmp0        
        jle   fm.loadsave.cb.indicator2.kb.processed
                                    ; includes id.file.loadfile
                                    ; includes id.file.insertfile
                                    ; includes id.file.appendfile
                                    ; includes id.file.savefile

        li    tmp0,id.file.printfile
        c     @fh.workmode,tmp0        
        jeq   fm.loadsave.cb.indicator2.kb.processed

        li    tmp0,id.file.printblock
        c     @fh.workmode,tmp0        
        jeq   fm.loadsave.cb.indicator2.kb.processed

        jmp   fm.loadsave.cb.indicator2.exit
        ;------------------------------------------------------
        ; Display updated counters
        ;------------------------------------------------------
fm.loadsave.cb.indicator2.kb.processed:
        mov   @fh.kilobytes,@fh.kilobytes.prev
                                    ; Save for compare

        bl    @putnum
              byte 0,71             ; Show kilobytes processed
              data fh.kilobytes,rambuf,>3020

        bl    @putat
              byte 0,76
              data txt.kb           ; Show "kb" string

fm.loadsave.cb.indicator2.lines:
        bl    @putnum
              byte pane.botrow,72   ; Show lines processed
              data fh.records,rambuf,>3020
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.loadsave.cb.indicator2.exit:
        .popregs 0                  ; Pop registers and return to caller                        


*---------------------------------------------------------------
* Callback function "Show loading indicator 3"
* Close file
*---------------------------------------------------------------
* Registered as pointer in @fh.callback3
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------- 
fm.loadsave.cb.indicator3:
        .pushregs 3                 ; Push return address and registers on stack
        dect  stack
        mov   @parm1,*stack         ; Push @parm1            
        ;------------------------------------------------------
        ; Restore status line colors
        ;------------------------------------------------------
        bl    @pane.botline.busy.off  ; \ Put busyline indicator off
                                      ; /
        ;------------------------------------------------------
        ; Only show updated KB if loading/saving full file
        ;------------------------------------------------------
        li    tmp0,id.file.loadfile
        c     @fh.workmode,tmp0    
        jeq   fm.loadsave.cb.message

        li    tmp0,id.file.savefile
        c     @fh.workmode,tmp0        
        jne   fm.loadsave.cb.message

        bl    @putnum
              byte 0,71             ; Show kilobytes processed
              data fh.kilobytes,rambuf,>3020

        bl    @putat
              byte 0,76
              data txt.kb           ; Show "kb" string

        bl    @putnum
              byte pane.botrow,72   ; Show lines processed
              data edb.lines,rambuf,>3020
        ;-------------------------------------------------------
        ; Show message 
        ;------------------------------------------------------- 
fm.loadsave.cb.message:
        bl    @hchar
              byte 0,50,32,20       
              data EOL              ; Erase any previous message
              
        bl    @at
              byte 0,52             ; Position cursor
        ;-------------------------------------------------------
        ; Get pointer and display overlay message
        ;------------------------------------------------------- 
        mov   @fh.workmode,tmp0     ; Get work mode
        dec   tmp0                  ; Base 0 offset
        sla   tmp0,1                ; Each entry is a word
        mov   @fm.loadsave.cb.indicator3.data(tmp0),tmp1
                                    ; Get pointer to message

        bl    @xutst0               ; Display string
                                    ; \ i  tmp1 = Pointer to string
                                    ; / i  @wyx = Cursor position at
        ;-------------------------------------------------------
        ; Setup one shot task for removing overlay message
        ;-------------------------------------------------------          
        li    tmp0,pane.topline.oneshot.clearmsg
        mov   tmp0,@tv.task.oneshot 

        bl    @rsslot               ; \ Reset loop counter slot 3
              data 3                ; / for getting consistent delay              
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.loadsave.cb.indicator3.exit:
        mov   *stack+,@parm1        ; Pop @parm1
        ;------------------------------------------------------
        ; Track the file in the history (option HISTORY)
        ;------------------------------------------------------
* This callback only runs after the file was closed without an I/O
* error, so what is recorded here really is a file of the editor.
* Printing, clipboard and "save block" are no files the editor took
* over, they keep out of the history.
        mov   @fh.workmode,tmp0     ; Which operation completed?
        ci    tmp0,id.file.loadfile ; Below "load file"?
        jlt   fm.loadsave.cb.indicator3.rtn ; Yes, not a file to track
        ci    tmp0,id.file.savefile ; Load, insert, append or save?
        jgt   fm.loadsave.cb.indicator3.rtn ; No, printing, clipboard or block

        mov   @fh.fname.ptr,tmp1    ; Pointer to device and filename, where
                                    ; the file operation parked it
        mov   tmp1,@parm1           ; Pass it on to the history

        bl    @cfg.hist.add         ; Make the file the most recent entry
                                    ; \ i  @parm1 = Pointer to length-prefixed
                                    ; |            string with device & filename
                                    ; / o  none; does nothing when HISTORY is off
fm.loadsave.cb.indicator3.rtn:
        .popregs 3                  ; Pop registers and return to caller

                                           
        ;------------------------------------------------------
        ; Table with pointers for messages to display.
        ; (@fh.workmode used as index into table)
        ;------------------------------------------------------
fm.loadsave.cb.indicator3.data:
        data  txt.done.load         ; id.file.loadfile
        data  txt.done.insert       ; id.file.insertfile
        data  txt.done.append       ; id.file.appendfile
        data  txt.done.save         ; id.file.savefile
        data  txt.done.save         ; id.file.saveblock
        data  txt.done.clipboard    ; id.file.clipblock
        data  txt.done.print        ; id.file.printfile
        data  txt.done.print        ; id.file.printblock


*---------------------------------------------------------------
* Callback function "File I/O error handler"
* I/O error
*---------------------------------------------------------------
* Registered as pointer in @fh.callback4
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
*---------------------------------------------------------------
fm.loadsave.cb.fioerr:
        .pushregs 4                 ; Push return address and registers on stack
        dect  stack                          
        mov   @parm1,*stack         ; Push @parm1
        ;------------------------------------------------------
        ; Build I/O error message
        ;------------------------------------------------------
        bl    @hchar
              byte pane.botrow,0,32,80
              data EOL              ; Erase loading/saving indicator
        ;------------------------------------------------------
        ; Determine message to display
        ;------------------------------------------------------
        mov   @fh.workmode,tmp0
        ci    tmp0,id.file.printfile
        jeq   fm.loadsave.cb.fioerr.print
        ci    tmp0,id.file.printblock
        jeq   fm.loadsave.cb.fioerr.print
        ci    tmp0,id.file.savefile
        jeq   fm.loadsave.cb.fioerr.save
        ci    tmp0,id.file.saveblock
        jeq   fm.loadsave.cb.fioerr.save
        ci    tmp0,id.file.clipblock
        jeq   fm.loadsave.cb.fioerr.save
        ci    tmp0,id.file.deletefile
        jeq   fm.loadsave.cb.fioerr.delete
        ci    tmp0,id.file.interrupt
        jeq   fm.loadsave.cb.fioerr.interrupt
        ;------------------------------------------------------
        ; Failed loading file
        ;------------------------------------------------------
fm.loadsave.cb.fioerr.load:
        bl    @cpym2m               
              data txt.ioerr.load
              data tv.error.msg
              data 30               ; Error message

        clr   @edb.special.file     ; Handle as normal file.

        jmp   fm.loadsave.cb.fioerr.addmsg
        ;------------------------------------------------------        
        ; Failed saving file
        ;------------------------------------------------------
fm.loadsave.cb.fioerr.save:                
        bl    @cpym2m               
              data txt.ioerr.save
              data tv.error.msg
              data 30               ; Error message
        jmp   fm.loadsave.cb.fioerr.addmsg
        ;------------------------------------------------------        
        ; Failed printing file
        ;------------------------------------------------------
fm.loadsave.cb.fioerr.print:
        bl    @cpym2m               
              data txt.ioerr.print
              data tv.error.msg
              data 30               ; Error message
        jmp   fm.loadsave.cb.fioerr.addmsg
        ;------------------------------------------------------        
        ; Failed deleting file
        ;------------------------------------------------------
fm.loadsave.cb.fioerr.delete:
        bl    @cpym2m               
              data txt.ioerr.delete
              data tv.error.msg
              data 30               ; Error message
        ;------------------------------------------------------
        ; Add filename to error message
        ;------------------------------------------------------        
fm.loadsave.cb.fioerr.addmsg:
        mov   @fh.fname.ptr,tmp0
        movb  *tmp0,tmp2            ; Get length byte filename
        srl   tmp2,8                ; Right align

        movb  @tv.error.msg,tmp3    ; Get length byte error text
        srl   tmp3,8                ; Right align
        mov   tmp3,tmp4

        a     tmp2,tmp3             ; \ 
        sla   tmp3,8                ; | Calculate length of error message                     
        movb  tmp3,@tv.error.msg    ; / and write to length-prefix byte

        inc   tmp0                  ; RAM source address (skip length byte)

        li    tmp1,tv.error.msg     ; \ 
        a     tmp4,tmp1             ; | RAM destination address
        inc   tmp1                  ; /

        bl    @xpym2m               ; \ Copy CPU memory to CPU memory
                                    ; | i  tmp0 = ROM/RAM source
                                    ; | i  tmp1 = RAM destination
                                    ; / i  tmp2 = Bytes to copy        
        ;------------------------------------------------------
        ; Reset filename to "new file" (only when loading file)
        ;------------------------------------------------------
        mov   @fh.workmode,tmp0     ; Get working mode
        ci    tmp0,id.file.loadfile
        jne   fm.loadsave.cb.fioerr.errmsg
                                    ; Only when reading full file

        ; GC Phase-2: when the loader ROLLED BACK the failed attempt
        ; (@fh.temp3 = >ffff, set by the abort helper before this
        ; callback runs), the resident buffer is the SUCCESSOR, not
        ; the failed one - resetting ITS filename would mislabel a
        ; live buffer. The rollback owns identity restoration there.
        mov   @fh.temp3,tmp0
        ci    tmp0,>ffff
        jeq   fm.loadsave.cb.fioerr.errmsg
                                    ; rolled back: leave the name alone

        li    tmp0,txt.newfile      ; New file
        mov   tmp0,@edb.filename.ptr

        li    tmp0,txt.filetype.none
        mov   tmp0,@edb.filetype.ptr
                                    ; Empty filetype string
        ;------------------------------------------------------
        ; Display I/O error message
        ;------------------------------------------------------
fm.loadsave.cb.fioerr.errmsg:
        bl    @pane.errline.show    ; Show error line

        li    tmp0,id.file.interrupt ; \ Flag "keyboard interrupt" set?
        c     @fh.workmode,tmp0      ; /
        jeq   !                      ; Yes, skip error code display

        bl    @putnum               ; Convert unsigned number to string
              byte pane.botrow-1,12 ; \ i p0  = Cursor position
              data fh.pabstat       ; | i p1  = Pointer to 16bit unsigned number
              data rambuf           ; | i p2  = Pointer to 5 byte string buffer
              byte 48               ; | i p3H = Offset for ASCII digit 0
              byte 32               ; / i p3L = Char for replacing leading 0's

        bl    @putat                ; Display "I/O error code:"
              byte pane.botrow-1,0  ; \  i @wyx = Cursor position
              data txt.ioerr.code   ; /  i tmp1 = Pointer to length-prefixed string
        ;------------------------------------------------------
        ; Restore status line colors
        ;------------------------------------------------------      
!       bl    @pane.botline.busy.off  ; \ Put busyline indicator off
                                      ; /
        ;-------------------------------------------------------
        ; Setup one shot task for removing overlay message
        ;-------------------------------------------------------          
        li    tmp0,pane.topline.oneshot.clearmsg
        mov   tmp0,@tv.task.oneshot 

        bl    @rsslot               ; \ Reset loop counter slot 3
              data 3                ; / for getting consistent delay
        jmp   fm.loadsave.cb.fioerr.exit
        ;-------------------------------------------------------
        ; Display I/O interrupted message
        ;-------------------------------------------------------
fm.loadsave.cb.fioerr.interrupt:
        bl    @cpym2m               
              data txt.ioerr.break
              data tv.error.msg
              data 44               ; Error message
        jmp   fm.loadsave.cb.fioerr.errmsg
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.loadsave.cb.fioerr.exit:
        mov   *stack+,@parm1        ; Pop @parm1
        .popregs 4                  ; Pop registers and return to caller                                        


*---------------------------------------------------------------
* Callback function "Memory full" error handler
* Memory full error
*---------------------------------------------------------------
* Registered as pointer in @fh.callback5
*--------------------------------------------------------------
* Register usage
* none
*---------------------------------------------------------------
fm.load.cb.memfull:
        dect  stack
        mov   r11,*stack            ; Save return address
        dect  stack                          
        mov   @parm1,*stack         ; Push @parm1
        ;------------------------------------------------------
        ; Prepare for error message
        ;------------------------------------------------------
        bl    @hchar
              byte pane.botrow,0,32,55
              data EOL              ; Erase loading indicator
        ;------------------------------------------------------
        ; Failed loading file
        ;------------------------------------------------------
        bl    @cpym2m               
              data txt.memfull.load
              data tv.error.msg
              data 46               ; Error message
        ;------------------------------------------------------
        ; Display memory full error message
        ;------------------------------------------------------
        bl    @pane.errline.show    ; Show error line

        ;------------------------------------------------------
        ; Restore status line colors
        ;------------------------------------------------------
        bl    @pane.botline.busy.off  ; \ Put busyline indicator off
                                      ; /
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.load.cb.memfull.exit:
        mov   *stack+,@parm1        ; Pop @parm1
        mov   *stack+,r11           ; Pop R11
        b     *r11                  ; Return to caller        
