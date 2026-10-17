# LANE-NOTES — Security Services (§10.2), P0

Branch `worktree-wf_9d057714-0db-2`, cut from 23a7f15. Files touched are only the
lane's own: `Models/SecurityAction.swift`, `Services/SecurityActionService.swift`,
`Views/Security/SecurityPortalView.swift`, `Config/BalanceConfig+Security.swift` (new).
Everything below is a change this lane needs in a file it does not own, or a
note for the merge. Nothing here is urgent for the build: the branch builds and
its tests pass without any of it.

## Changes needed in files other lanes own

1. **`Services/StandingCommitteeMeetingService.swift` `completeMeeting` (:399)** — R21
   dispatch. For every result whose `item.relatedLeverId` parses with
   `LeverAgendaId.parse`, call
   `BureauActionRegistry.owner(forAgendaItemId: id)?.resolveAgendaItem(result.item, passed: result.passed, game: game)`
   (for rejected items too: the owner logs the lapse). `SecurityActionService`
   registers itself in its `init`, so the registry sees it as soon as the
   singleton is touched; the bootstrap should touch `_ = SecurityActionService.shared`
   (GameBootstrapService) so a Committee meeting that runs before any Security
   surface still finds the owner.

2. **`Services/BureauOperationsService.swift`**
   - `executeSecurityTask` (:621): the harness's faction auto-pick stays, but it
     now has a fallback inside the service too (`executeAction` resolves a nil
     faction to the lowest-standing non-player faction, ties by `factionId`),
     so a faction is on every path. A `.detention(UUID)` target for Press the
     Case should call `SecurityActionService.shared.pressCase(detentionId:fullPressure:game:)`,
     which spends 1 AP at once (not a DP).
   - `pickSecurityTarget` (:750): exclude contacts, informants and founders
     (`NomenklaturaService.shared.isPoliticalActor`), and for
     `recommend_prosecution` pick only a character with a live hold
     (`SecurityActionService.shared.liveDetention(of:game:) != nil`) or a
     prosecution at `.arrest` with evidence ≥ `secTrialReferralEvidenceMin`;
     the service refuses anything else now, so the old pick would be refused.
   - `TaskExecutionResult.tookEffect` (R17): map it from
     `SecurityActionService.ExecutionResult.tookEffect`, which is true for a
     validated execution (a failed roll or the no-roll Hold the Passport
     included) and false on a refusal.
   - `getAvailableTasks` (:436): the Self-Account gate reason is
     "The organs police themselves"; `validateAction` returns it, so building
     cards from `validateAction` needs no separate check.

3. **`Models/BureauTask.swift`** — add the three static tasks the design names:
   `sec_vertical_inspection` → `order_vertical_inspection` (Position 6, treasury
   6 shares the action's cooldown 6), `sec_rectify_organs` → `rectify_the_organs`
   (network 20, Position 6, critical risk), `sec_hold_passport` → `hold_passport`
   (Position 4, cooldown 4). The five generated `dir_<id>` cards come from
   `BureauTask.directiveTasks(for:game:)`: `dir_recruit_informant`,
   `dir_recommend_prosecution`, `dir_plant_evidence`, `dir_execute_without_trial`,
   `dir_fabricate_conspiracy`. Read cooldown, duration and effects from
   `SecurityAction.action(withId:)`; `conduct_interrogation` and
   `dismiss_subordinate` no longer exist. The legacy id filter keeps
   `sec_open_investigation`, `sec_request_surveillance`, `sec_issue_detention`,
   `sec_launch_purge`.

4. **`Views/Directive/DirectivePhaseView.swift`** — `directiveNeedsTarget` (:896)
   and the decree path (:425-441) need a `faction` case for
   `launch_anti_corruption_campaign` / `fabricate_conspiracy` (a
   `FactionSelectionSheet` now exists in `SecurityPortalView.swift` and can be
   reused). `finalizeSecurityDirective` (:1708) routes through
   `TurnCoordinator.executeDirective` per R17 (its own DP decrement goes).

5. **`Services/ShowTrialService.swift`**
   - `initiateTrial` (:50-55): keep `max(existing evidenceLevel, charges' evidence)`
     instead of overwriting, so a referred hold's evidence is not lost.
   - `calculateResistance` (:194): `+ BalanceConfig.secPressFullResistance` (20)
     when the defendant's hold had `fullPressureUsed == true` and the confession
     was `.resisted`. The hold is gone by then; read the flag from the
     `ShuangguiDetention` passed through, or store it on the trial when
     `referForTrial` runs (the service can set a `game.variables["press_full_<uuid>"]`
     marker if that is preferred — say so and this lane adds it).

6. **`Services/ConspiracyService.swift`** (:143) — while a conspiracy member is
   the `targetId` of a live `SourceRecord`
   (`SecurityActionService.shared.sourceRoster(for:)`), add
   `BalanceConfig.secSourceConspiracyLeak` (15) to the leak chance and cancel a
   guardian member's `srvGuardianBlindPenalty` for that plot (P2 wiring; the
   roster API is ready now).

7. **`Services/NPCLifeEventsService.swift`** (:355) — a held official
   (`SecurityActionService.shared.isPassportHeld(_:game:)`, or
   `game.variables["flight_held_<uuid>"] != nil`) has his
   `defectionBaseChance` term zeroed.

8. **`Config/BalanceConfig.swift`** `prosecutionStallTurns` (:1068) — its comment
   says it is matched to `maxDetentionTurns = 12`. The hold is now
   `BalanceConfig.secSpecialMeasuresMaxTurns` (4). The design says the stall
   window moves with it, but `pruneStale` would then drop a 5-turn senior
   investigation before it resolves (the record's `lastUpdatedTurn` is not
   refreshed while the pending action runs). Recommendation for the owner:
   8, or refresh the prosecution's `lastUpdatedTurn` from
   `processPendingActions`. `pruneStale` already keeps live holds, so 12 is
   safe but no longer "matched".

9. **`Services/SecurityBriefingService.swift`** (:105-109) — displays
   `turnsInDetention` as weeks and `duration_weeks: turnsInDetention * 2`; with a
   quarter a turn these are turns (lane C / content).

10. **`Services/GameEngine.swift`** `processBureauOperations` (:1605) — the two
    Security calls' results should become GameEvents (importance 6) per §8.3.

## Deviations from §10.2 in this lane (and why)

- **Faction fallback inside `executeAction`.** A `.faction` action with
  `targetFaction: nil` runs against the lowest-standing non-player faction
  (ties by `factionId`) rather than being refused, so "a faction on every path"
  holds for the harness and for `RegressionTests.testDirectorTierActionRejectsImmediateReuse`
  (which passes nil). The portal always passes the picked faction.
- **Operator-is-target "loyal enough"** is read as the fallback holder's board
  `stanceScore ≥ secOperatorMinStance` (45); before a board exists the stance is
  treated as neutral.
- **The investigations-slot operator rule** (a case or Special Measures on a
  `.coercion` holder follows `security_internal_investigations`) is in, although
  §8.6 lists it under P4a; it is a slot read with no new system.
- **Hold the Passport's mobility gate and Press the Case's platforms bonus** read
  `LayerId.mobility.openingLevel` / `LayerId.platforms.openingLevel` (2 and 2) as
  stand-ins until P2's `surveillance_state` exists (`// P2:` at both sites).
- **Special Measures phases** at a 4-turn hold: isolation (turn 1),
  interrogation (turn 2), confession sought from turn 3 or evidence 50,
  documentation, referral at the limit; evidence 10–25 a turn; death roll from
  turn 3 at evidence ≥ 80 (5%). At the limit: a confession → `.referredToTrial`,
  else `.warned`. A held official can be referred by `recommend_prosecution` in
  any phase (the design's gate is "a live Special Measures detention").
- **The accident's `cadre_elimination` judgment entry** is not written in P0: the
  design writes it when the accident surfaces (P2) or in the Archive at game end
  (P7). The accident is recorded under `security_accidents` so both can find it.
- **The campaign's `visibleRepression` impulse** fires at the action's resolution
  (turn 5) on success or failure — the work teams were visible either way.
- **`SecurityEffects` dead fields** (`suspicionIncrease`, `loyaltyRevealed`,
  `targetDemoted`, `targetDetained`, `targetDismissed`, `patronFavorChange`,
  `triggersEvent`) are deleted with their writers; `createsFlag`/`removesFlag`
  stay (read, though nothing sets them). `ShuangguiDetention.referredToTrial` is
  kept (SecurityBriefingService reads it) and is now set true on a referral.
- **`ccpEquivalent`, `ShuangguiLocation` names, the portal header and
  `SecurityPositionBanner.ccdiEquivalent`** are unchanged: lane C's strings.
- **`findCorruptTarget`** is kept as an internal, weighted by `storedEvidence`
  with cast-order ties, for §5.9's rival-investigator hand-off (P4a). It has no
  caller yet.

## What P2 / P3 / P4a / P5 fill in (every site carries a `// P<n>:` comment)

- P2: §3.5 switch on operator fallback and on moves against a guardian; −L/5
  against a guardian; the Trail's layer yield and keeper terms; the Seed's
  keeper condition and breach exposure; the Plot's Director ±, Loom blind and
  breach trigger; the Accident's surfacing (`processAccidentSurfacing` after
  `processFabricationExposure`); the source's guardian compromise terms; the
  Self-Account's `rectifyUntilTurn` / `overArrestUntilTurn`; the hold's upkeep
  (R5 line) and assessment bias; the patron mirror on the Self-Account's Chair
  disposition.
- P3: `addTrueRumor` anchors (`cadre:<uuid>`, `accident:<uuid>`,
  `fabrication:<factionId>`); the Seed's exposure credibility.
- P4a: §5.9's tracker (`Game.launchAntiCorruptionCampaign`), `advanceCampaign`,
  `openCommissionInvestigation`, `runDigest`, the R20 lock
  (`factionCampaignLock`); `isFalseFinding` at the confession and case sites;
  the Seed's `planted_<uuid>` marker; §5.10's `.region` target for the
  Inspection Team.
- P5: `CharacterRole.founder` (the refusal and the hidden Press control are
  wired to `isFounder`, which returns false); A Foreign Hand; the hold's §6.3
  flight factor and §6.6 family pressure; `varesh_abroad_hold_passport`.
- P7: `TextureKind.sourceReport` replaces the template SOURCE REPORT line.

## Keys this lane writes in `game.variables`

`security_informants` (now `[SourceRecord]`, UUID-keyed; old `InformantRecord`
rosters decode as empty), `security_passport_holds`, `security_accidents`,
`security_stat_carry` (a `StatCarry` for the bureau's fractional treasury),
`security_rectify_last_turn`, `security_rectify_repeat`,
`security_committee_intensified:<leverId>`, `flight_held_<uuid>`; plus the
existing `security_cooldowns`, `security_pending_actions`, `active_detentions`,
`fabricated_conspiracy` (gains `factionId`), `evidence_<uuid>`.
