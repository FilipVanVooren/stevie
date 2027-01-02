* FILE......: split.engine.asm
* Purpose...: Split-view core engine — engage, lens paint, identity strips

***************************************************************
* Split-view engine (WIP-split-view.md S1 stage 2)
***************************************************************
* Bank 9 hosts the whole split family (S0 residency plan §15.8:
* the ram.resident chain crashed the boot on ANY addition —
* measured twice at stage 1 — so bank 9 is the home). Internal
* calls between split routines are LOCAL (zero stub cost); the
* cross-bank faces are wired through the vector registry:
*   split.engage        <- bank-1 key prescan (FCTN+N)
*   split.paint         <- bank-8 edb.file.activate gate (mode!=0)
*   split.copy.pane     <- bank-4 refresh-pane gate (fb.dirty path)
*   split.render.strips <- bank-4 statlines gate (top line)
*
* Engine shape (S0 GO design, §15.4): ONE fb struct/image is the
* current LENS; the inactive pane renders STATIC from its last
* painted SIT rows. Lens switches reuse edb.file.activate — its
* table.save/load pair round-trips the view anchors (topline/
* column/vwco/fbrow ride the FCB snapshot, equ.asm edb.fcb.*), so
* NO new persistent view storage exists or is needed. The house
* no-stale-pointer rule holds verbatim (edb.find.replace.asm:219:
* "addressed through @fb.top.ptr instead of keeping pointers
* alive") — every consumer re-reads resident words at the point
* of use; nothing caches a framebuffer pointer.
*
* CARRY CONVENTION (the hard-won rule of this module — xas99 has
* NO *stack+N random access, generated stubs measurably eat
* tmp0-tmp4 (dialog.loadbuf.panel's MEASURED note), and the far
*jump trampoline contract overwrites tmp0-tmp2): NOTHING lives
* in a tmp register or a stack-frame offset across a call. State
* crosses calls by one of exactly three carriers:
*   1. RESIDENT RELOAD — tv.split.* / edb.slot.num are stable
*      mid-chain; every routine re-derives what it needs at the
*      point of use.
*   2. PARM-BLOCK SQUATTING with phase ownership: parm words no
*      callee in the current chain contractually writes. The
*      engage walk owns parm3-6 for its duration; copy.pane owns
*      parm4-8 for its; strip.one owns parm4-6 and reads parm3.
*      Phases are strictly sequential (cooperative execution —
*      nothing interleaves mid-call, fb.dumpdirty.asm header), so
*      ownership never overlaps, and every owner commits its live
*      values to RESIDENT words (tv.split.*) before any later
*      phase can squat the carriers.
*   3. SINGLE-WORD STACK PARK — dect stack/mov now, *stack+ pop
*      later (fb.restore's proven shape). split.paint uses it (the
*      cursor YX across the body) and, since WIP §16.10, so does
*      render.strips (parking @wyx around strip segment draws).
* ZERO new resident RAM is allocated anywhere in this module.
*
* Layout (S0-measured pools, D3 strip-styled separator, D5 floors):
*   row 0            : pane-A identity strip
*   rows 1..posa     : pane-A text   (budgetA = posA, source of truth)
*   row  posa+1      : pane-B identity strip (strip-styled separator)
*   rows ..posa+1+bB : pane-B text   (budgetB absorbs the slack row)
*   botrow           : SHARED bottom chrome (unchanged)
* Budgets come from split.calc.budget EVERY time they are needed
* (prerequisite P1: derive from fb.scrrows.max minus deductions,
* never trust fb.scrrows through the lazy-shrink window).
*
* STAGE 3b ARCHITECTURE NOTE (mirror-image pipeline, WIP §16.6/
* §16.8): the frame-buffer image is a PERMANENT LAYOUT MIRROR —
* rows 0..budA-1 pane-A text, row posa the strip-B exclusion row
* (window-relative flags never index it), rows posa+1.. pane-B
* text. @fb.top.ptr carries the active lens's shift (staged here in
* split.paint; reset self-heals via fb.init + tv.reset seeds), so
* every window-relative consumer — the calc.pointer edit family,
* unpack, the bounded refresh — addresses the ACTIVE pane's band
* with zero edits. Three resident words carry the conversion terms
* (tv.split.wxyoff/dstooff/budlim, equ.asm); the machinery hunks
* live in fb.refresh (bounded render), vdp.cursor.tat.fb (TAT row
* offset) and fb.dumpdirty/fb.vdpdump (SIT dst offset staged across
* the farjump + full-dump base override). Deviation from the §16.6
* sketch, derived and disclosed in §16.8: NO cached budget words —
* budlim is staged by paint from the calc.budget call paint already
* makes — and markrow stays UNTOUCHED (window-relative flags +
* shifted base compose correctly; the design's imgoff-add hunk
* would double-shift against the shifted dumpdirty source).
*
* Runtime-row drawing note: @at/putat take ASSEMBLE-TIME inline
* coordinates (pane.topline/errline use them only for constants);
* strip rows depend on posA at RUNTIME, so every dynamic-row draw
* positions the cursor through @wyx (the fb.restore idiom:
* YX = row<<8 | col) and emits with xutst0. vdp.colors.line takes
* the row as @parm2 (runtime-safe). Emission is SEGMENT-WISE with
* explicitly computed columns — nothing relies on xutst0 cursor
* auto-advance.
********|*****|*********************|**************************

***************************************************************
* split.engage
* Engage the stacked split: bind the two panes, lay out, paint
***************************************************************
* bl @split.engage          (via the bank-1 stub from the FCTN+N
*                            prescan in edk.key.process; the
*                            prescan consumes the key and exits
*                            through the debounce idiom — this
*                            routine simply returns)
*--------------------------------------------------------------
* INPUT
* none — resident state only:
*   edb.slot.num / edb.table.limit / edb.special.file /
*   tv.error.visible / tv.ruler.visible
* OUTPUT
* engaged: tv.split.mode=1, aslot=current slot, bslot=first other
* occupied slot (deterministic v1 rule — RATIFIED per owner ruling
* 2027-01-01: accept v1; picker-targeted open-B stays the staged
* destination, queued as fast-follow),
* posa=budgetA, active=0 (focus stays where the user was), both
* pane regions painted, both strips drawn. Refusals leave mode=0
* untouched and raise an honest info-pane hint (§7 refusal rule).
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). Walk state rides parm3-6 (carry
* convention 2): parm3=count, parm4=bslot, parm5=cur, parm6=s.
* The BIND step commits parm4/parm5 into tv.split.aslot/bslot
* BEFORE the pre-paint calls squat the parm words — the dance
* afterwards re-reads the bindings from the resident words, never
* from the carriers.
*--------------------------------------------------------------
* Remarks
* Guard order (cheapest first): already-on idempotence (holding
* the chord self-limits: the first press engages, repeats hit
* this gate and return silently — FCTN+N types nothing, S0
* census), error/info pane up (interim refusal — §7 coexistence
* with a LIVE split is stage-4 territory), special file (§6
* auto-collapse arrives with detach at stage 4; refusal is the
* honest interim), occupancy walk, ruler off (D4: hidden in
* split v1 — clearing the flag also retires the stale ruler SIT
* row, which pane A's first text row overpaints), budget (P1
* derivation; refusal -> hint).
*
* The paint dance reuses activate TWICE (to bslot, back to aslot):
* each call snapshots the outgoing view into its FCB, loads the
* target, and — through the bank-8 mode gate — paints the TARGET's
* pane region instead of the single-view full restore. Starting
* from the pre-painted pane-A region, the sequence ends with
* lens == pane A == tv.split.active, both regions painted, and
* zero duplicated swap logic. Intermediate frames hold lens=B
* while focus-owner=A; cooperative execution makes that invisible.
********|*****|*********************|**************************
split.engage:
        .pushregs 4
        ;------------------------------------------------------
        ; (G0) Editor focus only — the bank-1 dispatcher gate cannot
        ; afford the focus test (single-digit spare), so it rides
        ; here where bytes are cheap. Dialogs/clock hold another
        ; focus value; FCTN+N under them stays inert downstream.
        ;------------------------------------------------------
        mov   @tv.pane.focus,tmp0
        ci    tmp0,pane.focus.fb
        jeq   split.engage.g0ok      ; editor: proceed (short forward)
        b     @split.engage.exit     ; not the editor: silent skip (B carries it)
split.engage.g0ok:
        ;------------------------------------------------------
        ; (G1) Already engaged? TOGGLE-CLOSE — owner ruling Jan 1
        ; evening: FCTN+N is an OPEN/CLOSE toggle; a fresh press at
        ; mode!=0 collapses the split through split.detach.user
        ; below. SUPERSEDES the stage-3 SWITCH ratification that
        ; used to live here (the old banner recorded switch as THE
        ; ratified FCTN+N behaviour; the owner overrode that —
        ; supersession logged in the detach lane prep notes §0).
        ; Fresh-press-only firing stays structural: the intercept
        ; lives at the repeat engine's new-press label with the
        ; kb.repeat.key dedup, so a hold cannot flap the toggle.
        ; NO error/info-pane gate on this branch — a deliberate
        ; deviation from the old G1' silent skip, which guarded
        ; SWITCH lens-dance semantics only (§7 rationale); close is
        ; the escape hatch and WORKS under the info/error pane
        ; (detach lane LANE-PREP §5, disclosed deviation).
        ;------------------------------------------------------
        abs   @tv.split.mode
        jeq   split.engage.go         ; mode==0 -> ENGAGE path (short forward)
        b     @split.detach.user      ; mode!=0 -> USER CLOSE (B carries the distance)
        ;------------------------------------------------------
        ; SPLIT-GATED ^N CONTEXTUAL CYCLE — cycle-chord fast-follow
        ; lane (Jan-2 owner ratification). Entry contract: the LEGACY
        ; gutter action's own entry diverts here (tail-hop via the
        ; registry stub) only when the split is engaged, editor-focused,
        ; dialog-free and overlay-free; this body then runs the
        ; preserved stage-3 pane-cycle machinery below. The four gates
        ; are re-checked engine-side per the engine-owns-gates law
        ; (states are stable within one key event, so a miss is
        ; unreachable through shipped callers — but every exit still
        ; unwinds cleanly: the silent-skip leaves through the very same
        ; balanced exit engage's own G0 uses).
        ;------------------------------------------------------
split.cycle.key:
        .pushregs 4
        mov   @tv.pane.focus,tmp0
        ci    tmp0,pane.focus.fb
        jne   split.cycle.key.skip          ; editor focus only
        mov   @cmdb.dialog,tmp0
        jne   split.cycle.key.skip          ; a dialog owns its keys (T2)
        abs   @tv.error.visible             ; overlay up: refuse the lens swap
        jne   split.cycle.key.skip          ; (engage-G2 lineage; T2b proved it)
        abs   @tv.split.mode
        jeq   split.cycle.key.skip          ; split off: nothing to cycle
        b     @split.switch.go              ; CONSUME the dormant machinery
split.cycle.key.skip:
        b     @split.engage.exit            ; silent skip, balanced unwind
        ;------------------------------------------------------
        ; DORMANT SWITCH MACHINERY — owner deferral record: KEPT
        ; VERBATIM below, UNREACHABLE BY CONSTRUCTION since the G1'
        ; retarget (nothing branches to split.switch.* any more).
        ; Focus-cycling is DEFERRED ('toggle-only v1', Jan 1 ruling):
        ; the bottom pane is intentionally VIEW-ONLY until a future
        ; ruling; deletion only under byte pressure (none expected
        ; at bank 9's spare).
        ;------------------------------------------------------
        ;--- toggle tv.split.active, then dance the lens onto it ---
split.switch.go:
        mov   @tv.split.active,tmp0
        ci    tmp0,1
        jeq   split.switch.toA        ; active==B -> switch to A
        mov   @tv.split.bslot,tmp1    ; active==A -> switch to B
        li    tmp0,1
        b     @split.switch.store
split.switch.toA:
        clr   tmp0
        mov   @tv.split.aslot,tmp1
split.switch.store:
        mov   tmp0,@tv.split.active
        mov   tmp1,@parm1
        bl    @edb.file.activate      ; bank-8 stub: the gate paints strips
        ; + cursor for the freshly activated pane (paint owns the
        ; binding match; our slots always match by construction)
        b     @split.engage.exit      ; B carries the distance (xas99
        ; conditional branches run short-range; the panel "range
        ; relay" rule).
split.engage.go:
        ;------------------------------------------------------
        ; (G2) Error/info pane up? Interim refusal.
        ;------------------------------------------------------
        abs   @tv.error.visible
        jeq   split.engage.spec
        li    tmp0,split.msg.pane
        b     @split.engage.hint       ; B carries the distance (range rule)
        ;------------------------------------------------------
        ; (G3) Special file displayed? §6 disables split there.
        ;------------------------------------------------------
split.engage.spec:
        c     @edb.special.file,@const.0
        jeq   split.engage.walk
        li    tmp0,split.msg.spec
        b     @split.engage.hint       ; B carries the distance (range rule)
        ;------------------------------------------------------
        ; (G4) Occupancy walk over 0..edb.table.limit-1 — NATIVE
        ; table read (stage 3 rewrite): map the FCB table page with
        ; the sams.gc _gc.ton/_gc.toff idiom (proven reachable from
        ; bank 9) and apply edb.file.bufrow's OWN eligibility test
        ; — raw FCB state == >ffff means in use; anything else is
        ; "(free)" exactly as the ^K buffer list renders it.
        ; MEASURED why not slotsDirty: the cross-bank hop from this
        ; nested-farjump context returns CORRUPTED results (value 1
        ; for a slot the buffer list shows as FREE), which bound a
        ; phantom slot and crashed the activate dance on first edit
        ; (reproduced deterministically, single-file fixtures).
        ; Count in-use slots (parm3), pick pane B as the FIRST
        ; in-use slot other than the current one (parm4),
        ; cur = edb.slot.num-1 (parm5), walk cursor (parm6),
        ; running state-word address (parm7, stepped by slotsize).
        ;------------------------------------------------------
split.engage.walk:
        clr   @parm3                 ; count
        li    tmp0,split.unbound
        mov   tmp0,@parm4            ; bslot unset
        mov   @edb.slot.num,tmp0
        dec   tmp0
        mov   tmp0,@parm5            ; cur
        clr   @parm6                 ; s = 0
        ;--- map the table page (_gc.ton verbatim shape) ---
        li    tmp0,edb.table.page
        li    tmp1,edb.table.win
        bl    @xsams.page.set
        ;--- running address: slot0's state word ---
        li    tmp0,edb.table.win + edb.table.slot0 + edb.fcb.state
        mov   tmp0,@parm7
split.engage.loop:
        mov   @parm7,tmp0
        mov   *tmp0,tmp0             ; raw FCB state word
        ci    tmp0,>ffff
        jne   split.engage.next      ; not >ffff: "(free)" per bufrow - skip
        ;--- count++ ---
        mov   @parm3,tmp1
        inc   tmp1
        mov   tmp1,@parm3
        ;--- candidate? bslot unset AND s != cur ---
        mov   @parm4,tmp1
        ci    tmp1,split.unbound
        jne   split.engage.next      ; already chosen
        mov   @parm6,tmp2
        c     tmp2,@parm5
        jeq   split.engage.next      ; the current slot is not pane B
        mov   @parm6,tmp1
        mov   tmp1,@parm4            ; bslot = s
split.engage.next:
        ;--- step the running address one slot record ---
        mov   @parm7,tmp0
        ai    tmp0,edb.table.slotsize
        mov   tmp0,@parm7
        mov   @parm6,tmp0
        inc   tmp0
        mov   tmp0,@parm6            ; s++
        c     tmp0,@edb.table.limit
        jl    split.engage.loop
        ;--- unmap: restore the index window from its shadow
        ;(_gc.toff verbatim shape). MUST precede every verdict path
        ;below — a stuck-mapped window corrupts later draws.
        mov   @tv.sams.b000,tmp0
        li    tmp1,edb.table.win
        bl    @xsams.page.set
        ;------------------------------------------------------
        ; Need >= 2 in-use slots AND a chosen pane B.
        ;------------------------------------------------------
        mov   @parm3,tmp0
        ci    tmp0,2
        jlt   split.engage.need2
        mov   @parm4,tmp0
        ci    tmp0,split.unbound
        jeq   split.engage.need2
        ;------------------------------------------------------
        ; (G5) Ruler off (D4) — BEFORE the budget call so the
        ; pool derivation sees the same flag state. The old value
        ; rides parm7 so the budget-refusal path puts it back
        ; (otherwise a refusal left the ruler hidden for good —
        ; the disclosed G5 wart, fixed at stage 3).
        ; Stage 3b adds the line-number gutter to the same hide-and-
        ; restore dance (parm8 carrier): PROVISIONAL engineering call —
        ; the gutter composite numbers rows from topline+image-row,
        ; which cannot be correct for pane-B band rows while the mirror
        ; offset exists (WIP §16.8); the ruler precedent (D4) is the
        ; sanctioned shape. Owner ratification pending; flagged in the
        ; stage report.
        ;------------------------------------------------------
        mov   @tv.ruler.visible,tmp0
        mov   tmp0,@parm7
        clr   @tv.ruler.visible
        mov   @tv.linenum.visible,tmp0
        mov   tmp0,@parm8
        clr   @tv.linenum.visible
        ;------------------------------------------------------
        ; (G6) Budgets (P1 first-principles derivation).
        ;------------------------------------------------------
        bl    @split.calc.budget     ; LOCAL (same bank) - no stub
        abs   @outparm1               ; >ffff OK / >0000 refuse (CI takes no memory operand)
        jeq   split.engage.room
        ;------------------------------------------------------
        ; Bind: A = current slot, B = chosen, focus stays A.
        ; THE COMMIT: parm4/parm5 die into resident words HERE,
        ; before anything downstream may squat the carriers.
        ;------------------------------------------------------
        mov   @parm5,tmp0
        mov   tmp0,@tv.split.aslot
        mov   @parm4,tmp0
        mov   tmp0,@tv.split.bslot
        mov   @outparm2,tmp0
        mov   tmp0,@tv.split.posa    ; §9: posA = nominal half
        clr   @tv.split.active       ; pane A owns focus
        li    tmp0,split.mode.stack
        mov   tmp0,@tv.split.mode    ; strict 1 (not seto's >ffff)
        ;------------------------------------------------------
        ; Stage 3b: the stage-2 honest BLANK is superseded — the
        ; mirror-image pipeline renders real content into BOTH bands
        ; through the dance below (each gated activate stages its lens
        ; geometry in split.paint and fb.restore's bounded refresh
        ; renders the band into the image; the dump paths carry it to
        ; the screen). Image row posa (strip B's row) keeps stale bytes
        ; in the image — the flag-exclusion rule (WIP §16.6 item 5
        ; option (a): window-relative flags never index it) keeps
        ; PARTIAL dumps off it, and a FULL dump's brief smear over the
        ; strip is repainted the SAME frame (the dump section raises
        ; status.dirty -> the statlines pass redraws both strips right
        ; after). Strips first, then the dance. The dance targets come
        ; from the RESIDENT bindings.
        ;------------------------------------------------------
        bl    @split.render.strips
        mov   @tv.split.bslot,tmp0
        mov   tmp0,@parm1
        bl    @edb.file.activate     ; gate paints pane B region
        mov   @tv.split.aslot,tmp0
        mov   tmp0,@parm1
        bl    @edb.file.activate     ; gate paints pane A; lens back on A
        jmp   split.engage.exit
        ;------------------------------------------------------
        ; Refusal hints (info pane — the save-all channel).
        ;------------------------------------------------------
split.engage.need2:
        ;--- AUTO-SECOND-PANE provision detour -----------------------
        ; Commissioned owner feature (filed request "auto-open second
        ; pane"; design + pricing: delegations/split-auto-second/
        ; IMPL-DESIGN.md §3, option (a)). Count<2 at entry means the
        ; census holds exactly ONE allocated slot - the focused one -
        ; so every ring neighbour is structurally FREE (P5 census
        ; proof, tests/cases/splitview.autoSecond.test.cjs).
        ; Single-step-with-wrap: idx = cur+1 mod limit; the ring
        ; iterator is unnecessary for the one-free-slot state
        ; (SEAM-PRICE.md §4 collapse proof). limit==1 self-pair guard
        ; keeps the legacy refusal STRUCTURAL for FILES=1 - no
        ; special-case branch (idx can only equal cur when the wrap
        ; lands on itself).
        mov   @parm5,tmp0                  ; cur (walk carrier, still live)
        inc   tmp0                         ; next ring position
        c     tmp0,@edb.table.limit
        jlt   split.engage.autosec.idx     ; under limit: keep it
        clr   tmp0                         ; cur+1 == limit -> #1 (one
                                           ; subtract suffices: cur < limit)
split.engage.autosec.idx:
        c     tmp0,@parm5
        jeq   split.engage.need2.refuse    ; self-pair (limit==1): legacy
        mov   tmp0,@parm2                  ; carve request (@parm1 unused
                                           ; on the target path -
                                           ; dialog.bufs.asm:455 precedent)
        mov   @parm5,tmp2                  ; FOCUS-HOLD park (seq-84 ruling b,
                                           ; spec-conformance): stash the pre-
                                           ; provision cur. tmp2 — NOT tmp0/tmp1:
                                           ; the sentinel idiom below rewrites
                                           ; both. prepare's .pushregs 4 protects
                                           ; workspace regs across the far call.
        bl    @edb.file.prepare            ; home: bank 8, slot 7 - called
                                           ; via the bank-9 trmp stub
                                           ; record (WIP §15
                                           ; target path: flushrow +
                                           ; snapshot-outgoing + bitmap
                                           ; rebuild + claim/count++)
        mov   @outparm1,tmp0
        ; Sentinel test by EQUALITY, not ordering (fm.loadfile.asm:57-69
        ; law: the fffe/ffff family straddles the signed boundary; an
        ; ordering jump misroutes small slot indices). Both sentinels
        ; mean "no fresh slot" - the refusal below stays reachable for
        ; the truly-stuck class instead of being deleted.
        ci    tmp0,>fffe
        jeq   split.engage.need2.refuse
        li    tmp1,>ffff
        c     tmp0,tmp1
        jeq   split.engage.need2.refuse
        ; Restore the resident lens to the ORIGINAL buffer BEFORE re-entering:
        ; prepare's target path leaves cur ON the carved slot, which would make
        ; the walk pair A=created. Restoring first keeps the ratified premise
        ; "provisioning never moves focus" TRUE structurally: cur=original at
        ; pairing ⇒ A=original/B=created, the dance ends "lens back on A",
        ; and the cursor stays where the user was editing. Index re-derived
        ; from the parked word only - no state-word-as-index anywhere (DP-1
        ; discipline); the bank-9 activate stub record already exists.
        mov   tmp2,@parm1                  ; the ORIGINAL slot (parked above)
        bl    @edb.file.activate           ; lens back where the user edits
        ; Provisioned: re-enter the walk head, which re-initializes
        ; every carrier (:265-272) and lets the pairing loop discover
        ; the new slot by recount - zero pairing logic duplicated, and
        ; the truly-stuck retention becomes structural rather than
        ; hoped-for. Long-form unconditional branch (range rule).
        b     @split.engage.walk
split.engage.need2.refuse:
        li    tmp0,split.msg.need2
        b     @split.engage.hint       ; B carries the distance (range rule)
split.engage.room:
        mov   @parm7,tmp0
        mov   tmp0,@tv.ruler.visible   ; refusal: ruler goes back as found
        mov   @parm8,tmp0
        mov   tmp0,@tv.linenum.visible ; refusal: gutter goes back as found (3b)
        li    tmp0,split.msg.room
        b     @split.engage.hint       ; B carries the distance (range rule)
split.engage.hint:
        ;------------------------------------------------------
        ; Refusal-hint staging (stage 3b DEFECT FIX, probe-proven):
        ; info.display runs in BANK 6 and the stub hop swaps banks
        ; BEFORE it dereferences @parm1 — a pointer at this module's
        ; bank-9 stria then reads bank-6 ROM at the same offset
        ; (measured: tv.error.msg filled with garbage glyphs instead
        ; of the hint; latent since stage 1 because the hint TEXT was
        ; never asserted until the 3b suite). Stage the message into
        ; RAM first — the edk.act.save.all shape for this exact
        ; consumer ([len][chars] at rambuf+24, len = char count).
        ; FLAT-COPY discipline per the error.display Remarks: nothing
        ; between bl @xpym2m and the frame exit may rely on r11 (its
        ; aligned-copy return path measurably does not preserve r11);
        ; bl @info.display re-establishes r11 itself and .popregs reads
        ; the STACK slot, so this sequence stays r11-free. The CONFIG
        ; bit-0 clear mirrors save.all (odd-source copy flag).
        ;------------------------------------------------------
        movb  *tmp0,tmp2             ; length byte (error.display read idiom)
        srl   tmp2,8                 ; right-align
        inc   tmp2                   ; + prefix: the copy includes the length byte
        li    tmp1,rambuf+24         ; dst: save.all's proven slot layout
        bl    @xpym2m                ; tmp0 = src (stria), len+1 bytes
        andi  config,>7fff           ; clear the odd-source CONFIG bit
        li    tmp0,rambuf+24
        mov   tmp0,@parm1
        bl    @info.display          ; bank-9 stub (existing record)
split.engage.exit:
        .popregs 4                   ; Pop registers and return to caller

***************************************************************
* split.paint
* Activate-gate body: paint the freshly activated lens into its
* pane region instead of the single-view full restore.
***************************************************************
* Called from the edb.file.activate mode gate (bank 8) for EVERY
* activate while the split is engaged — the gate tests ONLY the
* mode flag (bank 8 sits at its ceiling; the direct rom.farjump
* form keeps it to a handful of bytes). This routine owns the
* binding-match decision AND the stage-3b mirror staging:
*   - bound-pane activate: stage the lens geometry (@fb.top.ptr
*     shift, wxyoff/dstooff/budlim) for the TARGET pane, consume the
*     stale partial-dump state, then repaint through the standard
*     fb.restore composition — whose fb.refresh call is now
*     band-bounded (stage-3b hunk) and renders the freshly loaded
*     lens into its band of the layout mirror. The dump paths carry
*     the image to the screen (dumpdirty dst-offset hunk + the
*     full-dump base override);
*   - FOREIGN activate: STAGE 4a pane-target (SEAM-ANALYSIS §4 Option 1):
*     classify the foreign target with the NATIVE eligibility idiom and,
*     when it resolves, commit the FOCUSED pane's binding word to the
*     target slot so the rebind stages through the normal path below —
*     activation acts INTO the focused pane without dropping the split;
*     anything unresolvable keeps the pre-4a honest degradation (unstage
*     to full-window addressing + standard fb.restore full repaint);
*   - degenerate budgets mid-session: same honest degradation as the
*     foreign path (§7 coexistence proper is stage-4c territory).
*--------------------------------------------------------------
* INPUT
* @parm1 = cursor YX (row<<8 | col), rebuilt by the caller
*         exactly like the fb.restore contract (WIP §24). The
*         window-relative invariant HOLDS: hardware placement rides
*         the vdp.cursor.tat.fb wxyoff hunks.
* OUTPUT
* mirror geometry staged for the resolved lens, the band rendered
* into the image, both strips redrawn, stale partial-dump state
* consumed, cursor placed per @parm1 (fb.restore tail).
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4); the cursor YX rides the single-word
* stack park (carry convention 3 — fb.restore's proven shape)
* across the body. copy.pane/render.strips own parm3-8 beneath
* this routine; nothing here squats parm words itself — EXCEPT the
* sanctioned fb.restore chain (parm1 = the parked YX consumed at
* its entry; render.strips runs AFTER it so the colors.line parm1
* squatting cannot race the YX).
********|*****|*********************|**************************
split.paint:
        .pushregs 4
        dect  stack
        mov   @parm1,*stack          ; park the cursor YX
        ;------------------------------------------------------
        ; Binding-match decision (moved here from the bank-8 gate
        ; to keep that bank inside its guard). Match -> paint the
        ; region below. MISMATCH (foreign activate mid-split) ->
        ; STAGE 4a pane-target classification (below): a resolvable
        ; in-use target rebinds the FOCUSED pane and stages normally;
        ; anything else degrades gracefully — hand the cursor YX back
        ; to the standard single-view full restore via the existing
        ; bank-4 export, so the screen never lies about which buffer
        ; is resident.
        ;------------------------------------------------------
        mov   @edb.slot.num,tmp0
        dec   tmp0
        c     tmp0,@tv.split.aslot
        jeq   split.paint.go
        c     tmp0,@tv.split.bslot
        jeq   split.paint.go
        ;------------------------------------------------------
        ; MISMATCH — STAGE 4a PANE-TARGET (delegations/stage4a/
        ; SEAM-ANALYSIS.md §4 Option 1; owner contract: activation acts
        ; INTO the focused pane without dropping the split). Classify
        ; the foreign target with the NATIVE eligibility idiom — the
        ; engage G4 walk's mapped-table shape; NEVER slotsDirty from
        ; here: paint runs AS a farjump target and the cross-bank stub
        ; return corrupts in this nested context (L2 lesson, engage
        ; comment above). Then commit the FOCUSED pane's binding word
        ; := target slot (DP-1): ONE word moves per operation — "never
        ; auto-rebind both panes" holds structurally; the evicted buffer
        ; stays alive in its old slot (activate already snapshotted it
        ; out; no close calls on this path). Staging re-derives every
        ; term from resident words afterwards (carry convention 1).
        ;------------------------------------------------------
        li    tmp0,edb.table.page
        li    tmp1,edb.table.win
        bl    @xsams.page.set           ; engage G4 precedent: bank-9 reach proven
        mov   @edb.slot.num,tmp0        ; re-derive cur — nothing rides a
        dec   tmp0                      ; carrier across the page.set call
        sla   tmp0,8                    ; slot * 256
        li    tmp1,edb.table.win + edb.table.slot0
        a     tmp0,tmp1                 ; &slot record (sum lands in op2)
        ai    tmp1,edb.fcb.state
        mov   *tmp1,tmp0                ; raw FCB state word
        dect  stack
        mov   tmp0,*stack               ; [state] — park across the unmap hop
                                        ; (buf.jump's table-read parking idiom)
        mov   @tv.sams.b000,tmp0        ; unmap MUST precede every verdict
        li    tmp1,edb.table.win        ; path — a stuck-mapped window
        bl    @xsams.page.set           ; corrupts later draws (engage G4 law)
        mov   *stack+,tmp0              ; the state word
        ci    tmp0,>ffff
        jne   split.paint.foreign       ; not in use: honest degradation stands
        ;--- B2 FIX (informative-red attribution, delegations/stage4a/
        ;B2-RECEIPT.md §1): re-derive the TARGET SLOT INDEX after the
        ;verdict — tmp0 carries the raw STATE word now, and the commit
        ;below must never consume it as an index (carry convention 1:
        ;nothing rides a carrier across the mapped-table reads). The
        ;re-derivation shape is the engage-G4 walk's own (same two
        ;instructions, same source word).
        mov   @edb.slot.num,tmp0
        dec   tmp0                      ; cur = target slot index
        ;--- DP-1 commit: the FOCUSED pane follows the target ---
        mov   @tv.split.active,tmp1
        jeq   split.paint.rebind.a
        mov   tmp0,@tv.split.bslot      ; focus B: pane B's binding moves
        b     @split.paint.rejoin
split.paint.rebind.a:
        mov   tmp0,@tv.split.aslot      ; focus A: pane A's binding moves
split.paint.rejoin:
        b     @split.paint.go           ; staging re-derives lens identity,
                                        ; budgets and mirror geometry as usual
        ;------------------------------------------------------
        ; Honest degradation (the pre-4a default path, kept as the
        ; fallback for anything the classification cannot resolve):
        ; unstage the mirror to full-window addressing, THEN hand the
        ; cursor YX to the standard single-view full restore via the
        ; existing bank-9 stub record, so the screen never lies about
        ; which buffer is resident. Our parked YX word must still come
        ; off our frame: pop-and-discard.
        ;------------------------------------------------------
split.paint.foreign:
        bl    @split.paint.unstage   ; LOCAL: full-window degradation staging
        bl    @fb.restore            ; bank-9 stub record (registry:
        ; fb.restore -> bank-4 slot 6, same target as the existing
        ; bank1/3/8 records)
        mov   *stack+,tmp0
        jmp   split.paint.exit
        ;------------------------------------------------------
        ; Fresh budgets (P1 — never fb.scrrows); degenerate geometry
        ; degrades the honest way (below) instead of keeping stale
        ; shifted coordinates alive.
        ;------------------------------------------------------
split.paint.go:
        bl    @split.calc.budget     ; LOCAL
        abs   @outparm1               ; >ffff OK / >0000 refuse (CI takes no memory operand)
        jne   split.paint.stage      ; OK: adjacent fall-in (short range)
        b     @split.paint.degrade   ; refuse: B carries the distance (range rule)
        ;------------------------------------------------------
        ; Mirror-geometry staging (stage 3b). Lens identity is
        ; RE-DERIVED from resident state (carry convention 1 — no
        ; carrier: edb.slot.num-1 IS the just-loaded target).
        ;------------------------------------------------------
split.paint.stage:
        mov   @edb.slot.num,tmp0
        dec   tmp0
        c     tmp0,@tv.split.bslot
        jeq   split.stage.b
        ;--- pane-A lens: base restored, offsets zero (addressing
        ; byte-compatible with mode=0), budlim = budA ---
        li    tmp0,fb.top
        mov   tmp0,@fb.top.ptr
        clr   @tv.split.wxyoff
        clr   @tv.split.dstoff
        mov   @outparm2,tmp0
        mov   tmp0,@tv.split.budlim
        jmp   split.stage.done
        ;--- pane-B lens: imgoff = posa+1; wxyoff = imgoff<<8;
        ; dstoff = imgoff*colrow; base shifted; budlim = budB ---
split.stage.b:
        mov   @tv.split.posa,tmp0
        inc   tmp0                   ; imgoff
        mov   tmp0,tmp1
        sla   tmp1,8
        mov   tmp1,@tv.split.wxyoff  ; cursor-TAT row offset (YX row field)
        mpy   @fb.colsline,tmp0      ; house convention: 16-bit product -> tmp1
        mov   tmp1,@tv.split.dstoff  ; SIT dst offset (colsline==colrow==80 all modes)
        li    tmp0,fb.top
        a     tmp1,tmp0              ; shifted base = fb.top + imgoff*pitch (sum in op2)
        mov   tmp0,@fb.top.ptr
        mov   @outparm3,tmp0         ; budB absorbs the slack row
        mov   tmp0,@tv.split.budlim
split.stage.done:
        ;------------------------------------------------------
        ; Stage-3c ENTRY CLAMP (WIP §16.8 inventory, "cursor/band bound
        ; clamping"): the activated lens restores fb.row from its FCB
        ; snapshot, which can predate the split geometry — an escaped row
        ; walks further out on the first move key (and with lens B staged
        ; it addresses past the image end entirely). Clamp into the band
        ; here so NO consumer ever observes an out-of-band cursor row.
        ; The caller-built YX (@parm1) is re-staged to match when the clamp
        ; bites: activate rebuilt it from the UNCLAMPED fb.row before the
        ; farjump and fb.restore's tail places the hardware cursor from
        ; @parm1 — a stale YX would put the TAT cell outside the band while
        ; fb.row sits inside. The stack-parked copy is pop-and-discard
        ; downstream, so only the parm word needs the correction.
        ;------------------------------------------------------
        mov   @tv.split.budlim,tmp0
        c     @fb.row,tmp0           ; row vs the EXCLUSIVE band bound
        jlt   split.stage.inbounds   ; In bounds: untouched (short forward)
        mov   tmp0,tmp1
        dec   tmp1                   ; Last band row
        mov   tmp1,@fb.row           ; Clamp into the band
        mov   tmp1,tmp0
        sla   tmp0,8
        a     @fb.column,tmp0        ; YX = row<<8 | column (sum lands in op2)
        mov   tmp0,@parm1            ; Re-stage for fb.restore's cursor tail
split.stage.inbounds:
        ;------------------------------------------------------
        ; Consume stale partial-dump state BEFORE the refresh: the
        ; rowdirty block describes OLD-lens rows (word stores only —
        ; the block lives in SAMS page #04 where MOVB drops), fb.scroll
        ; is a one-shot shift flag that must not fire against the new
        ; lens's content, and fb.dirty is cleared here only because the
        ; bounded refresh below re-raises it through its prexit.
        ;------------------------------------------------------
        li    tmp0,fb.rowdirty
        clr   tmp1
        li    tmp2,29
split.paint.clearloop:
        mov   tmp1,*tmp0+
        dec   tmp2
        jne   split.paint.clearloop
        clr   @fb.dirty
        clr   @fb.scroll
        ;------------------------------------------------------
        ; Repaint through the STANDARD restore composition (stage 3b):
        ; fb.restore runs fb.refresh — band-bounded under the staged
        ; geometry — then colorlines, botline colour, status.dirty
        ; (the next statlines pass repaints both strips + the shared
        ; bottom row through the existing gates) and the cursor tail
        ; (blink + @wyx from @parm1). The old private blink/wyx tail is
        ; GONE: a second blink call flips the cursor-phase toggle twice
        ; per repaint. render.strips follows for an immediate dual-strip
        ; repaint (no intermediate frame wearing the outgoing lens's top
        ; line) and runs AFTER fb.restore because the colors.line chain
        ; squats @parm1 — the parked YX must be consumed first.
        ;------------------------------------------------------
        bl    @fb.restore            ; existing bank-9 stub record
        bl    @split.render.strips   ; LOCAL
        mov   *stack+,tmp0           ; parked YX consumed live by fb.restore;
        jmp   split.paint.exit       ; discard the frame's copy
        ;------------------------------------------------------
        ; Degenerate budgets mid-session (e.g. the error pane raised
        ; while engaged — §7 coexistence proper is stage-4c territory):
        ; degrade to an honest single view instead of keeping stale
        ; shifted coordinates alive. Mode stays 1; the next bound
        ; activate re-stages.
        ;------------------------------------------------------
split.paint.degrade:
        bl    @split.paint.unstage
        bl    @fb.restore
        mov   *stack+,tmp0           ; pop-and-discard (balanced)
split.paint.exit:
        .popregs 4                   ; Pop registers and return to caller

***************************************************************
* split.paint.unstage
* Full-window degradation staging (stage 3b)
***************************************************************
* bl @split.paint.unstage   (LOCAL; foreign-activate + budget-degrade
*                            paths above)
* Restores plain addressing: image base back to fb.top, both offset
* words zero, budlim = fb.scrrows — every split-mode consumer then
* behaves exactly like mode=0 until the next bound activate re-stages.
* Register usage: tmp0 (.pushregs 1).
********|*****|*********************|**************************
split.paint.unstage:
        .pushregs 1
        li    tmp0,fb.top
        mov   tmp0,@fb.top.ptr
        clr   @tv.split.wxyoff
        clr   @tv.split.dstoff
        mov   @fb.scrrows,tmp0
        mov   tmp0,@tv.split.budlim
        .popregs 1

***************************************************************
* split.collapse
* Auto-collapse entry: tear the layout down to a clean single view
* WITHOUT touching the resident buffer (stage 4d/PKG-3).
***************************************************************
* bl @split.collapse          (bank-9 vector slot 21; the ONLY
*                            caller today is the tib.uncrunch flow
*                            via its bank-7 stub record — a TI
*                            BASIC program arriving mid-split)
*--------------------------------------------------------------
* INPUT
* none — resident state only. Idempotent-safe: mode==0 returns
* immediately (the caller gates too; the guard keeps any future
* caller honest without a second wiring review).
* OUTPUT
* tv.split.mode := 0 and the mirror staging fully unstaged (image
* base restored, both offset words zeroed, budlim = fb.scrrows) via
* split.paint.unstage — every consumer then behaves exactly like
* mode=0 until the next engage re-stages. The bindings
* (aslot/bslot/active/posa) stay committed deliberately: mode=0
* gates every reader today and the next engage overwrites them —
* no speculative clearing.
*--------------------------------------------------------------
* Remarks
* NO activate call here, deliberately (§16.6-4b's detach sketch
* activated the surviving pane): the uncrunch flow redraws through
* its OWN fb.refresh two lines after the hook point, CLASSIC
* (single view) through the now-unstaged geometry — activating
* another slot would yank the view away from the program that just
* loaded (the flow's subject) and brush §3.2's no-activate-
* beneath-a-dialog discipline should the hook ever move. The
* survivor is therefore whatever buffer the load targeted —
* disclosed deviation from 4b's provisional "active pane" choice,
* forced by flow mechanics (WIP §16.9.3).
* Register usage: tmp0 (.pushregs 1); the local unstage call keeps
* its own frame. No parm word touched (the trampoline contract
* clobbers tmp0-2 only; nothing live crosses the hop).
********|*****|*********************|**************************
split.collapse:
        .pushregs 1
        abs   @tv.split.mode
        jeq   split.collapse.exit
        clr   @tv.split.mode          ; Off: strict 0
        bl    @split.paint.unstage    ; LOCAL: full-window degradation staging
split.collapse.exit:
        .popregs 1

***************************************************************
* split.detach.user
* User-close tail of the FCTN+N open/close toggle: collapse the
* engaged split keeping the FOCUSED pane alive (owner ruling Jan
* 1 evening #2 — survivor = tv.split.active read BY VALUE).
***************************************************************
* bl @split.detach.user      (LOCAL; reached ONLY from the G1'
*                            retarget relay — see FRAME DISCIPLINE
*                            note in the body: unlinked entry, exit
*                            routes through split.engage's balanced
*                            epilogue, never a bare b *r11)
*--------------------------------------------------------------
* ORDERING LAW (ruling 2): survivor-slot activation happens BEFORE
* mode clears. While mode==1 edb.file.activate routes through the
* bank-8 gate into split.paint (edb.file.switch.asm split-gate),
* so the survivor's view anchors land via the REAL FCB snapshot
* round-trip before split.collapse unstages the mirror — zero
* duplicated swap logic, the same reuse argument as the engage
* dance. active==0 needs NO activate: the engage dance ends with
* lens == pane A (module header) and nothing moves the lens while
* the cycle chord stays deferred (toggle-only v1).
* REPAINT duty: after unstage the image still wears the last
* frame's split layout — something must repaint or the screen
* keeps showing the two-pane picture. The tib auto-collapse flow
* repaints through its OWN fb.refresh after its hook
* (tib.uncrunch.asm); this tail owns the same duty itself via
* fb.restore with the standard §24 YX rebuild (fb.row<<8 |
* fb.column, the edb.file.activate contract): full-window classic
* render of the survivor lens + colorlines + status.dirty +
* cursor tail. The identity strips tear down AS A CONSEQUENCE of
* that full repaint (row 0 is overwritten with buffer content;
* the statlines pass returns to classic pane.topline because
* mode==0 now gates it away from split.strip.task) — no dedicated
* strip erase exists or is needed.
* Idempotence note: the G1' dispatch guarantees mode!=0 at entry,
* and split.collapse's own mode guard covers any future caller.
* Bindings stay committed exactly like the auto-collapse path
* (mode gates every reader; the next engage overwrites).
* Register usage: tmp0 (.pushregs 1 — the macro parks tmp0+r11,
* the split.paint.unstage shape); every value re-derived from
* resident words after each call (carry convention 1). parm1 is
* owned by this chain at each consumption point: activate's target
* slot at entry, then the fb.restore cursor-YX contract.
********|*****|*********************|**************************
split.detach.user:
        ; FRAME DISCIPLINE (green-mission fix, worker6 Jan 2): this routine is
        ; entered through the UNLINKED G1' relay (b, not bl), so r11 carries the
        ; bank-8 intercept's return address. A self-frame (.pushregs/.popregs +
        ; b *r11) would therefore bypass split.engage's BALANCED .popregs 4
        ; epilogue on every user close — measured consequence: the key/task
        ; pipeline wedges permanently (fb.dirty never consumed; keycode1 and
        ; kb.repeat.key frozen at >c4; screen never repainted), body-content-
        ; independent (bisect-proven: mode-clear-only variant wedges identically).
        ; The body is tmp-self-sufficient per carry convention 1 (every value
        ; re-derived from resident words after each call; parm1 owned at each
        ; consumption point), so it runs WITHOUT its own frame and exits THROUGH
        ; split.engage's balanced epilogue — the same idiom the dormant switch
        ; machinery's exit uses. Frame chain stays balanced for every close.
        mov   @tv.split.active,tmp0    ; survivor = the FOCUSED pane, BY VALUE
        abs   tmp0
        jeq   split.detach.noact       ; active==A: the lens already rests there
        mov   @tv.split.bslot,tmp0
        mov   tmp0,@parm1
        bl    @edb.file.activate       ; bank-9 stub; the mode gate band-paints B
                                       ; through split.paint while mode still 1
split.detach.noact:
        bl    @split.collapse          ; LOCAL: mode:=0 + mirror unstage — AFTER
                                       ; any activate, per the ordering law above
        ;--- classic full redraw over the survivor lens ---
        mov   @fb.row,tmp0            ; §24 YX rebuild (edb.file.activate's own
        sla   tmp0,8                   ; formula): window-relative invariant holds
        a     @fb.column,tmp0         ; because unstage zeroed the mirror offsets
        mov   tmp0,@parm1              ; @parm1 = cursor YX (fb.restore contract)
        bl    @fb.restore              ; bank-9 stub record: full-window repaint,
                                       ; strips + split chrome die with it
        ;--- row-0 re-theme: classic top-line tenant over the old strip attrs ---
        ; Root cause (worker6 green mission, Jan 2; probe seq5 evidence):
        ; the classic pipeline treats row-0 ATTRIBUTES as boot-stable —
        ; statlines refreshes row-0 TEXT only, and the sole row-0 attr painter
        ; is the colorscheme-load theme pass (no self-heal exists: measured
        ; persistent through 200 frames, editor events, and a full info-pane
        ; raise/dismiss cycle). Engage's strip paint themed row 0 INVERTED
        ; (active-strip language, D1); without this restore the inversion
        ; persists forever after close — a visible inverted-header artifact.
        ; Fix = the SAME live-tenant idiom the D1 strip fix uses and that
        ; pane.colorscheme.topline's own first block applies (load.asm:251-262:
        ; tv.color&>00ff -> vdp.colors.line row 0). Done INLINE because
        ; pane.colorscheme.topline has no bank-9-reachable vector/stub (slot
        ; census: cycle/load/botline/index only) and vdp.colors.line IS
        ; already bank-9 stubbed (D1-era record; the strip renderer calls it
        ; from this very module today). parm1/parm2 re-staged fresh per carry
        ; convention 1.
        mov   @tv.color,tmp0
        andi  tmp0,>00ff
        mov   tmp0,@parm1              ; color combination (classic tenant)
        clr   @parm2                   ; row 0 on the physical screen
        bl    @vdp.colors.line         ; bank-9 stub: theme row 0 classic
        b     @split.engage.exit       ; BALANCED epilogue: pops engage's frame,
                                       ; returns to the intercept cleanly

***************************************************************
* split.copy.pane
* Copy the current fb image into a pane's SIT region, optionally
* initializing each row's attributes to the framebuffer colour.
*
* SUPERSEDED (stage 3b): DEAD CODE, retained only because
* split.refresh.task below still references it and both ride
* registry-adjacent history — removal candidates for the S2 clean-
* up pass. The stage-2 measurement that killed its data-source
* premise stands (@fb.top.ptr is the single unpacked WORK ROW, not
* a full-image base); the stage-3b mirror-image pipeline answered
* the need it targeted differently — the image IS the layout
* (rows at their SIT positions) and the standard dump paths carry
* it to the screen, so no pane-copy routine is required at all.
* The geometry walk below (pane resolution, dst seeding, TAT pass)
* remains accurate documentation of the SIT addressing idioms.
***************************************************************
* bl @split.copy.pane       (LOCAL from engage/paint; external via
*                            the bank-4 refresh-pane gate stub)
*--------------------------------------------------------------
* INPUT
* @parm3 = TAT-pass control, staged by the caller BEFORE the call:
*   =>ffff FULL paint (attribute rows too — engage/switch);
*   0      TEXT-ONLY (per-keystroke refresh frames: the attribute
*          pass ran on the full paints, and re-stubbing colors.line
*          per row per frame is pure latency). Moved to parm4 at
*          entry; parm4-8 are then THIS ROUTINE'S loop scratch
*          (carry convention 2): parm5=dst, parm6=src, parm7=row,
*          parm8=left. No stack frame exists (xas99 has no
*          *stack+N access; the parm block is the sanctioned
*          carrier).
* Pane resolution: the ACTIVE SLOT (edb.slot.num-1) decides —
* matching tv.split.aslot paints pane A (physical rows 1..posa),
* matching tv.split.bslot paints pane B (strip B owns posa+1, text
* starts posa+2). tv.split.active is NOT consulted — during the
* engage dance the lens and the focus-owner deliberately differ.
* OUTPUT
* the resolved pane's text rows painted (SIT [+ TAT on full
* paints]). Marked-line colorization (M1/M2) is intentionally NOT
* replicated in split v1 — a disclosed gap for the S2 depth.
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4); loop state lives in parm5-8 and is
* re-read around every sub-call (colors.line/xpym2v eat tmp0-2;
* the trampoline family eats more — the parm words this routine
* owns are untouched by their contracts).
* xpym2v takes tmp0=VDP dst, tmp1=CPU src, tmp2=count (dumpdirty
* usage, verified against spectra2 copy_cpu_vram.asm);
* vdp.colors.line takes @parm1=color, @parm2=row.
********|*****|*********************|**************************
split.copy.pane:
        .pushregs 4
        mov   @parm3,tmp0
        mov   tmp0,@parm4            ; TAT control -> owned scratch
        ;------------------------------------------------------
        ; Budgets (fresh P1 derivation) + pane resolution. Early
        ; exits happen before any scratch matters (the parm words
        ; need no cleanup — ownership is phase-scoped, not
        ; resource-scoped).
        ;------------------------------------------------------
        bl    @split.calc.budget     ; LOCAL (documents tmp0-2 only)
        abs   @outparm1               ; >ffff OK / >0000 refuse (CI takes no memory operand)
        jeq   split.copy.pane.exit   ; degenerate: nothing sane to copy
        li    tmp3,1                 ; first text row (pane A default)
        mov   @tv.split.posa,tmp4    ; rows in pane A
        mov   @edb.slot.num,tmp0
        dec   tmp0
        c     tmp0,@tv.split.aslot
        jeq   split.copy.pane.frame
        c     tmp0,@tv.split.bslot
        jne   split.copy.pane.exit   ; unmatched slot (contract violation):
                                     ; paint nothing, leave state alone
        inc   tmp3                   ; pane B: strip owns posa+1 ...
        inc   tmp3                   ; ... text starts at posa+2
        mov   @outparm3,tmp4         ; rows in pane B (slack absorbed)
        ;------------------------------------------------------
        ; Park the loop state (parm5-8) and seed dst at
        ; vdp.sit.base + firstRow*colrow via repeated adds (cold
        ; path; the ISA has no multiply and clarity wins).
        ;------------------------------------------------------
split.copy.pane.frame:
        mov   tmp3,@parm7            ; row
        mov   tmp4,@parm8            ; left
        li    tmp0,fb.top.ptr
        mov   tmp0,@parm6            ; src
        li    tmp0,vdp.sit.base
        mov   tmp0,@parm5            ; dst
        li    tmp1,colrow
split.copy.pane.dstloop:
        abs   tmp3
        jeq   split.copy.pane.loop
        mov   @parm5,tmp0
        a     tmp1,tmp0
        mov   tmp0,@parm5
        dec   tmp3
        jmp   split.copy.pane.dstloop
        ;------------------------------------------------------
        ; Row loop: attribute (full paints only), copy colrow
        ; bytes, step every member. The work happens BEFORE the
        ; post-decrement test, so exactly `left` rows are
        ; serviced (test-first outcome, fb.linenum.dump class).
        ;------------------------------------------------------
split.copy.pane.loop:
        abs   @parm4
        jeq   split.copy.pane.notat  ; text-only frame: skip the attribute pass
        mov   @parm7,tmp0
        mov   tmp0,@parm2            ; physical row (TAT target)
        mov   @tv.color,@parm1
        bl    @vdp.colors.line       ; bank-9 stub record (new at stage 2)
split.copy.pane.notat:
        mov   @parm5,tmp0            ; VDP dst
        mov   @parm6,tmp1            ; CPU src
        li    tmp2,colrow
        bl    @xpym2v                ; spectra2 VDP copy (tmp-arg convention)
        ;--- step the state ---
        mov   @parm5,tmp0
        ai    tmp0,colrow
        mov   tmp0,@parm5
        mov   @parm6,tmp1
        a     @fb.colsline,tmp1      ; symbolic pitch (dumpdirty convention)
        mov   tmp1,@parm6
        mov   @parm7,tmp1
        inc   tmp1
        mov   tmp1,@parm7
        mov   @parm8,tmp1
        dec   tmp1
        mov   tmp1,@parm8
        jne   split.copy.pane.loop
split.copy.pane.exit:
        .popregs 4                   ; Pop registers and return to caller

***************************************************************
* split.render.strips
* Draw BOTH identity strips (requirement 4: each buffer gets its
* own top row; D7 both-indicator language).
***************************************************************
* bl @split.render.strips   (LOCAL; engage + every gated paint +
*                            the statlines gate replaces
*                            pane.topline with this while mode!=0)
*--------------------------------------------------------------
* WYX CONTRACT (WIP §16.10 / diagnosis §3.5): strip.one repositions
* @wyx before EVERY segment draw (tag/name/star/'(here)' — four
* write points, last writer wins), so this routine PARKS the caller's
* cursor YX on entry and RESTORES it on exit — the invariant the
* replaced pane.topline.asm actively kept (:19/:233) and every
* consumer assumes (@wyx = logical window-relative cursor YX:
* vdp.cursor.tat.fb draws/hides the block from it, movement keys
* increment it relatively, and an image-absolute residue plus the
* wxyoff mirror offset double-counts onto the bottom chrome row at
* 6080). The wrap sits HERE — not per-segment — so EVERY caller
* (engage, paint, strip.task, any future one) and any later segment
* stays covered. Single-word stack park = carry convention 3
* (fb.restore/cmdb.refresh_prompt proven shape), balanced before
* .popregs — farjump-target safe (strip.task rides it).
*--------------------------------------------------------------
* Plumbing: the PANE IDENTITY bit rides @parm3 (0 = A, 1 = B —
* carry convention 2; no callee in strip.one's chain writes
* parm3 contractually). strip.one derives row/slot/flag from
* resident state + that bit ONCE at entry into parm4-6 (its own
* ownership) and re-reads tenants/resident flags at every point
* of use — frameless and stub-proof.
*
* OUTPUT (column map; uniform 4-char tag keeps the name start fixed)
*   cols 0-3   tag literal "#N  " / "#10 " (6-byte-stride table)
*   col 4..    name ([len][chars] emitted straight from rambuf+32;
*              empty name -> txt.newfile, the bufrow case; skipped
*              when it would overrun the zone — defensive, namax
*              60 fits both zones by convention)
*   after name ' *' when THIS pane is the active one AND its slot
*              is the current lens AND the buffer reports dirty
*              (v1 interim: the inactive slot's dirty bit lives in
*              its FCB snapshot; per-slot stars land with the
*              stage-4 table work — disclosed)
*   cols 70-75 '(here)' on the ACTIVE strip (txt.loadbuf.here
*              reused — one spelling per concept)
*   zone: 67 wide when active ('(here)' owns 70-75), else 80.
*   Active strip ALSO carries inverted-video TAT (primary
*              indicator); inactive strips the plain live tenant
*              tv.color & >00ff (WIP §16.10: the dead tv.topcolor
*              word was the pre-fix reader — black-on-black).
* Unbound slots (defensive; validation forbids them post-engage)
* blank their row.
********|*****|*********************|**************************
split.render.strips:
        .pushregs 4
        dect  stack
        mov   @wyx,*stack            ; park the caller's cursor YX (contract
                                     ; above: strip.one's segment writes must
                                     ; not leak into the cursor machinery)
        clr   @parm3                 ; pane A identity
        bl    @split.strip.one
        li    tmp0,1
        mov   tmp0,@parm3            ; pane B identity
        bl    @split.strip.one
        mov   *stack+,@wyx           ; restore the caller's cursor YX
                                     ; (dialog.bufs pop-to-memory form)
        .popregs 4                   ; Pop registers and return to caller

***************************************************************
* split.strip.one
* Blank, colour and emit ONE identity strip (identity = @parm3).
***************************************************************
* bl @split.strip.one       (LOCAL; called by render.strips)
*--------------------------------------------------------------
* INPUT
* @parm3 = pane identity: 0 = pane A (row 0, slot aslot),
*         1 = pane B (row posa+1, slot bslot).
* Entry derives once into strip.one's OWNED parm words
* (parm4=row, parm5=slot, parm6=activeFlag) — before the first
* stub — and every later phase re-derives tenants (rambuf+32
* name, resident dirty/active) at the point of use. No value
* lives in a tmp register across any call.
*--------------------------------------------------------------
* Segment order: blank (xpym2v of the ROM space literal to the
* row's SIT address, add-loop computed) -> TAT colour (live tenant
* tv.color & >00ff; inverted nibble-swap of it when active) -> tag ->
* name -> star -> '(here)'. Every segment repositions @wyx first. The
* dirty star comes from the RESIDENT @edb.dirty gated on
* lens-match — no stub, no state word.
********|*****|*********************|**************************
split.strip.one:
        .pushregs 4
        ;------------------------------------------------------
        ; Derive slot (parm5) + row (parm4) from the identity.
        ;------------------------------------------------------
        abs   @parm3
        jeq   split.strip.one.isA
        mov   @tv.split.bslot,tmp0
        mov   @tv.split.posa,tmp1
        inc   tmp1                   ; row = posa + 1
        jmp   split.strip.one.derived
split.strip.one.isA:
        mov   @tv.split.aslot,tmp0
        clr   tmp1                   ; row = 0
split.strip.one.derived:
        mov   tmp0,@parm5            ; slot
        mov   tmp1,@parm4            ; row
        ;--- activeFlag (parm6) = (tv.split.active == identity) ---
        mov   @tv.split.active,tmp1
        mov   @parm3,tmp2
        c     tmp1,tmp2
        jne   split.strip.one.flag0
        li    tmp2,1
        jmp   split.strip.one.flagstore
split.strip.one.flag0:
        clr   tmp2
split.strip.one.flagstore:
        mov   tmp2,@parm6
        ;------------------------------------------------------
        ; Unbound (defensive): blank + plain TAT, done. The blank
        ; path sits ADJACENT with its own epilogue — the far-away
        ; variant exceeded xas99's conditional-branch range (the
        ; panel "range relay" rule: keep conditionals short).
        ;------------------------------------------------------
        mov   @parm5,tmp0
        ci    tmp0,split.unbound
        jne   split.strip.one.named
        mov   @parm4,tmp3            ; row
        li    tmp1,vdp.sit.base
        li    tmp2,colrow
split.strip.one.bloop:
        abs   tmp3
        jeq   split.strip.one.bdone
        a     tmp2,tmp1
        dec   tmp3
        jmp   split.strip.one.bloop
split.strip.one.bdone:
        mov   tmp1,tmp0
        li    tmp1,split.spaces80
        li    tmp2,80
        bl    @xpym2v
        mov   @tv.color,tmp0         ; LIVE tenant — see the named-path
        andi  tmp0,>00ff             ; TAT-colour note above (dead
        mov   tmp0,@parm1            ; tv.topcolor retired reader-side)
        mov   @parm4,tmp1
        mov   tmp1,@parm2
        bl    @vdp.colors.line
        ;--- S1 de-smear gate (F1 lane): pane-B renders keep the image's
        ; exclusion row canonical — see split.sync.imageB. The defensive
        ; blank keeps the invariant too (cheap; the path is validation-
        ; unreachable post-bind, but a stale image[posA] would resurrect
        ; the smear on its first dump).
        abs   @parm3
        jeq   split.strip.one.bexit
        bl    @split.sync.imageB
split.strip.one.bexit:
        .popregs 4                   ; Pop registers and return to caller
split.strip.one.named:
        ;------------------------------------------------------
        ; Name query -> rambuf+32 = [len][name]. The tenant is
        ; stable until the next edb.file.name call — nothing in
        ; this chain calls it again, so later segments re-read
        ; it safely.
        ;------------------------------------------------------
        mov   tmp0,@parm2
        bl    @edb.file.name
        ;------------------------------------------------------
        ; Blank the SIT row: addr = sit.base + row*colrow (adds),
        ; then xpym2v(SIT, ROM space literal, 80).
        ;------------------------------------------------------
        mov   @parm4,tmp3            ; row
        li    tmp1,vdp.sit.base
        li    tmp2,colrow
split.strip.one.dloop:
        abs   tmp3
        jeq   split.strip.one.ddone
        a     tmp2,tmp1
        dec   tmp3
        jmp   split.strip.one.dloop
split.strip.one.ddone:
        mov   tmp1,tmp0
        li    tmp1,split.spaces80
        li    tmp2,80
        bl    @xpym2v
        ;------------------------------------------------------
        ; TAT colour: LIVE top-line tenant tv.color & >00ff — the
        ; mode-0 pane.colorscheme.topline idiom (measured >1e on
        ; fixtures). NOT the dead word tv.topcolor: no writer exists
        ; tree-wide (measured >0 -> xfilv filled the attribute rows
        ; >00 -> black-on-black strips; WIP §16.10 / diagnosis §1.3).
        ; Active -> inverted video (swap the F18A nibbles: high=ink,
        ; low=paper), else plain. The masked byte is computed ONCE and
        ; consumed by both branches without crossing any call (tmp0
        ; stays live across register-only ops — carry-convention safe).
        ;------------------------------------------------------
        mov   @tv.color,tmp0
        andi  tmp0,>00ff             ; the attribute-byte half of the tenant
        mov   @parm6,tmp1
        abs   tmp1
        jeq   split.strip.one.colored ; plain: tmp0 already holds the byte
        mov   tmp0,tmp1
        andi  tmp1,>000f             ; paper nibble
        sla   tmp1,4                 ; ... to the ink position
        andi  tmp0,>00f0             ; ink nibble
        sra   tmp0,4                 ; ... to the paper position
        a     tmp1,tmp0              ; disjoint nibbles: add == or
        jmp   split.strip.one.colored
split.strip.one.colored:
        mov   tmp0,@parm1
        mov   @parm4,tmp1            ; row
        mov   tmp1,@parm2
        bl    @vdp.colors.line       ; bank-9 stub record (new at stage 2)
        ;------------------------------------------------------
        ; Segment 1: tag literal at col 0. Table stride 6 bytes
        ; (4-char stri + even pad); index = display number * 6,
        ; built with three adds (x2, x4, x6 = x4+x2).
        ;------------------------------------------------------
        mov   @parm5,tmp1            ; slot
        mov   tmp1,tmp0
        a     tmp0,tmp0              ; 2n
        mov   tmp0,tmp2
        a     tmp2,tmp2              ; 4n
        a     tmp0,tmp2              ; 6n = 4n + 2n
        li    tmp1,split.tag1
        a     tmp2,tmp1              ; tag literal pointer (n = slot:
        ; tag1 covers slot 0 — the old slot+1 indexing showed
        ; '#2' for pane A and ran past tag10 for slot 9)
        mov   tmp1,tmp4              ; park across the wyx math
        mov   @parm4,tmp0            ; row
        sla   tmp0,8
        mov   tmp0,@wyx
        mov   tmp4,tmp1
        bl    @xutst0                ; emits [len][chars] at cursor
        ;------------------------------------------------------
        ; Segment 2: name at col 4, straight from the tenant
        ; (empty name -> txt.newfile, the bufrow case). Zone
        ; limits: 63 active (67-4), 75 inactive (80-4-margin).
        ; Overrun falls through to the star gate, whose fit
        ; check degrades deterministically (no separate path).
        ;------------------------------------------------------
        li    tmp1,rambuf+32
        movb  *tmp1,tmp1             ; name length (MOVB yields the
        ; low-address byte = len of the [len][chars] layout; the
        ; old <<8 made every real name look like an overrun)
        ci    tmp1,0
        jeq   split.strip.one.useNew
        mov   @parm6,tmp2
        abs   tmp2
        jeq   split.strip.one.lim80
        li    tmp2,63
        jmp   split.strip.one.limchk
split.strip.one.lim80:
        li    tmp2,75
split.strip.one.limchk:
        c     tmp1,tmp2
        jhe   split.strip.one.nameGo
        jmp   split.strip.one.starGate
split.strip.one.useNew:
        li    tmp1,txt.newfile
        movb  *tmp1,tmp1
split.strip.one.nameGo:
        ; Pointer re-derived from the tenant (the zone branch
        ; reused tmp2; one cheap re-read keeps the flow linear):
        li    tmp1,rambuf+32
        movb  *tmp1,tmp1
        ci    tmp1,0
        jeq   split.strip.one.emitNew
        li    tmp1,rambuf+32
        jmp   split.strip.one.emitGo
split.strip.one.emitNew:
        li    tmp1,txt.newfile
split.strip.one.emitGo:
        mov   @parm4,tmp0            ; row
        sla   tmp0,8
        li    tmp2,4                 ; name column
        a     tmp2,tmp0
        mov   tmp0,@wyx
        bl    @xutst0
        ;------------------------------------------------------
        ; Segment 3: the dirty star — active pane AND lens-match
        ; AND resident dirty AND it fits the active zone.
        ;------------------------------------------------------
split.strip.one.starGate:
        mov   @parm6,tmp1
        abs   tmp1
        jeq   split.strip.one.hereGate   ; inactive: no star (v1 interim)
        ; lens match: the resident edb.dirty describes the slot
        ; that is active NOW — mid-dance intermediates could make
        ; it describe the WRONG buffer, so gate on the match.
        mov   @edb.slot.num,tmp1
        dec   tmp1
        mov   @parm5,tmp2
        c     tmp1,tmp2
        jne   split.strip.one.hereGate
        mov   @edb.dirty,tmp1
        abs   tmp1
        jeq   split.strip.one.hereGate   ; clean: no star
        ; star column = 4 + name length (tenant re-read; stable)
        li    tmp1,rambuf+32
        movb  *tmp1,tmp1
        ci    tmp1,0
        jeq   split.strip.one.starNewLen
        jmp   split.strip.one.starCol
split.strip.one.starNewLen:
        li    tmp1,txt.newfile
        movb  *tmp1,tmp1
split.strip.one.starCol:
        ai    tmp1,4
        li    tmp2,65                ; active zone 67 minus star width 2
        c     tmp1,tmp2
        jhe   split.strip.one.starDraw
        jmp   split.strip.one.hereGate
split.strip.one.starDraw:
        mov   @parm4,tmp0            ; row
        sla   tmp0,8
        a     tmp1,tmp0
        mov   tmp0,@wyx
        li    tmp1,split.starsep
        bl    @xutst0
        ;------------------------------------------------------
        ; Segment 4 (active only): '(here)' at column 70.
        ;------------------------------------------------------
split.strip.one.hereGate:
        mov   @parm6,tmp1
        abs   tmp1
        jeq   split.strip.one.exit
        mov   @parm4,tmp0            ; row
        sla   tmp0,8
        li    tmp1,>48               ; column 72 — MEASURED shift from 70:
        ; the resident one-shot clearmsg task (pane.topline.oneshot
        ; .clearmsg, armed by edb.lock/unlock/find flows — ram.resident,
        ; uneditable tonight) space-fills row 0 columns 50..71; '(here)'
        ; at 72..77 sits fully OUTSIDE the clobber zone while staying
        ; right-anchored (screen width 80). Star zone tops out at col 67.
        a     tmp1,tmp0
        mov   tmp0,@wyx
        li    tmp1,txt.loadbuf.here  ; reused, never duplicated
        bl    @xutst0
        jmp   split.strip.one.exit
split.strip.one.exit:
        ;------------------------------------------------------
        ; S1 DE-SMEAR GATE (F1 lane, diagnosis REPORT §1.6-S1):
        ; every pane-B render leaves image row posA canonically equal to
        ; the strip's just-rendered SIT row, so the full dump's
        ; unconditional image->SIT pass REPRODUCES the strip instead of
        ; smearing stale band bytes onto it (§1.3 mechanism). Pane A
        ; renders skip it — row 0 is never covered by content dumps.
        ;------------------------------------------------------
        abs   @parm3
        jeq   split.strip.one.retn
        bl    @split.sync.imageB
split.strip.one.retn:
        .popregs 4                   ; Pop registers and return to caller

***************************************************************
* split.sync.imageB
* S1 de-smear copy: image row posA := strip B's current SIT row
***************************************************************
* bl @split.sync.imageB   (LOCAL; called from BOTH strip.one exits,
*                          gated on parm3 != 0 — every pane-B render
*                          path: render.strips' B leg, engage, paint,
*                          and the S2-scoped strip.task active-B leg)
*--------------------------------------------------------------
* INVARIANT (maintenance law, diagnosis REPORT §8-3): any consumer that
* writes screen row posa+1 through the layout mirror must leave canonical
* bytes at image row posA, or the next full dump reintroduces the smear.
* This routine IS that maintenance point for the strip-B row.
*
* Primitive choice (DISCLOSED per brief): SIT READ-BACK variant —
*   xpyv2m(SIT row posa+1 -> image row posA, 80 bytes)
* — over the emit-twice alternative: one proven copy primitive (the
* spectra2 copy_vram_cpu sibling of the xpym2v blank idiom this module
* already uses; tree-proven callers fh.file.common/edb.find.replace)
* versus doubling the segment emitter. Address forms mirror this
* module's own idioms: SIT src = vdp.sit.base + row*colrow via the
* strip.one dloop adds; image dst pitch = mpy @fb.colsline (house
* convention: 16-bit product lands in the NEXT register — fb.refresh's
* erase_eob comment), base the UNSHIFTED fb.top — the same origin
* fb.vdpdump's split gate dumps from — so the copy is lens-independent
* and correct even mid-dance intermediates.
* Register usage: tmp0-tmp4 (.pushregs 4; xpyv2m eats tmp0-2, dst
* parks in tmp4 across the src loop). r11 caveat per the engage.hint
* discipline: nothing between bl @xpyv2m and .popregs relies on r11
* (popregs reloads it from the stack slot).
********|*****|*********************|**************************
split.sync.imageB:
        .pushregs 4
        ;--- dst: image row posA = fb.top + posa * colsline ---
        mov   @tv.split.posa,tmp0
        mpy   @fb.colsline,tmp0      ; product -> tmp1 (next-register rule)
        li    tmp0,fb.top
        a     tmp1,tmp0              ; sum lands in op2 (stage.b idiom)
        mov   tmp0,tmp4              ; park dst across the src loop
        ;--- src: SIT address of row posa+1 (strip.one dloop idiom) ---
        mov   @tv.split.posa,tmp3
        inc   tmp3                   ; row = posa + 1
        li    tmp1,vdp.sit.base
        li    tmp2,colrow
split.sync.imageB.sloop:
        abs   tmp3
        jeq   split.sync.imageB.sdone
        a     tmp2,tmp1
        dec   tmp3
        jmp   split.sync.imageB.sloop
split.sync.imageB.sdone:
        mov   tmp1,tmp0              ; xpyv2m: tmp0 = VDP source address
        mov   tmp4,tmp1              ;               tmp1 = RAM target address
        li    tmp2,80                ;               tmp2 = bytes to copy
        bl    @xpyv2m                ; spectra2 copy_vram_cpu (VRAM->CPU)
        .popregs 4                   ; Pop registers and return to caller

***************************************************************
* split.strip.task
* Slim per-event strip refresher (registry bank-9 slot 20).
***************************************************************
* Target of the pane.topline mode gate's framed rom.farjump (bank 4
* caller; direct form + r11 frame-wrap per the stage-3 hop law).
* While the split is engaged, every top-line redraw opportunity
* becomes a dual-strip repaint instead of the single-view identity
* line — this is the event-tracking home §16.4 asked for, chosen
* because pane.topline lives in bank 4 (374 B spare) while banks
* 1/6/8 cannot afford gates tonight. The FCTN+N switch, engage and
* the activate-gate paint call render.strips directly as well; this
* task only covers the post-event passes.
*
* Interim disclosure (S2 polish): the Find:-message role of the old
* top line rides the strips' absence while the split is up (§16.3).
********|*****|*********************|**************************
split.strip.task:
        .pushregs 4
        bl    @split.render.strips   ; LOCAL (render.strips owns parm3
        ; per identity — nothing to stage from here)
split.strip.task.exit:
        .popregs 4                   ; Pop registers and return to caller

***************************************************************
* split.refresh.task
* Whole-frame refresh owner while the split is engaged and no
* dialog is up.
***************************************************************
* Exported (bank 9, registry slot 22) and UNWIRED — and now
* SUPERSEDED in purpose (stage 3b): the mirror-image pipeline put
* the layout IN the frame-buffer image, so the STANDARD machinery
* covers this task's roles — band content flows through the
* bounded refresh + dumpdirty/full-dump hunks, the alpha glyph and
* botline ride pane.vdpdump's own passes, and the strips ride the
* pane.topline gate (split.strip.task). The typing-path trigger
* question §16.4 left open closes as "none needed": edk.fb.char/
* del already raise fb.status.dirty, so every typing frame reaches
* the statlines gate. Removal candidate for the S2 cleanup pass
* (with split.copy.pane, which this task's body still calls).
* split it does exactly what the original task would have done
* this frame, minus the parts the layout replaces:
*   alpha glyph -> mirrored per frame (the original paints it
*                  before any dirty check; pane.botline does not
*                  own column 78, so the task must)
*   fb.dirty    -> text-only region copy of the ACTIVE pane (the
*                  TAT pass ran on the engage/switch full paints;
*                  re-stubbing colors.line per keystroke frame is
*                  pure latency) + colorize consumed-without-
*                  action (disclosed v1 gap) + the standard
*                  coupling: content dump raises status dirty
*   status.dirty-> dual identity strips (replacing pane.topline)
*                  + the SHARED botline via the existing bank-4
*                  export (slot 24) — requirement 4's one bottom
*                  row — + flag consumption
*   ruler       -> nothing: D4 hides it in split v1 and engage
*                  cleared the flag, so no stale redraw path runs
* Dialog frames never reach here (the gate excludes cmdb.visible;
* the original CMDB branch owns those over the frozen beneath-
* state, §7 modality).
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The botline farjump clobbers tmp0-2
* (trampoline contract) — everything after it reloads from
* resident words or exits; nothing is carried across it.
********|*****|*********************|**************************
split.refresh.task:
        .pushregs 4
        ;--- alpha-lock glyph (mirror of the original's per-frame paint) ---
        coc   @wbit10,config
        jeq   split.refresh.task.alpha.down
        bl    @putat
              byte pane.botrow,78
              data txt.ws2
        jmp   split.refresh.task.fb
split.refresh.task.alpha.down:
        bl    @putat
              byte pane.botrow,78
              data txt.alpha.down
split.refresh.task.fb:
        ;--- fb dirty -> active-pane region copy (text-only) ---
        mov   @fb.dirty,tmp0
        abs   tmp0
        jeq   split.refresh.task.status
        clr   @parm3                ; text-only TAT pass
        bl    @split.copy.pane      ; LOCAL
        clr   @fb.colorize          ; consumed without action (v1 gap)
        clr   @fb.dirty             ; consume (mirror the standard path)
        seto  @fb.status.dirty      ; coupling mirror: dump raises status
split.refresh.task.status:
        mov   @fb.status.dirty,tmp0
        abs   tmp0
        jeq   split.refresh.task.exit
        bl    @split.render.strips  ; LOCAL (replaces pane.topline)
        bl    @rom.farjump          ; Trampoline jump to bank 4
              data bank4.rom,vec.24,bankid  ; pane.botline — shared bottom row
        clr   @fb.status.dirty
split.refresh.task.exit:
        .popregs 4                  ; Pop registers and return to caller

***************************************************************
* Module-local literals (ROM only — this module allocates NO
* resident RAM; every working value rides the parm block,
* resident reloads or existing house scratch, per the carry
* convention above). txt.newfile / txt.loadbuf.here are REUSED
* from their existing homes.
***************************************************************
        even
split.spaces80     data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
                    data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
                    data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
                    data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
                    data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
                    data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
                    data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
                    data  >2020,>2020,>2020,>2020,>2020,>2020,>2020,>2020
        even
* Tag table: uniform 6-byte stride (4-char stri = 5 bytes + even
* pad). Index = display number (1..10) * 6. The trailing double
* space keeps the name start at column 4 for EVERY slot number.
split.tag1        stri '#1  '
        even
split.tag2        stri '#2  '
        even
split.tag3        stri '#3  '
        even
split.tag4        stri '#4  '
        even
split.tag5        stri '#5  '
        even
split.tag6        stri '#6  '
        even
split.tag7        stri '#7  '
        even
split.tag8        stri '#8  '
        even
split.tag9        stri '#9  '
        even
split.tag10       stri '#10 '
        even
split.starsep     stri ' *'
        even
* Refusal hints (WIP §7 honest-failure rule). Wording is
* PROVISIONAL pending owner taste (S1 lane note); the strings
* live here per the fence rule — local stria in S1-owned
* modules, not data.dialogs.asm.
* `even` before EVERY literal: the hint staging reads the length byte
* with the error.display idiom (movb + srl 8), proven against the
* even-aligned txt.* stria family; unaligned neighbours would change
* the byte-placement class the idiom expects.
        even
split.msg.need2   stri 'Split needs two open buffers.'
        even
split.msg.pane    stri 'Dismiss the message pane first.'
        even
split.msg.room    stri 'Not enough room for two panes.'
        even
split.msg.spec    stri 'Split is unavailable for this file.'