# Lane notes: routes, defaults, castOrder, derivedRNG (P0, §7.4.4 / §8.3)

Branch `worktree-wf_9d057714-0db-9`, cut from 23a7f15. Changes other lanes
or the merge need to know about, and the edits this lane needs in files it
does not own.

## Edits needed in files this lane does not own

### `Nomenklatura/NomenklaturaTests/SimulationHarness.swift` (harness lane)

§7.4.4: a strategy returning nil applies the event's `defaultResponseId`.
At the dynamic-event loop (around :708), replace

```swift
let response = strategy.respondToDynamicEvent(event, game: game, rng: &strategyRNG)
```

with

```swift
let response = strategy.respondToDynamicEvent(event, game: game, rng: &strategyRNG)
    ?? DynamicEventResponseService.shared.defaultResponse(for: event)
```

The existing `if let response { TurnCoordinator.shared.applyDynamicEventResponse(...) }`
then applies it through the same path a tap takes. This is what makes
DoNothing Hold, Hold, Concede at the Square (`CascadeTests`).

## What later phases register

`ControlRouteHandlers` (in `Services/DynamicEventResponseService.swift`) is
the one dispatch point for the control-state response routes. Each owner
registers once at startup (for example from its `shared` init, or wherever
`BureauActionRegistry.register` is called for the bureaus):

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
  `tw_<action>:<subjectId>[:<suffix>]`, parallel to the colon routes. A `tw_`
  id with no `:<subjectId>` part is not a route and falls to national card
  effects, like any unrouted id. P3 should author its ids with a subject
  (a topic id, `national`, or a zone).
- `EventResponseRoute.responseId(suffix:)` builds ids for every case, so
  owners never hand-format them.

## Dismissal defaults (§7.4.4)

- `DynamicEventResponseService.defaultResponse(for:)` resolves
  `event.defaultResponseId` against `event.responseOptions`; a default that
  names no option logs and returns nil.
- `applyDefaultResponse(for:game:)` applies it through
  `TurnCoordinator.applyDynamicEventResponse` (routed effects, flags, then the
  board's responses) and returns the response applied.
- Wired on the Desk in this lane: `DeskView.handleDynamicEventDismissed(nil)`
  applies the default; `SummonsOverlayView`'s single button applies the default
  when the event has one, else the first option as before. Both edits are a
  few lines in `Views/Desk/DeskView+EventHandlers.swift` and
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
