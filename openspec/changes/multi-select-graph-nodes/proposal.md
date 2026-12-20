# Proposal

## Why

The graph lets you select one objective and one tab together, but picking a second objective or tab replaces the first. To compare several nodes and their connections, the user chose Shift-click and ⌘-click instead of drag selection: Tern's canvas does not report which nodes a drag crosses.

## What Changes

- **Shift-click** to select everything from the first selected node through the clicked node in that column, in the order shown. Shift-click nearer the start to shorten the range. **⌘-click** to add or remove one node without disturbing the others.
- Select objectives and tabs independently. Use the objective card (including its title with a modifier), a tab header or a closed or other-window tab's pane row. A plain title click still renames. No new buttons or mode.
- Ring all selected nodes and emphasize every shown link touching one of them. Distinguish the **primary** in each column: the node that starts a range and supplies the target for existing single-node controls. Adding nodes keeps the primary in place.
- Keep one objective action bar, one `Linked to` section and one target for each link control. A plain selection click reduces that column to one node; clicking its only selection again clears it. Empty space or a fresh open clears both columns.
- Describe these gestures in the README. The first selection release was 0.34.0.
- In 0.36.0, selecting a tab with completed work temporarily opens the entire filtered Done group. Dashed green lines show its completed links. Clearing the selection restores the saved fold.
- Make dense graphs selectable even when their tab menus, cards and controls together exceed Tern's per-update limit. Keep all links and menu choices.

Out of scope: a drag rectangle or painting a selection by dragging, changes to the move grip, new shortcuts, bulk linking or closing, or persistent selection. Batch edits belong to `batch-objective-actions`. Publication and installation of 0.36.0 are separately approved.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `objectives-graph`: selection in both columns, title clicks, displayed ranges, primary nodes, selection lifetime and combined link highlighting.
- `tab-links`: which objective a link bar acts on and which tab an objective's link button acts on when several are selected.

## Impact

- `window.luau` and `lib/app.luau`: keep the click modifiers and manage selections in this window only.
- `lib/view.luau` and `styles.css`: use each column's actual order, distinguish the primary from the other selections and draw their links together.
- `lib/surface.luau`: deliver large graphs in bounded updates on open and redraw.
- `README.md` and `plugin.toml`: usage and version. No new dependencies, host plugin, settings or stored data.
