# Lane notes — P1 society model

Notes from the P1 lanes for the integrator and the other lanes. Each lane
appends its own section; nothing here is a change to another lane's file.

## Ledgers lane (Services/SocietyService+Ledgers.swift, Config/BalanceConfig+SocietyLedgers.swift)

Branch `worktree-wf_40dd00e2-d38-4`, cut from 860ee3e (the worktree was
handed over at 81d5a68 and fast-forwarded to 860ee3e before any work).

### 1. The stage drain is applied by the Ledgers lane only

`applyStabilityChange` reads `state.stage` (which `updateStageAndSquare` set
earlier in the same step) and subtracts `BalanceConfig.societyLedgerStageDrains[stage]`
(quiet 0, stirring 0, spreading 1, mass 2, uprising 4) from the incident
term before landing the whole Δstability through `statCarry`. **The Cascade
lane must not apply the drain** (neither through `statCarry` nor
`applyStat`), or stability is drained twice. If the Cascade lane also
defined a `societyStageDrains` tunable, keep one table and point the other
name at it (or delete it); the Ledgers file uses the `societyLedger`-prefixed
name precisely so the two files compile side by side.

### 2. Bootstrap must set the regional anchors through the ledger's aggregate

The ledgers compare each region against E0/R0/G0 with mix-weighted regional
aggregates (§2.3's last paragraph): regionalExpressed_r = Σ_s mix·(expressed_s − 0.5·dev),
regionalReal_r = Σ_s mix·(real_s − dev), regionalGrievance_r = Σ_s mix·(grievance_s + dev).
For `popularLoyalty_r`, `effort_r` and the instability term to equal today's
values at the opening (§2.5, SocietyServiceTests case 8), the bootstrap must
store, per region in sorted id order:

```swift
let values = regionalAnchorValues(state, regionId: regionId, game: game)   // SocietyService+Ledgers.swift
state.L0[regionId] = Double(region.popularLoyalty)
state.E0[regionId] = values.expressed
state.R0[regionId] = values.real
state.G0[regionId] = values.grievance
state.lastLoyaltyWritten[regionId] = region.popularLoyalty
state.effort[regionId] = Double(region.popularLoyalty)
state.regionShock[regionId] = 0
```

The 860ee3e bootstrap stub stores the *national* expressed/real/grievance in
E0/R0/G0 for every region; with the ledgers live that makes every region's
loyalty move by (Σ mix·expressed − expressedNat) on turn 1 (about +2 in
zone_1, −3 in zone_7). Switching to `regionalAnchorValues` fixes it. The
ledger self-anchors any region that has *no* anchors (so a region added
later never jumps), but it cannot detect a wrong one.

The public ledger needs `state.lastPublicWritten = game.popularSupport` after
the bootstrap sets `popularSupport` to round(expressedNat) (57, §9.1 #8) and
`state.popularSupport0` to the same value; the stub already does both.

### 3. One seam for the cells' deviations

`ledgerDeviation(_:regionId:segment:game:)` (fileprivate in the Ledgers
file) returns 0 until the Dynamics lane exposes dev[r][s] from
`recomputeCells` (no `SocietyState` field holds it at 860ee3e). Every
regional aggregate and every anchor goes through it, so wiring it is one
line and the opening equalities hold before and after. Until then a local
crisis moves a region's instability only through the segment-level
grievance it raises, spread by mix.

### 4. Sector morale's per-segment anchor

`sectorMoraleBasis` subtracts `BalanceConfig.societyLedgerOpeningReal[segment]`
(§2.12's literal real support per segment) because no per-segment opening
anchor is stored: `realHistory` is national and the inherited Year 103
survey reading is pruned after 12 turns. If the bootstrap lane stores one,
swap `openingReal(for:in:)` in the Ledgers file to read it. The bootstrap
recomputes the equilibria from `SocietyInputs.opening`; the calibration
test's ±0.5 national tolerance keeps the anchor error under a rounding
point, so the opening sector morale still reads `popularSupport0`.

### 5. Readers to wire in the integration pass (not P1 lane work)

- `RegionSecessionService.calculateInstabilityScore` (:119): replace
  `(100 - region.popularLoyalty) / 3` with
  `Int(SocietyService.shared.instabilityTerm(regionId: region.regionId, game: game).rounded())`
  (§8.2.5 rule 3). Equal at bootstrap.
- `EconomyService` sector morale (:1589): read
  `SocietyService.shared.sectorMoraleBasis(for: sector, game: game)` in place of `popularSupport`.
- Regional production (:432) and regional output (:1916): read
  `SocietyService.shared.effort(regionId:game:)` in place of `popularLoyalty`.
- `GameEngine.applyStatDrift`: skip `popularSupport` (§8.2.5 rule 2); the
  ledger folds any drift that still happens into `publicShock`, so this is
  a design cleanliness item, not a correctness one.

### 6. Behaviour with the other lanes still stubbed

With no incidents drawn and the stage quiet, `applyStabilityChange` lands
the quiet-turn recovery (+0.5 a turn, +1 every second turn). That is §2.6's
formula with zero incidents; the opening's ≈ −0.07 a turn appears once the
Incidents lane draws its ≈ 2.35 incidents a turn.
