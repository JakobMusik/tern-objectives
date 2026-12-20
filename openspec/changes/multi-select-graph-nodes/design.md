# Design

## Context

See `proposal.md` for the choice of gesture. `lib/surface.luau` opens a window-owned canvas. `window.luau` passes only `act` and `value` to `App.action`. The two IDs in `lib/app.luau` currently serve three purposes: selection, highlighting and the target of an action. `View.build` also uses them to decide which nodes are listed and where. Replacing each ID with a list everywhere would make individual edits ambiguous.

| Question | Evidence |
| --- | --- |
| Can the window track a sweep over cards? | `tern.d.luau:1717–1750,2506–2512` and [Canvas events](https://docs.stencil.so/tern/reference/events.html#canvas_action) expose a named action, node and modifiers, not a pointer path. `canvas_resized` reports split sizes. Even the newer [drag and drop](https://docs.stencil.so/tern/protocol/input.html#drag-and-drop) lifts a child, opens a reorder slot and sends only a release action; its `item` is not in `CanvasAction`. |
| Could selected text identify nodes? | `tern.d.luau:695–706,1963–1965` describes text, not a range of node IDs. Titles can repeat, and the graph deliberately keeps titles and controls out of text selections. |
| How does a modified click arrive? | `tern.d.luau:1733–1734` declares `mods: { string }?`. [Pointer actions](https://docs.stencil.so/tern/protocol/input.html#pointer-actions) names `shift` and `meta` (⌘). [Harness commands](https://docs.stencil.so/tern/scripts/harness.html#pointer-and-scrolling) documents `click X Y shift` and `click X Y meta`. Verify actual delivery on the canvas before relying on it. |

## Goals / Non-Goals

**Goals:** Share gesture logic across columns without conflating string objective IDs with numeric tab IDs. Keep a single source for display order, selection membership and edit targets. Do no extra store writes or event polling.

**Non-Goals:** A different graph surface, a new keyboard binding, reproducing the sort and grouping rules in the click handler, or dispatching an action once per selection.

## Decisions

### D1. Route modifiers at the existing click targets

Forward `ev.mods` through `window.luau` and `App.Action`. Treat `sel` and `tsel` as selection clicks. Treat `ren` the same as `sel` only with Shift or ⌘, so a wrapped title is an easy target but a plain click still renames. The existing child actions for the grip, drop zones, badges, boxes, link controls, ratings, live pane rows, jump buttons and confirmations keep their own handlers. Do not put a transparent hit area over a card: that would intercept those controls. Keep the common click cleanup for the move, priority hold, Undo and confirmation.

A two-click range mode like the grip's lift/drop would avoid modifiers but make the next ordinary click modal. A Select mode with per-node toggles would suit scattered picks but add controls and contend with the done box. Neither needs to coexist with the chosen gestures.

### D2. One primary per column, additional IDs for comparison

Keep selections in the window VM. Each column has a primary ID (also the range start) and membership for the additional IDs. A node belongs to the selection if it is primary or in that set. Use a single typed selection operation for both ID types. Do not keep a separate last-click anchor, persisted flags or copies of objective records.

- Plain click replaces that column; clicking its sole member clears it. Shift replaces the additional IDs with the nodes between the primary and endpoint, including the endpoint, in either direction. Shift takes precedence over ⌘. A first modified click establishes the primary.
- ⌘ toggles one member. If the primary goes, promote the first remaining member in the last displayed order and remove it from the additional set. Never choose by dictionary iteration. Keeping the primary on additions avoids moving the action bar and regrouping tabs under the pointer after every click.
- Empty space and fresh `M.open` reset both columns. The picker return through `finish` preserves them. A submitted nonempty search clears only objectives. Creation in the graph and a reopen question replace only the objective selection. When an ID disappears, remove it rather than transferring selection to the row now occupying its position. Keep the new-objective pin tied to the primary.

### D3. Take the range from the graph the user clicked

Record IDs as `add_node` and `add_tab` emit cards in `lib/view.luau`. Return only the two ordered ID sequences with the graph, not the node trees. Use the last graph's sequences in `App.action` before rendering again. A settings page is not an empty graph. Do not reconstruct ranges from `state.objectives`, session order or coordinates: the click may itself release a priority hold or dismiss a `Closes` section. A sort changes the next range's order, never the identity of the current picks.

Resolve visibility during the existing column passes. First reconcile objectives against the open and unfolded Done lists, or the due list in review. Only the primary receives the existing search and scope exceptions. Retain closed tabs for all listed selected objectives and all selected tabs, subject to scope. Reconcile tabs against the resulting live, closed and other-window candidates before computing quick links. For either column, if the primary is no longer listed, promote the first previous selection still listed, or clear the column. Use the resolved selections for this same render and for the next action, not a second render. This extends the existing `Built.selected_tab` handoff without keeping an invisible edit target.

### D4. Separate comparison from actions

The primary objective alone owns `acts`, the action bar height, `Linked to`, tab foot link bars and the rename key. The primary tab alone supplies `quick_tab`; only an empty tab selection falls back to the origin. Keep the explicit objective/tab pair in `lnk` and the one target in `link`. No selection loop belongs in a store mutation. The node-local title, rating and close controls still name their own targets.

Use the existing `ob-sel` and `ob-tsel` rings for membership. When a column has several selections, strengthen the primary's outer ring without changing borders, heights or hit areas. Preserve the inner attention and origin marks and the closing outline. Do not use the linked-objective tint for selection: reserve it for unselected objectives connected to any selected tab.

### D5. Draw the union once

In the existing link traversal, a shown link is strong if either endpoint is selected. Emit links from a listed done or review objective only when strong. Test membership by ID; do not draw a second copy from the tab side or scan every link for every selected tab. Preserve origin highlighting for open objectives only when nothing is selected outside review. Reuse `Edges.build` for stacking, dashes and fading only when a strong line exists. `Layout` still counts one action bar, not one per selected objective.

### D6. Reveal completed connections without saving a fold change

A selected tab is itself sufficient to keep a linked closed tab listed in scope. Before reconciling objective selections, check the filtered Done list for a link to any in-scope selected tab. If one exists, show the **whole** group in its usual order, not just matches. Use the same effective fold for the caret, sort button, range order, batch eligibility and drawing. Review mode retains only its due list. A manual fold takes precedence until another tab selection click. A manual open persists as usual. Neither selecting nor clearing tabs writes the preference.

Reuse the closed-tab dash pattern for a green line ending at a selected tab, even when its objective is also selected. Other live links keep their existing style. The origin alone cannot open Done.

### D7. Deliver dense selections in order

Each tab carries a menu row for every open objective, and selecting an objective adds link bars and can bring back many closed tabs. The lines themselves are a separate CSS sheet. The [canvas API](https://docs.stencil.so/tern/reference/api-window.html#canvas-cx) limits each encoded change to 256 KiB and addresses `set` replacements by paths below the root (`tern.d.luau:1685–1699,1798–1808`). In isolated Tern 1.0.0 (02e75c1), `open` plus two keyed patches produced a 362,120-byte view in order, as did replacing the view and patching in reverse order. A third batch of 900 nodes crossing 2,000 total failed even though the batch was only 73,199 bytes.

Keep a single change for a small graph. For a large one, establish the order in the root view, then replace keyed rows in bounded batches in the same handler. Do not rely on map insertion order, truncate the context menus or omit off-screen connections. Check the assembled node limit before sending anything; when Tern cannot hold the tree, give the user a way to narrow it rather than displaying a partial graph. Look up canvases by metadata, not by copying their contents on every heartbeat.

## Risks / Trade-offs

- **Version and modifier handling.** The local CLI reports 0.9.54; the project's target is 0.9.11. Actual modified clicks on card text and headers are unverified. → Check both modifiers with real hit-testing in an isolated fixture; record the version. If either is consumed, stop and revisit the gesture before proceeding. A synthetic event would not prove delivery.
- **Primary visibility.** The canvas can clip outer marks near the column edge (see the existing closing outline in `styles.css`). → Compare both appearances at narrow and wide widths with origin, attention and closing marks. Distinguish the primary without adding a row.
- **Stale or expensive redraws.** `lib/refresh.luau` refreshes even without clicks, and window handlers have a 50 ms budget (`tern.d.luau:6–13`). → Keep only the last order, scan it on range selection or promotion, reuse the existing listing passes on refresh and inspect the fixture's render log.

## Migration Plan

No store or settings migration. Version 0.34.0 introduced the gestures. Version 0.36.0 builds on 0.35.0's batch controls; rolling back restores the previous display without converting user data.
