# Step 1, lane B: People (opinions built on memories)

Branch: lane B's worktree, from the skeleton (27fd18b).

## What was built

### The recorder (`Models/Opinion.swift`, `OpinionRecorder`)

It runs in the new loop only. In the classic loop every entry point returns at once.

- **`beginFrame`** snapshots each principal's feeling term onto `game.opinionFrameStack`.
  - The principals are `game.todayPrincipals()`, cached in a static keyed by the game (weak reference), its id, the turn and the size of the cast. So the night's frames cost about ten property reads each.
  - The first time it sees a principal, it records their feeling term in `variables["opinion_baseline"]` (`[templateId: Double]`, JSON, sorted keys). The breakdown shows this as "Where they started".
- **`endFrame`** pops the snapshot and diffs it against the feelings now.
  - A change of 0.25 stance points or more becomes an `OpinionMemory` in `game.opinionBuffer`, with id `templateId#turn#kind#causeId`, under the frame's cause. The turn is `cause.turn`.
  - The same change is then added to the parent frame's snapshot, so the parent never records it again. A change below 0.25 is not added, so the parent can still record it.
  - Night frames (`cause.kind == .night`) fold every change into one memory per character per turn, under `OpinionRecorder.nightCause(turn:)`: kind `.night`, id `"night"`, label "Time and the apparatus". A non-night frame nested inside a night step, such as a storyline beat, keeps its own cause.
- **`flush`** merges the buffer into `variables["opinion_memories"]` (`[templateId: [OpinionMemory]]`, oldest first, sorted keys).
  - Memories are merged by id.
  - Anything that nets out below 0.25 is dropped. This is where folded night memories meet the threshold.
  - It keeps the newest 40 per character and clears the buffer.
  - The decoded store is cached in a static. The cache is valid while the game and the raw JSON string are unchanged, so a reload or an undo can never be served stale data.
- **Reads:** `memories(of:game:)` and `allMemories(game:)` return stored and buffered memories merged by the same rule that `flush` uses. A read before a flush therefore equals a read after it. `baseline(of:game:)` reads the recorded baseline, and `invalidateCaches()` clears the caches for tests.
- No RNG is drawn, and no `CharacterMemory` is written.

### The service (`Services/OpinionService.swift`)

**`breakdown(of:game:)`**

The score is `stanceScore`. The lines appear in this order:

1. Baseline 54.
2. The structural terms:
   - "Your client +10", or "Patron <name>'s view ±n";
   - "Client of your rival −15", when the patron is the rival;
   - "Same faction +10", or "Different faction 0";
   - "Loyal by nature" or "Disloyal by nature ±n";
   - "Ambitious and senior −10";
   - "Your rival −25".
3. "Where they started". A character the recorder has never seen starts at their current feeling term.
4. The memories, newest first, each rounded. The night memories fold into one "Time and the apparatus" line across turns.
5. "Older history".

How rounding is handled:
- Lines that carry a fraction can absorb the rounding: "Where they started", the patron's view and loyalty. Each moves at most one point toward its exact value, widest gap first, so the lines sum to the score exactly.
- Memory lines are never adjusted, so they always equal `stanceChanges`.
- "Older history" shows only what no line explains: clamping, changes made with no frame open, and memories past the 40 kept. At game start it is absent; a test checks this.

**Other functions**
- `memories(of:game:)`: newest first.
- `stanceChanges(cause:game:)`: templateId → the rounded total under that cause (matched on kind, id and turn). Characters whose change rounds to 0 are left out. A night step's cause reads that turn's night fold.
- `want(of:game:) -> PersonWant`:
  - The rival's want is always shown: "Wants your chair."
  - Public office duties are shown, for example "Wants the plan met.".
  - Anything else needs `knowsIntentions(of:)`; until then it reads "Unknown — pull their file".
  - Espionage goals are never shown; the cover is shown instead.
  - With no goal on file, a pulled file shows the appetite: "Wants a higher post." or "Wants to keep the post.".
- `pendingMoves(by:game:)`: unresolved RivalMoves, soonest deadline first.
- `schemeLine(of:game:)`: the character's part in the active conspiracy. It is shown when the conspiracy is exposed or the player knows their intentions; "No plot on file." when known and not in one.
- `title(of:game:)`: the board post's title, else the character's own title.

### The UI (`Views/People/`)

- **PeopleView:** the ScreenHeader, then Board and The Removed buttons. Board opens `NomenklaturaBoardView` in a sheet with `sheetCloseBar`; The Removed calls `onFallenTap`.
  - Below them, a legend and the principals in cast order. Each row shows an initials badge, name, tags (RIVAL, PATRON, YOUR CLIENT, HEIR), title, want line, the current RivalMove headline if any, and the score with its band color and label.
  - 100 pt of bottom inset keeps rows clear of the tab bar.
- **PersonFileView:** in order: the header, the opinion number and band, `OpinionBreakdownView`, Memories (turn, label, ±value), Wants, Under way (pending moves with their due quarter, and the scheme line), then Your moves with the Hours left and `MoveListView(game:character:)`, which is not edited.
- **OpinionBreakdownView:** Standing, Remembered and Before the record sections, then a total line.
  - It also provides `OpinionBand.color(in:)` and `OpinionBreakdownView.signed(_:)`, which formats Int or Double with a true minus sign.
- **Reusable pieces in PeopleView.swift:** `PersonInitialsBadge`, `PersonTags.tags(for:game:)` and `PersonTagStamp`. Lane D may use them for stakeholder faces.

### Tests (`NomenklaturaTests/OpinionTests.swift`, 8 cases)

1. Breakdowns sum to stanceScore at the start, after a decision, and after a night with a nested beat and unrecorded drift. "Older history" holds only rounding when every change sits in a frame, and is absent at the start.
2. One `withCause` frame around disposition +6 records exactly one memory: +3.0, with the right id and turn. `stanceChanges` returns `[id: 3]`, and the vote moves 3. A change of 0.167 is not remembered, and RNG is untouched.
3. Nested frames record each change once. The outer and inner deltas are exact, and the memories sum to the actual change.
4. A night batch folds into one "Time and the apparatus" memory per character per turn, and the batch holds the write until its end. A storyline frame inside a night step keeps its cause. A second turn gets its own fold, and the breakdown folds the nights into one line.
5. Flush round trip: the stored JSON decodes, and after `invalidateCaches()` the memories and breakdowns are equal. Recording continues on top of them, and the store prunes to the newest 40.
6. Three real nights (`endTurnUpdatesWithContext`) on a new-loop game: frames close, the buffer flushes, breakdowns stay exact, there is one night memory per turn, and the same seed writes the same records. Left alone, the cast's feelings did not move in three nights on seed 11.
7. A classic game records nothing: no frames, no buffer, no `variables` keys.
8. Wants stay hidden until the file is pulled; the rival's want is always visible.

## Requests

- **Lane D (Today and stakeholders):**
  - Predict with `OpinionRecorder.stanceDelta(...)` on the change *after* the writer's clamp. Disposition at 100, or gratitude at 0, records less than the unclamped prediction.
  - The answered card should read `OpinionService.shared.stanceChanges(cause:game:)`, which leaves out zeros, so read missing keys as 0.
  - Every cause needs a player-readable `label` naming people by name, such as "You defended Stennar", because People shows `cause.label` verbatim as the memory line.
- **Lane A (Causes):**
  - Frames must stay balanced. `runStepAsync` pushes and pops without `defer`; that is fine while the body cannot throw.
  - Night pipeline causes must keep `kind == .night`, or they will not fold.
  - Agenda, move, storyline and counter causes should use stable `id`s, because the memory id includes them and memories with the same id merge.
- **Lane C (Moves):** PersonFileView shows "HOURS LEFT: n" beside "YOUR MOVES" above `MoveListView`. If MoveListView shows Hours itself, the integrator can drop my label (PersonFileView `movesSection`).
- **Integrator:**
  - PeopleView takes only `onFallenTap` (ContentView passes it), so the People header has no Congress or World buttons. Pass them if wanted; ScreenHeader supports both.
  - Storage is bounded at 40 memories per character who was ever a principal. Long reigns with a changing cast grow `opinion_memories` slowly. Memory fading, cut from the slice, is the place to prune harder.
  - Cast members with random templateIds (`contact_…`) would make records keyed by templateId differ between runs. They rank last among principals, so in practice they never enter the list.

## Not done or stubbed

- Memory fading (cut from the slice).
- Tapping a memory to open the Record (cut).
- Rumored moves: People shows pending RivalMoves always, since the Desk telegraphs them. The courting of the storyline (lane E) is not shown on People.
- Spec text that keeps "they" or "their" ("Where they started", "Unknown — pull their file") is as the plan wrote it. Other copy avoids pronouns.
