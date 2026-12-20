# Tasks

Use an isolated headless Tern only, with the environment and fixture layout in `openspec/config.yaml`. Keep the fixture, logs, shots and kv dumps under `/tmp`. Use `ctl plugins fixtures` to load the test copy, `ctl click X Y` with `shift` or `meta` for modified clicks and `ctl shot NAME` for the PNG and layout JSON. Take clicks from the current layout, not a previous card position. Only the approved publish group may push or install live.

## 1. Canvas input

- [x] 1.1 In a temporary fixture, record the Tern version and the actions delivered by plain, Shift and ⌘ clicks on an objective body, a wrapped title and a tab header (D1). Use `ctl click` and a fixture-only kv dump to confirm the correct node ID and `shift` or `meta` versus an unmodified click. Remove the probe. If a modifier is consumed, stop and revisit the change before implementing.

  Result (isolated Tern 0.9.54, 981a1e3): all nine clicks delivered `sel=o1` on the body, `ren=o1` on title line two or `tsel=3` on the header with no modifiers, `shift` or `meta` respectively. The fixture probe was removed. Tern 0.9.11 was not installed.

  Range check: unlike an isolated Shift-click, clicking Server then Shift-clicking Guides selected the intervening header text instead of extending the node selection. Use the controls' `user-select: none` on objective cards and tab headers too, then check both the resulting nodes and the absence of a text highlight.

## 2. Selecting nodes and acting on the primary

- [x] 2.1 Pass click modifiers through `window.luau`, handle plain and ⌘ clicks in `lib/app.luau`, and show selections and their primaries in `lib/view.luau` and `styles.css` (D1, D2, D4). Use `ctl click` and `ctl shot picks` for “Multiple selections in either column” and “Primary node in each selection”, including removing the primary and clearing both columns. Compare kv dumps before and after selection alone.
- [x] 2.2 Record the two displayed node orders and implement Shift-click against the last graph, including modified clicks on titles (D1–D3). Use `ctl click` and `ctl shot range` for every “Shift-click range” scenario, a combined `shift meta` click, and “Extend on title text”. Check plain title rename, a live pane row, a drop zone, a confirmation and the tab jump button still take their own clicks.
- [x] 2.3 Reconcile both selections on redraw and handle background clicks, fresh opens, picker returns, search, creation and reopening (D2, D3). Use `ctl click`, `ctl shot refresh` and kv dumps for “Keeping multiple selections current”, “Search with both columns selected”, “Extending from a new objective” and “Hidden by the scope”. Confirm no filtered, removed or folded node becomes a stale range start.
- [x] 2.4 Keep the rename key, action bar, linked section and both link controls on their single targets (D4). With two selections per column, use `ctl click`, `ctl shot controls` and before/after kv dumps for “Rename only the primary”, “Comparing objectives keeps the grouping” and the multi-selection scenarios in `tab-links`. Check the target changes on promotion, a link click changes exactly one pair, and no second bar appears.
- [x] 2.5 Update the README's selection and link instructions for both columns, including plain title clicks, range starts, toggling, clearing and primary targets. Follow the instructions with `ctl click` and confirm the resulting rings, one action bar and link tooltip in `ctl shot usage` and `ctl tree`.

  Result (isolated Tern 0.9.54): real clicks on bodies, titles and headers selected the expected IDs without a text highlight. `picks`, `range`, `range_tabs`, `refresh`, `controls` and `usage` covered independent selections, promotion, held order, filters, live closure and single targets. The usage shot showed three selected objectives, two tabs, a single action bar and “Link to Server”. The kv checks found no change from selection alone, and exactly one changed pair per link click.

## 3. Comparing connections

- [x] 3.1 Draw links for the union of selections, tint unselected neighbours of selected tabs, and retain closed tabs for all selected objectives and tabs (D3, D5). Use `ctl click` and `ctl shot links` for “Several selections share a link”, “Another selected done objective”, “Two tabs in review mode”, a tab with no links and clearing back to origin highlighting. Confirm green and dashed lines, no unrelated done lines, no duplicate paths and unchanged kv links.
- [x] 3.2 Check selection rings and edge alignment together, including marked, origin and closing nodes (D4, D5). Use `ctl shot` at 460 and 1400 px in light and dark; compare layout centres to line ends within 2 px, ensure both primaries remain distinct and inspect the headless render log for budget warnings. Document combined highlighting in the README and compare the description with the shots.
- [x] 3.3 Raise `plugin.toml` to 0.34.0. Verify an isolated local install reports that version, ready with zero blocks; open the fixture graph, replay one range and one toggle with `ctl click`, and capture `ctl shot multi_select` showing both columns selected. Run `openspec validate multi-select-graph-nodes --strict` and stop the isolated harness.

  Result (isolated Tern 0.9.54): `links`, `closed`, `unlinked`, `cleared`, `review_tabs` and `review_both` matched the expected link pairs, widths, dashes and colours without duplicates. At 460 and 1400 px in light and dark, every measured SVG endpoint aligned with its layout centre (maximum error 0 px). The stronger primary rings, origin, waiting-input and closing marks remained visible together. No budget warnings; the preset already binds the unrelated Search shortcut. A fresh isolated install reported 0.34.0, window ready, 0 blocks. `multi_select` showed two objectives and two tabs selected with one action bar after real Shift and ⌘ clicks. The harness was stopped.

## 4. Dense graphs and completed connections (0.36.0)

- [x] 4.1 Bound canvas changes on open and refresh (D7). Use real `ctl click`, `ctl shot dense` and kv comparisons to check “Dense graph updates”, opening a graph already over 256 KiB, switching columns, right-click linking, batch controls, clearing, and recovery from the separate element limit.
- [x] 4.2 Reveal Done temporarily and dash completed links to selected tabs (D6). Update the README. Use `ctl click`, `ctl shot completed_links` and kv dumps to check a folded and already-open group, manual folding, multi-selection, filtered links, review, both ends selected, alignment and clearing without changing the saved fold.
- [x] 4.3 Raise `plugin.toml` to 0.36.0. Verify an isolated install and plugin list, exercise the installed graph with `ctl click`, inspect the log for hook failures, stop the harness and run `openspec validate multi-select-graph-nodes --strict`.

  Result (isolated Tern 1.0.0, 02e75c1): the installed 0.36.0 package reported `window ready`, 0 blocks. `dense` kept all 52 tabs in order, including 50 linked tabs and 40 menu choices per tab. The final menu item toggled the correct pair, Complete and Undo restored all three objectives, and a live title change preserved both selections. In `large_reveal`, selecting one done objective brought back 75 closed tabs, then clearing returned to three live tabs. Search, Fold Done and Clear selection recovered graphs beyond 2,000 elements. `completed_links`, `both_ends` and `review_multi` showed dashed green links, manual and temporary folds and respect for filters. Green endpoints in light and dark at 460 and 1400 px were within 0.34 px of their centres. No hook failures or budget warnings. Stopped the harness; strict validation passed.

## 5. Publish

After the isolated checks pass, publish the approved signed v0.36.0 tag with main, install from GitHub as in 0.35.0 and compare the installed version, origin and stored objectives.
