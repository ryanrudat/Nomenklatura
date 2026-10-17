# LANE-NOTES — Party Apparatus (§10.3), P0

Branch `worktree-wf_9d057714-0db-3`, cut from 23a7f15. Files owned and touched:
`Models/PartyAction.swift`, `Services/PartyActionService.swift`,
`Views/Party/PartyPortalView.swift`, `Config/BalanceConfig+Party.swift` (new),
the Party cases of `NomenklaturaTests/TierDHookTests.swift` and
`NomenklaturaTests/NomenklaturaBoardTests.swift`.

Everything below is a change this lane needs in a file it does not own, or a
fact another lane should know. Line numbers are at 23a7f15.

## Changes needed in files this lane does not own

1. **`Services/NomenklaturaService+Plenum.swift:445-447`** (the report's flat
   gains; plenum hook 3). Delete the two lines
   `game.applyStat("standing", change: BalanceConfig.plenumReportStandingGain)` and
   `game.applyStat("network", change: BalanceConfig.plenumReportNetworkGain)`; keep
   `plenumReportEliteGain`. Optionally add there
   `game.setIntVariable(PartyActionService.plenumMandateKey, game.turnNumber + BalanceConfig.partyPlenumMandateTurns)`
   so a report convened outside the Party action also buys the mandate. Until
   that lands, `PartyActionService.resolvePlenum` sets the mandate on every
   carried report that goes through the Party action (the only player path
   today), and `BalanceConfig.plenumReportStandingGain/NetworkGain` still
   apply from `+Plenum`. Then `NomenklaturaBoardTests.swift:481` should assert
   the mandate (`game.intVariable("plenum_mandate_until") == game.turnNumber + 4`)
   instead of the standing gain; this lane left that line alone because it
   calls `convenePlenum` directly. The Party plenum test
   (`testConvenePartyPlenumActionPutsTheMotionToTheVote`) already asserts the mandate.
2. **`Config/BalanceConfig.swift:2378-2379`**: `plenumReportStandingGain` and
   `plenumReportNetworkGain` are deleted with the lines above.
3. **`Services/StandingCommitteeMeetingService.swift:452` (`determineMemberVote`)
   and `projectVote`** (committee lane): while
   `PartyActionService.shared.isPlenumMandateLive(in: game)` (i.e.
   `game.intVariable("plenum_mandate_until") > game.turnNumber`), add
   `BalanceConfig.partyPlenumMandateBonus` (5, defined in
   `Config/BalanceConfig+Party.swift`; do not redefine it) to every member's
   vote on items the player sponsors.
4. **`Services/StandingCommitteeMeetingService.swift:399` (`completeMeeting`)**
   (committee lane, R21): for each voted item with a `relatedLeverId` starting
   `lever:`, call `BureauActionRegistry.owner(forAgendaItemId: id)?.resolveAgendaItem(item, passed:, game:)`.
   The Party's items are `lever:party.purge_faction:<factionId>:<turn>`,
   queued by `PartyActionService.queueForCommittee`, sponsor id
   `NomenklaturaService.playerPatron`; a passed item launches the dissolution
   with no bypass cost and charges its treasury then.
5. **`Services/GameEngine.swift:1609` (`processBureauOperations`)**: add
   `_ = PartyActionService.shared.advanceCommonCause(game: game)` beside
   `advanceCampaigns`. It fires the lapse `coordinationSignal` for councils that
   end this turn (through `ControlHooks`). Record both results as GameEvents
   per §8.3 when that row lands (advanceCampaigns already writes its own
   GameEvent + Journal entry via `recordCampaignOutcome`).
6. **`Services/BureauOperationsService.swift:714-750` (`executePartyTask`)**
   (plumbing lane): call
   `PartyActionService.shared.executeAction(action, target: <DirectiveTarget?>, for:, modelContext:)`
   and spend the DP on `result.tookEffect` (NEW on `ExecutionResult`: validated
   and executed, failed roll and no-roll included; false on refusal). Delete
   the `.department` branch (:724-729); then delete `PartyTargetType.department`
   (left in `Models/PartyAction.swift` only so that branch compiles) and the
   legacy `executeAction(_:targetCadre:targetDepartment:targetFactionId:plenumMotion:for:modelContext:)`
   shim in `PartyActionService` (marked `P0-merge`). A nil `.faction` target
   auto-picks `mostHostileFactionId`; a nil `.segment` target auto-picks the
   first unseated Common Cause channel in `SegmentId` order (P1: the highest
   organization estimate). `executePartyTask` should pass a portal draft's
   `plenumMotion` when the draft store carries one.
7. **`Models/BureauTask.swift:183-187` (`partyTasks()`)** (plumbing lane):
   generate `dir_<id>` cards from `PartyAction.allActions` (7 rows in P0: the
   five Year 104 actions plus the two propaganda actions that go in P3). Use
   `PartyActionService.shared.validateAction(action, target:, for:)` for
   `isAvailable`/`unavailableReason`, `getPartyCooldowns` for the cooldown,
   `action.treasuryCost` for the price label, `action.rollsDice == false` to
   show "No roll", and `action.fourCosts` for the FourCostStrip.
8. **`Services/EconomyService.swift` (`processEconomy`, R5)** (P1 / economy
   lane): a "Common Cause stipends" line of
   `BalanceConfig.partyCommonCauseStipend` (0.3) a turn per active council in
   `PartyActionService.shared.commonCauseLedger(for: game).values.filter(\.active)`,
   ×`partyCommonCauseSkimMult` when the channel holder's corruption > 60
   (`commonCauseChannelHolder(for:game:)`).
9. **`Services/NomenklaturaService+Plenum.swift` (`carryChance` / `castVotes`)**:
   §10.3.2's "Brittle" line for the plenum (each item carried over the
   Committee within 12 turns raises `plenumOverrulePenalty` by 5:
   `partyPlenumOverruleEscalation` 5, `partyPlenumOverruleWindow` 12) is not
   built; it lives in the board's vote code. Add the two tunables to
   `BalanceConfig+Party.swift` when it is.
10. **`Views/Directive/DirectivePhaseView.swift:896` (`directiveNeedsTarget`)**:
    a "party" case — `PartyFactionSelectionSheet` (in `PartyPortalView.swift`)
    for `.faction` actions and `PartySegmentSelectionSheet` (new, same file)
    for `common_cause_work`.
11. **Registry population.** `PartyActionService` registers itself with
    `BureauActionRegistry` in its `init`, which runs on first access of
    `PartyActionService.shared`. Bootstrap (or `GameEngine`) should touch each
    bureau service's `shared` once so `owner(forAgendaItemId:)` is populated
    before the first Standing Committee meeting.

## Facts for other lanes

- Ids renamed (no test, prompt or JSON referenced them):
  `coordinate_united_front` → `common_cause_work`,
  `discipline_inspection` → `discipline_snap_check`,
  `control_central_nomenklatura` → `vet_cadre_appraisals`.
  Removed: `organize_party_meeting`, `approve_senior_appointments`.
  Kept: `convene_party_plenum`, `purge_faction`, `direct_national_propaganda`,
  `launch_nationwide_campaign` (the last two go in P3).
- `PartyAction.canBeDecree` is deleted (R21). `PartyTargetType` is `.faction`,
  `.segment`, `.none` (+ the `.department` stub above). `PartyEffects` keeps
  elite, stability, popularSupport, standing, network, patronFavor and
  `initiatesCampaign`. `PartyActionCategory.ccpEquivalent` → `rankTitle`.
- New on `PartyAction`: `treasuryCost`, `rollsDice`, `fourCosts`.
- New `game.variables` keys: `plenum_mandate_until` (Int, the turn the mandate
  runs to; live while `> turnNumber`) and `party_common_cause` (JSON
  `[segmentRaw: {startedTurn, untilTurn, lapseSignal, active}]`, sorted keys;
  P1 may replace it with `SocietyService`'s `cofront:<segment>` timed terms, which
  is what the design intended — the ledger exists only because the society
  state does not yet).
- `ControlHooks` seams called: `setSocietyTimedTerm` (`cofront:<segment>`),
  `enqueueSocietyImpulse` (`consultation` from Common Cause, `coordinationSignal`
  on lapse, `visibleRepression` I 2 on urbanMiddle once per dissolution),
  `shockCredibility` ("bought voices" −0.5, "political case" −3), `addReliance`
  (`party_control`: +3 per Snap Check, +4 per dissolution).
- P4a owners (`SocialCreditService.runDigest`, `factionCampaignLock`, `warn`,
  `vetNextReview`; `SecurityActionService.openCommissionInvestigation`,
  `addEvidence`) are marked with `// P4a:` comments at their call sites in
  `PartyActionService`. Interim behaviour until then: the Snap Check scans the
  faction's working-post holders in `castOrder` with one `game.rng` draw each
  and opens one case at `disciplineInspectionEvidenceLevel`; the Vet applies
  only its backlash on the Organization Department's head; the dissolution's
  scapegoat is the worst disposition with ties by `castOrder`, through a bare
  `pipeline.initiate` at `purgeFactionEvidenceLevel`;
  `PartyActionService.factionCampaignLock` reads only the running dissolution.
- `BalanceConfig.disciplineInspection*` (`:2030-2038`) are still read by the
  interim Snap Check; retire them in P4a with `runDigest`.
- `organSpecificModifier` is deleted whole (§10.3.4). The two propaganda
  actions therefore lose its `+5 when popularSupport > 50`; their bases absorb
  the Position-8 bonus (85 → 90, 70 → 75), Dissolve's 60 → 65.
