# LANE-NOTES — P1 Engine integration and the §2.5 removals (§8.2.5, §8.3)

Branch `worktree-wf_40dd00e2-d38-8`, cut from 860ee3e. Files owned and edited:
`Services/GameEngine.swift` (applyEconomicPoliticalFeedback, applyStrategicResourceFeedback,
applyStatDrift, checkLossConditions + new checkStreetLossConditions),
`Services/EconomyService.swift`, `Services/RegionSecessionService.swift`,
`Models/Region.swift` (applyGovernorEffects only), `Services/ShowTrialService.swift`
(the trial outcome only), `Services/ConsequenceEngine.swift` (the assembly_rights /
religious_tolerance popularSupport terms only), `Services/SuccessionHandoverService.swift`
(DynastyChapter.finalStats only), `Config/BalanceConfig+SocietyIntegration.swift` (new),
and — as the brief directs — `NomenklaturaTests/EconomyVerificationTests.swift`'s
`testSectorPoliticsRipple`.

Line numbers below are at 860ee3e (before this lane's edits).

---

## A. Every removed write (§8.2.5 rules 1–3), file:line

### Services/GameEngine.swift
| Line | Was | Now |
|---|---|---|
| :1777 | `applyEconomicPoliticalFeedback`: foodSupply < 25 → popularSupport −3 | removed (food enters §2.3's food index) |
| :1779 | foodSupply < 40 → popularSupport −1 | removed |
| :1784 | unemploymentRate > 30 → stability −2 | removed (jobs index; §2.6's stability change) |
| :1785 | unemploymentRate > 30 → popularSupport −1 | removed |
| :1787 | unemploymentRate > 20 → stability −1 | removed |
| :1792 | inflationRate > 40 → stability −2 | removed (prices index) |
| :1793 | inflationRate > 40 → popularSupport −2 | removed |
| :1795 | inflationRate > 25 → stability −1 | removed |
| :1800 | gdpGrowthRate > 5 && treasury > 60 → popularSupport +1 | removed (growth relief term); the eliteLoyalty +1 beside it at :1801 stays |
| :1856 | `applyStrategicResourceFeedback`: unmet grain → popularSupport −2 | `grievanceShock` I 2 × weights rural 1, workers 0.75, retirees 1 (= rural 2, workers 1.5, retirees 2), source `grain_shortfall` |
| :1883 | starved agriculture sector (satisfaction < 50, not imported) → popularSupport −2 | **deviation, see §C.1:** `grievanceShock` I 2 with the grain weights, source `sector_starved_agriculture` |
| :1887 | starved lightIndustry sector → popularSupport −1 | **deviation, see §C.1:** `grievanceShock` I 1 on urbanMiddle 1, workers 1, source `sector_starved_light_industry` |
| :2096 | `applyStatDrift`: popularSupport in the drift table (−2 below 25, −1 above 75 or below 35) | removed; stability keeps its drift |

Kept in `applyEconomicPoliticalFeedback`: treasury → eliteLoyalty (:1770, :1772) and growth → eliteLoyalty (:1801). Kept in `applyStrategicResourceFeedback`: every militaryLoyalty, eliteLoyalty, industrialOutput and stability write.

### Services/EconomyService.swift
| Line | Was | Now |
|---|---|---|
| :960 | `applySectorEffects`: (servicesShare − 35)/20 → popularSupport | removed (the services share is §2.3's "empty shelves" term of the prices index) |
| :1024 | `applyCreditCrash`: popularSupport −6 | `grievanceShock` I 6 × weights urbanMiddle 4/6, entrepreneurs 1, retirees 0.5 (= +4 / +6 / +3), source `credit_crash`; stability −8 (:1023) stays |
| :1997 | `applyNationalToRegion`: foodSupply ≥ 70 → region.popularLoyalty +1 | removed |
| :1999 | foodSupply ≤ 30 → region.popularLoyalty −2 | removed; the autonomyDesire +1 beside it (:2000) stays |
| :2005 | inflationRate ≥ 30 → region.popularLoyalty −1 | removed |

Reader changes (not writes): :432 regional production and :1915/:1918 regional output read
`SocietyService.shared.effort(regionId:game:)`; :1588 sector morale reads
`SocietyService.shared.sectorMoraleBasis(for:game:)`. The forecast's stability hint
(:235-238, `predictNextTurn`) dropped the unemployment/inflation tiers it mirrored.

Not removed (events, kept through the public ledger per §2.5): the pilot-zone failure
popularSupport −2 at :1120, the economic-crisis event effects at :2106-2130 (but see §D, "Two standing writers §2.5 does not list"), and the sector-focus effects applied every turn at :1816 (same).

### Models/Region.swift
| Line | Was | Now |
|---|---|---|
| :394 | `applyGovernorEffects`: governor corruption > 70 → popularLoyalty −2 | removed (the first secretary's corruption is in §2.3's corruption index) |
| :399 | governor localPopularity > 70 → popularLoyalty +1 | removed |

The competence → partyControl / infrastructureQuality writes stay.

### Services/RegionSecessionService.swift
| Line | Was | Now |
|---|---|---|
| :119 | `calculateInstabilityScore`: `(100 − popularLoyalty)/3` | `Int(SocietyService.shared.instabilityTerm(regionId:game:))` — equals today's value until the Ledgers lane lands |
| :522 | `generateEvent`: `weights[.laborStrike] = 30` | removed (society raises it) |
| :529 | `weights[.ethnicTension] = 25` | removed |
| :530 | `weights[.religiousRevival] = 20` | removed |
| :542 | `weights[.demonstration] = severity ≥ 2 ? 25 : 10` | removed |

`secessionMovement`, `sabotage`, `infrastructureFailure`, `borderIncident`, `smugglingRing`,
`partyCorruption` and `militaryMutiny` keep their weights. The `.demonstration` literal that
initialises `selectedType` before the weighted pick is a fallback the loop always overwrites,
not a weight; left as is.

### Services/ShowTrialService.swift
| Line | Was | Now |
|---|---|---|
| :348 | martyr → `popularSupport` += `BalanceConfig.martyrPopularSupportPenalty` (−5) | `mobilizingNews` I 4 on urbanMiddle and youth (deviation, §C.2). `BalanceConfig.martyrPopularSupportPenalty` (BalanceConfig.swift:1046) is now unread; BalanceConfig.swift is frozen for this lane, so it is left for the integrator to delete |

### Services/ConsequenceEngine.swift
| Line | Was | Now |
|---|---|---|
| :129 | political law strengthened/abolished → `popularUnrest` `["popularSupport": -8, "stability": -3]` | for `assembly_rights` only: `["stability": -3]`; every other political law unchanged |
| :211 | `religious_tolerance` or `internal_passport` change → `popularUnrest` `["popularSupport": -10, "stability": -5]` | for `religious_tolerance` only: `["stability": -5]`; `internal_passport` unchanged |

The `internationalPressure` (standing −5) and `regionalTension` (stability −5) consequences stay for both laws.

---

## B. What was added

- **GameEngine.checkLossConditions**: `checkStreetLossConditions` right after the structured system losses reads `game.variables["end_kind"]`: `"square_refused"` and `"square_streets"` are plain `.lost` with `allowsHeirSuccession: false` and in-world reasons. `"guardian_detention"` (P2) is not read here (it travels through `stageRemoval`).
- **GameEngine.applyStatDrift**: §10.5.1 fix 9 — militaryLoyalty above `milLoyaltyDriftCeiling` (70) falls `milLoyaltyDriftPerTurn` (1) a turn. Both declared in `BalanceConfig+SocietyIntegration.swift` as the Military lane asked.
- **EconomyService.processEconomy step 2c″** (after leakage): `chargeControlStateLines` charges `Σ SocietyService.upkeepBreakdown(game:)` plus last turn's capital flight through one carry (`game.variables["society_upkeep_carry"]`, the fractional treasury remainder as a Double string). Capital flight is read from `game.variables["society_capital_flight"]` (JSON `[String: Double]`, turn → amount): every entry with turn < the current turn is charged and removed (last turn's in the normal case; a stale entry is charged rather than leaked). A non-zero charge is recorded in `society_capital_flight_charged` as `"<turn>:<amount>"` (removed on a turn with none) so the post-turn report mirrors it; the carry key is written only on a turn that charges something.
- **EconomicReport**: `stabilityMaintenance` and `capitalFlight` fields, in `totalExpenses`, `breakdown` ("Stability Maintenance", "Capital flight"), encode/decode, `calculateTurnEconomy` (14.) and `estimatePassiveTreasuryDelta`.
- **RegionSecessionService.generateRegionalEvents**: society candidates (`pendingCardCandidates`) are merged first — strike → laborStrike, protest/riot → demonstration, minorityUnrest → ethnicTension (`cardType(for:)`); other incident types raise no card — under the same `regional_event_cooldown_<regionId>` key, then `clearCardCandidates`; the one-card cap sorts (severity desc, magnitude desc, regionId). `RegionalCrisisEvent` gained optional `magnitude` and `segment`. The surviving society card's segment is kept in `game.variables["society_card_segment_<regionId>"]` as `"<segment>:<turn>"` for two turns so the answer's impulse can target it.
- **Impulses through `ControlHooks.enqueueSocietyImpulse`** (§2.4's table): strikeSuppress/disperse/crackdown `visibleRepression` I_loc 8 on the incident's segment (strikers for the service's own laborStrike; else every segment in the region at weight 1); infiltrate `quietPreemption` 10; strikeTalks/dialogue/investigate/autonomyTalks `consultation` 6; strikeConcede `concession` 10; wait/contain none; `deployTroops` `visibleRepression` 6/8/12; `imposeMartialLaw` 12 on imposition and `processTurn` 12 each turn a region stays `.martial` (skipped on the imposition turn via the `martial_law_<regionId>_<turn>` flag). All RegionShifts and card effects stay.
- **Show trial**: `visibleRepression` on urbanMiddle with I = intimidationGained/10 × 0.7^(trials concluded in the last 8 turns), tracked in `game.variables["show_trial_concluded_turns"]` (comma-separated turns, pruned to the window).
- **DynastyChapter.finalStats** += `realSupport`, `gap`, `restricted`, `coverage` (national share-weighted, rounded). The names follow §8.1.2's table and the brief; §7.6.4 calls two of them `falsificationGap` and `restrictedPct`. The Archive/verdict owner (P-later) should read `gap` and `restricted`, or rename all four in one place.
- **Loops**: `RegionSecessionService.processTurn` and `generateRegionalEvents` now iterate regions in sorted `regionId` order (§8.2.7). The latter moves the per-region draw order for games whose `game.regions` relationship order differs from sorted order; DeterminismTests compare like with like, SimulationBalanceTests windows may shift by the re-baseline §8.4 already plans.

---

## C. Deviations (reported in the structured output too)

1. **Sector-starvation popularSupport writes converted** (GameEngine :1883, :1887). The brief names only the unmet-grain write, but §8.2.5 rule 1 says *shortages* reach the public once, and a sector below half satisfaction is a shortage. Converted to `grievanceShock`s shaped like the grain shock (agriculture I 2 on rural/workers/retirees; light industry I 1 on urbanMiddle/workers). Revert to the direct writes if the integrator prefers the literal list; they would then fade through the public ledger.
2. **Martyr impulse kind.** §2.4 says "injustice +4 for urbanMiddle and youth". No impulse kind adds injustice alone without fear or a restriction (visibleRepression adds fear and falsification; wrongfulDetention adds fear and grievance; restriction changes a list). Per the brief, a `mobilizingNews` of I 4 (grievance +0.8, org +0.4 at the table's unit effects) is sent instead. If the Dynamics lane adds an `injustice`-only kind (or an `injusticeShock`), switch `ShowTrialService` to it — one line, marked `source: "show_trial_martyr"`.
3. **`welfareCostMultiplier` does not exist** in this worktree (the Levers lane's). `calculateSocialPrograms` carries a `// P1-merge` comment with the call commented out.
4. **Stability levy** (§8.2.6, ruling R6) is P2's: 2c″ charges the Society share only (0.8 a turn at the opening: Engine 0.5 + Portal 0.3 once the Levers lane fills `upkeepBreakdown`; 0 with the stub). Until P2 lands the levy, the opening treasury path runs ≈ 0.8 a turn below today's. `PipelineIntegrationTests`' "opening treasury within ±1 of the pre-redesign run" is written for the levy and is P2's to green.
5. **`EconomyVerificationTests.testSectorPoliticsRipple`** rewritten per §2.10 (real support at 6 turns, popularSupport at 12). With the Dynamics/Ledgers stubs in this worktree the ripple cannot appear, so the test `XCTSkip`s when the two games' national real support at turn 6 is identical, stating the post-merge expectation (real gap ≥ 2 at turn 6, popularSupport gap ≥ 5 at turn 12 — thresholds to be re-measured once).

---

## D. Requests to other lanes / the integrator

- **Incidents lane**: write `game.variables["society_capital_flight"]` as JSON `[String: Double]` keyed by `String(turn)`, amount Σ m/3 of the turn's capital-flight incidents (merge into the existing map, `.sortedKeys`). This lane charges and removes every key < the current turn in step 2c″. Also: `pendingCardCandidates` is consumed in slot 30 (processRegionalDynamics); one candidate per region is expected but duplicates are tolerated (first by magnitude wins). §2.6's table also says a minorityUnrest becomes `religiousRevival` "at a faith house"; `SocietyCardCandidate` carries no venue, so every minorityUnrest maps to `ethnicTension` here. If the Incidents lane wants the faith-house card, add an optional `venue` (or `card`) field to `SocietyCardCandidate` and this lane's `RegionSecessionService.cardType(for:)` will read it (one line).
- **Ledgers lane**: `instabilityTerm`, `effort` and `sectorMoraleBasis` are read where §2.5 says. Note `calculateDomesticProduction` (a report/forecast path, also called from `predictNextTurn` in the UI) now calls `effort`, which calls `state(in:)`; keep that read pure (no RNG, no save except the lazy seed).
- **Cascade lane**: write `game.variables["end_kind"] = "square_streets"` on the third uprising turn and `"square_refused"` on a failed Force with no heir path; `checkLossConditions` reads both. If an heir path exists, use `Game.stageRemoval(reason:)` instead.
- **Dynamics lane**: the `source` strings this lane sends, for `societyToolReactions` rows: `grain_shortfall`, `sector_starved_agriculture`, `sector_starved_light_industry`, `credit_crash`, `crisis_<RegionalCrisisResponse.rawValue>` (e.g. `crisis_strikeSuppress`, `crisis_infiltrate`), `deploy_troops_<minimal|moderate|overwhelming>`, `martial_law`, `show_trial`, `show_trial_martyr`. Region impulses carry `regionId`; national ones nil. "Every segment in the region" is sent as all seven segments at weight 1 — reach (d[s][r]) does the scaling.
- **P2 (Surveillance)**: replace `societyUpkeepTotal` in 2c″ with `SurveillanceService.stabilityMaintenance(game:)` and add the "Stability levy" line (= `inheritedFunding`); the report fields and the carry key are already in place.
- **Integrator / BalanceConfig owner**: `BalanceConfig.martyrPopularSupportPenalty` (BalanceConfig.swift:1046) is now unread — delete. `BalanceConfig.milLoyaltyDriftCeiling` / `milLoyaltyDriftPerTurn` and `societyAnniversaryQuietTurns` live in `BalanceConfig+SocietyIntegration.swift`; if `anniversaryQuietTurns` or `onboardingIncidentCardTurns` lands elsewhere, point the Cascade lane at one of them and delete the other.
- **Two standing writers §2.5 does not list (integrator + Ledgers lane; not changed here).** Instrumenting `Game.applyStat("popularSupport")` over `testSectorPoliticsRipple` (12 turns, seed 2026; the instrumentation was not committed) found that, with the food, services and drift writes gone, `popularSupport` is still written every turn by two paths in `EconomyService`, both outside this lane's list:
  1. `checkForEconomicCrisis` (:2068, the loop at :2138): the onset effects (harvestFailure popularSupport −15, shortage −10, hyperinflation −15, laborUnrest +3) are events, but the *ongoing* tick re-applies them ÷ `crisisOngoingTickDivisor` every turn the condition holds (harvestFailure −5 a turn while food is low). That is a condition, so food reaches the public twice: through grievance and through the tick. Through the public ledger a −5 a turn tick settles at a publicShock of about −50. In the test the low-food game's popularSupport went 34 → 0 by turn 7 on this tick alone. Suggest: keep the onset writes, drop `popularSupport` from the ongoing tick (stability can stay, as §2.5 keeps stability's own feedback elsewhere), or have the Ledgers lane exclude it.
  2. `applySectorToNationalEconomy` (:1811, the focus loop at :1816; the no-focus branch at :1829-1837 for lightIndustry's primary and construction's secondary effect): every active `SectorFocus` with a `popularSupport` term (`Models/SectorFocus.swift:127, 139, 180, 192, 204, 216, 310, 339, 375, 404, 428, 481`) writes it every turn. The opening focuses net −1 a turn (−2 and +1 a turn in both test games over turns 1–4; in the well-fed game a further +1, then +3, appear as sector output passes the focus thresholds, so the net moves −1 → 0 → +2). Through the public ledger that settles at about −9 to −10, so the public number would drift from 57 toward 47 with nothing happening. Suggest: turn focus `popularSupport` terms into R15 timed/standing target terms on the sector's constituency (as §2.5 does for sector morale), or exclude them from `publicShock`. Either way the opening balance target (popularSupport 57, §9.1 #8) needs it.
  Post-merge, `testSectorPoliticsRipple`'s 12-turn popularSupport assertion will pass on item 1 alone, so it does not prove the grievance path; the 6-turn real-support assertion does.
- **Forecast UI** (`EconomicForecastSheet`): nothing to change; the stability hint lost the two removed tiers.

## E. Tests run (on a cloned simulator)

Build clean. `TurnPipelineTests` 2/2, `DeterminismTests` 4/4, `EconomyVerificationTests` 5 pass + `testSectorPoliticsRipple` skipped (stubs: real support identical at turn 6, 42.86 in both games), `WorldEngineSyncTests` 19/19, `RegressionTests` 8/8: 39 executed, 0 failures, 1 skip. `SimulationBalanceTests` not run (not named in the brief).
