# Lane notes: the Grid shell and the Society section (P1, §7.1.1–7.1.3, 7.1.6, 7.1.7)

Requests to other lanes and things the merge must know. Nothing here was
edited outside this lane's files.

## GridOrderService (Services/GridOrderService.swift): the API the harness switches to

- `GridOrder` (Codable, Equatable, Identifiable): `id`, `owner` ("society"),
  `leverId` ("welfare", "benefit", "survey", "assessment", "portal",
  "equalHearing"), `payload` (sorted-key JSON of a `SocietyMove`), `dp`,
  `treasury` (displayed; the owner charges it), `turn`. `order.societyMove`
  decodes the payload. Id = `society.<slot>@<turn>`; slot = the lever id, or
  `benefit.<segment>` for a benefit, so a second welfare or Portal level
  drafted in a turn replaces the first.
- `GridOrderService.shared`:
  - `gridPoints(in:) -> Int` reads `game.intVariable("grid_directive_points")`.
  - `regenerateGridPoints(game:)`: +`gridDirectivePointRegen` (1) to
    `gridDirectivePointCap` (2); `TurnCoordinator.beginDirectivePhase` calls it.
  - `availablePoints(in:)`, `canAfford(_:game:)`.
  - `makeOrder(_ move: SocietyMove, game:) -> GridOrder?` (not drafted).
  - `draft(_ order: GridOrder, game:) -> GridOrder`, `draft(_ move: SocietyMove, game:) -> GridOrder?`
    write `game.variables["grid_orders"]`.
  - `drafts(in:) -> [GridOrder]`, `discard(_:game:)`, `clear(game:)` (turn end;
    `TurnCoordinator.advanceToNextTurn` calls it next to `DirectiveDraftStore.clear`).
  - `sign(_ order: GridOrder, game:) -> Bool`: spends `order.dp` from Grid
    points first, then `game.directivePoints`; refuses (spending nothing) when
    both together are short; calls `SocietyService.shared.apply(move, game:)`;
    on false refunds both pools exactly and leaves the draft; on true removes
    the draft. No phase check: the UI signs only in the directive phase.
  - `sign(_ move: SocietyMove, game:) -> Bool`: the harness path
    (`nextSocietyMove` → sign → apply) without drafting, same price.
  - Region interventions (Attention class, §7.1.6):
    `interventionLockReason(regionId:game:) -> String?`,
    `interventionCooldownRemaining(regionId:game:)`,
    `deployTroops(regionId:level:game:) -> Bool`,
    `imposeMartialLaw(regionId:game:) -> Bool` (1 AP, `gridRegionInterventionAP`,
    plus the service's own costs; cooldown `gridRegionInterventionCooldownTurns`
    4, stored as `grid_intervention_<regionId>` = turn). `nextGridLever` should call these.
- `GridSocietyLevers.price(for:)`: survey 1 DP + 8 treasury, every other society
  lever 1 DP. `fourCosts(for:)`, `costLevels(for:)`, `title`, `summary`.

## Requests

- **Levers lane (`SocietyService.apply`)**: `sign` has already taken the
  directive point; `apply` must not take another. It charges the survey's 8
  treasury itself, enforces the survey cooldown (`societySurveyCooldown`), the
  two-benefit cap and no-op moves (welfare or Portal at the current level,
  equal hearing already in that state) by returning false, which refunds.
  Welfare 0 and 4 queue the `.socialBudget` agenda item inside `apply`.
  The Grid's displayed price (`GridSocietyLevers.price`) and survey cooldown
  (`BalanceConfig.gridSurveyCooldownTurns`) copy §2.8's values; switch them to
  the `society*` statics after the merge if the names land as §2.10 lists them.
- **Instruments lane (`estimate`)**: the Grid calls
  `estimate(.cascadeRisk, segment: nil, regionId: nil, game:)` for the
  TIPPING POINT chip (word from the midpoint, LOW < 40 ≤ ELEVATED < 60 ≤ HIGH
  < 80 ≤ SEVERE; HIGH and SEVERE count as a critical stat on the status
  banner), `estimate(.tippingPoint, …)` for the percentage (else it derives
  X* = 20·(1 − risk/100)), and `estimate(field, segment:, regionId: nil)` for
  the best per-segment and national values. Until `estimate` answers, the
  Grid falls back to `state.readings` (latest reading; a survey valid this
  turn wins) and to `cascadeRiskEstimate`/`cascadeRiskBand` (a dash while both
  are 0). Regional reports are read as readings with `instrument ==
  .regionalReport`, `segment == nil`, `regionId` set, field `.regionalMood`
  (or `.expressedSupport`). `cascadeOutlookEstimate` > 0 shows the S5 line
  "If fear is not renewed: N".
- **Bootstrap lane**: the Grid never seeds `society_state` from a view body;
  a game without one shows an empty Society section until it is seeded.
- **Owner of `RegionSecessionService.deployTroops`/`imposeMartialLaw`**: §7.1.6
  wants their §2.4 `visibleRepression` impulses (I_loc 6/8/12 by level; 12 a
  turn under martial law, `societyExistingActionImpulses`). The Grid does not
  send them, so they are not double counted when the owner adds them.
- **Bureau neglect (§10.1)**: `GridOrderService.sign` does not call
  `game.recordBureauUse`; a lane that assigns operator posts to society levers
  can add it after `execute` returns true.
- **Laws (§7.1.7)**: the Grid opens `LawProposalSheet` for `assembly_rights` and
  `religious_tolerance` and only displays the 1 AP sponsor cost
  (`gridLawSponsorAP`); charging it is the law path's owner's. The Year 99
  reassessment shows as deferred until the `.historicalVerdict` agenda
  category lands.
- **Endings (§7.6.3)**: the S1 Reformer line uses Grid-local copies
  (`gridReformer*`); the endings owner's `reformer*` tunables should replace
  them after the merge. The inherited Year 103 survey (turn 0) is not counted.
- **Content pass**: S4 and the sheets show `Region.name`; when the content pass
  adds a display name for the zones, swap it in `GridRegions` and the sheets.
