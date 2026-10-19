# Step 1, lane E: the rival's challenge and the new loop's harness

Lane E of the core-loop redesign's step 1 ("the playable slice"). Files:

- `Models/RivalStoryline.swift`: the state (acts, beats, courtships, endings)
- `Services/StorylineService.swift`: the night step and the day side
- `Services/RivalStorylineContent.swift`: the office table and every line of text
- `NomenklaturaTests/SimulationHarness+Today.swift`: `runTodayLoop`, the two strategies, the run log
- `NomenklaturaTests/RivalStorylineTests.swift`

## The storyline as built

Counted in storyline days from the turn it began (day 1 is turn 1 in a new game).

| Day / night | What happens |
|---|---|
| days 1–2 | **The probe** on the Agenda: the rival moves on the principal most with you (not the patron or the rival). Three answers: defend, let it run, ask the patron (odds; a debt). |
| night 1 | **The speech**: a scripted `RivalMove` (kind `rivalConsolidation`, pending standing −6, three counters, created turn 2, deadline turn 4). A move the generator drew for the same rival that night is replaced, and its journal line rewritten, so the Desk shows one card. |
| night 2 | An unanswered probe runs (ally −10 disposition, evidence +15, delegation alignment −0.1). Courting begins. |
| nights 2–4 | **Courting**: one Standing Committee member a night (not in the bloc, not the patron, stance < 60; lowest stance, then cast order). Chance = clamp(50 + (55 − stance) + ambition/10, 10, 90). A join costs −8 disposition under the cause "<rival>'s case". Seen if the rival or the target is watched or filed; otherwise a rumor. A bloc member at stance ≥ 60 leaves at night. |
| night 5 | Bloc ≥ 2: the plenum is called on the board (`scheduledPlenum`, organizers = rival + bloc, convenes turn + 2, `leaked = true`). Otherwise "The bloc did not hold" (sustained). |
| day 6 on | **The plenum on the Agenda** until answered: Lobby (both Hours), Preempt (odds), Concede (when the count is not overwhelming), Postpone (a decree charge). Each runs the gambit's own `answerPlenumLeak`. |
| night 6 | The eve: "The delegates are in the capital". |
| night 7 | The gambit convenes on its own (processNomenklatura runs first); the storyline reads the result. |
| morning 8 | The ending card. |

**Endings**, checked first every night:

| Ending | Detected by |
|---|---|
| exposed | the rival is no longer active (any status change), or `denouncedByPlayer` with `lastDenouncedTurn` ≥ the start |
| bound | `rival.isBoundAlly(in:)` (the `cooptRival` flag) |
| removed | our plenum voted tonight, `lastPlenum` not carried, `game.hasStagedRemoval` |
| sustained | the vote failed, the plenum lapsed or was conceded, the bloc broke, or the rival stopped being the rival (sidelined, talked out) |

Exposed and bound also call off the rival's plenum if it is still scheduled.

## Requests

### Lane D (Today)

1. `TodayService.startDay` should call `StorylineService.shared.beginDay(game:)` (idempotent, draws nothing, changes no stat), so the ally the probe names is fixed at dawn. Until then the state begins at the first answer or night, and the Agenda shows a computed start.
2. `TodayService.agenda` should include `StorylineService.shared.agendaIssues(game:)`. Their ids are `rival_challenge.probe` and `rival_challenge.plenum`, with source `.storyline`.
3. `TodayService.answer` should route `.storyline` issues to `StorylineService.shared.answer(issue:option:game:)`.
   - If D opens its own cause frame around the answer, the storyline runs inside it and does not push its own.
   - Use `StorylineService.shared.answerCause(issue:option:game:)` for that frame's id and label ("You defended Samel Bodeth"), so the memory reads well.
4. `TodayService.morning` should include `StorylineService.shared.morningCards(game:)`. Card ids are prefixed `storyline.rival.`; rumors have no face.
5. `FrontsService` should use `StorylineService.shared.rivalFront(game:)` for the Rival front when it is non-nil. It is nil after the Morning that follows the ending.
6. `loadScenarioSync`: the harness has a placeholder at step 1 of `runTodayLoop`. When D adds it, call it there, after `startDay` (one line).
7. The storyline's plenum is called `leaked = true` without the gambit's leak popup. The day-6 Agenda issue is its only surface. After a postponement, the gambit's own re-offer popup ("The Plenum Is Set Again") still comes.

### Lane A (Causes)

1. `Game.flushCausalLedger` encodes without `.sortedKeys`, so the same ledger serializes in a different key order from run to run. Please set `encoder.outputFormatting = .sortedKeys`, as the board does, so saves are byte-stable. Until then, `testTheSameSeedPlaysTheSameStoryline` compares the decoded JSON.
2. Keep `RivalMove.id` (a random UUID for generator moves) out of `Cause.id`, or the ledger will not reproduce by seed. The harness uses `counter:<kind>:t<turn>`.
3. The harness wraps three things in causes:

   | What | Cause |
   |---|---|
   | a popup's answer | `Cause(kind: .event, id: "event:<type>:t<turn>", label: event.title)` |
   | the Committee's session | `Cause(kind: .decision, id: "committee:t<turn>", label: "The Standing Committee's session")` |
   | a counter | `Cause(kind: .rivalMove, id: "counter:<kind>:t<turn>", label: "Your answer to <rival>")` |

   The UI paths should match, so the harness and the app record the same ledger.

### Lane B (People)

1. Storyline stakeholders are priced with `StorylineService.FeelingChange`, which uses the stocks' own clamps and counts grudge as its magnitude. Your F diff should equal them exactly; the tests check this against `OpinionRecorder.feelingTerm`.
2. The night's beats open their own `.storyline` causes inside the pipeline's `.night` frame, under `rival_challenge.night` and then per beat. They should be remembered as their own lines ("Haldor Fessane's case"), not folded into "Time and the apparatus".

### Lane C (Moves)

1. **Expose.** Success is detected from `denouncedByPlayer` + `lastDenouncedTurn`, or from the rival's status. `executeDenouncement` returns `newTargetStatus` but does not apply it, so apply it as the existing UI does.
2. **Offer a deal.** Detected by `isBoundAlly(in:)`, the `cooptRival` flag. Nothing extra is needed.
3. `TodayGreedyStrategy` looks for these `MoveKind`s with `targetId` = templateId:
   - `.pullFile` and `.watch` on the rival;
   - `.reward`, then `.meet`, on bloc members, then on the next courting target (`StorylineService.nextCourtingTarget`), then on principals at stance ≤ 45;
   - `.expose` on the rival.

### Integrator

1. **Turn on the gated smoke test.** Once B, C and D are merged, set `RivalStorylineTests.todayLanesIntegrated = true`. The test checks:
   - Morning cards from turn 2;
   - 2–4 issues a turn through TodayService;
   - a loser or a cost on every option;
   - no storyline fallback;
   - the greedy player makes moves.
2. **Tuning: the climax lapses.**
   - Against the opening cast the bloc's targets sit at stance ~30–45, so courting runs at 66–80%. A plenum was called on night 5 in 6 of 6 smoke runs.
   - The rival's count is then 50–59 of 150, below the 76 the gambit's recount needs. Every plenum **lapses** on night 7 ("The plenum lapses"); no vote is cast.
   - So the 8-turn arc ends sustained without a vote. Two ways to get a real vote:
     - let the storyline's plenum skip the recount, which needs a flag on `PlenumGambit` / `convene` in `NomenklaturaService+Gambit.swift` (not lane E's file);
     - or have each join move the member's delegation (alignment) to the rival.
   - "Removed" is reachable only when the count really reaches 76.
3. **One rival in the smoke seeds.** Seeds 1–3 with the `old_guard` faction all designate the same rival, Haldor Fessane (the military office). Play seeds with other rivals to read the other office texts.

## The office table

| Office group | Posts | The move against the ally |
|---|---|---|
| discipline / security | Discipline Commission, State Security Commission, Public Security, Border & Frontier Guard | opens a file on them |
| organization / party | Second Secretary, Organization Department, General Office, Youth League, Federation of Labour, Vanguard Institute | stalls their confirmation |
| propaganda / data | Propaganda Department, Party Daily, Network & Broadcasting, Central Data Administration | turns the feeds on them |
| plan / economy | Premier, Central Plan Office, the economic ministries, the seven regional committees | leaks their padded figures |
| military | Army Political Department, Capital Garrison, Joint Staff, Defense Industry Commission | works the officers' mess against them |
| other (default) | Deputy General Secretary, Foreign Affairs, embassies, honorary posts | questions their loyalty |
