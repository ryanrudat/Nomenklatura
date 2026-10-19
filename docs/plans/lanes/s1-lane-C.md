# Step 1, lane C: Moves

Lane C owns the Chairman's moves: two Hours a turn, spent on people.

## What was built

| File | Contents |
|---|---|
| `Services/MoveService.swift` | `options(for:game:)`, `perform(_:game:context:)`, the organs and their heads, the engines' odds mirrors |
| `Views/Today/MoveListView.swift` | The compact move cards, embeddable in any ScrollView |
| `Views/Today/MoveSheet.swift` | Confirm, then the result |
| `NomenklaturaTests/MoveServiceTests.swift` | 18 tests |

### API

```swift
MoveService.shared.options(for: GameCharacter, game: Game) -> [MoveOption]   // no RNG
MoveService.shared.perform(_ option: MoveOption, game: Game, context: ModelContext?) -> MoveResult?  // nil = refused
MoveService.shared.organReading(for: MoveKind, target: GameCharacter, game: Game) -> MoveService.OrganReading
MoveService.shared.opinion(of: GameCharacter, game: Game) -> Int             // stanceScore (disposition with no board)
MoveService.organ(for: MoveKind) -> MoveService.Organ
MoveService.causeLabel(_ kind: MoveKind, name: String) -> String             // "You met Kirane"

MoveListView(game: Game, character: GameCharacter,
             kinds: Set<MoveKind>? = nil,      // a threat card's answers, or all
             showsHeader: Bool = true,         // "MOVES · 2 Hours left"
             onMove: ((MoveResult) -> Void)? = nil)
MoveSheet(game: Game, character: GameCharacter, option: MoveOption, onResult: ((MoveResult) -> Void)? = nil)
```

### Decisions made in the lane

- **Organs.**
  - Meet, Reward, Warn and Offer a deal go through your office. Its head is the Director of the General Office (`general_department`).
  - Pull their file goes through the Data Administration (`first_deputy_protection`).
  - Put under watch goes through State Security (`state_protection`).
  - When one of those two security organs has no head, the other stands in.
  - Expose goes through the Discipline Commission (`party_control`).
  - Sending watch and file pulls through different organs gives the player two heads to court. Pointing watch at the Data Administration instead is a one-line change in `MoveService.organ(for:)`.
- **The head's modifier.** With you, +10. Against you, −15.
  - When the head is the target of a hostile move (pull, watch, warn, expose), the modifier is −25.
  - When the head is the target of a friendly move (meet, deal), there is no modifier: you deal with them directly.
  - Only moves that roll show the head's sentence. Reward and Warn always land.
- **Odds the engines do not know about.** The four engines decide success with their first draw, and none of them takes a modifier. A move therefore:
  1. rolls its own odds: the engine's chance plus the organ;
  2. steps `game.rng` forward one state at a time until the engine's first draw lands on the same side (`rollAligned`);
  3. lets the engine play out that outcome, with its own narrative and effects.

  The odds shown are the odds played. `EngineOdds` mirrors each engine's chance term for term. `testEngineOddsMatchTheEngines` pins the mirrors: a roll just under the mirrored chance must land, and one just over must miss, across 192 configurations. A mutation check confirmed it catches a 0.03 error.
- **Interaction ids carry no templateId.** The engines read flavor from substrings of the id ("full", "public", "patron"…), and a templateId could contain one of those words.
- **Engine flavors used.**
  - Meet is casual contact, or Strengthen Bond for the patron, which also gives patron favor +3.
  - Pull their file is a full investigation (evidence 25–40), so a failed pull can be noticed.
  - Expose is a public accusation. Failure always makes the target a rival, which is the engine's rule.
- **Offer a deal** is listed only for `game.primaryRival`. Every other kind is always listed, and unavailable ones carry their reason. The path is the available one with the best base odds that the treasury can pay for, falling back to general leverage.
- **Unavailable reasons**, in this order:
  1. The target is not active ("Kirane is under investigation").
  2. The move's own gate:
     - Reward: "The treasury cannot spare it".
     - Watch: "Already under watch this quarter".
     - Expose: "Needs evidence — pull their file or watch them", below 40 evidence.
     - Expose: "Accused too recently", within 3 turns of the last accusation.
     - Offer a deal: "Requires Standing 60+ (you have N)".
     - Offer a deal: a refusal in the last 5 quarters.
  3. "No Hours left".
- **A watch** holds through `turn + 3`, which is four turns, and adds evidence +10. It also sets the engine's `rival_evidence_collected` flag at 40, as a file pull does.
  - Chance it is noticed: `(paranoia − 40) / 2` points, minus the head's modifier, capped at 90%.
  - When noticed: grudge +10 and disposition −10.
- **Grudge** uses the engines' convention: `grudgeLevel −= n`, clamped at −100. That deepens the grudge by n whenever `grudgeLevel ≤ 0`.

## Requests

1. **Integrator or skeleton: `GameBootstrapService.applyFactionModifiers`** applies `faction.statBonuses` and `statPenalties` in dictionary order.
   - In the new loop, the ledger records those bootstrap changes, unattributed, in that order.
   - Swift dictionaries can iterate differently between instances, so two same-seed games can hold the same ledger entries in a different order. `CausalLedger ==` then fails at random.
   - Fix: `game.applyStatEffects(faction.statBonuses)` and the same for the penalties. This keeps the classic stats, since each key is applied once.
   - Until then, any "same seed, same ledger" test (lane E's determinism check) will flake. MoveServiceTests compares only the `.move` entries, sorted.
2. **Owner of CharacterInteractionSystem: `cooptRival`** pays `path.cost` with `for (key, value) in costs`, in dictionary order. Use `game.applyStatEffects(costs)`. The values are the same either way; only the ledger order changes.
3. **Owner of CharacterInteractionSystem: optional.**
   - Expose each engine's success chance as a function, or accept an `oddsShift` parameter.
   - MoveService could then drop the `EngineOdds` mirrors and the stream alignment.
   - Until then, the mirrors are pinned by `testEngineOddsMatchTheEngines`, which fails if an engine's chance changes.
4. **Lane B: the memory id format.**
   - The id `"\(characterId)#\(turn)#\(cause.kind)#\(cause.id)"` repeats when the same move is made twice on the same person in one turn, for example two Meets. The cause id format `move:<kind>:<templateId>:<turn>` is fixed by the plan.
   - The recorder should merge the two memories or give the second one a suffix.
5. **Lanes D and E: a failed Expose on someone who is not the rival makes them a rival** (`isRival = true`, engine rule).
   - `primaryRival` is the first active `isRival` in `game.characters`, so the primary rival can switch.
   - The storyline should keep using its stored `rivalId`.
6. **Lane D (Today's threat cards):** embed `MoveListView(game:character:kinds:showsHeader:onMove:)`. A rival threat card might pass `kinds: [.pullFile, .watch, .expose, .offerDeal]` and `showsHeader: false`.
7. **Lane E (harness):**
   - `TodayStrategy.nextMove(available:)` can be fed with `MoveService.shared.options(for:game:)` for each principal, filtered to `isAvailable`, and played with `perform(_:game:context: nil)`.
   - `perform` returns nil only when the move is refused.
8. **Integrator, for later: a successful Expose** sets `underInvestigation` and `statusChangedTurn`, as the old dossier did.
   - Nothing in the new loop resolves that status afterwards. The target stays suspended: their post shows as suspended on the board, and they no longer count as the primary rival.
   - That fits the slice's "exposed" ending. Step 2 may want Expose to open a prosecution lane (`ProsecutionPipelineService`).
9. **Lane B: PersonFileView needs bottom room for the floating tab bar.**
   - In the simulator, the skeleton's PersonFileView puts its last move card (Expose) under the custom tab bar.
   - A non-rival's six cards fit the screen, so the ScrollView has nothing to scroll and the card cannot be reached.
   - A bottom `safeAreaInset`, or padding about the tab bar's height, on the host ScrollView fixes it. MoveListView is a plain stack and adds no inset of its own.

## Checked in the simulator

On iPhone 17 Pro (the `s1-C` clone), with a new game, People, and Vessa Kirane's file:
- The cards show the organ, the head, the odds and the cost.
- Expose is greyed, because the target heads the Discipline Commission: −25.
- Pull their file opens the sheet, then:
  1. Spend 1 Hour.
  2. The result reads "FAILED: Vessa Kirane noticed the request", with "Opinion of you 79 → 74".
  3. The header and the list both update to "1 Hour left".
