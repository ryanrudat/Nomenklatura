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
