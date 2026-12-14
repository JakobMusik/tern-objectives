# Tasks

Use the isolated Tern environment in `openspec/config.yaml` only. Keep test data, helpers, logs and shots under `/tmp`. Load the fixture with `ctl plugins fixtures`; select nodes with real `ctl click` calls using `shift` and `meta`. Compare the relevant records, links, snapshots and agent references in kv dumps, not just the text of a notice. Commit each group with its completed checkboxes.

## 1. Store and Undo

- [x] 1.1 Share the existing completion and erasure transitions with a validated batch mutation in `lib/store.luau` (D3). In the isolated fixture use a temporary store driver and before/after kv dumps to cover the three `objective-store` batch operations: nonadjacent IDs, identical titles, mixed status, fresh and kept reviews, shared links and last-reference snapshot cleanup. Verify a missing or wrong-status ID changes none of the batch.
- [x] 1.2 Extend the saved change and restoration logic for one whole-batch Undo (D4). Compare fixture kv dumps after restoring nonadjacent removals, schedules, snapshots and saved chats. Include an unrelated edit between action and Undo, a conflicting later rating and an already-restored ID. Verify one objective mutation per batch and Undo in the fixture, then remove the driver.
- [x] 1.3 Adapt the existing single-node callers to the saved change representation. Use `ctl click`, `ctl shot single_undo` and kv dumps to verify the original title notices, Undo, one-click trash, primary Delete, and the single completion notice's close offer and Cancel still work.

  Result (isolated Tern 0.9.54): the temporary store driver counted one objective write per success and none for six rejected actions and five conflicting undos. Kv comparisons covered nonadjacent and duplicate-title records, all review paths, restored chat references, concurrent edits and conflicting IDs. Removed the driver. `single_undo` and live fixture clicks confirmed the title notices, single-target Delete, trash, completion, close offer, Cancel and Undo.

## 2. Batch controls in the graph

- [x] 2.1 Build the counted bar from reconciled objective selections, with its own click verbs, wrapping styles and inline questions (D1–D2). Use `ctl click` and `ctl shot batches` to cover open, done, review and mixed selections, a single eligible member, two selected tabs alone, tinted neighbours, folds and filters. Verify the primary controls remain single-target.
- [x] 2.2 Connect Complete and grouped Undo to the displayed open set, including selection cleanup and promotion (D3–D5). Use `ctl click`, `ctl shot completed` and kv dumps for “Complete only the open part”, all three schedule/link scenarios, “Undo completion with mixed history” and “A batch is not a single objective”. Confirm no tab closes and the Done fold stays as it was.
- [x] 2.3 Connect Delete and Remove to their confirmed status-specific sets (D2–D5). Use `ctl click`, `ctl shot delete_open`, `ctl shot remove_done` and kv dumps before confirmation, after cancellation, after execution and after Undo. Cover both mixed-status directions, one eligible target, shared closed tabs, the last review items, Cancel, another click and a fresh open. Check tab focus and live tab counts in `ctl state`.
- [x] 2.4 Reject stale actions and conflicting Undo. Change the isolated kv between clicks, both with and without a redraw. Use `ctl click`, `ctl shot stale` and kv dumps for every “Apply the displayed batch or none of it” scenario and “A later rating is not overwritten”. Check the notice expires after ten seconds or another click, and no partial change or stale confirmation survives.
- [x] 2.5 Document counts, confirmation, Undo and single-node controls in `README.md`. Replay the instructions using `ctl click`; take `ctl shot` captures of the bar, confirmation and notice at 460 and 1400 px in both themes. Check usable buttons, line centres within 2 px and no budget warnings on a representative multi-record selection.

  Result (isolated Tern 0.9.54): real Shift- and ⌘-clicks exercised all three actions, mixed and review selections, Cancel, fresh opens, retained tab focus, shared snapshots, stale target sets and conflicting Undo. With background tab activity, the notice was visible at 9.03 s and gone at 10.35 s. Across twelve captures (bar, question and notice at both widths in both themes), buttons stayed in bounds and maximum measured line-centre error was 0 px. Completing and undoing 24 objectives restored the original records and order with no budget warning.

## 3. Package integration

- [x] 3.1 Set `plugin.toml` to 0.35.0 and verify an isolated local install and `tern plugin list` report a ready window plugin with zero blocks. Using the installed package in a clean fixture, capture `ctl shot batch_actions`, run each action and Undo via `ctl click`, and compare kv dumps. Stop the harness and run `openspec validate batch-objective-actions --strict`.

  Result: a clean isolated installation reported `objectives 0.35.0`, zero blocks and `window ready`. `batch_actions` captured two open and two done selections. Each action on the installed package changed its two targets only, and each Undo restored the original ordered records and snapshots with the same focused pane and open tabs. Both headless harnesses stopped. Strict change validation passed.

## Workflow follow-up

- Archive `multi-select-graph-nodes` before `batch-objective-actions` when requested. Keep publishing and live installation separate from the isolated checks; only after approval, follow the existing signed-tag and GitHub install procedure.
