## ADDED Requirements

### Requirement: Delete selected open objectives
Confirming batch Delete SHALL erase only the selected open objectives and their links. It SHALL preserve the order of the surviving records, every done objective and its review history, and all tabs and running panes.

#### Scenario: Nonadjacent open records
- **WHEN** the stored order is open A, done B, open C, open D and the user selects A, B and D and confirms “Delete 2 open”
- **THEN** the kv dump lists B then C with their original fields and links, A and D are absent and every live tab remains open

#### Scenario: Same title, different selection
- **WHEN** two open objectives have the same title but different creation times, only the newer one and an unrelated done objective are selected and the user confirms “Delete 1 open”
- **THEN** only the newer record is gone and the older one retains its links

### Requirement: Complete selected open objectives
Batch Complete SHALL mark only selected open objectives done at the same time, using the usual review rules for each. It SHALL preserve the stored order, links, open tabs, existing done times and schedules of already-done objectives. No unselected objective SHALL change.

#### Scenario: New and continued schedules together
- **WHEN** A has never been done, B was reopened keeping a future review and C is already done, and the user selects all three and clicks “Complete 2 open”
- **THEN** A and B have the same done time, A starts with one day, 250% ease and zero reviews, B retains its date, interval, ease and count, and C's record is unchanged

#### Scenario: Kept review overdue
- **WHEN** selected open A has a kept review due yesterday and selected open B was reopened with Reset review, and the user clicks “Complete 2 open”
- **THEN** both reviews are due tomorrow, A retains its previous interval, ease and review count, B starts a fresh schedule, and their tab links and stored positions are unchanged

#### Scenario: Shared tab does not complete neighbours
- **WHEN** A, B and C link Server, the user selects Server, selects A and B and clicks “Complete 2 open”
- **THEN** Server remains open, all three still link it, C stays open and its record is unchanged

### Requirement: Remove selected done objectives
Confirming batch Remove SHALL erase only selected done objectives, their review records and their links. This SHALL work in the expanded Done group and in review mode. It SHALL NOT rate or reopen an objective, remove any open record or close any tab.

#### Scenario: Mixed states
- **WHEN** A is open, B and C are done, the user selects A, B and C, and confirms “Remove 2 done”
- **THEN** the kv dump still holds A with its links and no changes, but no record for B or C, and the linked live tabs are still open

#### Scenario: Review filter
- **WHEN** three objectives are due but a search lists only two of them, and the user selects and removes both results in review mode
- **THEN** the hidden objective keeps its original schedule and links, and ending the search shows one review due

### Requirement: Shared links and snapshots after a batch
Batch Delete and Remove SHALL keep every tab snapshot still linked by a remaining objective. A snapshot losing its last link SHALL disappear, even if several erased records shared it. Removing an objective SHALL NOT remove another objective's links to that tab or delete chat files.

#### Scenario: Last and surviving references
- **WHEN** A and B each link closed Archive and closed Shared, C also links Shared, and the user deletes A and B together
- **THEN** the kv dump retains C's link and the Shared snapshot, drops the Archive snapshot, and the graph still lists Shared for C

### Requirement: Apply the displayed batch or none of it
The batch SHALL use the identities and open or done status behind the displayed action, not row positions or titles. If a target disappears or changes status before the operation is saved, the graph SHALL apply none of the batch, show that the selection changed and refresh the counts. Changes already saved to unrelated records SHALL survive.

#### Scenario: Removal goes stale
- **WHEN** Remove is asking about two done objectives and another window reopens one before the user confirms without an intervening redraw
- **THEN** the graph reports the change, both objectives remain, one is open and one is done, and no batch Undo is offered

#### Scenario: Completion goes stale
- **WHEN** another window removes one of the two selected open objectives just before “Complete 2 open” is clicked without a redraw
- **THEN** the other stays open, the removed record is not recreated, and the graph reports the change instead of offering Undo

#### Scenario: Same count but different identities
- **WHEN** a deletion question is open for A and B and another window marks B done and reopens selected C before confirmation
- **THEN** neither A nor C is deleted and the old question cannot authorize a deletion of A and C

#### Scenario: Unrelated update
- **WHEN** Delete asks about A and B, another window edits unselected C's note and adds D, and the user confirms
- **THEN** A and B are gone, C retains its new note and D remains in the kv dump
