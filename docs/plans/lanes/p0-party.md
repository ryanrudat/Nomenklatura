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

## Fix pass (2026-10-18), against the checker's findings

Files changed: `Services/PartyActionService.swift`, `Models/PartyAction.swift`
(comment only), `Views/Party/PartyPortalView.swift`. `Config/BalanceConfig+Party.swift`
is unchanged (no new tunable was needed).

- **Nil-target auto-pick vs the R20 lock (bug).** `resolvedFactionId` now picks the
  most hostile faction that no purge holds (`mostHostileFactionId(in:unlocked: true)`,
  ties by factionId); the lock refusal applies only to an explicit `.faction` target.
  A locked most-hostile faction no longer hides the Snap Check row or the card from
  every other faction. With every rival locked the reason reads "Every rival faction
  is already under a purge".
- **Bypass cost before a refusable plenum (bug).** `validateAction` and
  `chargeAndValidate` take `plenumMotion:` and refuse a `.noConfidence`/`.confirmHeir`
  motion before any charge (`PartyActionService.plenumCanMove`). `resolvePlenum`'s
  refund branch stays as a safety net. The vote's order relative to the bypass cost is
  unchanged.
- **RNG defer scopes (hardening).** `runSnapCheck`, `resolveAction` and
  `completeCampaign` write `game.rng` back right after their draws, before any seam
  or pipeline call. The Snap Check now draws once per holder in cast order (the
  digest's draw shape); a finding still needs corruption ≥ threshold, roll ≤
  corruption and no open case.
- **Carried item that cannot launch (bug, "consider").** `resolveAgendaItem` lifts
  the Dissolve cooldown when a carried item is refused (lock, running campaign,
  treasury, no rival); a declined or launched item has its cooldown set from the
  lever id's queue turn (R21), so the `TurnCoordinator.putToCommittee` route, which
  leaves the cooldown to the owner, is covered. `startCooldown` never shortens a
  running cooldown.
- **Vet live with only its backlash (design gap).** `validateAction` locks
  `vet_cadre_appraisals` ("The Cadre Review is not yet compiled") until P4a's
  `SocialCreditService.vetNextReview` lands; it stays in `allActions`, so the card
  count holds. `resolveVet` is kept for P4a.
- **Common Cause (P1 item, judgment call).** Locked the same way while
  `game.variables["society_state"]` is absent ("No consultative councils are
  chartered yet"): every seam it writes is a no-op in P0, so the action would only
  have cost the player 1 DP + 1 treasury and handed a rival faction +2 power. The
  gate lifts by itself when `SocietyService` writes its state. Two lines to delete
  if the integrator prefers it live now.
- **Portal executes for free (R17, merge risk).** `PartyActionRow.executeAction`
  now writes a `DirectiveDraft` (bureau, action, target, `viaCommittee`, and
  `variantId` = the picked `PlenumMotion.id`). In the directive phase it signs at
  once through `TurnCoordinator.executeDirective` on the action's `dir_` card and
  removes the draft; in any other phase the draft waits in the DRAFTS block. NEW
  `PartyActionService.pendingPlenumMotion(in:)` reads the latest plenum draft's
  motion, so `executeAction` (when the card passes no motion) and `preview` use the
  motion the player picked instead of `defaultMotion`. The "To the Committee"
  confirmation line no longer says the cooldown "starts now".
- **Preview of the plenum (minor).** Uses the draft's motion when there is one and
  adds the elite gain only for the report.
- **Legacy shim deleted.** `executeAction(_:targetCadre:targetDepartment:…)` had no
  caller after the merge. `PartyTargetType.department` stays: `DirectivePhaseView
  .targetPicker` (:1045) still names it (request 3 below).
- **Skipped.** LANE-NOTES.md at the root: already moved by the merge. The preview
  protocol has no motion parameter: resolved through the draft instead of a
  protocol change (ControlShared.swift is not editable). Lane-C text: deferred per
  the brief (list in request 6).

## Requests after the fix pass

1. **`Services/NomenklaturaService+Plenum.swift:446-447`, `Config/BalanceConfig.swift:2378-2379`,
   `NomenklaturaTests/NomenklaturaBoardTests.swift:481`** (one commit): delete the
   two `applyStat("standing"/"network", …)` lines in `convenePlenum`'s
   `(.endorseReport, true)` case and the tunables `plenumReportStandingGain` /
   `plenumReportNetworkGain`; flip the test line to
   `XCTAssertEqual(game.intVariable(PartyActionService.plenumMandateKey), game.turnNumber + BalanceConfig.partyPlenumMandateTurns)`.
   Optionally also `game.setIntVariable(PartyActionService.plenumMandateKey, game.turnNumber + BalanceConfig.partyPlenumMandateTurns)`
   there, so a report carried outside the Party action buys the mandate too. Still
   open: all three lines are present at 0eae6fa.
2. **`Services/GameEngine.swift` (`processBureauOperations`, beside the
   `PartyActionService.shared.advanceCampaigns` loop at :1636):** add
   `_ = PartyActionService.shared.advanceCommonCause(game: game)`. Without it
   councils never lapse and the lapse `coordinationSignal` never fires. Still missing.
3. **`Views/Directive/DirectivePhaseView.swift:1045` (`targetPicker`, "party" case):**
   `case .department, .none: return nil` → `case .none: return nil`; then delete
   `PartyTargetType.department` (`Models/PartyAction.swift:80-83`) in the same commit.
4. **`Services/GameBootstrapService.swift` (or `GameEngine`):** touch
   `PartyActionService.shared` (and each bureau service's `shared`) once at bootstrap
   so `BureauActionRegistry.owner(forAgendaItemId:)` is populated before the first
   Standing Committee meeting; a `lever:party.…` item voted in a fresh process before
   any Party access is otherwise dropped silently.
5. **`Services/BureauOperationsService.swift` (`executePartyTask`):** optional,
   `plenumMotion: PartyActionService.shared.pendingPlenumMotion(in: game)` makes the
   draft's motion explicit; the service already falls back to it when the card passes
   none. (The route through `queueForCommittee` and the `result.tookEffect` guard are
   already in place.)
6. **Lane C (text), for its list:** `PartyAction.swift` plenum `description`
   ("Convene provincial party committee plenum") and `detailedDescription` ("Call a
   full plenum of the provincial party committee…", it is a Central Committee count);
   `PartyOrgan.displayName` "United Front Work Dept" → "Common Cause Department",
   "Central Party School" → "Vanguard Institute", "Discipline Inspection" → "Central
   Discipline Commission"; `PartyPortalView.swift:64` "Central Committee Organization
   Department" → "Second Secretary of the Central Committee"; `:567` "Launch
   ideological campaigns from the Actions tab" → "Thought campaigns run from the
   Grid"; `Views/Directive/BureauCommandCard.swift:266` "Head, Organization
   Department" → "Second Secretary".
7. **`Views/Security/SecurityPortalView.swift:1571`** still executes for free behind
   the same `P0-merge: draft via DirectiveDraftStore` comment; the Party portal's
   pattern (write a `DirectiveDraft`; in the directive phase sign through
   `TurnCoordinator.executeDirective` on the action's card) transfers directly.
8. **P1 (society/economy):** reconcile the `party_common_cause` ledger with the
   `cofront:<segment>` timed terms (one source of truth for "the councils sit";
   `advanceCommonCause` lapses at `turnNumber + 1 >= untilTurn`); the "Common Cause
   stipends" line in `EconomyService.processEconomy` from
   `commonCauseLedger(for:).values.filter(\.active)` × `partyCommonCauseStipend`
   (× `partyCommonCauseSkimMult` when `commonCauseChannelHolder(for:game:)?.personalityCorrupt > 60`).
   The `society_state` gate in `validateAction` lifts by itself.
9. **P4a:** `BalanceConfig.disciplineInspectionCorruptThreshold/EvidenceLevel`
   (`BalanceConfig.swift:2030-2034`) are read by the interim `runSnapCheck`; retire
   them with `runDigest`. `disciplineInspectionTargetDispositionHit` has no reader.
   The Vet gate in `validateAction` deletes with `vetNextReview`.

### Integrator disposition (2026-10-18)

1. Plenum report — applied in `NomenklaturaService+Plenum.convenePlenum` (the standing/network lines are gone; a carried report sets `plenum_mandate_until`) and `NomenklaturaBoardTests:481` asserts the mandate. `plenumReportStandingGain`/`plenumReportNetworkGain` stay in `Config/BalanceConfig.swift` as unread symbols: the file is frozen for P0.
2. `advanceCommonCause` — applied in `GameEngine.processBureauOperations` beside `advanceCampaigns`.
3. `.department` — deleted from `DirectivePhaseView.targetPicker`, `BureauTask.needsTarget` and `PartyTargetType`.
4. Registry at bootstrap — applied (`BureauActionRegistry.ensureRegistered()`).
5. Explicit `plenumMotion:` in `executePartyTask` — skipped: the service already reads the draft's motion.
6. Lane C text — left for the text pass.
7. `SecurityPortalView` — applied: the row drafts (target, Committee route, intensified variant as `variantId`) and signs through `executeDirective` in the directive phase; the decree route is offered only in the directive phase.
8–9. P1 / P4a — later phases.
