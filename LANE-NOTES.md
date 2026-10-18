# P1 lane notes: harness hook, GreedyControl and the P1 tests

Files: `NomenklaturaTests/SimulationHarness.swift`, `SimulationBalanceTests.swift`
(target 4's passive asserts only, no bound changes), NEW `SocietyServiceTests.swift`,
`PipelineIntegrationTests.swift`, `BootstrapCalibrationTests.swift` (registered in
`project.pbxproj` the way `HeirHandoverTests.swift` is).

## What the tests assume of the other lanes (contracts to keep at merge)

- **Levers.** `SocietyService.apply(_:game:)` does not charge directive points: the
  harness pays 1 general DP per applied move until `GridOrderService.sign` lands
  (`// P1-merge: GridOrderService.sign` in `runControlStep`). The survey's 8 treasury
  is charged inside `apply` when signed (§2.8). `apply(.portal(4))` is refused.
  If the Levers lane makes `apply` take the point itself, remove the harness's own
  `directivePoints - 1` or the move is paid twice
  (`testPortalResponsivenessSetsUpkeepAndProtestLearning` checks this).
- **Instruments.** `estimate(.realSupport, segment:)` returns the survey the turn it
  reports; `estimate(.cascadeRisk, segment: nil, …)` returns the risk estimate and
  `estimate(.grievance, segment:)` a grievance reading. GreedyControl decides from these
  only; a nil estimate means "no reading", so it never acts on that rule.
- **Cascade.** GreedyControl prices Force from the board and military loyalty and takes
  the capital crowd at the uprising floor (15%), because `estimate` has no mobilization
  field. Request: expose the odds the Square card prints (§7.6.1), for example
  `SocietyService.squareForceOdds(game:)`, and GreedyControl will read that instead.
  The Square's response ids are `society:square_force|square_concede|square_hold:<zone>`
  (the tests and GreedyControl match on the action prefix `square_`).
- **Bootstrap.** `bootstrap(game:)` stays internal (tested for drawing no RNG).
- **Engine (whoever lands 8.2.5's removals).** `PipelineIntegrationTests` reads
  `GameEngine.swift`'s source for the step order and for `applyStatDrift`'s body
  (comments are stripped before the check).

## Measured at 860ee3e (the stubs), recorded before anything moved

- DoNothing, seed 42, five turns: raw treasury 56, 58, 21, 19, 26; the economy bracket's
  `last_economy_treasury_delta` +1, +1, +1, +1, +2. The raw series carries a 37-point
  non-economy fall at turn 3, and the society step's new draws move such events, so the
  R6 check compares the bracket's path (55 + cumulative delta = 56, 57, 58, 59, 61)
  within ±1. Seeds 1, 2, 3 give the same bracket deltas (+1 a turn, +2 at turn 4 or 5).

## Notes

- `societyLive` in `testPassiveCollapseBaseline` is `cells` non-empty, as the brief says.
  The skeleton bootstrap already seeds zero cells, so the target-4 asserts run now; they
  pass vacuously against the stubs (stored outlook 49 − risk 35 = 14, no Square).
- The per-segment §2.12 table is a soft check: misses inside ±5 are recorded with
  `XCTExpectFailure(strict: false)` and their message, misses beyond ±5 fail.
