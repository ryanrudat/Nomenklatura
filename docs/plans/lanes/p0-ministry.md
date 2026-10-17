# LANE-NOTES — State Ministry (§10.7), P0

Branch `worktree-wf_9d057714-0db-7`, cut from 23a7f15. Files owned and changed:
`Models/StateMinistryAction.swift`, `Services/StateMinistryActionService.swift`,
`Views/Ministry/StateMinistryPortalView.swift`, `Config/BalanceConfig+Ministry.swift` (new).
Everything below is a change this lane needs in a file it does not own, or a
fact another lane should know.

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
