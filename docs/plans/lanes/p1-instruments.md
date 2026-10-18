# LANE-NOTES — P1 society model, cross-lane items

Each lane appends its own section. Items are requests to another lane or
contracts two lanes must agree on; nothing here is a change to another lane's
file.

## Instruments lane (SocietyService+Instruments.swift, BalanceConfig+SocietyInstruments.swift)

Branch `worktree-wf_40dd00e2-d38-5`, cut from 860ee3e. The second pass of
this lane aligned it with what the Levers (d38-6), Incidents (d38-2) and
Ledgers (d38-4) lanes committed, so the branches merge without duplicate
declarations or double rolls.

### Contracts with the other lanes

1. **Dynamics: one-off IQ effects.** `informationShock` (I may be negative)
   and consultation's +0.1·I go straight onto `state.informationQuality`
   when the impulse lands in `applyPendingImpulsesAndTerms`, clamped 5–95.
   The Dynamics lane's working copy already does this. The Square's Force
   −15 and Hold −10 arrive as `informationShock` impulses (Cascade lane), so
   they land the same way. `updateInformationQuality` adds no shocks of its
   own. It drifts the stock a quarter toward IQ* and clamps through
   `clampInformationQuality(_:)`. Because the shocks land first, the same
   step's drift starts from the shocked stock. Timed IQ terms (R15) are read
   from `state.timedTerms[*].iq` inside IQ*; nobody adds them to the stock.
2. **Levers: the survey.** `applySurvey` appends the turn to
   `state.surveyTurns`, charges the 8 treasury and enforces the 4-turn
   cooldown. It also rolls the leak at commission, with one `game.rng` draw,
   and applies the leak's costs. `drawReadings` draws the survey in that
   turn's step when `surveyTurns` contains `game.turnNumber`. **This lane
   rolls no leak** (the first pass did; that roll is removed, so the leak is
   rolled once). The IQ* bonus (+8 while a survey ran in the last 4 turns,
   this one included) and the repeat penalty (+1.5 σ per other survey in 8
   turns) read `surveyTurns`.
3. **Levers: the assessment request.** `applyAssessment` records the turn in
   its ledger (`game.variables["society_levers"]`,
   `SocietyLeverLedger.assessmentRequestTurns`) and sends the Director's +8
   reliance. `drawReadings` reads that ledger through a private decoding
   view (`InstrumentLeverLedgerView`) and draws an assessment on a requested
   turn, besides the free one on turns 4, 8, 12, … **At merge:** replace
   `leverLedgerView(game:)` and the view with `assessmentRequested(turn:game:)`
   and `surveyFearTermHalved(game:)`. The first pass's
   `assessmentRequestKey` / `surveyRequestKey` variables are gone.
4. **Levers: Year 99.** The survey's fear term is halved for 8 turns after
   the reassessment (§2.9). It is read from the same ledger's
   `year99ReassessedTurn`. The span is `societySurveyReassessedFearTurns` (8)
   here, which mirrors the Levers lane's
   `societyReassessmentEffects["surveyFearHalvedTurns"]`. Keep one at merge.
5. **Cascade: Concede.** Data Administration organization bands ×1.5
   (`societyAssessmentConcedeOrgBandFactor`) while
   `game.turnNumber < game.intVariable("society_assessment_org_band_until")`,
   the Cascade lane's `SocietyService.assessmentOrgBandUntilKey`. It is read
   here through a private string constant, so the two lanes never declare
   the same static.
6. **Cascade: survey validity.** A survey is drawn at the end of the turn it
   was commissioned (step N) and reports for turn N+1's briefing. So inside
   step N+1 it carries `turn == N`. `estimatedViews` in the Cascade lane
   tests `survey.turn == turn`, which never matches inside a step, so the risk
   estimate never uses a survey. Please use `isSurveyValid(_:turn:)`
   (`reading.turn ≥ 1 && reading.turn ≥ turn − 1`), or call
   `estimate(.realSupport, segment:, regionId: nil, game:)`, which prefers a
   valid survey, then the latest assessment, then the stale (inherited)
   survey.
7. **Incidents: hiding suppressed incidents.** The Incidents lane rolls
   `regimeKnows` with its own private `governorHideShare` (0.15 +
   0.02·distortion, +0.1 for a baron, at most 0.9; 0 where no first
   secretary is seated). This lane's public `governorHideShare` is removed:
   two members with that signature would make the Incidents file's call
   ambiguous at merge. The regional report's note words the same share
   through a private `reportedHideShare`, with the same formula and the same
   vacancy rule.
8. **IQ's preemption term** (−0.3 per preemption). `updateInformationQuality`
   does not receive the turn's incidents. The core appends them to
   `state.incidents` in `recordHistory`, after step 6, and no lane sets a
   state field for them. So the term counts the `.preempted` incidents of the
   latest recorded turn (this one or the last). In play that is last turn's
   count: a deterministic one-turn lag (§8.2.3 style). **Request to the
   integrator** (core file): to make it exact, append the turn's incidents to
   `state.incidents` before step 6 (and keep the pruning in `recordHistory`),
   or pass `incidents` to `updateInformationQuality`. With the first option
   no change is needed here. One edge then remains: on a turn with no
   incidents at all, the lane would read the previous turn's.
9. **Readings window.** The core prunes `readings` to the last 12 turns; this
   lane only appends. Per turn: 7 regional reports, 7 Engine, 7 Portal
   readings, plus 28 on assessment turns and 7 on survey turns (about 340
   kept).

### Tunables

All of §2.10's Instruments group lives in `BalanceConfig+SocietyInstruments.swift`,
**except** four names the Levers lane defines because only the levers charge
them: `societySurveyCost`, `societySurveyCooldown`, `societyAssessmentReliance`
and `societyEngineUpkeep`. The `societySurveyLeak*` figures also stay there.
They were removed from this file to avoid duplicate statics at merge.

Duplicates still to collapse at merge, in another lane's file:

| Name | Also defined in | Keep |
|---|---|---|
| `societyBandFactorBase`, `societyBandFactorSlope`, `societySurveyBias`, `societySurveyNoise`, `societySurveyDesignEffect`, `societySurveyInheritedBandFactor` | Bootstrap lane (d38-7, working copy) | this file (Instruments group, §2.10); delete the Bootstrap copies |
| `societyReadingBandZ` (1.64) | Bootstrap lane's `societyBandZ` (different name, no conflict) | one of them; the Bootstrap stale-survey band should read the Instruments value |

Private mirrors in `SocietyService+Instruments.swift`, to point at their
owners once the files share a branch:

| Mirror | Owner |
|---|---|
| `instrumentPlatformExposure` | `societyPlatformExposure` (Segments group, Dynamics lane) |
| `InstrumentLeverLedgerView` / `instrumentLeverLedgerKey` | Levers lane's `assessmentRequested(turn:game:)`, `surveyFearTermHalved(game:)` |
| `instrumentOrgBandUntilKey` | Cascade lane's `SocietyService.assessmentOrgBandUntilKey` |
| platforms and grid levels from `LayerId.openingLevel` | P2: live layer levels through `SocietyInputs` |

### Requests to other lanes and later phases

- **Ledgers / Dynamics: regional expressed.** The regional report's truth is
  §2.3's regionalExpressed_r = Σ_s mix·(expressed_s − 0.5·dev). This lane
  uses dev = 0 (`instrumentRegionalExpressed`). The Ledgers lane's
  `regionalAnchorValues(_:regionId:game:).expressed` computes the full term
  through its `ledgerDeviation` seam. At merge, have the report read it, so
  the report and the loyalty ledger agree.
- **Bootstrap:** consider seeding one inherited Data Administration
  assessment dated turn 0, like the Year 103 survey. Until turn 4's free
  assessment, `estimate(.fear / .organization)` returns nil, and the Cascade
  lane falls back to the truth for its risk estimate.
- **P3 (thought work):** the Portal's Uplift-ranking ×0.8
  (`grievanceReadDamp`) and `portalBandMultiplier`, and the Engine's
  `sentimentBiasExtra`, are not in `SocietyInputs` yet. Add them in
  `drawPortal` / `drawSentimentEngine` when `instrumentMods` lands.
- **P4 (credit):** §5's informal-share IQ term is 0 in IQ* until it lands.
  The Portal's interception reads `inputs.interception` (frozen at the
  opening in P1), so a Portal responsiveness change moves the Portal band
  only through IQ until §5 computes I_r − 5·r.
- **EconomyService.auditRegion** (§2.8): an audit should also uncover the
  region's hidden suppressed incidents (set `regimeKnows = true` on that
  region's recent suppressed incidents). Not done here; this lane owns no
  economy file.
