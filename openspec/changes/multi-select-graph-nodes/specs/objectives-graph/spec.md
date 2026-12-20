## ADDED Requirements

### Requirement: Multiple selections in either column
Each column SHALL keep its own selection. A plain selection click SHALL select just that node, or clear it if it was the only selection in its column. ⌘-click SHALL toggle just the clicked node. Neither gesture SHALL change the other column's selection. Clicking empty graph space SHALL clear both. Selection alone SHALL NOT change stored objectives, their order or their links.

#### Scenario: Pick two separate objectives
- **WHEN** the column lists A, B and C, and the user clicks beside A's title, ⌘-clicks C and then ⌘-clicks A
- **THEN** the first two clicks leave A and C ringed but not B, the third leaves only C ringed with its action bar, and the kv dump shows the same objectives in the same order with the same links

#### Scenario: Two columns at once
- **WHEN** the user clicks the header of Server, ⌘-clicks the header of Docs, then selects objective A and ⌘-clicks objective B
- **THEN** Server, Docs, A and B are all ringed, and a click on empty graph space clears all four selections and the action and link bars

#### Scenario: Plain click after extending
- **WHEN** A and B are selected with A primary and Server and Docs are selected, and the user plain-clicks beside A's title twice
- **THEN** the first click leaves only A selected on the left and the second clears the left column; both tabs stay selected throughout

### Requirement: Primary node in each selection
The first node selected in a column SHALL be its primary. Adding nodes SHALL keep it primary. Every selected node SHALL have an accent ring, stronger on the primary when there are several. Removing the primary SHALL promote the first remaining selection in the order shown, or leave no primary if none remain. Controls that act on the selected objective or tab SHALL use only the corresponding primary. A control on a specific node SHALL still act on that node alone.

#### Scenario: Removing the primary tab
- **WHEN** the listed tabs are A, B and C, and the user clicks B's header, ⌘-clicks C's and then A's, then ⌘-clicks B's again
- **THEN** B has the stronger selection ring until the last click; afterwards A has it, C is still selected, B is not and an objective's link tooltip names A

#### Scenario: Direct controls are not selection targets
- **WHEN** two objectives and two live tabs are selected and the user ⌘-clicks a priority badge, then Shift-clicks a live pane's name
- **THEN** only that badge advances, only that pane's details toggle, and the same four nodes remain selected with the same primaries

### Requirement: Shift-click range
Shift-click SHALL replace the selection in just that column with the inclusive range from its primary to the clicked node, in either direction. The primary SHALL stay fixed. With no primary it SHALL select just the clicked node. A range SHALL follow the order shown immediately before the click, skipping headings, dividers, pane rows and nodes omitted by filters or folds. Shift SHALL take precedence if ⌘ is also held.

#### Scenario: Select upwards and shorten
- **WHEN** the objectives read A, B, C, D and the user selects D, Shift-clicks A and then Shift-clicks C
- **THEN** first all four are selected and then only C and D, with just D's action bar throughout

#### Scenario: First range click
- **WHEN** A is selected, no tab is selected and the user Shift-clicks the Server header
- **THEN** Server is the only selected tab and A stays selected

#### Scenario: Across a fold and a filter
- **WHEN** a tag filter shows open objectives A and C but not B, the open Done group shows D and E, and the user selects A and Shift-clicks D, then clears the filter
- **THEN** A, C and D are selected, B and E are not, and folding and unfolding Done leaves only A and C selected

#### Scenario: Linked section before session order
- **WHEN** the session's tabs are A, B and C, the graph was opened from A, selected objective X links only C, and the user selects C's header then Shift-clicks A's
- **THEN** only C and A are selected on the right, one on each side of the Other tabs divider, and X remains selected

#### Scenario: A held priority order
- **WHEN** A (P0), B (P2), C (P3) are listed by priority, the user selects A, clicks C's badge twice to raise it to P1, and Shift-clicks C
- **THEN** the list now reads A, C, B and all three are selected

#### Scenario: A closed tab's row
- **WHEN** the right column shows Server followed by Docs and then closed Archive, and the user clicks Server's header and Shift-clicks a pane row of Archive
- **THEN** all three tabs are selected without a jump, a toast or a new tab

### Requirement: Keeping multiple selections current
Selections SHALL follow nodes across sorting, live refreshes and returns from fields and pickers. A node no longer listed SHALL lose its selection and SHALL NOT regain it by reappearing. A fresh open SHALL forget both selections and their range starts. Creating an objective in the graph or choosing one to ask about reopening SHALL replace only the objective selection with that node.

#### Scenario: Sort and edit
- **WHEN** two objectives of the same title but different creation times are selected and the user changes the sort order, edits the primary's note and returns to the graph
- **THEN** the same two creation times are ringed, the same objective has the action bar and only its note changed in the kv dump

#### Scenario: Primary filtered out
- **WHEN** A is primary, B and C are also selected in that order, and the user clicks a tag that only B and C hold, then clears the filter
- **THEN** B has the action bar, C is also selected and A has no ring; Shift-clicking C selects just B through C

#### Scenario: Lost tab on refresh
- **WHEN** two unlinked live tabs are selected and the primary closes outside the graph
- **THEN** the remaining tab is the only one selected after refresh and its name appears in an objective's link tooltip

#### Scenario: No stale selections on reopen
- **WHEN** several nodes in both columns are selected, the user closes and opens the graph again, then Shift-clicks one objective
- **THEN** the reopened graph has no selection, and after the click only that one objective is selected

#### Scenario: Create and ask to reopen
- **WHEN** several nodes in both columns are selected and the user creates a new objective in the graph, then clicks a done objective's box
- **THEN** first only the new objective is selected on the left, then only the done objective with its reopen question, and the selected tabs stay selected

### Requirement: Dense graph updates
Opening or changing a selection SHALL keep the entire graph usable when the cards and their menus together exceed 256 KiB but fit in Tern's canvas. The graph SHALL keep its ordering, menu choices and click targets. When the whole graph exceeds Tern's 2,000-element limit it SHALL explain how to narrow the view instead of displaying a partial graph.

#### Scenario: Many linked tabs
- **WHEN** an objective links 50 tabs, each with a menu of 40 open objectives with long titles, and the user selects it, extends the selection, then clicks a tab header
- **THEN** all 50 linked tabs are present once, their link bars and right-click menu choices work, both columns retain the requested selections and no canvas error appears

#### Scenario: Beyond the element limit
- **WHEN** the graph would need more than 2,000 canvas elements
- **THEN** the graph explains the limit and the user can narrow the view without losing any stored objectives or links

## MODIFIED Requirements

### Requirement: Selection
A click on an objective outside its title, grip, done box, badge, trash icon, link button, rating buttons or action bar SHALL select as in “Multiple selections in either column” and “Shift-click range”. The primary objective, open or done, SHALL show its action bar and give every tab a link bar. All selected objectives' lines SHALL stand out as in “Link lines”.

#### Scenario: Select and clear
- **WHEN** the graph was opened from a tab no objective links, and the user clicks an objective node beside its title and then clicks empty graph space
- **THEN** the first screenshot shows its action bar, its lines emphasised and a link bar on every tab node, and the second shows none of them

#### Scenario: Selecting a done objective
- **WHEN** the user opens the Done group and clicks a done objective's node on its second line
- **THEN** it is drawn selected, its lines show, and every tab node has a link bar

#### Scenario: Link button doesn't select
- **WHEN** nothing is selected and the user clicks an objective node's link button
- **THEN** nothing is selected afterwards, and no action bar or link bar shows

### Requirement: Selecting a tab
Clicking a tab header outside its trash icon, close question and Resume button, or a closed or other-window tab's pane row, SHALL select as in “Multiple selections in either column” and “Shift-click range”. Each selected tab SHALL have an accent border and ring like a selected objective. Selecting a tab SHALL keep the objective selection and conversely. A tab the right column stops showing SHALL be deselected.

#### Scenario: Select and clear
- **WHEN** nothing is selected, and the user clicks the label of tab "Benchmarks" and then clicks empty graph space
- **THEN** after the first click the graph is still shown, focus is unchanged, a screenshot shows "Benchmarks" with the accent border and ring, and no tab node shows a link bar; after the second, "Benchmarks" is drawn as before

#### Scenario: Clicking it again
- **WHEN** "Benchmarks" is selected and the user clicks its header's dimmed second line
- **THEN** no tab node is drawn selected

#### Scenario: Kept with a selected objective
- **WHEN** "Fix login bug", which links "Server" and "Benchmarks", is selected, and the user clicks the label of "Server"
- **THEN** "Server" is drawn selected where it was, "Fix login bug" is still selected with its action bar, the right column still starts with `Linked to “Fix login bug”`, and every tab node still shows its link bar

#### Scenario: Clicking it again keeps the objective
- **WHEN** "Fix login bug" and "Server" are selected, and the user clicks the label of "Server" again
- **THEN** "Server" is not drawn selected, and "Fix login bug" is still selected with its action bar and the `Linked to` section

#### Scenario: Objective selected with a tab
- **WHEN** "Server" is selected and the user clicks "Write slides" beside its title
- **THEN** "Write slides" is selected with its action bar, and "Server" is still drawn selected

#### Scenario: Another tab
- **WHEN** "Server" is selected and the user clicks the label of "Benchmarks"
- **THEN** only "Benchmarks" is drawn selected

#### Scenario: Empty space clears both
- **WHEN** "Fix login bug" and "Server" are selected, and the user clicks empty graph space
- **THEN** neither is drawn selected, and no action bar or link bar shows

#### Scenario: Live pane row doesn't select
- **WHEN** nothing is selected and the user clicks the name of a pane row in "Server"
- **THEN** the row's details open, and no tab node is drawn selected

#### Scenario: Trash icon doesn't select
- **WHEN** nothing is selected and the user clicks the trash icon on "Server"
- **THEN** its header asks "Close tab?", and no tab node is drawn selected

#### Scenario: Hidden by the scope
- **WHEN** tab "App build" of session "web" is selected, the current session is "api", and the user clicks "This session" and then "All"
- **THEN** after the first click no node for "App build" shows; after the second, "App build" is listed and not drawn selected

### Requirement: Rename by clicking the title
A plain click on an objective's title SHALL open the one-line Rename field, filled with the title, as ⌥⇧R does, on open, done and review nodes. Only the title's own text SHALL take this click, which SHALL NOT change the selection. Shift-click and ⌘-click on any title line SHALL select as on the card instead of opening Rename.

#### Scenario: Rename by click
- **WHEN** the user clicks the title "Fix login bug" and enters "Fix login timeout"
- **THEN** the field opened holding "Fix login bug", and the node and the kv dump then hold "Fix login timeout"

#### Scenario: Selection unchanged
- **WHEN** "Write slides" is selected and the user clicks the title of "Fix login bug", then dismisses the field
- **THEN** "Write slides" is still selected and "Fix login bug" is not

#### Scenario: Beside a short title
- **WHEN** the user clicks an objective node to the right of its one-line title
- **THEN** the objective is selected and no field opens

#### Scenario: Second line of a title
- **WHEN** the user clicks the second line of a two-line title
- **THEN** the Rename field opens holding the whole title

#### Scenario: Extend on title text
- **WHEN** A, B and C are listed, the user selects A, Shift-clicks the second line of C's title, then ⌘-clicks B's title
- **THEN** first all three are selected, then only A and C, and neither click opens Rename

### Requirement: Rename key
"Objectives: Rename selected objective", default key ⌥⇧R, SHALL open the one-line Rename field for the primary selected objective, filled with its title, while the graph is shown over the current tab. The field SHALL behave as from a click on the title, and the selection SHALL stay. With no objective selected, or no graph shown over the tab, it SHALL show an info toast saying to select an objective in the graph, and change nothing.

#### Scenario: Rename by key
- **WHEN** the user selects "Fix login bug" in the graph, presses ⌥⇧R and enters "Fix login timeout"
- **THEN** the node shows "Fix login timeout", the kv dump holds that title, and the objective is still selected

#### Scenario: Nothing selected
- **WHEN** no objective is selected and the user presses ⌥⇧R in the graph
- **THEN** an info toast says to select an objective, and no field opens

#### Scenario: Option+R left to the pane
- **WHEN** no shortcut was changed, an objective is selected in the graph, and the user presses ⌥R
- **THEN** no Rename field opens and no toast appears, and Tern's keymap runs nothing of the plugin's on ⌥R

#### Scenario: Letters still reach the panes
- **WHEN** focus is in a shell prompt and the user types "r" and "R"
- **THEN** the prompt shows "rR", and no field or toast appears

#### Scenario: Rename only the primary
- **WHEN** A is selected, the user ⌘-clicks B, presses ⌥⇧R and enters “Updated”
- **THEN** the field initially held A, the kv dump shows Updated and B, and both nodes stay selected

### Requirement: Action bar
Only the primary objective SHALL show a row of buttons under its lines, below the rating buttons in review mode. An open objective's row SHALL hold Note, Due, Tags and Delete. A done objective's row SHALL hold Note and Tags, and "Close n tabs" while at least one of its linked tabs is open in this window and no open objective links it, n being the number of those tabs. Note, Due and Tags SHALL open the Side note field, Due date picker and Tags picker directly. No node SHALL have a ⋯ button.

#### Scenario: Open objective's bar
- **WHEN** the user selects open objective "Fix login bug"
- **THEN** a row with Note, Due, Tags and Delete shows under its lines, no other node shows one, and no node has a ⋯ button

#### Scenario: Note directly
- **WHEN** the user selects "Fix login bug", clicks Note and enters "check the session cookie"
- **THEN** no picker opened before the field, and the node's side note reads "check the session cookie"

#### Scenario: Dismissed field
- **WHEN** the user clicks Note in the bar and dismisses the field
- **THEN** the objective is unchanged

#### Scenario: Done objective with tabs to close
- **WHEN** done objective X links two open tabs that no open objective links, and the user selects X
- **THEN** X's row holds Note, Tags and "Close 2 tabs", and selecting an open objective shows no "Close" button

#### Scenario: Nothing to close
- **WHEN** done objective X's only open tab is also linked to an open objective, and the user selects X
- **THEN** X's row holds Note and Tags only

### Requirement: Linked tabs section
For the primary selected objective only, the right column SHALL start, after any "Closes" section, with a section headed `Linked to “<title>”`: the other shown tabs linked to it. When other tabs are shown, the "Other tabs" divider and those tabs SHALL follow, each part ordered as "Tab column" says. Linking or unlinking a tab SHALL move it across the divider at once. Deselecting SHALL restore the normal order. With no linked tab there, no heading SHALL show, nor a divider unless after "Closes".

#### Scenario: Linked tabs on top
- **WHEN** the window holds sessions "web" (tabs "App build" and "Components") and "api" (tabs "Server" and "Benchmarks"), objective X is linked to "Components" and "Benchmarks", the graph was opened from "Server", and the user selects X
- **THEN** the column reads: `Linked to “X”`, "api" with "Benchmarks", "web" with "Components", the "Other tabs" divider, "api" with "Server", then "web" with "App build"

#### Scenario: Linked closed tab
- **WHEN** X is also linked to a closed tab and the user selects X
- **THEN** that tab shows under a "Closed tabs" heading inside the top section, after the live tabs, and not again below the divider

#### Scenario: Linking moves a tab up
- **WHEN** X is selected and the user clicks "＋ Link" on "App build", below the divider
- **THEN** "App build" shows at once in the top section, under "web" before "Components", its bar reading "× Unlink", and the kv dump holds the link

#### Scenario: Unlinking moves a tab down
- **WHEN** the user then clicks "× Unlink" on "Benchmarks"
- **THEN** "Benchmarks" shows at once below the divider, under "api" with the "Server" tab, its bar reading "＋ Link", and the kv dump no longer holds that link

#### Scenario: Last link removed
- **WHEN** X is selected, linked to one shown tab, and the user clicks that tab's "× Unlink"
- **THEN** the heading and the divider are gone, the column is in its normal order, and every bar reads "＋ Link"

#### Scenario: Deselect and select again
- **WHEN** the user clicks X to deselect it, and clicks it again
- **THEN** after the first click there is no heading or divider and the column is in its normal order; after the second, the top section holds the same tabs as before

#### Scenario: Nothing linked
- **WHEN** the user creates "Write slides" with "＋ New objective", which selects it
- **THEN** the column shows no `Linked to` heading and no divider

#### Scenario: First link
- **WHEN** "Write slides" is selected with nothing linked and the user clicks "＋ Link" on a tab
- **THEN** the column starts with `Linked to “Write slides”` and that tab, followed by the divider and every other tab

#### Scenario: This session
- **WHEN** the scope is "This session", X is linked to tabs in the current session and in another, and the user selects X
- **THEN** the top section holds only the current session's linked tabs

#### Scenario: Every shown tab linked
- **WHEN** the scope is "This session", every tab of the current session is linked to X, and the user selects X
- **THEN** the column shows the `Linked to` heading and those tabs, and no divider

#### Scenario: Comparing objectives keeps the grouping
- **WHEN** A links only Server, B links only Docs, the user selects A and ⌘-clicks B
- **THEN** only Server is under `Linked to “A”`, Docs stays below Other tabs, and both lines are thick

### Requirement: Done objectives' closed tabs
A closed tab that only done objectives link SHALL NOT show in the right column, except while any of those objectives is selected (primary or not) or is listed in review mode, or while the tab itself is selected.

#### Scenario: Out of the way
- **WHEN** done objective X's tab A is closed, no other objective links A, and nothing is selected
- **THEN** the right column has no node for A

#### Scenario: Shown with its objective
- **WHEN** the user selects X
- **THEN** A shows under "Closed tabs" in the `Linked to “X”` section

#### Scenario: Also linked to an open objective
- **WHEN** a closed tab is linked to done objective X and to open objective Y, and nothing is selected
- **THEN** it shows under "Closed tabs"

#### Scenario: Kept while selected
- **WHEN** X is selected, and the user clicks A's label, then X beside its title, then empty graph space
- **THEN** after the first click X and A are both selected; after the second, X is not selected and A still shows under "Closed tabs", drawn selected; after the third, the right column has no node for A

#### Scenario: Another selected done objective
- **WHEN** open objective Y is primary, done X alone links closed Archive, and the user ⌘-clicks X in the open Done group
- **THEN** Archive appears once outside Y's linked section with a thick dashed green line from X; ⌘-clicking X again hides Archive

### Requirement: Link lines
For each link between a shown open objective and a tab shown in the right column, a line SHALL join the two nodes. A shown done objective SHALL have lines only for links touching a selected node, in review mode too. Each line SHALL be:
- coloured by the objective's priority, or green (`#30a46c`) for a done objective;
- drawn dashed when the tab is closed or elsewhere, or when a done objective links a selected tab;
- ending at the nodes' edges, at any graph width from 360 to 1600 pixels.

#### Scenario: Alignment at two widths
- **WHEN** the graph is captured at 1400 and 460 pixels wide
- **THEN** in both captures, each line's ends sit within 2 pixels of the vertical centres of its objective node and tab header

#### Scenario: Done objective selected
- **WHEN** the user opens the Done group and selects done objective X, linked to a live tab and a closed tab, while open objective Y links another tab
- **THEN** thick green lines join X to both tabs, the one to the closed tab dashed, and Y's line is faded

#### Scenario: Done objective not selected
- **WHEN** the user then clicks empty graph space
- **THEN** no green line shows, and Y's line is at full strength

#### Scenario: Lines in review mode
- **WHEN** review mode lists a done objective linked to a live tab
- **THEN** no line shows until the user selects that objective; then a green line joins its node to that tab's header, ending within 2 pixels of both vertical centres

#### Scenario: Filtered out
- **WHEN** open objective Y links a live tab and the tag filter hides Y
- **THEN** no line ends at that tab's header

#### Scenario: Several selections share a link
- **WHEN** A links Server and Docs, B links Docs, C links Guides, the user selects A and B and also selects Docs
- **THEN** the three links from A and B are thick, each drawn once, while the link from C is faded

### Requirement: Done objectives group
Clicking an open objective's box SHALL mark it done and move it into “Done (n)” below the open list, ordered as in “Done group sorting”. Done SHALL start folded and toggle on click, with the temporary expansion described in “Selected tab's links”. A done objective SHALL show links only to selected tabs unless selected itself. Its box SHALL ask whether to reopen it (“Reopening a done objective”).

#### Scenario: Marking done
- **WHEN** no tab is selected and the user clicks the done box of a linked open objective that is not selected
- **THEN** it moves into the Done group, the count goes up by one, and its lines are gone

#### Scenario: Box of a done objective
- **WHEN** the user opens the Done group and clicks a done objective's box
- **THEN** it stays in the Done group, the count is unchanged, the kv dump shows it still done, and its action bar asks whether to reopen it

### Requirement: Selected tab's links
Links touching selected nodes SHALL be thick and on top, fading other lines to a quarter strength only while any thick line shows. Selected tabs SHALL tint linked unselected objectives without reordering nodes. Completed links to those tabs SHALL be dashed green, even in review. Outside review, any such match SHALL temporarily open the full filtered Done group. A manual fold SHALL win until the next tab selection click.

#### Scenario: Open objectives
- **WHEN** open objectives "Fix login bug" and "Speed up search" link tab "Server", "Fix login bug" also links "Benchmarks", "Write slides" links only "Guides", the graph was opened from "Guides", and the user selects "Server"
- **THEN** a screenshot shows thick lines from "Fix login bug" and "Speed up search" to "Server", drawn over the faded lines they cross, every other line faded, those two nodes with an accent border on a tint and no action bar, "Write slides" not tinted, and every objective node where it was before the click

#### Scenario: With a selected objective
- **WHEN** open "Fix login bug" links "Server" and "Benchmarks", "Speed up search" links "Server", "Write slides" links only "Guides", "Fix login bug" is selected, and the user selects "Server"
- **THEN** thick lines join "Fix login bug" to "Server" and "Benchmarks", and "Speed up search" to "Server"; the line from "Write slides" is faded; "Speed up search" is tinted; and "Fix login bug" keeps its ring and action bar, with no tint

#### Scenario: Done objective in the open Done group
- **WHEN** done objective "Set up CI" links "Server" and "Benchmarks", the Done group is open, and the user selects "Server"
- **THEN** a thick dashed green line joins "Set up CI" to "Server", ending within 2 pixels of both vertical centres, "Set up CI" is tinted, and no line joins it to "Benchmarks"

#### Scenario: Done group folded
- **WHEN** Done is folded, "Set up CI" links "Server", "Write guide" does not, and the user selects "Server"
- **THEN** both completed objectives appear in Done order, only "Set up CI" is tinted with a dashed green line to "Server", and the saved fold stays closed

#### Scenario: Temporary expansion ends
- **WHEN** Done is folded, only "Server" has completed links, and the user selects "Docs", adds "Server" with ⌘-click and then removes "Server"
- **THEN** Done opens only while "Server" is selected, and "Docs" stays selected throughout

#### Scenario: Manual fold and reopen
- **WHEN** selecting "Server" opens Done, the user clicks Done to fold it, clicks Done again to open it and then clears the selection
- **THEN** the fold hides the completed links, reopening restores them, and the group remains open after clearing

#### Scenario: Filtered completed link
- **WHEN** a tag filter hides the only done objective linked to "Server", Done is folded, and the user selects "Server"
- **THEN** Done stays folded until the filter is cleared

#### Scenario: Both ends selected
- **WHEN** selected done objective X links live A and B, open Y links A, and the user selects A
- **THEN** X's line to A is dashed green and drawn once, X's line to B stays solid green and Y's line to A stays solid in its priority colour

#### Scenario: Review mode
- **WHEN** review mode lists done objectives "Set up CI" and "Restyle the docs site", only "Set up CI" links "Server", and the user selects "Server"
- **THEN** a thick dashed green line joins "Set up CI" to "Server", ending within 2 pixels of both vertical centres, "Set up CI" is tinted, and no line joins "Restyle the docs site"

#### Scenario: Tab no objective links
- **WHEN** the user selects a tab no listed objective links
- **THEN** every line is drawn at full strength and normal width, and no node is tinted

#### Scenario: Line ends at two widths
- **WHEN** "Server" is selected and the graph is captured at 1400 and 460 pixels wide
- **THEN** in both captures, each line's ends sit within 2 pixels of the vertical centres of its objective node and tab header

#### Scenario: Two tabs in review mode
- **WHEN** due objective X links A, B and C, due Y links C, review mode lists both, and the user selects A and ⌘-clicks B
- **THEN** X is tinted, Y is not, and only the two thick dashed green lines from X to A and B are shown

#### Scenario: Primary and other selections marked together
- **WHEN** the user selects two objectives and two tabs, including the origin tab and a tab marked “needs you”, in light and dark appearances
- **THEN** both captures distinguish each primary from its other selection, keep the origin and attention marks visible, and the lines meet their node and header centres within 2 pixels

### Requirement: Scope filter
The header SHALL offer [All | This session].
- **All:** every objective and every tab.
- **This session:** only objectives linked to at least one tab of the current session, plus the primary selected objective, and only the current session's tabs, including its closed linked tabs.

#### Scenario: This session
- **WHEN** objective X is linked only to a tab of session "web", objective Y is linked only to a tab of "misc", and the current session is "web" with scope "This session"
- **THEN** the graph shows X and not Y, and only the tabs of "web"

### Requirement: Search and other filters
The search SHALL apply together with the scope and tag filters, and in review mode. Entering a search SHALL clear the objective selection but keep the tab selection. While a search is on, the primary selected objective SHALL stay listed even when it doesn't match, so one created or renamed during the search stays in view until it is no longer selected. The search SHALL end on a fresh open of the graph; showing the graph again after one of its pickers or fields SHALL keep it.

#### Scenario: With the tag filter
- **WHEN** "Fix login bug" is tagged "api", "Login page copy" is tagged "web", the "#web" filter is on, and the user searches for "login"
- **THEN** the left column lists "Login page copy" only

#### Scenario: Selection cleared
- **WHEN** "Write slides" is selected, and the user searches for "login"
- **THEN** no objective is drawn selected, and no action bar shows

#### Scenario: Created during a search
- **WHEN** a search for "login" is on, and the user clicks "＋ New objective" and enters "Write notes"
- **THEN** "Write notes" is listed selected, with "Fix login bug" and "Login page copy", and after a click on empty graph space it is no longer listed

#### Scenario: In review mode
- **WHEN** review mode lists the due done objectives "Set up CI" and "Restyle the docs site", and the user searches for "docs"
- **THEN** review mode lists "Restyle the docs site" only, and the header shows "Review (1)"

#### Scenario: Ended by a fresh open
- **WHEN** a search for "login" is on, and the user presses ⌃⌘O twice
- **THEN** the graph lists every objective, and the header shows the Search button

#### Scenario: Kept after a field
- **WHEN** a search for "login" is on, and the user selects "Fix login bug", clicks Note in its action bar, clicks into the field, types "check the logs" and presses Enter
- **THEN** the graph is shown again with the chip reading "login", the same objectives listed, and "Fix login bug" selected

#### Scenario: Search with both columns selected
- **WHEN** two objectives and two tabs are selected and the user submits a search matching one of the objectives
- **THEN** the matching objective is listed without selection, no action bar shows, and both tabs remain selected

### Requirement: New objective listed first
An objective created with "＋ New objective" or ⌥N SHALL be listed first among the open objectives while it is primary, whatever the sort method and Configure's place, and a tag filter SHALL NOT hide it. The tab menu and the "Link this tab…" picker SHALL list it first too. Its title's last line SHALL end in a "New" chip. Changing the primary, clearing the selection, lifting a grip, marking it done, removing it and a fresh open SHALL end this; it then takes its sorted place.

#### Scenario: First when sorted by priority
- **WHEN** sorted by priority, with new objectives starting at P3 on top, the list reads "Release" (P1) and "Fix login bug" (P3), and the user clicks "＋ New objective" and enters "Write slides"
- **THEN** the list reads "Write slides", "Release", "Fix login bug", "Write slides" is selected with a "New" chip after its creation time, and the kv dump lists it first among the objectives

#### Scenario: Its own controls keep it first
- **WHEN** "Write slides" is listed first as above, and the user clicks its badge, then "＋ Link" on the Guides tab node, then the Guides tab's header
- **THEN** after each click "Write slides" is first, selected, with its "New" chip; its badge reads P2, and the kv dump links it to Guides

#### Scenario: Deselected, it takes its place
- **WHEN** "Write slides" is listed first as in "First when sorted by priority", and the user clicks empty graph space
- **THEN** the list reads "Release", "Write slides", "Fix login bug", and no node shows a "New" chip

#### Scenario: Another objective selected
- **WHEN** "Write slides" is listed first as in "First when sorted by priority", and the user clicks the node of "Fix login bug" beside its title
- **THEN** the list reads "Release", "Write slides", "Fix login bug", "Fix login bug" is selected, and no node shows a "New" chip

#### Scenario: A second new objective
- **WHEN** "Write slides" is listed first as in "First when sorted by priority", and the user presses ⌥N and enters "Write notes"
- **THEN** the list reads "Write notes", "Release", "Write slides", "Fix login bug", and only "Write notes" shows a "New" chip

#### Scenario: Bottom of Your order
- **WHEN** sorted in Your order, with new objectives placed at the bottom, the list reads "Release", "Fix login bug", and the user clicks "＋ New objective" and enters "Write slides"
- **THEN** the list reads "Write slides", "Release", "Fix login bug"; after a click on empty graph space, it reads "Release", "Fix login bug", "Write slides"

#### Scenario: Lifting a grip ends it
- **WHEN** "Write slides" is listed first as in "First when sorted by priority", and the user clicks its grip
- **THEN** "Write slides" is drawn lifted in second place, after "Release", with no "New" chip

#### Scenario: Marking it done ends it
- **WHEN** "Write slides" is listed first as in "First when sorted by priority", and the user clicks its done box and then Undo in the notice
- **THEN** the list reads "Release", "Write slides", "Fix login bug", and no node shows a "New" chip

#### Scenario: Under a tag filter
- **WHEN** "Fix login bug" holds the tag "api", the "#api" filter is on, and the user clicks "＋ New objective" and enters "Write slides"
- **THEN** the list reads "Write slides", "Fix login bug", with the "New" chip on "Write slides"; after a click on empty graph space, only "Fix login bug" is listed

#### Scenario: Link choices list it first
- **WHEN** "Write slides" is listed first as in "First when sorted by priority", and the user right-clicks the Guides tab node, then runs "Objectives: Link this tab…"
- **THEN** both the tab menu and the picker list "Write slides", "Release", "Fix login bug"

#### Scenario: Fresh open ends it
- **WHEN** "Write slides" is listed first as in "First when sorted by priority", and the user presses ⌃⌘O twice
- **THEN** the reopened graph lists "Release", "Write slides", "Fix login bug", with nothing selected and no "New" chip

#### Scenario: Not for a tab's new objective
- **WHEN** sorted by priority, the list reads "Release" (P1) and "Fix login bug" (P3), and the user runs "Objectives: New objective for this tab…", enters "Write slides" and opens the graph
- **THEN** the graph lists "Release", "Write slides", "Fix login bug", with nothing selected and no "New" chip

#### Scenario: Extending from a new objective
- **WHEN** the user creates “Write slides” in the graph and then ⌘-clicks “Release”
- **THEN** “Write slides” stays first with its New chip and action bar, and “Release” is selected too
