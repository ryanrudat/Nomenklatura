# Lane notes: bureau plumbing (§10.1, R17, R21)

Branch `worktree-wf_9d057714-0db-1`, cut from 23a7f15. Files touched are listed in the
structured report. These notes are for the other lanes and for the merge: changes this
lane needed in files it does not own, and contracts the bureau lanes build against.

## Contracts this lane ships

- **One spend site.** `TurnCoordinator.executeDirective(_ task: BureauTask, game: Game,
  modelContext: ModelContext, target: DirectiveTarget? = nil, viaCommittee: Bool = false,
  viaDecree: Bool = false) -> BureauOperationsService.TaskExecutionResult`. It spends
  `BalanceConfig.directivePointCost` (1) only when `result.tookEffect`, then calls
  `game.recordBureauUse(bureau)` and pays `directiveTrackAffinityGain`. It guards
  `directivePoints > 0` and, on the decree path, a decree charge. The old six-parameter
  signature survives as a deprecated wrapper that maps to a `DirectiveTarget`
  (country → `.country(countryId)`, officer/official/character → `.character(id)`,
  theater → `.region(theater.rawValue)`, ministry → `.post(department.rawValue, publish: false)`).
- **`TaskExecutionResult.tookEffect`** (R17): true on every path past validation (a won
  or lost roll, a no-roll action, a started operation, a queued Committee item), false on
  a refusal. `operationInitiated` is a computed alias. `BureauOperationsService.executeTask`
  and the three per-bureau executors in `TurnCoordinator` run `validateAction` first, so a
  refusal spends nothing.
- **Drafts** (R17): `DirectiveDraft {bureau, actionId, variantId?, target?, viaCommittee, turn}`
  (Codable, Identifiable; `id` = `<bureau>.<actionId>:<variant|->:<targetKey|none>:<turn>`) and
  `DirectiveDraftStore.add/remove/drafts(in:)/clear(game:)` over
  `game.variables["directive_drafts"]` (sorted-key JSON). `TurnCoordinator.advanceToNextTurn`
  clears unsigned drafts. **Portals: call `DirectiveDraftStore.add(DirectiveDraft(bureau:,
  actionId:, variantId:, target:, viaCommittee:, turn: game.turnNumber), game:)`** to draft;
  the directive phase's DRAFTS block signs or discards.
- **One builder:** `BureauTask.directiveTasks(for:game:)`. `BureauOperationsService.getAvailableTasks`
  now delegates to it for every bureau. Availability: a registered `BureauActionOwner`'s
  `availability(of:target:nil, game:)` wins; else the service's `validateAction` where a nil
  target is meaningful; else the cooldown. `BureauTask.cooldownRemaining(actionId:bureau:game:)`
  reads each service's tracker.
- **`DirectiveTargetOptions`** (optional protocol in `Models/BureauTask.swift`):
  `func targetOptions(for actionId: String, game: Game) -> [DirectiveTarget]`. An owner that
  conforms gets its list shown as the picker (`.issue`, `.post`, `.treaty` and anything
  else); otherwise the view maps target types itself (below). `DirectiveTarget.displayLabel(in:)`
  prints any target.
- **Committee route** (R21): `executeDirective(..., viaCommittee: true)` on an action that
  needs the vote dispatches to the owner's own queue, which writes the
  `lever:<bureau>.<actionId>:<target|none>:<turn>` item **and starts the cooldown**:
  `SecurityActionService.putToCommittee`, `PartyActionService.queueForCommittee`,
  `MilitaryActionService.executeAction(viaCommittee:)`, `DiplomaticActionService.executeAction(viaCommittee:)`,
  `StateMinistryActionService.queueForCommittee`. The plumbing keeps two shared guards before
  dispatch: a Committee must be seated, and no motion for the same bureau + action (+ target key
  when one was chosen) may already be pending, whatever its turn. The result is `tookEffect: true`
  (the DP is spent); a refusal spends nothing. `BureauTask.requiresCommitteeApproval(actionId:
  category:target:game:)` is the shared flag reader: the model flag, or the service's
  `validateAction(...).requiresApproval` for the resolved target (Security's `requiresApprovalAbove`
  for a character or detainee, the Military's senior promotion and the March exercise).
  `BureauTask.offersCommitteeRoute` is false for the Party plenum, which keeps only the bypass cost.
- **Target requirement:** `BureauTask.needsTarget(actionId:category:game:)` says whether a nil
  target would sign blind. The Ledger drafts such a card even in the directive phase; the
  directive phase's DRAFTS block opens the picker for a target-less draft.
- **Neglect:** `BureauChiefAgencyService.didIssueDirective` reads
  `game.lastBureauUseTurn(track) == game.turnNumber` for every track. Security's neglect
  calls `ControlHooks.addLeverageMod(postId: "state_protection", amount:
  BalanceConfig.bureauNeglectSecurityLeverageMod (5), game:)`; `sec_chief_suspicion_<id>` is no
  longer written, and the RNG draw that picked the member is gone (a re-baseline item:
  DoNothing/Random streams shift after the first Security neglect cycle).

## How targets travel (owners: read these in your executors / resolveAgendaItem)

| Action target type | `DirectiveTarget` | Resolved to |
|---|---|---|
| Security `.character` | `.character(UUID)` / `.cadre(UUID)` / `.detention(UUID)` | `GameCharacter` (detention → its target character) |
| Security `.faction`, Party `.faction` | `.faction(factionId)` | `GameFaction` / `targetFactionId` |
| Security `.sector` (Inspection Team, §5.10) | `.region(regionId)` | resolved (`BureauOperationsService.resolvedRegionId`), **not yet passed**: `SecurityActionService.executeAction` takes no region (`// P0 (10.2.4)`) |
| Party `.unitedFront` (Common Cause) | `.segment(SegmentId)` | **not yet passed**: `PartyActionService.executeAction` has no `targetSegment` (`// P1 (10.3.3)`) |
| Party `.character` | — | no Party action takes a character any more (`PartyTargetType` is faction / segment / none; `.department` is unused); appointments are the board's |
| Military `.officer` | `.character(UUID)` | `targetOfficer` |
| Military `.theater` and the purge's optional scope | `.region(theater.rawValue)` | `TheaterCommand(rawValue:)` (10.5.1 fix 10's lever key) |
| Foreign `.country` | `.country(countryId)` | `ForeignCountry` |
| Foreign `.treaty` | `.country(countryId)` from the picker (countries with a treaty), or `.treaty(treatyId)` from an owner's options | the country holding it |
| Ministry `.ministry` | `.post(postId, publish: false)` over the government posts | `MinistryDepartment(rawValue: postId)` (matches finance, agriculture) and the post's holder |
| Ministry `.official` | `.character(UUID)` | `targetOfficial` |
| Ministry `.region` | `.region(regionId)` | **not yet passed** (`// P0 (10.7.1)`) |

`recommend_prosecution` opens the detention picker (10.2's trial-referral gate): the
`.detention(UUID)` resolves to the detainee as `targetCharacter`.

## Changes needed in files this lane does not own

1. **`NomenklaturaTests/SimulationHarness.swift` :812-819 (harness lane).** The directive
   list is `ExpandedCareerTrack.allCases.flatMap { getAvailableTasks(for:) } +
   diplomaticDirectiveTasks(game:)`. `getAvailableTasks` now returns every bureau's cards
   (Security 4 → 14 at 23a7f15, two of them "not yet in force"; Party 0 → 9; Military and Ministry new; Foreign now duplicated by the
   mirror). Replace with `BureauTask.directiveTasks(for:game:)` per bureau, filter the legacy
   strategies to `SimulationRunner.legacyDirectiveIds` (§8.4 (5)), and delete the
   `diplomaticDirectiveTasks` mirror (:957-985). Until that lands the legacy windows move
   (Greedy takes the cheapest card by network cost, and generated cards carry none).
   The `executeDirective(... targetCountry:)` call at :841 compiles on the deprecated wrapper;
   switch it to `target: .country(country.countryId)`.
2. **`NomenklaturaTests/TierDHookTests.swift` :394** calls the deprecated wrapper with
   `targetTheater: .eastern`; switch to `target: .region(TheaterCommand.eastern.rawValue)`.
3. **Committee lane, `StandingCommitteeMeetingService.completeMeeting` (:399):** dispatch
   items whose `relatedLeverId` parses through `BureauActionRegistry.owner(forAgendaItemId:)`
   to `resolveAgendaItem(_:passed:game:)`. `applyItemEffects` is harmless for these items
   (no `effects`).
4. **Owner lanes:** R21 says the cooldown starts when the item is queued. The services expose
   no public `setCooldown`, so `TurnCoordinator.putToCommittee` does not start it (comment at
   the call site). Start it in `resolveAgendaItem`, or expose a setter and this lane will call it.
5. **Security lane:** `SecurityActionService.executeAction` needs a region parameter for
   `order_vertical_inspection` (`.region` target, resolved by
   `BureauOperationsService.shared.resolvedRegionId(target, game:)`), and the two new action
   ids `rectify_the_organs` and `hold_passport` that `sec_rectify_organs` / `sec_hold_passport`
   reference. Until they exist those two cards show "Not yet in force".
6. **Party lane:** `PartyActionService.executeAction` needs `targetSegment: SegmentId?` for
   Common Cause (`.segment` target).
7. **Ministry lane:** `StateMinistryActionService.executeAction` needs a region for `.region`
   targets; `.post(_, publish:)`'s publish flag is carried but not read.
8. **Foreign lane:** `executeDiplomaticDirective` reports `roll: 0` and the validated chance
   until `ActionExecutionResult` gains `roll`/`successChance` (10.6.6 item 3).
9. **`Config/BalanceConfig.swift`:** `securityChiefSuspicionPerNeglect` (:803) is now unread
   and can be deleted when that file is next touched.

## Deviations from the brief / design (with why)

- The view's "region" picker doubles as the theater picker for Military `.theater` actions
  (emitting `.region(theater.rawValue)`), since `DirectiveTarget` has no theater case and
  10.5.1 fix 10 keys the lever on the theater's raw value.
- Ministry `.ministry` actions pick a government post (`.post`) instead of a
  `MinistryDepartment`; the department was cosmetic in the service (result text only) and
  §10.7.1 removes the department target type.
- `CommitteeAgendaItem.priority` is `.important` ("normal or the nearest": `.routine` risked
  being trimmed by the proposal generator's agenda cap).
- The Ledger's `TaskConfirmationSheet` (ActionableTasksSection) used to execute for free via
  `BureauOperationsService.executeTask`. It now drafts (outside the directive phase) or signs
  through `executeDirective` (inside it), so there is no free surface left.
- `BureauChiefAgencyService` no longer draws from `game.rng` for the Security neglect
  consequence (the draw only chose the member for the deleted suspicion counter).

## Requests after the fix pass

Changes the fix pass needs in files this lane does not own (the integrator applies them).

1. **§8.4 re-baseline list (design doc + harness lane).** Add an explicit entry: "the Security
   neglect consequence no longer draws from `game.rng` (`BureauChiefAgencyService.applyChiefConsequence`,
   `.securityServices`: the draw only picked the member for the deleted `sec_chief_suspicion_<id>`
   counter). DoNothing/Random/Greedy streams shift after the first Security neglect cycle
   (turn ≈ 6)." The §8.6 merge gate only excuses listed items; list it before measuring windows.
2. **`NomenklaturaTests/SimulationHarness.swift` :1088 and :1421 (harness lane).** Both still
   call the deprecated six-parameter `executeDirective`; switch to `target:` (`.country(country.countryId)`;
   the move's own `DirectiveTarget` at :1421) and pass `viaCommittee: move.viaCommittee`. The
   `legacyDirectiveIds` pin and the `diplomaticDirectiveTasks` mirror deletion (item 1 above) are
   still outstanding. `TierDHookTests.swift:394` likewise: `target: .region(TheaterCommand.eastern.rawValue)`.
3. **`Services/SecurityActionService.swift`, `putToCommittee` (Security lane).** It guards on
   `action.requiresCommitteeApproval`, so an action that needs the vote only through
   `requiresApprovalAbove` (a target above the threshold) shows the route chooser (the flag reader
   now uses `validateAction(...).requiresApproval`) but *Put to the Committee* is refused with
   "cannot be put to the Committee as it stands". Replace the guard with the validation's
   `requiresApproval` so the threshold cases queue too; `resolveAgendaItem` already re-validates.
4. **`Models/StateMinistryAction.swift` (Ministry lane).** `MinistryTargetType` and
   `StateMinistryAction.targetType` are now unread: `DirectivePhaseView.targetPicker` reads
   `targetKind` and `StateMinistryActionService.targetOptions(for:game:)`. Delete both, as the
   model's comment asks.
5. **`Config/BalanceConfig.swift:803` `securityChiefSuspicionPerNeglect`** is dead (restated).
6. **Text pass.** The refusal "Economic Planning rows are Attention levers on the Plan portal, not
   directives" (`TurnCoordinator.executeDirective`, `BureauOperationsService.executeTask`) is design
   jargon shown in the result overlay; reword in-world. Left as it is here per the fix-pass rule on
   display strings.

Checker findings not acted on, with why: the deprecated wrapper's `targetMinistry` ordering is
latent (no caller passes a ministry; one `DirectiveTarget` can carry one thing, and the official is
the specific one); `CommitteeAgendaItem.priority` is now each owner's choice, since the plumbing no
longer builds the item; `recordBureauOperationResult` outside `processBureauOperations` is within the
fix-pass brief's allowed region; LANE-NOTES.md was folded into this file by the merge.

### Integrator disposition (2026-10-18)

1. §8.4 re-baseline entry — applied (design doc §8.4 list now names the Security neglect draw and the Committee vote stream).
2. Harness :1088/:1421 and TierDHookTests:394 — applied; the deprecated `executeDirective` wrapper is deleted, `legacyDirectiveIds` is pinned to `DiplomaticAction.legacyIds`, the `diplomaticDirectiveTasks` and `bureauDirectiveTasks` mirrors are gone.
3. `SecurityActionService.putToCommittee` — applied: the guard is `action.requiresCommitteeApproval || validation.requiresApproval`.
4. `MinistryTargetType` / `StateMinistryAction.targetType` — deleted.
5. `securityChiefSuspicionPerNeglect` — skipped: `Config/BalanceConfig.swift` is frozen for P0; the dead tunable waits for the config pass.
6. Jargon refusal string — skipped (text pass).
