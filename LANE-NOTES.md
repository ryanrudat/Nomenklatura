# LANE-NOTES — Military-Political (§10.5), P0

Branch `worktree-wf_9d057714-0db-5`, cut from 23a7f15. Files owned and edited:
`Models/MilitaryAction.swift`, `Services/MilitaryActionService.swift`,
`Views/Military/MilitaryPortalView.swift`, `Config/BalanceConfig+Military.swift` (new).
One compile-forced edit outside the lane: `Views/Directive/DirectivePhaseView.swift:908-912` (see §A).

Everything below is a change this lane needs in a file it does not own, with
the exact code, or a note for the merge.

---

## A. DirectivePhaseView (plumbing lane) — one edit already made, pickers needed

**Already made (compile-forced, 3 lines).** `MilitaryTargetType` lost `.unit` and
`.serviceArm` and gained `.cadre` (§10.5.11), and the exhaustive switch at
`DirectivePhaseView.swift:908-912` could not compile without it. The hunk is:

```swift
switch action.targetType {
// P0 (plumbing lane): `.cadre` gets its own picker (rank, then castOrder); until then it shares the officer picker.
case .officer, .cadre: return "officer"
case .theater: return "theater"
case .none: return nil
}
```
When you replace `generateMilitaryTasks`/`directiveNeedsTarget` with
`BureauTask.directiveTasks` and `DirectiveTarget`, take your version; nothing in
this lane depends on that hunk beyond compiling.

**Cadre picker (§10.5.3).** `political_vetting` (target `.cadre`) needs a picker
listing every character where `NomenklaturaService.shared.isCadre(c) && c.isActive`
and `NomenklaturaService.shared.post(heldBy: c, in: game)?.id` is not in
`MilitaryAction.armyCommandPostIds`, excluding anyone already held
(`MilitaryActionService.shared.vettingHoldUntil(c.id, game:) != nil`), sorted by
`(positionIndex desc, castOrder)`. It returns through `targetOfficer` (the service's
`validateAction`/`executeAction` take the cadre on that parameter). Until it exists
the officer picker (military track only) is used; `validateAction` refuses invalid
targets with a reason, so nothing executes wrongly.

**Theater picker.** Hide `.central` when `task.actionId == "frontier_exercise"`
(`TheaterCommand.neighborCountryId == nil`); the service refuses it anyway. Keep
the nil "whole army" row only for `nationwide_military_purge`.

**Committee route (R21, fix 10).** For an approval-flagged military card
(`validation.requiresApproval`: `purge_officer`, `nationwide_military_purge`,
`frontier_exercise` on `.western`, a senior `recommend_promotion` target) offer
*Act now* / *Put to the Committee*. Pass `viaCommittee: true` through to
`MilitaryActionService.executeAction(..., viaCommittee:)` (see §B). The result has
`queuedForCommittee == true`; `roll == 0`, `succeeded == true`, so the existing
`operationInitiated` formula spends the DP.

**Drafts (R17).** The portal no longer executes anything and shows "sign in the
directive phase". When `game.variables["directive_drafts"]` and its API exist, the
portal's `MilitaryActionCard` can call it from a DRAFT button; nothing in this lane
defines that key.

**`dir_<id>` cards.** Ids after P0: `enforce_discipline`, `recommend_promotion`,
`launch_ideological_campaign`, `investigate_corruption`, `political_vetting`,
`purge_officer`, `frontier_exercise`, `nationwide_military_purge` (8; `garrison_rotation`
is P1). Deleted: `publish_political_report`, `service_arm_inspection`,
`military_political_reform`, `block_promotion`, `theater_political_directive`.
`isAvailable`/`unavailableReason`/`cooldownRemaining` come from
`MilitaryActionService.shared.availability(of:target:game:)` (`LockReason?`) or
`validateAction`; `MilitaryAction.treasuryCost` is static except the exercise, so
read the price through `MilitaryActionService.shared.treasuryCost(for:game:)`.

---

## B. TurnCoordinator (plumbing lane)

`TurnCoordinator.swift:467-473` still compiles: `executeAction` keeps a deprecated,
ignored `targetUnit: String? = nil`. Drop it when you rewrite the call. New
signature:

```swift
MilitaryActionService.shared.executeAction(
    action,
    targetOfficer: officer,          // .character(id) or .cadre(id) → GameCharacter
    targetTheater: theater,          // see DirectiveTarget note below
    viaCommittee: move.viaCommittee, // R21
    for: game,
    modelContext: modelContext
)
```
The service writes `game.recordBureauUse(.militaryPolitical)` itself whenever a
directive takes effect or is queued (fix 7), so a second write at the call site is
harmless but unnecessary.

**`DirectiveTarget` has no theater case.** `MilitaryActionService.availability/preview`
accept a theater as `.region(theater.rawValue)` for now. If ControlShared gains
`case theater(TheaterCommand)` (recommended; `leverKey` = rawValue), switch
`resolveTarget(_:game:)` in MilitaryActionService to it — a one-line change there.
The Committee item id is built by `MilitaryActionService.leverId(actionId:targetKey:turn:)`
in `LeverAgendaId`'s format (`lever:military.<id>:<officerUUID|theater|none>:<turn>`).

---

## C. StandingCommitteeMeetingService.completeMeeting (plumbing lane)

Dispatch every `lever:` item — passed **and** failed (a rejection must lapse the
item with the DP spent) — to its owner. After the `for result in results where result.passed`
loop at :437-440 add:

```swift
// Control-state levers put to the vote (R21): each bureau resolves its own.
for result in results {
    guard let leverId = result.item.relatedLeverId,
          let owner = BureauActionRegistry.owner(forAgendaItemId: leverId) else { continue }
    owner.resolveAgendaItem(result.item, passed: result.passed, game: game)
}
```
`MilitaryActionService` registers itself in `init`; it is touched every turn by
`GameEngine.processBureauOperations`, so the registry holds it before any meeting.
Note `owner(forAgendaItemId:)` parses the **lever id**, which lives in
`item.relatedLeverId`, not `item.id` (a UUID string).

---

## D. NomenklaturaService (board lane)

**Clearance Hold fill routes (§10.5.3).** State and portal are built here:
`MilitaryActionService.shared.isVettingHeld(_ characterId: UUID, postId: String, game: Game) -> Bool`
(true only for `mpd_head`, `capital_district`, `general_staff`;
`MilitaryAction.vettingHeldPostIds`), `vettingHoldUntil(_:game:) -> Int?`,
`liftVettingHold(on:game:)`. Please add the reads:

```swift
// candidatePool(for:board:game:) — inside the filter, after the isCadre guard:
if MilitaryActionService.shared.isVettingHeld(character.id, postId: post.id, game: game) { return false }

// actingPick(for:by:...) — exclude held cadres from its own pool the same way.

// promote(_:game:) — in the `open` filter:
guard !MilitaryActionService.shared.isVettingHeld(character.id, postId: post.id, game: game) else { return false }

// appoint(_:to:game:) and rotate(_:to:game:) — before any cost is charged:
if let until = MilitaryActionService.shared.vettingHoldUntil(character.id, game: game),
   MilitaryAction.vettingHeldPostIds.contains(postId) {
    return .refused("Political clearance withheld until turn \(until)")   // use the service's refusal shape
}
```

**Recommend scope (§10.5.10).** The design adds `promote(_:game:track: String? = nil)`:
with `track` set, `open` is filtered to `post.track == track` before the same-track
ordering. This lane gates the call on an open militaryPolitical-track post in range
and otherwise gives gratitude only (`MilitaryActionService.recommendForCommand`), so
behaviour matches without the parameter; add it and switch the call when convenient
(`// P0 (NomenklaturaService lane)` comment marks the site).

**castOrder (§5.11, P0).** `candidatePool` (:737) sorts by `templateId` and `rankOrder`
(:803) ties on it; the hold's "brittle" path and Clean Ranks rely on castOrder ties.
Clean Ranks already breaks ties by `castOrder` in this lane.

**Guardian demands (P2).** `grantedVacancy`, the hold's Grant lock and the
"filling capital_district/general_staff against a granted demand = refusal" rule are
left as `// P2:` comments in MilitaryActionService.

---

## E. GameEngine (engine lane)

**Fix 6 — campaign results.** `MilitaryActionService.completeCampaign` now records
its own `GameEvent` (`.outcome`, importance 6) for every completion, so the `_ =` at
`GameEngine.swift:1610` can stay for the military call. If you add a generic
"record every bureau result as a GameEvent" wrapper at the call site, skip the
military one or the player sees it twice.

**Fix 9 (P1) — militaryLoyalty drift** in `applyStatDrift`: above 70, −1 a turn.
Tunables to declare where you add it (not in this lane's file, to avoid a duplicate
symbol): `milLoyaltyDriftCeiling` 70, `milLoyaltyDriftPerTurn` 1.

**Doctrine drift moved.** The `military_doctrine_reformed` flag and
`MilitaryAction.doctrineReformFlag` are gone. `advanceCampaigns` now reads the
`military_commissars` slot: readiness +1 a turn to
`BalanceConfig.militaryDoctrineReadinessCeiling` (75) under `commissar_advisory` /
`commissar_senior_only`, to `milDoctrineAbolishedReadinessCeiling` (85) under
`commissar_abolished`. `BalanceConfig.swift:2128-2134`'s comment should say so
(this lane may not edit that file). `military_political_reform` no longer exists.

---

## F. InternationalEventService (world/diplomacy lane) — fix 8 deterrence

At the crisis roll (`InternationalEventService.swift:615-616`), for a country with
`borderingRegionId`:

```swift
var crisisChance = country.diplomaticTension / BalanceConfig.crisisEventChanceDivisor
if country.borderingRegionId != nil {
    let deterrence = BalanceConfig.milDeterrenceBase - Double(game.militaryReadiness) / BalanceConfig.milDeterrenceDivisor
    crisisChance = Int((Double(crisisChance) * deterrence).rounded())   // 1.0 at readiness 50, 0.85 at 80
}
```
Declare beside it: `static var milDeterrenceBase: Double = 1.25`,
`static var milDeterrenceDivisor: Double = 200`. This moves every strategy's window
(§8.4 re-baseline list).

---

## G. Content lane (C) — ids and text

- Country ids the exercise expects (`TheaterCommand.neighborCountryId`): `korvath`
  (western), `zimograd` (northern), `marzovia` (southern), `atlantic_union` (eastern).
  At 23a7f15 the countries still carry the old ids, so
  `MilitaryActionService.neighbor(of:game:)` falls back to the first country (sorted
  by `countryId`) whose `borderingRegionId` equals the command's `zoneId`
  (`zone_7`, `zone_4`, `zone_6`, `zone_5`). Give those four countries those
  `borderingRegionId`s or the design's ids and the fallback becomes moot.
- Faction id for the Red Families is read as `"princelings"`
  (`MilitaryActionService.princelingsFactionId`). If the faction is renamed, change
  that one constant.
- Text this lane wrote (fictional, Year 104): `political_vetting`, `purge_officer`
  (Remove from Command) and `frontier_exercise` names/descriptions, their result
  lines, the Committee item description, the exercise answer event, the two
  detention `fateNarrative`s, the portal's price note / holds card / four-cost
  strings. Everything else in the three files keeps its pre-existing text for C
  (headers, category labels, `officeLabel` values, `TheaterCommand`
  displayName/strategicFocus, the re-skins' descriptions, "Entire Armed Forces").
  Deleted portal text that no longer needs rewriting: the Purge Scope sheet, "Pos N+",
  `NoMilitaryActionsView` and `LockedMilitaryActionsPreview` ("Unlocks at Position N").

---

## H. Deferred inside this lane (comments at the call sites)

- `// P1:` `garrison_rotation` (§10.5.8) is not defined; the portal lists 8 actions.
  `societySquareForceNoCommander` after a removal (§10.5.4).
- `// P2:` `grantedVacancy` / demand lock (§10.5.3, §10.5.10); finance-layer +5 on
  the Inspectorate; reliance_G.
- `// P3:` Study Drive's Lodestar +5; `ThoughtWorkService.applyAudienceCost` for a
  hawkish exercise.
- `// P4a:` Inspectorate finding terms; R20 `factionCampaignLock` for Clean Ranks.
- Impulses already go through the `ControlHooks` seams (no-ops until P1):
  Clean Ranks `visibleRepression` I 2 on urbanMiddle and its `informationShock`;
  Remove from Command's and the Study Drive's `informationShock`; the hold's
  `addReliance("first_deputy_protection", 2)`.

## I. Tests

- `TierDHookTests.testTheaterScopedMilitaryPurgeDirectiveCreatesScopedCampaign`
  unchanged and green: Clean Ranks keeps its approval flag (Act now = bypass cost),
  no treasury, `initiateCampaign` path intact.
- `MilitaryBureauTests` (§10.5.13) is not added here (no new test file per the brief).
