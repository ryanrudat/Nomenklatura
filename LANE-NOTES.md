# Lane notes — P1 Incidents (§2.6)

Branch `worktree-wf_40dd00e2-d38-2`, cut from 860ee3e. Files owned:
`Services/SocietyService+Incidents.swift`, `Config/BalanceConfig+SocietyIncidents.swift`.

## Branch base

The harness created this worktree at 81d5a68 (the pre-P0 health-pass head),
not at 860ee3e as the brief states. 81d5a68 is an ancestor of 860ee3e, so the
branch was fast-forwarded with `git reset --hard 860ee3e` before any work.

## Merge actions (checked against the sibling lanes' work in progress)

These were found by reading the other P1 lanes' branches and worktrees
(Dynamics d38-1, Cascade d38-3, Ledgers d38-4, Instruments d38-5, Levers
d38-6, Bootstrap d38-7, Integration d38-8). Each needs one decision at merge.

1. **Visible incident → organization, counted twice.** This lane adds
   +0.3·m/5 per visible own-segment incident (cap +2 a turn) in
   `resolveIncidentEffects`, the same turn, as the brief's outcome table
   says. The Dynamics lane's `updateOrganization` adds the same term from
   *last turn's* visible incidents in `state.incidents` (its
   `societyOrgIncidentGain` / `Cap`). Keep one. To keep the Dynamics one,
   delete the `orgGain` accumulation and the "Visible incidents raise their
   segment's organization" loop here, plus `societyIncidentVisibleOrgGain` /
   `Cap`.
2. **Preempted incident → pent, counted twice.** This lane enqueues
   `quietPreemption` (I_loc = m, `regionId` set, source
   `incident_preemption`) *and* adds pent +0.25·m itself, as the brief says.
   The Dynamics lane's impulse table also adds pent +0.25·I_loc for every
   `quietPreemption` that carries a region (§2.4's row). Keep one. To keep the
   Dynamics one, delete the `state.pent[...] += societyPreemptPentGain * m`
   line here and `societyPreemptPentGain`. (Timing differs: the impulse lands
   at the start of the next step.)
3. **Anniversary protest roll (Cascade lane request).** The Cascade lane's
   `rollAnniversaryProtest(game:)` (one `game.rng` draw an anniversary turn,
   marker `society_anniversary_rolled`) asks to be called from
   `drawIncidents`. It does not exist on this branch, so the call is a
   `// MERGE` comment at the exact spot: after the cell draws (where
   `game.rng = rng` now hands the stream back) and before the pent releases.
   Uncomment it at merge:
   `if let protest = rollAnniversaryProtest(game: game) { incidents.append(protest) }`
4. **Helpers to collapse onto their owners.** Renamed here with an
   `incident` prefix so nothing redeclares at merge:
   - `incidentRegionMobilization` → the Cascade lane's
     `regionMobilization(_:regionId:game:)` (same formula, M_r).
   - `incidentHideShare` → the Instruments lane's
     `governorHideShare(regionId:game:)` (§2.8). One difference: this lane
     returns 0 where the first secretaryship is vacant (nobody there to
     hide); the Instruments version does not. Decide once.
   - `incidentCellGrievances` reads dev[r][s] from
     `state.cells[r]["<segment>.dev"]` (the Cascade lane's
     `cellDeviationSuffix`), 0 when absent. The Dynamics lane currently
     stores nothing and exposes `derivedCells(_:inputs:game:)` instead; if
     the merge keeps that, swap this one helper's body to read
     `derivedCells(...)[r][s].grievance` (computed once per turn).
5. **Stability tunables moved out.** `societyRoutineUnrest`,
   `societyQuietRecoveryMax`, `societyIncidentStabilityCap` and the
   suppressed weight are declared only in the Ledgers lane's
   `BalanceConfig+SocietyLedgers.swift` (it applies §2.6's stability change);
   this lane no longer declares them. The Ledgers lane keeps its own impact
   table (`societyLedgerIncidentImpact`); the `stabilityImpact` column in
   `societyIncidentTypes` here is the same §2.6 figure — collapse to one.
6. **`societyAnniversaryQuietTurns` is declared four times**: here, and in
   the Cascade, Bootstrap and Integration lanes' tunables files (the brief
   told every lane to define it). Keep one declaration (value 4 everywhere).
7. **Mirrored constants** (private, top of `SocietyService+Incidents.swift`)
   to point at the owners' tunables once merged:

   | Mirror (private) | Canonical (owner) |
   |---|---|
   | `incidentPlatformExposure` | `societyPlatformExposure` (Segments; not yet declared by the Dynamics lane) |
   | `incidentPortalAnswerRates` | `societyPortalAnswerRates` / `SocietyService.portalAnswerRate(_:)` (Levers) |
   | `incidentAnniversaryQuarter` = 2 | `societyAnniversaryQuarter` (Cascade) |
   | key-layer level and exitOpen from `LayerId.openingLevel` | P2: `SurveillanceService` live levels |

## Keys and seams other lanes read

- **`game.variables["society_capital_flight"]`** — `SocietyCapitalFlightLedger`
  JSON `{ "lines": { "<turn>": <signed Double> } }`, negative = money leaving,
  last 12 turns kept. The removals / economy lane charges last turn's line in
  `EconomyService.processEconomy` step 2c″ (8.2.6):
  `SocietyService.shared.capitalFlightLine(forTurn: game.turnNumber - 1, game: game)`
  (returns 0 when none) and shows it as the "Capital flight" revenue line.
- **Sparks** are the incidents array `drawIncidents` returns and `processTurn`
  passes to `runCascadeRound`: outcome `.visible` → spark (r, s, m);
  `.suppressed` → local spark 0.3·m, no spread; nothing in a `zoneBlackout`
  region (the Cascade lane already skips those). A **pent-stock release** is
  an extra `.visible` `.protest` incident whose id starts with `pent:` (one
  per region, magnitude round(pent/2), at least 1); §2.6 says no censorship
  damps it, so the Cascade lane should skip spreadCut / the breakthrough
  factor on `pent:` sparks (it does not yet).
  `releasePentStock(_:regionId:turn:game:)` is internal for the P2/P3
  triggers (§3 breach, §4 leak, friction cut, suspension end).
- **IQ* −0.3 per preemption** (§2.8) is the Instruments lane's; it counts
  `.preempted` incidents of the latest recorded turn in `state.incidents`.
- **`SurveillanceService.absorbPreemption`** (0.2·m thousand organizers per
  preempted incident) is a `// P2` comment at the call site in
  `resolveIncidentEffects`. §6's `diasporaSize` (+m/8 flight, +m/4
  emigration) is `// P5`.
- **Withdrawal decays 20% a turn inside `resolveIncidentEffects`** (§2.6
  "Effects by type"). The Dynamics lane does not decay it; keep it that way.
- The suppressed outcome's "cell grievance +0.2·m/5" is applied to the
  segment scaled by the cell's share d[s][r]/100, so Σ_r d·g[r][s] = g_s still
  holds; the Dynamics lane's deviation carries the cell's own figure.
- `pentSegment[r]` is set each turn to the segment with the most suppressed
  magnitude in r that turn (ties: `SegmentId.allCases` order); unchanged when
  nothing was suppressed there. A release with no `pentSegment` sparks in the
  region's largest segment by mix.
- Card candidates (`state.cardCandidates`) are replaced each step: the
  largest visible strike / protest / riot / minority incident of m ≥ 5 per
  region (ties: earlier draw), regions sorted, none in turns 1–4. A `pent:`
  release of m ≥ 5 qualifies as a protest.

## Determinism

`drawIncidents` is the only RNG user in the lane: one roll per cell (sorted
regionIds × `SegmentId.allCases`), then exactly five rolls per fired cell
(type, size, catch, visibility, regime-knows) whatever the outcome or a
blackout. `game.rng` is written back right after the cell loop, so a later
drawer in the step (the anniversary roll at merge) continues the same stream.
`resolveIncidentEffects`, `collectCardCandidates` and `releasePentStock` draw
nothing.

## Calibration and design notes

- With the ruling's coverage (53/39/22/51/42/24/65 from
  `SocietyInputs.opening`) and segment grievance for g[r][s], the formulas
  give about 2.32 incidents a turn analytically (design 2.35) and 0.83
  visible (design 0.85), but about 0.39 preempted against the design's 0.28:
  §2.12's lower coverage column (32/27/22/33/24/25/45) reproduces 0.28. The
  higher preemption follows from the ruling, not the code. A 30-turn
  DoNothing probe on seed 11 (full game, other lanes still stubs) saw 2.0
  cell incidents a turn, 0.89 visible, 0.37 preempted, plus the anniversary
  releases (magnitude 1–2 at these pent levels).
- Withdrawal, capital flight and emigration follow the generic outcome rule,
  as the design's calibration does: pVisible is their small visibility plus
  0.05·m, and an unseen one resolves as Suppressed (pent, credibility −0.3).
  §2.6 marks their censor reach "—"; if the design means they are never
  "censored", they need a fourth outcome or an exemption. Flagged, not
  changed.
