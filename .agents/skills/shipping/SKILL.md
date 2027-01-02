---
name: shipping
description: How Stevie work ships today — the owner ↔ orchestrator ↔ worker lane split, bounded lane briefs, isolated worktrees, verify-by-grep build gates, tracked-artifact realignment, version-bump ceremony, manual/images/PDF pipeline, review gates against a known-red floor, central merge mechanics, the working-digest ledger, and task-duration planning (predicted bands per complexity class). Use when dispatching a worker lane (including its duration prediction, §12), reviewing or accepting a diff, pushing/opening/merging a PR (especially stacked PRs), provisioning a fresh worktree, bumping the version, or arguing whether a red test is yours. This skill holds LAW; volatile state (headroom, current version, open PRs, which suites are mid-flux) lives in the digests named at the bottom — never hardcode it here.
---

# Shipping: how work lands in this repo

Three roles, strict boundaries. Most shipping failures in this repo's history
were boundary violations, not technical ones: a worker pushing, two lanes
editing one file, an orchestrator trusting memory over source, a merge
swallowing an unreviewed upstream PR. Every rule below traces to one of those.

## 1. Roles and the shipping loop

**Owner.** Decisions and merges only. Merges are never delegated unless the
owner explicitly authorizes each merge. Nothing else in this document gives
anyone merge authority.

**Orchestrator.** Scopes bugs and features, dispatches worker lanes against
bounded briefs (§2), reviews every returned diff against the gates (§5, §9),
resolves cross-branch conflicts centrally (§10), pushes, opens PRs, keeps the
working digest (§11). The orchestrator is the single voice that talks to the
owner about state.

**Worker.** Implements in an isolated worktree (§4), conventional commits,
LOCAL COMMITS ONLY — never push, never merge, never remove worktrees. The
worker returns evidence (§2 report contract) and stops.

The loop, in order:

```mermaid
flowchart LR
    A[scope] --> B[dispatch bounded brief]
    B --> C[worker: build + test in worktree]
    C --> D[orchestrator review: diff + gate re-run]
    D --> E[push + open PR]
    E --> F[owner merges]
    F --> G[central post-merge verification]
    G --> H[sync + stack dependents]
    H -. next item .-> A
```

Never skip forward. A PR opened without the orchestrator's gate re-run, or a
dependent stacked before its base is proven merged (§3), violates the loop.

## 2. Lane brief template (dispatch contract)

Every dispatch carries all seven elements. A brief missing one is incomplete —
the worker may ask, or proceed only on the parts that are stated.

1. **Mission + why.** What ships and what problem it solves, one paragraph.
2. **HARD BOUNDARIES.** Exact files/dirs the lane owns. Across concurrent
   lanes these sets must be DISJOINT (§3). Anything outside the boundary is
   read-only for the worker.
3. **Setup/provisioning.** Worktree recipe (§4), env exports, dependency
   copies. State the exact commands; do not assume prior state.
4. **Build & test gates.** The exact commands from §5/§9 the lane must pass,
   with the per-lane green expectation and any known-red allowance it may
   inherit (with its isolation evidence attached).
5. **Report contract.** The worker returns: base sha, commit shas, gate
   tallies (per-mode pass/fail counts), surprises encountered, and withheld
   claims. Not "done" — numbers and shas.
6. **Standing rule: honesty over polish.** A withheld claim beats an invented
   one. Disclose defensive/unreachable code paths AS unreachable; disclose
   vacuous test passes as vacuous; disclose stale artifacts you could not
   refresh. Candour kept reviews fast in practice; concealment cost extra
   rounds every time it happened.
7. **Duration prediction.** The complexity class and predicted band from
   §12, plus the separately-budgeted orchestrator overhead. A lane without a
   stated prediction is unpriced.

## 3. Disjointness and stacking laws

- **One writer per file.** A second scope touching the same file joins the
  SAME worker branch via steer — it never becomes a parallel lane. Two
  writers on one file means one of them ships a clobber.
- **Stacked PRs merge in dependency order.** Before merging anything
  downstream, prove the ancestry from the command line:

  ```bash
  git merge-base --is-ancestor <base-pr-tip> origin/<dependent-branch> \
    && echo OK || echo WRONG-BASE
  ```

  If the check fails, the downstream merge would silently swallow the
  upstream PR unreviewed. Fix the stack order first.
- **Verify-and-cite.** Before asserting ANY fact about code, history, or
  test state, grep/read the source and cite what you read. Orchestrator
  memory-errors have been caught by lanes three times; this rule exists
  because of it, and it binds the orchestrator hardest (everyone trusts the
  dispatch text).
- **Committed-blob attestation.** Before push, verify claims against
  `git show HEAD:<file>`, never against working-tree belief — a lost hunk
  between belief and commit once left the source unassemblable while the
  suites stayed green against stale committed artifacts.

## 4. Worktree provisioning recipe

**Always absolute paths.** A relative `git worktree add` nests the worktree
inside the repo — it bit us twice:

```bash
git worktree add /Users/<you>/github/ti994a/wip-<lane>/stevie -b <branch> origin/dev
```

`origin/dev` is the integration branch (repo HEAD points at it). The layout
`<parent>/stevie` with siblings under `<parent>` is not cosmetic: the docker
build mounts `BUILD_DIR/../..` as `/workspace` and hard-codes the names
`stevie` and `spectra2` (see code-refactor §9). Any other parent naming
breaks every container lookup and ALL modes skip with exit 0.

A fresh worktree is NOT runnable until three provisions land:

1. **Real `spectra2` directory copy**, at `<worktree>/../spectra2`.
   `build.sh` includes `../../spectra2/src/...`; a symlink is insufficient
   (docker dangles relative symlinks and refuses `/tmp` bind sources —
   proven twice). Copy from a known-good provisioning worktree with
   `rsync -a`, not `ln -s`.
2. **`tests/node_modules`**: symlink it to the main checkout's install (the
   provisioning lineage, per the comment in `.gitignore`), or fall back to
   `cd tests && npm install`. Both forms are gitignored.
3. **Env exports:**

   ```bash
   export JS99ER_HOME=<path to js99er checkout with npm deps installed>
   export LAB_HOME=<path to ti99er-lab checkout>   # needed for capture/pdf tools
   ```

   Point `JS99ER_HOME` only at a checkout whose layout the harness expects
   (code-refactor §7); other js99er copies on disk moved their emulator
   directories and will mislead you.

Test invocation — either form is legitimate; the first is canonical:

```bash
./tests/run.sh 2480 3080 6080 editing picker      # modes explicit; case names
./tests/run.sh --no-build 3080 editing            # reuse build/bin as-is
STEVIE_TEST_MODE=6080 node --test cases/foo.test.cjs   # from tests/, one-off
```

Only `2480`, `3080`, `6080` exist — mode 4880 was dropped from the tree by
owner directive (recovery recipe: `docs/devs/building.md` §Restoring VDP
mode 4880). Treat any mention of four modes as stale.

## 5. Build gates (verify-by-grep, never trust exit codes)

```bash
bash build/build.sh 2480 3080 6080     # pass modes EXPLICITLY
```

Two facts make exit codes worthless here:

- With no arguments the script builds **3080 ONLY** (`vdpmodes=(3080)`).
- A failed mode logs `Skipping to next mode` and continues; the script still
  **exits 0**. A failed build leaves STALE images, and tests then pass
  against the old ROM and lie to you.

Gate checklist after every build (run them, do not skim):

1. Case-insensitive grep of the raw log for
   `.error|aborted|unsupported|file not found` — must be 0 hits. House raw
   signatures (code-refactor §10.2): `Unknown symbol|*****|Errors? found|
   Skipping to next mode|DRIFT`. Note `"Skipping to next mode"` is ALWAYS
   fatal; `"Skipping copy to /Volumes/FINALGROM"` is ALWAYS benign. Harvest
   raw log sections, not filtered summaries.
2. Fresh composites for every requested mode: `build/bin/stevie24_8.bin`,
   `stevie30_8.bin`, `stevie60_8.bin` — each exactly 131072 bytes
   (16 × 8192), timestamp newer than the build start.
3. `python3 build/tools/gen_vectors.py check` — must print
   `src matches registry`. (`build.sh` runs this plus `check_structs.py` as
   pre-flight guards; run them standalone too.)
4. Cross-worktree leakage check: after ANY docker/toolchain build anywhere,
   `git -C <main-checkout> status --short -- build/` must come back empty.
5. Zero-vector prohibition (owner rule, Jan 2 2027): generated
   `src/modules/rom.vectors.*.asm` must NEVER contain a zero-valued slot
   word — run
   `grep -nE 'data[[:space:]]+0([[:space:];]|$)' src/modules/rom.vectors.*.asm`
   and require ZERO hits in every receipt. A zero vector turns any stray
   execution into a silent wrap to >0000; an undefined slot points at
   `cpu.crash` instead — same word size, stability preserved, faults loud
   and diagnosable. Generator-side enforcement (auto-substitution +
   rejecting hand-requested zeros) is tracked in
   `delegations/vector-zero-audit/`; until it lands, THIS GREP IS THE GATE.

Cross-bank calls go ONLY through stubs/trampolines + the vector registry +
the generator; `build/vector-registry.txt` is hand-maintained source of
truth and feeds `gen_vectors.py`. Mechanics live in the bank-refactor skill.

**Never blanket `git restore build/`** — `build/vector-registry.txt` lives
under `build/` and is a hand-maintained INPUT, not an output. Restore
regeneratable outputs by rebuilding; never by wiping the directory.

**Bank size guards: never lift a threshold.** A bank that crosses its `.ifge`
guard gets relocated code, not a bigger constant. The how belongs to
bank-refactor (dependency audit, registry surgery, trampoline twins);
headroom comes from `build/tools/bank_report.py` and the build's own
headroom table — read them live, never from a remembered number.

## 6. Tracked artifacts and realignment

`build/bin/*`, `build/list/*` and `build/.buildinfo/*` are COMMITTED. They
deliberately LAG sources between merges — do not treat artifact churn as a
defect, and do not fight it lane by lane.

Post-merge realign chore (orchestrator, after each landing that changes
sources): rebuild all modes, then ONE commit staging EXPLICIT paths only:

```bash
bash build/build.sh 2480 3080 6080        # gates per §5 first
git add build/bin/stevie24_8.bin build/bin/stevie30_8.bin build/bin/stevie60_8.bin \
        build/bin/stevie_b*.bin build/list/ build/.buildinfo/
git commit -m "chore(build): realign tracked artifacts"
```

When two merged branches BOTH carried artifact updates, assert the conflict
set is artifact-only programmatically BEFORE resolving theirs-side
(`git diff --name-only --diff-filter=U | grep -v '^build/'` must be empty),
then rebuild anyway — fresh regeneration supersedes both sides. Resolver-first
ordering applies (code-refactor §9.7): hand-resolve source-of-truth files
before any sweep or regeneration, and assert resolver outputs exist.

Commit hygiene: regenerated binaries and listings normally ride with the
source commit; tooling (`build/tools/*`, `build/stub-raw/*`), docs and skill
changes get their OWN commits, separate from source and from artifact churn.
Docs-only branches skip builds entirely.

## 7. Version-bump ceremony

Canonical string sites — all bumped in ONE commit (table mirrored in
`docs/devs/building.md` §Version string; re-read it, it is the source):

| Site | Occurrences (example counts) | Shape |
|---|---|---|
| `src/modules/rom.header.asm` | ×3 | `stri 'STEVIE <ver>-<mode>'` cartridge-menu entries |
| `src/modules/data.dialogs.asm` | ×4 | three `txt.stevie` menu headers + the About line (`Stevie <ver>` — mixed case!) |
| `README.md` | ×1 | the `Version …` line under the title |
| `docs/user-manual.md` | version claims | intro stamp + closing note |

Strings are length-fixed (padded `text`/`stri`), so a bump never moves ROM
addresses. Ceremony:

1. Bump all sites in one commit; find the current version by reading the
   sites, never from memory.
2. Prove zero stragglers: grep the whole tree for the OLD version string,
   CASE-INSENSITIVELY (dialogs spell it `Stevie`, header `STEVIE`),
   excluding changelog-ish and WIP docs — hit list must be empty apart from
   the exclusions you name.
3. Rebuild all modes in the same or immediately-following commit (§5 gates);
   `tests/cases/navigation.test.cjs` reads the ROM header and pins it.
4. Images and PDF stay stale until the next capture pass — schedule the
   consolidated doc pass right after (§8). Bumps ride with user-visible
   string changes; pure moves/refactors/bugfixes take NO bump (see
   bank-refactor Phase 4, code-refactor §8).

## 8. Manual, images and PDF pipeline

Detail lives in the user-manual skill; this is the merge-time ordering.

- Edit `.md` SOURCES only — never the PDF, never a generated page.
- Regenerate in ONE canonical pass. Capture first into a SCRATCH directory,
  because `capture.cjs` DELETES its output directory before capturing
  (`fs.rmSync(OUT, …)`) and skips failed navigations with a logged `FAIL`
  while continuing — running it straight onto the canonical set can destroy
  good images and silently drop others:

  ```bash
  node tests/screenshots/capture.cjs /tmp/shots-<lane>
  ls docs/images/manual/*.png | wc -l          # canonical full-set count (example: 22)
  ```

  EXPECT a predicted changed-set derived from the merged PRs' screenshot
  evidence. Any UNEXPECTED pixel diff gets investigated, not shipped
  silently; any screen whose navigation FAILED is re-run, never accepted as
  a deletion. Read the output log — exit codes are again not the arbiter.
- Copy ONLY the changed/verified PNGs into `docs/images/manual/` (canonical
  full-set policy: every image there is referenced by the manual).
- Coherence gate, then repack:

  ```bash
  node tests/manual/check.cjs      # links, tables, §refs, version stamps
  node tests/manual/pdf.cjs        # repacks docs/user-manual.pdf
  ```

- Determinism check when suspicious: run the capture twice; two runs
  byte-identical (modulo nothing — compare with `cmp`, expect equal).

## 9. Review gates and the known-red floor

**Red-green discipline is mandatory for bug fixes.** Prove the test FAILS on
pre-change code (stash → rebuild → observe the failure), then passes after.
A regression test that was never seen red is a guess. Extends to
merge-repair smoke expectations. Cheapest upgrade: RE-INJECTION proof — after
strengthening a suite, temporarily re-inject the fixed defect; the suite must
fail EXACTLY the targeted cases.

**Committed tests may only use states a user can produce.** No memory pokes
to fake a condition the UI cannot reach. Emulator forensics probes
(`tests/probe-*.cjs`) are scratch and get deleted before commit unless they
earn a permanent home in `tests/cases/`.

**Known-red floor.** A lane is judged against its per-lane green expectation,
tolerating a KNOWN-RED floor ONLY when the red is A/B-proven pre-existing on
a pristine baseline checkout (environment-drifted timing pins; frame-budget
flakes that a rebased settle idiom heals). The rule:

- A red you did NOT cause stays tolerable ONLY with isolation evidence —
  reproduce it on pristine `origin/dev`, record the reproduction, name it.
- A red you caused is yours. Full stop. No exceptions, no "probably
  environment".

Timing-pin suites destabilize under multi-lane CPU contention; when several
lanes run concurrently, baseline reproduction is mandatory before anyone
blames a diff.

## 10. Merge-time mechanics (orchestrator only)

Sequence, in order, after each dependent step:

1. `git fetch origin --prune`.
2. Confirm tip + PR state via the forge API before acting on any PR — local
   refs lag; an aborted checkout has once let verification run against the
   wrong tip (guard with `rev-parse`).
3. Resolve collisions centrally (§6 recipe). Never delegate a conflicted
   resolution into a worker lane mid-merge.
4. After EACH landing, re-verify the affected gates (§5) before starting the
   next dependent step — one landing invalidates the next stack link's
   assumptions.
5. Update the working digest (§11) after every state change: landed,
   blocked, dispatched, awaiting owner.

## 11. Digest and plan-file conventions

Persistent ledgers live OUTSIDE the repo, in the working directory:

- **MORNING-DIGEST.md** — the session-state ledger and single source of
  truth: done / in-progress / blocked / decisions. Updated after every state
  change (§10.5). If it disagrees with reality, reality wins and the digest
  gets fixed first.
- **PLAN-\*.md / WIP-\*.md** — scoped designs and append-only work logs
  (house style: dated `## NN.` sections with a Status line; see
  `WIP-multi-file-buffer.md` precedent in code-refactor). When a design is
  replaced, mark SUPERSEDED explicitly IN the file — never delete history,
  never leave a dead plan looking alive.

Separation of concerns, non-negotiable: **skills hold law; digests hold
state.** Never cross-contaminate — a volatile number does not belong in a
skill, and a rule does not belong in a digest.

## 12. Task-duration planning (law)

Every dispatch predicts its own duration BEFORE launch, from the measured
band table below; the actual is recorded at close-out and compared. Bands
are law for estimates; the anchor lists are observed examples that grow
with bookkeeping, never hardcoded volatile counts.

| Complexity class | Predicted wall (worker clock) | Anchors observed (example) |
|---|---|---|
| Micro-probe / single traced question | 5–15m | skills-doc write-out |
| Focused diagnostic — known suspect + repro specified | 15–25m | picker-marker probe, red-residue diag, loadbuf diag |
| Open-ended forensic sweep — multi-hypothesis verdicts | 25–60m | ownerdiag, corruption diag, GC round-2 cycles |
| Spike with design output (code + design docs/certs) | 25–35m | split-view S0 spike |
| Single-defect fix lane — RED-proof → green → gates → PR | 35–50m | hint sidetask, errline fix, nav feature, loadbuf stack |
| Stacked multi-commit feature | 50–90m, +~15m per additional clean commit | loadbuf 4-commit stack; engine-stage chain outlier |
| New-subsystem stage package — design + impl + batteries + certs | 60–105m | split-view S1 stage packages |
| Resume / correction cycle under a new ruling or sync | 10–15m | indicator sync→PR cycle |

Three additive laws:

1. **Orchestrator overhead is separate and real.** End-to-end lane latency =
   worker clock + review/adjudicate/push overhead; budget +15–30m per lane.
   Never quote worker clock as end-to-end latency.
2. **Escalators are never absorbed into base rates.** When any of these is
   present, price it separately and disclose it: bank-space pressure
   (relocation sub-lane tax); timing-red discrimination runs (emulator-flake
   retry tail); hardware-dependency discovery (unbounded until owner
   knowledge applies); first-run provisioning of a fresh worktree/spectra2
   copy (+5–10m, amortized once).
3. **Calibration lives in the digest, not here.** Nightly bookkeeping records
   predicted vs actual per lane; a band is restated only from repeated
   observation of its class, and any citation of a band quotes its sample
   size. Running anchors and n-counts are state — they belong in the digest
   ledger; the bands themselves are the durable law.

Measurement method (law for the bookkeeping): duration = run-input creation →
report-write, cross-checked against commit/PR timestamps. Where the birth
stamp is unreliable (resumed, pre-compaction, or long-runner lanes), anchor
downstream on PR-open/merge or commit time and mark the row accordingly.
Report times, not vibes.

## Provenance

This workflow was distilled from lived practice across the Dec-2025/2026
batch — the SAMS GC arc, the dialog-geometry fix rounds, and the
doc-regeneration passes — not from aspiration. Every gate, prohibition and
incident reference above was observed on real branches; where a number
illustrates a rule it is marked "(example)" and must be re-read live.
Sibling skills: bank-refactor (cross-bank mechanics), code-refactor
(within-bank restructuring, xas99 traps, overnight incident collection),
user-manual (manual content law).