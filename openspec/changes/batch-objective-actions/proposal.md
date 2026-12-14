# Proposal

## Why

Objectives 0.34.0 lets users select several nodes, but acting on each objective still takes a separate click and each click replaces the last Undo. Users need to complete, delete or remove the right subset of a selection in one operation without touching their tabs.

## What Changes

- Show a separate bar above the graph when at least two objectives are selected. Count only selected objectives that are still listed. With two open and one done, show **3 selected · Complete 2 open · Delete 2 open · Remove 1 done**. Omit actions with no targets.
- **Complete** marks the selected open objectives done together, keeping links and starting or continuing each review schedule. Already-done objectives are untouched.
- **Delete** erases the selected open objectives and their links. **Remove** erases the selected done objectives and their links, including in review mode. Ask once in the bar before either destructive action; name the status and count. Never close tabs.
- Offer one **Undo** for the entire action. Deselect affected objectives, keep other selections that are still shown and never broaden an operation if another window changes the targets.
- Preserve the primary objective's action bar, individual checkboxes, trash icons, ratings and link controls as single-target actions. Document the difference in the README and bump the plugin to 0.35.0.

Out of scope: batch linking, unlinking, closing tabs, reopening, rating, editing metadata, new gestures, persistent undo history, publishing or changing the live installation without separate approval.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `objectives-graph`: counted controls, inline confirmation, selection after a batch and the difference between single and batch notices.
- `objective-store`: apply a status-specific set of objective changes together, preserving unrelated records and shared snapshots.
- `objective-review`: one reversible action across multiple records, including schedules, links and order.

## Impact

Builds on the released `multi-select-graph-nodes` change. Its still-unarchived deltas describe the primary and per-node controls; the new bar does not change their targets. `lib/view.luau` and `styles.css` present the bar, `lib/app.luau` and `lib/selection.luau` handle confirmation and selection, and `lib/store.luau` extends existing mutation and Undo logic. `README.md` and `plugin.toml` change. No storage migration, new dependencies or host component.
