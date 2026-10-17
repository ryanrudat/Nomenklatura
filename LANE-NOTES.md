# LANE-NOTES — P1 Society levers (§2.9)

Requests to other owners from the levers lane. Files owned by this lane:
`Services/SocietyService+Levers.swift`, `Config/BalanceConfig+SocietyLevers.swift`,
one registration line in `SocietyService.init`.

## For the integrator (SocietyService.swift core)

1. **Call `tickLevers(&state, game: game)` in `processTurn` step 1, before
   `applyPendingImpulsesAndTerms`.** It advances the welfare clock
   (`welfareTurnsAtLevel`, the +5 `welfareExpectation` after 8 turns at level
   3/4), adds the benefit watch list (+0.3 a turn per running benefit, a
   `restricted` component the dynamics lane decays 10%/turn), retires ended
   benefits and queues their cliff (`grievanceShock` +3 on the recipients) on
   the working copy so it lands the same step. Without the call the cap and the
   upkeep still work (both filter `benefits` by `untilTurn`), but no cliff, no
   watch list and no re-centering happen.
2. **`LeverOwnerRegistry` has no `ensureRegistered`.** The society resolver is
   registered from `SocietyService.init`, so it exists once anything touched
   `SocietyService.shared` in this process. After a relaunch with a pending
   society item, a Standing Committee meeting completed before the first
   society call would log "no owner registered for lever prefix society" and
   drop the item. Suggest `completeMeeting` touch the control-state owners
   (`_ = SocietyService.shared`) beside `BureauActionRegistry.ensureRegistered()`,
   or give `LeverOwnerRegistry` the same `ensureRegistered` pattern.
3. **Two fields `SocietyState` lacks** are kept meanwhile under
   `game.variables["society_levers"]` (`SocietyLeverLedger`, behind
   `leverLedger(in:)`/`saveLeverLedger`): `year99ReassessedTurn` (the 4-turn
   compensation line, the 8-turn halved survey fear term, the anniversary) and
   `assessmentRequestTurns` / `surveyLeakTurns`. Moving them onto
   `SocietyState` is a one-line change in the two accessors. Readers:
   `year99ReassessedTurn(game:)`, `surveyFearTermHalved(game:)`,
   `assessmentRequested(turn:game:)`, `surveyLeaked(turn:game:)`.
4. **An impulse kind for one-off field changes.** §2.9's reassessment states
   "injustice −10 … real +3" and the revoked equal-hearing order "periphery
   injustice +2"; the brief asked for impulses, but no `SocietyImpulseKind`
   carries injustice or real support alone (every kind with an injustice term
   drags fear/org/restricted along). The lane writes those three stocks
   directly, clamped, inside SocietyService. A `fieldShock`-style kind (or a
   `societyToolReactions` row keyed by source `reassess_year99` /
   `equal_hearing_revoked`) would let them go through the door.

## For the dynamics lane (SocietyService+Dynamics)

- Benefit effects arrive as **one timed term per benefit**, source
  `benefit_<segmentRaw>` (`SocietyService.benefitTermSource`), `untilTurn` =
  signing turn + 5 (live for six steps): recipients `grievance` −3×delivery×4
  (= −12 at delivery 1.0), `expressed` +0.5×2.5 (= +1.25), every other segment
  with grievance ≥ 55 at signing `grievance` +0.2×4 (= +0.8), `iq` −1. The
  flow→level conversion uses `societyLeverGrievanceDriftDivisor` (4) and
  `societyLeverFalsificationDriftDivisor` (2.5), which mirror your
  `societyGrievanceDriftDivisor` / `societyFalsificationDriftDivisor`; point
  mine at yours once both files are in.
- Welfare cuts: `grievanceShock` +4 (`societyWelfareCutShock`) with weights
  {retirees 1, rural 1}, source `welfare_cut`. Benefit cliff: `grievanceShock`
  +3, source `benefit_cliff`. The reassessment's IQ: `informationShock` I = 5,
  source `reassess_year99`, all segments at weight 1 (no segment effect).
- `protestLearning` per step: `nextProtestLearning(_:concessionsApplied:responsiveness:)`
  implements §2.9's PL ← clamp(PL·0.95 + 3·concessions + 0.5·max(0, r − 1)).
  The constants (`societyProtestLearningDecay`, `PerConcession`,
  `societyPortalLearning`) are in `BalanceConfig+SocietyLevers.swift`.
- The welfare stress index's step (`societyWelfareIndexStep` 10) and
  `state.welfareExpectation` / `state.welfareLevel` are read from this lane's
  config and the state; the +25 treasury-crisis arrears is yours.

## For the instruments lane (SocietyService+Instruments)

- A commissioned survey appends the turn to `state.surveyTurns` and charges 8
  treasury; the leak is rolled at commission (one `game.rng` draw) and its
  turn recorded (`surveyLeaked(turn:game:)`) for the leak document.
- An assessment on request: `assessmentRequested(turn:game:)`; the Director's
  reliance (+8) is sent through `ControlHooks.addReliance` here.
- `surveyFearTermHalved(game:)` is true for 8 turns after the reassessment.
- Portal: `portalAnswerRate(game:)` (a = 0.10/0.30/0.45/0.60), `state.equalHearing`
  (drops the periphery's ×1.5 Portal σ), `complaintPropensity(_:game:)`.
- Four §2.10 "Instruments"-group names are defined in
  `BalanceConfig+SocietyLevers.swift` because only the levers charge them:
  `societySurveyCost`, `societySurveyCooldown`, `societyAssessmentReliance`,
  `societyEngineUpkeep`. If your file defines any of them too, keep one copy.

## For the cascade lane (SocietyService+Cascade)

- The reassessment appends a `ThresholdShift(segment: nil, amount: −5,
  untilTurn: turn + 5)` and sets `memoryFloorActive = false`; §2.9 says the
  anniversary then stops lowering thresholds — read `memoryFloorActive`.

## For the removals lane (processEconomy)

- `upkeepBreakdown(game:)` / `upkeepTotal(game:)` give the Society share
  (0.8 at the opening: Engine 0.5, Portal 0.3). `welfareCostMultiplier(game:)`
  is the factor on `calculateSocialPrograms`.

## For §5 (later phase)

- `complaintPropensity(_:game:)` applies the ×1.5 periphery multiplier under
  the equal-hearing order; Portal responsiveness is `state.portalResponsiveness`.

## Not defined here on purpose

- `societyAnniversaryQuietTurns` (R7) belongs to the cascade lane's file; the
  levers never read it.
