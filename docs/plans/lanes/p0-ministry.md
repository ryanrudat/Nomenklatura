# LANE-NOTES — State Ministry (§10.7), P0

Branch `worktree-wf_9d057714-0db-7`, cut from 23a7f15. Files owned and changed:
`Models/StateMinistryAction.swift`, `Services/StateMinistryActionService.swift`,
`Views/Ministry/StateMinistryPortalView.swift`, `Config/BalanceConfig+Ministry.swift` (new).
Everything below is a change this lane needs in a file it does not own, or a
fact another lane should know.

> **Status after the fix pass (2026-10-18).** §1 and §3 landed at the merge
> (TurnCoordinator passes `target:`, spends on `tookEffect`, records bureau use;
> `completeMeeting` dispatches `lever:` items). §5 is closed by the fix pass: the
> portal signs through `TurnCoordinator.executeDirective` in the directive phase
> and drafts through `DirectiveDraftStore` otherwise, with a target picker and
> *To Committee*. The service's `queueForCommittee` and the
> `executeAction(targetMinistry:targetOfficial:)` bridge are deleted. §2 and §4
> remain open: see "Requests after the fix pass" at the end.

## 1. TurnCoordinator (plumbing lane) — `executeStateMinistryDirective`

The service's signature is now
`executeAction(_ action: StateMinistryAction, target: DirectiveTarget?, for game: Game, modelContext: ModelContext) -> ExecutionResult`.
A bridge overload `executeAction(_:targetMinistry:targetOfficial:for:modelContext:)` keeps
`Services/TurnCoordinator.swift:526-531` compiling; it ignores both legacy parameters and runs
the action untargeted. Delete the bridge once TurnCoordinator reads:

```swift
// executeDirective(...): one `target: DirectiveTarget? = nil` replaces
// targetMinistry/targetOfficial (and the other per-bureau target params, R17/§8.3).
case "stateMinistry":
    result = executeStateMinistryDirective(task, game: game, modelContext: modelContext, target: target)

private func executeStateMinistryDirective(
    _ task: BureauTask, game: Game, modelContext: ModelContext, target: DirectiveTarget?
) -> BureauOperationsService.TaskExecutionResult {
    guard let action = StateMinistryAction.action(task.actionId) else {
        return .failure("State ministry action not found: \(task.actionId)")
    }
    let result = StateMinistryActionService.shared.executeAction(action, target: target, for: game, modelContext: modelContext)
    if result.tookEffect { game.recordBureauUse(.stateMinistry) }        // §10.7.1 neglect
    return BureauOperationsService.TaskExecutionResult(
        succeeded: result.succeeded, roll: result.roll, successChance: result.successChance,
        description: result.description, networkCostApplied: 0,
        operationInitiated: result.tookEffect,                             // R17: spend the DP on tookEffect
        errorMessage: result.succeeded ? nil : result.description
    )
}
```

`ExecutionResult.tookEffect` is true when the action validated and executed (a failed roll
or a project start included) and false on a refusal, so it is the DP-spend condition R17
asks for; `succeeded || roll > 0` (today's formula at :540) under-counts a refused action
as never spent and over-counts nothing, but it also treats a project start (roll 0,
succeeded true) correctly only by accident. Use `tookEffect`.

"Put to the Committee" (R21): call `StateMinistryActionService.shared.queueForCommittee(action, target:, game:)`
instead of `executeAction`. It returns the `CommitteeAgendaItem` (already appended to
`game.standingCommittee.pendingAgenda`, cooldown started) or nil when refused. The DP spend
and `recordBureauUse` are the caller's, exactly as for `executeAction`.

## 2. DirectivePhaseView (plumbing lane) — pickers and the legacy target enum

`Views/Directive/DirectivePhaseView.swift:914-919` switches exhaustively over
`MinistryTargetType` (`.ministry`, `.official`, `.policy`, `.region`, `.sector`, `.none`).
That enum is now a legacy bridge in `Models/StateMinistryAction.swift`; no action carries
`.ministry`/`.official`/`.policy`/`.sector`, and `StateMinistryAction.targetType` collapses
every kind to `.none` or `.region` so no old picker opens. The real kind is
`StateMinistryAction.targetKind: MinistryTargetKind` (`.none`, `.region`, `.post`, `.issue`).

When the view moves to `DirectiveTarget`:
- `directiveNeedsTarget`'s `"stateMinistry"` case: switch on `action.targetKind` and return
  `"region"`, `"post"`, `"issue"` or nil.
- Options for each picker come from
  `StateMinistryActionService.shared.targetOptions(for: actionId, game:)`:
  regions in sorted `regionId` order; the five ministry posts
  (`StateMinistryActionService.ministryPostIds`, catalog order) each as
  `.post(id, publish: true)` and `.post(id, publish: false)` — the post picker shows one row
  per post with Publish and Quiet buttons; the six `MinistryRedressIssue` ids.
- Delete `showOfficialSelection` (:33, :152-153, :881, :1470), `officialSelectionOverlay`
  (:1336) and its call (:1373), `showMinistrySelection`/`ministrySelectionOverlay`
  (:32, :149-150, :880, :1256-1280), and `finalizeDirective`'s `targetMinistry`/`targetOfficial`
  parameters (:938-939, :949-950). `MinistryDepartment.allCases` is then unreferenced outside
  this lane's files.
- Then this lane deletes `MinistryTargetType` and the `targetType` bridge, and the
  `executeAction(targetMinistry:targetOfficial:)` overload.

`DirectiveTargetOptions` protocol: not present at 23a7f15. `targetOptions(for:game:)` is a
plain method; conform the service when the protocol lands (same shape).

## 3. StandingCommitteeMeetingService (plumbing lane) — R21 dispatch

`completeMeeting` (:399) resolves passed items through `applyItemEffects` and
`resolveLawChangeIfNeeded` only. Add, for every result (passed or not):

```swift
if let owner = BureauActionRegistry.owner(forAgendaItemId: result.item.relatedLeverId ?? "") {
    owner.resolveAgendaItem(result.item, passed: result.passed, game: game)
}
```

`StateMinistryActionService.resolveAgendaItem` re-checks the project cap and the target,
executes with no toll and no second cooldown, and records a `GameEvent` either way. A
rejected or blocked item lapses with no refund (§10.7.1).

## 4. BureauActionRegistry registration is lazy

The service registers itself in `init`, i.e. on the first access of
`StateMinistryActionService.shared`. `GameEngine.processBureauOperations` touches it every
turn, so by the first directive phase it is registered; a cold start that consults the
registry before any turn (a harness that reads `owner(for: .stateMinistry)` on turn 1 before
`advanceProjects`) should touch `.shared` first, or the bootstrap should touch all six
services once. Same caveat applies to every bureau lane that registers in `init`.

## 5. Portal price (R17) — waits on `directive_drafts`

`StateMinistryPortalView` still calls `executeAction` directly (free, cooldown-gated), as
before P0, and therefore does not write `bureau_last_directed` (by design §10.7.1: a free
act must not reset neglect). When the plumbing lane ships `game.variables["directive_drafts"]`
and its draft API, each portal row should draft `BureauMove(bureau: .stateMinistry,
actionId:, target:)` instead of executing; the four-costs disclosure already on each row
(`MinistryFourCostsView`) should then be swapped for the shared `FourCostStrip`.

## 6. P0 lenience on targets (deviation, deliberate)

`MinistryTargetKind.accepts(nil)` is true for every kind: a nil target is accepted for the
region/post/issue actions so the directive cards and the portal, which have no pickers yet,
keep working as they did (untargeted). A target of the wrong kind, an unknown region, a
non-ministry post or an unknown issue is refused. P2 (Flagship, Drive) and P4a (Audit)
should make the target required when their mechanics need it.

## 7. Facts for the merge

- The three cuts (`recommend_appointments`, `coordinate_commission_work`,
  `issue_state_council_decree`) had no references outside this lane's files; nothing else
  needs editing. `canBeDecree` is deleted from `StateMinistryAction` (R21): no reader outside
  the model existed.
- Position term deleted; bases absorb +20/+5 (75, 80, 90, 90, 70, 60). The chief's
  competence modifier is now inside `calculateSuccessChance` before the 5–95 clamp, so the
  shown, stored (project) and rolled chance is one number and nothing rolls above 95. This
  is a small odds change for projects (they never saw the multiplier before) and for instant
  rolls that could pass 95; no harness strategy reaches a ministry action, so no legacy
  window moves.
- `emitAuditEvidence` (kept until P4a) now tie-breaks on `castOrder`, not `uuidString`.
- `MinistryProject.targetMinistry` → `target: DirectiveTarget?`; `completionTurn` is `var`.
  Old project JSON decodes (`target` nil, the old key ignored). No save migration.
- `executionTurns` of `initiate_audit` (2→1) and `reorganize_ministry` (3→1) now say what the
  code does: both resolve at once. Display only; no mechanics change.
- `game.variables["ministry_state"]` (`MinistryState`, sorted keys) exists with its accessors
  but nothing writes it in P0; P2/P4a populate `recallTurns`, `swapTurns`, `driveCount`,
  `auditBacklashUntil`, `projectsPaid`, `verticalStatistics`.
- `BalanceConfig.ministryProjectCap` (2) replaces the literal in the project-cap check.
- Content lane (C): the display strings in these three files are untouched ("State Council
  Approval", "STATE MINISTRY BUREAU", "State Council General Office", department names,
  category labels, result text). Only file-header and inline comments naming a real state
  body were removed.
- The eight dormant ministry NPC goals (`NPCBehaviorTypes`, `GoalDrivenAgencyService`,
  `CharacterAgencyService`) are the C lane's cut per §10.7.12; untouched here.
- `BalanceConfig.ministryAuditEvidenceBase` keeps its one reader (`emitAuditEvidence`) until
  P4a replaces the hook; delete both together.

## Requests after the fix pass

Each item is a change in a file this lane does not own; the integrator applies
them. Line numbers are against commit 0eae6fa.

1. **`Views/Directive/DirectivePhaseView.swift`, `targetPicker(for:viaDecree:)`,
   `case "stateMinistry":` (:1074-1081).** Replace the whole case body with
   `return nil`. `StateMinistryActionService` now conforms to
   `DirectiveTargetOptions`, so the provider branch at :1012-1017 already returns
   the region, post (Publish/Quiet) and issue rows for the three targeted actions,
   and the national actions have no picker. The switch over `action.targetType`
   is unreachable. **In the same commit**, in `Models/StateMinistryAction.swift`,
   delete `enum MinistryTargetType` (the block headed "Legacy target type", ending
   at the closing brace before `MinistryRedressIssue`) and the computed
   `var targetType: MinistryTargetType` on `StateMinistryAction` (the block headed
   "Legacy picker key"). Nothing else reads either symbol
   (`grep -rn "MinistryTargetType\|\.targetType" --include='*.swift'` shows only
   those two sites and the other bureaus' own `targetType` properties).

2. **`Services/TurnCoordinator.swift`, `putToCommittee(_:bureau:target:game:)`,**
   after `committee.pendingAgenda = agenda` (the comment "P0 (R21): the cooldown
   starts when queued; the owner's resolveAgendaItem sets it", :581-582). Add:
   ```swift
   if bureau == .stateMinistry, let action = StateMinistryAction.action(task.actionId) {
       StateMinistryActionService.shared.startCooldown(for: action, queuedTurn: game.turnNumber, in: game)
   }
   ```
   `startCooldown(for:queuedTurn:in:)` is new and public on the service. Without
   this call the action stays signable between the queue and the vote (a second
   "Act now" would pass `validateAction`); `resolveAgendaItem` already starts the
   cooldown from the queue turn as a fallback, so nothing is wrong after the vote.
   A `startCooldown(actionId:queuedTurn:game:)` requirement on `BureauActionOwner`
   (`Models/ControlShared.swift`, off-limits to lanes) would let this call be
   generic for all six bureaus.

3. **Registry warm-up (checker bug 1, lazy `BureauActionRegistry`).** Every bureau
   service registers in its `init`, on first access of `.shared`. A save carrying a
   pending `lever:<bureau>.…` agenda item, reopened and taken straight to the
   Standing Committee meeting, reaches `completeMeeting` before any service is
   touched, so `BureauActionRegistry.owner(forAgendaItemId:)` is nil and the carried
   item silently lapses. The same gap makes `BureauTask.directiveTasks`' first build
   after launch take the no-owner fallback path. Fix in one of the integrator's
   files: add to `Models/ControlShared.swift`
   ```swift
   extension BureauActionRegistry {
       /// Touch the six bureau services so every owner is registered before
       /// anything dispatches by bureau.
       static func warmUp() {
           _ = SecurityActionService.shared
           _ = PartyActionService.shared
           _ = EconomicActionService.shared
           _ = MilitaryActionService.shared
           _ = DiplomaticActionService.shared
           _ = StateMinistryActionService.shared
       }
   }
   ```
   and call `BureauActionRegistry.warmUp()` at the top of
   `GameBootstrapService.createNewGame` and wherever a saved game is opened
   (`ContentView`'s game-load path), and at the top of
   `StandingCommitteeMeetingService.completeMeeting` as a belt-and-braces guard.

4. **`NomenklaturaTests/SimulationHarness.swift`, `SimulationRunner.executeBureauMove`
   (:1403-1431).** It calls the deprecated `executeDirective(... targetOfficial:)`
   wrapper, which drops `.region`, `.post` and `.issue` targets and
   `move.viaCommittee`. Replace the call with
   `TurnCoordinator.shared.executeDirective(task, game: game, modelContext: context,
   target: move.target, viaCommittee: move.viaCommittee)` (the plumbing lane asked
   for the same). For the ministry this is what lets a strategy sign a targeted
   audit or drive, and R21's Committee route, from the harness.

5. **`Models/BureauTask.swift`, `DirectiveTarget.displayLabel(in:)`, `case .post`
   (:208-210).** The Quiet row of the audit picker reads as the bare post title, so
   the two rows for one post differ only by a suffix on one of them. Suggest
   `publish ? "\(title) (published)" : "\(title) (quietly)"`, matching the
   service's own result text.

6. **`Services/TurnCoordinator.swift`, deprecated wrapper (:503-531).** Its
   `targetMinistry` → `.post(ministry.rawValue, publish: false)` mapping passes a
   `MinistryDepartment` raw value as a post id; the ministry service accepts only
   the five sector-minister post ids (`StateMinistryActionService.ministryPostIds`),
   so every department but `agriculture` would be refused as "Not a ministry post".
   No caller passes `targetMinistry` (grep), so nothing breaks; delete the parameter
   with the wrapper.

### Fix-pass facts for the merge log

- `validateAction` and `availability(of:target:game:)` now share one
  `lockReason(_:target:game:checkCooldown:) -> LockReason?` (target, then cooldown,
  then the project cap), so the card and the portal show the same lock text.
- The service's `fourCosts(for:)` returns nil for `assume_county_debt` until P2
  adds the row; the text stays in `StateMinistryAction.fourCosts(for:)`.
- `ministry_cooldowns` and `ministry_projects` are saved with `.sortedKeys`
  (the cooldown dictionary's JSON was order-unstable).
- A carried-and-executed Committee item is recorded at importance 6; a rejected or
  lapsed one at 5.
- `executionTurns` of `initiate_audit` (2→1) and `reorganize_ministry` (3→1) were
  applied in P0 (display only, both always resolved at once): the P1 and P4a
  briefs should not re-apply them.
- The nil-target lenience (`MinistryTargetKind.accepts(nil) == true`) stays: the
  card builder reads availability untargeted and the harness still drops targets.
  P2/P4a flip it where their mechanics need the target.

### Integrator disposition (2026-10-18)

1. `DirectivePhaseView` `case "stateMinistry"` already read `targetKind` + `targetOptions`; `MinistryTargetType` and `StateMinistryAction.targetType` are deleted.
2. `TurnCoordinator.putToCommittee` no longer exists (the plumbing fix made each owner its own queue), so the service regained `queueForCommittee(_:target:game:) -> CommitteeAgendaItem?`: it validates, builds the `lever:ministry.…` item (`.policy`, player sponsor), appends it and calls `startCooldown(for:queuedTurn:in:)`. `TurnCoordinator.executeStateMinistryDirective` calls it on `viaCommittee`; nothing else spends the DP.
3. Registry warm-up — applied as `BureauActionRegistry.ensureRegistered()` (extension in `Models/BureauTask.swift`, since `ControlShared.swift` is frozen), called from the bootstrap, `TurnCoordinator.startTurn`, `completeMeeting` and `BureauTask.directiveTasks`.
4. Harness `executeBureauMove` — applied (`target: move.target, viaCommittee: move.viaCommittee`).
5. `displayLabel` `.post` Quiet row → "(quietly)" — applied.
6. Deprecated wrapper — deleted.
