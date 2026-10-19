# Step 1, lane D: Today

The day on one screen: the Morning, the Agenda, the five fronts, the Moves, End Turn.
Built against the other lanes' stubs (Moves, Opinion, Storyline return empty values).

## What the lane built

| File | What it does |
|---|---|
| `Services/TodayService.swift` | The one entry point for each day action: `startDay`, `agenda`, `answer`, `closeDay`, the scenario loaders, the day's event, ignoring a rival move. The day's state lives in `game.variables` as JSON. |
| `Services/AgendaBuilder.swift` | Builds 2–4 issues from the storyline, the turn's scenario (adapted) and one document (adapted), plus a filler document on a short day. |
| `Services/StakeholderTable.swift` | The archetype→faction table, with a loser for every archetype. It names who gains and who loses, predicts each person's change in feeling, and applies its own part. |
| `Services/MorningService.swift` | "Since last quarter": the ledger's biggest night causes, consequence events, the night's rival moves, the storyline's cards. On turn 1, Sasha's welcome. |
| `Services/FrontsService.swift` | The five fronts. Each has a status, a clock, a danger, where it stands, and why it moved (the ledger, last two turns). |
| `Views/Today/*` | `TodayView`, `FrontsStrip`, `FrontBreakdownSheet`, `MorningSection`, `AgendaSection`, `AgendaIssueSheet`. |
| `Services/TurnCoordinator.swift` | Only change: `calculateDispositionChange` is now internal, so predictions include the AI scenario's character interactions. |

## Decisions and deviations

### The table's added losers
Where the old table had no loser, one was added. Production, trade and allocate are now split three ways.

| Archetype | Gains | Loses |
|---|---|---|
| ideological, orthodox | the Old Guard | the Reform Circle (added) |
| loyalty | the Old Guard | the Reform Circle (added) |
| personnel | the League | the Red Families |
| production | the Old Guard | the Provincials |
| trade | the Reform Circle | the Old Guard |
| allocate | the Provincials | the Red Families |

- "Concerned" counts as a small loss (−2). Neutral factions are left out.
- **The patron.** An answer that moves patron favor moves the patron by favor/4 stance, as the engine's own interactions do. Otherwise "Reward your champion" made the patron object.
- **No pure upside.** If nobody loses and no stat falls, the rival takes −2 ("resents your gain"). If the rival is already a stakeholder, the next principal does instead.

### Magnitudes
| Who | Stance points |
|---|---|
| A faction that approves | +4 |
| A faction that is uneasy | −2 |
| A faction that objects | −4 |
| The presenter, matter taken up | +2 |
| The presenter, matter shelved (delay, deflect) | −2 |

The table applies these as disposition ×2.

### The prediction
The prediction is the change in the feeling term F when the engine's part lands and then the table's, each clamped to −100…100 as the writers clamp. It is rounded with `.rounded()`, half away from zero.

The engine's part is:
- an AI scenario's `processCharacterInteractions`, read from `ScenarioManager.shared.lastNarrativeMetadata` exactly as `applyScenarioDecision` reads it;
- a document option's `characterReaction`.

### The Agenda
- The storyline comes first, then the scenario, then the document. At most 4 issues show.
- **The filler document** shows only when the day was planned short. "Planned" counts open issues, today's answered issues, a scenario still loading, and the primary document. So answering an issue never conjures a new one.
- **Choosing the documents.** They are chosen once, at `startDay`, in tiers:
  1. needs a decision and drafts no Grid order;
  2. needs a decision;
  3. any document with options.

  Within a tier they keep the desk's order.
- **A document option's text** "APPROVE PARTIAL - Essential items only" becomes the label "Approve partial" with the detail "Essential items only".
- **The scenario has no title.** Turn 1's is "Your first morning briefing". Later ones take the briefing's first sentence.

### The day's event
- Exactly the Desk's `checkForDynamicEventsSync` logic, picked once in `startDay` and stored. No events before turn 4.
- `resolveEvent` answers it and does the Desk's bookkeeping: the callback flag, the log, `lastDynamicEventTurn` and cooldowns.
- `closeDay` dismisses one left open, applying its default response.
- Not ported: the Desk's journal save for "note" and "acknowledge" answers.

### Closing the day
- Unshown active documents are filed.
- **Shown but unanswered documents** take the Desk's own neglect penalty (`applyEndOfTurnNeglectPenalties`), one document at a time, each under `Cause(kind: .consequence, id: "neglect:document:<uuid>")`. The others wait filed during each call.
- **An unanswered decision scenario** takes the unsigned penalty under `neglect:scenario:<turn>`.
- `closeDay` is idempotent per turn.
- **After `closeDay`, the day is closed.** `answer`, `resolveEvent` and `ignoreRivalMove` refuse. TodayView shows a NIGHT overlay. If the night never started (the app was killed between the two), the overlay has a "Continue to the night" button that calls `onEndDay` again.

### Old saves
- A save without `today_started_turn` past turn 1 is a classic save that already ran this turn's upkeep, so `startDay` skips `startTurn` once.
- The phases outcome, directive, personalAction and decision become briefing.

### Answering
- `AgendaAnswer.statChanges` is the diff of today's ledger totals across the answer. When no cause is nested inside, this equals the entries under `decision:<issueId>:<optionId>`.
- The diff is used so that a storyline answer which pushes its own cause still shows its changes.

## Stubs and gaps
- **Turn 1** has one issue (the introduction) until lane E's storyline adds its own. No documents exist on turn 1.
- **A later day can draw no document** (an 18% chance) and get a non-decision scenario after turn 4. Such a day can fall to one issue until the storyline merges. The test asserts 2–4 whenever two sources exist, and skips the strict check until the storyline returns issues.
- **Threat cards** show the rival only. The storyline has no API yet for who is being courted.
- **The People link** ("Everyone else…") is disabled until ContentView passes `onPeopleTap`.
- **Ledger labels** in the Morning and the fronts are raw step names ("processEconomicSystem") until lane A's `StepCauseLabels` lands.
- **The Morning skips some ledger causes.** It leaves out `.decision`, `.move`, `.event` and `.consequence`; consequence events carry those. It also leaves out `.other`, which has no because.
- **`.board` stays in the Morning.** It covers the player's own appointments as well as NPC board moves, and the two can't be told apart.

## Requests

**To lane E (Storyline)**
- Add `StorylineService.courtedIds(game:) -> [String]` (templateIds, in the cast's order) so the threat cards can show who is being courted tonight. TodayView already shows one card per person, each with a `MoveListView`.
- `StorylineService.answer` is called inside TodayService's cause `decision:<issueId>:<optionId>`. Please don't push another cause around the whole answer. If you do, `OpinionService.stanceChanges` for the answered card reads TodayService's cause and finds nothing.
- The harness's `runTodayLoop` should, after `startDay`:
  1. call `TodayService.shared.loadScenarioSync(game:)` (startDay already does when AI is off; calling it again is harmless);
  2. answer through `TodayService.shared.answer(issueId:optionId:game:context:)`;
  3. answer or dismiss `TodayService.shared.pendingEvent(game:)` through `resolveEvent(_:game:)`;
  4. counter or ignore rival moves (`ignoreRivalMove`).

  `endDay` calls `closeDay`, which dismisses an open event and charges the neglect penalties.

**To lane B (Opinion)**
- Predicted stakeholder changes are whole stance points equal to the change in F over the decision frame. Rounding is `.rounded()`, half away from zero.
- The presenter can be a character who isn't a principal. The recorder only snapshots principals, so such a presenter's change shows on the Agenda but isn't remembered. Either also snapshot the open frame's named stakeholders, or accept it. The XCTSkip'd test compares principals only.

**To lane C (Moves)**
- `MoveService.perform` should refuse when `TodayService.shared.isDayClosed(game:)` is true. After `closeDay` the night is running.

**To the integrator**
- **ContentView:** pass `onPeopleTap: { selectedTab = .dossier }` to `TodayView`. The parameter exists, with a default of nil.
- **ReactionsSection:** can read `StakeholderTable.factions(for:)` instead of its private `getAffectedFactions`. Not edited here; the file is not this lane's.
- **Remove the skips** in `TodayLoopTests`:
  - `testAgendaHasTwoToFourIssuesWithTheStoryline`, after lane E;
  - `testPredictedStanceEqualsRecordedMemory`, after lane B.
- **TurnCoordinator:** `applyDocumentConsequence` stays private. `closeDay` reuses the public `applyEndOfTurnNeglectPenalties` one document at a time. An internal per-document entry point would remove the filing dance.
