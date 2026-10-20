# Step 1 integration: the slice, merged and played

The five step 1 lanes (A causes, B people, C moves, E storyline and harness,
D today) were merged in that order onto `chore/health-pass-2026-05`
(through c5c51de). This pass made the merged slice deterministic, made the
rival's challenge reach its vote, and fixed what a playthrough of the
migrated save on the iPhone 17 Pro turned up. Earlier integration fixes are
f037a1c and 82ebbb4.

## Determinism

- **Stable cause ids.** No cause id contains a UUID:
  - documents use `document:<turn>:<title>` (`AgendaBuilder.stableDocumentKey`);
  - events use `event:<turn>:<title>`;
  - ignored rival moves use `rivalmove:<actor>:<turn>:ignored`.
- **Sorted writes.** The ledger is written with sorted keys.
- **Sorted effects.** These apply in sorted key order through `applyStatEffects`:
  - scenario decisions (`TurnCoordinator.applyScenarioDecision`);
  - character-interaction costs.
- **Opinion recorder.** It watches the cause's own actor as well as the principals.
- **Closed days.** A move is refused once the day is closed.

## The rival's challenge reaches its vote

- **Plenum lapse.** Every plenum the storyline called used to lapse at the eve recount: the rival counted 50–59 votes against the 76 needed.
  - Now a storyline plenum skips that recount (`PlenumGambit.storylineCalled`), so the vote is held.
- **Hall pressure.** When the plenum is called, the rival takes the case to the hall:
  - every Central Committee holder whose stance is below 55 loses 12 disposition (`StorylineService.Tuning.hallCaseDisposition`);
  - this is recorded under the cause "<rival> took the case to the hall";
  - the beat's text names how many were reached.
  - Across 8 seeds this removes a passive player on 4 and a greedy player on none.

## Agenda

- **Agenda size.** Documents are planned so the Agenda holds 2–4 issues. Turn 1 may have none; later turns have at least one. `DocumentQueueService.topUpDecisionDocuments` fills the gap.
- **Stakeholders follow the answer's effects.** Each faction now has interests: weights on stats (`StakeholderTable.interests`).
  - The faction an answer serves most approves; the one it hurts most objects, or is uneasy if the loss is small.
  - The note names the stat that decided it, for example "The Red Families approve (Military Loyalty +20)".
  - The archetype table is now only the fallback. Archetypes describe an answer's manner ("appease the general"), not whose side it takes. Before this, "Grant the full military budget increase" had the Reform Circle approving.
- **Archetype rows split.** The table gave investigate, surveil and repress the same row, so every answer to an intelligence brief moved the same two people. They now have separate rows.
- **Inaction.** An answer that puts the matter off is a delay, whatever its career archetype. This covers "Do not pursue", "File", "Ignore" and "Defer", matched on whole words, so "profile" and "stable" no longer match.
- **Scenario titles.**
  - A briefing that opens on a quote takes the quote as its title.
  - The body drops the sentence the title already shows.

## Today, People and the cards

- **Morning ledger cards.** Each part now says something different:
  - the kicker names the cause;
  - the headline lists the changes;
  - the because line says when ("Because of the economy, overnight." or "Your decision, last quarter.").
  - Before, the cause appeared three times on one card.
- **Rival counters.** An answered counter stays on Today as a card showing the counter, SUCCEEDED or FAILED, and its changes. Before, it vanished without a result.
- **Move sheet.** It is presented from `TodayView`; it did not present from inside the threat card.
- **Labels.** Counter costs and the authorization sheet say Hours, Network and Treasury instead of AP, net and treas.
- **Chip layout.** Chip rows measure and place with the same 1-point tolerance. A chip that wrapped only at placement used to overlap the next row.
- **Stat names.**
  - Stats without a description fall back to Title Case.
  - `gdpIndex` reads "Output Index".
- **People.**
  - The zero "Different faction" line is gone from opinion breakdowns.
  - A person's file no longer shows the moves header twice.

## Verification

- **Full suite, before the playthrough fixes:** 303 tests, 0 failures. The classic balance windows are unchanged.
- **24-seed probe (classic strategies):**

  | Strategy | Result |
  |---|---|
  | Greedy | 18/24 reach turn 40; 10/24 survive to 60 |
  | Patronage | 22/24 survive to 60 or win |
  | Passive | 0/10 reach turn 40; median collapse at turn 20 |
  | Random | 0/8 reach turn 40 |

- **New-loop classes, after the playthrough fixes:** 110 tests, 0 failures. The classes are TodayLoop, RivalStoryline, Opinion, CausalLedger, MoveService, Determinism and PipelineIntegration. New tests pin:
  - the interest-driven stakeholders;
  - the inaction reading.
- **App build:** the last view fixes compile.
- **Simulator, migrated save, turns 1–6.** Seen on screen:
  - every Morning shows caused cards;
  - the five fronts react to answers on the spot;
  - stakeholders differ by answer;
  - counters show their outcome;
  - a document left unanswered is reported the next Morning with its cost;
  - with the rival under watch, the courting shows ("Arvel Ozvane takes Vessa Kirane's side… The bloc has 1.");
  - meeting and rewarding the courted members moves their opinion (Ozvane 37 → 50, Corveth 42 → 52), and the Committee front turns green;
  - at bloc 2 the plenum is called.
- **Not seen on screen:**
  - the plenum on the Agenda (turn 6), the vote (turn 7) and the ending (turn 8). RivalStorylineTests cover the plenum and all four endings.
  - killing the app during End Turn.

## Found, not fixed (for step 2)

- **Standing Committee session.** It lists 13 items at about four taps each, and its faction names are the old internal ones ("Princelings", "Youth League", "Reformists"). Folding Committee items into the Agenda was already planned for step 2.
- **Event pop-ups.** From turn 4, dynamic events open as pop-ups over Today. One shows a raw stat key ("+3 Partyorthodoxy").
- **Pronouns in older text.** Some scenario, document and rival-move text uses he/his for characters:
  - "his chest heavy with medals";
  - "An efficiency, he calls it";
  - "Chairman Valesk invites you to his country house".
- **Bloc not shown in People.** People rows do not mark who has joined the rival's bloc.
- **The patron starts against you.** The patron's opinion starts at 36, mostly from "ambitious and senior" (−10). That fits Sasha's "watch both", but the patron arc (Valesk's price) should own it.
- **Treasury.** It falls fast in the new loop: 56 → 23 by turn 5, through rewards, a gift, decisions and two unanswered-document costs. Step 2's balance windows should look at it.
- **Chance cards.** Ledger cards from "Chance" say only "Because of chance, overnight."
