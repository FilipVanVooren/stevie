# Known issues

Behaviour that is known to be wrong and is not fixed yet. Each entry has a
repro that runs on the current image, so it can be picked up cold. Tests that
would fail here are kept out of `tests/cases/` until the issue is fixed.

---

## Search with a one-line block never finishes

**Symptom.** A search started while M1 and M2 are on the same line never
reports completion. The bottom line stays on `Searching… <string>` and the top
line keeps its `Hits:` label instead of `Search completed` - in the repro below
it counts one match and then stops responding. Neither `F9` nor `^4` clears it,
and typing afterwards does not reach the buffer: the scan never returns, so the
editor loop never resumes.

**Repro** (30x80 image, fresh buffer):

1. Type two lines: `cat dog cat` ENTER `bird cat`.
2. `^V` to the top of the file, then press `^SPACE` once. One press sets both
   markers, so the block is the single line 1 (`M1=1 M2=1`).
3. `^F`, type `cat`, ENTER.

Expected: two matches, `Search completed 1/2`. Actual: `Searching… CAT` stays
on the bottom line and no match count appears.

**Scope.** Anything that runs the scan over a block range: Find (`^F`) and the
scan behind Replace (`^T`). A forward block with `M1 < M2` searches correctly,
and reversed markers are normalised before searching, so only `M1 = M2` is
affected - which is the state a single `^SPACE` leaves behind.

**Where to look.** `src/modules/edb.find.scan.asm`: the range setup copies the
markers into `@edb.srch.startln` / `@edb.srch.endln` and drives the line loop
with `@fh.records`, so check how the loop terminates when start equals end. The
stale bottom line follows from that: `pane.botline.busy.off` is only called at
`edb.find.scan.done`, which such a scan never reaches.

**Status.** Open, no test covers it. Found while moving the Replace prompt out
of the command buffer pane (November 2026).
