# Retire and Continue as the Heir — Design (2026-10-17)

Status: BUILT (2026-10-17) on `chore/health-pass-2026-05`, after board phase 3
and the crisis-responses work were merged. Paths are relative to
`Nomenklatura/Nomenklatura/`.

As built:
- `Services/SuccessionHandoverService.swift`: the dynasty record, the
  confirmation vote (`PlenumMotionKind.confirmHeir` in
  `NomenklaturaService+Plenum.swift`) and the handover itself.
- `NomenklaturaService.installPredecessor`: seats the retiring leader and
  moves the patronage networks.
- `Views/Desk/HeirHandoverSheet.swift`: the confirmation screen, opened from
  the retirement alert in `ContentView`.
- `DynastyCard` in `Views/GameOver/GameOverView.swift`: the epilogue.
- Tests: `NomenklaturaTests/HeirHandoverTests.swift`.
- Deviation from the harness section below: every simulated strategy answers
  the offer with "rule on" (including greedy), so the balance tests still
  measure a single reign. The `retirementChoice` hook exists for a future
  multi-reign probe.

## Why

Leninist systems have no settled way to transfer power. The succession problem
is one of their defining weaknesses, so it should be playable. Today:

- Personal losses (purge, dismissal, rival takeover, plenum or coup removal,
  death in office) already continue as a designated heir
  (`ContentView.trySuccessionRecovery` → `Game.processSuccessionToHeir`).
- Retiring at turn 40 only ends the game (`ContentView.swift`, alert "Retire
  with Honor?").

This feature makes a voluntary handover a third option, and turns the game's
opening situation — inheriting a predecessor's Central Committee — into
something you play from the other side.

## Flow

1. **The offer.** The retirement alert gains a third button,
   "Hand power to [heir] and continue". It appears only when the Deputy
   General Secretary chair (`NomenklaturaService.heirPostId`) holds an active
   heir with a live designated `SuccessionRelationship`. The other two buttons
   stay: "Retire — Survival Victory" and "Rule On".
2. **Plenum confirmation.** Choosing it convenes a Central Committee plenum on
   one motion: confirm the heir. Use the phase 3 plenum machinery
   (`NomenklaturaService+Plenum.swift`, whatever `castVotes`/motion API it ends
   up with).
   - Each holder's support for the heir:
     - 60% of their stance toward you (your endorsement carries your network);
     - +20 if they are the heir's client, +10 if they share the heir's faction;
     - −20 if they are the rival's client;
     - minus their grudge toward the heir (`NPCRelationship` grudge, scaled);
     - the same noise as other plenums.
   - Delegations split by alignment and mood exactly as `voteShare` does. The
     heir needs 76 of 150.
   - The plenum screen shows the projected count before you commit, as the
     board does.
3. **If the plenum rejects the heir.** Your Survival victory stands. The game
   ends with the epilogue noting that the Central Committee would not accept
   your choice. (A later option: the rival takes the chair. Out of scope.)
4. **If the plenum confirms.** The handover below runs, and you play the heir
   from the next turn.

## The Handover

**Dynasty record.** Append a chapter for the outgoing ruler:
- name (see below), first and last turn, ending ("Retired — handed power to
  X"), final national stats, and the final CC projection.

Store it as JSON in `game.variables["dynasty_chapters"]`, the schema-free
pattern the board and conspiracy use. *Every* succession appends a chapter,
including the loss-driven ones that already exist, so the record is complete.

**The outgoing leader becomes the Predecessor.**
- The player is not a `GameCharacter`, so create one for the retired leader.
  The name comes from the cadre name pools (`Models/ReserveCadreNames.swift`):
  the official history names you. The same name goes into the dynasty
  chapter.
- Seat them in the Central Advisory Council (`advisory_council`), with the
  ceremonial flag, rank 3, and role `.leader` so they are excluded from cadre
  pools.
- If Mitchell (or an earlier Predecessor) still holds that seat, they retire
  (status `.retired`). Reconcile then orphans their remaining clients.
- **Transfer the tail.** Every `board.patronOf` entry equal to `"player"`
  becomes the new Predecessor's id. Your appointees owe the old leader, not
  the heir.
  - Their stance toward the new player then includes the patron term
    (predecessor.disposition − 50)/3.
  - The Predecessor starts warm toward the heir (disposition 70), so the
    inherited network leans your way at first — and drifts if the Predecessor
    sours.
  - Appointment debt (`gratitudeLevel`) stays as it is: it was owed to the old
    leader.

**The heir becomes the player.**
- Call `NomenklaturaService.heirAssumedLeadership` (already built: vacates the
  heir's post, removes them from the committee and candidate pools, and ends
  their relationships).
- **Re-home the heir's own tail:** every `patronOf` entry equal to the heir's
  id becomes `"player"`. They were the heir's clients; now they are yours.

**Resets** — a new reign starts weak:
- Standing and network are scaled by the relationship's inheritance
  multiplier, as `processSuccessionToHeir` does. Patron favor resets to 40,
  and rival threat drops by 30 (floor 20).
- Turn counters: `turnsInCurrentPosition = 0`, `turns_as_leader = 0` (the next
  retirement offer is 40 turns away), and `retirement_declined_turn` cleared.
- Power and tier: `elite_resentment = 0`. Remove
  `variables["official_chairmanship_tier"]` so the tier re-seeds silently from
  the recomputed consolidation, under the CC-band ceiling. Decree charges reset
  to the new tier's cap.
- Rival: re-designate (`designatePrimaryRival`). A new leader draws a new
  challenger.
- Alignment: unchanged. Delegations follow their bosses, not the General
  Secretary.

**Narrative.**
- A succession notification (`SuccessionNotificationData`, already used).
- A journal entry: "The Central Committee confirms X as General Secretary.
  Y retires to the Advisory Council."
- A `GameEvent` with kind `succession_handover`.

## Dynasty Epilogue

Whenever the game ends — won or lost — `GameOverView` shows a **Dynasty**
section when there are two or more chapters:
- each ruler in order, with turns ruled, how they left, and their final CC
  count;
- then a **History's Judgment** paragraph.

Per the design rule that narrative text should be AI-generated:
- Generate the judgment through the existing proxy client when AI is enabled
  (one call at game end, with a short prompt built from the chapters).
- Fall back to template text built from the endings, the total turns, and the
  best and worst national stats.
- Never block the game-over screen on the call.

## Constraints

- All randomness on `game.rng`. Board logic stays deterministic; plenum noise
  uses `game.rng`.
- No-op on a bare `Game` (no board, no characters).
- New tunables in `BalanceConfig`: endorsement weight 0.6, client and faction
  bonuses, Predecessor starting disposition 70.
- Saves without a dynasty record start one lazily, with the current ruler as
  chapter 1.
- New test files must be registered in `project.pbxproj` explicitly.

## Tests

- **The offer:** shown only with an active, seated, designated heir.
- **Plenum confirms:**
  - the heir becomes the player;
  - the old leader is seated in `advisory_council` with the ceremonial flag;
  - `"player"` clients now name the Predecessor;
  - the heir's clients now name `"player"`;
  - `turns_as_leader` is 0 and the official tier re-seeds;
  - a new rival is designated;
  - a dynasty chapter is appended.
- **Plenum rejects:** the game ends as a Survival win and the epilogue records
  the rejection.
- **No double inheritance:** the former heir cannot be named heir again
  (already covered by `heirAssumedLeadership`).
- **Loss-driven succession** also appends a dynasty chapter.
- **Epilogue:** the template judgment renders with 2+ chapters and no AI.
- **Determinism:** the same seed and the same handover give the same plenum
  count.

## Harness

- Add an optional `PlayerStrategy.onRetirementOffer` hook. The default is
  "rule on", which keeps current balance behaviour.
- Greedy hands over only when the projected confirmation count is 76 or more.
- Add a probe metric: turns survived across successive reigns.

## The Party's honors (2026-11-26)

History's Judgment is what the historians write. The honors are what the
Party grants a reign when its chapter closes (`Services/LegacyService.swift`,
tunables in `Config/BalanceConfig+Legacy.swift`). The two need not agree:
the Party honors order, a long reign, its own loyalty and an orderly exit,
whatever the street remembers.

- **The score:**
  - how the reign ended: handed over 35, died in office 30, won 30,
    retired 25, removed or the regime fell −40;
  - up to 25 for a reign as long as the survival horizon (40 turns);
  - final Elite Loyalty and stability against 50;
  - 8 for a Central Committee majority still with you.
- **The tiers it sets:**
  - **Struck from the record:** the portraits come down. This is always the
    tier when you were removed or the regime fell.
  - **Remembered** (15+): an official portrait in the Great Hall.
  - **Honored** (40+): the portrait, and a monument that bears the name
    ("the Ozvane Steelworks").
  - **Revered** (65+): both, and "<Surname> Thought" written into the Party
    Constitution, with three teachings drawn from the record: one for how
    the reign ended, one for each of its two strongest pillars.
- **The heir's start** (the user's decision, 2026-11-26):
  - a revered line gives the heir Elite Loyalty +8 and Network −5: the
    Party closes ranks behind them, but the old network still answers to
    the Predecessor;
  - honored gives +4 and −2;
  - struck gives −5 and +5: the name is a liability, and the old network
    has no one to answer to but the heir.

  It applies on both ways the line continues: a confirmed handover, and a
  fall or death that passes to the heir.
- **Where it shows:**
  - the handover screen previews the honors for both outcomes;
  - the heir's first Morning carries the Central Committee's resolution
    and its effect;
  - the last screen lists each ruler's honors and the Thought's teachings;
  - the Record opens the **Hall of Leaders**, a wall of portraits with an
    empty frame for each reign that was struck.
- **Not yet:**
  - **A later ruler revising a predecessor's honors** (rehabilitating, or
    taking the portraits down, at a cost). The user's call is to build it
    as a later step.
  - **Continuing with no heir.** You need a named heir in the Deputy
    General Secretary's chair, or one the Party can find on a fall.
