# LANE-NOTES — P1 Bootstrap lane (§2.12, §8.2.7)

Branch `worktree-wf_40dd00e2-d38-7`, cut from 860ee3e. Files owned and edited:
`Nomenklatura/Nomenklatura/Services/SocietyService+Bootstrap.swift` and
`Nomenklatura/Nomenklatura/Config/BalanceConfig+SocietyBootstrap.swift` (new).
No other file was changed.

## 0. Headline for the merge

`bootstrap(game:)` now solves the opening in closed form from
`SocietyInputs.opening` and the live game (no RNG; verified: `game.rng` is
unchanged by a lazy seed). **With §2.3's formulas at the design's default
values, the opening does not meet §8.5's BootstrapCalibrationTests**: national
real 39.6 (42.9 ± 0.5), expressed 48.4 (57.1 ± 0.5), risk 98.8 (35 ± 2), and the
public number opens at **48**, not 57. IQ (50) and coverage (38.75) pass.
Three terms cause it (section 2, items 1–3). Section 3 gives a retune of three
owner tunables, verified with this lane's closed form, that lands every
binding figure (real 42.86, expressed 57.18, gap 14.32, risk 35.0, tipping
point 13.0, outlook 48.8, public number 57) on all six passive seeds. This
lane ships the design's default values and does **not** apply the retune:
the values belong to the Dynamics lane's tunables and change the per-turn
dynamics, so it is the merge's (or the harness owner's) decision. The
Dynamics lane's own notes report the same two formula findings
(organization, falsification) independently.

## 1. What the bootstrap seeds

- Segments: grievance, real support, organization and falsification at their
  §2.3 equilibria given the inherited fear and injustice; fear 36/32/30/32/31/40/50
  and injustice 20/15/10/25/10/5/50 (never below the memory floors); coverage
  and restricted from `SocietyInputs.opening` (restricted = flagged + travel
  bans + detained + listed; §2's own lists are empty); withdrawal 0.
- National: `informationQuality` 50; `gapBelief` = the national gap;
  `tippingPoint` = the lower of the national and the capital route (§2.7's
  search, implemented here, with the capital's cell pools D = 100 − real + dev);
  `cascadeRisk` = clamp(100·(1 − X*/20)); `cascadeOutlook` after 8 turns of
  unrenewed fear (fear toward its floor, injustice toward its memory floor:
  the Cascade lane's `outlookState`); the estimate and its band from the
  Cascade lane's turn-0 fallback (no survey is valid, no assessment yet: real
  = truth − `assessmentBias` (2), band ±`assessmentHalfWidth` (16), fear and
  organization the truth); stage quiet; clock and holds 0.
- Public number: `popularSupport` = round(national expressed) through
  `applyStat`; `popularSupport0` and `lastPublicWritten` = that value;
  `publicShock` 0.
- Regions (sorted ids): L0 = the region's `popularLoyalty`; E0/R0/G0 = §2.3's
  regional aggregates over `SocietyGeography.mix` with the cells' deviations;
  `lastLoyaltyWritten` = loyalty; `effort` = L0; `regionShock`,
  `regionRepression`, `pent` 0; every cell 0.
- Levers: `SocietyState()`'s defaults (welfare 2, Portal 1, equal hearing off,
  protest learning 5, floors active, no benefits, shifts or timed terms).
- `readings`: the inherited Year 103 survey, one per segment, turn 0, value =
  real − 2, half-width = 1.64 × (2 + fear/25) × 1.3 × band factor (1.0 at IQ 50)
  × 1.5; `surveyTurns` empty.
- A bare game (no regions): one pseudo-region `zone_1` carrying the national
  shares (d = 1 for every segment, mix = national shares, dev = 0), anchored to
  the public number. In `TurnPipelineTests`' bare game the public number goes
  50 → 53 (real 44.8, expressed 52.8).

`SocietyService.openingModel(game:)` returns the solved `SocietyOpeningModel`
term by term; `calibrationReport()` prints it beside §2.12 (used for this note).

## 2. Calibration report (live game, design defaults, seed 42; identical on 99, 1, 2, 3, 4)

Per segment: computed (§2.12).

| Segment | real | expressed | falsif. | grievance | org | θ | C_s | corruption idx |
|---|---|---|---|---|---|---|---|---|
| urbanMiddle | 38.9 (43.8) | 49.6 (59.9) | 10.7 (16.1) | 61.1 (55) | 100 (27.3) | 11.6 (29.8) | 49.5 | 49.1 |
| workers | 39.4 (41.9) | 47.9 (56.7) | 8.5 (14.7) | 60.6 (58) | 100 (34.0) | 8.0 (24.5) | 48.2 | 46.5 |
| rural | 38.7 (44.2) | 45.3 (55.8) | 6.5 (11.5) | 61.3 (56) | 100 (24.8) | 10.0 (28.8) | 53.0 | 56.0 |
| youth | 33.8 (33.9) | 44.4 (51.6) | 10.6 (17.6) | 66.2 (65) | 100 (33.8) | 4.5 (21.0) | 49.6 | 49.2 |
| entrepreneurs | 52.2 (52.1) | 58.5 (63.4) | 6.3 (11.2) | 47.8 (46) | 100 (24.2) | 18.4 (37.3) | 48.4 | 46.9 |
| retirees | 51.4 (56.1) | 58.0 (67.8) | 6.5 (11.7) | 48.6 (45) | 73.7 (15.4) | 21.8 (36.4) | 50.7 | 51.5 |
| periphery | 20.9 (20.3) | 39.7 (39.7) | 18.7 (19.4) | 79.1 (78) | 100 (30.7) | 14.0 (31.3) | 52.4 | 54.7 |

National: real **39.58** (42.9 ± 0.5, miss), expressed **48.35** (57.1 ± 0.5,
miss), gap **8.77** (14.3), grievance 60.42 (56.7), organization 97.6 (28.2),
fear 33.62 (33.6), coverage 38.75 (38.5 ± 1, pass), σ 1.265 (1.54), X* 0.25 on
both routes (13.25 / 13.0), risk **98.8** (35 ± 2, miss), outlook 98.8 (49),
IQ 50 (50 ± 1, pass), public number **48** (57).

Live inputs the closed form read: food 37.5, jobs 10, youthJobs 80, prices 25,
inequality 20, welfare 30, **growth 3.0** (gdpHistory at bootstrap is
[95, 97, 98, 100, 100, 100]); first secretaries **zone_1 60, zone_2 45, zone_3 55,
zone_5 35**, vacant zone_4/6/7 at 55; Government ministers' mean corruption 45
(term 0); `trade_unions` holder competence 60 / corruption 60 (neutral);
`youth_league` holder 70 / 50 (capable: youth −2, organization growth ×0.8);
no campaign; `wealthVisibility` 0; both society laws at default (periphery +5).

### Terms whose §2.3 definition cannot reproduce §2.12

1. **Organization** (`org += 8.5·channel·g/100·… − (0.02 + orgRate + disruption/25)·org`).
   With `SocietyInputs.opening.disruption` 0.2 (§3.4: "about 0.2 points a turn")
   the decay rate is 0.028 against growth 2.1–5.4 a turn, so the equilibrium is
   74–192 and clamps at 100 in six segments. §2.12's column implies a total
   decay of 0.13–0.19 a turn. This lowers every θ by 15–19 points and puts
   the tipping point at 0.25%: risk 98.8. It is independent of the bootstrap:
   the Dynamics lane's step drives organization to the same clamp (+4 a turn
   from §2.12's values). Disruption that would reproduce §2.12's org column
   exactly (at §2.12's grievance): 3.78 / 3.12 / 2.38 / 3.10 / 3.14 / 2.60 / 3.82
   (not recommended, see 3).
2. **Falsification pressure's coverage factor** (`(0.3 + 0.7·coverage/100)`). It
   is about 0.45–0.75 at the opening and halves the gap: 8.8 nationally. With
   the factor removed (coverage base 1.0) the design's own scale 0.55 gives the
   table's gap (14.3 at scale 0.547), and the per-segment falsification lands
   within 1.5 of §2.12 for five segments (rural +1.5, periphery +5.5). The
   calibration model behind §2.12 evidently had no coverage factor.
3. **Grievance level.** Two live inputs differ from §2.12's stated assumptions:
   the seated first secretaries' corruption (60/45/55/35 vs the assumed 40)
   raises C_s by 2–10 points and lowers national real support by 3.27; growth
   reads 3, not 5, because `GameBootstrapService.recordAllStatHistory()`
   appends a sixth gdpHistory entry before the society seed (real −1.25). With both set to
   §2.12's assumptions the closed form gives grievance 55.0/57.7/55.7/61.6/40.8/45.6/78.1
   (table 55/58/56/65/46/45/78) and national real 44.10: §2.3's grievance
   reproduces five rows, misses youth by −3.4 (−2 of it is the live capable
   youth-league holder §2.12 did not assume) and entrepreneurs by −5.2.
4. **§2.12 is not self-consistent on real support**: its real column is not
   100 − grievance (urbanMiddle 43.8 vs 45, youth 33.9 vs 35, entrepreneurs 52.1
   vs 54, retirees 56.1 vs 55, periphery 20.3 vs 22). Fitting grievance to the
   table gives national real 43.27; fitting real gives grievance 57.14 (table
   56.7). The retune fits real (the binding check).
5. **The capital route** (§2.7, "with its cells' D and θ"): zone_1's first
   secretary at corruption 60 against C_s ≈ 49 gives zone_1 deviations of
   urbanMiddle +7.1, youth +6.4, entrepreneurs +8.4, so the capital route is the
   binding one (13.0 vs national 14.0 under the retune). §2.12's "capital 13.0"
   equals the no-deviation value.

Everything else reproduces: θ's formula on §2.12's own values gives its θ
column to 0.1; the tipping-point search on §2.12's values gives exactly 13.25
(national) and 13.0 (capital, no deviation); σ 1.541; fear 33.6.

## 3. A verified retune (the merge's decision; values for the owners' files)

| Tunable (owner) | Design | Retune | Why |
|---|---|---|---|
| `societyOrgDecay` (Dynamics) | 0.02 | **0.16** | §2.12's org implies a total attrition of 0.13–0.19 a turn |
| `societyFalsificationCoverageBase` (Dynamics) | 0.3 | **1.0** | §2.12's falsification is the formula without the coverage factor; scale stays 0.55 |
| `societyStructuralBase` (Dynamics) | 27/25/14/12/23/4/17 | **22.06/22.50/8.54/11.88/23.09/−0.66/17.61** | grievance = 100 − §2.12's real on the live board (governors 60/45/55/35, growth 3) |

Result with exactly these values (seeds 42, 99, 1, 2, 3, 4 identical; the
opening draws nothing and the board's seating is fixed):

| | real | expressed | gap | org | X* nat / cap | risk | outlook | estimate | public |
|---|---|---|---|---|---|---|---|---|---|
| retune | 42.86 | 57.18 | 14.32 | 24.3 | 14.00 / 13.00 | 35.0 | 48.8 | 36.3 ± 10.6 | 57 |
| §8.5 / §2.12 | 42.9 ± 0.5 | 57.1 ± 0.5 | 14.3 | 28.2 | 13.25 / 13.0 | 35 ± 2 | 49 | — | 57 |

Per segment under the retune (decay 0.157): real = the table exactly;
expressed 58.4/56.0/57.2/50.0/62.6/68.7/45.2 (table 59.9/56.7/55.8/51.6/63.4/67.8/39.7);
org 28.9/29.9/17.2/29.9/22.2/11.3/32.8 (27.3/34.0/24.8/33.8/24.2/15.4/30.7);
θ 29.4/25.5/30.7/22.0/37.8/37.4/30.8 (29.8/24.5/28.8/21.0/37.3/36.4/31.3).
BootstrapCalibrationTests' soft per-segment check (±1.5) would still miss
youth expressed (−1.6) and periphery expressed (+5.5). The bare game under the
retune opens at real 48.1, expressed 61.1, risk 25 (its pseudo-region has no
board: governors 40, growth 5).

What the retune costs, for whoever adopts it:
- Organization relaxes in about 6 turns instead of 36, so §4's `orgRate`
  (0.0005·Δcoordination) and §3's disruption move the equilibrium ~6× less
  than at 0.028. Alternative with the same opening and the slow dynamics:
  `societyOrgGrowthBase` 8.5 → about 1.5 (1.66 gives org 28.2, risk 41 with
  decay 0.02); the incident boost (+0.3·m/5) then weighs ~6× more.
- With coverage base 1.0, coverage reaches falsification only through the fear
  floor (0.25·coverage). Keeping the factor instead needs scale 0.94 and puts
  the periphery's falsification at 32 (expressed 52.6 vs 39.7).
- The structural bases absorb the live board. If the content pass seats first
  secretaries nearer corruption 40, re-fit them (`openingModel(game:)` prints
  the residuals); with §2.12's assumed board the default bases are within ~1 of
  the table except youth and entrepreneurs.
- Per-segment disruption 2.4–3.8 in `SocietyInputs.opening` reproduces §2.12's
  organization exactly, but contradicts §3.4's 0.2 and ruling R4, and P2's
  funnel would overwrite it with its own ~0.2.

## 4. Merge reconciliation (duplicated formulas)

`SocietyOpeningModel` re-implements, for the opening only:
- **Dynamics**: stress indices, corruption index, g*, the standing-flow
  equilibrium (g = g* + 4·flow), real target, organization and falsification
  equilibria, dev[r][s]. Mirrors the Dynamics lane's partial code on law tables,
  mass organizations, `campaign.isActive` and no campaign factor inside dev.
  One deliberate difference: with no board seated k_fin is neutral (leak 100);
  the Dynamics lane reads `financeLeakPercent` = 0 there (k_fin 1.15). Neither
  matters at welfare 2.
- **Cascade**: θ, σ, F, the X* search (0.25 steps to 60), both routes, risk,
  the outlook projection, the estimate fallback. The Cascade lane reads dev from
  `state.cells[r]["<segment>.dev"]` (0 when absent); the bootstrap writes no
  such key (cells hold participation only, all 0), so until Dynamics writes
  them the Cascade's turn-1 capital route uses dev 0 and comes out a little
  higher than the stored tipping point.
- **Instruments**: the survey σ and band factor (their tunable names).
- **Ledgers**: the regional aggregate. **Replace `openingAnchorValues`' body
  with `regionalAnchorValues(state, regionId:game:)`** (Ledgers lane's
  contract), so the anchors and the ledger read one function. Today the
  Ledgers' `ledgerDeviation` returns 0 while these anchors include dev: if the
  merge keeps both as they are, zone_1's loyalty jumps by about +3 on turn 1
  (0.5·Σ mix·dev = 2.7; every region moves by its own 0.5·Σ mix·dev). The
  Ledgers' pseudo-region uses zone_1's mix; §2.10 and the Cascade lane use the national shares (this
  lane too); pick one.

## 5. Requests to files this lane does not own

1. **Models/Society.swift**: add `realSupport0: [String: Double] = [:]` (per
   segment) for the Ledgers' sector-morale anchor (their note 4), and
   `industrialCapacity0` / `agriculturalOutput0: [String: Double] = [:]` (per
   region) for the Dynamics lane's decline term. Bootstrap lines, ready:
   ```swift
   for segment in SegmentId.allCases { state.realSupport0[segment.rawValue] = state[segment].realSupport }
   // in the regions loop:
   if let region = game.regions.first(where: { $0.regionId == zone }) {
       state.industrialCapacity0[zone] = Double(region.industrialCapacity)
       state.agriculturalOutput0[zone] = Double(region.agriculturalOutput)
   }
   ```
   Until then the Ledgers read §2.12's literal real column: at design defaults
   it is off by up to −5.5 (rural), so the opening sector morale moves.
2. **GameBootstrapService.createNewGame**: `recordAllStatHistory()` runs before
   the society seed, so the turn-0 sparkline shows `popularSupport` 50 and the
   gdpHistory has six entries (growth 3 at the seed). Move the seed above it or
   record popularSupport again after it.
3. **Dynamics / economy owners — the growth transient**: `processEconomy`
   appends gdpIndex before slot 19f, so with a flat economy the growth index
   reads 2 on turn 1 and 0 from turn 2: the seeded ramp [95, 97, 98, 100, 100]
   ages out and national g* rises by about 1.9 (0.626 × 3) within two turns,
   pulling real support down about 2 over the first ~8 turns whatever the
   bootstrap does. §2.12's "growth 5" is that ramp.
4. **Cascade lane**: `societyThresholdBase` is now a BalanceConfig static here
   (§2.10's Segments group); point `CascadeBorrowed.thresholdBase` at it.
5. **Harness lane (BootstrapCalibrationTests)**: at design defaults the four
   national cases fail as in section 2; with section 3's retune they pass,
   except the soft per-segment check (youth and periphery expressed).

## 6. Tunables (Config/BalanceConfig+SocietyBootstrap.swift)

Keep: `societyOpeningFear`, `societyOpeningInjustice`,
`societyOpeningInformationQuality` (50), `societyThresholdBase`.

Delete at the merge (exact copies, same name, type and default as the owner's
file at this commit; the bootstrap then reads the owners' values):
- Dynamics: `societyFearDecay`, `societyChannelCapacity`, `societySophistication`,
  `societyGrievanceWeights`, `societyStructuralBase`, `societyGrievanceDriftDivisor`,
  `societyGrowthReliefScale`, `societyGrowthLookback`, `societyGrowthIndexMin/Max`,
  `societyStressFoodPivot/Scale`, `societyStressJobsPivot/Scale`,
  `societyYouthJobsMultiplier/Glut`, `societyStressPricesPivot/Scale`,
  `societyShelvesPivot/Weight`, `societyStressInequalityPivot/Scale`,
  `societyWelfareIndexBase/Step/ReferenceLevel/CrisisPenalty/StrainThreshold/StrainPenalty`
  (`societyWelfareIndexStep` is also the Levers lane's), `societyFinanceSkimWeight/Min/Max`,
  `societyCorruptionWeights`, `societyCorruptionPivot`, `societyGovernorCorruptionVacant/NoBoard`,
  `societyCorruptControlThreshold`, `societyInjusticeGrievanceWeight`,
  `societyRestrictedGrievanceWeight`, `societyWatchedGrievance/Pivot`,
  `societyRaidsGrievance`, `societyLawGrievanceTerms`, `societyLawOrgGrowthMultipliers`,
  `societyMassOrg*` (9), `societyRoleOffsets`, `societyInterceptionDivisor`,
  `societyRegionRepressionThetaWeight`, `societyFearCoverageFloor/InjusticeFloor`,
  `societyFearRiseDivisor`, `societyInjusticeDecay`, `societyMemoryFloors`,
  `societyOrgGrowthBase/Decay/DisruptionReference`,
  `societyFalsificationScale/FearExponent/CoverageBase/Cap`.
- Cascade: `societyThresholdFearWeight/OrgWeight/InjusticeWeight`,
  `societyCascadeTermDivisor`, `societyCascadeThetaMin/Max`, `societyCascadeKappa`,
  `societySurpriseMax/Exponent`, `societyCascadeTippingStep/Max`,
  `societyTippingReference`, `societyOutlookTurns`.
- Instruments: `societyBandFactorBase/Slope`, `societyReadingBandZ`,
  `societySurveyBias/Noise/FearDivisor/DesignEffect/InheritedBandFactor`.

Not defined: `societyAnniversaryQuietTurns` (the bootstrap has no anniversary
logic; the Cascade lane defines it, so a third copy would only collide).

## 7. Tests

Build clean. On a cloned simulator: TurnPipelineTests 2/2, DeterminismTests
4/4, HeirHandoverTests 5/5 green.

`SimulationBalanceTests/testPassiveCollapseBaseline`, passed, run three ways
(separate builds, separate cloned simulators; about 30 s each):

| Build | Opening public number | Result |
|---|---|---|
| this commit (design defaults) | 48 | median 17.5 [42:30 99:31 1:15 2:16 3:12 4:19] |
| with section 3's retune | 57 | median 17.5 [42:30 99:31 1:15 2:16 3:12 4:19] |
| public number left at 50 (860ee3e's behaviour) | 50 | median 17.5 [42:30 99:31 1:15 2:16 3:12 4:19] |

Identical on every seed. A probe confirmed the opening really differs
(48 / 57 / 50) and the paths differ, but in this branch the old engine still
writes `popularSupport` (+2 a turn under DoNothing: 48 → 50, 52 … on seed 42)
and passive games end through the plenum or the standing collapse, not
through the public number. The window only starts to feel the opening once
the Ledgers lane makes society the public number's one writer and the old
writes go (8.2.5).
