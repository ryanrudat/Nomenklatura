# LANE-NOTES — P1 society model, cross-lane items

Each lane appends its own section. Items are requests to another lane or
contracts two lanes must agree on; nothing here is a change to another lane's
file.

## Instruments lane (SocietyService+Instruments.swift, BalanceConfig+SocietyInstruments.swift)

### Contracts the other lanes should honor

1. **Dynamics — `informationShock` impulses.** Apply the impulse's I straight to
   `state.informationQuality` in `applyPendingImpulsesAndTerms`, then clamp
   through `clampInformationQuality(_:)` (5–95). `updateInformationQuality`
   adds no shocks of its own; it only drifts the stock a quarter toward IQ*
   and clamps.
2. **Cascade — the Square's one-off IQ hits** (Force −15, Hold −10) go the
   same way: add to `state.informationQuality` and clamp through
   `clampInformationQuality(_:)`. Timed IQ terms (R15) are read from
   `state.timedTerms[*].iq` in IQ*; do not add those to the stock.
3. **Levers — commissioning a survey.** On `.survey`, append `game.turnNumber`
   to `state.surveyTurns` (load, modify, save; the step is not running during
   the directive phase). `drawReadings` draws the survey in that turn's step
   when `surveyTurns` contains the current turn. As an alternative,
   `game.variables[SocietyService.surveyRequestKey] = String(turn)` is also
   accepted and the turn is appended to `surveyTurns` when drawn. The cooldown
   (`BalanceConfig.societySurveyCooldown`, 4) and the cost
   (`societySurveyCost`, 8 treasury) are yours to enforce and charge; the
   IQ bonus (`societyIQSurveyBonus` for `societyIQSurveyBonusTurns`) reads
   `surveyTurns`.
4. **Levers — requesting an assessment.** On `.assessment`, set
   `game.variables[SocietyService.assessmentRequestKey] = String(game.turnNumber)`.
   The step draws the assessment that turn and removes the key. The free
   assessment runs every `societyAssessmentCadence` (4) turns (turn % 4 == 0)
   without a request. The Director's reliance (`societyAssessmentReliance`,
   8, through `ControlHooks.addReliance`) and the directive point are yours.
5. **Incidents — a suppressed incident's `regimeKnows`.** The governor's hide
   share is `governorHideShare(regionId:game:)` (0.15 + 0.02·distortion, +0.1
   for a baron, capped 0.9); roll `regimeKnows` with chance
   coverage_s/100 × (1 − hideShare). The instruments lane rolls nothing for
   hiding, so there is no double draw.
6. **IQ's preemption term** (−0.3 per preemption) reads the preempted
   incidents of the latest recorded turn in `state.incidents`. Because the
   core appends this turn's incidents in `recordHistory`, after the IQ step,
   that is last turn's count: a deterministic one-turn lag (§8.2.3), no state
   field needed. If the core is ever reordered to append before step 6, the
   same code reads this turn's count.
7. **Readings window.** The core prunes `readings` to the last 12 turns; the
   instruments lane appends only. Expect about 7 regional + 7 Engine + 7
   Portal readings a turn, plus 28 on assessment turns and 7 on survey turns.
8. **Survey validity** for the cascade lane's `cascadeRiskEstimate`: use
   `isSurveyValid(_:turn:)` (reading.turn ≥ 1 and ≥ turn − 1) or simply call
   `estimate(.realSupport, segment:, regionId: nil, game:)`, which already
   prefers a valid survey, then the latest assessment, then the stale survey.
   Fear and organization estimates: `estimate(.fear / .organization, …)`.
9. **Survey leak** (§2.8's agent cost) is rolled in the step right after the
   survey is drawn: eliteLoyalty −3, rivalThreat +4, credibility −2 when
   national real < 45, and `game.variables["society_survey_leak_turn"]` is set
   for §7's leak document. The levers lane should not roll it a second time
   when charging the survey.

### Tunable names this lane defines (reference, do not redefine)

All of §2.10's "Instruments" group lives in `BalanceConfig+SocietyInstruments.swift`:
`societyIQBase/SurveillanceWeight/GapWeight/FearWeight/SurveyBonus/PreemptionCost/PortalWeight`,
`societyBandFactorBase/Slope`, `societyReadingBandZ`, `societyRegionalReportNoise`,
`societyEngineNoise`, **`societyEngineUpkeep`** (0.5; the Levers lane's Engine
upkeep line reads it), `societyPortalBias/Noise`, `societySurveyBias/Noise/DesignEffect`,
**`societySurveyCost`** (8), **`societySurveyCooldown`** (4),
**`societySurveyInheritedBandFactor`** (1.5; the Bootstrap lane's stale-band
factor), **`societyAssessmentReliance`** (8), `societyPeripheryPortalNoise`.

`societyEngineExposure` duplicates the Segments group's platform exposure
table (`societyPlatformExposure`, Dynamics lane) because the two lanes cannot
share a file today; at merge, point the Engine at the Segments table and
delete `societyEngineExposure` (one line in `drawSentimentEngine`).

### Requests to other lanes and later phases

- **Dynamics / Ledgers:** once a `regionalExpressed(regionId)` helper exists
  (mix-weighted with the −0.5·dev cell term, §2.3), the regional report should
  read it. Today `instrumentRegionalExpressed` uses the mix without the dev
  term, so a region's report is the mix-weighted segment expressed support.
- **Bootstrap:** the inherited Year 103 survey's band should use
  `BalanceConfig.societySurveyInheritedBandFactor`, `societySurveyBias`,
  `societySurveyNoise`, `societySurveyFearDivisor`, `societySurveyDesignEffect`
  and `societyReadingBandZ` instead of the literals in the stub.
- **P2 (surveillance):** the Engine's platforms level and the assessment's
  grid level are `LayerId.platforms/grid.openingLevel` until `SocietyInputs`
  carries the live levels; replace `platformsLevel(game:)` and
  `gridLevel(game:)` in the Instruments file then.
- **P3 (thought work):** the Portal's Uplift-ranking ×0.8 (`grievanceReadDamp`)
  and `portalBandMultiplier` are not in `SocietyInputs` yet; add them to
  `drawPortal` when `instrumentMods` lands.
- **EconomyService.auditRegion** (§2.8): an audit should also uncover the
  region's hidden suppressed incidents (set `regimeKnows = true` on this and
  last turn's suppressed incidents in that region). Not done here; the
  Instruments lane owns no economy file.
- **Cascade — Concede:** "Data Administration organization bands ×1.5 for 4
  turns" has no carrier yet; a `timedTerms` entry cannot express it. Proposed:
  a `game.variables["society_assessment_org_band_until"]` turn that
  `drawAssessment` reads. Not implemented until agreed.
