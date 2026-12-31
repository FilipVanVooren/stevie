* FILE......: fm.loadfile.asm
* Purpose...: File Manager - Load file into editor buffer

***************************************************************
* fm.loadfile
* Load file into editor buffer
***************************************************************
* bl  @fm.loadfile
*--------------------------------------------------------------
* INPUT
* parm1  = Pointer to length-prefixed string containing both 
*          device and filename
*--------------------------------------------------------------- 
* OUTPUT
* outparm1 = 0 on success; >FFFF if the file was already open
*            (its slot is activated, no load); >FFFE if the
*            table/pool is full (the message is shown by
*            edb.file.prepare). Callers treat all three as "done"
*            (none reads the flag - the dirty gates that used to
*            live here moved to edb.file.prepare's slot logic).
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Whether the loaded file is protected against edits is the AUTOLOCK
* option of the settings file (@edb.autolock).
* Targeted variant: fm.loadfile.slot (end of file) loads into a
* SPECIFIC buffer - WIP-open-into-buffer.md §4/§7 stage 1.
********|*****|*********************|**************************
fm.loadfile:
        .pushregs 2                 ; Push return address and registers on stack
        .pushparms 8                ; Push parameters p1-p8 on stack
        ;-------------------------------------------------------
        ; Prepare the target slot (bank 8): dedupe (already open
        ; -> that slot is activated, skip the load), Q4 slot
        ; reuse, run alloc, fresh editor - the outgoing buffer's
        ; edits are preserved in its slot, so a dirty buffer no
        ; longer blocks the open. >fffe (table/pool full): the
        ; message is shown by prepare. >ffff: switched. Both exit
        ; without loading.
        ;-------------------------------------------------------
        ; prepare's target-slot contract (WIP §15): @parm2 = >ffff
        ; - no target, the normal open flow. fm.loadfile's callers
        ; leave @parm2 undefined, so set it explicitly.
        ;-------------------------------------------------------
        li    tmp0,>ffff
        mov   tmp0,@parm2
fm.loadfile.target
        ;------------------------------------------------------
        ; The shared body continues here: @parm2 carries the
        ; target request (>ffff = the normal flow). The
        ; fm.loadfile.slot entry branches in past the force
        ; above (Shape A, WIP-open-into-buffer.md §4).
        ;------------------------------------------------------
        bl    @edb.file.prepare
        mov   @outparm1,tmp1
        ; Sentinel test by EQUALITY, not ordering: the fffe/ffff family
        ; straddles the signed boundary (>fffe = -2 signed), and an
        ; ordering jump against such a literal misroutes small slot
        ; indices (measured live: slot 0 fell into noLoad and the open
        ; silently did nothing). Equality is signedness-immune; the far
        ; hop is an unconditional b @ form (J-forms are short-range
        ; only - house discipline).
        ci    tmp1,>fffe
        jeq   fm.loadfile.preskip
        li    tmp0,>ffff
        c     tmp1,tmp0
        jeq   fm.loadfile.preskip
        b     @fm.loadfile.prepared
fm.loadfile.preskip:
        b     @fm.loadfile.noLoad
fm.loadfile.prepared:
        ; Switched (>ffff) or failed (>fffe) went to noLoad above; a
        ; fresh slot continues here.
        ;-------------------------------------------------------
        ; Clear VDP screen buffer
        ;-------------------------------------------------------
        mov   @fb.scrrows.max,tmp1
        mpy   @fb.colsline,tmp1     ; columns per line * rows on screen
                                    ; 16 bit part is in tmp2!
        bl    @scroff               ; Turn off screen

        li    tmp0,vdp.fb.toprow.sit
                                    ; VDP target address (2nd row on screen!)
        li    tmp1,32               ; Character to fill
        bl    @xfilv                ; Fill VDP memory
                                    ; \ i  tmp0 = VDP target address
                                    ; | i  tmp1 = Byte to fill
                                    ; / i  tmp2 = Bytes to copy
        ;-------------------------------------------------------
        ; Reload colorscheme
        ;-------------------------------------------------------
        dect  stack
        mov   @parm1,*stack         ; Push @parm1
        dect  stack
        mov   @parm2,*stack         ; Push @parm2
        dect  stack
        mov   @parm3,*stack         ; Push @parm3

        seto  @parm1                ; \ Do not turn screen off while reloading
                                    ; / color scheme

        seto  @parm2                ; Skip marked lines colorization
        clr   @parm3                ; Colorize all panes

        clr   @tv.error.visible     ; No error message/pane

        bl    @pane.colorscheme.load
                                    ; Reload color scheme
                                    ; \ i  @parm1 = Skip screen off if >FFFF
                                    ; | i  @parm2 = Skip colorizing marked lines
                                    ; |             if >FFFF                                    
                                    ; | i  @parm3 = Only colorize CMDB pane 
                                    ; /             if >FFFF


        mov   *stack+,@parm3        ; Pop @parm3
        mov   *stack+,@parm2        ; Pop @parm2
        mov   *stack+,@parm1        ; Pop @parm1
        ;-------------------------------------------------------
        ; Change filename
        ;-------------------------------------------------------
        mov   @parm1,tmp0           ; Source address
        li    tmp1,edb.filename     ; Target address
        li    tmp2,80               ; Number of bytes to copy
        mov   tmp1,@edb.filename.ptr
                                    ; Set filename

        bl    @xpym2m               ; tmp0 = Memory source address
                                    ; tmp1 = Memory target address
                                    ; tmp2 = Number of bytes to copy        
        ;-------------------------------------------------------
        ; Read DV80 file and display
        ;-------------------------------------------------------
        li    tmp0,fm.loadsave.cb.indicator1
        mov   tmp0,@parm2           ; Register callback 1

        li    tmp0,fm.loadsave.cb.indicator2
        mov   tmp0,@parm3           ; Register callback 2

        li    tmp0,fm.loadsave.cb.indicator3
        mov   tmp0,@parm4           ; Register callback 3

        li    tmp0,fm.loadsave.cb.fioerr
        mov   tmp0,@parm5           ; Register callback 4

        li    tmp0,fm.load.cb.memfull
        mov   tmp0,@parm6           ; Register callback 5

        seto  @fh.line              ; Loading new file
        li    tmp0,id.file.loadfile
        mov   tmp0,@fh.workmode     ; Work mode 

        bl    @fh.file.read.edb     ; Read file into editor buffer
                                    ; \ i  @parm1 = Pointer to length prefixed 
                                    ; |             file descriptor
                                    ; | i  @parm2 = Pointer to callback
                                    ; |             "Before Open file"
                                    ; | i  @parm3 = Pointer to callback
                                    ; |             "Read line from file"
                                    ; | i  @parm4 = Pointer to callback
                                    ; |             "Close file"
                                    ; | i  @parm5 = Pointer to callback 
                                    ; |             "File I/O error"
                                    ; | i  @parm6 = Pointer to callback
                                    ; |             "Memory full error"
                                    ; | i  @fh.line = Line number to insert file at or >FFFF
                                    ; | i  @fh.workmode = Work mode (used in callbacks)
                                    ; /                         

        ;------------------------------------------------------
        ; Orphan rollback + GC Phase-2 trigger (repair-and-retry
        ; on failure, the policy Phase-0 locked - eager thresholds
        ; were proven unsound, failures measured at freecnt
        ; 161-185): @fh.temp3 = >ffff means the loader released
        ; the prepared slot after a failed attempt - the resident
        ; buffer is now the SUCCESSOR, not a loaded file.
        ;
        ; Pool-side deaths only get the repair: @fh.pabstat == 0
        ; identifies them (the memfull producers die BEFORE the
        ; next record read, so the last DSR status is still the
        ; cleared/success one; an I/O-error death carries its
        ; nonzero error code - compaction cannot fix a device
        ; problem, so those keep the historical exit). The FCTN-4
        ; interrupt never sets the marker (the loader's rollback
        ; gate excludes it), so it lands on the loaded path
        ; untouched.
        ;
        ; On a pool-side death: ONE compaction pass (bank 9,
        ; entry slot 16), and only if it reports success, ONE
        ; re-prepare + re-load into the compacted pool. TERMINATION
        ; IS STRUCTURAL, NOT LATCHED (C3/O3 ruling): the attempt-2
        ; verdict re-enters this same check, consumes the second
        ; marker and forces the honest giveup exit - there is no
        ; backward edge, so the retry cannot recur and no suppression
        ; flag persists; once the reopen-after-failed-load firmware
        ; defect is fixed elsewhere, retries succeed here with no
        ; code change. The terminal message is the loader's own:
        ; whichever callback fired inside attempt 2 already painted
        ; it (on the defect-present path that is the fioerr family,
        ; "Failed loading file" + the true DSR code); a retry whose
        ; prepare fails shows prepare's own message via noLoad.
        ;
        ; The post-load block below stamps the resident as the
        ; just-loaded file (dirty/locked/filetype) - it must NOT
        ; run against the successor, hence the marker gate.
        ;------------------------------------------------------
fm.loadfile.afterload:
        mov   @fh.temp3,tmp0
        ci    tmp0,>ffff
        jne   fm.loadfile.loaded
        clr   @fh.temp3               ; consume the marker
        b     @fm.loadfile.rollback   ; the repair-and-retry lives past the
                                      ; noLoad block: keeping it out of the
                                      ; window between here and noLoad preserves
                                      ; the J-form ranges of the whole head
fm.loadfile.loaded:
        clr   @edb.dirty            ; Editor buffer content replaced, not
                                    ; longer dirty.

        mov   @edb.autolock,tmp0    ; AUTOLOCK on? Then lock the new buffer
        ci    tmp0,0                ; to prevent accidental changes (CI tests
        jeq   fm.loadfile.nolock    ; it, MOV reports the old destination)
        seto  @edb.locked           ; Set editor locked flag
        jmp   fm.loadfile.autolock
fm.loadfile.nolock:
        clr   @edb.locked           ; Off, the loaded file stays editable
fm.loadfile.autolock:

        clr   @edb.autoinsert       ; Clear auto insert flag
                                    
        li    tmp0,txt.filetype.DV80                                     
        mov   tmp0,@edb.filetype.ptr
                                    ; Set filetype display string

        clr   @outparm1             ; Reset                                    
        b     @fm.loadfile.exit     ; Load complete - skip the noLoad block
*--------------------------------------------------------------
* noLoad: prepare returned >ffff (the file was already open and
* is now activated) or >fffe (table/pool full - prepare already
* reported it). The switched-in file still belongs at the front
* of the history, so record it; a failed open records nothing.
*--------------------------------------------------------------
fm.loadfile.noLoad:
        ci    tmp1,>ffff
        jne   fm.loadfile.exit      ; >fffe - failed, nothing to track
        bl    @cfg.hist.add         ; >ffff - @parm1 = filename descriptor
        ; The noLoad tail MUST NOT fall through into rollback: the repair
        ; block's contract is "reached ONLY from the marker gate". Measured
        ; (multifile re-open suite): the fall-through made EVERY dedupe
        ; re-open run a spuriously-gated compact pass (pabstat==0 on a
        ; healthy device) and then reload whatever @fh.fname.ptr last named
        ; - which cfg.hist.add's internal file ops repoint at the history
        ; file itself - painting a phantom DSK1.STEVHIST buffer over the
        ; activated slot and burning the open budget (the old "multifile
        ; timeouts tied to moved bank-2 stubs" ghost: same trigger-code
        ; presence, wrong attribution).
        b     @fm.loadfile.exit
*--------------------------------------------------------------
* rollback: the GC Phase-2 repair-and-retry (reached ONLY from the
* marker gate above - see its banner for the policy). It lives past
* noLoad so the head's short-range J-forms keep their reach; every
* far hop inside is an unconditional b @ form.
*--------------------------------------------------------------
fm.loadfile.rollback:
        mov   @fh.pabstat,tmp0        ; pool-side death? (see banner)
        ci    tmp0,0
        jeq   _rl1
        b     @fm.loadfile.giveup     ; I/O-error death: no repair
_rl1:
        ;------------------------------------------------------
        ; Transient bottom-row indicator for the synchronous pass
        ; (owner directive, live-hardware testing: the pass freezes
        ; the UI for its duration and owners read that as a hang).
        ; Paint BEFORE entering compact: VRAM holds the text while
        ; the CPU is busy - the edb.lock overlay idiom. busy.on is
        ; the established bottom-row busy channel (indicator1 uses
        ; it for "Loading file...."); the memfull/fioerr terminators
        ; erase this row and close with busy.off, so the success
        ; path lets attempt-2's indicator1 repaint over the text
        ; naturally, and every post-paint failure terminal either
        ; lands on one of those erasers or takes an explicit
        ; busy.off tail (_rlreject / rpskip). The paint lives ON
        ; the compact call edge inside the marker+pabstat gate:
        ; a path that skips compaction never reaches it, so the
        ; message can neither appear nor persist without a pass.
        ;------------------------------------------------------
        bl    @pane.botline.busy.on   ; Busy colour + clear the row
        dect  stack
        mov   @wyx,*stack             ; Save cursor position
        bl    @putat
              byte pane.botrow,0
              data txt.compacting     ; Display the indicator
        mov   *stack+,@wyx            ; Restore cursor position
        bl    @sams.gc.compact        ; i none; o @outparm1 = 1 moved / 0 refused
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   _rlreject               ; compaction could not complete: clear
                                      ; the indicator, then honest exit -
                                      ; attempt-1's message is on screen
        ;------------------------------------------------------
        ; Restore the message pane's TAT rows (red-residue fix).
        ; Attempt-1's memfull callback painted white-on-red (>00f6)
        ; per-cell attribute bytes over the pane rows (pane.errline.
        ; show -> drawcolor -> vdp.colors.line), and the prepare call
        ; in _rl3 below runs tv.reset -> errpane.init, which clears
        ; @tv.error.visible WITHOUT restoring them - every later
        ; painter writes CHARACTER cells only, so a retry that gets
        ; past the reopen defect would replace the glyphs while the
        ; red attributes stayed region-locally forever (the owner's
        ; red-residue report; wip-redresidue diagnostic REPORT.md).
        ; hide() is the established restore idiom - every other
        ; screen-taking flow calls it first (edk.fb.block,
        ; pane.cmdb.show): it repaints the pane rows with the
        ; fb/cmdb scheme colour, resets the pane state coherently,
        ; and adds no state (no latch). Placement: on the compact-
        ; success edge, BEFORE _rl3 - hide eats @parm1/@parm2 (its
        ; colour channel) and nothing is live in them here yet;
        ; _rl3 stages the descriptor fresh afterwards, and read.edb
        ; still receives its @parm1 contract intact. It also runs
        ; ahead of prepare's silent flag-clear, so no frame can ever
        ; observe visible==0 over red rows. The screen-clear/
        ; colorscheme ruling in rpretry below still stands - this is
        ; the narrow restore, not the attempt-1 head block. Side effect
        ; (disclosed): if the re-prepare then fails AFTER a successful
        ; compact (_rl3's rpskip path), the rows are restored there too -
        ; attempt-1's orphaned glyphs get overpainted by the full-height
        ; fb dump, landing on a clean editor instead of red-backed text.
        ; On the defect-present tree attempt-2's fioerr callback re-shows
        ; the pane, so the honest failure terminal is unchanged.
        ;------------------------------------------------------
        bl    @pane.errline.hide      ; Restore the pane rows' TAT
_rl3:
        ; The descriptor comes from @fh.fname.ptr: read.edb staged it from
        ; @parm1 at attempt-1 entry, and the ROLLBACK branch of the abort
        ; helper deliberately skips the name reset that would otherwise
        ; repoint it - so it still names the file being loaded. A RAM word,
        ; no frame-depth gambling (an earlier draft rode a stack slot whose
        ; *stack visibility at this depth proved nondeterministic).
        mov   @fh.fname.ptr,tmp1
        mov   tmp1,@parm1             ; the descriptor parm back (abort ate it)
        li    tmp0,>ffff
        mov   tmp0,@parm2             ; prepare's target channel: normal flow
        bl    @edb.file.prepare
        mov   @outparm1,tmp1
        ci    tmp1,>fffe
        jeq   fm.loadfile.rpskip
        li    tmp0,>ffff
        c     tmp1,tmp0
        jeq   fm.loadfile.rpskip
        b     @fm.loadfile.rpretry
fm.loadfile.rpskip:
        ; Re-prepare failed/switched AFTER a successful compact: the
        ; indicator must not outlive the pass. busy.off restores the
        ; row exactly like the memfull/fioerr terminators (blank +
        ; normal colours = the pre-paint state). tmp1 (the prepare
        ; verdict noLoad branches on) rides @parm3 across the calls -
        ; hchar/busy clobber tmp1-tmp3.
        mov   tmp1,@parm3
        bl    @pane.botline.busy.off
        mov   @parm3,tmp1
        b     @fm.loadfile.noLoad     ; switched/failed: existing handling
fm.loadfile.rpretry:
        ;---- re-stage the name + reload ----
        ; indicator1 cleared @fh.line during attempt 1 (its "new
        ; file" branch zeroes it), so the load-mode flag goes
        ; back explicitly - without it attempt 2 would run in
        ; insert mode. The screen-clear/colorscheme block of
        ; attempt 1 is NOT repeated: the rollback's activate
        ; already redrew the successor, indicator1/2 paint the
        ; loading view, and the action-level caller redraws on
        ; return (cosmetic nuance on a repair path, by ruling).
        mov   @parm1,tmp0             ; Source address
        li    tmp1,edb.filename       ; Target address
        li    tmp2,80                 ; Number of bytes to copy
        mov   tmp1,@edb.filename.ptr  ; Set filename
        bl    @xpym2m
        seto  @fh.line                ; Loading new file
        li    tmp0,id.file.loadfile
        mov   tmp0,@fh.workmode       ; Work mode
        ;---- re-register the callbacks ----
        ; read.edb takes its callbacks FROM THE PARM WORDS at entry
        ; (it copies parm2..parm6 into fh.callback1..5) - and the
        ; abort path ate the parm words as scratch. Without this
        ; block attempt 2 would run with stale/garbage pointers and
        ; fh.cbs.assert would (correctly) crash the machine. The
        ; registrations mirror attempt 1 verbatim.
        li    tmp0,fm.loadsave.cb.indicator1
        mov   tmp0,@parm2             ; Register callback 1

        li    tmp0,fm.loadsave.cb.indicator2
        mov   tmp0,@parm3             ; Register callback 2

        li    tmp0,fm.loadsave.cb.indicator3
        mov   tmp0,@parm4             ; Register callback 3

        li    tmp0,fm.loadsave.cb.fioerr
        mov   tmp0,@parm5             ; Register callback 4

        li    tmp0,fm.load.cb.memfull
        mov   tmp0,@parm6             ; Register callback 5

        bl    @fh.file.read.edb
        ;---- attempt-2 verdict: STRUCTURAL termination ----
        ; No loop, no latch word: a success falls to the loaded
        ; block; a second rollback exits honestly (its message is
        ; already on screen - the loader's own callback ran inside
        ; attempt 2). There is no backward edge, so the retry
        ; cannot recur.
        mov   @fh.temp3,tmp0
        ci    tmp0,>ffff
        jne   fm.loadfile.loaded
        clr   @fh.temp3               ; consume the marker
        b     @fm.loadfile.giveup
_rlreject:
        bl    @pane.botline.busy.off  ; Clear the indicator (the pass did
                                      ; not run to completion)
        b     @fm.loadfile.giveup     ; Honest exit - attempt-1's message on screen
fm.loadfile.giveup:
        clr   @outparm1               ; keep the documented output
        b     @fm.loadfile.exit       ; failed - done (message on screen)
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fm.loadfile.exit:
        .popparms 8                 ; Pop parameters p8-p1 from stack
        .popregs 2                  ; Pop registers and return to caller                

***************************************************************
* fm.loadfile.slot
* Load a file into a SPECIFIC editor buffer (target-slot load)
***************************************************************
*  bl  @fm.loadfile.slot      (bank 2 local; stage-2 callers
*                             outside bank 2 reach it via a stub)
*--------------------------------------------------------------
* INPUT
* parm1 = Pointer to length-prefixed device+filename string
*         (exactly as fm.loadfile)
* parm7 = Target SLOT index (0..limit-1), or >ffff for none.
*         Canonicalised here: anything outside that range drops
*         to >ffff (the normal open flow). This entry is OPT-IN:
*         a caller that does not mean a target calls fm.loadfile
*         instead - parm7 is never consulted there, so no
*         existing caller's stale parm7 can leak in (prepare's
*         0z alone would accept any word < limit as a real slot).
*--------------------------------------------------------------
* OUTPUT
* As fm.loadfile (outparm1: 0 loaded / >ffff switched / >fffe failed).
*--------------------------------------------------------------
* Register usage
* The same frame as fm.loadfile; only tmp0 beyond it.
*--------------------------------------------------------------
* Remarks
* WIP-open-into-buffer.md §4/§7 stage 1 - DORMANT: no caller yet
* (the stage-2 prompt dialog is the first). Shape A discipline
* (WIP-multi-file-buffer.md §15): the TWO frame instructions are
* the only duplication - the body is shared by branch at
* fm.loadfile.target, so the load algorithm exists once. The cap
* compare copies the proven cfg.fav.drop idiom (§15.2 bug 2: the
* S/CI sign flags do not drive JLE reliably here). On the target
* path edb.file.prepare claims THIS slot instead of allocating
* the first free one; the carve tail is slot-agnostic and the
* shared body loads into it (the outgoing buffer is snapshotted
* first - the multi-file promise, WIP §3.5).
********|*****|*********************|**************************
fm.loadfile.slot:
        .pushregs 2                 ; Same frame as fm.loadfile -
        .pushparms 8                ; the shared body pops it
        mov   @parm7,tmp0           ; The target request
        ci    tmp0,>ffff
        jeq   fm.loadfile.slot.set  ; Explicit "none": keep >ffff
        c     @edb.table.limit,tmp0 ; Is the slot past the cap? (the
        jle   fm.loadfile.slot.none ; cfg.fav drop idiom: slot >= limit)
        b     @fm.loadfile.slot.set
fm.loadfile.slot.none:
        li    tmp0,>ffff            ; Out of range -> normal flow
fm.loadfile.slot.set:
        mov   tmp0,@parm2           ; prepare's target channel
        b     @fm.loadfile.target   ; Shared body (b @ - distance
                                    ; is not known to fit)
*--------------------------------------------------------------
* Transient bottom-row string for the GC Phase-2 compaction pass
* (painted at _rl1 above; the file's last instruction is an
* unconditional branch, so this data is never executed). Local
* stri per the edb.lock/edb.unlock overlay-message precedent:
* the resident string segment (data.strings.asm) is full - its
* own footer warns strings get chopped off there.
*--------------------------------------------------------------
txt.compacting:
        stri "Compaction in progress..."
        even
