# Lane notes: routes, defaults, castOrder, derivedRNG (P0, §7.4.4 / §8.3)

Branch `worktree-wf_9d057714-0db-9`, cut from 23a7f15. Changes other lanes
or the merge need to know about, and the edits this lane needs in files it
does not own.

## Edits needed in files this lane does not own

### `Nomenklatura/NomenklaturaTests/SimulationHarness.swift` (harness lane)

§7.4.4: a strategy returning nil applies the event's `defaultResponseId`.
DONE by the harness lane in the merge (`SimulationHarness.swift` ~:910-917):
a nil answer is replaced by the option `event.defaultResponseId` names, then
sent through `TurnCoordinator.shared.applyDynamicEventResponse`, the same
path a tap takes. This is what makes DoNothing Hold, Hold, Concede at the
Square (`CascadeTests`). The harness resolves the id inline rather than
through `DynamicEventResponseService.defaultResponse(for:)`; see the
requests below for the one-line dedupe.

## What later phases register

`ControlRouteHandlers` (in `Services/DynamicEventResponseService.swift`) is
the one dispatch point for the control-state response routes. Each owner
registers once, from a point that runs in every process before any event can
be answered: game creation and the load/open path (`GameBootstrapService`),
or app start. Do NOT register from a lazy `shared` init: a saved queue can
hold a `society:` event that the Desk pops before anything has touched
`SocietyService` in this launch, and an unregistered route drops the answer
(card effects included). `TurnCoordinator.startTurn` is not early enough
either: a game opened mid-turn shows its queued events before the next
`startTurn`.

| Domain (`EventResponseRoute.ControlDomain`) | Id prefix | Owner | Phase |
|---|---|---|---|
| `.society` | `society:<action>:<subjectId>` (e.g. `society:square_force:zone_1`) | `SocietyService.applySquareResponse` and surveys | P1 |
| `.surveillance` | `srv:<action>:<subjectId>` | `SurveillanceService.handleEventResponse` (demands, breaches, escalation memos, stage decisions) | P2 |
| `.thoughtWork` | `tw_<action>:<subjectId>` | `ThoughtWorkService` (storms, rumors, suppressed topics) | P3 |
| `.firm` | `firm:<action>:<firmId>` (`concord` for the controls shock) | `TechFirmService.apply` | P5 |
| `.abroad` | `abroad:<action>:<exileId>` | `TechFirmService` (reach abroad) | P5 |

```swift
ControlRouteHandlers.register(.society) { action, subjectId, response, game in
    SocietyService.shared.applySquareResponse(action, zone: subjectId, cardEffects: response.effects, game: game)
}
```

- The handler owns the whole answer, the card's `effects` included (as
  `RegionSecessionService.applyCrisisResponse` takes `cardEffects`). The
  service applies the response's `setsFlag`/`removesFlag` itself, after the
  handler, as for every route.
- An unregistered route logs `[ControlRoutes] No owner registered …` and does
  nothing (the brief's "log and no-op"). If a card on a new route seems inert,
  check the registration first.
- `tw_` ids: the design names only the prefix, so this lane fixed the shape as
  `tw_<action>:<subjectId>[:<suffix>]`, parallel to the colon routes. A bare
  `tw_<action>` (no colon) is also a route: it parses as
  `.thoughtWork(action:, subjectId: EventResponseRoute.nationalSubject)`
  (`"national"`), for a storm with no natural subject such as §4.8's
  "Patriots against capitulation". `tw_` alone, or `tw_<action>:` with an
  empty subject, is not a route. P3 compares the subject against
  `EventResponseRoute.nationalSubject`, not the literal.
- `EventResponseRoute.responseId(suffix:)` builds ids for every case, so
  owners never hand-format them.

## Dismissal defaults (§7.4.4)

- `DynamicEventResponseService.defaultResponse(for:)` resolves
  `event.defaultResponseId` against `event.responseOptions`; a default that
  names no option logs and returns nil.
- `applyDefaultResponse(for:game:)` applies it through
  `TurnCoordinator.applyDynamicEventResponse` (routed effects, flags, then the
  board's responses) and returns the response applied. The Desk and the
  harness do not call it: both resolve `response ?? defaultResponse(for:)`
  and send the result down their normal answer path, so a default is
  indistinguishable from a tap (position-offer handling and the journal rule
  included). It stays for a caller with no path of its own, such as an
  expiry sweep.
- Wired on the Desk in this lane: `DeskView.handleDynamicEventDismissed`
  resolves `response ?? defaultResponse(for: event)` at its top (a dismissal
  of an event without a default still does nothing); `SummonsOverlayView`'s
  single button passes the default when the event has one, else the first
  option as before. Both edits are a few lines in
  `Views/Desk/DeskView+EventHandlers.swift` and
  `Views/Desk/DeskView+FullOverlays.swift`; nothing else in those files moved.
- Climaxes rendered through `SummonsOverlayView` (priority ≥ `.urgent`) still
  show one button; P7 owns giving the Square its three options on screen.

## castOrder (§8.2.7)

`NomenklaturaService.candidatePool` sorts by `castOrder(game)` and `rankOrder`
is now `rankOrder(in: game)`, returning a comparator whose tie-break is the
cast's order (reversed, so `max(by:)` picks the earliest). The three call
sites inside `candidates(for:)` bind `let rankOrder = self.rankOrder(in: game)`
once, so their text is unchanged. Nothing in these two functions reads
`templateId` any more. Other `templateId` sorts in the file (`:334`, `:351`,
bootstrap seating over catalog ids) were outside this lane's brief and are
untouched; they order catalog templates, not spawned characters.

## derivedRNG (§8.2.7)

`Game.derivedRNG(salt:) -> SeededRNG` seeds from
`"<rng_seed>|<turnNumber>|<salt>"` through `Game.fnv1a` (64-bit FNV-1a over
UTF-8; `Hasher` is per-process). It never reads `rng` for mutation and never
writes it. A game with no saved seed yet (nothing has drawn) falls back to
`replaySeed`, which is persisted. The saved seed advances with every pipeline
draw, so texture owners (P3 newspapers, P7 Grid texture) should derive once
at a fixed point in the turn, or cache by turn, rather than on each view
refresh. `fnv1a` is internal so other lanes can reuse it for salts.

## Notes for the merge

- `TurnCoordinator.applyDynamicEventResponse`: only the comment changed. The
  brief's "one new call" there is the existing `DynamicEventResponseService.apply`
  call, which now dispatches the control routes; a second dispatch in
  `TurnCoordinator` would fire every handler twice, and tests that call
  `apply` directly (`WorldEngineSyncTests`) would miss the routes.
- No new tunables (no `BalanceConfig+` file) and no new test file.
- `Config/Secrets.swift` is present locally and git-ignored; not committed.

## Requests after the fix pass

Findings from the checker that were real but land in files this lane does
not own. The first is a small dedupe for the integrator; the other two are
recorded here so the later owner finds them, and are NOT P0 work.

1. **Harness: one resolver for the default** (optional, no behaviour change).
   `Nomenklatura/NomenklaturaTests/SimulationHarness.swift`, the dynamic-event
   loop inside the turn loop (~:914-917). Replace

   ```swift
   if response == nil, let defaultId = event.defaultResponseId,
      let fallback = event.responseOptions?.first(where: { $0.id == defaultId }) {
       response = fallback
       viaDefault = true
   }
   ```

   with

   ```swift
   if response == nil, let fallback = DynamicEventResponseService.shared.defaultResponse(for: event) {
       response = fallback
       viaDefault = true
   }
   ```

   so the Desk and the harness share one lookup and its unmatched-id log
   (`[EventDefaults] … names default response … but carries no such option`).

2. **Expiry applies the default — deferred to P5 (firm events), not P0.**
   Design §6.7 (L4023) says "dismissal, expiry or a strategy returning nil"
   applies `defaultResponseId`, and §6's firm events set `expiresOnTurn` 2
   turns on. Nothing in the codebase reads `DynamicEvent.expiresOnTurn`
   today (constructor sites only; `Game.popNextDynamicEvent` does not prune),
   so there is no expiry path to hook. Adding one now would also change the
   legacy windows: four existing writers set `expiresOnTurn`
   (`PositionOfferService` :554, `RegionSecessionService` :747,
   `DynamicEventTriggerService` :1406, `WorldSimulationService` :894) and
   their events currently never expire. When P5 adds the sweep, the hook is
   one call per dropped event: `DynamicEventResponseService.shared
   .applyDefaultResponse(for: event, game: game)`, at the pruning point
   (`Game.popNextDynamicEvent`, or `TurnCoordinator.startTurn` before the
   Desk shows the queue), with the same cooldown/`lastDynamicEventTurn`
   bookkeeping a dismissal does, and a re-measure of the balance windows.

3. **`derivedRNG` within-turn stability — for P3/P7, not P0.** `derivedRNG`
   hashes `variables["rng_seed"]`, which moves with every pipeline draw,
   including player actions mid-turn (security rolls, directives), so a
   newspaper derived after an action differs from one derived before it.
   The P0 contract is "derive once at a fixed point in the turn, or cache by
   turn". If P3 or P7 needs re-derivation to be stable, the robust base is a
   turn-start snapshot: `game.variables["rng_seed_turn_start"] =
   game.variables["rng_seed"]` as the first line of
   `TurnCoordinator.startTurn(game:)` (`Services/TurnCoordinator.swift:42`),
   and `derivedRNG` reading `variables["rng_seed_turn_start"] ??
   variables["rng_seed"] ?? replaySeed`. `DeterminismTests` set `rng_seed`,
   not `replaySeed`, so this keeps them valid. Not done in P0: the key would
   have no writer until P3 and `startTurn` is not this lane's.

### Integrator disposition (2026-10-18)

1. Harness default lookup — already one path: the runner calls `DynamicEventResponseService.shared.applyDefaultResponse(for:game:)` on a nil answer (committee lane), which is the Desk's resolver; no change.
2. Expiry default — P5.
3. `derivedRNG` turn-start snapshot — P3/P7.
