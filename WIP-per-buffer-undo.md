# WIP - per-file-buffer undo: feasibility and phased plan (INVESTIGATION ONLY - no code)

Status: INVESTIGATION COMPLETE / plan awaiting user decisions. Opened 2026-12-29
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
  in the pool's own units. Decision point Q1/Q5.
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

## 4. Recommendation

Phased, contingent on user answers: PHASE A = op-log for keystroke runs at a
RAM-honest depth (whatever carve-out Q1 sanctions; degrade gracefully to "undo
of last N keystroke bursts" rather than failing when exhausted), proving the UX,
the display handoff via the rowdirty/refresh machinery, and the per-slot scoping.
PHASE B = add churn-only page-versioning for structural/bulk ops reusing the
same version-metadata layer (one home solved once, two consumers). PHASE C
(optional, later) = disk journal if cross-session undo becomes wanted. NOT
recommended now: pure-(b) everything-log (inverse surface too wide for the risk
budget), full-set rotation (pool math forbids), Horspool-class algorithm
thinking applied here (different problem entirely - see [SR]).
What the CoW belief buys us: the GRAIN insight is right and loads directly into
phase B (page-granularity churn snapshots ARE copy-on-write, implemented fresh
over the pool); the misconception that some CoW facility already exists for free
is corrected in §0 so nobody plans around a phantom - the same honesty lesson as
[SR]'s struck "+113 bound" and this week's withdrawn form1 claim.

## 5. Cross-reference duty (sibling doc interactions)

- [SR] §3 placement findings (no dead >=256B RAM; tenant map disciplines rambuf)
  bound WHERE undo version metadata and log rings may live - same constraint
  family, one carve-out decision can serve both features' future phases.
- [SR] §5 phase-3 batch-compose + deferred index rebuild make replace-all a
  SINGLE clean undo entry afterwards (one snapshot boundary around the whole
  batch instead of per-match entries); implementing undo BEFORE that phase would
  mean N inverse entries per bulk replace - sequencing matters.
- [SR] open question Q2 (scratch-row budget) also decides how many FB rows stay
  free for undo's compose-before-apply staging during undo itself.
- [SR] §4/§6 phase-1a refresh-guard thinking applies verbatim to undo repaints:
  undo must yield through the main loop's conditional refresh, never force a
  vdpdump storm per undiddled step.

## 6. Open questions for the user

Q1 MEMORY APPETITE: sanction a permanent carve-out for undo metadata (order
   1-4 KB, or page-list spill structures) and/or accept disk-spilled version
   stores? Without an answer, phase A depth collapses to a token number.
Q2 COALESCING UX: keystroke bursts coalesced by idle gap, by command boundary,
   or both - and is the gap visibly felt (propose 500 ms default)?
Q3 PERSISTENCE EXPECTATION: is RAM-only-until-save/close acceptable, or should
   undo survive quit/power (that forces the disk journal, phase C, up front)?
Q4 KEY POLITICS: ctrl+z currently cycles color schemes in both panes
   (keymap :215/:892) - rebind it (and lose that feature), choose FCTN-Z /
   ctrl-U / menu item instead, and update manual + help keys lines accordingly?
Q5 DEPTH BOUND SHAPE: fixed ring count, byte/page cap, or adaptive depth that
   shrinks as the pool tightens (corridor pressure awareness)? And should undo
   ever auto-disable mid-burst when the pool watchdog trips (safety over
   completeness)?

## 7. What this doc did NOT do

No source, test, artifact, registry or listing touched; git status carries only
this file. No builds, no instrumentation, no dynamic measurement (static reading
plus this week's verified pool/tenant/refresh knowledge). The premise the user
held was tested, not assumed: §0 states plainly what is and is not there, so the
plan stands on the machine that exists.