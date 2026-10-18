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
