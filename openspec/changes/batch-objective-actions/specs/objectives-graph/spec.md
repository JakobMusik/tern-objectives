## ADDED Requirements

### Requirement: Batch objective bar
When at least two listed objectives are selected, a separate bar between the header and the columns SHALL show their total and the actions “Complete n open”, “Delete n open” and “Remove n done”, each counting only its eligible selections. Actions with no targets SHALL be absent. Neither selected tabs nor tinted neighbours SHALL count. The primary action bar and all node controls SHALL retain their individual targets.

#### Scenario: Mixed statuses and both columns
- **WHEN** the user selects two open objectives and one done objective, plus two tabs that highlight another open objective
- **THEN** the bar shows “3 selected”, “Complete 2 open”, “Delete 2 open” and “Remove 1 done”, even with the done objective primary

#### Scenario: Only open objectives
- **WHEN** the user selects three open objectives with Shift-click
- **THEN** the bar shows “3 selected”, “Complete 3 open” and “Delete 3 open” without Remove

#### Scenario: Only done objectives
- **WHEN** the user selects two done objectives in the expanded Done group or in review mode
- **THEN** the only batch action is “Remove 2 done”

#### Scenario: Fewer than two objectives
- **WHEN** the user selects two tabs and one objective, adds a second objective with ⌘-click and then deselects it
- **THEN** the bar appears only between the last two clicks, without changing the selected tabs

#### Scenario: A node control stays local
- **WHEN** two open objectives are selected and the user clicks the done box on the second, not the batch bar
- **THEN** only the second becomes done and the first retains its action bar

#### Scenario: Counts follow the displayed selection
- **WHEN** the user selects three open and one done objective, folds Done and filters out one selected open objective
- **THEN** the bar counts two open objectives and offers no Remove; unfolding Done and clearing the filter do not add back selections

#### Scenario: Narrow graph
- **WHEN** the graph shows a mixed selection at 460 px and 1400 px in light and dark appearances
- **THEN** the count and each action are legible and clickable without overlapping the graph or header; link ends stay within 2 px of their node and header centres

### Requirement: Confirming a batch deletion or removal
Delete and Remove in the batch bar SHALL ask once in place, showing the action, count, open or done status and that links will be removed. The user SHALL be able to confirm or cancel without a picker. Cancel or any other graph action SHALL dismiss the pending operation without applying it. The question SHALL NOT survive a fresh open or a change of eligible targets. Complete SHALL need just one click.

#### Scenario: Delete asks before changing anything
- **WHEN** two open objectives and one done objective are selected and the user clicks “Delete 2 open”
- **THEN** the question names two open objectives and their links, with Delete and Cancel, and the kv dump has not changed

#### Scenario: Cancel removal
- **WHEN** the user clicks “Remove 2 done” and then Cancel
- **THEN** the batch bar returns with the same selections, and both done objectives, their links and schedules remain unchanged

#### Scenario: Retargeting cannot confirm
- **WHEN** Delete is asking about two open objectives and the user ⌘-clicks a third open objective
- **THEN** the question is gone, all three remain in the kv dump and “Delete 3 open” requires a new confirmation

#### Scenario: Fresh open during confirmation
- **WHEN** Remove is asking about two done objectives and the user closes and reopens the graph
- **THEN** there is no question, selection or batch bar, and both records remain in the kv dump

### Requirement: Selection after a batch
After a successful batch the graph SHALL stay open. Only affected objectives SHALL leave the selection, even when newly completed nodes are visible. Still-listed objectives and tabs SHALL keep their selections, promoting the first remaining selected node if its primary went. Batch actions SHALL NOT close tabs, jump, change the Done fold or offer to close a particular objective's tabs. Undo SHALL restore data without selecting restored nodes.

#### Scenario: Complete only the open part
- **WHEN** open A is primary, open B and done C are also selected, Server is selected, Done is expanded and the user clicks “Complete 2 open”
- **THEN** A and B are listed in Done without selection, C has the only action bar, Server stays selected and no tab closes

#### Scenario: Delete only the open part
- **WHEN** two open and two done objectives are selected and the user confirms “Delete 2 open”
- **THEN** only the two done objectives remain selected and the bar offers just “Remove 2 done”

#### Scenario: Remove only the done part
- **WHEN** done A is primary, open B and done C are also selected and the user confirms “Remove 2 done”
- **THEN** B alone stays selected with its action bar, and the batch bar is gone

#### Scenario: Remove the last due objectives
- **WHEN** the user selects every objective in a review list of two, confirms Remove and clicks Undo
- **THEN** removal ends review mode, Undo restores both due objectives and the Review count, and neither objective is selected

## MODIFIED Requirements

### Requirement: Closing tabs from the done notice
When a single node’s done box is clicked and has tabs "Close n tabs" would close, its "Marked done" notice SHALL also offer "Close <n> tabs" after Undo. Clicking it SHALL turn the notice into the same question, with Close and Cancel. Close SHALL close the tabs and end the notice; Cancel SHALL bring back the notice and its Undo as they were. Marking done SHALL NOT close any tab by itself.

#### Scenario: Offered after marking done
- **WHEN** open objective X links two open tabs that no other open objective links, and the user clicks X's done box
- **THEN** the header reads "Marked done “X” · Undo · Close 2 tabs", and both tabs are still open

#### Scenario: Cancel keeps Undo
- **WHEN** the user clicks "Close 2 tabs" and then Cancel, then clicks Undo within 10 seconds of marking done
- **THEN** both tabs are still open, and X is open again

#### Scenario: Confirmed from the notice
- **WHEN** the user clicks "Close 2 tabs" and then Close
- **THEN** both tabs are closed, X stays done and still links them, and the header shows no notice

#### Scenario: Nothing to close
- **WHEN** an objective with no open linked tabs is marked done
- **THEN** the header reads "Marked done “<title>” · Undo", with no close button

#### Scenario: A batch is not a single objective
- **WHEN** A and B each have a live tab that only they link, and the user clicks “Complete 2 open”
- **THEN** both tabs stay open, the batch notice offers Undo without a close action, and the separate header action counts both done tabs

### Requirement: Inline confirmation
Confirmations SHALL replace the relevant control or bar in place, never in a picker: “Close n tabs” in the action bar or done notice, “Close n done tabs” in the header, Reopen in the objective's bar, Delete or Remove in the batch bar. Offer Cancel plus Close, Delete, Remove or both Keep review and Reset review. In an objective's bar the question SHALL sit above its answers. Cancel or another graph click SHALL dismiss the question without applying the pending action.

#### Scenario: Asked in the bar
- **WHEN** done objective X links two open tabs that no open objective links, and the user clicks "Close 2 tabs" in X's bar
- **THEN** no picker opens, and the bar reads "Close 2 tabs?" with Close and Cancel

#### Scenario: Another click cancels
- **WHEN** the bar asks "Close 2 tabs?" and the user clicks empty graph space
- **THEN** both tabs are still open, and selecting X again shows its row with "Close 2 tabs"

#### Scenario: Another click ends the reopen question
- **WHEN** a done objective's bar asks whether to reopen it, and the user clicks empty graph space
- **THEN** nothing is selected, the objective is still in the Done group, and the kv dump shows it still done

#### Scenario: Questions in a narrow graph
- **WHEN** the window is 460 px wide, and a done objective's bar asks to close its tabs or to reopen it
- **THEN** the question's row starts with "Close 2 tabs?" or "Reopen", and every answer, with its icon, sits inside the objective's node
