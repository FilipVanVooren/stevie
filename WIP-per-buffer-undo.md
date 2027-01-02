# WIP - per-file-buffer undo: feasibility and phased plan (INVESTIGATION ONLY - no code)

Status: INVESTIGATION COMPLETE / plan awaiting user decisions. AMENDED same day
after a user challenge to the premise verdict (see §0.1 and §3.1). Opened 2026-12-29
as a user side-task: "What does it take to create undo functionality per file
buffer? What does it mean as copy-on-write is already there, so we could benefit
from that." Same hard rule as the search/replace round: planning only, zero
source/test/artifact edits, existing tests read-only. Base: origin/
unsaved-prompt-message @ a054a1af (origin/dev tip 8edbebc5 does NOT yet contain
that hash - merge status of #132-#135 checked at write time - so the branch cuts
from the PR head per the routing instruction; docs-only means zero conflict risk
either way). Every claim cites file:line against that base. Sibling document:
WIP-search-replace-optimization.md (cross-references marked [SR]).

## 0. Premise verdict: copy-on-write does NOT exist here - plainly stated

The user's belief that "copy-on-write is already there" does not hold as a
versioning substrate. What actually exists, mapped with evidence:

- SAMS WINDOW MAPPING, not page sharing. mem.sams.layout programs windows from
  the tv.sams shadows one page-set at a time (module family mem.sams.setup /
  layout / dialogs.on / dialogs.off used throughout dialog flows); edb.line.mappage
  activates ONE row's page per access (called per line inside edb.line.unpack,
  edb.line.unpack.fb.asm:63). No mechanism retains an older page-image while a
  newer one is written; nothing swaps pointers between generations. This is
  address translation, not CoW.
- THE FB-WORK-ROW TRICK is a destructive scratch copy, the opposite of CoW: scan
  and replace unpack a line into framebuffer row 0 precisely because folding /
  composing may damage it (edb.find.scan.asm fold comments; edb.find.replace.asm
  header notes rows 0/1 as work buffers). One generation, overwritten by design.
- INDEX-RUN MACHINERY (edb.file.ixreloc / edb.file.ixrun) relocates and grows
  index runs through the pool; it moves ownership of pages, never preserves
  prior content. Not CoW.
- fb.restore is NAME-COLLISION HOPE FOR READERS: its purpose line says "Restore
  frame buffer to normal operation" (fb.restore.asm:2) - window/shadow resync
  after dialogs, not content restoration. Cite-or-deny: denied.
- Clipboard paths DUPLICATE, they do not share: the file-backed clip actions save
  through fm.savefile (id.file.clipblock) to a disk file (edb.block.clip.asm:62
  clip.save with suffix variants), and the in-memory block copy byte-copies into
  scratch. Either way a second copy is made eagerly; no refer-then-copy-on-write
  discipline anywhere.
- Session-ish machinery restores FILES, not edits: fm.resume (fm.resume.asm:40)
  reloads the most recent file at startup per cfg.hist.resume; favorites/history
  persist preferences/lists. None retains in-session edit generations.
- The open-into-buffer (OIB) confirm flow prevents OVERWRITING a dirty slot by
  asking first - prospective protection, not retrospective reversal.

VERDICT: there is no copy-on-write facility to "benefit from" directly. What the
belief correctly intuitions is that PAGE GRANULARITY is the right grain for
versioning on this machine, because the SAMS pool already manages mutable pages
with marks and extents - and that intuition survives into candidate (a)/(c)
below. Everything version-shaped must be BUILT; the pool is the natural backing
store, subject to the capacity math in §3.

### 0.1 Amendment: the write-back path IS de-facto line-granularity copy-on-write

The §0 verdict stands for any NAMED, INTENDED CoW facility, but it missed that
the routine EVERY edited line goes through on its way back to the editor buffer
already behaves like one. edb.line.pack.fb.asm does not overwrite in place: it
scans the FB row for the >00 termination (label area "1. Scan line for >00 byte
termination", with edb.line.pack.fb.check_setpage as the early stop), asks
edb.hipage.alloc for room ("Check and increase highest SAMS page"), then at
label edb.line.pack.fb.update_index hands @edb.next_free.ptr - explicitly the
NEXT FREE frontier - plus @edb.sams.hipage to idx.entry.update as the line's NEW
location, copies the length-prefixed record out to that frontier
(edb.line.pack.fb.copyline, including odd-length word handling) and aligns the
frontier to 16. The module says it outright (~:123 comment): "the crunch only
appends data and repoints the index". CONSEQUENCE: changed lines land at FRESH
addresses and SUPERSEDED BYTES SURVIVE untouched at their old address for the
rest of the session. Reclaim happens only at close-class events - edb.clear.sams
is called from edb.file.close.asm:227 and fm.newfile.asm:32 (plus bank stubs),
never mid-edit; idx.entry.delete.reorg shifts entry words b->a logically
(idx.delete.asm:23-24); merge rides pack.fb's finishers onto the same frontier
(edb.line.merge.asm:103/:121/:164); the single place old storage genuinely dies
mid-session remains the §23 index-run relocation ("free the old run"). Display
never notices either way: reads go idx.pointer.get -> current entry.

HONEST FORMULATION: the hard half of versioned undo - keeping old versions
alive - is ALREADY the storage model; what lacks is version METADATA and reclaim
PROTECTION. Candidate (a)'s snapshot machinery therefore redesigns around
protecting and indexing existing churn instead of building page-versioning from
scratch (§3.1).

## 1. Current-state map: what reversibility exists today

- NO undo surface at all: grep for undo/revert/undelete across src/modules and
  docs/user-manual.md yields only incidental prose (e.g. fh.file.read.edb.asm:461
  "Undo the name fm.loadfile staged...", tv.asm:55 about config overwrite). No
  routine, no flag, no test.
- Adjacent one-way operations with NO reverse today: typing/enter/delete/merge;
  block move/copy/delete (clipboard holds the copy but nothing re-applies an
  inverse); load-over-slot (OIB asks, never un-asks); REPLACE-ALL explicitly has
  no reverse ([SR] §5 documents its rewrite-bound loop and quadratic shift pass).
- KEY SURVEY: ctrl+z is ALREADY OCCUPIED BY pane.colorscheme.cycle in both focus
  contexts (data.keymap.actions.asm:215 pane.focus.fb, :892 pane.focus.cmdb) -
  the intuitive undo chord collides with a shipped user-facing behavior, so the
  UI flow cannot simply bind ctrl+z without taking color-scheme cycling away
  (open question Q4). Free-and-sane candidates observed absent from the keymap:
  FCTN-Z, ctrl+u, a Main-menu item under a letter shortcut; any choice is a
  user-visible change requiring manual/help updates (docs/user-manual.md is 878
  lines and silent on undo today).
- User manual claims: none about undo/revert (grep empty); colour schemes are
  documented (§10.3 TOC line 47), reinforcing that ctrl+z's current job is
  established behavior worth respecting.

## 2. Semantics: defaults proposed, decision points marked

- SCOPE (settled by user words): history keyed PER SLOT, surviving buffer
  switches; switching buffers never destroys another slot's history. Default:
  keep per-slot rings resident while the slot stays open in the table.
- GRANULARITY: default = coalesce keystroke runs into ONE entry per burst, with
  burst boundaries at (i) idle gap (propose 500 ms class, tunable constant),
  (ii) any structural command (enter/delete-line/merge/block op/load/replace),
  (iii) cursor-home/page jumps optionally excluded. Decision point Q2.
- UNDOABLE OP SURFACE (enumerate to size the inverse-op problem for §3b):
  insert-char, delete-char, newline-split, join-merge, delete-line, delete-EOL,
  block move, block copy (paste), block delete, load-over-slot, replace-one,
  replace-all (ONE synthetic entry tying into [SR] §5 phase-3 batch design).
  Ten-plus inverse implementations if the log route is taken; near-zero extra
  code if the page-version route covers them uniformly.
- DEPTH/MEMORY POLICY: ring of N burst-versions per slot with byte-cap ceiling
  and global watchdog; propose N=8 default, eviction oldest-first, and a hard
  global cap expressed in PAGES copied (not entries) so memory accounting stays
  in the pool's own units. Decision point Q1/Q5. (§3.1 amendment: the
  pages-copied pricing is obsolete - retained generations cost ~zero net pool
  bytes because editing already appends them; the live constraint is metadata
  ring RAM and long-session pool growth.)
- SAVE/CLOSE INTERACTION: default RETAIN history across saves and buffer
  SWITCHES, CLEAR on slot close/table free (history references pages the table
  may reassign); crash/resume: RAM-only history dies with power (that is what
  candidate (d) would change). Decision point Q3.
- DISPLAY CORRECTNESS HANDOFF (the part tonight's work makes tractable): after
  applying an inverse, the restored rows must re-enter the dirty pipeline exactly
  as typed edits do - set the rowdirty flags for restored rows, mark fb.dirty /
  fb.status.dirty / fb.colorize the way the goto path already does before its
  repaint (fb.goto.nextmatch.asm:80-90), let the main loop's refresh draw once
  instead of forcing a vdpdump storm inside undo (same guard thinking as [SR]
  §4 item 1 and §6 phase-1a). The rowdirty/pre-clear infrastructure merged with
  the dirtyrow lane (present at this base) is the hook: undo becomes "restore
  bytes, re-flag rows, yield" rather than a bespoke redraw path.

## 3. Mechanism candidates with honest cost math on THIS machine

Pool geometry facts used below (equ.asm:507-522, verified this week):
sams.pool.edb >a608 with bitmap at +2 (>a60a), sams.pool.base >20,
sams.pool.last >f3, sams.pool.count 211 pages shared by ALL slots and all
index runs; bitmap residency >a60a..; rambuf tenant map reserves +120..+255 for
tv.unsaved.msg and forbids new tenants without re-cutting the map; idx result
arrays exactly full; no provably-dead CPU-RAM range >=256B found by sweep.

Buffer page demand estimate (for capacity math): editor text lives as packed
records in pool pages; at fb.colsline=80 columns and ~80-82 bytes/row plus
record overhead, one 4 KB-class pool page holds roughly 45-50 rows. A 200-500
line working buffer therefore occupies ~5-12 text pages plus its index run
(pages); a pathological 2000-line file approaches ~40-50 pages. Multiply by
open slots and index runs against a SHARED 211-page pool: full-set rotation of
even three generations for one mid-size buffer (~15-36 pages x3) consumes a
large fraction of the pool that other slots' live data already use. Conclusion:
FULL-SET VERSION ROTATION IS NOT VIABLE at useful depths; CHURN-ONLY (true CoW)
versioning is the only page-grain shape that fits - copy ONLY the pages a burst
actually modifies, before their first write.

(a) SNAPSHOT / CHURN-ONLY COW OVER THE POOL ("page-versioning").
    Mechanics: per slot keep a version header (generation id, list of
    (page, version-slot) pairs) + a reserve of pool pages into which burst-touched
    source pages are copied before first modification; undo = pointer swap back
    (remap slot's run pages) + row re-flag per §2. Cost math: per burst touching
    K pages = K x 4 KB SAMS-to-SAMS copies (leaf block move; order of hundreds
    of microseconds per page at 3 MHz - interleaved at burst start, i.e. one
    visible hiccup per burst proportional to K, worst case tens of ms on a wide
    burst) + metadata ~2 B per touched page plus ~8-16 B header (K usually 1-10
    per burst => tens of bytes per version, ring of 8 => sub-KB per slot: RAM
    FEASIBLE only if a home exists - tonight's sweeps say NONE provably dead at
    that scale, so either a sanctioned carve-out or metadata spills into a
    disk-side structure = hybrid with (d)). Code penalty class: NEW module
    (~200-350 lines) + hooks at pack/edit commit points (edb.line.pack.fb call
    sites) + undo dispatcher; does NOT require inverse per op type (uniform
    restore) - its great advantage. Risk: page-reassignment races with table
    ops (close/switch/free) must pin or release version pages explicitly;
    interaction with corridor soft-marks (§32/§36 semantics) needs care so
    reserved-but-uncommitted pages can still be snapshotted. Test impact: new
    suite required (none exists for versioning).
(b) COMMAND/OP LOG WITH INVERSE OPS.
    Mechanics: append inverse-bearing entries per op; undo pops and applies.
    Cost math: entry ~8-16 B; a 256-entry ring = 2-4 KB RAM - STILL no provably
    dead home (tenant map), 1000-entry comfort depth = 8-16 KB impossible;
    therefore depth is RAM-bounded to whatever carve-out exists, else disk-spill
    (see d). Latency per op: negligible (append) - best interactive feel of all
    candidates. Code penalty: LARGE and SPREAD - ten-plus inverse implementations
    (§2 surface) each needing FB-row/SAMS-record/index consistency discipline
    plus a matching test pair; the highest-severity desync risk lives here
    (half-applied inverse = corrupted visible state), and replace-all's deferred
    index rebuild ([SR] §5) would need an inverse-aware companion anyway. Risk:
    highest; reward: finest granularity.
(c) HYBRID: page-versioning (a) for STRUCTURAL/BULK ops (block ops, load-over,
    replace-all as one snapshot boundary) + op log (b) for KEYSTROKE RUNS only.
    Cost math: inherits (a)'s uniformity where breadth matters and (b)'s cheap
    latency where frequency matters; version-metadata home problem identical to
    (a); op-log depth identical to (b). Complexity = sum of pieces but each
    bounded; this is the shape that matches how users actually destroy things
    (bulk mistakes dominate regret; keystroke mistakes are shallow and fast to
    retype). Recommendation shape IF any machinery is approved.
(d) DISK-BACKED JOURNAL via fh.* handlers.
    Cost math: DSR write per flush ~ms class; buffering at burst end gives
    acceptable amortized cost but adds failure modes mid-write (partial journal,
    replay ambiguity -> needs epoch sequence + checksums + replay-at-boot
    plumbing through fm.resume territory); buys persistence beyond session and
    crash survival - the ONLY candidate that answers Q3's cross-session wish.
    Recommend NOT in first implementation; revisit once (a)/(c) prove the
    semantics users want.

### 3.1 Redesign after §0.1: protect + index the EXISTING churn

Because superseded line copies already persist until close-class reclaim,
versioning becomes bookkeeping over facts the storage model already maintains.
Per retained generation keep ~4-6 bytes of metadata (line#, prior frontier
pointer, record length, SAMS page) in a bounded ring per slot; cap generations
per line (propose 4-8); push an entry BEFORE the index repoints on every
pack.fb-family append (typing, enter/delete, merge, block paste, replace-one/all
all route through the same frontier machine - verdict (i)). Undo = replay stored
entries back onto their prior targets (idx.entry.update with the OLD pointer) +
the rowdirty re-flag handoff of §2 (Phase-A display mechanics carry over
unchanged). GC protection rule: any future carve-like or compact-like event must
never free addresses still referenced by the undo set; today's only reclaimers
(clear.sams at close/newfile) free EVERYTHING, so the default semantics are
"undo history dies with the slot's storage" - honest and cheap. Making reclaim
selective is a LATER option, not a prerequisite. Note candidate (a)'s original
K x 4 KB snapshot-copy cost collapses to zero here: nothing needs copying
because nothing was overwritten.

COST RECOMPUTE (this is where the original pricing was wrong): in-session NET
pool consumption of deep undo is approximately ZERO - kept generations are bytes
editing already appends whether or not anyone remembers them. The real
constraints become: (a) metadata ring size and its RAM home - tonight's sweeps
still prove no dead range >=256B exists, so even hundreds of bytes need a
sanctioned carve-out or a spill structure; (b) pool-growth behavior of long
sessions - append-every-pack means extended sessions climb toward the pool top
regardless of undo, and held undo references would BLOCK any future compaction
idea while they exist; (c) close/switch reclaim semantics as just stated.

CAVEAT VERDICTS (verified statically against this base before recommending order):
(i) REPLACE ROUTES THROUGH THE SAME APPEND: edb.find.replace.commit stores the
    composed row via bl @edb.line.pack.fb (edb.find.replace.asm:341) - the identical
    append-and-repoint routine typing uses; no in-place replace variant found.
    Bulk replace preserves superseded lines nearly free too, which STRENGTHENS
    the post-[SR]-phase-3 sequencing note below.
(ii) EXHAUSTION BEHAVIOR IS A CRASH, NOT A REFUSAL: when the frontier cannot get
    a further page, edb.hipage.alloc takes its crash path (edb.hipage.alloc.asm
    :51 "cannot grow. Exhaustion takes the crash path below", :58 jhe ...crash,
    :73-77 bl @cpu.crash). The carve comments' "degrades under pool pressure"
    describe CORRIDOR SIZING AT SLOT-OPEN time, not a runtime safety net.
    Implication: undo adds no pages and cannot make exhaustion likelier, but
    users hitting the wall mid-session will crash today with or without undo; a
    graceful refuse-and-message extension at the same guard is proposed as a
    future nicety, explicitly NOT part of any undo phase.
(iii) SWEEP FOR OTHER IN-SESSION STORAGE DEATH: callers of edb.clear.sams are
    edb.file.close.asm:227 and fm.newfile.asm:32 only (+stubs); line surgery is
    logical (idx.delete.asm:23-24 entry shift; edb.line.del.asm routes through
    idx.entry.delete at :53/:98; block delete likewise, edb.block.del.asm:89);
    merge and copy ride
    the frontier append path (edb.line.merge.asm:103/:115/:121/:164;
    edb.line.copy.asm:97 hipage.alloc); no unlock/lock or autoinsert path writes
    line storage in place. Besides ixreloc's run-move and the two clear callers,
    NOTHING frees line storage mid-session - the churn-preservation premise
    holds.
(iv) SAVE/RESUME SEMANTICS: a save walks lines 0..@edb.lines over LIVE index
    entries (the pack.fb comment at ~:120-126 states the walk and its
    orphan-tolerance explicitly), so orphaned generations are invisible on disk
    naturally - no journal-format question arises for saves; resume/reload
    rebuilds the buffer fresh from file, so RAM-held undo history resets at that
    boundary. State it in any UI wording: undo lives within an editing session
    per slot, full stop.

## 4. Recommendation

Phased, contingent on user answers: PHASE A = op-log for keystroke runs at a
RAM-honest depth (whatever carve-out Q1 sanctions; degrade gracefully to "undo
of last N keystroke bursts" rather than failing when exhausted), proving the UX,
the display handoff via the rowdirty/refresh machinery, and the per-slot scoping.
PHASE B = protect-and-index the EXISTING churn per §3.1 (metadata ring over
pack.fb-family appends + close-class reclaim semantics) - far cheaper than the
originally sketched page-versioning because the old bytes already exist; one
metadata home serves both fine-grained runs and bulk boundaries. PHASE C
(optional, later) = disk journal if cross-session undo becomes wanted. NOT
recommended now: pure-(b) everything-log (inverse surface too wide for the risk
budget), full-set rotation (pool math forbids), Horspool-class algorithm
thinking applied here (different problem entirely - see [SR]).
What the CoW belief buys us (as amended by §0.1): more than the original round
gave it credit for. The GRAIN insight is right AND the machine already keeps
superseded line copies alive until close-class reclaim - so phase B's retention
is essentially free and only metadata + protection discipline need building. The
original §0 denial stands for a named facility; the amendment corrects the
stronger misreading that nothing preserves old bytes. Same honesty lesson as
[SR]'s struck "+113 bound" and this week's withdrawn form1 claim: state what the
machine does, not what the belief hoped.

## 5. Cross-reference duty (sibling doc interactions)

- [SR] §3 placement findings (no dead >=256B RAM; tenant map disciplines rambuf)
  bound WHERE undo version metadata and log rings may live - same constraint
  family, one carve-out decision can serve both features' future phases.
- [SR] §5 phase-3 batch-compose + deferred index rebuild make replace-all a
  SINGLE clean undo entry afterwards (one snapshot boundary around the whole
  batch instead of per-match entries); implementing undo BEFORE that phase would
  mean N inverse entries per bulk replace - sequencing matters. STRENGTHENED by
  §0.1/verdict (i): replace already rides the append-and-repoint machine, so
  after P3 the bulk operation's superseded lines persist for free and the undo
  entry needs only a metadata-ring entry, no storage work. ([SR]'s own analysis
  is unaffected - its quadratic-shift finding is a logical property of the
  index rebuild, not a physical rewrite - so no cross-edit was required.)
- [SR] open question Q2 (scratch-row budget) also decides how many FB rows stay
  free for undo's compose-before-apply staging during undo itself.
- [SR] §4/§6 phase-1a refresh-guard thinking applies verbatim to undo repaints:
  undo must yield through the main loop's conditional refresh, never force a
  vdpdump storm per undiddled step.

## 6. Open questions for the user

Q1 MEMORY APPETITE (RESHAPED by §0.1/§3.1): the old "1-4 KB permanent
   carve-out" pricing is obsolete - in-session pool cost of deep undo is ~ZERO
   because superseded copies already exist. The question shrinks to sanctioning
   a SMALL metadata ring home (order hundreds of bytes to low KB for
   line#/prior-ptr/len/page triples), or accepting a spill-on-pressure
   fallback. Depth now competes with ring RAM only, not pool memory.
Q2 COALESCING UX: keystroke bursts coalesced by idle gap, by command boundary,
   or both - and is the gap visibly felt (propose 500 ms default)?
Q3 PERSISTENCE EXPECTATION: is RAM-only-until-save/close acceptable, or should
   undo survive quit/power (that forces the disk journal, phase C, up front)?
Q4 KEY POLITICS: ctrl+z currently cycles color schemes in both panes
   (keymap :215/:892) - rebind it (and lose that feature), choose FCTN-Z /
   ctrl-U / menu item instead, and update manual + help keys lines accordingly?
Q5 DEPTH BOUND SHAPE (RESHAPED): memory is no longer the binding constraint
   (§3.1), so the natural bounds are PER-LINE GENERATIONS CAP (how many retained
   versions of one line, propose 4-8) plus a GLOBAL ring ceiling for metadata,
   not a byte/page watchdog over pool memory. Sub-question: should caps shrink
   anyway under general pool pressure, given exhaustion crashes today regardless
   of undo (verdict ii)?

## 7. What this doc did NOT do

No source, test, artifact, registry or listing touched; git status carries only
this file. No builds, no instrumentation, no dynamic measurement (static reading
plus this week's verified pool/tenant/refresh knowledge). The premise the user
held was tested, not assumed: §0 states plainly what is and is not there, so the
plan stands on the machine that exists.