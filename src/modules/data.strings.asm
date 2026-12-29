* FILE......: data.strings.asm
* Purpose...: RAM shared strings

***************************************************************
*                       Strings
***************************************************************
txt.slash          stri '/'
                   even
txt.loading        stri 'Loading...'
                   even
txt.saving         stri 'Saving....'
                   even
txt.printing       stri 'Printing....'
                   even
txt.searching      stri 'Searching...'
                   even
txt.deleting       stri 'Deleting file...'
                   even                   
txt.block.del      stri 'Deleting block....'
                   even
txt.block.copy     stri 'Copying block....'
                   even
txt.block.move     stri 'Moving block....'
                   even
txt.block.save     stri 'Saving block....'
                   even
txt.block.clip     stri 'Copying to clipboard....'
                   even
txt.block.print    stri 'Printing block...'
                   even
txt.clearmem       stri 'Clearing memory...'
                   even
txt.readdir        stri 'Reading catalog...'                   
                   even
txt.done.load      stri 'Load done'
                   even
txt.done.insert    stri 'Insert done'
                   even
txt.done.append    stri 'Append done'
                   even
txt.done.save      stri 'Save done'
                   even
txt.done.copy      stri 'Copy done'
                   even
txt.done.print     stri 'Print done'
                   even
txt.done.delete    stri 'File deleted'
                   even
txt.done.clipboard stri 'Clipboard saved'
                   even
txt.done.clipdev   stri 'Clipboard set'
                   even
txt.nodisk         stri 'No Device/Disk/Path'
                   even
txt.uncrunching    stri 'Uncrunching TI Basic line....'
                   even
txt.kb             stri 'kb'
                   even
txt.lines          stri 'Lines'
                   even
txt.newfile        stri '[New file]'
                   even
txt.tib1           stri '[TI Basic #1]'
                   even
txt.tib2           stri '[TI Basic #2]'
                   even
txt.tib3           stri '[TI Basic #3]'
                   even
txt.filetype.dv80  stri 'DV80'
                   even
txt.m1             stri 'M1='
                   even
txt.m2             stri 'M2='
                   even
; The editor shortcut bars inherit the normal bar color in every scheme.
; A non-null, empty marker list still lets the shared painter fill the bar.
; '^K File Buffers' rides the two common variants (plain editor and TI
; Basic session); the search-match variants (defaultc/defaultd) already
; run out of room before the column-56 divider - the ^K binding stays
; live there, only the hint is absent (measured: defaultd ends at col 54,
; even a bare '^K' would touch the divider). In defaultb the hint trails
; 'F0-Basic#' so the session digit keeps its old column 27 slot right
; after the '#' (pane.botline draws it there after the junk clear).
txt.keys.default   stri 'F9-Menu  ^H-Help  ^K File Buffers'
col.keys.default   byte >ff
                   even
txt.keys.defaultb  stri 'F9-Menu  ^H-Help  F0-Basic#   ^K File Buffers'
col.keys.defaultb  equ col.keys.default
                   even
txt.keys.defaultc  stri 'F9-Menu  ^H-Help  ^,-Prev  ^.-Next  ^4-Done'
col.keys.defaultc  equ col.keys.default
                   even
txt.keys.defaultd  stri 'F9-Menu  ^H-Help  F0-Basic#   ^,-Prev  ^.-Next  ^4-Done'
col.keys.defaultd  equ col.keys.default
                   even
; Walking the matches to replace them has no panel of its own, so its
; keys borrow the bottom shortcut bar (see edk.act.cmdb.replace.enter).
txt.keys.replace.prompt stri 'F9 Done  ^R Replace  ^N Skip  ^A All'
col.keys.replace.prompt byte 0,2,9,2,21,2,30,2,>ff
                   even

txt.keys.block     stri 'F9 Exit  ^Copy  ^Move  ^Del  ^Save  ^Print  ^1-3 Clipb'
col.keys.block     byte 0,2,9,2,16,2,23,2,29,2,36,2,44,4,>ff
                   even
txt.keys.blocklock stri 'F9 Exit  ^Save  ^Print  ^1-3 Clipboard'
col.keys.blocklock byte 0,2,9,2,16,2,24,4,>ff
                   even

txt.keys.basic1    stri 'F9 Back  F5 AutoUnpack  SPACE Unpack program'
col.keys.basic1    byte 0,2,9,2,24,5,>ff
                   even
txt.alpha.down     data >020e,>0f00
txt.vertline       data >0110
txt.keymarker      byte 1,28
                   even
txt.ws1            stri ' '
                   even
txt.ws2            stri '  '
                   even
txt.ws4            stri '    '
                   even
txt.filetype.none  equ txt.ws4

txt.msg.tibasic    stri 'TI Basic mode active.'
                   even            
;--------------------------------------------------------------
; Strings for error line pane
;--------------------------------------------------------------
txt.ioerr.load     stri 'Failed loading file: '
                   even
txt.ioerr.save     stri 'Failed saving file: '
                   even
txt.ioerr.print    stri 'Failed printing to device: '
                   even
txt.ioerr.delete   stri 'Failed deleting file: '
                   even
txt.ioerr.clipboard stri 'Failed copying to clipboard: '
txt.io.nofile      stri 'No filename specified.'
                   even
txt.memfull.load   stri 'Index full.'
                   even
; Shown when the open-file table (edb.table.limit / STEVCFG FILES) is
; full - i.e. too many files are already open, NOT a SAMS/pool
; exhaustion (that keeps txt.memfull.load). Same 16-byte footprint as
; the txt.block.inside trim below, so the resident segment net size is
; unchanged (it butts against main at >3ea6 with no slack).
txt.err.toomany    stri 'Too many files.'
                   even
txt.err.openbuf    stri 'File is open in buffer #'
                   even
txt.bufs.free      stri '(free)'
                   even
; Buffer-list footer parts (M2.2) - RAM strings on purpose: the
; footer is built after the dialog pages are off (the rows' table
; window would clobber them), so 'SAMS free:' / 'pages' must live
; in RAM, not on the dialog pages. Fixed 21-char layout in rambuf:
; [21]['SAMS free: '[11]][count 4 right-aligned][' pages'] - see
; dialog.bufs.showfooter.
txt.bufs.fpre      stri 'SAMS free: '
                   even
txt.bufs.fpost     stri ' pages'
                   even
; Trimmed from 'Copy/Move target must be outside M1-M2 range' to free
; 16 bytes for txt.err.toomany above (resident string RAM is full). The
; block context makes "target" unambiguous; edb.block.copy copies it
; with a fixed 53-byte count into the 80-byte tv.error.msg and the error
; line is length-prefixed, so the shorter string just over-reads harmlessly.
txt.block.inside   stri 'Target must be outside M1-M2'
                   even
txt.ioerr.break    stri 'File operation aborted by user (break).'
                   even
txt.ioerr.code     stri 'I/O error code:'
                   even                
;--------------------------------------------------------------
; Strings for command buffer
;--------------------------------------------------------------
txt.cmdb.prompt    stri '>'
                   even
txt.colorscheme    stri 'Color scheme:'
                   even
;--------------------------------------------------------------
; Strings for command buffer
;--------------------------------------------------------------
txt.picker.icon1   byte 1,2
                   even
txt.picker.icon2   byte 1,3
                   even

; BE CAREFUL HERE. RAM MIGHT BE FULL AND STRINGS CHOPPED OFF. KEEP THEM SHORT.
