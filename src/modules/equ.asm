* FILE......: equ.asm
* Purpose...: The main equates file for Stevie editor


*===============================================================================
* Memory map
* ==========
*
* CARTRIDGE SPACE (6000-7fff)
*
*     Mem range   Bytes    BANK   Purpose
*     =========   =====    ====   ==================================
*     6000-603f      64       0   Cartridge header
*     6040-7fff    8128       0   SP2 library + Stevie library
*                                 relocated to RAM space
*     ..............................................................
*     6000-603f      64     1-7   Cartridge header
*     6040-7fef    7744     1-7   Stevie program code
*     7f00-7fff     384     1-7   Vector table (32 vectors)
*===============================================================================

;-------------------------------------------------------------------------------
; Stevie specific equates
;-------------------------------------------------------------------------------
fh.fopmode.none           equ  0        ; No file operation in progress
fh.fopmode.readfile       equ  1        ; Read file from disk to memory
fh.fopmode.writefile      equ  2        ; Save file from memory to disk
fh.fopmode.others         equ  3        ; Other file operation (delete,dir,...)
;
; Record length of the DIS/VAR 80 files Stevie reads and writes. It is written
; in byte 4 of the PAB header, so it is also the longest record a DSR is asked
; to transfer - a longer character count is an error on real hardware.
fh.rec.length             equ  80       ; Record length declared in the PAB
fh.line.size              equ  fh.rec.length + 2
                                        ; Room a record takes in the editor
                                        ; buffer: its bytes plus the word that
                                        ; holds the line length
fh.ea5.vdpbuf             equ  >0000    ; VRAM address for storing EA5 chunk
tv.colorize.reset         equ  >9900    ; Colorization off
tv.1timeonly              equ  254      ; One-time only flag indicator
tv.sams.maxpage           equ  256      ; Max SAMS pages supported

;-------------------------------------------------------------------------------
; Line number gutter
;-------------------------------------------------------------------------------
; The gutter reserves the leftmost columns of the editor pane for line
; numbers, right aligned in five digits plus a separating blank. The text
; of a row is dumped into the remaining columns; a cursor in the columns
; that fall off the right edge gets no cell (see vdp.cursor.tat.fb), and
; END stops at the last visible column. Lines wider than the text window
; are reached with the horizontal scroll keys, like the columns past
; column 80 are today.
linenum.width             equ  6        ; Gutter columns: 5 digits + blank

;-------------------------------------------------------------------------------
; Settings file "STEVIECFG" on DSK1
;-------------------------------------------------------------------------------
cfg.key.width             equ  13       ; Key column width in the settings file
cfg.value.col             equ  15       ; Column where values start (width + "= ")
cfg.rem.width             equ  25       ; Characters of "KEY = VALUE" written
                                        ; before a remark starts with "# "
cfg.string.max            equ  60       ; Longest string value accepted
cfg.line.max              equ  fh.rec.length
                                        ; Longest settings line built, which is
                                        ; the DIS/VAR 80 record it is written as
cfg.entry.size            equ  10       ; Bytes per entry in settings table
;---------------------------------------------------------------
; Kind of value stored by a settings table entry
;---------------------------------------------------------------
cfg.kind.flag             equ  0        ; Flag: ON/OFF (>ffff = on)
cfg.kind.number           equ  1        ; Unsigned decimal number
cfg.kind.string           equ  2        ; Length-prefixed string
cfg.kind.lineterm         equ  3        ; Line termination mode + character
;---------------------------------------------------------------
; Recent files - the last files that were loaded or saved
;---------------------------------------------------------------
cfg.hist.max              equ  10       ; Files kept in the history
cfg.hist.path.max         equ  60       ; Longest device and filename stored
cfg.hist.entry.size       equ  62       ; Bytes per entry (length byte + 60 + pad)
;-------------------------------------------------------------------------------
; Favorites - files and directories flagged by the user
;-------------------------------------------------------------------------------
cfg.fav.max               equ  20       ; Favorites kept in the list
cfg.fav.path.max          equ  60       ; Longest device and filename stored
cfg.fav.entry.size        equ  62       ; Bytes per entry (length byte + 60 + pad)
;---------------------------------------------------------------
; Characters compared in the settings file (byte in MSB)
;---------------------------------------------------------------
cfg.ch.hash               equ  >2300    ; '#'   Start of a remark
cfg.ch.space              equ  >2000    ; ' '   Padding character
cfg.ch.equal              equ  >3d00    ; '='   Separator key/value
cfg.ch.zero               equ  >3000    ; '0'
cfg.ch.nine               equ  >3900    ; '9'
;-------------------------------------------------------------------------------
; Stevie Dialog / Pane specific equates
;-------------------------------------------------------------------------------
pane.focus.fb             equ  0       ; Editor pane has focus
pane.focus.cmdb           equ  1       ; Command buffer pane has focus
tv.colorscheme.entries    equ 12       ; Entries in colorscheme table
;-------------------------------------------------------------------------------
;   Dialog ID's
;-------------------------------------------------------------------------------
id.dialog.open            equ  10      ; "Open file"
id.dialog.insert          equ  11      ; "Insert file"
id.dialog.append          equ  12      ; "Append file"
id.dialog.save            equ  13      ; "Save file"
id.dialog.saveblock       equ  14      ; "Save block to file"
id.dialog.delete          equ  15      ; "Delete file"
id.dialog.opt.clip        equ  20      ; "Configure clipboard"
id.dialog.cat             equ  25      ; "Catalog" - standalone dialog removed; ID retired, do not reuse
id.dialog.run             equ  30      ; "Run program file"
id.dialog.hist            equ  35      ; "Recent files" (symbol keeps the hist name)
id.dialog.fav             equ  36      ; "Favorites"
;-------------------------------------------------------------------------------
;   Dialog ID's > 30 means file catalog is unsupported
;-------------------------------------------------------------------------------
id.dialog.print           equ  40      ; "Print file"
id.dialog.printblock      equ  50      ; "Print block"
id.dialog.goto            equ  60      ; "Goto"
id.dialog.loadbuf         equ  61      ; "Load into buffer" - open-into-buffer prompt (WIP stage-2b)
id.dialog.find            equ  70      ; "Find"
id.dialog.replace         equ  71      ; "Replace" - text to replace
id.dialog.replace.with    equ  72      ; "Replace" - replacement text
id.dialog.cart.fg99       equ  80      ; "FinalGROM 99 Cartridge"
;-------------------------------------------------------------------------------
;   Dialog ID's >= 100 indicate that command prompt should be
;   hidden and no characters added to CMDB keyboard buffer.
;-------------------------------------------------------------------------------
id.dialog.main            equ  100     ; "Main Menu"
id.dialog.unsaved         equ  101     ; "Unsaved changes"
id.dialog.block           equ  102     ; "Block move/copy/delete/print/..."
id.dialog.clipboard       equ  103     ; "Copy clipboard to line ..."
id.dialog.help            equ  104     ; "About"
id.dialog.file            equ  105     ; "File"
id.dialog.cart.type       equ  106     ; "Cartridge Type"
id.dialog.basic           equ  107     ; "TI Basic"
id.dialog.opt             equ  108     ; "Options"
id.dialog.bufs            equ  109     ; "File Buffers" - the buffer-list switcher (no prompt: ENTER acts on the selected row)
id.dialog.font            equ  110     ; "Configure font"
id.dialog.shortcuts       equ  111     ; "Shortcuts"
id.dialog.replace.confirm equ  112     ; "Replace" - confirm each match
id.dialog.quit            equ  113     ; "Unsaved changes" - the quit confirm (WIP §17.5)
;-------------------------------------------------------------------------------
; Dialog list placement - the shared vertical geometry of every dialog
; that renders a list/table above the command pane. Golden reference:
; the File Buffers switcher (dialog.bufs.asm) - two rows of top margin,
; then the column header row, a rule under it, and the first list row
; below that. The Recent files / Favorites pickers (dialog.hist.asm)
; and the Load-into-buffer slot panel (dialog.loadbuf.panel.asm) place
; their content on these same rows (owner directive: the picker lists
; start where the File Buffers list starts).
;-------------------------------------------------------------------------------
dialog.list.head          equ  2       ; Column header row (two rows of margin above)
dialog.list.first         equ  4       ; First list row = head + 2 (header + rule)
;-------------------------------------------------------------------------------
; Suffix characters for clipboards
;-------------------------------------------------------------------------------
clip1                     equ  >3100   ; '1'
clip2                     equ  >3200   ; '2'
clip3                     equ  >3300   ; '3'
;-------------------------------------------------------------------------------
; Keyboard flags in Stevie
;-------------------------------------------------------------------------------
kbf.kbclear               equ  >0001   ;  Keyboard buffer cleared / @w$0001
;-------------------------------------------------------------------------------
; File work mode
;-------------------------------------------------------------------------------
id.file.loadfile          equ  1       ; Load file
id.file.insertfile        equ  2       ; Insert file
id.file.appendfile        equ  3       ; Append file
id.file.savefile          equ  4       ; Save file
id.file.saveblock         equ  5       ; Save block to file
id.file.clipblock         equ  6       ; Save block to clipboard
id.file.printfile         equ  7       ; Print file
id.file.printblock        equ  8       ; Print block
id.file.deletefile        equ  9       ; Delete file
id.file.interrupt         equ  >ffff   ; File operation interrupted
;-------------------------------------------------------------------------------
; Special file indicator
;-------------------------------------------------------------------------------
id.special.normal         equ  0       ; Normal file
id.special.readonly       equ  2       ; Read-only file
id.special.basic          equ  3       ; TI Basic program
;-------------------------------------------------------------------------------
; Stevie core 1 RAM                    @>a000-a0ff                   (256 bytes)
;-------------------------------------------------------------------------------
core1.top         equ  >a000           ; Structure begin
macvar1           equ  core1.top + 0   ; Macro temporary variable 1
macvar2           equ  core1.top + 2   ; Macro temporary variable 2
free3             equ  core1.top + 4   ; 
parm9             equ  core1.top + 6   ; Function parameter 9
parm8             equ  core1.top + 8   ; Function parameter 8
parm7             equ  core1.top + 10  ; Function parameter 7
parm6             equ  core1.top + 12  ; Function parameter 6
parm5             equ  core1.top + 14  ; Function parameter 5
parm4             equ  core1.top + 16  ; Function parameter 4
parm3             equ  core1.top + 18  ; Function parameter 3
parm2             equ  core1.top + 20  ; Function parameter 2
parm1             equ  core1.top + 22  ; Function parameter 1
outparm1          equ  core1.top + 24  ; Function output parameter 1
outparm2          equ  core1.top + 26  ; Function output parameter 2
outparm3          equ  core1.top + 28  ; Function output parameter 3
outparm4          equ  core1.top + 30  ; Function output parameter 4
outparm5          equ  core1.top + 32  ; Function output parameter 5
outparm6          equ  core1.top + 34  ; Function output parameter 6
outparm7          equ  core1.top + 36  ; Function output parameter 7
kbflags           equ  core1.top + 38  ; Keyboard control flags
keycode1          equ  core1.top + 40  ; Current key scanned
keycode2          equ  core1.top + 42  ; Previous key scanned
uint16.unpacked   equ  core1.top + 44  ; Unpacked uint16 (len-prefixed string)
uint16.packed     equ  core1.top + 50  ; Packed uint16 (2 bytes)
trmpvector        equ  core1.top + 52  ; Vector trampoline (if p1|tmp1 = >ffff)
;---------------------------------------------------------------
; 2nd repeat speed classes. The dispatcher arms the class of the
; action it runs; the repeat engine maps it to an interval.
;---------------------------------------------------------------
key.repeat.class.fast equ 0            ; Cursor and text: repeat every frame
key.repeat.class.list equ 1            ; Catalog browsing: stoppable per entry
kb.repeat.key     equ  core1.top + 54  ; Last held key (LSB)
kb.repeat.count   equ  core1.top + 56  ; Frames until next repeat
kb.repeat.allow   equ  core1.top + 58  ; Current action may repeat (>ffff)
kb.repeat.emit    equ  core1.top + 60  ; Key event ready (>ffff)
kb.repeat.focus   equ  core1.top + 62  ; Pane at initial key press
kb.repeat.dialog  equ  core1.top + 64  ; Dialog at initial key press
kb.repeat.mods    equ  core1.top + 66  ; Physical FCTN/SHIFT/CTRL state
kb.repeat.slow    equ  core1.top + 68  ; Slow repeats left, 0 = fast speed
kb.repeat.class   equ  core1.top + 70  ; 2nd speed class, see key.repeat.class
tv.fontidx        equ  core1.top + 72  ; Current font (base 1)
core1.free1       equ  core1.top + 74  ; 74-99 **free**
timers            equ  core1.top + 100 ; Timers (80 bytes)
rom0_kscan_out    equ  keycode1        ; Where to store value of key pressed
;------------------------------------------------------------------------------
; TI Basic session management         
;------------------------------------------------------------------------------
tib.session       equ  core1.top + 180 ; Current TI-Basic session (1-5)
tib.status1       equ  core1.top + 182 ; Status flags TI Basic session 1
tib.status2       equ  core1.top + 184 ; Status flags TI Basic session 2
tib.status3       equ  core1.top + 186 ; Status flags TI Basic session 3
tib.free1         equ  core1.top + 188 ; **free**
tib.free2         equ  core1.top + 190 ; **free**
tib.autounpk      equ  core1.top + 192 ; TI-Basic AutoUnpack (uncrunch)
tib.stab.ptr      equ  core1.top + 194 ; Pointer to TI-Basic SAMS page table
tib.scrpad.ptr    equ  core1.top + 196 ; Pointer to TI-Basic scratchpad in SAMS
tib.lnt.top.ptr   equ  core1.top + 198 ; Pointer to top of line number table
tib.lnt.bot.ptr   equ  core1.top + 200 ; Pointer to bottom of line number table
tib.symt.top.ptr  equ  core1.top + 202 ; Pointer to top of symbol table
tib.symt.bot.ptr  equ  core1.top + 204 ; Pointer to bottom of symbol table
tib.strs.top.ptr  equ  core1.top + 206 ; Pointer to top of string space
tib.strs.bot.ptr  equ  core1.top + 208 ; Pointer to bottom of string space
tib.lines         equ  core1.top + 210 ; Number of lines in TI Basic program
tib.free3         equ  core1.top + 212 ; **free* up to 233
tib.samstab.ptr   equ  core1.top + 234 ; Pointer to active SAMS mem layout table
tib.var1          equ  core1.top + 236 ; Temp variable 1
tib.var2          equ  core1.top + 238 ; Temp variable 2
tib.var3          equ  core1.top + 240 ; Temp variable 3
tib.var4          equ  core1.top + 242 ; Temp variable 4
tib.var5          equ  core1.top + 244 ; Temp variable 5
tib.var6          equ  core1.top + 246 ; Temp variable 6
tib.var7          equ  core1.top + 248 ; Temp variable 7
tib.var8          equ  core1.top + 250 ; Temp variable 8
tib.var9          equ  core1.top + 252 ; Temp variable 9
tib.var10         equ  core1.top + 254 ; Temp variable 10
core1.free        equ  core1.top + 256 ; End of structure
;-------------------------------------------------------------------------------
; Stevie core 2 RAM                    @>a100-a1ff                   (256 bytes)
;-------------------------------------------------------------------------------
core2.top         equ  >a100           ; Structure begin
rambuf            equ  core2.top       ; RAM workbuffer
;-------------------------------------------------------------------------------
; RAMBUF TENANT MAP (anti-collision artifact - read before adding a tenant)
;   +0..+23    mknum/number-format scratch (callers reserve it by contract)
;   +0..+75    pane.cmdb.draw info-line staging: tv.pad.string pads @parm1
;              (the paninfo string!) into rambuf BASE as its output buffer -
;              TRANSIENT during one render pass only. This overlap is why a
;              paninfo pointer may never target rambuf+32.. itself (WIP §38).
;   +32..+113  edb.file.name [len][filename] copy out (len+1 <= 81 bytes);
;              edb.file.lookup shares the area; transient per call.
;   +32..~+110 edb.file.dirty.list composed pending-changes message
;              ([len][chars], max 76+1): compose target since M2.5; callers
;              MUST copy out before rendering (see tv.unsaved.msg below).
;   +120..+255 RESERVED: tv.unsaved.msg - stable storage for the unsaved-
;              changes dialog's composed list PLUS its verb suffix, appended
;              in place by dialog.unsaved after the fixed-width copy-out
;              (WIP §38 Variant B: the sentence is the dialog's prompt, the
;              composer only enumerates slots). Dialog-owned for one keyscan
;              pass: compose -> append -> drawer render; the modal dialog
;              freezes the dirty set so one compose per raise suffices.
;              SECOND tenant since review round 2 (2026-12-29): the
;              quit-mode dialog.bufs branch assembles wrapper+numbers
;              DIRECTLY here (bounded <=64B by cap-10 math: 24-char
;              wrapper + 39-char entries + len byte) and points paninfo
;              at it; dialog.unsaved remains the sole VERB-SUFFIX
;              appender. Both tenants keep the fixed-width-move
;              discipline and never exceed the reservation.
;              THIRD tenant since the default-select lane (C2(b)):
;              loadbuf-confirmmsg - the D2 confirm composes '<INCOMING>
;              -> #N Buffer in use - ENTER replace F9 cancel' via
;              dialog.loadbuf.confirmmsg (bank 9,
;              dialog.loadbuf.panel.asm) and points panhint at it;
;              bounded <=75B (28-char clamped name field + <=47B fixed
;              tail + len byte) inside this reservation, compose ->
;              render -> dismiss lifecycle identical to the quit-mode
;              second tenant, modally disjoint from both unsaved/quit
;              tenants (the loadbuf dialog scope owns every key while
;              its confirm is up). Pinned by loadbuf-nav.test.cjs's
;              'C2(b)' case (RED seen pre-implementation).
;              Nothing else may write here; adding a tenant must respect
;              this range or deliberately re-cut it above with this map
;              updated. SIZE ACCOUNTING (§38, rationale corrected after
;              adversarial review W5 - an earlier draft cited a bound via
;              edb.file.name that NEVER participates here: form-1 copies names
;              straight from the FCB snapshot and never calls that routine.
;              The REAL bounds are: (a) tier selection nets the 20/21-byte
;              suffix BEFORE the <=76 check - edb.file.dirty.asm's measurement
;              adds separators+suffix (ci tmp2,>004c at :226) before choosing
;              the form - and (b) the acknowledged §38.5 measure/write
;              divergence, bounded EMPIRICALLY on the six-buffer repro fixture
;              at observed 101-102 chars <= the 136-byte reservation, 34
;              spare. The conclusion (reservation sufficient) stands on
;              evidence, not on the struck phantom mechanism.
; Death-proof at freeze time: grep shows no literal reference above +100
; anywhere (raw-hex sweeps >a170..>a1c7 AND >a1c8..>a1ff clean; the only hits
; in either range are EA5 sprite pixel data, not addresses), and the highest
; runtime reach into the region is the compose area's own bounded writes
; (<= ~+110 per the tenant rows above), leaving +120 clear inside core2's
; +256 extent.
;-------------------------------------------------------------------------------
tv.unsaved.msg    equ  rambuf + 120    ; Stable copy of the pending-changes list
core2.free        equ  core2.top + 256 ; End of structure
;-------------------------------------------------------------------------------
; Stevie Editor shared structures      @>a200-a2ff                   (256 bytes)
;-------------------------------------------------------------------------------
tv.struct         equ  >a200           ; Structure begin
tv.sams.3000      equ  tv.struct + 2   ; SAMS page in window >3000-3fff
tv.sams.2000      equ  tv.struct + 0   ; SAMS page in window >2000-2fff
tv.sams.a000      equ  tv.struct + 4   ; SAMS page in window >a000-afff
tv.sams.b000      equ  tv.struct + 6   ; SAMS page in window >b000-bfff
tv.sams.c000      equ  tv.struct + 8   ; SAMS page in window >c000-cfff
tv.sams.d000      equ  tv.struct + 10  ; SAMS page in window >d000-dfff
tv.sams.e000      equ  tv.struct + 12  ; SAMS page in window >e000-efff
tv.sams.f000      equ  tv.struct + 14  ; SAMS page in window >f000-ffff
tv.ruler.visible  equ  tv.struct + 16  ; Show ruler with tab positions
tv.colorscheme    equ  tv.struct + 18  ; Current color scheme (0-xx)
tv.curshape       equ  tv.struct + 20  ; Cursor shape and color (sprite)
tv.curcolor       equ  tv.struct + 22  ; Cursor color1 + color2 (color scheme)
tv.color          equ  tv.struct + 24  ; FG/BG-color framebuffer
tv.topcolor       equ  tv.struct + 26  ; FG/BG-color top status line
tv.botcolor       equ  tv.struct + 28  ; FG/BG-color bottom status line
tv.markcolor      equ  tv.struct + 30  ; FG/BG-color marked lines in framebuffer
tv.busycolor      equ  tv.struct + 32  ; FG/BG-color bottom line when busy
tv.rulercolor     equ  tv.struct + 34  ; FG/BG-color ruler line
tv.cmdb.color     equ  tv.struct + 36  ; FG/BG-color cmdb lines
tv.cmdb.hcolor    equ  tv.struct + 38  ; FG/BG-color cmdb header line
tv.font.ptr       equ  tv.struct + 40  ; Pointer to font (in ROM bank 6 or RAM)
tv.pane.focus     equ  tv.struct + 42  ; Identify pane that has focus
tv.task.oneshot   equ  tv.struct + 44  ; Pointer to one-shot routine
tv.fj.stackpnt    equ  tv.struct + 46  ; Pointer to farjump return stack
tv.error.visible  equ  tv.struct + 48  ; Error pane visible
tv.error.rows     equ  tv.struct + 50  ; Number of rows in error pane
tv.sp2.conf       equ  tv.struct + 52  ; Backup of SP2 config register
tv.sp2.stack      equ  tv.struct + 54  ; Backup of SP2 stack register
tv.fg99.img.ptr   equ  tv.struct + 56  ; Pointer to Final GROM cartridge to load
tv.specmsg.ptr    equ  tv.struct + 58  ; Pointer to special message above botrow
tv.lineterm       equ  tv.struct + 60  ; Default line termination character(s)
tv.show.linelen   equ  tv.struct + 62  ; Show line length in status line
tv.clock.state    equ  tv.struct + 64  ; Clock state
                                       ; >0000 Off, >ffff On, >dead No clock
tv.skip.browser   equ  tv.struct + 66  ; Skip file browser >ffff yes, >0 no
tv.error.msg      equ  tv.struct + 68  ; Error message (max 80 bytes)
tv.devpath        equ  tv.struct + 148 ; Device path (max 80 bytes)
tv.linenum.visible equ tv.struct + 228 ; Show line numbers in editor pane
tv.pane.type     equ  tv.struct + 230 ; Message-pane type: 0 = error pane (red),
                                       ; 1 = info pane (theme colour). Armed by
                                       ; the error.display / info.display entries;
                                       ; reset to the error default by errpane.init
                                       ; (boot + every hide) for the direct
                                       ; pane.errline.show callers.
;-------------------------------------------------------------------------------
; Split-view state (WIP-split-view.md §4, S0 audit §15.3 — allocation consumed)
;
; The region >a2e8..>a2ff was audited unused at S0 (src literal/equate sweep +
; build/list label-address sweep, both clean except the old tv.free marker).
; HARD CONSTRAINT (measured, WIP-dirtyrow-redraw §7): all of >a000->afff is
; SAMS page #04 and byte-sized CPU stores (MOVB) into it silently drop —
; every field below is a WORD at an even offset, read-modify-written whole.
; That forces five words (10 bytes), not the five packed bytes the S0 plan
; first sketched; the stage-3b mirror words below consume three more
; (6 bytes), leaving 8 spare above budlim.
;
; Initialisation: tv.reset seeds these next to the rowdirty clear (same
; power-on-garbage rationale); nothing else writes mode/active outside the
; split engine (S1+ stages).
;-------------------------------------------------------------------------------
tv.split.mode    equ  tv.struct + 232 ; 0 = off (today's behaviour, byte-compatible),
                                       ; 1 = stacked-h split (THE only orientation —
                                       ; vertical discarded by owner ruling 2026-12-31)
tv.split.active  equ  tv.struct + 234 ; Keyboard/cursor focus owner: 0 = pane A,
                                       ; 1 = pane B
tv.split.aslot   equ  tv.struct + 236 ; Slot index into edb.table (>ffff = unbound);
                                       ; word-stored, value range 0..edb.table.max-1
tv.split.bslot   equ  tv.struct + 238 ; Slot index into edb.table (>ffff = unbound)
tv.split.posa    equ  tv.struct + 240 ; Pane-A text-row budget — THE single source
                                       ; of truth for the splitter (§9); v1 writes
                                       ; the nominal half at engage time
;--- stage-3b mirror-pipeline words (WIP §16.6/§16.8). ALL THREE default
; to 0 and are staged/unstaged exclusively by split.paint on every gated
; activate (reset self-heal: tv.reset seeds 0, fb.init restores the image
; base). Word-stored — SAMS page #04 constraint above. Region re-audited
; unused at stage 3b (src sweep + build/list label sweep, both clean).
tv.split.wxyoff  equ  tv.struct + 242 ; imgoff << 8 — row offset added to the
                                       ; cursor YX before TAT addressing in
                                       ; vdp.cursor.tat.fb (imgoff = posa+1 when
                                       ; the lens is pane B, else 0). Adding zero
                                       ; when off keeps mode=0 behaviour identical.
tv.split.dstoff  equ  tv.struct + 244 ; imgoff * colrow — SIT dst-row offset the
                                       ; dumpdirty partial path adds to its target
                                       ; seed. Staged ACROSS the farjump by
                                       ; fb.vdpdump into @parm2 (the §9.1 sanctioned
                                       ; crossing pattern — bank 6 does not read
                                       ; tv.* on the dump path, WIP-dirtyrow L7).
tv.split.budlim  equ  tv.struct + 246 ; Text-row bound of the ACTIVE lens band —
                                       ; fb.refresh's split render path stops here
                                       ; (staged by split.paint from split.calc.
                                       ; budget's outparm2/3; foreign-activate and
                                       ; degenerate paths stage fb.scrrows so the
                                       ; bounded render degrades to the full window).
tv.free           equ  tv.struct + 248 ; End of structure

; Split-view values (@tv.split.*)
split.mode.off   equ  0                ; No split — today's single-pane behaviour
split.mode.stack equ  1                ; Stacked horizontal split (only orientation)
split.unbound    equ  >ffff            ; aSlot/bSlot sentinel: pane has no slot
split.floor      equ  4                ; Minimum TEXT rows per pane (D5, strips excluded)
split.strips     equ  2                ; Identity-strip rows the layout consumes

; Pane-type values (@tv.pane.type)
pane.type.info   equ  1                ; Info pane: theme colour + info header

;-------------------------------------------------------------------------------
; Frame buffer structure               @>a300-a3ff                   (256 bytes)
;-------------------------------------------------------------------------------
fb.struct         equ  >a300           ; Structure begin
fb.top.ptr        equ  fb.struct       ; Pointer to frame buffer
fb.current        equ  fb.struct + 2   ; Pointer to current pos. in frame buffer
fb.topline        equ  fb.struct + 4   ; Top line in frame buffer (matching
                                       ; line X in editor buffer).
fb.row            equ  fb.struct + 6   ; Current row in frame buffer
                                       ; (offset 0 .. @fb.scrrows)
fb.row.length     equ  fb.struct + 8   ; Length of current row in frame buffer
fb.row.dirty      equ  fb.struct + 10  ; Current row dirty flag in frame buffer
fb.column         equ  fb.struct + 12  ; Current column (0-79) in frame buffer
fb.colsline       equ  fb.struct + 14  ; Columns per line in frame buffer
fb.vwco           equ  fb.struct + 16  ; View window column offset (0-xxx)
fb.colorize       equ  fb.struct + 18  ; M1/M2 colorize refresh required
fb.curtoggle      equ  fb.struct + 20  ; Cursor shape toggle (00=on <>00=off)
fb.prevcursor     equ  fb.struct + 22  ; Previous cursor position
fb.yxsave         equ  fb.struct + 24  ; Copy of cursor YX for toggling fb/cmdb
fb.dirty          equ  fb.struct + 26  ; Frame buffer dirty flag
fb.status.dirty   equ  fb.struct + 28  ; Status line(s) dirty flag
fb.scrrows        equ  fb.struct + 30  ; Rows on physical screen for framebuffer
fb.scrrows.max    equ  fb.struct + 32  ; Max # of rows on physical screen for fb
fb.ruler.sit      equ  fb.struct + 34  ; 80 char ruler  (no length-prefix!)
fb.ruler.tat      equ  fb.struct + 114 ; 80 char colors (no length-prefix!)
fb.scroll         equ  fb.struct + 194 ; Shift 1 row on the next refresh (>ffff)
fb.cursor.state   equ  fb.struct + 196 ; Ruler/gutter state at the last cursor draw
;-------------------------------------------------------------------------------
; Dirty-row flags (WIP-dirtyrow-redraw): one byte per frame buffer row,
; rows 0..57 filling >a3c6..>a3ff exactly (60x80 mode needs 58).
; fb.markrow sets a row's byte; fb.dumpdirty copies the flagged rows to the
; VDP SIT and clears the block; every full dump clears it too. The pane gate
; scans the 29 covered words for "anything flagged" - no separate summary
; byte is needed.
;
; HARD RULE - word operations only in this region (WIP-dirtyrow-redraw §7,
; measured): all of >a000->afff is SAMS page #04, and byte-sized CPU stores
; (MOVB) into page #04 silently drop in the current toolchain/emulator while
; word stores (MOV) land. Every accessor below therefore read-modify-writes
; whole words and touches only the targeted byte's half.
;
; Placement trap also measured: the block MUST start at fb.struct+198
; (>a3c6), NOT at the old fb.free marker +197: fb.cursor.state (+196) is a
; WORD whose high byte sits at >a3c5 - every cursor move rewrote it, which
; would wipe row 0's flag.
;-------------------------------------------------------------------------------
fb.rowdirty       equ  fb.struct + 198 ; Per-row dirty flags, 1 byte per row
fb.free           equ  fb.struct + 256 ; **none** - the fb tail is fully used
;-------------------------------------------------------------------------------
; File handle structure                @>a400-a4ff                   (256 bytes)
;-------------------------------------------------------------------------------
fh.struct         equ  >a400           ; stevie file handling structures
;*******************************************************************************
; ATTENTION: dsrlnk vars must form a continuous memory block & keep their order!
;*******************************************************************************
dsrlnk.dsrlws     equ  fh.struct       ; dsrlnk workspace 32 bytes
dsrlnk.namsto     equ  fh.struct + 32  ; 8-byte RAM buf for holding device name
dsrlnk.sav8a      equ  fh.struct + 40  ; Save parm (8 or A) after "blwp @dsrlnk"
dsrlnk.savcru     equ  fh.struct + 42  ; CRU address of device in prev. DSR call
dsrlnk.savent     equ  fh.struct + 44  ; DSR entry addr of prev. DSR call
dsrlnk.savpab     equ  fh.struct + 46  ; Pointer to Device or Subprogram in PAB
dsrlnk.savver     equ  fh.struct + 48  ; Version used in prev. DSR call
dsrlnk.savlen     equ  fh.struct + 50  ; Length of DSR name of prev. DSR call
dsrlnk.flgptr     equ  fh.struct + 52  ; Pointer to VDP PAB byte 1 (flag byte)
fh.pab.ptr        equ  fh.struct + 54  ; Pointer to VDP PAB, for level 3 FIO
fh.pabstat        equ  fh.struct + 56  ; Status code the DSR reported (io.err.*)
fh.ioresult       equ  fh.struct + 58  ; DSRLNK IO-status after file operation
fh.records        equ  fh.struct + 60  ; \ File records counter
fh.segments       equ  fh.struct + 60  ; / Program image segments counter
fh.reclen         equ  fh.struct + 62  ; Current record length
fh.kilobytes      equ  fh.struct + 64  ; Kilobytes processed (read/written)
fh.counter        equ  fh.struct + 66  ; Counter used in stevie file operations
fh.fname.ptr      equ  fh.struct + 68  ; Pointer to device and filename
fh.sams.page      equ  fh.struct + 70  ; Current SAMS page during file operation
fh.sams.hipage    equ  fh.struct + 72  ; Highest SAMS page in file operation
fh.fopmode        equ  fh.struct + 74  ; FOP mode (File Operation Mode)
fh.filetype       equ  fh.struct + 76  ; Value for filetype/mode (PAB byte 1)
fh.offsetopcode   equ  fh.struct + 78  ; Set to >40 for skipping VDP buffer
fh.callback1      equ  fh.struct + 80  ; Pointer to callback function 1
fh.callback2      equ  fh.struct + 82  ; Pointer to callback function 2
fh.callback3      equ  fh.struct + 84  ; Pointer to callback function 3
fh.callback4      equ  fh.struct + 86  ; Pointer to callback function 4
fh.callback5      equ  fh.struct + 88  ; Pointer to callback function 5
fh.workmode       equ  fh.struct + 90  ; Working mode (used in callbacks)
fh.kilobytes.prev equ  fh.struct + 92  ; Kilobytes processed (previous)
fh.line           equ  fh.struct + 94  ; Editor buffer line currently processing
fh.temp1          equ  fh.struct + 96  ; Temporary variable 1
fh.temp2          equ  fh.struct + 98  ; Temporary variable 2
fh.temp3          equ  fh.struct + 100 ; Temporary variable 3
fh.pabtpl.ptr     equ  fh.struct + 102 ; Pointer to PAB template in ROM/RAM
fh.dir.rec.ptr    equ  fh.struct + 104 ; Pointer to directory record
fh.circbreaker    equ  fh.struct + 106 ; Circuit breaker. Halt file operation
fh.ea5.nextflag   equ  fh.struct + 108 ; Next EA5 image chunk needed
fh.ea5.vdpsrc     equ  fh.struct + 110 ; VDP source address of EA5 image chunk
fh.ea5.ramtgt     equ  fh.struct + 112 ; RAM target address for EA5 image chunk
fh.ea5.size       equ  fh.struct + 114 ; Size of EA5 image chunk
fh.ea5.startaddr  equ  fh.struct + 116 ; EA5 program start address
fh.membuffer      equ  fh.struct + 118 ; 80 bytes file memory buffer
fh.clock.datetime equ  fh.struct + 198 ; Date/time structure (19 bytes) 
fh.wram.ptr       equ  fh.struct + 218 ; RAM source address (record to write)
fh.reclen.pref    equ  fh.struct + 220 ; >ffff: store records length-prefixed
fh.ram.ptr        equ  fh.struct + 222 ; RAM destination address - moved off
                                       ; +92, where it overloaded
                                       ; fh.kilobytes.prev: the editor flow
                                       ; sets it per record while its own
                                       ; callbacks read kilobytes.prev
fh.name.buf       equ  fh.struct + 224 ; RAM copy of the settings file descriptor:
                                       ; cfg.fname lives in bank 5 ROM and cannot be
                                       ; read from bank 2 (fh.file.pab), so cfg.file.open
                                       ; copies it here before every default open
fh.free           equ  fh.struct + 236 ; **free** up to 256
;-------------------------------------------------------------------------------
; File handle structure for generic    @>a400-a4ff                   (256 bytes)
; Overloads file handle structure!
;-------------------------------------------------------------------------------
fh.ftype.init     equ  fh.struct + 90  ; File type/mode (becomes fh.filetype)
; fh.ram.ptr moved to fh.struct+222 - it overloaded fh.kilobytes.prev (+92),
; which the editor flow's callbacks read (see fh.file.common.asm).
;-------------------------------------------------------------------------------
; Editor buffer structure              @>a500-a5ff                   (256 bytes)
;-------------------------------------------------------------------------------
edb.struct        equ  >a500            ; Begin structure
edb.top.ptr       equ  edb.struct       ; Pointer to editor buffer
edb.index.ptr     equ  edb.struct + 2   ; Pointer to index
edb.lines         equ  edb.struct + 4   ; Total lines in editor buffer - 1
edb.dirty         equ  edb.struct + 6   ; Editor buffer dirty (Text changed!)
edb.next_free.ptr equ  edb.struct + 8   ; Pointer to next free line
edb.insmode       equ  edb.struct + 10  ; Insert mode (>ffff=insert)
edb.autoinsert    equ  edb.struct + 12  ; Auto-insert on ENTER flag (>ffff=on)
edb.block.m1      equ  edb.struct + 14  ; Block start line marker (>ffff=unset)
edb.block.m2      equ  edb.struct + 16  ; Block end line marker (>ffff=unset)
edb.block.var     equ  edb.struct + 18  ; Local var used in block operation
edb.filename.ptr  equ  edb.struct + 20  ; Pointer to length-prefixed string
                                        ; with current filename.
edb.filetype.ptr  equ  edb.struct + 22  ; Pointer to length-prefixed string
                                        ; with current file type.
edb.sams.page     equ  edb.struct + 24  ; Current SAMS page
edb.sams.lopage   equ  edb.struct + 26  ; Lowest SAMS page in use
edb.sams.hipage   equ  edb.struct + 28  ; Highest SAMS page in use
edb.bk.fb.topline equ  edb.struct + 30  ; Backup of @fb.topline before opening
                                        ; other file from special file.
edb.bk.fb.row     equ  edb.struct + 32  ; Backup of @fb.row before opening
                                        ; other file from special file.
edb.special.file  equ  edb.struct + 34  ; Special file in editor buffer
edb.lineterm      equ  edb.struct + 36  ; Line termination character
                                        ; MSB: Mode on (>ff) or off (>00)
                                        ; LSB: Line termination character                                    
edb.filename      equ  edb.struct + 38  ; 80 characters inline buffer reserved
                                        ; for filename, but not always used.
edb.srch.str      equ  edb.struct + 118 ; 80 characters search string buffer
edb.srch.strlen   equ  edb.struct + 198 ; Length of search string
edb.srch.startln  equ  edb.struct + 200 ; Start line in editor buffer for search
edb.srch.endln    equ  edb.struct + 202 ; End line in editor buffer for search
edb.srch.worklen  equ  edb.struct + 204 ; Length of unpacked line in work buffer
edb.srch.matches  equ  edb.struct + 206 ; Number of search matches
edb.srch.curmatch equ  edb.struct + 208 ; Current index entry in search matches
edb.srch.row.ptr  equ  edb.struct + 210 ; Pointer entry in rows search index
edb.srch.col.ptr  equ  edb.struct + 212 ; Pointer entry in cols search index
edb.srch.offset   equ  edb.struct + 214 ; Offset into current row index entry
edb.srch.matchcol equ  edb.struct + 216 ; Column of search match in current row
edb.locked        equ  edb.struct + 218 ; Editor locked flag (>ffff=locked)
edb.autolock      equ  edb.struct + 220 ; Lock the editor when a file is loaded
                                        ; flag (>ffff=lock, >0000=stay editable)
edb.free          equ  edb.struct + 222 ; End of structure
;-------------------------------------------------------------------------------
; Index structure                      @>a600-a6ff                   (256 bytes)
;-------------------------------------------------------------------------------
idx.struct        equ  >a600           ; stevie index structure
idx.sams.page     equ  idx.struct      ; Current SAMS page
idx.sams.lopage   equ  idx.struct + 2  ; Lowest SAMS page
idx.sams.hipage   equ  idx.struct + 4  ; Highest SAMS page
idx.booted        equ  idx.struct + 6  ; Index cleared in full at least once
                                       ; (>ffff after the boot-time clear;
                                       ;  later idx.init runs only clear
                                       ;  lopage..hipage, the pages the
                                       ;  previous buffer actually used)
;-------------------------------------------------------------------------------
; SAMS page pool                      @>a608->a6e3
;-------------------------------------------------------------------------------
; Byte-per-page free bitmap (WIP-multi-file-buffer.md §12, M1 step 4).
; The core routines live in bank 6 (sams.pool.asm); callers in bank 2
; (file loader), bank 5 (edb.clear.sams) and bank 7 (mem.sams.set.boot)
; reach them through stubs.
;
; M1 geometry - one pool instance, the shared editor range >20->f2
; (211 pages): every open file owns a contiguous index run + text run
; carved out of it. Page >40 is the editor buffer's fixed base page
; (sams.tx.base, slot 0's text-run start; mem.sams.setup.stevie maps
; it at boot). Pages >f3->ff stay reserved for the TI-Basic dump
; region (session dumps >f3->fe + scratchpad >ff) so the pool can
; never hand them to the editor.
;
; M1 consistency model: the struct is authoritative from boot -
; sams.pool.init (called from the first-call-after-power-on branch
; of sams.idx.clear, bank 6) seeds the bitmap with the boot state:
; the whole bitmap starts clear and exactly two pages are marked -
; slot 0's index base >20 (bitmap[0]) and text base >40 (bitmap
; [32]); free.cnt = count - 2 = 209. The statically reserved index
; range (>20->3f) and the M0 POOL_FULL=178 are gone: each file's
; runs start at one page and grow through extend. init also seeds
; the resident bounds (edb.block.end = pool end, idx.run.end = >21),
; edb.table.limit and edb.slot.num, and clears idx.clear.skip.
; There is no resync and no magic. Run-level growth goes through
; sams.pool.extend (the loader) and edb.clear.sams returns whole
; text runs through sams.pool.free, which counts only marked pages
; - the resident bump consumes pages without marking them, and
; counting marked pages only keeps free.cnt exact across the
; load/clear cycle instead of inflating it. The per-file model is
; live, not planned: _edb.file.rebuild re-derives the bitmap from
; the FCB run table on activate (bank 8/9 code - edb.file.open and
; edb.file.carve call it), and sams.gc.compact re-marks the ledger
; from the committed records after a compaction pass.
;
; Struct layout, word-aligned:
;   +0   free.cnt   free pages (maintained; O(1) for the display)
;   +2   bitmap     1 byte per pool page (>20->f2): 0 = free, >0 =
;                   allocated. A stored 1 is >0100 (TMS9900 MOVB:
;                   the byte operand lives in the register's HIGH
;                   byte; loads go through a pre-cleared scratch so
;                   `ci tmp,0` is a valid zero test).
;   +213 pad byte (>a6dd)
;   +214 edb.block.end  active text-run end (excl.), resident bound
;   +216 idx.run.end    active index-run end (excl.), resident bound
;   +218 idx.free       end of used idx.struct memory (marker)
;
; The struct sits in the idx.struct tail (>a608->, unused; verified
; by grep). Free tail >a6e4->a6ff is M1 headroom.
;-------------------------------------------------------------------------------
sams.pool.edb        equ  >a608           ; Editor pool region
sams.pool.free.cnt   equ  sams.pool.edb       ; Free pages (maintained, O(1))
sams.pool.bitmap     equ  sams.pool.edb + 2   ; Free-page bitmap: 1 byte/page
sams.tx.base         equ  >40             ; Editor buffer base page: slot 0's
                                         ;   text-run start. The loader and
                                         ;   the resident bump grow the text
                                         ;   run from here; edb.clear.sams
                                         ;   keeps it when freeing runs.
sams.pool.base       equ  >20             ; First pool page. M1 step 4 makes the
                                         ;   pool the shared range >20->f2: the
                                         ;   index range is no longer statically
                                         ;   reserved (per-file index runs), and
                                         ;   >40 is no longer a fixed base.
sams.pool.last       equ  >f3             ; One past the last pool page (>f2;
                                         ;   >f3->ff reserved for TI-Basic dumps)
sams.pool.count      equ  sams.pool.last - sams.pool.base ; Pages in the pool (211)
; The bitmap occupies sams.pool.bitmap .. +count-1 (>a60a->a6dc), one byte per
; page (>20->f2): 0 = free, >0 = allocated. No run list, no runmax - the bitmap
; absorbs fragmentation inherently, so ten open files cannot overflow the free
; bookkeeping. The resident bound words sit just past it, word-aligned (>a6dd
; is a pad byte). idx.free marks the new end of used idx-page memory.
; NOTE: the offsets below are spelled as BASE + literal because
; build/tools/check_structs.py only parses those forms (sams.pool.count is a
; derived expression it cannot resolve). 212 = sams.pool.count + 1
; (211 pages + 1 pad byte); keep in sync if the pool geometry changes.
edb.block.end        equ  sams.pool.bitmap + 212 ; >a6de text-block end (excl.)
idx.run.end          equ  edb.block.end + 2     ; >a6e0 index-run end (excl.)
; The marker is spelled against idx.struct because check_structs.py compares
; a marker's literal offset against its group's fields: >a6e2 - >a600 = 226.
idx.free             equ  idx.struct + 226      ; >a6e2 end of used idx memory
;-------------------------------------------------------------------------------
; File control block (FCB) table       SAMS page >1f
;-------------------------------------------------------------------------------
; One 256-byte slot per open file (up to 10), holding the snapshot of the
; resident editor state for that file plus its SAMS page-run bookkeeping.
; The table lives on the unused system page >1f (outside the pool, which
; starts at >20). Slot i is at >1f + 8 + i*256; slot i is buffer #(i+1)
; (decision Q10). Numbers are runtime-only - SAMS is volatile.
;
; The table is initialized lazily on first access (magic-marked header) and
; reached through a temporary window remap (edb.table.map/unmap) - no window
; is free, and all consumers are flow-level, never per-keystroke.
;
; Header (8 bytes):
;   +0  magic   >5a74 once initialized
;   +2  count   slots in use
;   +4  cur     active slot index (>ffff = none)
;-------------------------------------------------------------------------------
edb.table.page      equ  >1f                ; SAMS page holding the table
edb.table.win       equ  >b000              ; Window the table maps into (index window top, idx.top)
edb.table.magic.val equ  >5a74              ; Header magic once initialized
; (>5a74: bumped from >5a73 with the fbrow field below - tables written
; by older builds lack it and SAMS persists across sessions, so the
; bump forces the lazy init to rebuild rather than load a garbage
; cursor row. WIP §24.)
; edb.table.max is the PHYSICAL slot count the table is sized for: the
; FILES setting can move the runtime cap (edb.table.limit) within 1..this,
; and the table must hold that many slots on its single 4K page (10 * 256 + 8
; = 2568 bytes). The runtime cap on open files is edb.table.limit (a resident
; word, boot default edb.table.limit.def = edb.table.max); the slot-walk
; loops read the word.
edb.table.max       equ  10                 ; Physical FCB slots
; Header offsets, from edb.table.win (NOT CPU addresses - the table is a
; SAMS page reached through the >b000 window, so fields are window-relative):
edb.tbl.hdr.magic   equ  0                  ; >5a74 once initialized
edb.tbl.hdr.count   equ  2                  ; Slots in use
edb.tbl.hdr.cur     equ  4                  ; Active slot index (>ffff none)
; Absolute (window-based) addresses of the header fields, for direct access
; while the table is mapped at edb.table.win:
edb.tbl.magic       equ  edb.table.win + edb.tbl.hdr.magic
edb.tbl.count       equ  edb.table.win + edb.tbl.hdr.count
edb.tbl.cur         equ  edb.table.win + edb.tbl.hdr.cur
; Slot layout: slot i at edb.table.win + edb.tbl.slot0 + i*edb.table.slotsize
edb.table.slot0     equ  8                  ; Offset of slot 0 (after header)
edb.table.slotsize  equ  256                ; Bytes per FCB slot
edb.table.size      equ  edb.table.max * edb.table.slotsize ; Bytes of slots (walk bound)
; FCB field offsets (slot-relative):
edb.fcb.edb         equ  0                  ; edb.struct snapshot (222 bytes)
edb.fcb.edbsize     equ  222                ; Snapshot byte count
; Note: edb.dirty (+6), edb.special.file (+34) and edb.locked (+218) live
; inside the snapshot - read them at slot+offset, no separate mirror fields.
edb.fcb.nfpge       equ  222                ; next_free text page (absolute)
edb.fcb.nfoff       equ  224                ; next_free offset within page
edb.fcb.idxlo       equ  226                ; idx.sams.lopage
edb.fcb.idxhi       equ  228                ; idx.sams.hipage
edb.fcb.idxpg       equ  230                ; idx.sams.page (current)
edb.fcb.topline     equ  232                ; fb.topline (view)
edb.fcb.column      equ  234                ; fb.column (view)
edb.fcb.vwco        equ  236                ; fb.vwco (view)
edb.fcb.txstart     equ  238                ; text run start page
edb.fcb.txlen       equ  240                ; text run length (pages)
edb.fcb.txend       equ  242                ; text block end page (bound)
edb.fcb.ixstart     equ  244                ; index run start page
edb.fcb.ixlen       equ  246                ; index run length (pages)
edb.fcb.state       equ  248                ; slot state (>ffff in use)
edb.fcb.fbrow       equ  250                ; fb.row - the cursor row (WIP §24;
                                            ; column rides +234, @wyx is rebuilt
                                            ; from the pair on activate)
; Text-run corridor reservation (WIP §32): pages carved ABOVE a text
; run's used extent that belong to the run's allocation but stay
; uncommitted. The bitmap carries them as SOFT marks (>0200): every
; allocator treats any non-zero byte as taken, sams.pool.extend alone
; distinguishes the tiers (hard refuses, the run's own loader walks
; soft), and edb.block.end bounds the resident bump at the far side.
; 2 pages ≈ 8 KB ≈ 100 long lines of headroom per buffer; the wall
; only returns at genuine pool exhaustion.
edb.text.resv       equ  2                  ; corridor pages beyond txend
; Resident mirror of the active slot's number (1-10) for the top status line
; and messages, so they never touch the SAMS table per redraw. Free pool:
; >ada0 = cfg.hist.resume, >ada2 = cfg.hist.pending, >ada4 = here. This one
; IS a CPU address (resident RAM), unlike the table fields above.
edb.slot.num        equ  >ada4              ; Active slot number (resident)
; edb.table.limit - runtime cap on simultaneously open files (the FILES
; setting). A resident RAM word in the free pool tail (>a6e4, M1 headroom),
; seeded to edb.table.limit.def at boot by sams.pool.init and clamped
; 1..edb.table.max when config sets it. Spelled as an absolute >ADDR so
; check_structs.py does not read it as an idx.struct-tail field.
edb.table.limit     equ  >a6e4              ; Open-file cap (resident RAM word)
edb.table.limit.def equ  10                 ; Boot default (FILES overrides)
; idx.clear.skip - one-shot skip flag for the index-page clear inside
; tv.reset (M1 step 4B). edb.file.prepare zeroes the new slot's index
; run itself (exact per-file range) and sets this word before calling
; tv.reset; sams.idx.clear (bank 6) consumes it after the booted test
; (the power-on full clear must never be skipped) - the single-file
; lopage..hipage+1 range would otherwise wipe other open files' index
; runs or leave the new run uncleared. Seeded to 0 by sams.pool.init.
; Free pool: >a6e8 (M1 headroom, past edb.table.limit).
idx.clear.skip      equ  >a6e6              ; One-shot skip (resident RAM word)
; dialog.bufs.confirm - the buffer-list dialog's close-confirm flag
; (M2.4b). F6 on a dirty slot raises a confirm ("F6 discard, F9");
; this resident word in the free pool (>a6e8, past idx.clear.skip)
; carries it: 0 = normal, >ffff = confirm pending. dialog.bufs.key
; reads it before its normal dispatch; cleared on dialog open (an
; ENTER bypass leaves the dialog without passing through the key
; action) and on both confirm outcomes.
dialog.bufs.confirm equ  >a6e8              ; Close-confirm pending (resident RAM word)
; dialog.quitmode - the quit-confirm gate's mode switch (WIP §17.5).
; edk.act.quit.raise sets this resident word (>a6ea, next free pool
; slot past dialog.bufs.confirm) before calling dialog.bufs and clears
; it after: dialog.bufs reads it to draw the quit-confirm dialog
; (header "Unsaved changes", the quit keys, ID 113) instead of the
; buffer switcher. The buffer-list keymap path never sets it, so it
; reads 0 there. The gate's post-call clear never actually runs (the
; show-trampoline tail exits into the keyhook), so dialog.bufs itself
; consumes the flag once dirty.list has read it - see the quit branch
; header there.
dialog.quitmode     equ  >a6ea              ; Quit-confirm mode switch (resident RAM word)
; Value 2 marks a RETRY raise: the quit dialog's ENTER path (edk.act.quit.enter,
; bank 9) saves what it can, restores the pre-save view and re-raises through
; dialog.bufs with @dialog.quitmode = dialog.quitretry - the dialog then swaps
; its explainer row to the manual-handling wording (txt.quit.explain.manual).
; The first raise keeps the gate's seto (>ffff), which never equals 2.
dialog.quitretry    equ  2                  ; Retry-raise marker for dialog.quitmode

; loadbuf.pending.desc / .slot / .confirm - Open-into-buffer prompt pending-state words
; (WIP-open-into-buffer.md §6 stage-2b). These follow the documented free-pool chain past
; dialog.quitmode (>a6ea) toward cmdb.struct (>a700). Runtime-extent safety confirmed by
; Lane A address-map verification (resident-inventory branch ca004f8d / PR #126):
; sams.pool.edb bitmap extent dies at >a6E3 inclusive (equ.asm:522-523); region boundary
; strictly nine bytes below first candidate. Post-#122 clamps make cross-reach statically
; impossible; pre-#122 residual goes downward away from these words. Empirical cross-check:
; bufs.confirm/quitmode ship green with mark traffic firing every save/load/grow.
; Fallback zones if owner prefers zero theoretical exposure: cpu.scrpad1@>8300 tail,
; cpu.scrpad2@>ae00 (both documented alternatives per dirtyrow L3/L4 discipline).
loadbuf.pending.desc    equ  >a6ec          ; Descriptor pointer preserved across prompt raise
loadbuf.pending.slot    equ  >a6ee          ; Parsed target slot index (0-8, 9=#10; bare ENTER = 0)
loadbuf.confirm         equ  >a6f0          ; Occupied-slot confirm flag (0=normal, >ffff=pending)
loadbuf.outgoing        equ  >a6f2          ; Deferred-close marker: outgoing slot idx on the replace path (>fffe/zero = none)
loadbuf.inflight        equ  >a6f4          ; Session marker: >ffff while a loadbuf-routed load is
                                            ; in flight (proceed sets it; the bank-8 table-full
                                            ; reroute discriminates fresh raises from in-session
                                            ; error-stay with it; plain-open entries, init-on-entry
                                            ; and cancel clear it). Ledger gap now a6f6..a6fe per
                                            ; WIP-open-into-buffer Pending-RAM status

;-------------------------------------------------------------------------------
; Command buffer structure             @>a700-a7ff                   (256 bytes)
;-------------------------------------------------------------------------------
cmdb.struct       equ  >a700             ; Command Buffer structure
cmdb.top.ptr      equ  cmdb.struct       ; Pointer to command buffer (history)
cmdb.visible      equ  cmdb.struct + 2   ; Command buffer visible? (>ffff=yes)
cmdb.fb.yxsave    equ  cmdb.struct + 4   ; Copy of FB WYX if entering cmdb pane
cmdb.scrrows      equ  cmdb.struct + 6   ; Current size of CMDB pane (in rows)
cmdb.default      equ  cmdb.struct + 8   ; Default size of CMDB pane (in rows)
cmdb.cursor       equ  cmdb.struct + 10  ; Screen YX of cursor in CMDB pane
cmdb.yxsave       equ  cmdb.struct + 12  ; Copy of WYX
cmdb.free1        equ  cmdb.struct + 14  ; **free**
cmdb.prevcursor   equ  cmdb.struct + 14  ; Previous cursor position
cmdb.vdptop       equ  cmdb.struct + 16  ; VDP addr CMDB pane header line (TAT)
cmdb.yxtop        equ  cmdb.struct + 18  ; YX pos CMDB pane header line
cmdb.yxprompt     equ  cmdb.struct + 20  ; YX pos of command buffer prompt
cmdb.column       equ  cmdb.struct + 22  ; Current column in command buffer pane
cmdb.length       equ  cmdb.struct + 24  ; Length of current row in CMDB
cmdb.lines        equ  cmdb.struct + 26  ; Total lines in CMDB
cmdb.dirty        equ  cmdb.struct + 28  ; Command buffer dirty (Text changed!)
cmdb.dialog       equ  cmdb.struct + 30  ; Dialog identifier
cmdb.dialog.var   equ  cmdb.struct + 32  ; Dialog private variable or pointer
cmdb.panhead      equ  cmdb.struct + 34  ; Pointer string pane header
cmdb.paninfo      equ  cmdb.struct + 36  ; Pointer string pane info (1st line)
cmdb.panhint      equ  cmdb.struct + 38  ; Pointer string pane hint (2nd line)
cmdb.panhint2     equ  cmdb.struct + 40  ; Pointer string pane hint (extra)
cmdb.panmarkers   equ  cmdb.struct + 42  ; Pointer key marker list  (3rd line)
cmdb.pankeys      equ  cmdb.struct + 44  ; Pointer string pane keys (stat line)
cmdb.keycolors    equ  cmdb.struct + 46  ; Pointer pane key coloring (stat line)
cmdb.action.ptr   equ  cmdb.struct + 48  ; Pointer function to execute
cmdb.cmdall       equ  cmdb.struct + 50  ; Current command including length-byte
cmdb.cmdlen       equ  cmdb.struct + 50  ; Length of current command (MSB byte!)
cmdb.cmd          equ  cmdb.struct + 51  ; Current command (80 bytes max.)
cmdb.panhead.buf  equ  cmdb.struct + 132 ; String buffer for pane header
cmdb.dflt.fname   equ  cmdb.struct + 182 ; Default for filename
cmdb.free         equ  cmdb.struct + 256 ; End of structure
;-------------------------------------------------------------------------------
; Stevie value stack                   @>a800-a8ff                   (256 bytes)
;-------------------------------------------------------------------------------
sp2.stktop        equ  >a900           ; \
                                       ; | The stack grows from high memory
                                       ; | towards low memory.
                                       ; |
                                       ; | Stack leaking is checked in SP2
                                       ; | user hook "edkey.keyscan.hook"
                                       ; /
;-------------------------------------------------------------------------------
; Settings file structures             @>a900-a9ff                  (256 bytes)
;-------------------------------------------------------------------------------
* All fields are word-aligned: the TMS9900 requires even
* addresses for word operands. Only @cfg.line holds bytes.
cfg.struct        equ  >a900           ; Structure begin
cfg.line          equ  cfg.struct      ; Work line, read or written (80 bytes)
cfg.linelen       equ  cfg.struct + 80 ; Number of characters in work line
cfg.key.ptr       equ  cfg.struct + 82 ; Pointer to key in work line
cfg.keylen        equ  cfg.struct + 84 ; Number of characters in key
cfg.val.ptr       equ  cfg.struct + 86 ; Pointer to value in work line
cfg.vallen        equ  cfg.struct + 88 ; Number of characters in value
cfg.sep.ptr       equ  cfg.struct + 90 ; Pointer to "=" separator in work line
cfg.entry         equ  cfg.struct + 92 ; Pointer to current table entry
cfg.list.ptr      equ  cfg.struct + 94 ; Pointer to current list entry
cfg.var.ptr       equ  cfg.struct + 96 ; Address of option variable
cfg.kind          equ  cfg.struct + 98 ; Kind of option value
cfg.entry.max     equ  cfg.struct +100 ; Maximum value read from file
cfg.number        equ  cfg.struct +102 ; Work variable for decimal numbers
cfg.numbuf        equ  cfg.struct +104 ; Work buffer for number conversion (5)
cfg.rem.ptr       equ  cfg.struct +110 ; Pointer to trailing remark of entry
cfg.fname.ptr     equ  cfg.struct +112 ; File descriptor to open, >0000 = cfg.fname
cfg.keepcase      equ  cfg.struct +114 ; Keep the case of a record as written
cfg.hist.index    equ  cfg.struct +116 ; Entry being read from/written to the list
cfg.hist.walk     equ  cfg.struct +118 ; Pointer walking through the history list
cfg.hist.steps    equ  cfg.struct +120 ; Entries left to shift in the list
cfg.hist.src      equ  cfg.struct +122 ; First character of a path read from file
cfg.free          equ  cfg.struct +124 ; End of structure
;-------------------------------------------------------------------------------
; Recent files structures            @>aa00-aceb                  (748 bytes)
;-------------------------------------------------------------------------------
* Owned by the cfg modules: only cfg.hist.* writes this structure, which is
* what makes its fields safe targets for an entry in the settings table.
* Fields are word-aligned; the length-prefixed strings hold bytes.
* The struct's tail abuts the replace/search buffers (>acec), so the two
* single-word cfg.hist flags that are not list state - cfg.hist.resume and
* cfg.hist.pending - live in the free pool at >ada0/>ada2 (see below).
cfg.hist.struct     equ  >aa00         ; Structure begin
cfg.hist.enabled    equ  cfg.hist.struct
                                       ; Track file history (>ffff = on)
cfg.hist.count      equ  cfg.hist.struct + 2
                                       ; Entries in the list (0-10)
cfg.hist.fname      equ  cfg.hist.struct + 4
                                       ; Device and filename of the history (62)
cfg.hist.new        equ  cfg.hist.struct + 66
                                       ; Path being added to the list (62)
cfg.hist.list       equ  cfg.hist.struct +128
                                       ; Entries, most recent first (10 x 62)
cfg.hist.free       equ  cfg.hist.struct +748 ; End of structure
;-------------------------------------------------------------------------------
free.acec         equ  >acec           ; Begin of the replace/search buffers
;-------------------------------------------------------------------------------
; Replace functionality              @>acec-ad9f                    (180 bytes)
;
; The replacement string is stored in the same layout as a command
; buffer line (length byte + characters) so it can be swapped with
; the command buffer as-is, just like the search string. edb.srch.stru
; mirrors the search string folded to upper case for case-insensitive
; scans; edb.srch.cmpptr selects the compare source for a scan.
;-------------------------------------------------------------------------------
edb.rpl.str       equ  free.acec       ; 80 characters replacement string buffer
edb.rpl.strlen    equ  free.acec + 80  ; Length of replacement string
edb.rpl.count     equ  free.acec + 82  ; Number of replacements performed
edb.rpl.line      equ  free.acec + 84  ; Line in editor buffer being replaced
edb.rpl.col       equ  free.acec + 86  ; Column of match in replaced line
edb.rpl.oldlen    equ  free.acec + 88  ; Length of line before replacement
edb.rpl.newlen    equ  free.acec + 90  ; Length of line after replacement
edb.rpl.delta     equ  free.acec + 92  ; Difference in line length new - old
edb.rpl.entry     equ  free.acec + 94  ; Entry being inspected while shifting
edb.srch.stru     equ  free.acec + 96  ; 80 characters folded search string
edb.srch.case     equ  free.acec + 176 ; Ignore case flag (>ffff=insensitive)
edb.srch.cmpptr   equ  free.acec + 178 ; Compare source: str+1 or stru+1
cfg.hist.resume   equ  free.acec + 180 ; Load the most recent file at startup
                                       ; (>ffff = on, the RESUME option)
cfg.hist.pending  equ  free.acec + 182 ; History list changed; task.hist.save writes it
edb.rpl.free      equ  free.acec + 184 ; **free** up to >adff (92 bytes)
;-------------------------------------------------------------------------------
; Buffer-list dialog (M2.2, reworked for long paths): row formatter
; workspace. A row is 78 chars (drawn at column 2, so it spans the full
; 80-column screen); the filename field is wide (namemax) for long paths,
; and the line count is right-aligned at the far right with no " lines"
; suffix. edb.file.bufrow (bank 8) formats one row at a time; the dialog
; shows it with putat.
;
; The row needs 79 bytes (length + 78 chars), so it does NOT fit the 59-byte
; fb tail (fb.free = fb.struct+197, >a3c5..>a3ff) - that would overflow into
; the fh/dsrlnk workspace at >a400. It lives in the replace/search region's
; free tail instead. NOTE: edb.rpl.free (>ada4) marks that tail, but its first
; word >ada4..>ada5 is edb.slot.num (the active-slot mirror, written on every
; buffer switch), so the row buffer starts at edb.rpl.free+2 = >ada6 and uses
; 79 of the 90 free bytes to >adff (>ada6..>adf9). Nothing else is mapped in
; >ada6..>adff (no symbols, no raw refs; the value stack is far below at
; >a800..>a8ff and cpu.scrpad2 above at >ae00). Keep this tail >= 79 bytes if
; the replace/search struct ever grows.
; Boundary slack: the unmapped tail above is exactly >adfa..>adff and this
; buffer must never grow past >adf9. (History: the dirty-row redraw lane
; briefly planned an O(1) dump-summary byte at >adff but dropped it - see
; WIP-dirtyrow-redraw.md section 2.1 "(rev)", where the raised-by-fb.markrow
; @fb.dirty flag made it a liability - so no branch maps anything at >adff;
; keep >adfa..>adff as pure boundary slack in both directions.)
edb.diag.rowbuf    equ  edb.rpl.free + 2    ; Row buffer (79 of the 90 free bytes)
edb.diag.namemax   equ  60                  ; Filename field width in a row
edb.diag.footrow   equ  15                  ; Footer row (first + rows + 1: blank line above)
;-------------------------------------------------------------------------------
; Scratchpad memory work copy          @>ae00-aeff                   (256 bytes)
;-------------------------------------------------------------------------------
cpu.scrpad1       equ  >8300           ; Stevie primary scratchpad

cpu.scrpad2       equ  >ae00           ; Stevie secondary scratchpad, used when
                                       ; calling TI Basic/External programs

cpu.scrpad.src    equ  >7e00           ; \ Dump of OS monitor scratchpad
                                       ; / stored in cartridge ROM bank7.asm

cpu.scrpad.tgt    equ  >f000           ; \ Fixed memory location used for
                                       ; | scratchpad backup/restore routines.
                                       ; /                                   
;-------------------------------------------------------------------------------
; Farjump return stack                 @>af00-afff                   (256 bytes)
;-------------------------------------------------------------------------------
fj.bottom         equ  >b000           ; Return stack for trampoline function
                                       ; Grows downwards from high to low.
;-------------------------------------------------------------------------------
; Index                                @>b000-bfff                  (4096 bytes)
;-------------------------------------------------------------------------------
idx.top           equ  >b000           ; Top of index
idx.size          equ  4096            ; Index size
idx.pages         equ  32              ; Index SAMS pages >20->3f = 65536 lines
;-------------------------------------------------------------------------------
; Editor buffer                        @>c000-cfff                  (4096 bytes)
;-------------------------------------------------------------------------------
edb.top           equ  >c000           ; Editor buffer high memory
edb.size          equ  4096            ; Editor buffer size
;-------------------------------------------------------------------------------
; Frame buffer & uncrunch area         @>d000-e21f                  (4640 bytes)
;-------------------------------------------------------------------------------
fb.top            equ  >d000           ; Frame buffer (4640)
fb.size           equ  80*58           ; Frame buffer size
fb.uncrunch.area  equ  >d960           ; \ Uncrunched TI Basic statement
                                       ; / >d960->dcff
;-------------------------------------------------------------------------------
; Directory/File catalog               @>e220-f094                  (3700 bytes)
;-------------------------------------------------------------------------------
cat.top           equ  >e220           ; Top of file catalog
cat.filecount     equ  cat.top         ; Total files in catalog
cat.fpicker.idx   equ  cat.top + 2     ; Index in catalog (1st entry on page)
cat.hilit.colrow  equ  cat.top + 4     ; File picker column, row offset
cat.hilit.colrow2 equ  cat.top + 6     ; File picker previous column, row offset
cat.nofilespage   equ  cat.top + 8     ; Number of files per page
cat.nofilescol    equ  cat.top + 10    ; Number of files per column
cat.currentpage   equ  cat.top + 12    ; Current page
cat.totalpages    equ  cat.top + 14    ; Total number of pages
cat.previouspage  equ  cat.top + 16    ; Previous page
cat.shortcut.idx  equ  cat.top + 18    ; Index in catalog(current entry on page)
cat.norowscol     equ  cat.top + 20    ; Number of rows per column
cat.fullfname     equ  cat.top + 22    ; Device & filename string (80)
;-------------------------------------------------------------------------------
; Directory/File catalog pointers and numbers
;-------------------------------------------------------------------------------
cat.var1          equ  cat.top + 102   ; Temp variable 1
cat.var2          equ  cat.top + 104   ; Temp variable 2
cat.var3          equ  cat.top + 106   ; Temp variable 3
cat.var4          equ  cat.top + 108   ; Temp variable 4
cat.var5          equ  cat.top + 110   ; Temp variable 5
cat.var6          equ  cat.top + 112   ; Temp variable 6
cat.var7          equ  cat.top + 114   ; Temp variable 7
cat.var8          equ  cat.top + 116   ; Temp variable 8
cat.ptrlist       equ  cat.top + 118   ; Pointer list to filenames (254=127*2)
cat.ftlist        equ  cat.top + 372   ; Filetype list (128)
cat.fslist        equ  cat.top + 500   ; Filesize size (256)
cat.rslist        equ  cat.top + 756   ; Record size list (128)
cat.barpos        equ  cat.top + 884   ; Color bar YX position (backup)
cat.barcol        equ  cat.top + 886   ; Color bar column 0-2
cat.volsize       equ  cat.top + 888   ; Volume size
cat.volused       equ  cat.top + 890   ; Volume used
cat.volfree       equ  cat.top + 892   ; Volume free
;-------------------------------------------------------------------------------
; Directory/File catalog strings (always length byte included)
;-------------------------------------------------------------------------------
cat.volname       equ  cat.top + 894   ; Volume name (12)
cat.typelist      equ  cat.top + 906   ; Filetype string list (762=127*6)
;-------------------------------------------------------------------------------
; Filesize / filename string lists - capacity swap (fm-size-column).
;
; sizelist used to hold 3 size digits per file (4 bytes = length + 3 chars,
; 508=127*4), which truncated every size >=1000 to its last 3 digits. It is
; widened here to 4 digits (5 bytes = length + 4 chars, 635=127*5) so sizes up
; to 9999 render in full. The catalog block is packed edge-to-edge and has no
; free slack, and there is no room to grow cat.size upward (cpu.scrpad.tgt
; >f000 and edb.srch.idx.rtop >f100 flank it), so the extra 127 bytes are
; funded by narrowing fnlist from 12 to 11 bytes per file (1397=127*11).
;
; Span neutrality: sizelist+fnlist together still occupy 635+1397 = 2032 bytes
; over [cat.top+1668 .. cat.top+3700), exactly the old 508+1524. cat.size stays
; 3700 and no member moves toward the neighbours above/below the block.
;
; fnlist name-length invariant: 11 bytes = 1 length byte + at most 10 name
; characters. The catalog directory format caps the name string length at >0A
; (=10) - see the "L=>xx String length (max. >0A)" note in fm.callbacks.dir.asm
; - and js99er's disk image enforces the same 10-character cap, so the producer
; side cannot emit longer names. fnlist is filled only from catalog records
; (fm.dir.callback2), never from user input, so 127*11 = 1397 is an exact fit.
;-------------------------------------------------------------------------------
cat.sizelist      equ  cat.top + 1668  ; Filesize string list (635=127*5: length + 4 digits)
cat.fnlist        equ  cat.top + 2303  ; Filename string list (1397=127*11: length + <=10 chars)
cat.size          equ  3700            ; Catalog total size
;-------------------------------------------------------------------------------
; Search results index for rows        @>f100-f4ff                  (1024 bytes)
;-------------------------------------------------------------------------------
edb.srch.idx.rtop   equ  >f100         ; Search match index for rows
edb.srch.idx.rsize  equ  1024          ; Size of search match index for rows
;-------------------------------------------------------------------------------
; Search results index for columns     @>f500-f6ff                   (512 bytes)
;-------------------------------------------------------------------------------
edb.srch.idx.ctop   equ  >f500         ; Search match index for columns
edb.srch.idx.csize  equ  512           ; Size of search match index for columns
;-------------------------------------------------------------------------------
; Heap & Strings area                  @>f700-f8ff                   (512 bytes)
;-------------------------------------------------------------------------------
heap.top          equ  >f700           ; Current filename        (80)
ram.msg1          equ  heap.top + 80   ; txt.hint.memstat        (80)
ram.msg2          equ  heap.top + 160  ; txt.hint.lineterm       (80)
tv.printer.fname  equ  heap.top + 240  ; Default printer         (80)
tv.clip.fname     equ  heap.top + 320  ; Default clipboard       (80)
tv.cat.fname      equ  heap.top + 400  ; Default catalog device  (80)
heap.free         equ  heap.top + 480  ; **free** up to >f8ff
;-------------------------------------------------------------------------------
; Command buffer                       ; @>f900-f9ff                 (256 bytes)
;-------------------------------------------------------------------------------
cmdb.top          equ  >f900           ; Top of command history buffer
cmdb.size         equ  256             ; Command buffer size  
;-------------------------------------------------------------------------------
; Favorites structures                @>fa00-ff1f                 (1312 bytes)
;-------------------------------------------------------------------------------
* Owned by the cfg modules: only cfg.fav.* writes this structure, which is
* what makes its fields safe targets for an entry in the settings table.
* Fields are word-aligned; the length-prefixed strings hold bytes.
cfg.fav.struct      equ  >fa00         ; Structure begin
cfg.fav.count       equ  cfg.fav.struct
                                       ; Entries in the list (0-20)
cfg.fav.fname       equ  cfg.fav.struct + 2
                                       ; Device and filename of the favorites (62)
cfg.fav.list        equ  cfg.fav.struct + 64
                                       ; Entries in the order flagged (20 x 62)
cfg.fav.index       equ  cfg.fav.struct +1304
                                       ; Entry being read from/written to the list
cfg.fav.walk        equ  cfg.fav.struct +1306
                                       ; Pointer walking through the favorites list
cfg.fav.steps       equ  cfg.fav.struct +1308
                                       ; Entries left to shift in the list
cfg.fav.src         equ  cfg.fav.struct +1310
                                       ; First character of a path read from file
cfg.fav.pending     equ  cfg.fav.struct +1312
                                       ; List changed; task.fav.save writes the file
cfg.fav.free        equ  cfg.fav.struct +1314
                                       ; End of structure
;-------------------------------------------------------------------------------
; File preview (catalog browser)        @>ff22-ff7b                 ( 90 bytes)
;-------------------------------------------------------------------------------
* Owned by the preview routines: fm.browse.fname.set arms a request on every
* selection change, the TMGR slot 6 task (task.file.preview) hands it to
* fm.browse.preview (bank 6), which renders the selected file into the preview
* pane. pv.on doubles as the PREVIEW setting's variable, so the cfg modules
* write it too - nothing else does.
pv.on             equ  >ff22         ; Preview mode on (>FFFF) / off (0)
pv.pending        equ  >ff24         ; Preview request pending (>FFFF)
pv.idx            equ  >ff26         ; Catalog index the request was armed for
pv.row            equ  >ff28         ; Preview pane row being rendered
pv.buf            equ  >ff2a         ; Record buffer (82: guard word, length byte, 80 data)
pv.free           equ  >ff7c         ; End of structure
;-------------------------------------------------------------------------------
; FREE                                 ; @>ff7c-ffff                 (132 bytes)
;-------------------------------------------------------------------------------
free.size         equ  132             ; Free space size
