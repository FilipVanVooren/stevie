* FILE......: split.calc.budget.asm
* Purpose...: Derive the per-pane text-row budgets for split mode

***************************************************************
* split.calc.budget
* Calculate the two pane text budgets from FIRST PRINCIPLES
***************************************************************
* bl @split.calc.budget       (resident: callable from any bank,
*                              no stub/vector needed — same chain
*                              as fb.calc.scrrows)
*--------------------------------------------------------------
* INPUT
* none — reads resident state directly:
*   @fb.scrrows.max     max physical fb rows (22/28/58 per mode)
*   @tv.ruler.visible   ruler flag (deduction term)
*   @edb.special.file   special-file flag (deduction term)
*   @tv.error.visible   error/info-pane flag (deduction term)
*   @tv.error.rows      pane height (usually 3)
*--------------------------------------------------------------
* OUTPUT
*   @outparm1 = >ffff  geometry OK — budgets in outparm2/3 are valid
*            = >0000  REFUSE: degenerate geometry (text pool below
*                     2 × split.floor); engines must not engage or
*                     must collapse, and show the honest hint (§7)
*   @outparm2 = budgetA  pane-A text rows (nominal half on a fresh
*                     engage; anchored at tv.split.posa with shrink-eats-B-first
*                     on a re-stage — D5 policy, step (5) below)
*   @outparm3 = budgetB  pane-B text rows (absorbs the slack row —
*                     no dead row above botrow; refines the §3
*                     10+10/13+13/28+28 hypotheses, which assumed
*                     the slack stayed unused)
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks — prerequisite P1 (WIP-split-view §15.2, S0 discovery):
* the pool is DERIVED from fb.scrrows.max minus the deduction
* terms. This routine must NEVER read fb.scrrows: pane.errline.show
* computes scrrows BEFORE raising tv.error.visible
* (pane.errline.asm:173-175), so fb.scrrows lags reality inside the
* lazy-shrink window (measured at S0: 22-during-display vs 19-after
* recompute at 2480). Same deduction tests and forms as
* fb.calc.scrrows, kept side by side on purpose.
*
* Layout math (S0-measured pools 23/29/59 base): pool = row 0
* (identity line) + fb window; the two identity strips consume
* split.strips rows; whatever remains splits into the budgets.
********|*****|*********************|**************************
split.calc.budget:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Pool derivation (P1 — first principles, never fb.scrrows)
        ;------------------------------------------------------
        mov   @fb.scrrows.max,tmp0
        inc   tmp0                  ; + row 0 (the identity line)
        ;------------------------------------------------------
        ; (1) Ruler visible? (same abs-test idiom as calc.scrrows)
        ;------------------------------------------------------
        abs   @tv.ruler.visible
        jeq   split.calc.budget.spec
        dec   tmp0
        ;------------------------------------------------------
        ; (2) Special file displayed?
        ;------------------------------------------------------
split.calc.budget.spec:
        c     @edb.special.file,@const.0
        jeq   split.calc.budget.errs
        dec   tmp0
        ;------------------------------------------------------
        ; (3) Error/info pane visible?
        ;------------------------------------------------------
split.calc.budget.errs:
        abs   @tv.error.visible
        jeq   split.calc.budget.pool
        s     @tv.error.rows,tmp0
        ;------------------------------------------------------
        ; (4) Strips out; degenerate-refusal threshold (D5):
        ; text pool < 2 × floor refuses the engagement.
        ;------------------------------------------------------
split.calc.budget.pool:
        li    tmp1,split.strips
        s     tmp1,tmp0             ; tmp0 = text-row pool
        li    tmp1,split.floor
        sla   tmp1,1                ; 2 × floor
        c     tmp0,tmp1
        jlt   split.calc.budget.refuse
        ;------------------------------------------------------
        ; (5) Allocation policy (D5, WIP §7/§15.6/§16.9.2): the
        ; CALL SHAPE selects the policy, self-describing through
        ; the resident mode word — a FRESH engage (tv.split.mode
        ; still 0; the mode commits only AFTER this call returns
        ; its budgets) derives the nominal halves, while any
        ; RE-STAGE (mode already committed: every split.paint /
        ; copy.pane call) anchors pane A at the committed posa so
        ; SHRINK EATS PANE B FIRST. The upper clamp A <= T-floor
        ; keeps both floors once a deduction stack is heavy enough
        ; to force it (the refuse threshold above guarantees
        ; T >= 2*floor, so the clamped A stays >= floor too — a
        ; separate lower clamp is unreachable by construction:
        ; engage writes the nominal half of a T>=8 pool => >=
        ; floor, and only this clamp ever lowers it). The anchored
        ; path ALSO retires the posa/budlim drift class: pre-policy
        ; a shrunken pool re-derived SMALLER halves than the
        ; committed posa, leaving strip positions (posa-derived)
        ; and band budgets inconsistent between re-stages.
        ;------------------------------------------------------
        abs   @tv.split.mode
        jeq   split.calc.budget.nominal    ; fresh engage: nominal halves
        mov   @tv.split.posa,tmp2         ; re-stage: A anchors at posA (T intact in tmp0)
        dect  stack
        mov   tmp0,*stack                 ; park T across the clamp (carry convention 3:
        ; single-word stack park, split.paint's proven shape — the clamp
        ; consumes tmp0 for the T-floor limit and the budgetB subtraction
        ; needs T back afterwards)
        li    tmp1,split.floor
        s     tmp1,tmp0                   ; tmp0 = T - floor (upper-clamp limit)
        c     tmp2,tmp0                   ; posa vs limit (jlt <=> first < second)
        jlt   split.calc.budget.alloc     ; posa < T-floor: anchor holds
        mov   tmp0,tmp2                   ; heavy shrink: A yields to the clamp
split.calc.budget.alloc:
        mov   *stack+,tmp0                ; T back
        mov   tmp2,tmp1
        s     tmp1,tmp0                   ; budgetB = T - A (B absorbs all)
        mov   tmp0,@outparm3
        mov   tmp2,@outparm2
        li    tmp1,>ffff
        mov   tmp1,@outparm1              ; geometry OK
        jmp   split.calc.budget.exit
        ;------------------------------------------------------
        ; (5b) Nominal halves; pane B absorbs the slack row.
        ; Persistence of posA stays the caller's job (§9: v1
        ; writes the nominal half at engage time).
        ;------------------------------------------------------
split.calc.budget.nominal:
        mov   tmp0,tmp2             ; text pool
        sra   tmp2,1                ; budgetA = floor(text pool / 2)
        mov   tmp2,@outparm2
        s     tmp2,tmp0             ; budgetB = text pool - budgetA
        mov   tmp0,@outparm3
        li    tmp1,>ffff
        mov   tmp1,@outparm1        ; geometry OK
        jmp   split.calc.budget.exit
        ;-------------------------------------------------------
        ; Refusal: honest zero budgets + refuse marker
        ;-------------------------------------------------------
split.calc.budget.refuse:
        clr   tmp1
        mov   tmp1,@outparm1
        mov   tmp1,@outparm2
        mov   tmp1,@outparm3
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
split.calc.budget.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller