## ADDED Requirements

### Requirement: One Undo for a batch
After a batch the header SHALL show one notice with the action, affected count and one Undo, even if only one selected objective qualified. The notice SHALL expire and dismiss like a single-objective notice. Undo SHALL restore all affected records in one action, including their prior completion and review state, links, order and any lost snapshots and saved chat references, without reverting unrelated changes.

#### Scenario: Undo completion with mixed history
- **WHEN** the user completes two open objectives, one with no previous review and one with a kept review, then clicks Undo in “Completed 2 open objectives · Undo”
- **THEN** the kv dump shows both open, the first without a schedule and the second with its original schedule, neither with a done time, and both with their original links

#### Scenario: Undo nonadjacent deletions
- **WHEN** the stored order is A, B, C, D and the user deletes B and D together then clicks Undo in “Deleted 2 open objectives · Undo”
- **THEN** the order is A, B, C, D again with all fields and links restored, regardless of the order shown on screen

#### Scenario: Undo removal of shared history
- **WHEN** the user removes two done objectives that together held the last links to closed Archive with a saved chat and clicks Undo in “Removed 2 done objectives · Undo”
- **THEN** both have their previous done times, review schedules and links, Archive has one snapshot and its original chat can be resumed again

#### Scenario: One eligible selection
- **WHEN** one open and three done objectives are selected and the user confirms “Delete 1 open”
- **THEN** the notice reads “Deleted 1 open objective · Undo”, and clicking Undo brings back only that objective without disturbing the three selected done objectives

#### Scenario: Undo does not roll back another window
- **WHEN** the user deletes two objectives, another window edits the note on a remaining objective and adds a new objective, and the user clicks Undo
- **THEN** both deleted objectives return, the new note and new objective remain, and no link or snapshot is duplicated

#### Scenario: A later rating is not overwritten
- **WHEN** another window changes a completed record's review schedule before Undo of a batch completion
- **THEN** Undo reports the conflict and restores none of that batch, leaving the new schedule intact

#### Scenario: Notice lifetime
- **WHEN** the user completes a batch and waits ten seconds, or completes another batch and clicks elsewhere in the graph
- **THEN** the respective notice disappears without undoing any completion

## MODIFIED Requirements

### Requirement: Undo after done or remove
After a single-node action marks an objective done or removes it, the header SHALL show "Marked done “<title>” · Undo" or "Removed “<title>” · Undo". The notice SHALL stay until the next click elsewhere in the graph, the graph closing (unless one of its own pickers closed it and it is shown again), or 10 seconds. Clicking Undo SHALL restore the objective as it was before: its fields, links, place in the list, and the tab snapshots removed with it.

#### Scenario: Undo marking done
- **WHEN** the user marks a linked objective done and clicks Undo
- **THEN** the kv dump holds its record exactly as before the first click, with no done time and no schedule, and it is back in the open list with its lines

#### Scenario: Undo removing
- **WHEN** the user removes a done objective that was the only one linked to a closed tab, and clicks Undo
- **THEN** the kv dump holds the objective at its former place in the list, with its links, and the closed tab's snapshot is back

#### Scenario: Undo deleting an open objective
- **WHEN** the list reads "Fix login bug", "Review pull requests", "Write slides", and the user deletes "Review pull requests" from its action bar and clicks Undo
- **THEN** the list reads "Fix login bug", "Review pull requests", "Write slides" again, and the kv dump holds its record as before, with its links

#### Scenario: Notice expires
- **WHEN** the user marks an objective done and 10 seconds pass without a click
- **THEN** the header no longer shows the notice, and the objective stays done

#### Scenario: Notice dropped by another click
- **WHEN** the user marks an objective done and then clicks another objective's title
- **THEN** the header no longer shows the notice
