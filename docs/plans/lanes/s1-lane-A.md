# Lane A: Causes (step 1, the playable slice)

Branch `worktree-agent-a8674f4807df57eaa`, cut from the skeleton 27fd18b.
Notes for the integrator and the other lanes; nothing here edits another
lane's file.

## What landed

- **Night step labels** (`Services/StepCauseLabels.swift`). The 47 night steps
  read under 14 labels: The economy, Society, The world, Rivals and plots,
  The board, The cadres, The Grid, The apparatus, Health and age, The
  regions, Your family, Earlier decisions, Chance, Time. Each cause keeps
  the step's name as its `id`. An unknown name reads as "The apparatus".
  `startDay` and `closeDay` are in the table too, for the Today lane.
- **Wrappers** in the engines. Each opens a cause around what it changes:

  | Where | Kind | Label |
  |---|---|---|
  | `ConsequenceEngine.processConsequences`, one per consequence | `.consequence` | "The change to <law>", "2 quarters after your decision on <document>", "An earlier decision" |
  | `RivalMoveGenerator.applyExpiredMove` (the night's expiry and the explicit ignore) | `.rivalMove` | "<rival>'s <kind>", e.g. "Kirane's whisper campaign" |
  | `RivalMoveGenerator.resolve` | `.rivalMove` | "You countered <rival>", "Your counter to <rival> failed" |
  | `NomenklaturaService.appoint / rotate / kickUpstairs / dismiss` | `.board` | "You appointed <name> to <post>", "You moved <name> to <post>", "You sidelined <name>", "You dismissed <name>" |
  | `DynamicEventResponseService.apply` | `.event` | "You answered: <the answer's first words>", only when no non-night cause is already open |
  | `DynamicEventResponseService.applyDefaultResponse` | `.event` | "Left unanswered: <event title>" |
  | `StandingCommitteeMeetingService.completeMeeting` | `.decision` | "The Standing Committee", and per item "The Standing Committee: <item title>" |
  | `CrisisResponseService.executeOption` | `.decision` | "You answered the crisis: <crisis>" |

- **Writes that bypass `applyStat`** (`DirectWriteRecorder` in Cause.swift).
  Each frame snapshots the 24 ledger stats when it opens. When it closes,
  whatever moved beyond what `applyStat` recorded inside the frame is
  recorded under that frame's cause. So `game.popularSupport = …` inside
  `processSociety` lands under "Society". A write outside every frame is not
  seen.
- **Readers** for the Morning and the fronts: `totals(turn:)`,
  `topCauses(turn:limit:)`, `changes(stat:turns:)` (all with `mergingNight:`),
  `totalMagnitude(turn:)`, `attributedShare(turn:)`, `Game.attributedShare(turn:)`,
  `Game.canonicalStatKey(_:)`, `Game.discardCausalLedger()`.
- **Refinements to the skeleton's recorder**, with every signature kept:
  - `flushCausalLedger()` never writes while a frame is open; the outermost
    close writes.
  - `CausalLedger.add(contentsOf:)` merges a whole buffer in one pass.
  - The ledger's value types are `nonisolated` and `Sendable`. This removed
    three Swift 6 isolation warnings.

**Measured.** A new-loop game run for 3 nights through
`endTurnUpdatesWithContext` + `advanceToNextTurn`, on seeds 42, 7 and 913:
100% of the nights' |Δ| is under a readable cause (76/76, 79/79, 78/78). The
ledger's net change equals the stats' actual net movement on every stat.
"The economy" is the biggest cause each night (17–25 |Δ|).

## Requests

1. **Integrator (GameBootstrapService): discard the opening's setup changes.**
   `createNewGame` sets `turn_loop` early, so its own `applyStat` calls (the
   faction's bonuses and penalties among them) are recorded as Other on
   turn 1: 4 entries, |Δ| 37 for `old_guard`. The first Morning would read "Other 37". Please
   call `newGame.discardCausalLedger()` just before `return newGame`, after
   `setTurnLoop(.today)`. `CausalLedgerTests` sets these entries aside when it
   measures the nights.
2. **Integrator (TurnCoordinator.applyDynamicEventResponse): name the event.**
   `DynamicEventResponseService.apply` gets no event, so on its own it labels
   the answer by its text. Two things sit outside it: the board's
   `NomenklaturaService.handleEventResponse` in +Gambit (plenum lobbying
   spends AP; any stat it moves is Other), and the Desk and the harness.
   Wrap the answer in `game.withCause(.eventAnswer(event, response: response,
   game: game)) { … }`, either in an overload
   `applyDynamicEventResponse(_:event:game:)` or at each caller. The label
   then reads "You answered: <event title>", and `apply` sees the open cause
   and does not open its own.
3. **Lane C (Moves).** Today the classic `RivalMoveCounterSheet` pays a
   counter's network and treasury price before `RivalMoveGenerator.resolve`.
   Pay it under `Cause.rivalCounter(move, game: game)`, which reads "You
   countered <rival>"; the roll's own deltas are already wrapped. Every
   move's own frame is a `.move` cause. Inside it, direct writes are caught
   too.
4. **Lane D (Today).**
   - Run `TodayService.startDay`'s upkeep (`TurnCoordinator.startTurn`:
     project completions, document expiry and generation) under
     `StepCauseLabels.cause(forStep: "startDay", game: game)`, or under finer
     causes. Run `closeDay` under `"closeDay"`. Otherwise their changes are
     Other.
   - The night is recorded at the turn number before `advanceToNextTurn`
     increments it. So the Morning of turn N reads ledger turn N − 1: that
     day's answers and moves, then its night.
   - Use `topCauses(turn:limit:mergingNight: true)` for the Morning and
     `changes(stat:turns:mergingNight: true)` for a front's "why it moved".
     Merged night causes have id `night:<label>`.
   - Agenda answers that end in `DynamicEventResponseService.apply` keep your
     `.decision` label, because `apply` defers to any open non-night cause.
5. **Lane E (Storyline).**
   - `advanceStorylines` reads as "Rivals and plots"; your beats' own
     `.storyline` causes win inside it.
   - Never put a UUID in a `Cause.id`. UUIDs are fresh every run, so two runs
     of one seed would record different ledgers. Use templateIds, or
     `Cause.stableKey(_:game:)` to swap UUIDs in an engine id for templateIds.
     `CausalLedgerTests.testSameSeedRecordsTheSameLedger` guards the night.
6. **Integrator (tidy, optional).** `DirectWriteRecorder` keeps its per-frame
   snapshots in a static table keyed by `ObjectIdentifier(game)`, because
   Game's transient fields belong to Game.swift. A
   `@Transient var statFrameStack` on Game would hold them more cleanly.
   Each stack resets when its first frame opens, so nothing stale survives a
   game.
7. **Not wrapped here: outside lane A's files, or not a consequence.**
   - `ConsequenceEngine.modifyLaw`'s cost for forcing a law change
     (resistance +15, elite loyalty −10) belongs to the caller's decision.
   - The plenum paths in `NomenklaturaService+Plenum` and `+Gambit` (lobby,
     preempt, concede, postpone, sweep, `applyItemEffects` when a plenum
     carries an item) need a cause from the storyline lane or the integrator,
     e.g. `Cause(kind: .board, id: "plenum:lobby", label: "You lobbied the
     plenum", …)`.
