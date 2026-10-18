# LANE-NOTES — P1 Society levers (§2.9)

Branch `worktree-wf_40dd00e2-d38-6`, cut from 860ee3e. Files owned:
`Services/SocietyService+Levers.swift`, `Config/BalanceConfig+SocietyLevers.swift`,
one registration line in `SocietyService.init`.

## Merge items (do these when the lanes come together)

1. **Duplicate tunables with the Instruments lane (667116a).** The last block
   of `BalanceConfig+SocietyLevers.swift` ("Instruments-group names the levers
   charge") repeats 12 names that `BalanceConfig+SocietyInstruments.swift`
   also defines, with the same types and values: `societySurveyCost`,
   `societySurveyCooldown`, `societyAssessmentReliance`, `societyEngineUpkeep`
   and the eight `societySurveyLeak*`. The merge fails to compile until one
   copy goes; delete the block here.
2. **The survey leak is rolled twice.** The levers brief puts the leak roll at
   commission (`rollSurveyLeak` in `applySurvey`, one `game.rng` draw, costs
   applied, `game.variables["society_survey_leak_turn"]` set). The
   Instruments lane (667116a) also rolls it in `drawReadings` right after the
   survey is drawn. Keep exactly one: delete the `rollSurveyLeak(...)` call in
   the Instruments file, or the call in `applySurvey` here. Both write the same
   leak key, so §7's leak document works with either.
3. **The core must call `tickLevers(&state, game: game)`** in `processTurn`
   step 1, before `applyPendingImpulsesAndTerms`. It advances the welfare clock
   (`welfareTurnsAtLevel`; `welfareExpectation` +5 after 8 steps at level 3 or
   4, once per stretch), queues each running benefit's watch list (`restriction`
   Δ 0.3, source `benefit_watch`) and each ended benefit's cliff
   (`grievanceShock` +3, source `benefit_cliff`) on the working copy so they
   land in the same step, and retires ended benefits. Without the call the cap
   and the upkeep still work, but no cliff, no watch list and no re-centering.
4. **Register society's resolver before any meeting can complete.**
   `LeverOwnerRegistry` has no `ensureRegistered`; the resolver is registered
   from `SocietyService.init` as the brief asks, so it exists once anything has
   touched `SocietyService.shared` in the process. A save reopened straight
   into a Standing Committee meeting with a pending `lever:society.*` item
   would log "no owner registered for lever prefix society" and drop it.
   Suggest `completeMeeting` (and `TurnCoordinator.startTurn`) touch
   `_ = SocietyService.shared` beside `BureauActionRegistry.ensureRegistered()`.
5. **Common Cause stipends are billed here.** Design §10.3.2 puts "Common
   Cause stipends" (0.3 a council a turn, ×1.5 when the channel holder's
   corruption > 60) in §2's `upkeepBreakdown`, and it is a line there now, read
   from `PartyActionService.commonCauseLedger`. `BalanceConfig+Party.swift`'s
   comment says "billed by EconomyService": the removals lane must not add a
   second Common Cause line in processEconomy.

## For the removals lane (processEconomy)

- `upkeepBreakdown(game:)` / `upkeepTotal(game:)`: the Society share, 0.8 at
  the opening (Engine 0.5, Portal 0.3). It bills what was in force during last
  turn's step, so an order signed this turn is billed from next turn (§8.2.3):
  a six-turn benefit appears on six bills, the Year 99 compensation on four.
  The two laws bill at their current state (no record of the previous one).
- `welfareCostMultiplier(game:)` is the factor on `calculateSocialPrograms`
  (0.6 / 0.8 / 1 / 1.4 / 1.9 at levels 0–4), at the current level.

## For the Grid (§7.1.7, GridOrderService.sign)

- `apply(_:game:)` charges treasury (the survey's 8) but no directive points;
  `sign` charges the point first and refunds it when `apply` returns false.
- `leverRefusal(_:game:)` is the lock reason for each `SocietyMove` (nil when it
  can be signed); `apply` refuses exactly when it returns one.
- Welfare 0 and 4 queue a `.policy` agenda item with
  `relatedLeverId = lever:society.welfare_<n>:none:<turn>`, sponsor `player`.
  The reassessment is `proposeYear99Reassessment(game:)` (lock reason
  `year99Refusal(game:)`), `lever:society.reassess_year99:none:<turn>`; its 1 AP
  is the law path's. The design's `.socialBudget` / `.historicalVerdict`
  categories do not exist in `CommitteeAgendaItem.AgendaCategory`; the items
  use `.policy`.

## For the dynamics lane (SocietyService+Dynamics)

- **Benefit effects** arrive as one timed term per benefit, source
  `benefit_<segment>` (`SocietyService.benefitTermSource`), `untilTurn` =
  signing turn + 5 (six live steps): recipients `grievance` −3 × delivery × 4
  (−12 at delivery 1.0) and `expressed` +0.5 × 2.5 (+1.25); every other
  segment with grievance ≥ 55 at signing `grievance` +0.2 × 4 (+0.8); `iq` −1.
  The flow → level factors are `societyLeverGrievanceDriftDivisor` (4) and
  `societyLeverFalsificationDriftDivisor` (2.5), mirrors of your
  `societyGrievanceDriftDivisor` / `societyFalsificationDriftDivisor`.
- **Watch list**: `restriction` impulses with source `benefit_watch` belong on
  `state.benefitWatch` (both §2 lists decay 10% a turn, so `restricted` comes
  out the same either way).
- **Welfare cuts**: `grievanceShock` 4 × levels cut, weights {rural 1,
  retirees 1}, source `welfare_cut`.
- **The reassessment's IQ**: `informationShock` I = 5, `segmentWeights` empty
  (the house convention for national IQ shocks), source `reassess_year99`.
- **`memoryFloorActive = false`** lifts only the Year-99 floors (youth 12,
  urbanMiddle 10, workers 8); the periphery's Year 35 floor (20) stays.
- **`protestLearning`**: `nextProtestLearning(_:concessionsApplied:responsiveness:)`
  is §2.9's PL ← clamp(PL·0.95 + 3·concessions + 0.5·max(0, r − 1)).
- **An impulse kind for one-off field changes.** §2.9's reassessment states
  "injustice −10 … real +3" and the revoked equal-hearing order "periphery
  injustice +2". No `SocietyImpulseKind` carries injustice or real support
  alone, so the levers write those stocks directly, clamped (real and
  expressed move together, so falsification is held). A `fieldShock`-style
  kind (or `societyToolReactions` rows keyed `reassess_year99` /
  `equal_hearing_revoked`) would let them go through the door.

## For the instruments lane (SocietyService+Instruments)

- A commissioned survey appends the turn to `state.surveyTurns` (the levers
  keep the last 12 turns) and charges 8 treasury; the cooldown is enforced here.
- An assessment on request sets `game.variables["society_assessment_request_turn"]`
  to the turn (your `assessmentRequestKey`; named `leverAssessmentRequestKey`
  here so the two files compile) and sends the Director's reliance +8 through
  `ControlHooks.addReliance(postId: "first_deputy_protection", …)`.
- **Please read `surveyFearTermHalved(game:)`**: §2.9 halves the survey's fear
  noise term for 8 turns after the reassessment.
- Portal: `portalAnswerRate(game:)` / `SocietyService.portalAnswerRate(_:)`
  (a = 0.10 / 0.30 / 0.45 / 0.60), `state.equalHearing`, `complaintPropensity(_:game:)`.

## For the cascade lane (SocietyService+Cascade)

- The reassessment appends `ThresholdShift(segment: nil, amount: −5,
  untilTurn: turn + 5)` and sets `memoryFloorActive = false`; §2.9 says the
  anniversary then stops lowering thresholds, so read `memoryFloorActive`.

## For the incidents lane

- `incidentPortalAnswerRates` mirrors `societyPortalAnswerRates` (defined here).

## Not defined here on purpose

- `societyAnniversaryQuietTurns` (R7): the levers never read it; the
  Incidents lane defines it.
- The Engine's "needs platforms ≥ 1" gate: the platforms level is §3's (P2).
