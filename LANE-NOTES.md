# Lane notes — P1 Incidents (§2.6)

Branch `worktree-wf_40dd00e2-d38-2`, cut from 860ee3e. Files owned:
`Services/SocietyService+Incidents.swift`, `Config/BalanceConfig+SocietyIncidents.swift`.

## Branch base

The harness created this worktree at 81d5a68 (the pre-P0 health-pass head),
not at 860ee3e as the brief states. 81d5a68 is an ancestor of 860ee3e, so the
branch was fast-forwarded with `git reset --hard 860ee3e` before any work.

## For the integrator: possible duplicate tunables

`BalanceConfig+SocietyIncidents.swift` defines §2.10's "Incidents" group plus
two names the P1 rulings told every lane to define if missing. If another
lane's `BalanceConfig+<Lane>.swift` carries the same static, keep one copy:

- `societyAnniversaryQuietTurns` (4) — ruling R7.
- `societyOnboardingIncidentCardTurns` (4) — §2.6 / §7.4.1.
- `societyRoutineUnrest` (1.0), `societyQuietRecoveryMax` (0.5),
  `societyIncidentStabilityCap` (4), `societySuppressedStabilityWeight` (0.1)
  — in the Incidents group, but read by the Ledgers lane's
  `applyStabilityChange`. The Ledgers lane also needs
  `BalanceConfig.societyIncidentTypes[type.rawValue].stabilityImpact`
  (or `SocietyService.incidentProfile(_:).stabilityImpact`).

Values this lane needs from other groups are mirrored as `private let`
constants at the top of `SocietyService+Incidents.swift`, so the lane builds
alone. Collapse them onto the owners' tunables once those exist:

| Mirror (private) | Canonical tunable (owner) |
|---|---|
| `incidentPlatformExposure` | `societyPlatformExposure` (Segments / Dynamics) |
| `incidentPortalAnswerRates` | `societyPortalAnswerRates` (Portal / Levers) |
| `incidentAnniversaryQuarter` = 2 | `societyAnniversaryQuarter` (Square / Cascade) |
| key-layer level and exitOpen from `LayerId.openingLevel` | P2: `SurveillanceService` live levels |

## Keys and seams other lanes read

- **`game.variables["society_capital_flight"]`** — `SocietyCapitalFlightLedger`
  JSON `{ "lines": { "<turn>": <signed Double> } }`, negative = money leaving,
  last 12 turns kept. The removals / economy lane charges last turn's line in
  `EconomyService.processEconomy` step 2c″ (8.2.6):
  `SocietyService.shared.capitalFlightLine(forTurn: game.turnNumber - 1, game: game)`
  (returns 0 when none) and mirrors it as the "Capital flight" revenue line.
- **Sparks** are the incidents array `drawIncidents` returns and `processTurn`
  passes to `runCascadeRound`: outcome `.visible` → spark (r, s, m);
  `.suppressed` → local spark 0.3·m, no spread. A **pent-stock release** is an
  extra `.visible` `.protest` incident whose id starts with `pent:` (one per
  region, magnitude pent/2); §2.6 says no censorship damps it, so the Cascade
  lane should skip spreadCut / the breakthrough factor on `pent:` sparks.
  `SocietyService.releasePentStock(_:regionId:turn:)` is public for the P2/P3
  triggers (§3 breach, §4 leak, friction cut, suspension end).
- **IQ* −0.3 per preemption** (§2.8) is the Instruments lane's: count
  `incidents.filter { $0.outcome == .preempted }` in `updateInformationQuality`
  (the array is the one `processTurn` holds; it is also appended to
  `state.incidents` before `recordHistory`, filter by `turn`).
- **`SurveillanceService.absorbPreemption`** (0.2·m thousand organizers per
  preempted incident) is a `// P2` comment at the call site in
  `resolveIncidentEffects`. §6's `diasporaSize` (+m/8 flight, +m/4
  emigration) is `// P5`.
- **Withdrawal decays 20% a turn inside `resolveIncidentEffects`** (§2.6
  "Effects by type"). The Dynamics lane must not decay `withdrawal` again.
- **The visible-incident organization bump** (+0.3·m/5 per visible
  own-segment incident, capped +2 a turn, §2.3's organization line) is
  applied in `resolveIncidentEffects`. `updateOrganization` must not add it
  from `state.incidents` as well.
- `releasePentStock(_:regionId:turn:game:)` takes the game only for the
  pseudo-region's mix; it still draws no RNG.
- **`cellGrievance(_:regionId:segment:)`** returns the segment grievance. When
  the Dynamics lane stores dev[r][s] (§2.3), swap this one helper to read it;
  everything else in the lane goes through it. `regionMobilization` reads
  `state.cells` (participation %) with `SocietyGeography.mix`.
- The suppressed outcome's "cell grievance +0.2·m/5" is applied to the
  segment scaled by the cell's share d[s][r]/100, so Σ_r d·g[r][s] = g_s still
  holds; the Dynamics lane's deviation carries the cell's own figure.
- `pentSegment[r]` is set each turn to the segment with the most suppressed
  magnitude in r that turn (ties: `SegmentId.allCases` order); unchanged when
  nothing was suppressed there.

## Determinism

`drawIncidents` is the only RNG user in the lane: one roll per cell (sorted
regionIds × `SegmentId.allCases`), then exactly five rolls per fired cell
(type, size, catch, visibility, regime-knows) whatever the outcome or a
blackout. `resolveIncidentEffects` and `collectCardCandidates` draw nothing.

## Calibration note

With the ruling's coverage (53/39/22/51/42/24/65 from `SocietyInputs.opening`)
and segment grievance for g[r][s], the formulas give about 2.32 incidents a
turn (design 2.35) and 0.83 visible (design 0.85), but about 0.39 preempted
against the design's 0.28: §2.12's lower coverage column (32/27/22/33/24/25/45)
reproduces 0.28. The higher preemption follows from the ruling, not the code.
