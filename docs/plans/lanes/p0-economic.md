# LANE-NOTES — Economic Planning (§10.4), P0

Branch `worktree-wf_9d057714-0db-4`, cut from 23a7f15. Files touched are only
the lane's own: `Models/EconomicAction.swift`, `Services/EconomicActionService.swift`,
`Services/MinistryEconomy.swift` (padding accessor), `Views/Economics/EconomicPortalView.swift`,
`Config/BalanceConfig+Economic.swift` (new). Everything below is a change this
lane needs in a file it does not own, written out exactly so the owning lane
(or the merge) can apply it.

## Changes needed in files this lane does not own

### `Services/EconomyService.swift`
1. **Stale loan comment** (:2394-2399). Replace the paragraph with:
   > Foreign-loan processing (processLoanPayments / takeLoan / availableLoanSources /
   > lenderRelationship) was removed in the 2026-06 economy simplification and the
   > `LoanSource` catalog was deleted in Year 104 (design §10.4.5): it was never
   > Codable and nothing read it. `Game.foreignLoansData` and `ForeignLoan` stay for
   > the stored schema. Crisis borrowing lives on the Crisis Panel only.
2. **Dead debt branch** (:581-584): delete the `game.flags.contains("soviet_debt")`
   branch in `calculateDebtPayments` (nothing sets the flag; a real-world name).
3. **`totalDebtService`** reads (:587; also `CrisisResponseService.swift:46`) are
   always 0; they go together with `Game.foreignLoans`/`activeLoans`
   (`Models/Game.swift:2803-2816`) when the Game lane removes those accessors.
4. **`designatePilotZone`** (:1054): after the event is appended (before `return nil`)
   add `EconomicActionService.shared.recordBureauUse(game: game)` so the SDZ counts
   as directing the bureau (design §10.4.3).
5. **`auditRegion`** (:1192): after `game.recordAudit(for: region.regionId)` add
   `EconomicActionService.shared.recordBureauUse(game: game)`.
6. **`processMinistryPadding`** (:1673) needs no edit: the padding order terms are
   already summed into `MinistryEffect.paddingChance` through
   `MinistryEconomy.effect(for:in:)`. Other lanes write terms with
   `MinistryEconomy.setPaddingTerm(PaddingOrderTerm(source:postId:excludedSector:amount:untilTurn:), in:)`
   (10.7's audit backlash, Statistics Order, Dashboard Session; 10.4's Meter Check in P2).
   `untilTurn` is exclusive (live while `turn < untilTurn`); nil = in force indefinitely.

### `Views/Economics/EconomicHubView.swift`
7. **Credit Dial card** (`creditPolicyCard`, :452): after `game.setCreditStance(stance)`
   add `EconomicActionService.shared.recordBureauUse(game: game)` (design §10.4.3).

### `Services/BureauOperationsService.swift`
8. Delete `executeEconomicTask` (:678-708), `pickEconomicSector` (:783-789) and the
   `case "economic":` dispatch (:602-603). `BureauTask.economicTasks()` is `[]`, so the
   path is unreachable; the harness reaches the bureau through
   `EconomicActionService.shared.availableMoves(for:)` / `execute(_:game:modelContext:)`.

### `Services/BureauChiefAgencyService.swift`
9. `didIssueDirective` (:94-101): for `.economicPlanning` return
   `game.lastBureauUseTurn(.economicPlanning) == game.turnNumber` in place of the
   operations check. `EconomicActionService` writes `bureau_last_directed` on every
   executed AP row, on a queued Committee item, and through `recordBureauUse(game:)`.

### `Services/GameEngine.swift`
10. `processBureauOperations` (:1608): keep `advanceProjects`' result and record each
    `ProjectCompletionEvent` as a `GameEvent` (importance 6) at that call site:
    ```swift
    for completion in EconomicActionService.shared.advanceProjects(for: game, modelContext: context) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .outcome, summary: completion.description)
        event.importance = 6
        game.events.append(event)
    }
    ```
    This lane deliberately does NOT record the event inside the service, to avoid
    a double write once the shared fix from 10.5 lands here.

### `Services/StandingCommitteeMeetingService.swift`
11. `completeMeeting` (:399): for every result whose `item.relatedLeverId` parses as a
    `lever:` id, call `BureauActionRegistry.owner(forAgendaItemId: id)?.resolveAgendaItem(item, passed: result.passed, game: game)`
    for passed AND rejected items (a rejected economic item records its lapse). Keep
    `applyItemEffects` (economic items carry `effects: [:]`).

### `NomenklaturaTests/SimulationHarness.swift` (harness lane)
12. `nextBureauMove`'s `.economicPlanning` case: the list is
    `EconomicActionService.shared.availableMoves(for: game)` (`[BureauMove]`, already
    filtered on `validateAction`; `allActions` order, variants in definition order,
    sectors in `allCases` order, then `sdz_designate` by sorted `regionId`). Execute with
    `EconomicActionService.shared.execute(move, game:, modelContext:)`; a move with
    `viaCommittee` queues the agenda item instead. No `EconomicActionChoice` type was
    added; `BureauMove` is the payload.

### `Models/BureauTask.swift`
13. Nothing: `economicTasks()` stays `[]` (the bureau has no directive cards).

## What this lane built (for the merge)

- **Odds fold (§10.1 rule 5, §10.4.3).** The position term is gone from
  `calculateSuccessChance`; +10 is in every base in `allActions` (variants included);
  the minister's/chief's modifier multiplies the unclamped sum before the 5–95 clamp.
  `resolveAction` rolls the validated chance as given; `initiateProject` stores it;
  `completeProject` rolls the stored chance with no second multiply and writes the RNG
  back right after the roll. `abandon_sector` (base 110) now rolls at most 95.
- **Resolution kinds.** `EconomicAction.resolution: .roll | .certain | .toggle`
  (default `.roll`). `executeAction` branches: a running toggle switched off charges no
  AP and starts no cooldown; `.certain`/toggle-on apply the success profile, the cooldown
  and the hook with no roll. No P0 row uses them yet (Meter Check P2, §1.5 rows P6).
- **History.** `game.variables["econ_action_history"]` (`EconomicActionHistory`, sorted
  keys): `uses` ("actionId" / "actionId.variantId" → turns, pruned after
  `econHistoryWindowTurns` 24), `meterChecks`, `meterCheckPosts`, `toggles` (added for
  the `.toggle` state), `lastActionTurn`. `EconomicActionService.history(for:)` reads it.
- **Neglect.** Every executed AP row, every queued Committee item and
  `recordBureauUse(game:)` call `game.recordBureauUse(.economicPlanning)`.
- **Seams.** `dynamicTreasuryCost(_:variantId:game:)` (nil → static read; charged
  before any roll when set), `applySystemicFailureHook`, `applyProjectStartHook`:
  present with empty switches for P1/P5/P6 rows.
- **Committee route (R21).** `putToCommittee(_:targetSector:variantId:for:)` spends the
  AP, starts the cooldown, writes the history and queues a `CommitteeAgendaItem` with
  `relatedLeverId = lever:economic.<actionId[.variantId]>:<sector|none>:<turn>`.
  `resolveAgendaItem` re-runs the gates (treasury, plan block, nationalization) and
  executes with no toll; a rejected or blocked item lapses with an event, no refund.
  `command_economy_reform` is refused here (Congress → Laws is its vote route).
- **`BureauActionOwner`.** Registered in `init`; `availability`, `preview` (expected
  value weighted by the shown odds, no RNG), `fourCosts` (text per row from §10.4.2/5),
  `resolveAgendaItem`. `preview(_:variantId:sector:game:)` is the typed form.
- **Padding accessor.** `MinistryEconomy.paddingTerms(for sector:in:)` sums the live
  order terms (sorted source order) capped at `econPaddingOrderTermCap` 8 and is added
  to `MinistryEffect.paddingChance` for a held ministry. Storage:
  `game.variables["ministry_padding_terms"]`; writers `setPaddingTerm`/`removePaddingTerm`.
- **Deletions.** `LoanSource` and the six lenders; `create_enterprise`;
  `establish_industrial_zone`; `canBeDecree` on `EconomicAction`; the NPC executor
  (`processNPCEconomicActions`, `NPCEconomicActionPlan`, `NPCEconomicEvent`); the
  3-project cap (`validateAction` and `EconomicThresholds.maxActiveProjects`).
- **Portal.** Four costs in the expanded card; "Act now" and "Put to the Committee"
  on SC rows; a LINKED LEVERS block with the SDZ status (designate on Plan → FISCAL)
  and a disabled Flagship Project row that the Ministry lane's P2 Flagship replaces
  with a 1-DP draft.

## Deferred on purpose (not P0 for this bureau)

- `strengthen_central_planning` → `restore_plan` merge: P5 (needs `addChillTerm`,
  `addRegulatoryRaids`, `addFounderIndependence`). The row stays, with the fold.
- `crisis_mobilization` → `emergency_stimulus` (P1), `imports` → `component_stockpile`
  (P5), `launch_electrification_campaign` → `fab_power_corridor` (P6),
  `econ_output_check` (P2), `lender_rescue` (P1), E1 and `econGrievanceScale` (P1),
  `national_compute_program` / `adopt_control_era` (P6). Ids and display text unchanged.
- Content pass C: every header/comment naming the real planning body in the lane files
  (`EconomicAction.swift:5-6, :13`, `EconomicActionService.swift:5-6, :14`,
  `EconomicPortalView.swift:5-6`), category labels, the rank banner, action text,
  result strings ("Stakhanovite"). New text this lane wrote is in `fourCosts(for:)`,
  the LINKED LEVERS rows and the Committee-route copy in `EconomicPortalView.swift`.

## Worktree note

The harness created this worktree at 81d5a68 (20 commits behind the brief's base).
The branch had no commits of its own, so it was fast-forwarded to 23a7f15 before any
edit (`git reset --hard 23a7f15`).

## Fix pass (after the checker)

Applied in the lane's own files; nothing else touched.

- `EconomicActionService.perform` (and `initiateProject` / `resolveAction` / `resolveCertain`)
  take `startsCooldown`; `resolveAgendaItem` passes `false`, so a passed Committee item keeps
  the cooldown that started at queuing instead of restarting it on the vote turn. One
  `startCooldown(for:game:)` helper replaces the four inline copies.
- `putToCommittee` queues its item with `sponsorId: NomenklaturaService.playerPatron`
  (the meeting view's "Proposed by YOU", the plenum mandate bonus and
  `recordBlockedPolicies` all key on it).
- `EconomicActionHistory` has a hand-written `init(from:)` / `encode(to:)` with
  `decodeIfPresent` and the field defaults (TrackAffinityScores style, `nonisolated`), so a
  field added in P2 does not fail the decode of an older save and wipe `uses`, `toggles`
  and `lastActionTurn`. `MinistryEconomy.PaddingOrderTerm` is unchanged: its two
  non-optional fields (`source`, `amount`) have no sensible default.
- `executeAction`, `putToCommittee` and `availability(of:target:)` refuse a sector-picking
  row (`targetType == .sector`, no fixed sector) that arrives with no sector, so a
  hand-built `BureauMove` cannot charge AP and land only the national effects.
  `validateAction` is unchanged (the portal reads it with no sector for the row's odds).
- Portal: the `command_economy_reform` row now has both R21 paths. "Put to the Committee"
  opens `LawProposalSheet` for the Economic Constitution (the Congress → Laws route, design
  §10.4.5) and queues no lever item; "Act now" is unchanged.
- Not changed, on purpose: the `fourCosts(for:)` text (see the content request below); the
  disabled Flagship link row (P2).

## Requests after the fix pass

1. `Services/EconomyService.swift` — `designatePilotZone` (:1054, after the event is
   appended, before `return nil`) and `auditRegion` (after `game.recordAudit(for:)`): add
   `EconomicActionService.shared.recordBureauUse(game: game)`. Still unapplied at the fix
   pass (design §10.4.3: the SDZ and the regional audit reset economic neglect).
2. `Views/Economics/EconomicHubView.swift` — `creditPolicyCard`, after
   `game.setCreditStance(stance)`: `EconomicActionService.shared.recordBureauUse(game: game)`.
   Still unapplied.
3. `Services/EconomyService.swift` — replace the stale loan comment (:2394-2399) with the
   text in item 1 of "Changes needed" above, and delete the `soviet_debt` branch in
   `calculateDebtPayments` (:582). Still present.
4. `NomenklaturaTests/SimulationHarness.swift` — `bureauMoves(for: .economicPlanning)` and
   the Economic branch of `executeBureauMove`: use
   `EconomicActionService.shared.availableMoves(for: game)` and
   `EconomicActionService.shared.execute(move, game:, modelContext:)`. The current branch
   still enforces the deleted 3-project cap in its fallback, passes the bare `action.id` to
   `availability(of:)` (so the `imports` variant's treasury gate and odds are read on the
   default profile), and lists neither `sdz_designate` nor `viaCommittee`. The registry touch
   (`_ = EconomicActionService.shared`) is already in the harness diff.
5. `Services/GameBootstrapService.swift` (or the app's game-start path) — touch the six bureau
   services' `.shared` once at game start so `BureauActionRegistry.owner(for:)` is non-nil
   before anything can dispatch to it (today `EconomicActionService` registers on first
   access, which in the app is `GameEngine.processBureauOperations` at the end of turn 1).
6. `docs/plans/NEAR_FUTURE_CONTROL_STATE_DESIGN.md` §8.1 data-model row and
   `NomenklaturaTests/DeterminismTests` JSON comparison list — add
   `game.variables["ministry_padding_terms"]` (sorted keys) beside `econ_action_history`.
7. Content pass C — `EconomicActionService.fourCosts(for:)` follows the §10.4.2 / §10.4.5
   tables, so several lines name costs whose phase has not landed: `meet_quota` and
   `meet_quota.stakhanovite` (distortion, the streak grievance: P1 with E1),
   `falsify_reports` (the Data Administration file: P2; credibility: P3),
   `reallocate_budget.imports` (the whole stockpile: P5), `reallocate_budget.labor`,
   `propose_modernization`, `agricultural_reform`, `price_adjustment`, `abandon_sector` (the
   grievance / components / unemployment lines: P1), `crisis_mobilization` (replaced by the
   stimulus: P1), `nationalize_sector` and `command_economy_reform` (raids, chill, founders:
   P5), `launch_electrification_campaign` (the corridor: P6). Re-verify each line against
   what is shipped when the row's phase lands, or gate the FourCostsBlock per row until then.
   The lane did not rewrite them in the fix pass (display text is the content session's).
8. `Views/Congress/LawProposalSheet.swift` — optional: an `initialState: LawState? = nil`
   parameter that preselects a rung, so the Economic portal's Put to the Committee on
   `command_economy_reform` can preset the next liberalizing rung as §10.4.5 describes. The
   portal opens the sheet unpreset today (a reform law offers one legal rung each way).
9. P2 (10.7's Flagship) — replace the portal's disabled "Flagship Project" row
   (`EconomicLinkedLeversSection`) with the 1-DP draft through `GridOrderService`. Between
   P0 and then no bureau row or Grid lever builds a plant in a province; do not let P2 slip.
10. P1 Grid shell — `FourCostsBlock` (Economic portal), `FourCostsList` (Military portal) and
    the State Ministry portal's compact disclosure are three near-duplicates of §7.1.7's
    `FourCostStrip`; have the Grid shell's strip replace all three.

### Integrator disposition (2026-10-18)

1. `EconomyService.designatePilotZone` / `auditRegion` — applied (`recordBureauUse`).
2. `EconomicHubView.creditPolicyCard` — applied.
3. Loan comment replaced; the `soviet_debt` branch deleted.
4. Harness — applied: `bureauMoves(.economicPlanning)` is `availableMoves(for:)` and the move executes through `execute(_:game:modelContext:)`.
5. Bootstrap touch — applied (`BureauActionRegistry.ensureRegistered()`).
6. §8.1 row — `ministry_padding_terms` added beside `econ_action_history`. `DeterminismTests` has no per-key JSON comparison list to extend (it pins `rng_seed` only), so no test change.
7. FourCosts text — content pass.
8. `LawProposalSheet` preset — skipped (optional; later).
9. Flagship — P2.
10. `FourCostStrip` — P1 Grid shell.
