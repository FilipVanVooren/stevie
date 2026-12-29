# WIP - search & replace optimization plan (INVESTIGATION ONLY - no code)

Status: INVESTIGATION COMPLETE / plan awaiting user decision. Opened 2026-12-29
as a user side-task: "The search part can possibly be optimized for speed by
using a better algorithm... Also what about the replace functionality - do some
evaluation there and check if things are worth optimization." HARD RULE honored
throughout: no source/test/artifact edits, no instrumentation builds; this file
is the only change on the branch. Static reading + existing unmodified tests as
evidence; every claim cites file:line against origin/unsaved-prompt-message
(a054a1af).

## 0. Headline verdicts (details in §3-§5)

- SEARCH inner loop is NOT where most time goes. The scan is per-LINE bound:
  one SAMS page-map + unpack call per row (edb.find.scan.asm:~100 ->
  edb.line.unpack.fb.asm:63 mappage), plus an optional full extra fold pass
  when case-insensitive, plus VDP counter writes per hit. A smarter matching
  algorithm trims a minority of the work; the two cheap structural wins are
  (a) fusing the case-fold into the compare pass and (b) not forcing a full
  framebuffer refresh+VDP dump on every Find invocation.
- Boyer-Moore-Horspool fails on PLACEMENT before it fails on math: its
  256-byte bad-char table has no provably-dead home in CPU RAM tonight (§3.2).
  Rabin-Karp needs no table but its rolling-hash maintenance costs as much per
  position as today's first-character filter would, so it buys nothing on
  Stevie's corpora (§3.3). Recommendation: micro-opts now, no algorithm swap.
- REPLACE-ALL IS REWRITE-BOUND, and quadratic in matches-per-batch: every
  replacement re-unpacks and re-packs its line AND shifts every following
  same-line index entry with an O(remaining) scan (edb.find.replace.asm
  commit section ~:355-385). Two structural fixes beat any search-side work:
  batch successive same-line replacements into ONE unpack/pack round-trip,
  and defer index rebuilding to once after the all-loop instead of per match.
- Surprising "not worth it": optimizing the COMPARE loop alone cannot move the
  needle a user feels, because repeated Finds pay a forced full-screen VDP
  refresh first (edb.find.search.asm:~28-36 seto fb.dirty + fb.refresh +
  fb.vdpdump unconditionally). That single redundancy likely dwarfs every
  algorithm candidate combined for the press-Find-again use pattern.

## 1. Current architecture

### 1.1 Module map and call flow

Entry surface (keymap, data.keymap.actions.asm): ctrl+f from editor focus opens
the Find dialog (:238); FCTN-R from the Shortcuts menu (:739-740) and ctrl+r
from editor focus (:275-276) open Replace; ENTER inside id.dialog.find fires
edk.act.cmdb.find.search (:778-779); ENTER inside id.dialog.replace /
id.dialog.replace.with fires edk.act.cmdb.replace.enter (:785-789).
fb.goto.nextmatch/prevmatch and edk.fb.find.reset have NO keymap bindings
(grep over data.keymap.actions.asm: zero hits) - they are reached only
internally (the search shows its first match automatically,
edb.find.search.asm:~44).

Flow, Find: dialog.find collects the pattern -> edk.act.cmdb.find.search ->
edb.find.search (edb.find.search.asm:15): paints 'Hits:', hides the CMDB pane,
FORCES `seto @fb.dirty` then fb.refresh + fb.calc.scrrows + fb.vdpdump
(:~26-38), runs edb.find.scan, erases the Hits strip, jumps to the first match
via fb.goto.nextmatch. Flow, Replace: edk.act.cmdb.replace.enter copies search
and replacement strings out of the command line (edk.cmdb.replace.asm:38/:49),
opens id.dialog.replace.confirm with the CMDB pane hidden for screen room
(:61-69), then edb.find.replace.start walks matches with per-match actions
(ENTER / ctrl+r = replace.one :44-48, ctrl+n = skip :50-51, ctrl+a = replace.all
:53-54 -> edk.find.replace.all after closing the prompt).

Scan internals (edb.find.scan.asm): edb.find.init clears the two result index
arrays with the >ff "unset" sentinel and seeds startln/endln (edb.find.asm:15-30;
sentinel choice visible in the film call); the pattern is copied verbatim from
cmdb.cmdall into edb.srch.str (80 bytes) and its length taken from cmdlen's MSB
(~:46-52); case handling folds the PATTERN once into edb.srch.stru and points
edb.srch.cmpptr at whichever copy compares (~:56-70); block markers M1/M2, when
set, narrow the line range (~:71-77); then per line: edb.line.unpack into frame
buffer row 0 as scratch (~:100), a length shortcut that skips rows shorter than
the pattern (~:108), an optional in-place fold pass of the whole row when
case-insensitive (~:115-130), then the character compare loop (~:138+). Matches
are recorded as (line, column) pairs into edb.srch.idx.rtop (>f100, 1024 bytes =
512 entries x 2) and idx.ctop (>f500, 512 bytes = 512 x 1) with a hard 512-match
cap that halts the scan with a memory-full message (~:170-180); a putnum updates
the live hit counter on EVERY hit; FCTN-4 aborts between lines via a CRU keyboard
poll (`bl @>0020`, ~:205).

### 1.2 Data structures and where time actually sits

The compare loop reads FRAME BUFFER ROW 0 - CPU-visible RAM, not VRAM - so the
inner loop has no VDP latency; VDP cost lives elsewhere (the forced refresh/dump
above, the per-hit putnum, the per-line counter putnum via jop). Per-line fixed
costs: edb.line.mappage activates the row's SAMS page (edb.line.unpack.fb.asm:63)
then the record is copied/unpacked into the scratch row; call overhead and the
map check happen even when consecutive rows share a page. Case-insensitive mode
adds a second full pass over the row (~8 instructions/char: movb, ci/jlt,
ci/jgt, ai, movb, inc, dec, jgt - foldline loop ~:120-128). Compare inner loop
today: mismatch path is cb+jne = 2 instructions per rejected character; the
nomatch handler then resets the pattern pointer and retries FROM THE NEXT
POSITION with no bad-character shift (~:182-190), i.e. worst-case O(n*m) with
zero skipping; a continuing partial match costs ~5 more instructions per char.

### 1.3 Today's complexity class

Per line: O(rowlen * avg_partial_compare) naive-with-no-skip, plus O(rowlen)
fold pass when insensitive, plus one unpack/map round trip. Per search: O(lines)
round trips + O(hits) VDP writes + the forced pre-scan refresh. Replace-all:
O(matches * (unpack + pack + O(remaining same-line entries))) - quadratic in
matches sharing lines (see §5).

## 2. Feature matrix (anything an algorithm change must preserve)

| # | behavior | evidence |
|---|----------|----------|
| F1 | pattern up to 80 chars, copied verbatim from command line | edb.find.scan.asm cpym2m data cmdb.cmdall,edb.srch.str,80 |
| F2 | empty pattern = no-op early exit | same file, jgt/exit branch after strlen store |
| F3 | case-sensitive vs insensitive toggle (^C) shared by three dialogs | edk.cmdb.replace.asm case.toggle; keymap :304/:307/:310 |
| F4 | insensitive compare folds BOTH pattern and row to upper in place on a scratch copy (damage-free by contract) | edb.find.scan.asm foldstr + foldline comments |
| F5 | search range narrows to block markers M1-M2 when set | edb.find.scan.asm ~:71-77 |
| F6 | results stored as ordered (line, col) index, >ff unset sentinel, wrap-around navigation via curmatch | edb.find.asm init; edb.find.search.asm first-match jump |
| F7 | hard cap 512 matches, then memory-full message stops scan | edb.find.scan.asm bufffull |
| F8 | live hit counter during scan; final completed/aborted message; one-shot overlay clear task | showmatches putnum; done path; tv.task.oneshot |
| F9 | FCTN-4 aborts between lines (keyboard responsiveness contract) | bl @>0020 poll per line |
| F10 | goto next/prev keeps edits: packs current row before moving | fb.goto.nextmatch.asm:30 pack.fb |
| F11 | replace-one/skip/all with confirm-each dialog; all closes prompt then loops with busy indicators and counters | edk.cmdb.replace.asm :138-198; edb.find.replace.all loop |
| F12 | replace does NOT rescan: later same-line columns shift by length delta; longer-than-row lines left untouched; index stays authoritative | edb.find.replace.asm header Notes + commit shift loop |
| F13 | locked buffer refuses replace-all | edb.find.replace.all locked branch |
| F14 | search string persisted across invocations via command buffer semantics | edk.act.cmdb.find.search getlength/cpym2m pair |

Coverage gap noted for planning: replace.test.cjs covers the replace UX
(walks matches, ^A bulk, skip exclusion, empty replacement, no-hit text, ENTER
semantics, screen policy, help listing) but there is NO dedicated find/search
suite - scan correctness today rides on multifile/fileio adjacency only. Any
phase touching the scan loop must close that gap first (§6 phase 0).

## 3. Algorithm evaluation matrix (TMS9900-specific)

Context for all candidates: TMS9900 at ~3 MHz, 16-bit words, MOVB stores/loads
the HIGH half of a register (house trap), CI/CP byte-vs-word operand quirks, no
barrel shifter for arbitrary rotates beyond SLA/SRA family, MPY/DIV exist but
multiply is multi-cycle and DIV expensive relative to ALU ops. Frame buffer
rows are CPU RAM (§1.2), so per-character costs below are real ALU/memory costs,
not VDP stalls.

### 3.1 (a) Tightened naive with first-character prefilter - RECOMMENDED CORE

Today's mismatch already rejects fast (cb+jne) but pays a full handler reload
(pattern ptr reset, counters clear, matchcol store) before retrying. A
register-disciplined prefilter holds the folded first pattern char in a
register and gates the heavy path on it: per non-matching char cost becomes
cb-style compare + one conditional skip branch (~3 instrs) versus today's ~7 on
the nomatch path; matching-prefix behavior unchanged. Expected gain class on
realistic corpora (rows <=80 chars, patterns mostly 2-12 chars, English/source
text alphabets): 20-40% of the COMPARE portion only; since compare is a minority
of per-line work (§1.3), end-to-end search gain is modest single-digit percent
unless paired with §4 items. Code penalty: ~10-15 changed instructions in
edb.find.scan.asm compare/nomatch blocks, no new state, no RAM. Risk: low; the
prefilter char must respect case folding (compare folded row char against folded
pattern[0], which cmpptr already guarantees). Test impact: existing behavior
pins unchanged; add find-suite cases (§6).

### 3.2 (b) Boyer-Moore-Horspool - REJECTED ON PLACEMENT, then on math

RAM question answered concretely: the bad-char table needs 256 bytes indexed by
character value. Candidate homes checked tonight: rambuf (core2.top >a100) is
SHARED scratch with a documented tenant map including the drawer staging window
[0..75] and compose area [+32..+110] (equ.asm tenant map, WIP-multi-file-buffer
§38) - using it for a persistent table collides by design; cat.* lists are
catalog-owned while any browser/dialog flow runs; edb.srch.idx arrays are exactly
full (rsize 1024 = 512x2, csize 512 = 512x1, equ.asm:963-969 - zero slack);
the >adfa.. slack is 6 bytes; sweeps for dead CPU-RAM ranges >=256B found none
(this session's raw-hex discipline). Compressed variants (4-bit packed shifts,
128-byte low-alphabet table + naive fallback) shrink the table but add
shift/mask ops per probe, eating the theoretical advantage. Table-BUILD cost per
invocation (256 passes over pattern or over alphabet) is trivial against scanned
rows, so build cost is NOT the objection - placement is. Math objection stands
independently: on <=80-char rows with short patterns, bad-char skips save at
most a few positions per row while the probe overhead per position grows; the
skip advantage materializes on long patterns over long token streams, which
Stevie's corpus shape rarely presents. Verdict: not worth it without a user-
sanctioned RAM carve-out AND a long-pattern use profile; neither proven.

### 3.3 (c) Rabin-Karp rolling hash - VIABLE BUT POINTLESS HERE

No table required (placement problem vanishes), update per window slide is a
few ALU ops IF reduction is mod 2^k via AND mask (cheap on 9900: single AND) -
but mod-2^k hashing on natural text correlates badly (low bits carry little
entropy), inflating spurious hits whose verification (memcmp of m chars) costs
more than the saved compares; proper reduction needs mod-prime => DIV per slide
=> worse than naive. Hybrid double-mask hashes double the maintenance for
partial entropy gains. On Stevie corpora expected net effect vs §3.1: negative
or neutral. Kept in the matrix for completeness only.

### 3.4 (d) One paragraph each, earned or not

Sunday variant: extends Horspool's shift by one char lookahead; inherits
Horspool's placement rejection wholesale - dismissed in a sentence, earns no
implementation. Two-Way / critical-factorization: optimal O(n+m) worst case but
requires factorization bookkeeping and Galil-rule overlap handling per match
region; implementation risk on hand-written assembly far exceeds any measurable
gain at n<=80 per row - dismissed. Set-matching (Aho-Corasick style multi-
pattern): irrelevant - Stevie searches one pattern at a time (F1/F2).

## 4. Is it worth it - honest math

Where a user pressing Find repeatedly actually spends time, in order of
magnitude for a typical 200-2000-line buffer:

1. FORCED PRE-SCAN REFRESH: edb.find.search.asm sets fb.dirty unconditionally
   then fb.refresh + fb.vdpdump of every screen row (~26-38). When the view has
   not changed since the last draw (the common repeat-find case) this is a pure
   waste of a full VRAM write stream - plausibly the single largest wall-clock
   item in the whole feature, larger than every algorithm candidate combined.
2. PER-LINE UNPACK/MAP round trips (§1.3): hundreds-to-thousands of SAMS map
   checks + row copies per search. Batching N rows per map activation amortizes
   call overhead but changes scratch-row management (row 0 doubles as work row;
   multi-row staging needs 2+ free rows or streaming discipline) - medium-risk
   phase-2/3 material, not a micro-opt.
3. CASE-INSENSITIVE FOLD PASS: a second full pass per row (~8 instr/char plus
   memory round trip). Fusing folding into the compare pass (upper() inline on
   the loaded byte via the existing ci/jlt/ci/jgt chain, +~3 instr/char but
   ZERO extra pass) removes an entire row traversal: clear win whenever F3 is
   off? No - fused form costs slightly more per char in sensitive mode unless
   gated; gate on edb.srch.case at loop entry to keep sensitive mode pristine.
4. COMPARE LOOP itself: §3.1 micro-opt; minority contributor.
5. VDP counter writes: per-hit putnum and per-line jop putnum are word-write
   streams; throttling the per-line counter (show every Nth line) trades liveness
   feedback for speed - a USER-VISIBLE trade, listed as open question Q3, not
   decided here.

Measurement caveat, stated plainly: everything above is static analysis bounding
CLASSES of cost; nothing here was timed. For a later sanctioned phase, the cheap
harness methodology is: reuse replace.test.cjs boot patterns, add timing probes
AROUND existing entry points (edb.find.scan call sites) reading the emulator's
cycle counter if exposed, or wall-clock machine.run() deltas across identical
fixtures at fixed seed corpora; propose-only, executed nowhere in this doc.

## 5. Replace evaluation - rewrite-bound, and quadratic where it counts

Per match (edb.find.replace.asm prepare/compose/commit): validate index entry,
unpack the match's line into FB row 0, compose the post-replacement line into
row 1 via up to four xpym2m region copies (:236/:253/:272/:301), then COMMIT:
edb.line.pack.fb writes the row back into the SAMS editor buffer and clears
fb.row.dirty (:~340-347), then a shift loop walks EVERY remaining index entry
and adjusts columns of later same-line matches by the length delta (:~355-385),
skipped entirely when delta==0. edb.find.replace.all loops curmatch..matches
calling exactly this body plus two putnum counter writes per iteration.

Consequences, plainly:

- REPLACE-ALL IS REWRITE-BOUND. The upfront edb.find.scan runs once; every
  subsequent unit of work is a SAMS unpack+pack round trip plus index surgery.
  Search-side algorithm work therefore does NOT speed up replace-all at all
  beyond the initial scan share. Say-so rule satisfied: any future "make
  replace faster" proposal that starts with matching algorithms starts in the
  wrong place.
- QUADRATIC EXPOSURE: the shift loop is O(remaining entries) per replacement
  and it rescans entries for same-line membership one by one; a batch with K
  matches on the same line costs O(K^2) index visits. With the 512-match cap
  this is bounded but reachable (512^2/2 visits worst case per line group).
- BATCHING WIN: consecutive replacements frequently land on the SAME line (many
  hits per row in dense text); today each one repeats the full unpack+pack
  round trip and rewrites the line from scratch. Composing N successive
  replacements for one line into a single unpack->compose-chain->pack sequence
  cuts SAMS traffic by the batch factor and collapses the K^2 shift scan into
  one pass applying cumulative deltas. This is the highest-value replace-side
  change identified.
- DEFERRED-INDEX WIN: replacing the per-match shift loop with "mark dirty lines
  during the all-loop, rebuild affected index slices once at completion" moves
  the quadratic term out of the per-match path entirely; correctness depends on
  F12's no-rescan contract staying true, so the rebuild must reproduce exactly
  today's shifted-columns semantics (testable directly).
- Confirm-each UX (F11) is unaffected by either win: one-at-a-time replaces stay
  single-round-trip by definition; the wins apply to ^A/all paths and to
  rapid-fire one-paths only insofar as lines repeat.

Worth-optimizing verdict: YES for the two structural items above (bounded,
testable, no algorithm risk); NO for anything shaped like "better matching
algorithm helps replace".

## 6. Recommendation + phased plan sketch (no implementation yet)

PHASE 0 (prerequisite, test-only): close the missing find-suite gap - port
replace.test.cjs scaffolding into a find.test.cjs covering F1-F9 behaviors
(pattern lengths 0/1/80, case toggle both modes, block-range narrowing, 512-cap
boundary, abort path, wrap navigation). Rollback shape: none needed (tests
only). This is where any later phase's regressions become visible.

PHASE 1 (low-risk micro-opts, smallest diff): (1a) skip the forced
fb.refresh/vdpdump when the framebuffer is already valid and topline unchanged
(edb.find.search.asm guard around the seto/refresh/dump trio); (1b) fuse the
case fold into the compare pass behind an edb.srch.case gate (removes the
per-row second traversal in insensitive mode); (1c) first-character prefilter
with tight nomatch skip (§3.1). Expected gain class: (1a) dominates wall clock
for repeat finds; (1b) meaningful in insensitive mode; (1c) modest. Risk notes:
1a must not stale a desynced framebuffer - guard on the EXISTING dirty flag
semantics, fall through to full refresh otherwise; 1b must keep scratch-row
fold-damage contract intact (it compares folded-on-the-fly, so the scratch row
stays unfolded - strictly safer than today); 1c touches only the compare block.
Test strategy: phase-0 suite green before/after each sub-item individually.

PHASE 2 (structural, contingent on phase-1 measurements or user appetite):
multi-row batching of unpack/map in the scan loop (amortizes SAMS call
overhead; needs scratch-row budget decision - see open question Q2). Medium
risk; rollback = revert to per-line loop (isolated by construction).

PHASE 3 (replace-side, contingent on §5 findings being confirmed by a timing
pass): (3a) same-line batch compose for replace-all; (3b) deferred index rebuild
replacing the per-match shift loop. Both change hot paths under F12's contract -
phase-0-style replace suites extended with K-matches-per-line fixtures pin
column-shift semantics exactly before starting. Highest value per unit risk on
the replace side; zero benefit to search speed, stated again deliberately.

NOT PHASED: BMH/RK/Sunday/two-way/set-matching (§3) - rejected or dismissed on
placement/math grounds; revisitable only if the user supplies a long-pattern
corpus profile or sanctions a RAM carve-out (open question Q1).

## 7. Open questions for the user

Q1: RAM reservation appetite - would a permanent 256-byte (or compressed 128-
    byte) carve-out for a bad-char table ever be acceptable? Only answer that
    can resurrect Horspool-class algorithms; tonight's sweeps say no free home.
Q2: Scratch-row budget for phase-2 batching - how many framebuffer rows may the
    scan own transiently (today row 0 is the work row; the drawer stages [0..75]
    of rambuf separately)? Answers decide whether batching streams or stages.
Q3: Liveness trade - is the per-line progress counter (putnum via jop) allowed
    to throttle to every-Nth-line for speed, or is continuous feedback sacred?
Q4: Priority between search latency and replace throughput when they conflict
    for review attention (both phases compete for the same test scaffolding).
Q5: Does the adversarial worst case matter for this editor's use profile (very
    long patterns over repetitive text), or is the realistic corpus assumption
    (short patterns, source-ish text) sufficient grounds to leave O(n*m)
    worst-case compare in place forever?

## 8. What this doc did NOT do

No code, tests, artifacts, registries or listings touched (git status carries
only this file). No builds run; nothing regenerated. No dynamic measurement -
the §4 ordering is static reasoning flagged as such, with a propose-only
methodology for a later sanctioned timing phase. Coverage gaps named, not papered.