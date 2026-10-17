# Lane notes: Committee + harness (P0)

Branch `worktree-wf_9d057714-0db-8`, cut from 23a7f15. Files touched:
`Services/StandingCommitteeMeetingService.swift`, `Views/StandingCommittee/SCMeetingView.swift`,
`Config/BalanceConfig+Committee.swift` (new), `NomenklaturaTests/SimulationHarness.swift`.
`SimulationBalanceTests.swift` is unchanged (no bound moved).

## For the plumbing lane (TurnCoordinator / BureauTask)

- `SimulationRunner.executeBureauMove` calls the EXISTING `TurnCoordinator.executeDirective`
  signature and maps only what it can carry: `.character` / `.cadre` → `targetOfficer`,
  `targetOfficial`, `targetCharacter`; `.country` → `targetCountry`. Every other
  `DirectiveTarget` case (`.faction`, `.segment`, `.region`, `.post`, `.issue`, `.treaty`,
  `.detention`) and `BureauMove.viaCommittee` are dropped on the floor with a
  `// P0-merge: new signature` comment. When the single `target: DirectiveTarget?` lands,
  replace that mapping with `target: move.target` (and route `viaCommittee` to R21's
  Put-to-the-Committee path).
- The directive loop records `pickDirectiveTargetFaction`'s answer for
  `launch_anti_corruption_campaign` but cannot pass it yet (same comment). Pass it as
  `.faction(faction.factionId)` once the signature changes.
- Two card mirrors are marked `// P0-merge: BureauTask.directiveTasks`:
  `SimulationRunner.diplomaticDirectiveTasks(game:)` (unchanged from before) and the NEW
  `SimulationRunner.bureauDirectiveTasks(for:game:)` (Security via
  `BureauOperationsService.getAvailableTasks`; Party, Military and State Ministry as
  `dir_<id>` cards the way `DirectivePhaseView.generateDirectiveTasks` builds them).
  Delete both and call `BureauTask.directiveTasks(for:game:)` in the three places they
  are used (the directive loop, `bureauMoves`, `executeBureauMove`).
- `bureauMoves(for:game:)` prefers a registered `BureauActionRegistry.owner(for:)` and
  its `availability(of:target:game:)`. Without one it falls back to the card's
  `isAvailable` (DP bureaus) or a side-effect-free mirror of `validateAction`'s cheap
  checks (Economic). Register the owners and the fallbacks become dead; the Tier D gates
  (`five_year_plan`, `command_economy_reform`, `nationalize_sector`) are left to
  execution in the fallback because `EconomicActionService.validateAction` calls
  `ReformLaws.ensureSeeded`, which would seed laws into every legacy run.

## For the Party lane (10.3)

- `BalanceConfig.partyPlenumMandateBonus` (5) is defined in
  `Config/BalanceConfig+Committee.swift` per the brief. Do not define it again in your
  `BalanceConfig+Party.swift`; `partyPlenumMandateTurns` and the other `partyPlenum*`
  names are yours.
- `StandingCommitteeMeetingService` reads `game.intVariable("plenum_mandate_until") >
  game.turnNumber` and adds the bonus to every member's score on items with
  `sponsorId == "player"`, in both `determineMemberVote` and `projectVote`. Write the
  variable as `turn + partyPlenumMandateTurns` on a carried report.
- `NomenklaturaBoardTests:481` (assert the mandate, not `plenumReportStandingGain`) is
  listed in §8.8 as your change; this lane did not touch that test.

## For every bureau lane (R21)

- `completeMeeting` now calls `BureauActionRegistry.owner(forAgendaItemId:)` for each
  result whose `relatedLeverId` (first) or `id` parses as `lever:<bureau>.…`, with
  `passed: true` or `false`. Register your service; a passed item still goes through
  `applyItemEffects` first, so leave `effects` empty on lever items and apply inside
  `resolveAgendaItem`.

## For the merge

- The harness now runs the Standing Committee as `SCMeetingView` does (pending agenda +
  state-based items, `completeMeeting`), answers crises through
  `CrisisResponseService.executeOption`, applies `DynamicEvent.defaultResponseId` on a
  nil answer, and adds the control step. Measured passive baseline on this branch:
  median 16.0 [42:13 99:25 1:19 2:16 3:12 4:16] (was 27, 21, 16, 16, 16, 32 before the
  committee resolved anything). Greedy/Patronage windows were not re-measured here
  (brief: passive only); §8's single re-baseline covers them.
- The no-confidence challenge `SCMeetingView.advanceToNextItem` can raise after the
  votes is NOT simulated by the harness (the brief scoped runner change 1 to agenda,
  votes and `completeMeeting`). Adding it needs a strategy hook for the sweep / restraint
  choice and would open a new loss route for every strategy; propose it for P8.
- Placeholder enums `SocietyMove`, `SurveillanceMove`, `FirmMove`, `OverseasMove` live in
  the test target with the design's case lists (`String` where a type does not exist yet:
  `ReportQuota`, `FlagHandling`, `CorrectionSettlement`). P1/P2/P5 delete them when the
  app types ship; the hook signatures stay.
- `nextGridLever` is called with an empty `available` list until `GridOrderService`
  exists (`// P1`). `computeProgramDecision` is recorded only (`// P6`).
- `SimulationTurnLedger.gridDPSpent` is a placeholder (always 0) until Grid points exist.
- Neglect penalties are inferred from `game.bureauNeglectTurns` before/after the pipeline
  (counter one short of `bureauNeglectThreshold` → 0, bureau not directed by the runner
  this turn). Once `BureauChiefAgencyService` reads `bureau_last_directed`, this matches
  the service exactly; today a Security task that creates no operation record could be
  missed.

## Requests after the fix pass

- `Models/ControlShared.swift`, `enum BureauActionRegistry`: add
  `static func ensureRegistered()` that touches the six owner singletons
  (`SecurityActionService.shared`, `PartyActionService.shared`,
  `EconomicActionService.shared`, `MilitaryActionService.shared`,
  `StateMinistryActionService.shared`, `DiplomaticActionService.shared`), since each
  registers in its `private init()` and a cold process has an empty registry until
  something touches them. Call it from `GameBootstrapService` on create and load, and
  at the top of the R21 loop in `StandingCommitteeMeetingService.completeMeeting`
  (`Services/StandingCommitteeMeetingService.swift`, before `for result in results`
  under the "Bureau actions put to the vote" comment). `completeMeeting` now logs a
  `meetingLogger.warning` when a `lever:` item has no owner; keep the warning, it
  should never fire once this lands. Then delete
  `SimulationRunner.ensureBureauOwnersRegistered()` in
  `NomenklaturaTests/SimulationHarness.swift` (marked `// P0-merge:
  BureauActionRegistry.ensureRegistered()`) and call the registry's function from
  `SimulationRunner.run` in its place.
- Re-baseline note: `resolveVote` now threads one RNG copy through
  `determineMemberVote` (the nested `var rng = game.rng … defer` copy is gone), so the
  vote stream advances across the items of one meeting instead of replaying the same
  variance per member. Draw count and ranges are unchanged; only the stream position
  moves, so the §8 post-merge re-baseline covers it together with the committee's
  other changes. The passive median quoted in the lane summary (16.0) predates this fix.
- `GridTests` #7 (§7.8) can now zero `BalanceConfig.scVoteVarianceEarlyHalfWidth` and
  `BalanceConfig.scVoteVarianceHalfWidth` (`Config/BalanceConfig+Committee.swift`) to
  check `projectVote` against `resolveVote`; whoever writes that suite owns the test.
- Still not simulated, for P8: the no-confidence challenge `SCMeetingView.advanceToNextItem`
  raises after the last vote (`checkNoConfidenceRisk` → `resolveNoConfidenceVote` →
  plenum). It needs a sweep/restraint strategy hook and opens a loss route for every
  strategy, so it belongs with P8's probes and re-baseline, not P0.

### Integrator disposition (2026-10-18)

- `BureauActionRegistry.ensureRegistered()` — applied as an extension in `Models/BureauTask.swift` (`ControlShared.swift` is frozen for P0), called from `GameBootstrapService.createNewGame`, `TurnCoordinator.startTurn` (covers a loaded save), the top of `completeMeeting`'s R21 loop and `BureauTask.directiveTasks`; the harness's `ensureBureauOwnersRegistered()` is replaced by it. The `meetingLogger.warning` stays.
- Re-baseline note — added to the design doc's §8.4 list.
- GridTests #7 seam — nothing to do in P0.
- No-confidence step — P8.
