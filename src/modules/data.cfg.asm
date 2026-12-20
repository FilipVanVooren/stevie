* FILE......: data.cfg.asm
* Purpose...: Settings file "DSK1.STEVCFG" definitions

***************************************************************
* Device and filename of the settings file
*--------------------------------------------------------------
* The TI-99/4A operating system reserves "." as directory
* separator, so a filename cannot contain one and is limited to
* 8 characters.
********|*****|*********************|**************************
cfg.fname:
        stri  'DSK1.STEVCFG'
        even

***************************************************************
* Remark lines written on top of the settings file
********|*****|*********************|**************************
cfg.remarks:
        data  cfg.txt.rem1
        data  cfg.txt.rem2
        data  cfg.txt.rem3
        data  cfg.txt.rem4
        data  eol

cfg.txt.rem1   stri '# STEVIE SETTINGS FILE (STEVCFG)'
               even
cfg.txt.rem2   stri '# READ FROM DSK1 AT STARTUP, WRITTEN BY MENU "OPTIONS".'
               even
cfg.txt.rem3   stri '# A HASH SIGN STARTS A REMARK, BLANK LINES ARE IGNORED.'
               even
cfg.txt.rem4   stri '# UNKNOWN OPTIONS AND VALUES OUT OF RANGE ARE SKIPPED.'
               even

***************************************************************
* Settings table
*--------------------------------------------------------------
* Each entry is 5 words (see cfg.entry.size):
*
* key name           Pointer to length-prefixed key (uppercase)
* variable           Address holding the value of the option
* kind               cfg.kind.flag, .number, .string, .lineterm
* maximum            Highest accepted number (0 = no range check); a number
*                    below one is always rejected
* remark             Pointer to remark, >0000 for none; cfg.save puts it
*                    behind the value, or on the line above the key when the
*                    value is a device or filename and can be 60 characters
*
* Remark: xas99 rejects an operand list where a comma is followed
* by more than one blank, hence the entries are not column-aligned.
********|*****|*********************|**************************
cfg.settings:
        ;------------------------------------------------------
        ; Flags
        ;------------------------------------------------------
        data  cfg.key.autoinsert, edb.autoinsert, cfg.kind.flag
        data  0, cfg.rem.autoinsert         ; Open a new line on ENTER

        data  cfg.key.linelen, tv.show.linelen, cfg.kind.flag
        data  0, cfg.rem.linelen            ; Show length of current line

        data  cfg.key.clock, tv.clock.state, cfg.kind.flag
        data  0, cfg.rem.clock              ; Needs a PI.CLOCK device

        data  cfg.key.ruler, tv.ruler.visible, cfg.kind.flag
        data  0, cfg.rem.ruler              ; Show tab positions

        data  cfg.key.linenum, tv.linenum.visible, cfg.kind.flag
        data  0, cfg.rem.linenum            ; Show line numbers

        data  cfg.key.autounpack, tib.autounpk, cfg.kind.flag
        data  0, cfg.rem.autounpack         ; Uncrunch TI Basic program

        data  cfg.key.autolock, edb.autolock, cfg.kind.flag
        data  0, cfg.rem.autolock           ; Lock the editor after loading

        data  cfg.key.history, cfg.hist.enabled, cfg.kind.flag
        data  0, cfg.rem.history            ; Track the last files used

        data  cfg.key.resume, cfg.hist.resume, cfg.kind.flag
        data  0, cfg.rem.resume             ; Load the most recent file at startup

        data  cfg.key.preview, pv.on, cfg.kind.flag
        data  0, cfg.rem.preview            ; Show a file preview in the catalog browser
        ;------------------------------------------------------
        ; Numbers
        ;------------------------------------------------------
        data  cfg.key.font, tv.fontidx, cfg.kind.number
        data  2, cfg.rem.font               ; Font 1-2 (dialog "Font")

        data  cfg.key.colorscheme, tv.colorscheme, cfg.kind.number
        data  tv.colorscheme.entries, cfg.rem.colorscheme
                                            ; Color scheme 1-12 (^Z shows it)

        data  cfg.key.files, edb.table.limit, cfg.kind.number
        data  edb.table.max, cfg.rem.files  ; Files open at once 1-15
        ;------------------------------------------------------
        ; Line termination
        ;------------------------------------------------------
        data  cfg.key.lineterm, tv.lineterm, cfg.kind.lineterm
        data  0, cfg.rem.lineterm           ; ASCII code of terminator
        ;------------------------------------------------------
        ; Strings
        ;------------------------------------------------------
        data  cfg.key.device, tv.devpath, cfg.kind.string
        data  0, cfg.rem.device             ; Default device in dialogs

        data  cfg.key.clipboard, tv.clip.fname, cfg.kind.string
        data  0, cfg.rem.clipboard          ; Prefix of clipboard file

        data  cfg.key.printer, tv.printer.fname, cfg.kind.string
        data  0, cfg.rem.printer            ; Device used when printing

        data  cfg.key.histfile, cfg.hist.fname, cfg.kind.string
        data  0, cfg.rem.histfile           ; File holding the history

        data  cfg.key.favorites, cfg.fav.fname, cfg.kind.string
        data  0, cfg.rem.favorites          ; File holding the favorites
        ;------------------------------------------------------
        ; End of table
        ;------------------------------------------------------
        data  eol

*--------------------------------------------------------------
* Keys as written to and read from the settings file
*--------------------------------------------------------------
cfg.key.autoinsert   stri 'AUTOINSERT'
                     even
cfg.key.linelen      stri 'LINELEN'
                     even
cfg.key.clock        stri 'CLOCK'
                     even
cfg.key.ruler        stri 'RULER'
                     even
cfg.key.linenum      stri 'LINENUM'
                     even
cfg.key.autounpack   stri 'AUTOUNPACK'
                     even
cfg.key.autolock     stri 'AUTOLOCK'
                     even
cfg.key.font         stri 'FONT'
                     even
cfg.key.colorscheme  stri 'COLORSCHEME'
                     even
cfg.key.files        stri 'FILES'
                     even
cfg.key.lineterm     stri 'LINETERM'
                     even
cfg.key.device       stri 'DEVICE'
                     even
cfg.key.clipboard    stri 'CLIPBOARD'
                     even
cfg.key.printer      stri 'PRINTER'
                     even
cfg.key.history      stri 'HISTORY'
                     even
cfg.key.resume       stri 'RESUME'
                     even
cfg.key.preview      stri 'PREVIEW'
                     even
cfg.key.histfile     stri 'HISTFILE'
                     even
cfg.key.favorites    stri 'FAVORITES'
                     even
*--------------------------------------------------------------
* Remarks as written to the settings file
*--------------------------------------------------------------
cfg.rem.autoinsert   stri 'OPEN A NEW LINE ON ENTER'
                     even
cfg.rem.linelen      stri 'SHOW LENGTH OF CURRENT LINE'
                     even
cfg.rem.clock        stri 'NEEDS A PI.CLOCK DEVICE'
                     even
cfg.rem.ruler        stri 'SHOW TAB POSITIONS ABOVE THE CURSOR'
                     even
cfg.rem.linenum      stri 'SHOW LINE NUMBERS IN THE EDITOR'
                     even
cfg.rem.autounpack   stri 'UNCRUNCH TI BASIC PROGRAM WHEN RETURNING'
                     even
cfg.rem.autolock     stri 'LOCK THE EDITOR AFTER A FILE IS LOADED'
                     even
cfg.rem.font         stri 'FONT 1-2'
                     even
cfg.rem.colorscheme  stri 'COLOR SCHEME 1-12, SAME NUMBER AS ^Z SHOWS'
                     even
cfg.rem.files        stri 'NUMBER OF FILES OPEN AT ONCE, 1-15'
                     even
cfg.rem.lineterm     stri 'ASCII CODE OF LINE TERMINATOR, OR OFF'
                     even
cfg.rem.device       stri 'DEFAULT DEVICE IN FILE DIALOGS'
                     even
cfg.rem.clipboard    stri 'DEVICE AND FILENAME PREFIX OF CLIPBOARD'
                     even
cfg.rem.printer      stri 'DEVICE OR FILENAME USED WHEN PRINTING'
                     even
cfg.rem.history      stri 'REMEMBER THE LAST 10 FILES LOADED OR SAVED'
                     even
cfg.rem.resume       stri 'LOAD THE MOST RECENT FILE AT STARTUP'
                     even
cfg.rem.preview      stri 'SHOW FILE PREVIEW IN THE CATALOG BROWSER'
                     even
cfg.rem.histfile     stri 'FILE THAT HOLDS THE HISTORY, DEFAULT DSK1.STEVHIST'
                     even
cfg.rem.favorites    stri 'FILE THAT HOLDS THE FAVORITES, DEFAULT DSK1.STEVFAVS'
                     even

*--------------------------------------------------------------
* Values and literals used while reading/writing the file
*--------------------------------------------------------------
cfg.txt.on           stri 'ON'
                     even
cfg.txt.off          stri 'OFF'
                     even
cfg.txt.one          stri '1'
                     even
cfg.txt.zero         stri '0'
                     even
cfg.text.equal       stri '= '
                     even
cfg.text.hash        stri '# '   ; Remark separator, in column 1 for a remark
                     even        ; of its own, at cfg.rem.width behind a value

cfg.text.pad:
        text    '                                '  ; Padding blanks, at least
        even                    ; cfg.rem.width of them

*--------------------------------------------------------------
* File history
*--------------------------------------------------------------
* The list itself lives in RAM (see cfg.hist.struct); this is the
* default name of the file it is mirrored in, and the remark that
* explains the file to whoever opens it in an editor.
*--------------------------------------------------------------
cfg.hist.default     stri 'DSK1.STEVHIST'
                     even
*--------------------------------------------------------------
* Remarks written on top of the history file
*--------------------------------------------------------------
cfg.hist.remarks:
        data  cfg.hist.header1
        data  cfg.hist.header2
        data  eol

cfg.hist.header1   stri '# STEVIE FILE HISTORY - THE LAST FILES LOADED OR SAVED'
                     even
cfg.hist.header2   stri '# MOST RECENT FIRST; A HASH SIGN STARTS A REMARK LINE'
                     even
