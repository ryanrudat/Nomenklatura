# Lane notes — P1 society model

Notes from the P1 lanes for the integrator and the other lanes. Each lane
appends its own section; nothing here is a change to another lane's file.

## Ledgers lane (Services/SocietyService+Ledgers.swift, Config/BalanceConfig+SocietyLedgers.swift)

Branch `worktree-wf_40dd00e2-d38-4`, cut from 860ee3e. Two commits: the
lane (0eccffa) and a fix pass on top of it. The other lanes' branches named
below were read (not edited) at the time of the fix pass, to line up names
and seams; re-check them at merge.

### 1. CONFLICT: the stage drain is applied by two branches

`applyStabilityChange` subtracts the stage drain (quiet 0, stirring 0,
spreading 1, mass 2, uprising 4) from the clamped incident term, reading
`state.stage` that `updateStageAndSquare` set earlier in the same step, and
lands the total through `statCarry`. That is this lane's brief, and the
skeleton's header for the Ledgers file ("the only writes the society step
makes to Game stats: the stability change (routine unrest, incident
impacts, stage drain, through `statCarry`)").

The Cascade lane's branch (`worktree-wf_40dd00e2-d38-3`) also applies it,
inside `updateStageAndSquare`:

```swift
let drain = stageDrain(stage)
if drain > 0 {
    game.applyCarried(-drain, to: "stability", carry: &state.statCarry)
}
```

and its LANE-NOTES asks the Ledgers lane not to. **Merged as they stand,
stability drains twice** (−2 / −4 / −8 a turn at spreading / mass /
uprising). Keep exactly one:

- Recommended: delete those four lines in `SocietyService+Cascade.swift`,
  and in `SocietyService+Ledgers.swift` replace
  `LedgerBorrowed.stageDrain[state.stage] ?? 0` with
  `stageDrain(state.stage)` (the Cascade lane's helper over
  `societyStageDrains`), so one table and one writer remain.
- Or delete the `drain` term here (one line) and keep the Cascade copy.

A test worth adding to `SocietyServiceTests`: at spreading with no
incidents, Δstability over two steps is exactly −1 (+0.5 − 1 a turn).

### 2. Constants borrowed from other lanes' tunables: collapse at merge

§2.10 puts the stability formula's constants in the "Incidents" group and
the stage drains in the "Cascade" group, and those lanes declare them. This
lane therefore declares none of those names (the merge compiles) and reads
private copies in `LedgerBorrowed` (top of the Ledgers file), the same
pattern as the Cascade lane's `CascadeBorrowed`. After the merge, point each
at its owner and delete the enum:

| `LedgerBorrowed` | Owner's static (lane) |
|---|---|
| `routineUnrest` 1.0 | `BalanceConfig.societyRoutineUnrest` (Incidents) |
| `quietRecoveryMax` 0.5 | `BalanceConfig.societyQuietRecoveryMax` (Incidents) |
| `incidentStabilityCap` 4 | `BalanceConfig.societyIncidentStabilityCap` (Incidents) |
| `suppressedStabilityWeight` 0.1 | `BalanceConfig.societySuppressedStabilityWeight` (Incidents) |
| `incidentImpact[type]` | `BalanceConfig.societyIncidentTypes[type.rawValue]?.stabilityImpact` (Incidents) |
| `stageDrain[stage]` | `stageDrain(_:)` / `BalanceConfig.societyStageDrains` (Cascade) |

0eccffa declared `societyRoutineUnrest`, `societyQuietRecoveryMax` and
`societyIncidentStabilityCap` in this lane's tunables file; the Incidents
lane declares the same three, which would have been a redeclaration error at
merge, so the fix pass moved them out. The names this lane does declare
(`societyLedgerDecay`, `societyInstabilityOrgDivisor`,
`societyInstabilityMobilizationWeight`, `societyInstabilityShockDivisor`,
`societyMoraleWithdrawalDivisor`, `societySectorConstituency`) collide with
no other lane's.

### 3. The cells' deviations: one line to wire, and it must be wired

Every regional aggregate (expressed, real, grievance for the instability
term) and every self-anchor goes through `ledgerCellDeviations(_:game:)`,
which returns no deviations on this branch. The Dynamics lane derives
dev[r][s] without storing it; at merge make the body:

```swift
derivedCells(state, inputs: buildInputs(game: game), game: game)
    .mapValues { $0.mapValues(\.deviation) }
```

This is required, not cosmetic: the Bootstrap lane's anchors
(`SocietyOpeningModel.regionalAggregates`) already include its
deviations, so until the seam is wired each region's loyalty sits
0.5·Σ_s mix·dev[r][s] off its opening value from turn 1 on (effort by the
full Σ mix·dev). Once wired, check that the Bootstrap lane's dev[r][s] at
turn 0 equals `derivedCells`' (same role offsets, governor corruption and
local terms), or the same offset reappears. SocietyServiceTests case 8
(the instability term and effort_r equal today's values at bootstrap)
catches both.

The formulas match the Bootstrap lane's `regionalAggregates`: expressed
− 0.5·dev, real − dev, grievance + dev, unclamped, over `SocietyGeography.mix`
in `SegmentId.allCases` order; organization, withdrawal and mobilization
without dev. A bare game's pseudo-region (`game.regions` empty) carries the
national shares, as the Bootstrap lane gives it (0eccffa used zone_1's mix
there, the fix pass corrected it). `regionalAnchorValues(_:regionId:game:)`
returns the anchors computed exactly as the ledger compares against them,
for the bootstrap or a test.

### 4. Sector morale's per-segment anchor: `game.variables["society_ledger_real0"]`

`sectorMoraleBasis` needs each constituency's real support at the opening.
`SocietyState` keeps per-region anchors only, `realHistory` is national,
and the inherited Year 103 survey is pruned after 12 turns. §2.12's literal
column would not do either: the bootstrap solves the equilibria from
`SocietyInputs.opening`, and the Dynamics lane reports per-segment
grievance targets up to about 1 point off §2.12 (rural 54.9 vs 56), enough
to move the opening agriculture basis by a rounding point.

So the regional-ledger step records, once, each segment's real support from
the state as saved before the step: the step works on its own copy and
saves once at the end, so on the first step that is the bootstrap's. It is
JSON (`SegmentId` raw value → value, sorted keys) under
`SocietyService.ledgerOpeningRealKey`. Before the first step
`sectorMoraleBasis` reads zero movement, so it equals `popularSupport0`.
No RNG, deterministic, read-only outside the step. This replaces the
§2.12 literal table 0eccffa carried.

At integration the better home is a `SocietyState` field (say
`segmentReal0: [String: Double]`) that the bootstrap fills; then swap
`ledgerOpeningReal(game:)` to read it and drop the key and
`recordOpeningRealIfNeeded`.

### 5. Readers (wired by the Integration lane; one correction)

- `RegionSecessionService.calculateInstabilityScore` (:119): the
  Integration lane's branch reads `Int(SocietyService.shared.instabilityTerm(regionId:game:))`.
  The term is fractional once anything moves, so use
  `Int(SocietyService.shared.instabilityTerm(regionId: region.regionId, game: game).rounded())`.
  Equal to today's value at bootstrap either way.
- Sector morale (`EconomyService` :1588) → `sectorMoraleBasis(for:game:)`;
  regional production (:432) and output (:1916) → `effort(regionId:game:)`;
  `applyStatDrift` skips `popularSupport`. Both reads are pure (no RNG, no
  save beyond `state(in:)`'s lazy seed).

### 6. Standing writers and the ledgers

A writer that adds w to `popularSupport` every turn settles at a
`publicShock` of 9·w (shock′ = 0.9·(shock + w)); the same holds for a
standing `popularLoyalty` writer and `regionShock`. The Integration lane
found two such writers left after the §2.5 removals (the economic-crisis
ongoing tick and the sector-focus `popularSupport` terms, net about −1 a
turn, so about −9 on the public number). The ledger folds every change and
cannot tell an event from a standing effect; per §2.5 those belong at their
owners as target terms (R15), not as an exclusion here.

### 7. Behaviour and decisions for review

- With no incidents and the stage quiet, the stability change is the quiet
  recovery, +0.5 a turn (§2.6's formula with zero incidents). The opening's
  ≈ −0.07 a turn needs the Incidents lane's ≈ 2.35 incidents a turn.
- Suppressed incidents of every type cost 0.1·m/5, as §2.6 writes it. The
  Incidents lane resolves a withdrawal incident (visibility 0) as
  suppressed, so withdrawals cost that too; if "nobody sees it" should
  mean no cost, skip types whose impact is 0 in the suppressed sum.
- The public ledger folds when `applyPublicLedger` runs. Nothing else in the
  step writes `popularSupport`, so this equals folding at the step's start;
  a lane that did write it earlier in the step would be folded as a shock,
  which §8.2.5 rule 2 wants anyway.
- With 860ee3e's stub bootstrap the first step moves `popularSupport` from
  50 to 57; with the Bootstrap lane it opens at 57 and stays there.

### 8. Verified on this branch

Build clean. On a cloned simulator: TurnPipelineTests 2/2,
DeterminismTests 4/4, EconomyVerificationTests 6/6. A scratch suite (not
committed; test files are the harness-tests lane's) checked: a direct +10
write reads 66, 65, 64, 64, 63 … 60 from an opening of 57 (+6 after 5
turns, +3 after 11); `lastPublicWritten` tracks the number; with
mix-weighted anchors, loyalty, effort and the instability term equal
today's values after a step; a +6 direct loyalty write lands as +5 loyalty,
+5.4 effort and −1.8 instability; stability's carry, clamp, cap and drain
(−1.5 at mass with no incidents; ten magnitude-20 riots at uprising cost
−8); sector morale at the opening equals `popularSupport0`, rural real −10
takes agriculture down 10, workers' withdrawal 20 takes heavy industry down
2 and light industry down 1, and the anchor is written once.
