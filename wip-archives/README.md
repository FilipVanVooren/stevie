# Stash archive - December 2026

Snapshot of the four `git stash` entries that had piled up on
multi-file-buffer, exported as path-filtered patches (src/, tests/,
docs/, WIP-multi-file-buffer.md only; rebuilt build/ artifacts excluded
as regenerable). The stash refs were dropped after this branch captured
them.

| file | stash message | taken | contents |
|---|---|---|---|
| 1-ctrl-head.patch | On multi-file-buffer: ctrl-head | 2026-12-26 | buffer-number confirm attempts (WIP §28 lineage): resident hint helpers + dialog rewiring |
| 2-wip-night-bugs.patch | On multi-file-buffer: wip-night-bugs | 2026-12-25 | overnight bug-hunt WIP (bank 6 edit among others) |
| 3-attempt1-rebase-backup.patch | attempt1+rebase WIP - backup before reconciliation | 2026-12-23 | pre-reconciliation harness + case WIP |
| 4-pre-M2.5-wip.patch | WIP on multi-file-buffer @ 4d79fd7b | 2026-12-22 | oldest snapshot, around the M2.5 debug-log refile |

Restore individually with e.g.:

    git apply --3way wip-archives/1-ctrl-head.patch

(they were taken against older bases, so expect fuzz; --3way is the
safe mode). Untracked files were never part of the stashes themselves -
notably stevie/src/modules/edb.hint.asm from the §28 attempts exists
only as the design description in WIP-multi-file-buffer.md §28.2.
