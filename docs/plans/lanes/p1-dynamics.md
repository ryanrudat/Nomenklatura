# Lane notes: Society dynamics (§2.3, §2.4)

Branch `worktree-wf_40dd00e2-d38-1`, cut from 860ee3e. Files owned:
`Nomenklatura/Nomenklatura/Services/SocietyService+Dynamics.swift` and
`Nomenklatura/Nomenklatura/Config/BalanceConfig+SocietyDynamics.swift` (new).
Nothing else was edited. The stubs' eight signatures are unchanged.

## How impulses land (read this before wiring another lane to them)

§2.3 adds a step's impulse flows after each field's drift ("grievance +=
(g* − grievance)/4 + impulses", "falsif += (m·target − falsif)/2.5 +
m·impulse"), which is what makes a sustained flow d move the equilibrium by
d × the drift divisor (§2.1). So:

- `applyPendingImpulsesAndTerms` drops expired timed terms, decays
  `regionRepression` 15%, then lands every queued impulse: the local and
  national terms at once (lists, `regionRepression`, `pent`, threshold
  shifts, the eliteLoyalty and internationalStanding carries, IQ, the file
  meter), and the segment flows into a transient per-step stash
  (`DynamicsFlowStash`, keyed by game and turn, never saved). Then the
  protest-learning step.
- `updateGrievance`, `updateFearInjusticeRestricted`, `updateOrganization`
  and `updateFalsification` each take their component of the stash and add
  it after their drift (fear saturates by (1 − fear/100), falsification is
  × m_s, injustice never goes below an active memory floor).
  `updateFalsification` clears the stash.
- `landImpulse(_:in:inputs:game:)` (internal) applies one impulse in full
  immediately, for a caller outside that sequence. A concession landed this
  way does not count toward that step's `protestLearning`.

## What this lane exposes

| Symbol | For | What it is |
|---|---|---|
| `state.cells[r]["<segment>.dev"]` | Cascade, Incidents, Ledgers | dev[r][s], written by `recomputeCells` every step, merged into the cascade's dictionary (P and `.D` keys untouched). Σ_r d·dev = 0. |
| `storedCellDeviation(_:regionId:segment:)` | Incidents' `cellGrievance`, Ledgers' `ledgerDeviation` | reads the stored dev (0 before the first step). |
| `storeCellDeviations(_:inputs:game:)` | Bootstrap | writes the same `.dev` keys at seed, so the opening anchors (E0, R0, G0) read the figure the step will. |
| `derivedCells(_:inputs:game:)` | anyone | pure: dev, g = clamp(g_s + dev), D = clamp(100 − real_s + dev), θ offset 0.2·regionRepression_r. |
| `SocietyService.economyAnchorsKey` = `"society_economy_anchors"`, `economyAnchors(game:)`, `recordEconomyAnchors(game:)` | Bootstrap | each region's industrialCapacity / agriculturalOutput anchor for the decline term. `SocietyState` has no field for them, so they live under this `game.variables` key. The step records them once when absent (first society step); the bootstrap should call `recordEconomyAnchors` at seed for exactness. |
| `stressIndices(game:)` | Grid, tests | keys `food`, `jobs`, `youthJobs`, `prices`, `inequality`, `welfare`, `growth` (−6…8), `corruption.<segment>`. Reads the saved welfare level and expectation; the step uses its working copy's. |
| `liveTimedTerm(for:in:turn:)`, `zoneShares(of:zones:)` | anyone | R15 sum in sorted source order (filtered by `turn` when given); d[s][r] as fractions over the game's zones, renormalized. |
| `SocietyImpulseFlows`, `SocietyCellTerms` | — | value types for the above. |

## State fields this lane reads that another lane writes

- `state.cells[r][<segment raw>]` (Cascade): participation P %, for
  reveal = min(0.8, 4·P_nat/D_nat) and mobilized_s = min(1, P_s/D_s), with D
  from real support (100 − real), as the brief specifies.
- `state.incidents` (core `recordHistory`, from Incidents' `drawIncidents`):
  last turn's (`turn == game.turnNumber − 1`) `.visible` own-segment
  incidents add 0.3·m/5 each to organization, capped +2 a turn.
- `state.welfareLevel`, `state.welfareExpectation` (Levers): the welfare index.
- `state.portalResponsiveness` (Levers): protest learning's 0.5·max(0, r − 1).
- `state.memoryFloorActive` (Levers, the reassessment): lifts the Year-99 floors.
- `state.benefitWatch`, `state.lawList` (Levers add; this lane adds/removes Δ
  for `restriction`/`release`, decays both 10% a turn and sums them into `restricted`).
- `state.timedTerms` (every writer through `setTimedTerm`; Levers' benefits
  arrive as `benefit_<segment>` terms).
- Bootstrap anchors for industrialCapacity / agriculturalOutput: not in
  `SocietyState`; see `economyAnchorsKey` above.

## State fields this lane writes that others read

- Every `SegmentState` field except `withdrawal`; `coverage` is set each turn
  from `inputs.coverage` (53/39/22/51/42/24/65), never §2.12's column.
- `state.cells[r]["<segment>.dev"]`.
- `state.regionRepression` (+I_loc per `visibleRepression`, every zone for a
  national act).
- `state.pent[r]` += 0.25·I_loc per `quietPreemption` with a region.
- `state.thresholdShifts` += (segment nil, −0.5·I_s(headline), untilTurn =
  turn + 3) per concession: live four steps. The cascade prunes expired ones.
- `state.informationQuality` += I for `informationShock` (national) and
  += 0.1·I for `consultation`, clamped 5–95 (the Instruments lane adds none).
- `state.protestLearning`: PL·0.95 + 3·concessions + 0.5·max(0, r − 1).
- `state.peripheryFileMeter` (resets past 5; the file queue is `// P7`).
- `state.statCarry` via `Game.applyCarried`: `internationalStanding`
  −0.1·I per coercive impulse on the periphery, `eliteLoyalty` −I/6 per concession.
- `JudgmentLedger.record(kind: "periphery_restricted")` once per ruler, when
  the periphery's `restricted` reaches 25.

## Double-counting guards for the merge

1. **Visible incidents → organization.** This lane adds +0.3·m/5 (cap +2)
   from last turn's visible incidents, as its brief specifies. The Incidents
   lane's `resolveIncidentEffects` adds the same bump for this turn's.
   Keep exactly one.
2. **Preempted incidents → pent.** The Incidents lane enqueues
   `quietPreemption` (I = m) and also adds pent +0.25·m itself; this lane's
   `quietPreemption` row adds pent +0.25·I_loc too (§2.4, needed for §3.7's
   and §6's discrete acts). Keep this lane's: the Incidents lane should drop
   its own pent add, or call `landImpulse` instead of `enqueue` (that also
   satisfies SocietyServiceTests case 3, which checks pent right after
   `resolveIncidentEffects`).
3. **Protest learning** is computed inline here with the Levers lane's
   constants; the Levers lane's `nextProtestLearning` is the same formula.
   Use one.
4. **Withdrawal** is not touched here (Incidents decays it).

## Calibration findings (frozen `SocietyInputs.opening`, not corrected here)

Probed on a bootstrapped game (stub bootstrap = §2.12's literals), society
step only, inputs frozen:

- **Organization runs away.** `inputs.disruption` is 0.2 for every segment;
  as a rate (R4) that is 0.2/25 = 0.008 a turn, so total decay is 0.028·org
  against growth 8.5·channel·g/100 (workers ≈ 4.9). Equilibria are above
  100; in the probe organization went 27→43→80 (urbanMiddle) over 0, 4 and
  16 turns. §2.12's org column implies opening disruption of about
  urbanMiddle 3.8, workers 3.1, rural 2.4, youth 4.0, entrepreneurs 3.1,
  retirees 2.6, periphery 3.8 (points a turn at org 25, massOrgFactor 1).
  The 0.2 looks like a rate typed where points were meant. The bootstrap's
  closed-form organization (and so θ, the tipping point and risk 35 ± 2)
  depends on this row. **Owner of `SocietyInputs.opening`: please check.**
- **Falsification settles below §2.12.** pressure = (fear/100)^0.7·(0.3 +
  0.7·coverage/100) gives equilibria near 9 (urbanMiddle), 8 (workers), 6
  (retirees) against §2.12's 16.1, 14.7, 11.7; only the periphery matches
  (≈ 19). National expressed settles near 51–52, not 57.1, so
  BootstrapCalibrationTests' expressed 57.1 ± 0.5 (and the public number
  57) cannot be met from these inputs with these formulas. In the probe
  national expressed fell 57.2 → 50.7 in four frozen turns from the stub's
  literal opening.
- Grievance targets track §2.12 within a few points; the live game's first
  secretaries are more corrupt than §2.12's assumed 40, which lifts the
  corruption index (rural 56 in the probe), so the bootstrap's re-solve
  from the live game will move the opening table.

## Tunables defined (`BalanceConfig+SocietyDynamics.swift`)

Names marked (shared) are also defined, same type and value, by the lane in
brackets: delete one copy at merge.

- Segments: `societyFearGain`, `societyInjusticeGain`, `societyFearDecay`
  (Bootstrap), `societyRealLag`, `societyChannelCapacity` (Bootstrap),
  `societySophistication` (Bootstrap), `societyToolReactions`.
- Stress: `societyGrowthLookback` (Bootstrap), `societyGrowthIndexMin/Max`,
  `societyStressFoodPivot/Scale` (Bootstrap), `societyStressJobsPivot/Scale`,
  `societyYouthJobsMultiplier/Glut` (Bootstrap), `societyStressPricesPivot/Scale`,
  `societyShelvesPivot` (Bootstrap), `societyShelvesWeight`,
  `societyStressInequalityPivot/Scale`, `societyWelfareIndexBase`,
  `societyWelfareIndexStep` (Levers, Bootstrap), `societyWelfareReferenceLevel`,
  `societyWelfareArrearsCrisis` / `Warning` / `WarningTreasury` (named as the
  Bootstrap lane reads them), `societyFinanceSkimWeight` (Bootstrap) / `Min` /
  `Max`, `societyCorruptionWeights` (Bootstrap; key `campaignCorruptChair`),
  `societyCorruptionPivot`, `societyCorruptionMinisterPivot`,
  `societyGovernorCorruptionVacant` / `NoBoard`, `societyCorruptChairThreshold`.
- Grievance: `societyGrievanceWeights`, `societyStructuralBase`,
  `societyGrievanceDriftDivisor`, `societyGrowthReliefScale` (all Bootstrap),
  `societyInjusticeGrievanceWeight`, `societyRestrictedGrievanceWeight`,
  `societyWatchedGrievance` / `Pivot` (Bootstrap), `societyRaidsGrievance`,
  `societyReligiousLawTerm` (Bootstrap), `societyAssemblyLawGrievance`,
  `societyLawOrgGrowthMultipliers`, `societyMassOrgTerms` / `Factors`
  (Bootstrap), `societyMassOrgCompetence`, `societyMassOrgCleanCorruption`,
  `societyMassOrgCorruptCorruption`.
- Regions: `societyRoleOffsets`, `societyDeclineGrievance`,
  `societyInterceptionDivisor` (all Bootstrap), `societyRegionRepressionDecay`,
  `societyRegionRepressionThetaWeight` (Bootstrap).
- Fear, injustice, restricted: `societyFearCoverageFloor` / `InjusticeFloor`
  (Bootstrap), `societyFearRiseDivisor`, `societyInjusticeDecay`,
  `societyMemoryFloors` (Bootstrap; flat), `societyMemoryFloorsPermanent`,
  `societyListDecay`.
- Organization: `societyOrgGrowthBase`, `societyOrgDecay`,
  `societyOrgDisruptionReference` (all Bootstrap), `societyOrgDecayFloor`,
  `societyOrgIncidentGain` / `Cap`.
- Falsification: `societyFalsificationScale`, `FearExponent`, `Cap`
  (Bootstrap), `societyFalsificationCoverageBase`, `DriftDivisor`,
  `societyRevealWeight` / `Max`.
- Impulses: `societyImpulseEffects`, `societyNewsReach`,
  `societySpreadCutPerDelete` (Cascade), `societyPeripheryStandingCost` /
  `DiasporaCost`, `societyVictimFileMeter`, `societyPeripheryJudgmentRestricted`.
- Protest learning: `societyProtestLearningDecay`,
  `societyProtestLearningPerConcession`, `societyPortalLearning` (Levers).

Not defined here: `societyAnniversaryQuietTurns` (this lane runs no
anniversary logic; the Cascade and Incidents lanes both define it),
`societyPlatformExposure` and `societyThresholdBase` (§2.10's Segments group,
read only by Instruments/Incidents/Cascade).

## Requests to other lanes

- **Bootstrap:** call `storeCellDeviations(&state, inputs:, game:)` and
  `recordEconomyAnchors(game:)` at seed; `activeAntiCorruptionCampaign?.isActive`
  (not `!= nil`) is what this lane reads for "while the campaign runs".
- **Incidents:** `cellGrievance` → `state[segment].grievance +
  storedCellDeviation(state, regionId:, segment:)`; see guards 1 and 2.
- **Ledgers:** `ledgerDeviation` → `storedCellDeviation`.
- **Incidents (reaction rows):** account freezes' capital-flight weight ×2
  and family pressure's youth emigration weight ×0.8 (§2.2) are incident
  weights, not here.
- **Integrator:** the `societyToolReactions` source keys are provisional
  until §3/§6 fix their impulses' `source` strings; `restriction` / `release`
  route to the benefit watch list when `source` contains "benefit", else to
  the religious-law register.
- KNOWN DRIVERS lines from this lane are words only (§7.1.6: no magnitudes).
