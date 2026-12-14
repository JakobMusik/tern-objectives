# Design

## Context

See `proposal.md` for the chosen status split. `View.build` already collects listed, selected objectives in `picked` after filters and folds. `Selection.begin` discards invisible IDs and promotes the first survivor. `App.action` handles the individual `done`, `del` and `rm` verbs, one inline question and one timed Undo. `Store.remove` backs up orphaned snapshots, but `Store.Saved` holds just one record. Calling the existing actions in a loop would replace Undo and save the store once per objective.

| Constraint | Evidence |
| --- | --- |
| Canvas actions carry an action name and optional value, and the graph can be updated in place. | `tern.d.luau:1717–1736,1800–1805` |
| Windows share the JSON value; a read observes changes saved to disk. The API offers get and set, not a transaction across windows. | `tern.d.luau:2332–2340`; `lib/store.luau` `M.read` and `M.mutate` |
| Window handlers have a 50 ms execution budget. A timer callback receives a fresh window context. | `tern.d.luau:6–13,2325–2326` |

## Goals / Non-Goals

**Goals:** Keep counts, confirmation and writes tied to the same IDs. Apply and undo each batch with one read-modify-write of the objective list. Keep node-level actions independent and avoid changing card geometry.

**Non-Goals:** No per-node prompts, implicit action on linked tabs, new history stack, persistent selection, change to review arithmetic or locking protocol between windows.

## Decisions

### D1. Separate controls, derived from the displayed selection

When `objective_picks.extra` is nonempty after reconciliation, partition `picked` by `done`. Return the open and done ID sets and counts with the graph built for `lib/app.luau`. Keep no record copies in this window-local description. The tab selection and `ob-lit` are never inputs. Discard this description when there is no batch bar, on settings and on fresh open. Rebuilding from the primary alone would miss other selections; reading the whole store on click to discover targets could silently include a newly eligible record.

Add a wrapping sibling of the header, before `ob-graph`, with explicit counts, ordinary Complete styling and destructive Delete/Remove styling. Reuse the existing button sizes, nonselectable labels and theme colours. The header, columns and edge layers move together; nothing changes in `Layout` or in the primary action bar. Do not reinterpret the existing checkboxes or trash icons: muscle memory must not turn one deletion into many.

### D2. One question per destructive operation

Use distinct batch verbs. Complete acts on the displayed open set. Delete and Remove reuse the existing `confirm` lifetime with a batch kind, intended verb and frozen targets from D1. Show the question and answers in the batch bar, not the tab-close notice or the primary's bar. Use the actual verb on the affirmative button. Do not reuse a tab-close action for confirmation. As with other questions, a different click cancels the pending operation and retains its own meaning.

On redraw, a changed target set invalidates the question even if the count is unchanged. On execution, pass only the frozen IDs and required status into the store. Revalidate all targets against the fresh state **before** changing any record. If a target disappeared or changed status, return without writing, refresh and say “Selection changed. Check the selected objectives and try again.” Never replace a lost target or partially apply a stale batch. There is no picker or asynchronous wait between validation and writing.

### D3. One mutation, not a loop of single-node operations

Factor the record transitions out of the current `Store.mark_done` and `Store.remove` mutations so single and batch actions use the same rules. Walk the stored array once to locate the requested records and their original positions; use an ID set, not title equality or visual indexes. Commit the operation in the same `Store.mutate` callback after validation.

- **Complete:** use one timestamp and calendar day. Apply `Review.start` or `Review.resume` independently. Save the old review state and the resulting completion fields for Undo. Leave links and list order alone.
- **Delete / Remove:** both erase records; the only difference is the eligibility predicate. Retain the removed records with their ascending original indices. Compact the array in order, then compute orphaned snapshots against the final survivors once. Capture lost snapshots and their saved agent entries once per key before the existing render-time session cleanup. Avoid repeatedly copying all snapshots or shifting the tail for each match.

Ordinary snapshot refresh and orphan-session maintenance remain separate from the objective edit. No calls to `close_tabs`, `toggle_link` or tab navigation belong in these paths.

### D4. One notice and one reversible change

Extend the existing saved-change representation and `offer_undo`/`drop_undo`, rather than starting a timer for each record. A single-node action keeps its title-based notice and optional close offer. A batch always gets one count-based notice, including when only one member qualified. The existing ten-second lifetime applies. Keep the names consistent: Completed, Deleted, Removed.

Undo re-reads the current state and preflights the whole batch. For completion, require each target still to have the completion time and review schedule written by that operation; reverse only those fields so later edits to a note or link survive. For erasure, never overwrite an ID reintroduced elsewhere. Merge the saved records back by their stored positions, preserving the relative order of surviving records. Restore missing snapshots and agent references without overwriting newer entries. A conflict prevents the entire Undo and produces a visible explanation. Restoring an old copy of the entire store would lose other windows' changes.

### D5. Reconcile once after success

Subtract the changed IDs from the objective selection together, not by toggling each one. Keep a surviving primary; otherwise promote the first remaining selected objective in the previous display order using the existing selection logic. This also releases the pin on a newly completed primary. Leave `tab_picks` alone and let the normal redraw handle tabs that cease to be listed. Keep the Done fold and filters; use the existing empty-review exit. Undo restores records, not selections. Keep the common click cleanup for a lifted objective, held priority order and previous question.

## Risks / Trade-offs

- A live redraw can intervene between asking and confirming. → Exercise both a stale click without an intervening render and a changed selection with the same count after refresh. Re-reading protects against prior writes, not simultaneous writes after the read; do not claim cross-window transactions.
- A new row can wrap in a narrow glimpse or hide Undo. → Verify at 460 and 1400 px in both themes, including mixed status, confirmation, notice and review states. Check real hit targets and line centres in the shot layouts.
- A large selection can amplify copying and storage costs. → Check a representative multi-record fixture for one objective mutation per action and Undo, and inspect the isolated logs for budget warnings. These checks are pending implementation.

## Migration Plan

Use the existing record schema; no migration or service restart is required by this change. Raise the package version to 0.35.0. A rollback to 0.34.0 reads the same data; it does not reverse actions already taken. Archive the earlier selection change before this one so the base graph spec includes multi-selection. Publication and live installation remain separate approval steps.
