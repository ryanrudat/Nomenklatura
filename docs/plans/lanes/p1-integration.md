# P1 integration: one definition per society tunable

The ten P1 lanes (dynamics, incidents, cascade, ledgers, instruments, levers,
bootstrap, removals, grid, harness-tests) were merged into
`chore/health-pass-2026-05` at a81e381. That tree did not build: 84
"invalid redeclaration" errors, all of them BalanceConfig statics that two or
three lanes' `Config/BalanceConfig+Society*.swift` files each defined. This
pass keeps one definition of each tunable, in the file of its §2.10 group
owner:

- Segments, Grievance, Regions, Fear/injustice/organization/falsification,
  Impulses: Dynamics
- Incidents: Incidents
- Cascade, Year 99 and the Square: Cascade
- Stability and the ledgers: Ledgers
- Instruments: Instruments
- Levers and Portal: Levers
- Bootstrap-only constants: Bootstrap

It also moves every lane that read a renamed copy or a private mirror onto
the owner's name.

Result: `xcodebuild build` succeeds, and so does `build-for-testing`.
`SocietyServiceTests`, `BootstrapCalibrationTests` and
`PipelineIntegrationTests` all compile. No numeric default changed, and no
formula changed. Every collapsed pair had equal values.
`Config/BalanceConfig.swift` was not edited.

## Counts

| What | Removed |
|---|---|
| Same-name duplicate definitions (82 names: 80 defined twice, 2 defined three times) | 84 |
| Bootstrap copies under a different name than the owner's (welfare arrears ×3, corrupt-chair threshold, law grievance table, mass-org terms/factors ×6) | 11 |
| Other renamed BalanceConfig copies (`societyLeverGrievanceDriftDivisor`, `societyLeverFalsificationDriftDivisor`, `societySurveyReassessedFearTurns`, `societyReligiousLawPortalNoise`, `societyReligiousLawAssessmentBias`, `gridSurveyCooldownTurns`, `gridTippingReference`) | 7 |
| **BalanceConfig statics removed in total** | **102** |
| BalanceConfig statics added (`societyPlatformExposure`, Dynamics file, Segments group; it replaces two identical private mirrors) | 1 |

Where each same-name duplicate went:

| Names | Kept in | Removed from |
|---|---|---|
| 55 Dynamics-group names (fear decay, channel capacity, sophistication, grievance weights, structural base, the drift divisor, growth relief/lookback/min/max, every stress pivot and scale, youth jobs, shelves, welfare base/reference, finance skim ×3, corruption weights/pivot, governor vacant/no-board, injustice/restricted/watched/raids grievance, law org multipliers, mass-org competence/clean/corrupt, role offsets, interception divisor, region-repression θ weight, fear floors ×2, fear rise divisor, injustice decay, memory floors, org growth/decay/disruption, falsification ×4) | Dynamics | Bootstrap |
| 13 Cascade-group names (threshold weights ×3, term divisor, θ min/max, κ, surprise max/exponent, tipping step/max, tipping reference, outlook turns) | Cascade | Bootstrap |
| 8 Instruments-group names (band factor base/slope, reading band z, survey bias/noise/fear divisor/design effect/inherited band factor) | Instruments | Bootstrap |
| `societySpreadCutPerDelete` | Cascade | Dynamics |
| `societyAnniversaryQuietTurns` | Cascade (Year 99 group) | Incidents, Integration (removals lane) |
| `societyWelfareIndexStep` | Levers | Dynamics, Bootstrap |
| `societyProtestLearningDecay`, `societyProtestLearningPerConcession`, `societyPortalLearning` | Levers (Portal group) | Dynamics |

`societyThresholdBase` (Segments group) has a single definition, in the
Bootstrap file where that lane introduced it. It is not a duplicate, so it
stays there. A later tidy-up could move it to the Dynamics file.

## Tunable conflicts

No two definitions disagreed on a number. Two pairs disagreed on a key or a
shape. In both, the owner's (Dynamics) definition was kept and the Bootstrap
reader was moved onto it:

| Name | Bootstrap value | Dynamics value (kept) | Effect |
|---|---|---|---|
| `societyCorruptionWeights` | key `"campaignCorruptControl": 0.9` | key `"campaignCorruptChair": 0.9` | Bootstrap's `campaignFactor` now reads `"campaignCorruptChair"`. Kept as it was, the lookup would have fallen silently back to its 0.9 literal. |
| `societyMemoryFloors` | `[String: [String: Double]]`, `"year99": [youth 12, urbanMiddle 10, workers 8], "removal": [periphery 20]` | `[String: Double]` `[urbanMiddle 10, workers 8, youth 12, periphery 20]`, plus `societyMemoryFloorsPermanent` `[periphery 20]` | Bootstrap's `memoryFloor` reads the flat table while Year 99 is active and the permanent table otherwise. It gives the same floors as before. |

The renamed pairs below all had equal values, so none of them is a calibration
conflict:
- welfare crisis 25 / strain threshold 35 / strain 10 = arrears crisis 25 /
  arrears warning treasury 35 / arrears warning 10
- corrupt-control threshold 60 = corrupt-chair threshold 60
- mass-org good −2/×0.8, corrupt +3/×1.2, vacant +1/×1.1 = `societyMassOrgTerms`
  and `societyMassOrgFactors`
- the lever drift divisors 4 and 2.5 = `societyGrievanceDriftDivisor` and
  `societyFalsificationDriftDivisor`
- survey reassessed fear turns 8 = `societyReassessmentEffects["surveyFearHalvedTurns"]`
- religious-law portal σ 1.5 and assessment bias 4 = `societyReligiousLawEffects`
  `strengthened.peripheryPortalSigma` and `strengthened.peripheryAssessmentBias`
- the grid's cooldown 4 and tipping reference 20 = `societySurveyCooldown` and
  `societyTippingReference`

Calibration is still open and was not touched here. The Bootstrap lane's
proposed retune (`societyOrgDecay` 0.16, `societyFalsificationCoverageBase` 1.0,
re-fitted `societyStructuralBase`; p1-bootstrap.md §3) belongs to the
integrator.

## Compile fixes

The only compile errors were the redeclarations. Removing the Bootstrap copy
block then left references that would not compile, and these fixed them:

1. `SocietyService+Bootstrap.swift` `stressIndices`: `societyWelfareCrisisPenalty`
   → `societyWelfareArrearsCrisis`, `societyWelfareStrainThreshold` →
   `societyWelfareArrearsWarningTreasury`, `societyWelfareStrainPenalty` →
   `societyWelfareArrearsWarning`.
2. `campaignFactor`: `societyCorruptControlThreshold` → `societyCorruptChairThreshold`,
   key `"campaignCorruptControl"` → `"campaignCorruptChair"`.
3. `massOrganization(postId:game:)`: the six `societyMassOrg{Good,Corrupt,Vacant}{Term,Factor}`
   scalars → `societyMassOrgTerms` / `societyMassOrgFactors` keyed
   `capable` / `corrupt` / `vacant`, with the same fallbacks the Dynamics lane uses.
4. `memoryFloor(_:year99Active:)`: rewritten for the Dynamics shape (see the
   conflicts table).
5. `societyLawGrievanceTerms` → NEW `static var lawGrievanceTable` (computed),
   built from Dynamics' `societyAssemblyLawGrievance` plus
   `societyReligiousLawTerm` mapped onto the periphery. `lawTerms(_:)` reads it
   as it read the old table. Dynamics also lists the religious law's
   `modifiedStrong`/`abolished` states as 0, which the old table left out;
   the sum comes out the same.

None of these changes behaviour at the current defaults.

### Mirrors pointed at their owners (no behaviour change; values were identical)

- `SocietyService+Cascade.swift`: `CascadeBorrowed`'s eight §2.2/§2.3
  mirrors are removed. The enum keeps only post and zone ids. θ₀, fear decay,
  injustice decay, the fear-floor coefficients, the region-repression θ weight
  and the memory floors (the same flat/permanent pair) are read from
  BalanceConfig. The outlook's literal `/ 4` fear rise is now
  `societyFearRiseDivisor`.
- `SocietyService+Ledgers.swift`: `LedgerBorrowed.incidentImpact` →
  `societyIncidentTypes[t].stabilityImpact`. `LedgerBorrowed.stageDrain` → the
  Cascade lane's `stageDrain(_:)` (`societyStageDrains`). The four
  stability-formula constants (routine unrest 1.0, quiet recovery 0.5, cap 4,
  suppressed weight 0.1) stay private. §2.10 names them in the Incidents
  group, but no lane declares them as statics, so nothing duplicated them.
- `SocietyService+Incidents.swift`: `incidentPlatformExposure` →
  `societyPlatformExposure`. `incidentPortalAnswerRates` →
  `SocietyService.portalAnswerRate(_:)` (Levers). `incidentAnniversaryQuarter`
  → `societyAnniversaryQuarter`. The hide-share literals 0.15/0.02/0.1 →
  `societyRegionalHide{Base,PerDistortion,Baron}`. The assembly incident
  factor literals 0.9/1.1 → `societyAssemblyLawEffects` `strengthened.incidentFactor`
  / `loosened.incidentFactor`.
- `SocietyService+Instruments.swift`: `instrumentPlatformExposure` →
  `societyPlatformExposure`. Reassessed-survey turns, religious-law portal σ
  and assessment bias → the Levers tables, as listed above.
- `SocietyService+Dynamics.swift`: `dynamicsIQRange` (5...95) is now computed
  from `societyIQMin` / `societyIQMax`.
- `SocietyService+Levers.swift`: the benefit term reads Dynamics' drift
  divisors.
- Grid: `GridOrderService.price` reads `societySurveyCost` instead of the
  literal 8. `GridSocietyLeversCard` reads `societySurveyCooldown`.
  `GridReadings` reads `societyTippingReference`.

### Same quantity, two names, kept (renaming would touch logic)

- Dynamics' `societyAssemblyLawGrievance`, `societyReligiousLawTerm` and
  `societyLawOrgGrowthMultipliers` are nested per-state tables. The Levers
  lane's flat `societyAssemblyLawEffects` / `societyReligiousLawEffects`
  (§2.10's Levers group, so Levers is the owner) carry the same numbers: the
  grievance terms 3/−2/−4 and 8/5/2/0, and the org factors 0.85, 0.8 and 1.1.
  Moving Dynamics' readers would change the table shapes they walk, so both
  stay and must be retuned together. Recommendation: build the Dynamics
  tables from the Levers keys in a later pass.
- `societyOnboardingIncidentCardTurns` (Incidents, card window) and
  `societyAnniversaryQuietTurns` (Cascade, R7) are both 4. They gate
  different things, so both stay.
- Grid display thresholds (`gridTippingHigh` 60, the `gridReformer*`
  values) mirror §7.9 names that no P1 lane declares. They are left for P3.

## Post-merge test state (informational; not changed by this pass)

Run on the iPhone 16 Pro simulator (D7D7C981…, iOS 18.3.1):
- TurnPipelineTests: 2/2 pass.
- DeterminismTests: 4/4 pass.
- SocietyServiceTests: 18 tests, 20 assertion failures. Cases 2, 4, 5, 7, 8 and
  10 fail, and so does the Portal upkeep test.

These failures reproduce exactly (diffed, message for message) before and
after this pass's last batch of mirror repoints. They come from the merged
lanes' behaviour, not from the consolidation:
- organization equilibrium clamps at 100, so θ falls and lone sparks run away
  (cases 4, 5 and 10)
- the ledger deviation seam (case 8)
- `upkeepBreakdown` reads the saved state (the Portal test)

The lane findings already list these. BootstrapCalibrationTests were not run.

## Open seams noticed but not touched (outside this pass's scope)

- Stage drain applied twice: the Cascade lane's `updateStageAndSquare` applies
  it through `applyCarried`, and the Ledgers lane's `applyStabilityChange`
  subtracts `stageDrain(state.stage)` again. Both lanes' findings flag this.
- The Incidents lane's commented `// MERGE` call to `rollAnniversaryProtest` in
  `drawIncidents` is still commented out.
- The four stability-formula constants and `societySuppressedStabilityWeight`
  have no BalanceConfig declaration (Incidents group).

## Requests from incidents

What the Incidents lane changed in its own files (`Services/SocietyService+Incidents.swift`,
`Config/BalanceConfig+SocietyIncidents.swift`), so the requests below make sense:
- It no longer adds a visible incident's organization +0.3·m/5. The Dynamics lane's
  `updateOrganization` does that, from last turn's incidents. `societyIncidentVisibleOrgGain` / `Cap` are deleted.
- It no longer adds a preempted incident's pent +0.25·m. It only enqueues `quietPreemption`
  (I = m, regionId set), and the Dynamics row `"quietPreemption": ["pent": 0.25]` adds the pent
  at the next step. `societyPreemptPentGain` is deleted.
- `drawIncidents` now calls the Cascade lane's `rollAnniversaryProtest(game:)` right after the
  cell draws and returns that protest among the turn's incidents. Under a `zoneBlackout` on the
  capital it is marked `.suppressed`.
- Pent stocks are now released on `isAnniversaryTurn(game:)`, which covers the Red Pass Spring
  and the Square's second anniversary. Regions under `zoneBlackout` are skipped and keep their stock.
- g[r][s] reads dev through `storedCellDeviation`. d[s][r] comes from `zoneShares(of:zones:)`.
  M_r comes from the Cascade lane's `regionMobilization(_:regionId:game:)`.
- §2.9's assembly-law preemptability (+0.1 strengthened, −0.05 modifiedWeak, from
  `societyAssemblyLawEffects`) now enters pCatch for every type whose base preemptability is above 0.
- Capital flight now follows the Economy contract: a flat `[String: Double]` keyed by turn, positive
  Σ m/3, merged with `.sortedKeys`, and never pruned by this lane. `SocietyCapitalFlightLedger` and
  `societyCapitalFlightKeptTurns` are deleted. `SocietyService.capitalFlightKey` now aliases
  `EconomyService.societyCapitalFlightKey`.
- Capital flight and emigration now keep falsification when they raise real support.
- custodySlack is 0 when there are no custody places.
- The hide share is now internal, as `suppressedIncidentHideShare(regionId:game:)`.
- New `SocietyService.pentReleaseIdPrefix` = `"pent:"`.

1. **Harness-tests: `NomenklaturaTests/SocietyServiceTests.swift`, case 3
   (`testPreemptedIncidentFeedsPentStockAndRemovesNoOrganizationDirectly`, about L192–215).**
   This lane no longer writes the pent +0.25·m inside `resolveIncidentEffects`, so the direct
   pent assertion fails. Replace the `XCTAssertEqual((state.pent["zone_2"] ?? 0) - pentBefore, …)` block with:
   ```swift
   // The pent +0.25·I_loc is quietPreemption's §2.4 row: it lands with the impulse.
   let pending = (state.pendingImpulses + truth(game).pendingImpulses).filter {
       $0.kind == .quietPreemption && $0.regionId == "zone_2" && abs($0.intensity - 6) < 0.01
   }
   var landed = state
   for impulse in pending { society.landImpulse(impulse, in: &landed, inputs: inputs, game: game) }
   let decayedBefore = pentBefore * (1 - BalanceConfig.societyPentDecay)
   XCTAssertEqual((landed.pent["zone_2"] ?? 0) - decayedBefore, 0.25 * 6, accuracy: 0.1,
                  "§2.10 case 3: a preempted magnitude-6 incident must add 0.25·m = 1.5 to zone_2's pent stock through its quietPreemption impulse (was \(decayedBefore), now \(landed.pent["zone_2"] ?? 0))")
   ```
   Keep the organization and `queued || appliedNow` assertions on `state` as they are.

2. **Cascade: `SocietyService+Cascade.swift`, `runCascadeRound`.**
   - The pent-release exemption is already done on the Cascade side: `CascadeSpark.undamped`,
     which keys off `CascadeBorrowed.pentReleasePrefix` = `"pent:"`. One small tidy-up remains:
     point that mirror at `SocietyService.pentReleaseIdPrefix`, so the literal lives in one place.
   - The anniversary fallback (`if let protest = anniversaryProtest, !incidents.contains…`) can
     go: `drawIncidents` now always takes the roll first, so the cascade's own call returns nil
     through the `society_anniversary_rolled` marker. The RNG stream is unchanged, because nothing
     draws between the two call sites.
   - Open question: on a Hold turn the cascade drops every spark, so an anniversary pent release
     that turn zeroes the stock and sparks nothing. If a Hold counts as a blackout here, tell this
     lane, and the release loop will also skip `game.intVariable(SocietyService.squareHoldTurnKey) == turn`.

3. **Instruments: `SocietyService+Instruments.swift`, `reportedHideShare(distortion:baron:)`.**
   Optional collapse: call `SocietyService.suppressedIncidentHideShare(regionId:game:)`. It is now
   internal and has the same formula and the same vacancy rule (0 where no first secretary is seated).
   The two copies already read the same `societyRegionalHide*` tunables, so their numbers cannot drift.

4. **Integrator: `Models/Society.swift`.**
   - `SocietyGeography.distribution(_:)` (about L408) sums `raw.values.reduce(0, +)` in Dictionary
     order, which breaks the sorted-iteration rule (an ULP-level nondeterminism). Replace it with
     `let total = zoneIds.reduce(0) { $0 + (raw[$1] ?? 0) }`.
   - P2 seam: `releasePentStock` is for the §3/§4 triggers (breach, leak, friction cut, suspension
     ending), but a release produced outside `processTurn` has no path into the cascade, the
     stability change or the cards. Before P2, either add `var pendingPentReleases: [String] = []`
     (regionIds) to `SocietyState`, which `drawIncidents` will drain after the anniversary releases,
     or require the triggers to run inside the step.
   - §2.6's `religiousRevival` card "at a faith house" for minorityUnrest needs an optional `venue`
     on `SocietyCardCandidate`, plus a design rule for when an incident is at a faith house. The
     rule is not in §2.6. Until both exist, every minorityUnrest raises `ethnicTension`.

5. **Design rulings needed. Nothing was changed for these; the §2.6 formulas are kept as written.**
   - Withdrawal, capitalFlight and emigration have censor reach "—" but run through the generic
     outcome rule. pVisible = visibility + 0.05·m, so about 15% of withdrawals come out visible: a
     spark, and organization next step. An unseen one resolves as Suppressed: credibility −0.3,
     pent +0.5·m, a local spark, the 0.1·m/5 stability term and a regimeKnows roll. That sits
     uneasily with "no instrument sees it". Fixing it needs either a fourth `IncidentOutcome` (Society.swift,
     plus the Cascade and Ledgers readers) or forcing pVisible to 0 for withdrawal. §2.6's 0.85
     visible a turn includes these types under the generic rule. *Superseded 2026-10-18: ruled and
     built in "Post-merge balance" below.*
   - Coverage column: `SocietyInputs.opening` (53/39/22/51/42/24/65) gives about 0.39 preemptions
     a turn. §2.12's column (32/27/22/33/24/25/45) gives the design's 0.28.
   - R7: the pent release and the anniversary threshold shift are also gated to turns >
     `societyAnniversaryQuietTurns`. This follows Cascade's `isAnniversaryTurn` and §4.9 ("before
     turn 5 a date does nothing"). R7's text names only the roll, the tightening and the spectacle.
   - The suppressed incident's "cell grievance +0.2·m/5" is applied to the segment's grievance ×
     d[s][r], because no per-cell grievance slot exists. Σ_r d·g stays exact, but the rise is not
     local. Accepted unless locality matters, in which case the Dynamics lane would need a decaying
     per-cell term in dev.

## Requests from ledgers

What the Ledgers lane changed in its own files (`Services/SocietyService+Ledgers.swift`,
`Config/BalanceConfig+SocietyLedgers.swift`):
- dev[r][s] is read per cell through the Dynamics lane's `storedCellDeviation(_:regionId:segment:)`
  (`state.cells[r]["<segment>.dev"]`, which `recomputeCells` writes earlier in the step). The
  `ledgerCellDeviations` stub is gone, so the regional aggregates, `ensureLedgerAnchors`,
  `instabilityTerm` and `regionalAnchorValues` all read the one stored table.
- `LedgerBorrowed` is deleted. The four stability constants are read as
  `BalanceConfig.societyRoutineUnrest` / `societyQuietRecoveryMax` / `societyIncidentStabilityCap` /
  `societySuppressedStabilityWeight`. **They are declared once, in `BalanceConfig+SocietyIncidents.swift`**
  (the Incidents lane added them this pass, §2.10's Incidents group). The Ledgers file does not
  declare them. Keep exactly that one declaration. If neither file has them at build time, add them back
  to the Incidents file (1.0, 0.5, 4, 0.1).
- The stage drain is applied in `applyStabilityChange` only: clamp(…) − `stageDrain(state.stage)`,
  landed with the incident term as one `applyCarried` write.
- A seceded region is frozen: no loyalty or effort write, no shock fold (its `lastLoyaltyWritten`
  tracks its current loyalty). This matches `RegionSecessionService`'s `guard region.status != .seceded`.
- A state seeded while the game had no regions (anchors only for the pseudo-region `zone_1`, which
  is also the capital's id) is detected once the game has other regions. The pseudo anchors are then dropped and every
  region is anchored to its current values, so the capital does not snap. `instabilityTerm` and
  `effort` treat such anchors as absent.
- NEW `regionalAggregateValues(_:regionId:game:) -> LedgerRegionalAggregates` (expressed, real,
  grievance, organization, withdrawal, mobilization: the current regional aggregates, pure).
  `regionalAnchorValues(_:regionId:game:)` is kept with the same signature for the Bootstrap.
- NEW `recordLedgerOpeningAnchor(_ state: SocietyState, game: Game)` writes sector morale's
  per-segment opening real support (`society_ledger_real0`) from a just-seeded state, replacing any
  earlier one. The first ledger step still records it if no seed did.

1. **Cascade: `SocietyService+Cascade.swift`, `updateStageAndSquare`.** Delete the drain write
   (merged tree about L336-341), so stability drains once (−1/−2/−4, not −2/−4/−8):
   ```swift
   // The stage drain, through the carry (the Ledgers lane's stability
   // change leaves this term to this lane; LANE-NOTES).
   let drain = stageDrain(stage)
   if drain > 0 {
       game.applyCarried(-drain, to: "stability", carry: &state.statCarry)
   }
   ```
   Keep `stageDrain(_:)`, because the ledger calls it. Fix the Cascade LANE-NOTES item that says the Ledgers lane must not
   subtract the drain.

2. **Bootstrap: `SocietyService+Bootstrap.swift`, `bootstrap(game:)`.** The anchors and the ledger
   must read the same dev, or every region's loyalty moves by 0.5·Σ mix·dev on turn 1 and
   SocietyServiceTests case 8 fails. In this order:
   ```swift
   // after the segment-fields loop, before the regional-anchors loop:
   let emptyCells = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0.rawValue, 0.0) })
   for zone in model.zones { state.cells[zone] = emptyCells }          // P = 0, before the dev keys
   storeCellDeviations(&state, inputs: buildInputs(game: game), game: game)
   // in the anchors loop: delete `state.cells[zone] = emptyCells` (it would wipe the .dev keys), and
   let anchors = regionalAnchorValues(state, regionId: zone, game: game)
   ```
   With that, at the seed `instabilityTerm` = (100 − L0)/3 exactly (ΔG = 0, M = 0, shock 0) and
   `effort` = L0. `openingAnchorValues` / `model.regionalAggregates` can then go, or stay for the
   calibration report only. Dynamics' `recordEconomyAnchors(game:)` should also run at the seed. Otherwise
   turn 1's `recomputeCells` measures decline against capacities that `processEconomy` already moved,
   and dev differs from the seeded dev.

3. **Integrator: the explicit opening seed and `SocietyService.state(in:)`'s lazy seed.**
   - After the seed writes the public number (`applyStat("popularSupport", …)` to
     round(expressedNat)), set `state.lastPublicWritten = game.popularSupport` before saving.
     Otherwise the first `applyPublicLedger` folds the seed's own write (50 → 57, +7) into
     `publicShock` and the number opens at about 63, not 57. In the lazy path, which does not write the stat,
     `lastPublicWritten` = the current number is right: the ledger moves it at 19f.
   - Call `recordLedgerOpeningAnchor(seeded, game: game)` right after `bootstrap(game:)` in both
     seeds, for example in `state(in:)` (SocietyService.swift about L69-71):
     ```swift
     let seeded = bootstrap(game: game)
     recordLedgerOpeningAnchor(seeded, game: game)
     save(seeded, in: game)
     ```
     That way a state re-seeded after a decode failure, or a test that edits segment fields before its first
     step, gets the right sector-morale anchor.
   - Better home, when `Models/Society.swift` is next touched: `var realSupport0: [String: Double] = [:]`
     on `SocietyState`, filled by the bootstrap (the Bootstrap lane's ready line:
     `for segment in SegmentId.allCases { state.realSupport0[segment.rawValue] = state[segment].realSupport }`).
     Then `ledgerOpeningReal(game:)` reads `state.realSupport0`, and the key, the cache and both
     record functions go. That is a Ledgers-file change once the field exists.

4. **`Services/RegionSecessionService.swift` L135.** The term is fractional once anything moves, and
   `Int(...)` truncates toward zero (−1.8 → −1). Use
   `score += Int(SocietyService.shared.instabilityTerm(regionId: region.regionId, game: game).rounded())`.
   It is the same at the seed.

5. **Instruments: `SocietyService+Instruments.swift`, `instrumentRegionalExpressed`.** Read
   `regionalAggregateValues(state, regionId: regionId, game: game).expressed`, which is
   Σ mix·(expressed − 0.5·dev) with the stored dev. Then the regional report's truth and
   `popularLoyalty` read the same figure.

6. **Decision for the user (no change made; §2.6 is kept literally).** *Superseded 2026-10-18:
   unseen exits no longer cost stability; see "Post-merge balance" below.* Every suppressed incident
   costs 0.1·m/5 stability. That includes withdrawal (visibility 0, impact 0), capital flight and
   emigration, which the Incidents lane resolves as suppressed because nobody saw them. If the ruling is
   that only censored incidents cost stability, the one-line change in `applyStabilityChange` is
   `case .suppressed: if (BalanceConfig.societyIncidentTypes[incident.type.rawValue]?.censorReach ?? 0) > 0 { suppressedSize += perFive }`.
   Those three types have censor reach 0 ("—"). Re-measure the opening's −0.07 a turn after the
   ruling.

7. **Standing `popularSupport` writers (Removals lane / integrator ruling).** A writer that adds w
   every turn settles at `publicShock` = 9·w. `checkForEconomicCrisis`'s ongoing tick and the
   sector-focus terms do this (Removals LANE-NOTES §D). The ledger folds every direct write by
   design (§2.5), so these effects have to become grievance shocks or R15 target terms at their owners
   before the P1 balance gate. They should not be excluded in the ledger.

## Requests from levers

The Levers fix pass changed only `Services/SocietyService+Levers.swift` and
`Config/BalanceConfig+SocietyLevers.swift`. The items below need other files.

1. **Core, `Services/SocietyService.swift` `processTurn`, step 1 (blocker).** Call the levers' tick
   before the queue is landed:
   ```swift
           // 1. Inputs, expired timed terms, pending impulses (§2.3, §2.4).
           tickLevers(&state, game: game)
           applyPendingImpulsesAndTerms(&state, inputs: inputs, game: game)
   ```
   It must run on the working copy `state`, not through `enqueue`, and before
   `applyPendingImpulsesAndTerms`. Without it there is no benefit watch list, no end-of-benefit cliff
   (+3), no welfare re-centering (`welfareExpectation` +5 after 8 steps at level 3 or 4), and ended
   benefits never retire. Benefit seepage and delivery also stay frozen at signing, because the tick
   rebuilds each running benefit's term every step. The two laws' one-offs and per-turn costs never
   run: the religious register (`lawList` +2), standing −4 once and −0.1 a turn, the
   `periphery_faith_law` judgment entry, reliance +1 a turn, Internal Affairs corruption +1 every
   8 turns under a strengthened assembly law, and `eliteLoyalty` −5 on loosening. The law bill
   would also fall back to the current law state. The tick draws no RNG. It writes
   `game.variables["society_levers"]` (the law states in force), the judgment ledger and stat
   carries through `applyCarried`.

2. **Resolver warm-up, `Services/StandingCommitteeMeetingService.swift` `completeMeeting`
   (~L449).** Add `_ = SocietyService.shared` beside `BureauActionRegistry.ensureRegistered()`.
   The `society` lever resolver is registered in `SocietyService.init`. Without this line, a
   reopened save whose first act is a meeting with a pending `lever:society.*` item (welfare 0/4,
   the reassessment) logs "no owner registered" and drops the item. The same line belongs in
   `TurnCoordinator.startTurn`.

3. **`Services/EconomyService.swift` `calculateSocialPrograms` (~L580-582).** Uncomment the
   `// P1-merge` line. `SocietyService.welfareCostMultiplier(game:)` exists (0.6/0.8/1/1.4/1.9).
   Today the welfare level changes grievance but costs nothing.

4. **Instruments, `Services/SocietyService+Instruments.swift`.** The assessment-request contract is
   now settled. The Levers lane writes the turn into `SocietyLeverLedger.assessmentRequestTurns`
   (`society_levers`), and the one reader is `SocietyService.assessmentRequested(turn:game:)`.
   Nothing writes `game.variables["society_assessment_request_turn"]` any more. Your private
   `InstrumentLeverLedgerView` already decodes the right field names (`year99ReassessedTurn`,
   `assessmentRequestTurns`), so requested assessments are drawn again with no change on your
   side. To retire the private view:
   - `assessmentDue`: `|| assessmentRequested(turn: turn, game: game)`.
   - `drawSurvey`: `fearFactor = surveyFearTermHalved(game: game) ? BalanceConfig.societySurveyReassessedFearFactor : 1`.
   - Delete `instrumentLeverLedgerKey`, `InstrumentLeverLedgerView` and `leverLedgerView(game:)`.

   IQ\* also has no assembly-law term. §2.9 sets it at strengthened −2, modifiedWeak +2, and
   modifiedStrong or abolished +5. Add `+ (assemblyLawEffect("iq", game: game) ?? 0)` to IQ\* in
   `updateInformationQuality`.

5. **Cascade, `Services/SocietyService+Cascade.swift` `segmentThreshold` / `cellThreshold`.**
   Nobody reads the assembly law's θ term for every segment (§2.9: strengthened +4, modifiedWeak −3,
   modifiedStrong or abolished −8). Add `theta += assemblyLawEffect("theta", game: game) ?? 0`, or
   pass it in through the inputs if the functions stay game-free. The resolver reads only
   `game.laws`, never `state(in:)`, so the bootstrap can call it safely.

6. **Incidents, `Services/SocietyService+Incidents.swift`.**
   - `preemptionChance`: add `assemblyLawEffect("preemptability", game: game) ?? 0` (+0.1
     strengthened, −0.05 modifiedWeak).
   - `incidentAssemblyFactor`: replace the switch with `assemblyLawEffect("incidentFactor", game: game) ?? 1`.
     `societyAssemblyLawEffects` now has an explicit `modifiedWeak.incidentFactor` of 1.1, so the
     result is the same as today.

   One key convention now holds for both law tables (`SocietyService.lawEffect`).
   `strengthened.*`, `default.*` and `modifiedWeak.*` each apply to that state only.
   `loosened.*` applies to modifiedStrong and abolished, and abolished reads `abolished.*` first.
   A missing key means the reader's neutral value.

7. **Dynamics, `Services/SocietyService+Dynamics.swift` (optional; no numbers change).** Build
   `dynLawGrievance` / `dynLawOrganizationMultipliers` from the Levers keys through `lawEffect`:
   `grievanceUrbanYouthWorkers`, `grievanceWorkersRetirees`, `grievanceAll`, `orgGrowth`,
   `peripheryLawTerm`, `faithOrgGrowth`. Until then, retune both copies together.

   The Levers lane sends two kinds of `restriction` impulse. Source `benefit_watch` goes to
   `benefitWatch`; source `religious_register` contains no "benefit", so it goes to `lawList`.
   Both land through the periphery file meter when they hit the periphery. A periphery benefit's
   watch list (0.3 a turn) therefore moves the victim's-file meter. Rule whether a benefit list
   counts as coercive; if not, skip `benefit_watch` in the meter.

8. **Harness tests.**
   - `NomenklaturaTests/SocietyServiceTests.swift`
     `testPortalResponsivenessSetsUpkeepAndProtestLearning`: the bill lags one turn by design
     (§8.2.3, "orders signed this turn are billed next turn"). Assert the bill is unchanged on the
     signing turn, then `step(game)` and assert +1.2.
   - `NomenklaturaTests/SimulationHarness.swift` GreedyControl (~L794): count and cover with
     `SocietyService.shared.activeBenefits(game:)` instead of the raw `levers.benefits`.
     Otherwise an ended benefit blocks a slot until the next step retires it, or forever while
     item 1 is not wired.

9. **Grid, `Views/Grid/GridSocietyLeversCard.swift` and `Services/GridOrderService.swift`.**
   - Gate DRAFT/SIGN on `SocietyService.shared.leverRefusal(move, game: game)` and show its reason.
     The card does not know about the pending-welfare-vote lock or the assessment requested this
     turn.
   - Replace "YEAR 99 · DEFERRED" with a law-class lever: `proposeYear99Reassessment(game:)`, gated
     by `year99Refusal(game:)`, 1 AP on the law path. The harness's `nextGridLever` can offer it the
     same way. Without either, the reassessment cannot be reached in P1.

10. **Bootstrap (low).** Seed `portalResponsiveness = BalanceConfig.societyPortalStart` and
    `protestLearning = BalanceConfig.societyProtestLearningStart`. The values are the same as the
    `SocietyState` defaults.

11. **Comments only.** `Config/BalanceConfig+Party.swift` L59 ("billed by EconomyService") and the
    `// P1:` comment in `Services/PartyActionService.swift` `resolveCommonCause` should say "a line
    of `SocietyService.upkeepBreakdown` (the Society share)". That is where the stipends are billed;
    no second line belongs in processEconomy.

12. **Schema, for sign-off (no change made).**
    - §8.1.1 does not list `game.variables["society_levers"]` (`SocietyLeverLedger`). When
      `Models/Society.swift` is next touched, move its fields onto `SocietyState`. They are the
      Year 99 turn, the assessment requests, the Portal and equal-hearing before-values, and the
      law states in force.
    - The reassessment's injustice −10 and real +3 and the revoked order's periphery injustice +2
      are written to the stocks between steps. They are owner-internal, clamped, with falsification
      held. A `fieldShock`-style `SocietyImpulseKind` in `Models/ControlShared.swift` would let them
      go through `enqueue`.

13. **Design rulings wanted (kept as built).**
    - The welfare cut shock is 4 per level cut, so a 2→0 vote gives +8.
    - The reassessment's real +3 goes to the three marked segments only.
    - The agenda items use `.policy`, because `.socialBudget` and `.historicalVerdict` do not exist.

## Requests from bootstrap

What the Bootstrap lane changed in its own files (`Services/SocietyService+Bootstrap.swift`,
`Config/BalanceConfig+SocietyBootstrap.swift`):
- `bootstrap(game:)` is pure: no RNG and no write to the game (no `applyStat`). Its public ledger is
  anchored on the number as it stands (`popularSupport0` = `lastPublicWritten` = `game.popularSupport`,
  `publicShock` 0), which is right for the lazy seed: the ledger moves the number at 19f.
- NEW `applyOpeningPublicNumber(_ state: inout SocietyState, game: Game, inheritedShock: Double = 0)`:
  popularSupport = clamp(round(`nationalExpressed(state)` + inheritedShock)) through `applyStat`, then
  `popularSupport0` = `lastPublicWritten` = the written number and `publicShock` = inheritedShock.
  A bare game's pseudo-region is re-anchored on the new number. For the explicit seed only.
- Only the segment equilibria are still solved in the file (`SocietyOpeningModel`, now with the step's
  org-decay floors, the clamped reveal boost, `societyCorruptionMinisterPivot`, k_fin = 1 with no board,
  and d[s][r] from `zoneShares`). Everything derived comes from its owner's function on the seeded state:
  `storeCellDeviations` (the `.dev` keys are stored at seed), `tippingPoint` / `cascadeRisk` (tipping
  point, risk and outlook), `refreshCascadeEstimate` (estimate, band, outlook estimate: the per-view
  believed gap, so nothing jumps on turn 1), `readingBandFactor` (inherited survey band) and
  `regionalAnchorValues` (E0/R0/G0 from the stored dev). The model's own tipping-point search, estimate,
  dev table and regional aggregate are deleted. `calibrationReport()` is replaced by
  `openingCalibrationReport(game:)` on the service. Portal responsiveness and protest learning are seeded
  from `societyPortalStart` / `societyProtestLearningStart` (Levers request 10). The inherited survey's
  bias note is built from `societySurveyBias`.

1. **Integrator, `Services/SocietyService.swift` (core): add the explicit seed.**
   ```swift
   /// §8.2.7's explicit opening seed for a new game, in place of the lazy
   /// `state(in:)`: the closed-form opening, the public number written once,
   /// the ledger's and the decline term's anchors, then the one save.
   func seedOpening(game: Game, inheritedShock: Double = 0) {
       var state = bootstrap(game: game)
       applyOpeningPublicNumber(&state, game: game, inheritedShock: inheritedShock)
       recordLedgerOpeningAnchor(state, game: game)
       recordEconomyAnchors(game: game)
       save(state, in: game)
   }
   ```
   `recordEconomyAnchors` (Dynamics) records each region's capacities at the seed. Without it the first
   step records them after turn 1's `processEconomy` has already moved them, and turn 1's dev differs
   from the seeded dev. In `state(in:)`'s lazy branch keep `bootstrap` + `save` and add only
   `recordLedgerOpeningAnchor(seeded, game: game)` (the Ledgers lane's request 3). Do not write the stat
   there.

2. **Integrator, `Services/GameBootstrapService.swift` `createNewGame` (~L254-257).** Replace
   `_ = SocietyService.shared.state(in: newGame)` with `SocietyService.shared.seedOpening(game: newGame)`.
   Recommended: move that call above `newGame.recordAllStatHistory()` (~L252). Then (a) growth reads
   §2.12's stated 5 (gdpHistory still has its five seeded entries; today the sixth, appended by
   `recordAllStatHistory`, makes it 3), and (b) the turn-0 sparkline records the society-written public
   number, not 50. At the design defaults this lifts national real support about +1.25. The retune in
   p1-bootstrap.md §3 was fitted at growth 3, so fit any retune after this decision, not before.

3. **Decision for the user: the faction's opening popularSupport modifier.** `applyFactionModifiers`
   (~L73) writes popularSupport before the seed (princelings −10, regional +15), and the seed then
   overwrites it with round(expressedNat). That is §8.2.7's literal "popularSupport = 57", and it is the
   behaviour with `inheritedShock` 0. To keep the modifier and let it fade 10% a turn through §2.5's
   ledger, call `seedOpening(game: newGame, inheritedShock: Double(newGame.popularSupport - config.startingStats.popularSupport))`.
   The third option is to drop popularSupport from the faction tables in the content pass.

4. **Contracts this file now calls (owners: keep the signatures, and never call `state(in:)` inside
   them, or the lazy seed recurses).** Dynamics: `storeCellDeviations(_:inputs:game:)`,
   `storedCellDeviation(_:regionId:segment:)`, `zoneShares(of:zones:)`, `liveTimedTerm(for:in:turn:)`.
   Cascade: `tippingPoint(_:inputs:game:)`, `cascadeRisk(_:inputs:game:)`,
   `refreshCascadeEstimate(_:inputs:game:)`, `segmentThreshold(_:inputs:segment:shifts:)`,
   `liveThresholdShifts(_:game:)`, `surpriseFactor(_:)`. Instruments: `readingBandFactor(_:)`. Ledgers:
   `regionalAnchorValues(_:regionId:game:)`. Core: `nationalExpressed`, `nationalGap`, `weighted`.

5. **Cascade (optional, no numbers change).** Make `outlookState(_:inputs:game:)` internal. The
   bootstrap's `openingOutlookState` mirrors it term for term (coverage from the inputs, credit and live
   timed fear, the state's memory floors) only because it is private. Once it is internal, replace the
   body of `openingOutlookState` with `outlookState(base, inputs: inputs, game: game)`.

6. **Dynamics (optional, no numbers change).** Make `dynStressIndices(game:welfareLevel:welfareExpectation:)`,
   `dynCorruptionIndices(game:)`, `dynMassOrganization(game:)`, `dynLawGrievance(game:)` and
   `dynLawOrganizationMultipliers(game:)` internal. `SocietyOpeningModel` then reads them in place of its
   parity copies (`stressIndices`, `financeSkim`, `governorCorruption`, `ministerCorruption`,
   `campaignFactor`, `massOrganization`, `lawTerms`). The copies were checked term for term against the
   merged Dynamics file this pass: the same tunables, keys, clamps and fallbacks. Retune either side
   only with the other until then.

7. **Decisions still open (no change made in this lane).**
   - Opening calibration: at the design defaults the opening is real 39.6, expressed 48.4, risk 98.8 and
     public number 48 (organization decay 0.028 clamps org at 100; the falsification coverage factor halves
     the gap). The verified retune is in p1-bootstrap.md §3 (Dynamics tunables). Under it, the harness's hard
     ±5 bound still fails for periphery expressed (45.2 vs 39.7).
   - The growth term has no equilibrium. The bootstrap solves at the current growth index, but the seeded
     gdpHistory ramp ages out within two turns of a flat economy (growth 3 → 2 → 0), so national g* rises
     about 1.9. Either seed a sustained ramp (economy owner) or read §2.12's growth relief as a level
     (Dynamics). The step-only SocietyServiceTests do not see it, because they never run `processEconomy`.

8. **Superseded (do not act on).** p1-bootstrap.md §4 (swap `openingAnchorValues` onto the Ledgers lane)
   and §5.1 (`realSupport0`, `industrialCapacity0`, `agriculturalOutput0` on `SocietyState`) are done or
   replaced: the anchors call `regionalAnchorValues`, sector morale's anchor is the Ledgers lane's
   `society_ledger_real0`, and the decline anchors are Dynamics' `society_economy_anchors`. §5.4
   (`CascadeBorrowed.thresholdBase`) was done at the consolidation.

## Requests from instruments

What the Instruments lane changed in its own files (`Services/SocietyService+Instruments.swift`,
`Config/BalanceConfig+SocietyInstruments.swift`), so the requests below make sense:
- Requested assessments are drawn again: `assessmentDue` reads the Levers lane's
  `assessmentRequested(turn:game:)`, and the survey's Year 99 fear halving reads
  `surveyFearTermHalved(game:)`. The private `InstrumentLeverLedgerView` and its key are gone.
- One Data Administration bias: NEW `dataAdministrationShading(inputs:game:)` = ambition/20 while
  the Director is seated + `inputs.assessmentBias` (§3.4's reliance/10). The readings (threat side
  up, real support down) and IQ\*'s −0.5·|bias| both use it, so the Director's reliance now bends
  his readings. IQ\* takes it share-weighted with the periphery's extremism counts.
- IQ\* has the assembly law's standing term (`assemblyLawEffect("iq", game:)`: −2 / +2 / +5).
  The religious law's Portal σ and extremism bias come from `religiousLawEffect(_:game:)`.
- Information shocks land at their full size. Dynamics still lands every one-off IQ effect on
  `state.informationQuality` in step 1, and only there. `updateInformationQuality` now takes the
  quarter drift from the stock the step started with, read from the saved state, which the step
  does not overwrite before its one save. So IQ' = IQ₀ + (IQ\* − IQ₀)/4 + Σ one-offs (§2.8), not
  0.75 of each shock. This is the same "saved state = pre-step" rule the Ledgers lane's
  `recordOpeningRealIfNeeded` relies on.
- `updateInformationQuality(_:incidents:inputs:game:)` and `drawReadings(_:incidents:inputs:game:)`
  take the turn's incidents as a defaulted parameter, so the core still compiles unchanged.
  The preemption term counts this turn's `.preempted` incidents. Without the argument it counts
  last turn's from `state.incidents`: one fixed turn late, never `max()`, so no turn is counted twice.
- Regional reports read Ledgers' `regionalAggregateValues(_:regionId:game:).expressed` (with the
  stored dev). The note words Incidents' `suppressedIncidentHideShare(regionId:game:)` (the private
  copy is gone) and carries the turn's incident count (visible incidents plus known suppressed
  ones, "resolved"; preempted ones are not the governor's to report).
- `drawReadings` ends with the Cascade lane's `refreshCascadeEstimate(&state, inputs:game:)`
  (Cascade request 8), so the risk estimate shown with the readings reads this step's survey and
  assessment. It is pure and draws no RNG.
- `estimate(.cascadeRisk / .tippingPoint)` returns nil while the estimate and band are both 0, and
  carries the turn of the step that last refreshed it, not `game.turnNumber`. The tipping point
  inverts the risk with `societyTippingReference` and says "or more" when it saturates.
  NEW in-step overload `estimate(_:segment:regionId:state:turn:)` reads a working copy.
- The window convention is now one: "the last N turns" is this turn and the N − 1 before it
  (turn − t < N). The survey repeat penalty therefore counts other surveys in the 7 turns before
  this one. A survey every 8 turns (GreedyControl) no longer pays +1.5 σ; every 4 turns still does.
  The note's "in two years dulls" is now derived from the tunable, with correct agreement.

1. **Core, `Services/SocietyService.swift` `processTurn`, step 6.** Pass the turn's incidents:
   ```swift
           // 6. What the regime learns (§2.8).
           updateInformationQuality(&state, incidents: incidents, inputs: inputs, game: game)
           drawReadings(&state, incidents: incidents, inputs: inputs, game: game)
   ```
   Without it, the preemption term stays one turn late and the regional reports omit the counts.
   Do not also add `refreshCascadeEstimate` after `drawReadings`, because `drawReadings` already
   calls it (a second call is harmless but redundant). Do not append the turn's incidents to
   `state.incidents` before step 6 for this lane's sake. Keep the step's single save at the end:
   a save between step 1 and step 6 would make the IQ drift start from the shocked stock again.

2. **Dynamics: `Services/SocietyService+Dynamics.swift`.** No functional change, and no second
   shock correction (no `iqShockThisStep` field). Optional tidy-up: `dynamicsIQRange` →
   `clampInformationQuality(_:)`.

3. **Cascade: `Services/SocietyService+Cascade.swift` `estimatedViews`.**
   - The pre-reading fallback `real = truth.realSupport - inputs.assessmentBias` → `real =
     truth.realSupport - dataAdministrationShading(inputs: inputs, game: game)`. The regime's view
     before any assessment then carries the same Director bias as his readings.
   - Survey validity: replace `survey.turn > 0, turn - survey.turn <= BalanceConfig.societyCascadeSurveyValidTurns`
     with `isSurveyValid(survey, turn: turn)` and delete `societyCascadeSurveyValidTurns`. It is the
     same rule today, but this way it has one definition. (This lane's old LANE-NOTES item 6, "estimatedViews tests
     `survey.turn == turn`", was wrong and is withdrawn.)

4. **Grid: `Views/Grid/GridReadings.swift`** (reading-turn convention). Readings drawn in the step
   of turn N carry turn N and are first shown at turn N + 1, because `turnNumber` advances after the
   pipeline (`TurnCoordinator.swift` L382). The worked example (§2.11) labels them the same way.
   `estimate()`, `isSurveyValid` and Cascade all use this convention. (While this was written, the
   Grid lane's working copy moved `isStale` onto `isSurveyValid` and ages onto `latestStepTurn` = turn − 1,
   which settles the first three bullets. Check the last two.) The Grid as merged did not:
   - `isStale`: `reading.instrument == .survey && !service.isSurveyValid(reading, turn: turn)`.
   - `best()` fallback: `candidates.first(where: { service.isSurveyValid($0, turn: turn) })`.
   - `age(of:)`: `max(0, turn - band.turn - 1)`. As it stands, every fresh reading, and the risk
     estimate, reads "1 turn old", and the briefing that first shows a survey labels it stale while
     `estimate` uses it as valid.
   - Source chip for coverage and `restricted`: `estimate` returns them exact (halfWidth 0), but
     `SocietyInstrument` has no own-records case, so the source is `.dataAdministration` and the chip
     says DATA ADMIN. In `best(_:segment:regionId:)`, map `field == .coverage || field == .restricted`
     to `.ownLists`. The alternative is a `case ownRecords` in `SocietyInstrument` (`Models/Society.swift`),
     which this lane would then return, but that touches every exhaustive switch over it.
   - L360's literal `0.4 + 1.2 * (1 - state.informationQuality / 100)` → `service.readingBandFactor(state)`.

5. **Incidents / Ledgers / Levers:** their requests to this lane are done (hide share, regional
   expressed, assessment request, fear halving, assembly-law IQ). Keep these internal with their
   current signatures, because this file calls them: `suppressedIncidentHideShare(regionId:game:)`,
   `regionalAggregateValues(_:regionId:game:)`, `assessmentRequested(turn:game:)`,
   `surveyFearTermHalved(game:)`, `assemblyLawEffect(_:game:)`, `religiousLawEffect(_:game:)`,
   `refreshCascadeEstimate(_:inputs:game:)` and `SocietyService.assessmentOrgBandUntilKey`.

6. **Calibration (integrator decision; nothing retuned here).** With one Data Administration bias,
   the opening IQ\* is 55 + 23.6 − 18.7 − 5.7 − 3.4 − 0.5 × (70/20 + 2) − 0.08 ≈ 48.0. The opening
   Director has ambition 70, and the old IQ\* charged §3's +2 alone, so it was ≈ 49.8. §2.8's
   arithmetic writes −1.5 for this term, which implies a bias of 3. The stock opens at 50 (Bootstrap)
   and drifts about 0.5 a turn toward 48 under frozen inputs, so the band factor goes 1.00 → 1.02. If
   "≈ 50" is a target, retune `societyIQBase` (57 gives ≈ 50) or the ambition divisor.

7. **Bootstrap (optional, unchanged).** Until turn 4's free assessment, `estimate(.fear / .organization)`
   is nil. Cascade then falls back to the truth for those two fields. Seeding one inherited Data
   Administration assessment dated turn 0 (truth + `dataAdministrationShading`, band
   `assessmentHalfWidth` × 1.5) would close that gap.

8. **Superseded items in `docs/plans/lanes/p1-instruments.md`** (this lane cannot edit it):
   items 3 and 4 (private ledger view) are replaced by the Levers accessors; item 6 is withdrawn
   (see 3 above); item 7's private `reportedHideShare` is gone; item 8 is replaced by request 1. In
   the Tunables table, Bootstrap's duplicates were already removed at 7ba009e.

## Requests from harness-tests

What the harness-tests lane changed in its own files (`NomenklaturaTests/SimulationHarness.swift`,
`SimulationBalanceTests.swift`, `SocietyServiceTests.swift`, `PipelineIntegrationTests.swift`,
`BootstrapCalibrationTests.swift`), so the requests below make sense:
- The society hook now signs through `GridOrderService.sign(_ move: SocietyMove, game:)` (Grid points
  first); the harness no longer takes a general DP itself. `SimulationTurnLedger.charging` snapshots
  `GridOrderService.gridPoints(in:)` and books `gridDP` per hook; the loop guard and GreedyControl's
  guard read `availablePoints(in:)`. Ledger labels are stable (`society: benefit(youth)`, not the
  module-qualified `String(describing:)`).
- The Grid hook now lists `GridOrderService.availableLevers(game:)` minus `.agencyOrder` (those are
  `nextSocietyMove`'s) and plays the pick through `perform(_:game:)`, booked under "grid". Every
  strategy still returns nil there, so no window moves.
- GreedyControl reads the card's Force odds (`SocietyService.squareForceOdds(_:game:)`) and counts
  benefits with `activeBenefits(game:)`. `SocietyTruth.nationalParticipation` / `mobilization` now
  take `game:` and delegate to the Cascade lane's `nationalParticipation(_:game:)` /
  `regionMobilization(_:regionId:game:)`.
- SocietyServiceTests: case 3 checks that `resolveIncidentEffects` adds no pent for a preempted
  incident and that landing its one queued `quietPreemption` (`landImpulse`) adds 0.25·m once; case 10
  is split into the clock case (two held uprising steps, the third writes `end_kind`, no card required)
  and the defaults case (Hold, Hold, a dip to the mass stage, then a card whose default is Concede);
  the Portal bill is checked a turn late (§8.2.3); the food case marks the harvest-failure crisis as
  under way. New cases pin the P1 rulings: a visible incident's organization bump comes once, from the
  next step's `updateOrganization`; the stage drain is charged once (spreading, no incidents: −0.5 a
  step); an `informationShock` lands once (−10 leaves IQ 7.5 below a same-seed control); every cell
  reader (Incidents' `incidentCellGrievances`, Cascade's `cellDissent`, Ledgers'
  `regionalAnchorValues`) takes dev from `cells[r]["<segment>.dev"]`; Portal r = 3 raises IQ (the band).
- BootstrapCalibrationTests: NEW `testBootstrapWritesNoGameStat` pins the ruling that
  `bootstrap(game:)` writes no game stat. PipelineIntegrationTests' food case marks the crisis too.
- SimulationBalanceTests: the `societyLive` guard (always true) is gone; target 4's asserts run
  unconditionally and the test checks that the society step ran every turn (≥ 12 `realHistory`
  entries at the end of turn 12). No bound changed.
- Every suite releases its SwiftData containers in `tearDown() async throws`.

1. **Removals / integrator: `Services/EconomyService.swift`, `checkForEconomicCrisis` (the effects
   loop, about L2269).** The *ongoing* tick re-applies each crisis's popularSupport term ÷
   `crisisOngoingTickDivisor` every turn the condition holds (harvest failure −5 a turn while food is
   ≤ 30). That is a condition reaching the public number a second time (8.2.5 rule 1; the Removals
   lane's note 1). Keep the onset write (an event, a fading shock through the public ledger) and drop
   only the ongoing popularSupport term:
   ```swift
   } else {
       guard stat != triggerStat else { continue }
       // 8.2.5 rule 1: a condition that persists reaches popularSupport only
       // through society (grievance → real → expressed).
       guard stat != "popularSupport" else { continue }
       let reduced = Int((Double(change) / BalanceConfig.crisisOngoingTickDivisor).rounded())
   ```
   Both food cases (SocietyServiceTests case 7, PipelineIntegrationTests rule 1) pre-set
   `economic_crisis_active_harvestFailure = 1` so they measure the condition, not the onset; they fail
   on the −5 tick until this lands.

2. **Bootstrap / integrator: `Services/SocietyService+Bootstrap.swift`, `bootstrap(game:)` (about
   L89-98).** Per the ruling, delete the `game.applyStat("popularSupport", change: publicChange)` write
   and anchor on the solved number instead (`state.popularSupport0 = publicNumber`,
   `state.lastPublicWritten = publicNumber`); the new explicit opening seed in `createNewGame` writes
   `game.popularSupport` to it. `BootstrapCalibrationTests.testBootstrapWritesNoGameStat` fails until
   then; `testThePublicNumberOpensAtFiftySeven` (57 after `createNewGame`, equal to
   `lastPublicWritten` and `popularSupport0`) checks the seed.

3. **Integrator (calibration ruling).** BootstrapCalibrationTests' national rows (real 42.9 ± 0.5,
   expressed 57.1 ± 0.5, risk 35 ± 2, popularSupport 57) are §8.5's binding figures and stay hard. At
   §2.3's defaults they fail (the Bootstrap lane's report: 39.6 / 48.4 / 98.8 / 48); the Bootstrap
   lane's §3 retune (`societyOrgDecay` 0.157, `societyFalsificationCoverageBase` 1.0, re-fitted
   `societyStructuralBase`) passes them. Rule on the retune, or tell this lane to make those rows soft.

4. **Every lane: keep these internal, with these signatures** (the tests and the harness call them):
   Grid `GridOrderService.sign(_ move: SocietyMove, game:) -> Bool`, `availablePoints(in:)`,
   `gridPoints(in:)`, `availableLevers(game:) -> [GridLever]`, `perform(_:game:) -> Bool`;
   Cascade `squareForceOdds(_:game:)`, `nationalParticipation(_:game:)`,
   `regionMobilization(_:regionId:game:)`, `cellDissent(_:regionId:segment:)`, `runCascadeRound`,
   `updateStageAndSquare`; Incidents `incidentCellGrievances(_:zones:)`, `resolveIncidentEffects`;
   Ledgers `regionalAnchorValues(_:regionId:game:)`, `applyStabilityChange`, `instabilityTerm`,
   `effort`; Dynamics `landImpulse(_:in:inputs:game:)`, `updateOrganization`, `recomputeCells`;
   Levers `activeBenefits(game:)`, `upkeepBreakdown(game:)`, `apply`; Bootstrap `bootstrap(game:)`.

5. **Integrator: `NomenklaturaTests/DeterminismTests.swift`** (not this lane's file). §8.5 extends it:
   the same seed gives identical six keys after 40 turns of GreedyControl. Suggested case:
   ```swift
   func testGreedyControlIsDeterministicOverFortyTurns() async throws {
       var keys: [[String?]] = []
       for _ in 0..<2 {
           var final: [String?] = []
           _ = try await SimulationRunner().run(seed: 11, strategy: GreedyControlStrategy(), maxTurns: 40,
               observe: { game in
                   final = ["society_state", "rng_seed", "grid_directive_points", "nomenklatura_board",
                            "society_levers", "end_kind"].map { game.variables[$0] }
               })
           keys.append(final)
       }
       XCTAssertEqual(keys[0], keys[1], "8.2.7: same seed, same GreedyControl run")
   }
   ```
   (Swap in §8.5's six keys once P2–P5 add theirs.)

6. **Integrator (ratify).** PipelineIntegrationTests' R6 case compares the economy bracket's path
   (55 + cumulative `last_economy_treasury_delta`: 56, 57, 58, 59, 61, measured at 860ee3e) rather
   than the raw treasury (56, 58, 21, 19, 26, with a −37 non-economy event that society's draws move).
   The levy and the bill are both inside the bracket. It is P2's to green (the levy lands with 2c″).

7. **Integrator: `Models/Society.swift`** — same as the Incidents lane's item 4
   (`SocietyGeography.distribution` sums in Dictionary order); the Cascade lane's `CascadeGeography`
   already sums in `zones` order.

## Requests from cascade

What the Cascade lane changed in its own files (`Services/SocietyService+Cascade.swift`,
`Config/BalanceConfig+SocietyCascade.swift`), so the requests below make sense:
- **Stage drain:** no longer applied here. `updateStageAndSquare` writes only `state.stage`, and the
  Ledgers lane's `applyStabilityChange` subtracts `stageDrain(state.stage)` once. `stageDrain(_:)`
  and `societyStageDrains` stay where they are.
- **Cells:** the `"<segment>.D"` dissent-pool key is no longer written. The round removes it from
  old states, so a cell row holds only P and the Dynamics lane's `.dev`. dev is read only through
  the Dynamics lane's `storedCellDeviation(_:regionId:segment:)`; `cellDeviation(_:regionId:segment:)`
  just forwards to it. `cellDissentSuffix` and `cellDeviationSuffix` are deleted.
- **Anniversary:** the cascade's own `rollAnniversaryProtest` call and the spark fallback are removed
  from `runCascadeRound`. The Incidents lane's `drawIncidents` is now the only caller, and the
  protest reaches the round among the incidents. The RNG stream is unchanged, because the cascade's
  call already returned nil through the marker.
- **Pent releases:** sparks whose id starts with `SocietyService.pentReleaseIdPrefix` (the Incidents
  lane's constant, which replaces the old private mirror) are undamped. Their remote k is 0.3 with
  no c (×2 from zone_1), and they take no breakthrough factor.
- **The Square's anniversaries:** `society_square_anniversary_turn` now holds a comma-separated
  list of the turns the Square was cleared. A single turn still reads as a one-entry list. Each
  clearing's quarter is a date, read by `squareClearingTurns(game:)`, `isSquareAnniversary` and
  `isAnniversaryTurn(game:)`.
- **The assembly law's θ:** the term (+4 strengthened, −3 modifiedWeak, −8 loosened; 0 at the
  default) enters `liveThresholdShifts` through the Levers lane's `assemblyLawEffect("theta", game:)`.
  That was Levers request 5. The round, X* and the estimate all read it.
- **The estimate's real-support order now follows the Instruments lane's `estimate(.realSupport, …)`:**
  a survey that passes `isSurveyValid`, else the latest Data Administration reading, else the latest
  survey however stale (Year 103 included), else truth − assessmentBias (only in a bare game with no
  readings). Among readings of one turn, the one drawn last counts. `societyCascadeSurveyValidTurns`
  is deleted.
- **Pure helpers:**
  - NEW `refreshCascadeMeasures(_:inputs:game:)`: true X*, risk and outlook, plus the estimate. It
    writes nothing to the game and draws no RNG.
  - NEW `isSquareEnding(_:)`, `isSquareHoldActive(game:)`, `stagedSquareForceOdds(game:)` and
    `shownSquareForceOdds(game:)`.
  - `regionTippingPoint(regionId:game:estimated:)` defaults to the estimate. `estimated: false` gives
    the truth, for tests and the epilogue.
- **The Square:**
  - The guards check only the two Square end kinds. Another system's `end_kind` (P2's
    `guardian_detention`, which an heir survives) no longer closes the Square.
  - The Force roll uses the odds the card printed, `society_square_force_odds`, which is cleared
    once the card is answered or removed.
  - Concede ranks its two recipients by people out (share·P_s), not by the share of each segment
    that is out.
  - `applySquareResponse` saves its state first, then enqueues its impulses and calls
    `ControlHooks`, `JudgmentLedger` and `stageRemoval`.
  - The step on which the clock runs out still queues the card, as on every uprising step. After
    Hold, Hold its default is Concede (§2.10 case 10), and it writes `end_kind`. Once that key is
    set, no answer lands.
- `societyBeliefDrift` is renamed `societySurpriseBeliefDrift` (§2.10's name). Only this lane read it.
- `CascadeGeography` sums d[s][r] over the sorted zones, not in Dictionary order.

1. **Core, `Services/DynamicEventResponseService.swift` `apply`, the control-route case (~L222). Blocker.**
   A saved queue can hold a `society:square_*` card that the Desk pops before any society step of
   this launch. While the route is unregistered, `dispatch` logs the response and drops it, so the
   card is used up with no answer and the clock keeps running. Make the dispatch site register the
   owner itself:
   ```swift
   case .society?, .surveillance?, .firm?, .abroad?, .thoughtWork?:
       if case .society? = route { SocietyService.ensureRouteRegistered() }
       if let route {
           ControlRouteHandlers.dispatch(route, response: response, game: game)
       }
   ```
   As belt and braces, also add `Self.ensureRouteRegistered()` to `SocietyService`'s `private init()`
   (`Services/SocietyService.swift` ~L40, after the `LeverOwnerRegistry.register` line), and add
   `SocietyService.ensureRouteRegistered()` beside `BureauActionRegistry.ensureRegistered()` in
   `GameBootstrapService.createNewGame` (~L32) and `TurnCoordinator.startTurn` (~L45). The call
   is static and idempotent.

2. **Core, `Services/SocietyService.swift`.**
   - (a) **§8.2.3 active-copy guard.** Expose the step flag:
     ```swift
     /// True while `processTurn` runs (§8.2.3's active copy is open).
     var isStepActive: Bool { activeState != nil }
     ```
     Then add this line to `SocietyService+Cascade.swift` `applySquareResponse`, directly after
     `var state = self.state(in: game)`:
     ```swift
     guard !isStepActive else { return false }   // §8.2.3: the step's one save would discard this answer
     ```
     This lane cannot add the guard until the accessor exists. No path calls the Square
     mid-step today, so this is protection, not a live bug. Impulses already go through `enqueue`,
     which honours the active copy.
   - (b) **Refresh the risk estimate after the readings.** In `processTurn`, step 6, right after
     `drawReadings(&state, inputs: inputs, game: game)`:
     ```swift
     refreshCascadeEstimate(&state, inputs: inputs, game: game)   // a survey drawn this step counts (isSurveyValid)
     ```
     Without it, the briefing shows a new survey while the risk estimate stored with it was built
     without that survey. The call is pure in the state and draws no RNG.

3. **Bootstrap, `Services/SocietyService+Bootstrap.swift` `bootstrap(game:)`.** The opening state
   stores a tipping point, risk, outlook and estimate from Bootstrap's own static copies. Its
   estimate keeps the true σ and shifts real support by ±assessmentHalfWidth. That is the flat band
   this lane fixed, and it ignores the Year 103 survey that the turn-1 estimate reads, so
   `cascadeRiskEstimate`, its band and `cascadeOutlookEstimate` jump on turn 1. As the last write to
   the state (after the cells, `storeCellDeviations` and the inherited survey in `readings` are
   seeded), call:
   ```swift
   refreshCascadeMeasures(&state, inputs: inputs, game: game)
   ```
   This sets `tippingPoint`, `cascadeRisk`, `cascadeOutlook`, `cascadeRiskEstimate`,
   `cascadeRiskBand` and `cascadeOutlookEstimate`. It writes nothing to the game, draws no RNG and
   never calls `state(in:)`. The static `tippingPoints` / `risk` / `projectWithoutFear` copies can
   stay for `calibrationReport`, since the true values come out the same (13.0 / 35 / 49).

4. **Incidents, `Services/SocietyService+Incidents.swift`. This answers its open question on the Hold.**
   Yes: treat a Hold turn as a blackout for the pent release. The night is a connectivity blackout
   (§2.7, "no new sparks"), so a release that turn would zero the stock and spark nothing. Keep the
   stock instead:
   ```swift
   if isAnniversaryTurn(game: game) && !isSquareHoldActive(game: game) {
   ```
   The Hold's end is then "a connectivity suspension ending", one of §2.6's P2/P3 release triggers.
   Read `isSquareHoldActive(game:)`, not the key.

5. **Harness, `NomenklaturaTests/SimulationHarness.swift` `GreedyControl.squareForceOdds(game:)` (~L827).**
   Read the figure the card printed, which is the figure the roll uses:
   ```swift
   static func squareForceOdds(game: Game) -> Int {
       SocietyService.shared.shownSquareForceOdds(game: game)
   }
   ```
   Note for GreedyControl's "else Concede": Concede now goes through only when
   `VoteProjection.projectedPassed == true` (item 8). With an uncertain committee it becomes Hold, or
   Force when no hold remains.

6. **Models, `Models/Society.swift`.**
   - `SocietyGeography.distribution(_:)` (~L408): sum in sorted order,
     `let total = zoneIds.reduce(0.0) { $0 + (raw[$1] ?? 0) }`. This is the same request as
     Incidents 4. The Cascade copy is already fixed.
   - Next time the schema is touched, fold this lane's `game.variables` keys into `SocietyState`
     (spine 0.7): `society_square_hold_turn`, `society_square_anniversary_turn` (the clearings
     list), `society_square_force_odds`, `society_anniversary_rolled` and
     `society_assessment_org_band_until`. The Instruments lane reads the last of these.

7. **Military-Political (P2), `Config/BalanceConfig+Military.swift` and `garrison_rotation`.** Write
   `game.variables["garrison_rotated_until"]` = turn + 8 and `"garrison_rotation_halved"` = 1 or 0
   (`SocietyService.garrisonRotatedUntilKey` / `garrisonRotationHalvedKey`). If the design's
   `milGarrisonSquareReliance` is declared there, alias this lane's one declaration rather than
   adding a second one:
   `static var milGarrisonSquareReliance: Double { get { societySquareForceGarrisonReliance } set { societySquareForceGarrisonReliance = newValue } }`.

8. **Rulings taken here (for sign-off; the formulas are otherwise as §2.7 writes them).**
   - **The Concede elite cost is −8 in total**, from §2.7's four-costs line and §2.10's "elite 8".
     The concession impulse's own −I/6 (§2.4, the Dynamics row) is part of that total. The answer
     applies 8 − 15/6 = 5.5 through `statCarry`, and the impulse lands the other 2.5 next step. It
     was −10.5.
   - **The Concede majority is `projectedPassed == true`:** likely-for > likely-against + uncertain,
     with the Chairman voting for. §2.7's "if the projection has no majority" covers a vote that the
     uncertain members could still swing. It was likelyFor > likelyAgainst.
   - **The clock-out step queues the Square card** (§2.7, "re-queued at the end of every step that
     ends in the uprising stage") and writes `end_kind` in the same step. That is the only way §2.10
     case 10's Hold, Hold, Concede and "a third uprising turn writes end_kind" can both hold with
     `societyTurnsToCollapse` 3. The card's answer is a no-op, and its overlay gives way to the
     fall's.
   - **The estimate reads injustice and the cells' dev from the truth.** Injustice is the stock of
     the regime's own acts, and no instrument reads a single cell. The surprise factor's gap belief
     is displaced by the regime's own error in national real support. Fear and organization fall
     back to the truth until the turn-4 assessment. Instruments' request to Bootstrap (an inherited
     Data Administration assessment dated turn 0) would remove that last truth fallback.
   - *Superseded 2026-10-18 (see "Post-merge balance" below): the protest now takes §2.6's
     preemption and visibility rolls.* **The anniversary protest stays `.visible`** with `regimeKnows` true (§2.7: "a roll … brings a
     youth protest"). It skips pCatch. The Incidents lane marks it `.suppressed` under a capital
     blackout.
   - **`societyAnniversaryQuietTurns` and `societySquareForceGarrisonReliance` keep their names**, as
     the consolidation pass decided.

9. **p1-cascade.md is out of date**, and this lane may not edit it: items 3 (the anniversary), 4 (`.D`,
   dev), 5 (the drain) and 8 (the refresh) are superseded by the notes above. Item 5 is now the
   reverse: the Ledgers lane applies the drain, and Cascade does not.

## Requests from removals

Changes this pass made in the removals lane's own files, so the other lanes
know the contracts: the four condition crises (shortage, hyperinflation,
harvestFailure, laborUnrest) no longer write `popularSupport` at onset or on
the ongoing tick (§8.2.5 rule 1); a starved agriculture sector sends nothing
(the food index carries it); step 2c″ now charges bill − Stability levy +
capital flight through one carry, plus the welfare level's cost
(`base × (welfareCostMultiplier − 1)`) through `society_welfare_carry`;
`EconomicReport` gains `stabilityLevy` (income) and books "Capital flight" as
a negative revenue line; `auditRegion` reveals the region's hidden suppressed
incidents (§2.8); martial law sends one impulse per society step from
imposition to the last martial turn; infiltrate's `quietPreemption` is gated
on success; investigate/crackdown send impulses only on a society-raised
card; `RegionSecessionService.cardType(for:)` reads `societyIncidentTypes`'
`card` column; §2.4's intensities are one table,
`BalanceConfig.societyExistingActionImpulses`, with the old scalar names kept
as read-only views (GridOrderService still reads `societyTroopIntensities` and
`societyMartialLawIntensity` unchanged).

1. **GameBootstrapService.createNewGame (Bootstrap / integrator's
   seedOpening): fix S₀ at the opening.** Right after
   `_ = SocietyService.shared.state(in: newGame)` (GameBootstrapService.swift
   :257) and before `EconomyService.shared.snapshotEconomicReport(game: newGame)`
   (:275), add:
   ```swift
   // Ruling R6: the inherited Stability levy pays the opening bill (S₀).
   EconomyService.shared.seedInheritedFunding(game: newGame)
   ```
   2c″ seeds it lazily on its first run if this is missing, from the same
   bill. That is exact as long as `upkeepBreakdown` bills last turn's saved
   state (§8.2.3); if it reads the live state (the open Portal-test finding),
   an order signed on turn 1 would otherwise be folded into S₀ and paid by
   the levy forever. It writes only `game.variables["control_inherited_funding"]`,
   no game stat. P2: `SurveillanceService.inheritedFunding` replaces the key.

2. **Dynamics / ControlShared owner: the martyr's "injustice +4" (§2.4).**
   No impulse kind adds injustice alone, so `ShowTrialService` still sends
   `mobilizingNews` I 4 (source `show_trial_martyr`) on urbanMiddle and
   youth. For §2.4's exact effect: add `case injusticeShock` to
   `SocietyImpulseKind` (Models/ControlShared.swift) and
   `"injusticeShock": ["injustice": 1.0]` to `societyImpulseEffects`
   (BalanceConfig+SocietyDynamics.swift). Then, in ShowTrialService.swift's
   martyr block, the one change is `kind: .mobilizingNews` →
   `kind: .injusticeShock` (keep `visible: true`, the weights and the
   source); the removals lane can make it once the case exists.

3. **Instruments / Dynamics: IQ −0.3 for a crisis infiltration.** IQ*'s
   −0.3 per preemption counts this turn's `.preempted` incidents only. A
   successful infiltrate answer sends `quietPreemption` I 10 (source
   `crisis_infiltrate`), whose §2.4 row also carries "IQ −0.3", but nothing
   applies it. Either count `quietPreemption` impulses landed this step
   whose source does not start with `incident` in the same IQ* term, or have
   Dynamics land −0.3 per such impulse. Not double counted today; simply
   missing.

4. **Ledgers / Bootstrap / integrator ruling: the opening public drift from
   the default sector focuses.** §1's control-focus table keeps a focus's
   `popularSupport` terms as "inherited" direct shocks through the public
   ledger, so `applySectorToNationalEconomy` keeps writing them every turn.
   A standing w a turn settles at a publicShock of 9·w. At the opening the
   default focuses (collectives −2 always; consumer_goods and housing +1 at
   output 50–69, +3 at ≥ 70) net about −1 a turn, so with nothing happening
   the public number drifts from 57 toward ≈ 48 over ~20 turns (it recovers
   as output passes 70). Options: accept it as the inherited policies' cost;
   or anchor it (fold the opening focus set's standing terms into the
   bootstrap so they read 0 at Year 104); or rebalance the default focuses.
   No change made in EconomyService pending the ruling.

5. **Incidents lane: religiousRevival.** `cardType(for:)` reads the
   `card` column of `societyIncidentTypes`, so every minorityUnrest raises
   `ethnicTension`. For §2.6's "religiousRevival at a faith house", add an
   optional `card: String?` (or `venue`) to `SocietyCardCandidate`
   (Models/Society.swift) and set it in `collectCardCandidates`; the
   removals lane will then read `candidate.card.flatMap(RegionEventType.init(rawValue:)) ?? Self.cardType(for: candidate.type)`
   in `generateRegionalEvents` (one line).

6. **BalanceConfig owner.** `BalanceConfig.martyrPopularSupportPenalty`
   (BalanceConfig.swift:1046) is unread; delete when the frozen file opens.

7. **Harness / balance re-baseline.** Moves every seed's trajectory once,
   with §8.4's planned re-baseline: the sorted-regionId loops in
   `RegionSecessionService.processTurn`/`generateRegionalEvents`; the
   removed crisis `popularSupport` writes; the dropped starved-agriculture
   shock; the welfare level's live cost; the levy; martial law's per-turn
   impulse timing. `EconomyVerificationTests.testSectorPoliticsRipple` no
   longer skips: it asserts real gap ≥ 2 at turn 6 and public gap ≥ 5 at
   turn 12 (re-measure once if it misses narrowly).

## Requests from dynamics

What the Dynamics lane changed in its own files (`Services/SocietyService+Dynamics.swift`,
`Config/BalanceConfig+SocietyDynamics.swift`), so the requests below make sense:
- **No process-global stash.** `applyPendingImpulsesAndTerms` lands each impulse's local and
  national terms and leaves its segment flows in `state.pendingImpulses` as carriers (source
  prefix `society.flow.`, one per field). `updateGrievance`, `updateFearInjusticeRestricted`,
  `updateOrganization` and `updateFalsification` take their own carrier after their drift (§2.3).
  A full step leaves the queue empty; a partial step's leftover carriers enter the next step's
  flows. Other code may append to `pendingImpulses` as before, but must not drain, filter or
  reorder it between step 1 and `updateFalsification`.
- §2's own lists (`benefitWatch`, `lawList`) now fade 10% at the top of
  `applyPendingImpulsesAndTerms`, before the queue lands. The Levers lane's +0.3 watch list and the
  register's +2 land whole (watch list settles at 3.0, not 2.7). `updateFearInjusticeRestricted` only sums.
- One-off IQ effects (`informationShock`, consultation's +0.1·I) land whole and unclamped. The
  Instruments lane's new `updateInformationQuality` drifts from the saved stock and clamps after it,
  so IQ' = IQ₀ + (IQ* − IQ₀)/4 + Σ one-offs exactly. No other correction exists on either side.
- `landImpulse(_:in:inputs:game:)` stays (the harness's case 3 uses it). It is documented as
  SocietyService-only. There it applies IQ unscaled and clamped, since no drift follows.
- The visible-incident organization bump and quietPreemption's pent +0.25·I_loc are applied here
  only, as ruled. The pent stock's 10% decay stays in the Incidents lane's `resolveIncidentEffects`,
  after the draws, on purpose. A preemption's pent lands at the next step's start, before the
  draws. The next draw therefore sees it whole, exactly as it sees a suppressed incident's +0.5·m.
  Moving the decay to step 1 would decay suppressed pent once before its first draw and preempted
  pent not at all.
- `storeCellDeviations(_:inputs:game:)` now records the decline term's economy anchors first, for
  any region without one. So the Bootstrap's call (Ledgers request 2) also fixes the anchors at the
  seed's capacities, and no separate `recordEconomyAnchors` call is needed. `recordEconomyAnchors` keeps
  existing anchors and adds missing ones. The step adds an anchor for a region that appears later.
- NEW pure `unrenewedFearAndInjustice(_:segment:state:inputs:turn:) -> (fear, injustice)`: one turn
  of §2.3's fear and injustice with no impulses, in the step's order. The fear floor reads the
  injustice the turn starts with, and injustice decays after.
- KNOWN DRIVERS (§7.1.6): a grievance line names the one or two g* terms that moved this turn, or
  "earlier relief wearing off" / "an earlier shock fading", from an exact split of the drift. It
  keeps what grievance has absorbed of each term under the new `game.variables` key
  `society_grievance_reference`. Cell lines appear only when dev[r][s] moved ≥ 1. Thresholds are
  `societyDriver*` tunables.
- The periphery arc counts a positive `fearShock` as coercive (§2.4's last row: §3.7's sweeps,
  inspections and lockdowns arrive as fearShock).
- `societyToolReactions` has two new keys: `effects` (scales the kind's own target effects) and
  `injusticePerI`. There is a new `show_trial_martyr` row (`effects` 0, `injusticePerI` 1). The martyr's
  `mobilizingNews` of I `societyMartyrNewsIntensity` (4) on urbanMiddle and youth now carries only
  §2.4's injustice +4. The removals lane's request 2 (an `injusticeShock` kind) is no longer needed.
  If the kind is added anyway, give it no reaction row.
- `societyReligiousLawTerm`, `societyAssemblyLawGrievance` and `societyLawOrgGrowthMultipliers` are
  now computed from the Levers tables through `SocietyService.lawEffect` (Levers request 7). The
  shapes are unchanged, so the Bootstrap readers compile, and the numbers are unchanged.
- `protestLearning` is computed inline again, from the Levers' Portal tunables, because
  `nextProtestLearning` no longer exists.

1. **Cascade: `Services/SocietyService+Cascade.swift` `outlookState(_:inputs:game:)`.** Replace the
   per-segment body (coverage, decay, floor, timedFear, standingFear and the `for _ in 0..<turns` loop) with
   the step's own function, so the outlook and the step share one order. Today the outlook decays injustice
   before it computes the fear floor; the step uses the turn's starting injustice:
   ```swift
   for segment in SegmentId.allCases {
       var fields = projected[segment]
       for _ in 0..<turns {
           let next = unrenewedFearAndInjustice(fields, segment: segment, state: base,
                                                inputs: inputs, turn: currentTurn)
           fields.fear = next.fear
           fields.injustice = next.injustice
       }
       projected[segment] = fields
   }
   ```
   (`turn: currentTurn` keeps today's reading of timed fear, live at the current turn. Use
   `currentTurn + k` if timed terms should expire during the 8 turns.) `memoryFloor(_:state:)` can then go
   if nothing else reads it. The Bootstrap's `openingOutlookState` mirror follows (Bootstrap request 5).

2. **Bootstrap: `Services/SocietyService+Bootstrap.swift`.** Nothing beyond Ledgers request 2's
   `storeCellDeviations` call, which now also records the economy anchors. Optional (Bootstrap
   request 6): this lane can make `dynStressIndices`, `dynCorruptionIndices`, `dynMassOrganization`,
   `dynLawGrievance` and `dynLawOrganizationMultipliers` internal on request, so `SocietyOpeningModel`
   can drop its parity copies. Not done here, so as not to change the Bootstrap file's call sites while it is being edited.

3. **Instruments: `Services/SocietyService+Instruments.swift`.** Keep `updateInformationQuality`'s
   drift from `stepStartInformationQuality` with the clamp after it. Dynamics relies on it to land
   one-offs unclamped. Still open (removals request 3): IQ*'s −0.3 counts only `.preempted` incidents,
   so a discrete `quietPreemption` (the infiltrate answer `crisis_infiltrate`, and later §3.7's orders and
   §6's founder detention) never reaches IQ*. Dynamics adds no one-off for it, because §2.8 says
   preemption's IQ cost is the IQ* term, not a one-off. If the count should include them, the cleanest
   source is the queue at step 1, counting `quietPreemption` impulses whose source does not start with
   `incident`. Dynamics can expose that count on request.

4. **Integrator: `Models/Society.swift` (when next touched).** Move `society_economy_anchors`
   (regionId → {industrialCapacity, agriculturalOutput}) and `society_grievance_reference`
   (segment → g* term → absorbed level) into `SocietyState` fields. The step then saves them
   atomically with the state (spine 0.7; an interrupted step today can advance them without the state).
   Dynamics will switch its four accessors (`economyAnchors`, `recordEconomyAnchors`,
   `dynGrievanceReference`, `dynSaveGrievanceReference`) in one edit.

5. **Rulings needed (nothing changed; §2.3's formulas are kept exactly).**
   - **Organization runaway (blocks the balance suites; SocietyServiceTests 4, 5, 10).**
     `SocietyInputs.opening.disruption` is 0.2 for every segment (ControlShared). Per §2.1 the input is
     "org points a turn, calibrated at org 25", applied as a rate disruption/25. At 0.2 the total decay is
     0.028, so organization's equilibrium is above 100 in six segments (clamped), θ falls 15–19 and the
     risk opens near 99. §2.12's organization column implies an opening disruption of about 3.78 / 3.12 / 2.38 /
     3.10 / 3.14 / 2.60 / 3.82 (table order, at §2.12's grievance). That fits §2.1's unit and §3.4's funnel
     (20 × TPdetained/organizers). The Dynamics lane recommends fixing the opening row in ControlShared rather
     than §2.3's 0.02 or 8.5. The alternative is the Bootstrap's retune (`societyOrgDecay` 0.16), which
     makes §4's orgRate and §3's disruption about 6× weaker. The user decides.
   - **Falsification's coverage factor** (0.3 + 0.7·coverage/100) cannot reproduce §2.12's
     falsification column (opening expressed ≈ 48–52 vs 57.1). See p1-bootstrap.md §2.2 and §3.
   - **Which I §2.4's national terms read for a regional act.** These are θ −0.5I and eliteLoyalty −I/6
     (concession), consultation's IQ +0.1I and the bystander rows. Dynamics uses the act's largest
     I_s (I_loc × reach). A Belt strikeConcede (I_loc 10) therefore gives θ about −2.6, not −5. §2.4
     writes "I" there and "I_loc" elsewhere.
   - **The periphery file meter and `benefit_watch` (Levers request 7).** §2.2 says the meter sums "every
     coercive or restriction impulse on the periphery". A periphery benefit's watch list is a
     `restriction`, so it counts, as written. If the ruling is otherwise, skip sources containing
     "benefit" in the meter (one line in `dynLand`).
   - **The suppressed incident's cell-local grievance (Incidents request 5).** Making it local needs a
     decaying per-cell term inside dev[r][s] (a new `"<segment>.local"` cell key or a SocietyState field).
     Dynamics will add it if the ruling asks for locality.
   - **Direct stock writes outside the door.** These are the reassessment's injustice −10 and real +3,
     and equal hearing revoked (injustice +2) (Levers). An `injusticePerI` reaction row now covers
     injustice for any kind. Real support still has no impulse channel; §2.3's "+ Σ impulses" on real
     support has no row in §2.4.

## Requests from grid

1. **SocietyService core (integrator): a read that never seeds, for views.**
   `state(in:)` re-seeds and saves when `society_state` exists but does not
   decode. `GridReadings.init` calls it from view bodies whenever the key
   exists, and so do the Levers lane's `leverRefusal` / `year99Refusal`, which
   the Grid's lock checks call. Every Grid call is already guarded by
   `GridOrderService.hasSocietyState(game)` (the key exists), so only the
   decode-failure path still writes during a render. Add to
   `Services/SocietyService.swift`:
   ```swift
   /// The saved state, or nil when there is none or it does not decode.
   /// Never seeds or saves: for view bodies.
   func peekState(in game: Game) -> SocietyState? {
       guard let raw = game.variables[Self.stateKey] else { return nil }
       if raw == cachedRaw, let cachedState { return cachedState }
       guard let data = raw.data(using: .utf8),
             let decoded = try? JSONDecoder().decode(SocietyState.self, from: data) else { return nil }
       cachedRaw = raw
       cachedState = decoded
       return decoded
   }
   ```
   Then, in `Views/Grid/GridReadings.swift`, replace the body of `init(game:)`
   after `self.game = game` with:
   ```swift
   if let saved = SocietyService.shared.peekState(in: game) {
       self.state = saved
       self.hasState = true
   } else {
       self.state = SocietyState()
       self.hasState = false
   }
   self.turn = game.turnNumber
   ```
   and make `GridOrderService.hasSocietyState(_:)` return
   `SocietyService.shared.peekState(in: game) != nil`.

2. **Law path owner (`LawProposalSheet.submitProposal`, §7.1.7 "Laws are not
   free"; no P1 lane owns it).** Charge `BalanceConfig.gridLawSponsorAP` (1)
   when a proposal is filed, and refuse to file when
   `game.actionPoints < BalanceConfig.gridLawSponsorAP`. Inherited agenda items
   carry no sponsor cost. Until then the Grid's Laws row says the two laws'
   sponsor charge "arrives with the law path" (GridSocietyLeversCard.lawsRow);
   drop that clause when it lands. The Year 99 reassessment's AP is already
   charged by `GridOrderService.sponsorYear99Reassessment` after
   `proposeYear99Reassessment` returns true; do not charge it again when the
   committee resolves the item.

3. **Harness (informational; the harness-tests lane's current edit already
   matches).** `GridOrderService.sign(_ move:game:)` is the society hook's
   path (Grid points first, exact refund on refusal; the harness must not
   take its own point). `availableLevers(game:)` lists every lever, locked
   ones with `lockReason`, in a fixed order; the society `.agencyOrder`
   entries are in it, so the grid hook's `costClass != .agencyOrder` filter
   must stay. `perform(_:game:)` refuses an unknown or locked lever, spending
   nothing. Ids: `society.welfare.<n>`, `society.benefit.<segment>`,
   `society.survey`, `society.assessment`, `society.portal.<n>`,
   `society.equalHearing.issue|revoke`, `region.deploy_<level>.<regionId>`,
   `region.martial_law.<regionId>`, `society.reassess_year99`.

4. **Levers lane (informational).** The Grid now calls `leverRefusal(_:game:)`,
   `year99Refusal(game:)` and `year99ReassessedTurn(game:)` from view bodies
   (only when `society_state` exists) and `proposeYear99Reassessment(game:)`
   from a button. Keep the three reads free of RNG and writes. `apply` must
   keep refusing exactly when `leverRefusal` gives a reason: the GRID ORDERS
   block shows that reason and will not sign on it.

5. **Instruments lane (informational).** The Grid reads
   `estimate(_:segment:regionId:state:turn:)` with the state its render holds
   (no `state(in:)` from a view), `readingBandFactor(_:)` for SIGHT, and
   `isSurveyValid(_:turn:)` for every stale/age check. Keep those signatures.

## Integration pass (the P1 integrator)

The ten fix agents' work was built for the first time here. The only compile
error was the four §2.6 stability constants that both the Ledgers and the
Incidents lanes left to the other: they are now declared once, in
`BalanceConfig+SocietyIncidents.swift` (§2.10's Incidents group: 1.0, 0.5, 4,
0.1). Every request above was checked against the code and the design; this
is where each stands.

### Engine rulings implemented

- **(a) `SocietyService.seedOpening(game:inheritedShock:)`** (core). It calls
  `bootstrap(game:)` (pure: no RNG, no stat write), records the ledger's
  per-segment opening anchor and the decline term's economy anchors, saves,
  and only then writes the public number (`applyOpeningPublicNumber`) and
  saves again. `GameBootstrapService.createNewGame` calls it at §8.2.7's
  position: after the board, the regions, the policies, the committee and
  the agenda, before the reserves, `settleSectors` and the family, followed by
  S₀ (`seedInheritedFunding`, Removals request 1). The lazy seed in
  `state(in:)` keeps `bootstrap` + `recordLedgerOpeningAnchor` + `save` and
  writes no stat (the ledger moves a bare game's number at 19f).
  *Deviation from the Bootstrap lane's recommendation:* the seed stays
  **after** `recordAllStatHistory()`, not above it. Above it the seed read
  growth 5 from five gdpHistory entries while the first step reads six
  (growth 3), so §2.10 case 1 (frozen inputs, society step only) drifted
  (entrepreneurs' real −1.07 in four turns). After it, the opening is a fixed
  point of the step it hands over to. The turn-0 sparkline entry of
  `popularSupportHistory` is overwritten with the seeded number.
- **(b) The faction's opening popularSupport modifier** becomes the inherited
  public shock: `inheritedShock = popularSupport − the campaign's starting
  value` after `applyFactionModifiers`, so the opening number is
  round(expressedNat + publicShock) and it fades 10% a turn through §2.5's
  ledger (princelings open at 47 with shock −10, regional at 72 with +15,
  old guard 57 with 0). `popularSupport0`, sector morale's anchor, is
  round(expressedNat) without the shock, so the bonus or penalty fades out of
  the economy too rather than being anchored there for good.
- **(c) Registration.** NEW `SocietyService.ensureRegistered()` (touches the
  singleton, whose `init` registers the `society` lever resolver and now also
  the `society:` route) is called beside `BureauActionRegistry.ensureRegistered()`
  in `createNewGame`, `TurnCoordinator.startTurn` and `completeMeeting`, and
  at the route's dispatch site in `DynamicEventResponseService.apply` (Cascade
  request 1). No view registers anything. Views read through NEW
  `peekState(in:)`, which never seeds or saves (Grid request 1:
  `GridReadings.init` and `GridOrderService.hasSocietyState`).

### Requests applied here (beyond the lanes' own)

| Request | Change |
|---|---|
| Levers 1 | `processTurn` step 1 calls `tickLevers(&state, game:)` on the working copy before `applyPendingImpulsesAndTerms` |
| Instruments 1 | step 6 passes the turn's `incidents` to `updateInformationQuality` and `drawReadings` (whose last line is the risk-estimate refresh, so Cascade 2b needs no second call) |
| Cascade 2a | `isStepActive`; `applySquareResponse` refuses while the step's copy is open |
| Dynamics 1 / Bootstrap 5 / Cascade 3 | `outlookState` is internal and runs `unrenewedFearAndInjustice` turn by turn (fear floor from the turn's starting injustice, then injustice decays); the bootstrap's `openingOutlookState` / `projectWithoutFear` copies are deleted and the seed ends with `refreshCascadeMeasures`, so X*, risk, outlook and the estimate are the step's own functions |
| Instruments 3 | the cascade's pre-reading fallback subtracts `dataAdministrationShading` |
| Instruments 4 | the Grid's coverage and restricted bands carry the OWN LISTS chip |
| Incidents 2 / Cascade 4 | no anniversary pent release on a Hold turn (`isSquareHoldActive`): the stock is kept |
| Incidents 4 / Cascade 6 / Harness 7 | `SocietyGeography.distribution` sums in zone order |
| Levers 6 (residual) | Incidents' private assembly-law reader now calls `SocietyService.lawEffect` (one key convention; no number changes) |
| Removals 3 | IQ*'s −0.3 per preemption also counts discrete `quietPreemption`s landed this step (the crisis card's infiltration; later §3.7's orders, §6's founder detention): sources not starting with `incident`, read from the saved pre-step queue |
| Cascade 5 | GreedyControl reads `shownSquareForceOdds` (the printed figure the roll uses) |
| Harness 5 | `DeterminismTests.testGreedyControlIsDeterministicOverFortyTurns` (seed 11; character UUIDs canonicalized to cast templates, since every game draws fresh ids) |
| Grid 2 | `LawProposalSheet`: sponsoring a law costs `gridLawSponsorAP` (1), spent when the item is filed; refused with none left. The Grid's Laws note no longer says the charge "arrives with the law path" |
| Levers 11 | the two "billed by EconomyService" comments now name `upkeepBreakdown` |

### Already done by the lanes (verified in the code)

Incidents 1, 3; Ledgers 1, 2, 4, 5; Levers 3–10; Bootstrap 2's call site,
10; Instruments 2, 5; Harness 1 (the Removals lane dropped the four
condition crises' popularSupport at onset as well as on the tick: §8.2.5
rule 1 covers both), 2, 4; Cascade 2b, 5's odds helper; Removals 2
(superseded by Dynamics' `show_trial_martyr` reaction row); Dynamics 3.

### Not done (deferred or kept as written), with the reason

- Schema folds (Ledgers 3's `realSupport0`, Dynamics 4's economy anchors and
  grievance reference, Cascade 6's Square keys, Levers 12's ledger,
  Incidents 4's `pendingPentReleases`): `SocietyState`'s synthesized
  `Codable` fails on a missing key, so each needs an optional field and a
  migration of its readers. The write-once anchors carry no atomicity risk;
  `society_grievance_reference` is written mid-step and can run one step
  ahead of an interrupted state (it only words KNOWN DRIVERS). P2, with the
  `pendingPentReleases` seam it needs.
- Bootstrap 6 / Dynamics 2 (make the Dynamics helpers internal so
  `SocietyOpeningModel` drops its parity copies): optional; the copies were
  checked term for term, and the calibration probe confirms the seed is the
  step's fixed point (case 1 below).
- Instruments 7 (an inherited Data Administration assessment): not in
  §2.10/§2.12.
- Incidents 4c / Removals 5 (`religiousRevival` venue): needs a design rule.
- Removals 6 (`martyrPopularSupportPenalty`): in the frozen BalanceConfig.swift.
- Military P2 keys (Cascade 7): P2.

### Rulings taken as built (for sign-off)

- ~~Types the censor cannot reach (withdrawal, capital flight, emigration) keep
  §2.6's generic outcome rule, and an unseen one costs 0.1·m/5 stability
  (Incidents 5a, Ledgers 6): §2.6 literal.~~ Superseded 2026-10-18: see
  "Post-merge balance" below.
- Coverage comes from `SocietyInputs.opening` (38.75), not §2.12's column
  (the P1 ruling); the opening's preemption rate is the inputs' 0.39 a turn.
- R7's quiet-turn gate also covers the pent release (§4.9).
- The suppressed incident's cell grievance is segment-wide × d (no per-cell slot).
- A regional act's national §2.4 terms read the largest I_s (Dynamics 5).
- A periphery benefit's watch list counts in the file meter (§2.2: every
  restriction impulse).
- The sector-focus popularSupport terms stay inherited direct writes (§1's
  table; Ledgers 7, Removals 4); the public ledger folds and fades them.
- Cascade 8's four rulings (Concede elite −8 in total, majority =
  `projectedPassed == true`, the clock-out step queues the card and writes
  `end_kind`, the estimate's truth fallbacks) and Levers 13's three. The
  majority reading is superseded by design ruling R22 (2026-10-19): the
  night meeting refuses only when likely votes against ≥ likely votes for.
- Open for the economy owner: the growth index has no equilibrium (the
  seeded gdpHistory ramp ages out within two turns, and the history gets two
  entries a turn: `processEconomy` and `recordAllStatHistory` both call
  `recordEconomicHistory`).

## Calibration

§8.5's BootstrapCalibrationTests are binding: national real 42.9 ± 0.5,
expressed 57.1 ± 0.5, coverage (from `SocietyInputs.opening`) 38.5 ± 1,
cascade risk 35 ± 2, IQ 50 ± 1, popularSupport 57 for the old-guard player.
§2.3's default tunables give real 39.6, expressed 48.4, risk 98.8, public 48
(organization saturates at 100 in six segments; the falsification coverage
factor halves the gap; the live board's first secretaries and the seed's
growth differ from §2.12's assumptions). Fitted with a temporary probe test
(deleted) on the seeded opening of `createNewGame` (seed 42; seeds 1, 2, 3, 99
identical: the opening draws nothing), in this order, each step independent
of the later ones:

1. **`societyStructuralBase`** (Dynamics): grievance and real support do not
   read organization or falsification, so base_s += real_s − §2.12's real_s,
   iterated (exact after one pass). The live opening: first secretaries
   zone_1 60, zone_2 45, zone_3 55, zone_5 35, vacant zones 55; the capable
   youth-league holder (youth −2, organization ×0.8); growth 3 (as the seed
   and the first step read it). **27/25/14/12/23/4/17 →
   22.06/22.50/8.54/11.88/23.09/−0.66/17.61** (urbanMiddle, workers, rural,
   youth, entrepreneurs, retirees, periphery).
2. **`societyFalsificationCoverageBase` and `societyFalsificationScale`**
   (Dynamics): for each coverage base in [0.5, 0.9] the scale was solved for
   national expressed 57.1, then the per-segment rms against §2.12 compared:
   0.5 → scale 0.780, rms 3.76; 0.7 → 0.666, 2.99; 0.9 → 0.582, 2.51 (best).
   **0.3 / 0.55 → 0.9 / 0.582.** The coverage term stays (feeling watched
   raises pretending, a designed backlash).
3. **`societyOrgDecay`** (Dynamics): org_s = growth_s/(decay + 0.2/25).
   §2.12's column implies 0.167/0.137/0.107/0.138/0.143/0.113/0.169 by
   segment; the per-segment least squares is 0.1455 (rms 3.6, national 26.5),
   but it leaves the risk at 38.75 (X* 12.25), outside 35 ± 2, because the
   capital route binds (zone_1's first secretary at 60 against §2.12's 40).
   Scan: 0.146 → 38.75, 0.152 → 36.25, 0.158–0.162 → 35.0 (X* 13.0), 0.164 →
   33.75. **0.02 → 0.16**, the middle of the 35.0 range: national org 24.3
   (§2.12 28.2), per-segment rms 4.3.
4. **`societyIQBase`** (Instruments, an integrator addition): §2.8's 55 gives
   IQ* 48.1 at the live opening (the Director's ambition 70 makes the Data
   Administration bias 5.5 against §2.8's 3), so the stock would open at 50
   and drift to 48. **55 → 56.9**: IQ* 49.99.

Seeded opening at the fitted values (old guard, seed 42):

| Segment | real (§2.12) | expressed (§2.12, residual) | grievance (§2.12) | org (§2.12) | θ (§2.12) |
|---|---|---|---|---|---|
| urbanMiddle | 43.80 (43.8) | 58.60 (59.9, −1.30) | 56.2 (55) | 28.4 (27.3) | 29.5 (29.8) |
| workers | 41.90 (41.9) | 55.97 (56.7, −0.73) | 58.1 (58) | 29.4 (34.0) | 25.6 (24.5) |
| rural | 44.20 (44.2) | 56.96 (55.8, +1.16) | 55.8 (56) | 16.9 (24.8) | 30.8 (28.8) |
| youth | 33.90 (33.9) | 50.18 (51.6, −1.42) | 66.1 (65) | 29.4 (33.8) | 22.1 (21.0) |
| entrepreneurs | 52.10 (52.1) | 62.66 (63.4, −0.74) | 47.9 (46) | 21.8 (24.2) | 37.9 (37.3) |
| retirees | 56.10 (56.1) | 68.45 (67.8, +0.65) | 43.9 (45) | 11.1 (15.4) | 37.5 (36.4) |
| periphery | 20.30 (20.3) | 45.85 (39.7, +6.15) | 79.7 (78) | 32.3 (30.7) | 30.9 (31.3) |

Real-support residuals are 0.00 in every segment. National: real 42.86,
expressed 57.11, gap 14.25 (14.3), grievance 57.14, organization 24.25,
coverage 38.75, σ 1.538 (1.54), X* 13.00, risk 35.0, outlook 48.75 (49), the
regime's estimate 41.25 ± 32.5, IQ 50.0 (IQ* 49.99), popularSupport 57,
publicShock 0. Four society-only steps on frozen inputs (§2.10 case 1):
grievance moves −0.05 … −0.46, real +0.01 … +0.16, organization ≤ 0.22,
expressed −0.7 … −1.4 (the inherited fear depreciating, as §2.3 intends),
IQ 50.4, risk 41.25.

BootstrapCalibrationTests' per-segment check is now real hard ±2 and
expressed printed under a hard ±8 guard (the periphery's +6.15 is the one
large residual: coverage 65 with fear 50, under one scale for all seven).
Re-fit the structural bases if the content pass reseats the opening board.

## Test results (iPhone simulator D7D7C981…, after this pass)

`xcodebuild build` and `build-for-testing` succeed. 154 tests in the listed
suites, 1 failure:

| Suite | Tests | Failures |
|---|---|---|
| SocietyServiceTests | 24 | 0 |
| PipelineIntegrationTests | 7 | 0 |
| BootstrapCalibrationTests | 11 | 0 |
| TurnPipelineTests | 2 | 0 |
| DeterminismTests (+ the new 40-turn GreedyControl case) | 5 | 0 |
| RegressionTests | 8 | 0 |
| NomenklaturaBoardTests | 30 | 0 |
| TierDHookTests | 8 | 0 |
| PlenumGambitTests | 27 | 0 |
| EconomyVerificationTests | 6 | 0 |
| HeirHandoverTests | 5 | 0 |
| WorldEngineSyncTests | 19 | 0 |
| SimulationBalanceTests: testFullGameDeterminism, testPassiveCollapseBaseline | 2 | 1 |

Tests changed because they encoded behaviour the design changes on purpose:
- `SocietyServiceTests.testAnInformationShockMovesInformationQualityOnce`:
  −10, not −7.5. §2.8's update is IQ += (IQ* − IQ)/4 + Σ one-offs, with the
  drift from the step's starting stock (the Instruments lane), so a shock
  lands whole.
- `EconomyVerificationTests.testCreditCrashFiresAndRectifies`: the run's end
  is no longer below its start (now informational). §8.2.5 rule 1 removed
  the inflation/unemployment stability writes that used to drag stability
  down before the crash; the crash's own −8 is still asserted.
- `PipelineIntegrationTests.testOpeningTreasury…` (Harness 6, ratified with
  a change): R6 is now checked directly, the control-state lines net to 0
  every DoNothing turn (levy = bill); the economy bracket is compared with
  the pre-redesign run on turns 1–4. Turn 5 reads +4 against +2 because GDP
  growth reads the raw treasury's level, which the moved non-economy event
  changes (raw 56, 43, 44, 45, 49 against 56, 58, 21, 19, 26).
- `BootstrapCalibrationTests.testPerSegmentOpeningIsCloseToTheDesignTable`:
  real hard ±2, expressed printed under a hard ±8 guard (the ruling).

### The passive gate (§8.4 target 4)

DoNothing, seeds 42, 99, 1, 2, 3, 4: **median 19.5** (≤ 22), turns
14 / 27 / 18 / 21 / 11 / 25: none reaches 40, none dies before 10, none ends
at the Square before 10, the society step runs every turn. The collapse
window holds without any knob; §8.7's knobs were not used.

**Fails: turn-12 median `cascadeOutlook − cascadeRisk` = 5.0** (≥ 10
required; 5, 5, 5, 6.25, 6.25; seed 3 dies on turn 11). This is structural
in P1, not a calibration miss: nothing renews fear in P1's passive play (no
§3 funnel, no §3.4 `fearImpulse_s` row in `SocietyInputs`, no inherited
stack's sweeps), so the inherited fear's excess over its floor decays at
the segments' rates and the debt is drawn down in real time. With frozen
inputs and the society step alone the debt goes 13.75, 12.5, 11.25, 11.25,
10, 10, 8.75, 8.75, 8.75, 7.5, 7.5, 7.5, 6.25 over turns 0–12: about
(1 − 0.06)^12 ≈ 0.48 of the opening's, as an exponential excess must give.
No single fear-decay rate gives both the opening outlook 49 (debt 14) and a
turn-12 debt of 10 (that needs (1 − d)^12 ≥ 0.73, d ≤ 0.026, which halves the
opening debt), and §8.7's knobs move the collapse window, not this ratio
(`societyStructuralBase` +2 would also break §8.5's real 42.9 ± 0.5). §8.4's
DoNothing row ("keeps the inherited stack and pays its upkeep") assumes
§3's standing fear renewal, which the outlook then switches off; it should
come back with P2. The assert is left hard and red: it is P1's one open
gate item, for the user's decision (accept it as P2-dependent, or specify
an opening `fearImpulse_s` row for `SocietyInputs`).

Also measured: passive play heals faster than §2.10's calibration check
(real 42.9 → 53 by turn 12 on seed 42, the public number 57 → 75) because
the economy's opening macro is not its steady state (unemployment 5 → 0 and
inflation 5 → 0 within five turns, GDP +12 by turn 6), and the society now
reads it. DoNothing still dies on the elite and board side. For the economy
owner, with the growth-index item above.

## Post-merge balance (2026-10-18)

Batch 1 of the post-merge balance plan: fear is renewed each turn by a frozen `SocietyInputs.fearRenewal` (§2.1's fearImpulse_s, derived from the new `societyFearEquilibrium` so §2.3's 32/29/28/28/29/36/37 hold at the opening floor (to within 0.3; the periphery settles lower, about 34.7, once its injustice reaches its memory floor), the outlook still unrenewed, and the target-4 fear-debt pin switched on) (fix 1); exits the censor cannot reach (withdrawal, capital flight, emigration) are never treated as censored, and withdrawal is never visible nor known to the regime, which settles the exit ruling left open above (Incidents 5a, Ledgers 6) (fix 2); the anniversary protest takes §2.6's preemption and visibility rolls (fix 3); seceded regions no longer count as in crisis or rebelling (fix 5); Greedy and Patronage answer the Square with an explicit Force while the runner logs the shown odds (fix 8); and `checkAllianceFormation` builds its rival sets once instead of per pair (fix D) — while fixes 4, 6 and 7 and the Concede/Hold ruling (plan C1) are deferred. Plan C1 is resolved by design ruling R22 (2026-10-19; §8.0's table): a backed Concede sends its two winners home and restarts the clock, every concession's lesson goes to the conceded segments only and starts two turns later (the Square's capped at θ −3), and Hold's curfew keeps 65% of the capital's crowd at home for the night.
