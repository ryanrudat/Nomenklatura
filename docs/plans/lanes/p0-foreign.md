# LANE-NOTES — Foreign Affairs (§10.6), P0

Branch `worktree-wf_9d057714-0db-6`, cut from 23a7f15. Everything below is a
change this lane needs in a file it does not own, or a hand-off another lane
or phase picks up. Paths are relative to `Nomenklatura/Nomenklatura/` unless
they start with `Nomenklatura/`.

## What this lane shipped (for the merge)

- `Models/DiplomaticAction.swift`: 15 actions. CUT `issue_ultimatum`,
  `recognize_government`; MERGED `meet_foreign_official` into
  `authorize_backchannel` (no reference outside its definition);
  REPLACED `nuclear_posturing` with `rare_earth_squeeze` (its `nuclear_alert`
  flag had no reader). Base chances carry the folded Position-8 tier bonus
  (+25 departmental, +20 senior, +15 executive, +5 supreme), so pre-Minister
  odds are unchanged. `canBeDecree`, `canBeOverridden`, `requiredTrack`,
  `availableActions(forPositionIndex:)`, `actions(inCategory:)` and the
  empty `.observer`/`.analyst` categories are gone. NEW
  `DiplomaticAction.legacyIds` pins the 14 survivors. `DiplomaticActionRecord`
  gains `targetTreatyId`.
- `Services/DiplomaticActionService.swift`: conforms to `BureauActionOwner`
  (`availability`, `preview`, `fourCosts`, `resolveAgendaItem`) and registers
  in `init`. `ActionExecutionResult` gains `tookEffect`, `roll`,
  `successChance`. The Minister's modifier is inside `calculateSuccessChance`
  before the 5–95 clamp. `game.rng` is written back right after the roll
  (item 9). Gates: trade through `TradeService.signTradeAgreement` with
  renewal on a duplicate; pact Compact-only (`.socialist`), one per partner,
  `dipPactTurns`; credit package Compact+Unaligned (`.socialist`,
  `.nonAligned`), one per partner, `dipCreditTurns`; operation never nuclear
  or Concord (`.capitalist`); the squeeze only on the Concord lead. Hostility
  test `DiplomaticActionService.isHostile(relationshipChange:tensionChange:)`
  is passed to the ripples and to ConsequenceEngine. Every executed action
  writes a completed record; unknown-id records are dropped and completed
  ones pruned after `dipRecordKeepTurns`. `executeAction` calls
  `game.recordBureauUse(.foreignAffairs)` on every path past validation.
  NEW `directiveTask(for:game:)` / `directiveTasks(for:)` build `dir_<id>`
  cards with `isAvailable`, `unavailableReason`, `cooldownRemaining`. NEW
  `recurringReportLines(for:)` exposes the "Trade measures", "Expeditionary
  contingent" and "Development credit" amounts. NEW
  `countryHoldingTreaty(id:in:)`, `concordLead(in:)`, `embassyPost(for:)`.
- `Views/Embassy/EmbassyPortalView.swift`: the Actions tab signs through
  `TurnCoordinator.executeDirective` at 1 DP (R17), with *Put to the
  Committee* / *Act now* for SC actions; a treaty picker for Withdraw and a
  WITHDRAW button on treaty rows; tiles show the no-target chance and the
  nil-target lock reason; the dossier groups by `PoliticalBloc` (the rival
  bloc shows again); both `ForEach` collisions use `\.id`; tier badges,
  `PositionIndicatorBanner`, `lockedActions` and `LockedActionsPreview` are
  deleted.
- `Services/InternationalEventService.swift`: the NPC diplomacy extension
  (evaluator, executor, briefing generators, `NPCDiplomaticActionPlan`) is
  deleted (R18). A stub `processNPCDiplomaticActions` returning `[]` and the
  `NPCDiplomaticEvent` struct remain ONLY because `WorldSimulationService`
  still calls/uses them (see below).
- `Config/BalanceConfig+Foreign.swift`: the `dip*` block and the P0
  `concordRareEarth*` statics.

## Interim handoff the plumbing lane replaces

`TurnCoordinator.executeDirective` takes only `targetCountry`, so the Embassy
portal stages the treaty choice and the Committee route on the service:
`DiplomaticActionService.shared.stageDirectiveOptions(treatyId:viaCommittee:)`,
consumed by the next `executeAction`. Delete `stageDirectiveOptions`, the two
staged fields and `EmbassyDirectiveSigner`'s use of them once
`executeDirective(_:game:modelContext:target:viaCommittee:)` exists; the
portal then passes `.treaty(id)` / `.country(id)` and `viaCommittee` directly.

## Changes needed in files this lane does not own

### Services/TurnCoordinator.swift — `executeDiplomaticDirective` (:488-512)
Replace the result mapping with:
```swift
return BureauOperationsService.TaskExecutionResult(
    succeeded: result.succeeded,
    roll: result.roll,                 // was 0
    successChance: result.successChance, // was action.baseSuccessChance
    description: result.description,
    networkCostApplied: 0,
    operationInitiated: result.tookEffect, // → tookEffect once the field is renamed (item 3)
    errorMessage: result.tookEffect ? nil : result.description
)
```
Until this lands, a failed immediate roll and a Committee-queued action spend
no DP (the pre-existing item-3 gap). With `DirectiveTarget`, call
`DiplomaticActionService.shared.executeAction(action, targetCountry:,
treatyId:, viaCommittee:, for:, modelContext:)` resolving `.country(id)` →
country and `.treaty(id)` → `countryHoldingTreaty(id:in:)`. Writing
`bureau_last_directed` here is harmless: the service already calls
`game.recordBureauUse(.foreignAffairs)` on every path past validation.

### Views/Directive/DirectivePhaseView.swift
- `generateDiplomaticTasks` (:810) → `DiplomaticActionService.shared.directiveTasks(for: game)`
  (or §10.1's `BureauTask.directiveTasks(for: .foreignAffairs, game:)` built on
  it). Cards then carry `isAvailable`/`unavailableReason`/`cooldownRemaining`.
  Drop the `minPosition` filter (item 10).
- `directiveNeedsTarget` (:896): `.treaty` → a treaty picker keyed on
  `DirectiveTarget.treaty(id)` (countries with treaties → their treaties;
  `TreatySelectionSheet` in EmbassyPortalView is a reference). Today Withdraw
  from a Treaty is unreachable from the directive phase.
- Country picker (:965-1030): disable rows whose
  `validateAction(action, targetCountry:, for:)` fails and show the reason
  (the squeeze passes only for the Concord lead; the pact only for `.socialist`).
- SC actions: offer *Put to the Committee* / *Act now* (R21); pass
  `viaCommittee` through `executeDirective`.

### Services/StandingCommitteeMeetingService.swift — `completeMeeting` (:399)
Dispatch lever items to their owners, for every result (passed or not):
```swift
for result in results {
    if let leverId = result.item.relatedLeverId,
       let owner = BureauActionRegistry.owner(forAgendaItemId: leverId) {
        owner.resolveAgendaItem(result.item, passed: result.passed, game: game)
    }
}
```
Registry caveat: owners register in their `init`, so the owner exists only
once `DiplomaticActionService.shared` has been touched in this process. The
dispatcher should fall back by bureau (`LeverAgendaId.parse(id)?.bureau ==
.foreignAffairs` → `DiplomaticActionService.shared`) or the registry should
resolve lazily, otherwise a saved game whose first meeting runs before any
diplomatic call drops the item.

### Services/ConsequenceEngine.swift — `generateDiplomaticConsequences` (:309-382) (item 4)
- NEW `BalanceConfig.dipConsequenceScale: Int = 30` (not defined by this lane,
  to avoid a duplicate symbol; put it in the Foreign Affairs block).
- Add parameters `openedTradeTreaty: Bool` (true when the act signed or
  renewed a trade treaty; the service can pass `effects.triggersTreaty ==
  .tradeAgreement && succeeded`).
- Scale every stat effect by `s = min(1, Double(abs(relationshipChange) +
  max(0, tensionChange)) / Double(BalanceConfig.dipConsequenceScale))`, i.e.
  `Int((Double(draw) * s).rounded())` on each drawn value, drawing exactly as
  today so the stream is unchanged.
- In the non-hostile branch, schedule the `.tradeAdjustmentFeedback` treasury
  +5…+10 ONLY when `openedTradeTreaty`; keep the allies' standing +2…+3. The
  protest, the exchange and the back-channel stop being treasury sources.
- Re-baseline: items 4 and 9 are on §8's list; the service's `wasHostile` now
  comes from `isHostile`, so `recommend_protest` already schedules retaliation
  (s ≈ 0.17 once scaling lands) instead of a payout.

### Services/DiplomaticRippleService.swift — `applyRegionalImpact` (:114-121) (P1)
The border hit's `popularLoyalty −3` lands in §2.5's `regionShock` through
`SocietyService` once P1 ships (10.6.9 P1 row). No P0 change; the protest
now reaches it because `wasHostile` is true for tension-only acts.

### Services/EconomyService.swift — `processEconomy` (item 8, R5)
Charge `DiplomaticActionService.shared.recurringReportLines(for: game)` as
expense lines ("Trade measures", "Expeditionary contingent", "Development
credit"), then delete the treasury writes in
`DiplomaticActionService.processOngoingDiplomaticStates` (the two
`game.applyStat("treasury", …)` calls; the `militaryLoyalty` drain, the
alarm and casualty impulses stay there) and the aid case's
`game.applyStat("treasury", change: -5)` in
`InternationalEventService.processTreatyEffects` (:127-131), whose
`relationship +1` drip becomes §6.4 `influence_c` in P5. Until then the
credit package is charged −5/turn for `.socialist` partners (the legacy term)
and nothing for Unaligned ones.

### Services/InternationalEventService.swift (not this lane's to change beyond R18)
- `processTreatyEffects` `.mutualDefense` case (:133-139): fire the Concord
  +1 tension term once for all pacts, and only while that Concord state's
  tension is below NEW `dipPactTensionCeiling` (60) (10.6.2 pact row).
- CUT (10.6.5): `executeDiplomaticAction(_: DiplomaticActionType…)` (:338-478),
  `DiplomaticActionResult` (:743), `proposeTreaty` (:484), `terminateTreaty`
  (:581), with `DiplomaticActionType` (`Models/ForeignCountry.swift:1278`),
  `AccessLevel.availableActionTypes` (`Models/World/AccessLevel.swift:285`)
  and `NewspaperGenerator.recentDiplomaticActions` (:1802), which should read
  `DiplomaticActionService.shared.records(for:)` instead and classify with
  `DiplomaticActionService.isHostile`.

### Services/WorldSimulationService.swift (R18)
Delete `processNPCDiplomacy` (:77-88) and its call, `convertNPCEventToWorldEvent`,
`generateNPCEventHeadline`, `generateNPCEventDescription` (:90-168). Then
delete the stub `processNPCDiplomaticActions` and `struct NPCDiplomaticEvent`
in `InternationalEventService.swift`, `NPCDiplomaticActionType`
(`Models/NPCBehaviorTypes.swift:822-875`), and
`NewspaperGenerator.generateDiplomaticActionHeadline` /
`generateDiplomaticSecondaryStory` (:1655, :1742), which have no callers.

### Services/BureauChiefAgencyService.swift (item 6)
`didIssueDirective` `.foreignAffairs` case: read
`game.lastBureauUseTurn(.foreignAffairs) == game.turnNumber` and delete
`diplomaticActionDispatched` + `DiplomaticTurnProbe` (:117-135). Until then
the scan still works: immediate actions now write records with
`initiatedTurn == turn`, so they count as attention.

### NomenklaturaTests/SimulationHarness.swift
- `SimulationRunner.diplomaticDirectiveTasks` (:959-985) →
  `DiplomaticActionService.shared.directiveTasks(for: game)` and filter on
  `isAvailable` (already done at :817).
- `legacyDirectiveIds`: the four `sec_*` ids plus
  `DiplomaticAction.legacyIds.map { "dir_\($0)" }`.
- `nextDirective` (:323) still compiles: it reads `successEffects` only.

### Config/BalanceConfig.swift (§8.4 placement, on merge)
Move the `dip*` block from `BalanceConfig+Foreign.swift` beside "Tier D
(Diplomatic)" (:2040) and `concordRareEarth*` into "Firms, Exports & Overseas";
add the block to §8.4's group list. P5 adds `concordRareEarthFreezeTurns` (6),
`concordRareEarthLeverageStep` (25), `concordRareEarthLeverageStart` (100),
`concordRareEarthReprisalTurns` (4), `concordRareEarthDistortion` (3),
`concordRareEarthCorruption` (2), `concordRareEarthLateAlarm` (10),
`concordRareEarthSpentAlarmFloor` (15), `dipReciprocalAssets` (10),
`dipReciprocalExposure` (10), `dipExchangeInfluence` (3), `dipCreditInfluence`
(1), `dipCreditReportPad` (10), `dipCreditKitAlarm` (2); P3 adds
`dipOperationN` (4), `dipOperationFailA` (10).

## For lane C (content)
- Item 15 texts: RE-SKIN names/descriptions for the 9 re-skins (Lodge a
  Protest, Compact Defense Treaty, Development Credit Package, Impose/Lift
  Trade Measures, Authorize Expeditionary Operation, Bring the Contingent
  Home, Withdraw from a Treaty, Scholarship and Exchange Accord); the
  `.supreme` result template "Historic … achieved" (wrong for a lift or a
  withdrawal); the bloc headers in `NationDossiersSection.blocDisplayName`
  (now keyed on `PoliticalBloc`, strings unchanged) and `ColdWarTheme` in the
  preview; `DiplomaticActionCategory.displayName`s.
- `DiplomaticActionService.embassyPost(for:)` holds item 13's map keyed on
  the Year 104 ids (zimograd, velmora → embassy_fraternal; karsk, meridia,
  aurenne → embassy_distant; federated_states, marzovia → embassy_nonaligned).
  Move it to `WorldCast.embassyPost` when WorldCast lands, and point
  `concordLead(in:)` at `WorldCast.superpowerId` (it prefers
  `"atlantic_union"`, else the strongest `.capitalist` state).
- The §1.4 hooks on item 13 (Orsa Santar's corruption, Aurin Kammesk's
  handler, Marreth's and Larrith's kin) need the roster; marked `// C3:` in
  `applyControlTies`.

## Later phases (marked `// P<n>:` in the service)
- P3: audience costs through `ThoughtWorkService.applyAudienceCost`, the
  hawkish odds term, the operation's rally N / "too weak" A.
- P5: the squeeze's §6 state (`controlFreezeUntil`, `rareEarthLeverage`,
  pledge/periphery gates, the Brechtland reprisal, distortion, corruption);
  expulsion reciprocity; `influence_c`/`diasporaSize` from the exchange and
  the credit package; the padded reading; the kit-market alarm. The alarm
  writes already go through `ControlHooks.addConcordAlarm` (measures on a
  Concord state, the operation at start and per turn, the squeeze).
- P5/P6: `assembly_vote_drive`, `korvath_energy_terms`, `open_valley_crossings`
  (10.6.4) are not built; 10.6.9 places them in P5 and P6.
- §2 seams already called: zone_4 workers `grievanceShock` on a successful
  squeeze; workers+rural `grievanceShock` every `dipOperationCasualtyTurns`
  while a contingent runs. Reliance +1 on `state_protection` from the embassy
  expansion and the back-channel goes through `ControlHooks.addReliance` (P2).

## Tests
- Not added (the brief says avoid new test files). 10.6.8's
  `ForeignAffairsBureauTests` cases for P0 (trade renews; one pact/package
  per partner; withdraw removes the chosen id; odds cap 95; builder
  availability; determinism) are ready to write against the APIs above.
- `RegressionTests.testAbrogateTreatyRemovesTreatyOnSuccess` passes unchanged
  (seed 10's first draw is 4; base 105 − 10 risk = 95 at a bare game).
