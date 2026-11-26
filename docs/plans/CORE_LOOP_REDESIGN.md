# Core loop redesign: people, choices, consequences

Draft for review, 2026-10-19. Decisions from the first review (2026-10-19):
- the core cast plus a guest cast;
- two moves a turn;
- 20-turn terms with a breakable term limit;
- the near-future setting as the texture of every beat.

- **What it keeps.** The setting stays: the People's Socialist Republic in Year 104 (`NEAR_FUTURE_CONTROL_STATE_DESIGN.md` §1). So do the simulation engines already built.
- **What it replaces.** It changes what the player sees and does each turn.
- **What it pauses.** The setting is not paused. The near-future dystopia is how you rule, in every beat (§1.1). What waits is the deep hidden simulation planned for P2 to P8: ten surveillance layers, a thought-work model and a credit engine. Their ideas come back as moves, fronts, cast and storylines (§8).

The touchstones are *Suzerain* and *Crusader Kings*:
- In Suzerain, choices land on named people who react and remember.
- In Crusader Kings, characters pursue their own plans, and every opinion shows its reasons.

## 0. What is wrong today

The evidence comes from playing turn 1 on an iPhone 17 Pro, two code surveys of the screens and the turn flow, and the balance harness.

### 0.1 Choices don't matter

- **Every option is pure gain.** The first decision offers four, and nobody loses and nothing costs:
  - +10 Favor, +3 Standing;
  - +5 Competent, +8 Network;
  - +5 Cunning, +3 Standing;
  - one more.
- **The currencies are abstract.** Effect chips name Favor, Standing, Network, Cunning and Competent, which connect to nothing the player can see.
- **Founders' Square was "Force or lose".** All 42 measured answers were Force, until ruling R22.
- **Thinking doesn't help.** The harness strategies that survive best pick the highest-scoring option every time.

### 0.2 You can't see what your actions cause

- **Stat changes are anonymous.** `Game.applyStat` takes no source, so no change carries its cause.
- **Delayed consequences fire silently.**
  - Document consequences are scheduled 2–5 turns out, with text naming the decision.
  - `ConsequenceEngine.processConsequences` applies their stats but logs nothing.
  - `createConsequenceEvent` has no caller.
- **The journal's "what it caused" card is always empty.** `DecisionJournalCard` lists consequences by `sourceDecisionId`, which is never set.
- **AI callbacks are dropped.**
  - The scenario's `followUpHook` is never written, so `checkConsequenceCallbacks` reads nothing.
  - `suggestedCallbackTurn` only bumps a weight.
  - Plot threads appear in no view.
- **The stat bar hides the stats you lose on.** It shows treasury, stability, popular support, military loyalty and AP. It leaves out standing, patron favor, rival threat and network, the stats behind three of the losses.
- **Only one delayed effect arrives with its cause.** An expired rival move logs "X's move cost you N". The rival-move card is also the best model in the game: it has a deadline, an "if unanswered" line, and counters with odds.

### 0.3 Too many menus, organized like an org chart

- **About 90–100 distinct surfaces.**
  - Five tabs plus a REMOVED button.
  - Congress and World buttons appear in three different headers.
  - The Military and Ministry bureaus are reachable only from the bottom of the Grid; Foreign Affairs only through World → Embassy.
  - "Dossier" names three different things.
  - Root sheets have no close button.
- **Five spendable currencies.**
  - AP: 3 a turn.
  - DP: +1 a turn, capped at 2.
  - Decree charges.
  - Grid points.
  - The treasury.
  - On top of these sit the personal stats (Standing, Network, Patron Favor, Rival Threat) and five personality chips.
- **A turn is long and fragmented.** It takes 5–10 decisions and 20–35 taps across:
  - the Desk;
  - the outcome screen;
  - the Committee meeting;
  - the directive phase;
  - personal actions.
  The six bureaus offer 61 actions between them.

### 0.4 Nothing happens

- **Events are rationed.** At most one dynamic event shows per turn, and two in a row force a quiet turn.
- **Conspiracies are invisible until late.** They form silently. A whisper comes 2 turns later, and only with Network ≥30.
- **The rest of the world is offstage.** NPC-to-NPC actions show only in the journal, behind Network. Reactions are archetype templates. The AI writes only the scenario, and only from turn 5.
- **The few real arcs mostly hit without warning.** They are document chains, the conspiracy, the plenum gambit, rival moves, the Square and show trials.
- **The story isn't followed up.** The opening briefing sets up real hooks: Valesk "expects loyalty", and Kirane "is already counting allies". Nothing on screen follows either one up.

### 0.5 Blockers seen in play

- The first decision's CONFIRM can't be reached on an iPhone 17 Pro: the sheet stops scrolling under the tab bar.
- The opening briefing contradicts the campaign:
  - it mentions Youth League harvest campaigns and drafty halls;
  - it says the predecessor's portrait was removed, though he is alive on the Advisory Council;
  - it says the Committee chose you, though the campaign card says a plenum did.

## 1. Pillars

1. **Every pressure has a face.** You never fight a number, only a person or a crowd with a name.
2. **Every choice has a named cost.** Someone gains, someone loses, and someone remembers. No option is pure upside.
3. **You see the chain.** Every change says why. Every delayed consequence comes back with the decision that caused it.
4. **Threats are telegraphed.** No loss arrives without at least two turns of visible warning naming the threat, and a way to answer it.
5. **Things happen.** Storylines have acts and climaxes. Characters act on their own, on screen.
6. **Fewer, bigger decisions.** A turn has 3–6 decisions that matter, not 10 that don't.

### 1.1 The future is the texture, not a dashboard

The Republic in Year 104 rules through the Grid, and the player should feel it everywhere, not on one data screen:

- **How you see.** The Morning is your feed. Your surveillance decides how sharp it is:
  - with the archives fused and the cameras up, the Morning names who said what;
  - with them weak, it says "unconfirmed" and misses things.
  You can see what the Grid cannot.
- **What you can do.** The moves are digital-control tools:
  - pull a Grid file;
  - put someone on camera watch;
  - freeze a family's accounts;
  - drop a Trust score;
  - scrub a feed or cut a district's connection;
  - hold a passport at the checkpoint.
  Each has a human cost, and someone remembers it.
- **What you watch.** The Street front shows the public number beside the Grid's estimate of what people really think, and how wide that gap is.
- **Who's in the cast.**
  - Edrane, the director of the Data Administration, whose archive is power;
  - a platform founder whose payment network the state wants;
  - a dissident streamer the censors can't quite catch;
  - the data bosses of the provinces.
- **The storylines.** Year 104's Grid arc: fusing the archives, rolling out the Trust System, buying or breaking a platform, a leak. Each step makes you stronger and makes someone afraid of you.

## 2. The turn: four beats

A turn is still a quarter.

1. **Morning: what happened, and why.**
   - One screen of 3–6 cards headed "Since last quarter".
   - Each card has three parts: a face (the person, group or front); what changed, in plain words with the number; and a *because* line that opens the original decision in the Record.
   - Delayed consequences arrive the same way. For example: "Two quarters ago you let Wallace's men into the archive. This morning its keeper defected."
   - The paper's headline about you closes the Morning.
2. **Agenda: decide.**
   - Two to four issues. Each is a person bringing you a problem (Suzerain), not an anonymous document.
   - Every option shows three things:
     - who is for it and who is against it, as faces with their opinion change;
     - what it costs, in plain words;
     - what is uncertain, with the odds where there are odds ("the garrison obeys: 68%").
   - The Agenda absorbs the Desk's documents and scenario, and the Standing Committee's items when it sits.
3. **Moves: act on people.**
   - Two moves a turn, called **Hours**. Decided at the first review.
   - A move is something you do to a person or about a problem. For a person: meet, reward, promote, reassign, pull their file, put them under watch, warn, leak, freeze accounts, ally.
   - You take a move from the person's file, or from a threat card ("Answer Kirane's whip count").
   - The bureaus stay in the world as institutions, and their heads are in the cast: Valesk runs Security, Edrane runs the Data Administration. Each move names the organ that carries it out, and that head's loyalty to you sets the odds. They stop being menus you browse: today, acting against Kirane means opening Security, scrolling twelve actions and picking her as the target; here, you open Kirane's file and the options are on it.
   - Moves replace the six bureau portals, AP, DP, the decree charge and Grid points.
   - Acting without the Committee is still possible, at a named cost.
4. **Night: the answer.**
   - The cast acts on screen: each principal's visible move this turn, plus rumors of hidden ones.
   - Clocks advance and storylines take a beat.
   - The next Morning reports all of it.

## 3. Fronts: what you watch

Five fronts replace the TRES / STAB / POP / MIL bar. Each front has:
- a face;
- a status in plain words;
- a clock when something is coming;
- a tap-through breakdown in the Crusader Kings style ("+10 you rewarded Valesk, Q1 · −15 Kirane's speech to the youth wing, Q3").

| Front | Shows | Built on |
|---|---|---|
| **The Committee** | Your majority ("4 of 7 with you"), and how many Central Committee votes a plenum needs against how many it has | the board, CC votes, `projectVote`, the plenum gambit |
| **The Rival** | The rival's current scheme and its stage ("building a bloc: 2 of the 4 allies she needs") | rival moves, the conspiracy lifecycle, `rivalThreat` |
| **The Street** | The mood of the people, and the Square's clock when a crowd is out | the society model, the cascade, Founders' Square |
| **The Purse** | Whether you can pay for what you've promised, and what falls due | the treasury, sectors, plan targets |
| **The Patron** | What your patron wants from you, and what he'll do if he doesn't get it | patron favor, the patron's stance and grudges |

## 4. People: the Crusader Kings layer

- **The cast.** 10–12 principals at any time: the Standing Committee, key ministers, the rival, the patron, the chief of staff, the garrison commander, and one voice from outside the Party.
- **Each principal has:**
  - a role and a faction;
  - two traits;
  - one want;
  - an opinion of you, itemized by memories;
  - a current move or scheme.
- **Memories are the spine of consequence.**
  - A decision writes memories on named characters: +12 "you promoted my protégé", −20 "you exposed my brother". Each carries its turn and source decision, and fades over time.
  - Opinion is the sum of a character's memories, shaped by traits.
  - NPCs choose what to do from their opinion and their want.
  - So "why does she hate me?" always has an answer, and a delayed consequence is just a memory acting.
- **Schemes are multi-turn plans with stages:** prepare, gather, strike.
  - You see the stages when your intelligence finds them, and rumors when it half-finds them.
  - When a scheme does land unseen, the Morning says why you missed it ("your watchers in the Discipline Commission answer to her").
  - The rival-move card (deadline, "if unanswered", counters with odds) becomes the template for every NPC move.
- **The guest cast.** Storylines and crises bring outsiders in, for example:
  - the organizer whose stream from Founders' Square went viral;
  - a whistleblower inside the Data Administration;
  - a platform founder;
  - an envoy from the Atlantic Union, or a Korvath border general;
  - a provincial first secretary who handled a crisis well.

  Guests can rise into the core when you appoint them, or when they build a following. Core members can fall (a purge, a scandal, a stroke), and someone takes their seat. The cast changes over a reign.
- **This builds on what exists.**
  - `GameCharacter` already carries disposition, `grudgeLevel`, `fearLevel`, memories and `npcGoals`; all are hidden today.
  - `stanceScore` already sums disposition, gratitude, fear, grudge, patron, faction and loyalty. It needs to show that breakdown.
  - The conspiracy lifecycle and rival moves become schemes.

## 5. Cause and effect: the "because" system

- **Every change carries a cause:** what kind, the source (a decision, move, NPC move or storyline beat), the turn, a label and the actor. In code: `Game.applyStat(_:change:cause:)`.
- **A causal ledger per turn.** The Morning and every front breakdown read from it.
- **Delayed effects are scheduled with their cause.** When one lands it becomes a Morning card. Promises, debts and deadlines also show ahead of time as "Coming due".
- **Two rules:**
  - no change larger than one point goes unexplained anywhere;
  - every loss names its chain of causes.

**Wire up what is already built first:**
- `ConsequenceEngine` logs a `GameEvent` carrying `sourceDecisionId`, which fills the journal card and the digest.
- `createConsequenceEvent` gets its callers.
- Scenarios write `followUpHook`.
- `LeverPreview` is rendered.
- The loss stats go on screen.

## 6. Storylines: things happen

- **Year 104 runs on authored storylines.** Three or four run in parallel, each with acts and branching beats driven by game state. The structure is authored and the AI writes the prose, as now.
  - **Kirane's challenge.** The rival arc, ending at a plenum.
  - **Valesk's price.** The patron arc, ending in a demand or a betrayal.
  - **The Red Pass anniversary.** The street arc, ending at the Square.
  - **The Grid.** The near-future arc, built out in later phases.
- **Each year closes with a set piece.** The annual plenum tests your standing in public, and the year's storylines can climax there.
  - The Party's calendar (`PartyCalendar`) holds these plenums. Each Central Committee meets seven times:
    - the 1st plenum on the night of the Congress that elected it;
    - the 2nd the next quarter, naming the state's officers, whom the People's Congress installs the same night;
    - the 3rd to 6th each Fourth Quarter;
    - the 7th on the night of the next Congress, which it convenes.
  - The Five-Year Plan is offset from the term: each plan begins the year before a Congress (the 21st in Year 107, the 22nd Congress in Year 108). The plenum in a plan's last year proposes the next plan (the 5th proposes the 21st in Year 106), and the next First Quarter's People's Congress approves it.
- **Terms and the term limit.** A term is 20 turns, one Five-Year Plan, and ends at a Party Congress, the term's set piece. Party convention allows two terms. It is a convention, not a law, which is the Leninist system's weak point. At the second Congress you choose:
  - **step down,** and History judges your legacy;
  - **hand over to an heir,** through the heir handover that already exists;
  - **abolish the limit,** if the Standing Committee and the Central Committee will vote it through. The consequences last:
    - every principal remembers it, some with fear and some with a grudge;
    - your heir becomes a rival;
    - standing abroad falls;
    - the existing aging and health endgame turns into a succession crisis with no agreed path, so the plotters circle as your health fails.

  A game is at most three terms, 60 turns.

  As built (2026-11-26, `Services/TermLimitService.swift`, new loop only):
  - **The question.** On the day of the ruler's second Congress as leader
    (turn 40 for the opening ruler), the Agenda asks it as "The Congress".
    The Morning before warns that the Congress ends the second term.
  - **Third term.** The Central Committee votes on the Congress night
    (`PlenumMotionKind.thirdTerm`). Every delegation is uneasy (−10). The
    term limit's beneficiaries are more so (−12), and the heir most of all
    (−60).
    - If it carries, the `term_limits` law is abolished, which opens the
      Supreme tier, and the costs last:
      - standing abroad −10, and elite resentment +20;
      - ambitious principals take a grudge, the rest take fear;
      - the heir turns rival, and no successor is agreed;
      - conspiracies form more readily, more so while your illness is public;
      - History's Judgment records it.
    - If it fails, the Congress relieves you, staged as a removal, so a named
      heir can still take the line.
  - **Hand over.** The existing confirmation vote.
  - **Step down, or no answer.** The reign closes as a Survival victory,
    with the Party's honors.
  - **Not built.** The Standing Committee's own vote on a third term (the
    Central Committee's is the one cast), and an end at turn 60 for a ruler
    who broke the limit.
- **Pacing:**
  - at least one storyline beat a turn;
  - at least one visible NPC move a turn;
  - at least one climax a year.
  The current quiet-turn rule goes.

## 7. Information architecture

Five tabs, organized by what you are doing:

1. **Today.** The Morning, the Agenda and End Turn.
2. **People.** The cast table (Committee, rivals, allies, the fallen) and each person's file: opinion breakdown, want, schemes, memories. Moves live here.
3. **Country.** The detail behind the Street and the Purse: the Grid's society view, the economy and plan, regions, laws and policies.
4. **World.** Everything abroad.
5. **Record.** What you did and what it caused, the newspaper archive, the codex.

| Today | Becomes |
|---|---|
| Desk | Today |
| Dossier, Congress → Committee, Board, REMOVED | People |
| Grid, Plan, Congress → Laws/Policies | Country |
| World, Embassy | World |
| Codex, Journal | Record |
| Six bureau portals (61 actions) | about 12 verbs, shown on their targets |
| Header CONGRESS / WORLD buttons | gone: one place each |

Rules for every screen:
- Each screen has a close button.
- Nothing sits under the tab bar.
- Every number can be tapped for its "why".
- Each thing has one name and one home.

## 8. What happens to the existing systems

- **Kept, as engines under the fronts and the cast:**
  - the society model (the Street);
  - the board and Central Committee (the Committee);
  - conspiracy and rival moves (schemes);
  - economy sectors (the Purse);
  - crisis responses;
  - Founders' Square.
- **Consolidated:**
  - AP, DP, decree charges and Grid points become **Hours**, plus the treasury.
  - Standing, Network, Patron Favor and Rival Threat become what the fronts and the people show.
- **Folded or cut:**
  - the bureau portals as navigation;
  - the separate document queue, which merges into the Agenda;
  - neglect penalties for unopened paper;
  - the five personality chips.
- **Waiting:** the deep simulations of near-future P2–P8 (ten surveillance layers, thought work, a credit engine). Their ideas arrive as moves (file pulls, watch lists, account freezes, Trust scores, feed scrubbing), as the Street's public and private numbers, as cast members, and as the Grid storyline (§1.1). A deep model is built only where a front or a storyline needs one.

## 9. Build order

0. **Quick fixes, about 1–2 days:**
   - the unreachable CONFIRM;
   - close buttons on sheets;
   - the loss stats on screen;
   - wire the consequence plumbing in §5;
   - fix the opening briefing's contradictions.
1. **A vertical slice of one turn, playable:**
   - Today, with a Morning of caused cards and an Agenda of 2–3 issues showing faces and costs;
   - People, with opinion breakdowns built on memories;
   - causes on `applyStat` for every path the slice touches;
   - one storyline, Kirane's challenge, with her scheme visible and counters available.
   You judge it by playing eight turns.
2. **Migrate the navigation:** the five tabs, the verbs, and folding in the bureaus.
3. **Write Year 104's storylines and set pieces.**
4. **Resume the near-future systems** as content for the loop.

## 10. How we'll know it works

Your playtests are the judge. The harness tracks these as signals, not gates:

- **Attribution:** at least 95% of stat change shown with a cause.
- **Telegraphing:** every loss preceded by at least two turns of visible warning that names the threat.
- **No dominant answer:** every Agenda option has a named cost, and no option is picked by both legacy strategies more than 80% of the time.
- **Tempo:** 3–6 decisions and at most about 15 taps a turn.
- **Things happen:** at least one storyline beat and one visible NPC move every turn.

**The new loop's balance windows** (step 2, `NomenklaturaTests/TodayBalanceTests.swift`, seeds 1–12) gate what holds today:
- the greedy player reaches turn 40 on at least 7 seeds (12 measured, counting wins), survives to 60 on at most 9 (5 since the second Congress asks for a third term, which the Central Committee refuses on 6 of the 9 seeds that stand; 9 before it, and 8 before the Party's calendar), and is never removed by the rival's challenge;
- ignoring the challenge gets you removed on at least 7 seeds (7, the floor; 9 before an unanswered economic paper's treasury cost came down from ×10 to ×2). On the eve of the vote the rival works every delegation still not with you (`eveCaseDisposition`), so an unanswered count climbs into a majority, while lobbying keeps the greedy player's worst count 8 short;
- doing nothing loses on every seed, never before turn 7 and never as late as turn 40, with a median of at most turn 22 (7);
- playing outlasts doing nothing on every seed, and random play clears turn 5;
- at least 95% of stat change has a cause (99–100%);
- both Mornings before every loss show a front at danger 65 or more;
- 2–4 Agenda issues every day;
- good play keeps the treasury and the network above 0 through turn 30, measured every turn (lowest treasury 3). It needs the Country screen's audits.

An Agenda card names what it costs to leave it open ("IF UNANSWERED"), and the End Day prompt sums it. In the new loop one unanswered economic paper costs 6, 10 or 16 treasury; under the classic ×10 it cost 30, 50 or 80, and the opening 55 was gone by turn 2 (`TodayDeadEndTests`).

Measured misses, not yet gated:
- Late losses come from a rival threat that only climbs.
- A loss of standing is never what a front's danger names.

## 11. Decisions and open questions

**Decided at the first review (2026-10-19):**
1. **Cast.** Ten core principals plus a guest cast:
   - Brennane, Valesk, Kirane, Ozvane, Morvesk, Kadesk, Stennar, Edrane, Bellesk;
   - Sasha, the chief of staff;
   - one outsider voice;
   - guests who enter through events and can rise into the core.
2. **Hours.** Two moves a turn.
3. **Length.** 20-turn terms, each ending at a Party Congress, with a two-term convention the player can break at a lasting cost. At most 60 turns.

4. **Look.** Communist, dystopian and futuristic-adjacent (the user's direction, 2026-10-19). This replaces the recommendation to keep the paper-and-stamp look:
   - The screens read as the state's own interface in Year 104, not as a desk of paper.
   - Party red and black, with Constructivist type and diagonals for the big moments: the plenum, a vote, an ending.
   - The Grid's terminals, feeds and camera tiles are the everyday texture: the Morning is a feed, a person's file is a dossier on a terminal, the fronts are readouts.
   - Paper stays only where the old apparatus still speaks on paper: decrees, the Party press, the archive.
   - It is a restyle of the step 1 screens, not another restructure.
   - **Chosen (2026-10-20): "Megacity broadcast."** The first round (ministry terminal, Constructivist poster, concrete and cameras) read as too close to the old look. The user asked for dystopian-futuristic, close to cyberpunk, and picked F from the second round:
     - Today is the state's own channel ("Channel 1 · The Party speaks"): near-black crimson ground, neon red signage, Party gold, heavy condensed display type (Big Shoulders Display) over a squared techno sans (Oxanium).
     - A two-line **chyron at the top** of Today: a red LIVE line with the lead story, and a gold crawl that mixes the turn's news with Party slogans.
     - The lead threat is a BREAKING banner over the city skyline; the Morning is "Tonight's bulletin"; the Agenda is "On your desk".
     - **Portraits (decided 2026-10-20).** The code-drawn sample was rejected.
       - Every main character gets a **propaganda-lithograph portrait**, generated ahead of time with one shared style description: the ten principals, Sasha, the outsider voice, and guests who rise into the core.
       - Optionally, each also gets a **surveillance-still** version shown while that person is under watch.
       - **Residents and passing citizens** share a pool of about 40–60 generated camera stills, picked by seed. The surveillance markings (brackets, match percentage, camera, time, name) are drawn in code over the still, and so are mirroring, cropping, tint and blur.
       - How sharp a citizen's still looks follows the state's surveillance coverage: from "face not on file" or blurred, up to a clear, identified frame.
       - Nothing is generated while the game runs.
       - Before release, check the image generator's terms for commercial use.
     - Mockups: the "Nomenklatura: three looks for Today" canvas, board F.
     - **The style guide is LOOK_BROADCAST.md** (tokens, type, the pieces, motion, where it applies).

**Still open:**
5. **Currency and Agenda.** Both were proposed, and neither was questioned at the review:
   - one move currency (Hours) plus the treasury;
   - the Agenda replacing the document pile.
