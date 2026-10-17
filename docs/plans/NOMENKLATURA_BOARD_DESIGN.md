# The Nomenklatura Board + Circular Flow of Power — Design (2026-10-17)

Status: PHASE 1 BUILT (2026-10-17) — the board, the moves and the projected
vote count. Phases 2–3 are design only. Grounded in a read of
`chore/health-pass-2026-05`. Code paths below are relative to
`Nomenklatura/Nomenklatura/`.

Phase 1 lives in `Models/NomenklaturaPosts.swift` (catalog, opening seating,
opening patrons), `Services/NomenklaturaService.swift` (board, projection,
moves, reconcile) and `Views/Dossier/NomenklaturaBoardView.swift` (Dossier →
BOARD). Tests: `NomenklaturaTests/NomenklaturaBoardTests.swift`.

## 0. The one-paragraph pitch

Power stops being five meters and becomes **who holds which of ~40 named
posts, and whom they owe**. Every post carries votes in the Central Committee
(150 in total). The Central Committee elects the Standing Committee at each
Party Congress and can remove the General Secretary at a plenum. So every
appointment you make today is a vote you will need later, and every post you
leave to someone else's client is a vote for them. You start the game holding
the top job but **not** a majority: you inherited your predecessor's
Central Committee.

## 1. What the code does today (why this is needed)

Verified against the current tree:

- **There are no posts.** An office is three loose fields on `GameCharacter`:
  `positionIndex` (0–8), `positionTrack` (string), `title` (free text). The
  37-entry ladder (`Models/CampaignConfig.swift:520` `createExpandedLadder`)
  only matters for the player. `maxHolders` is never enforced for NPCs; Party
  and Military promotions can stack several index-6 "heads" on one track.
- **Bureau chiefs are guessed, not appointed.** `bureauChief(for:in:)`
  (`Models/GameCharacter+PersonalityModifiers.swift:37`) picks the
  highest-index active character on a track; ties resolve arbitrarily. A second
  lookup (`Views/Directive/DirectivePhaseView.swift:727` `bureauHead`) disagrees
  with it about ceremonial roles.
- **Two General Secretaries.** The player is General Secretary, but template
  `brenner` (Harold Mitchell, `CampaignConfig.swift:923`) is an NPC with index 8
  and title "General Secretary". `initializeCommittee`
  (`Models/StandingCommittee.swift:302`) makes him `chairId`, so Mitchell's
  *random* faction drives `fillVacancy` and the Party Congress "endorsement"
  bonus. He is dropped at the turn-20 Congress (loyal 20 fails eligibility).
- **Appointments barely exist.**
  - Appoint Successor finds vacancies by index only
    (`Services/PersonalActionGenerator.swift:55` `detectVacantSlots`). Since
    indices 3–6 each have 6–10 holders across tracks, in practice only 7 and 8
    ever open, and slots 2–6 get the wrong track.
  - Party `approve_senior_appointments` and Military `recommend_promotion` do
    `positionIndex += 1`. Promote Sideways is uncapped (7 can become 8).
  - No NPC system ever appoints anyone.
- **Gratitude and "who appointed me" do nothing.** `gratitudeLevel` is read only
  for AI prompt text. Votes run on `disposition`, grudge and personality. Who
  appointed whom is stored nowhere that later code reads.
  `PositionHistoryService.recordNPCPromotion` etc. have no callers.
- **Regions have no bosses.** `RegionGovernor` (`Models/Region.swift:100`) is
  read by economy and secession code, but nothing ever fills it in
  (`RegionSecessionService.replaceGovernor` has no callers). The regional ladder
  tops out at index 4, below the Standing Committee eligibility floor of 5, so
  regional figures can never rise.
- **The Central Committee is flavor text.** It appears in titles, the Codex and
  event prose ("Three more votes secured for the next plenum",
  `Services/EventGenerationService.swift`). `convene_party_plenum` is a
  stat-only action.
- **Elite loyalty is an independent accumulator.** It is never computed from
  individual characters, while the real no-confidence trigger reads individual
  Standing Committee dispositions. That gives two unconnected models of
  "losing the elite".
- **Dormant hooks this design can use:** the laws `appointment_approval` and
  `collective_leadership` (`Models/Law.swift:310-324`, never read), template
  mentor/protégé relationships (never copied to characters at bootstrap),
  `SuccessionRelationship` (never created), `GameFaction.leaderCharacterId`
  (never set).

## 2. Political science this is built on

- **Circular flow of power** (Robert Daniels). The General Secretary appoints
  regional secretaries, who form the Central Committee, which elects the
  General Secretary. That is the main loop of this design.
- **Loyalty vs. competence** (Egorov & Sonin, "Dictators and Their Viziers",
  2011). Competent appointees are better at the job and more dangerous to you.
  Every candidate choice shows this trade.
- **Coalitions of the weak** (Victor Shih, 2022). Leaders often promote people
  with no base of their own because they cannot turn on you. It is a real
  strategy with a real cost: weak people govern badly.
- **Regional networks and entrenchment** (Gorlizki & Khlevniuk, *Substate
  Dictatorship*, 2020). Regional bosses left in place build local machines
  that protect them, hide bad numbers and deliver their delegation as a bloc.
  Rotation breaks the machines but makes every boss nervous.
- **The power-sharing problem** (Svolik, 2012). Elites act when they see
  the leader moving toward one-man rule. Here the danger shows up concretely as
  a plenum counting votes against you.

None of this needs real names in the game. Post titles reuse the existing
ladder's generic terms (Second Secretary, Director of State Protection,
Central Committee).

## 3. The board: posts

A static catalog of **40 posts** (new file `Models/NomenklaturaPosts.swift`).
Each post has: id, title, group, career track, `rankIndex` (mirrors the
existing `positionIndex` scale so existing code keeps working), Central
Committee (CC) votes, optional `regionId`, `powers`, `isHonorary`.

| Group | Posts | Rank | CC votes |
|---|---|---|---|
| **Leadership** (7) | Deputy General Secretary (the heir seat) · Second Secretary of the CC · First Deputy Chairman of the Council of Ministers (the premier) · Director of State Protection · Minister of Foreign Affairs · Chairman of the State Planning Commission · Head of the Main Political Directorate | 7 for the Deputy, 6 for the rest | 2 each = 14 |
| **Secretariat** (6) | CC Secretary for Ideology · Head of the Organization Department (cadres) · Head of the General Department (paper flow) · Chairman of the Party Control Commission (discipline) · First Secretary of the Youth League · Chairman of the Trade Union Council | 5 | 4 each = 24 |
| **Government** (6) | Ministers of Heavy Industry · Agriculture · Finance · Internal Affairs (interior troops) · Energy · Defense Industry | 4 | 5 each = 30 |
| **Regions** (7) | First Secretary of the Capital (14) · Industrial (12) · Agricultural (11) · Coastal (8) · Northern (7) · Mountain (6) · Border (6) regional committees — linked to `zone_1…7` | 5 | 64 |
| **Force** (4) | First Deputy Director of State Protection · Commander, Capital Military District · Chief of the General Staff · Commander of Border Troops | 4 | 3 each = 12 |
| **Press and schools** (3) | Editor of the Party Daily · Chairman of State Broadcasting · Rector of the Higher Party School | 3 | 2 each = 6 |
| **Embassies** (4) | Ambassador to the bloc hegemon · to the non-aligned capital · to the World Assembly · a distant posting | 3 | 0 |
| **Honorary** (3) | Chairman and Vice-Chairman of the Presidium of the People's Congress (head of state, ceremonial) · Chairman of the Central Advisory Council (the Predecessor's seat) | 7, ceremonial | 0 |

**Total: 150 CC votes, so a majority is 76.**

Why these groups:
- **Regions carry 43% of the votes.** That makes regional secretaries the
  backbone of a majority, as in the real system.
- **Embassies and honorary posts carry no votes.** They are where you send
  people you want out of the way: the "kick upstairs" and "ambassadorial exile"
  moves. These replace the uncapped Promote Sideways.
- **Powers give each post a second reason to matter beyond its votes:**
  - `.cadres` (Organization Department): fills vacancies you leave empty.
  - `.paperFlow` (General Department): ties into report distortion later.
  - `.discipline` (Party Control Commission): runs purges and investigations.
  - `.coercion` (Internal Affairs, State Protection) and `.capitalGarrison`
    (Capital Military District): matter for coups and the later
    security-services split.
  - `.propaganda` (Ideology, Daily, Broadcasting): matters for the later
    "party line" system.
  - `.economy(sector)` (ministers): plugs into the existing
    `competenceSuccessModifier`.

Regional first secretaries move from index 4 to **5**, so they can finally reach
the Standing Committee. Ministers and Force commands sit at 4 and Press at 3 so
that the number of rank-5+ officials stays close to today's (17 vs 15) — the
thresholds at 4 and 5 drive committee eligibility, rival selection and
conspiracy seniority.

## 4. Who owes whom

New per-holder state (stored in the board, see §9):

- **Patron:** who this person owes. Either the player or another character's
  id. Seeded at bootstrap from the template mentor/protégé relationships
  (currently discarded), otherwise from faction leader or the Predecessor.
  Changes when someone else appoints them.
- **Appointment debt.** Reuses `GameCharacter.gratitudeLevel`, which finally
  gets a mechanical effect.
  - +30 when the player appoints someone, +10 for a rotation.
  - Decays −1 per turn, or −2 if ambitious ≥ 60. *Debt is short; ambition is
    long.*
  - "Weak loyalist" cadres with no base of their own decay at half speed,
    because they have no other patron to turn to.
- **Tail:** the posts held by a character's clients, and the CC votes those
  posts carry. Shown on every dossier. A Second Secretary with a 40-vote tail
  is a kingmaker.
- **Time in post / entrenchment.** At 15+ turns in the same post the holder
  becomes a **baron**:
  - Their delegation follows them almost completely.
  - Their corruption rises +1 per turn.
  - Regional barons add +1 to that region's report distortion (plugs into the
    existing per-region `statDistortion`).
  - Moving a baron costs elite resentment.

## 5. How the Central Committee votes

Each post's votes split into the share that follows the holder (**alignment**)
and the rest, which follows the elite's general mood.

```
alignment a_p:  0.40 on appointment, +0.05/turn, cap 0.90 (barons 0.95)
                Party Congress: a_p = max(a_p, 0.80) for every holder
                vacant post: a_p = 0 (its delegation is leaderless)

mood m:         eliteLoyalty / 100  (existing stat, reinterpreted as "elite mood")

aligned share  w_p × a_p          goes wholly to the holder's stance (with / undecided / against)
floor share    w_p × (1 − a_p)    splits by mood: with m², against (1 − m)², undecided 2m(1 − m)
```

The floor split (built in phase 1) means only a confident elite mood commits
unaligned delegates: at a neutral mood half the floor is undecided — the swing
bloc that lobbying and plenums will fight over. A linear split handed every
opening a near-majority from mood alone.

The holder's stance uses the same structure and thresholds as the existing
Standing Committee engine (`determineMemberVote`, ≥55 for / ≤45 against), with
the new inputs added:

```
P = 50 + 4 (office baseline, ccOfficeBaseline)
       + (disposition − 50)/2
       + debt/2                         // appointment gratitude
       + fear/4                         // fear compels, it doesn't endear
       − max(0, −grudgeLevel)/3         // grudgeLevel is negative-means-grudge
       + (patron == player ? +10 : patron on the other side ? −20 : 0)
       + (same faction as player ? +10 : 0)
       + (personalityLoyal − 50)/5
       − (ambitious > 70 && the motion benefits them ? 15 : 0)
       ± seeded noise (game.rng)
```

- The board shows the **projected** count (no noise) as the headline number:
  **"Central Committee: 71 of 150 with you."**
- Bands:
  - **Secure** ≥ 90 votes
  - **Working majority** 76–89
  - **Contested** 60–75
  - **Lost** < 60
- **Elite mood still matters.** It moves the unaligned votes and pushes
  undecided holders across the threshold. This keeps all existing
  `eliteLoyalty` tuning meaningful.

## 6. What the player can do

| Move | Cost (first guess) | Effect / trade-off |
|---|---|---|
| **Appoint** to a vacant post | 1 AP. Leadership and Secretariat posts: 2 AP plus Standing Committee approval, or pay the existing `applyCommitteeBypassCost` | Choose from 3–4 candidates (see below). Patron = player, debt +30, alignment starts at 0.40. Activates the `appointment_approval` law: if you amend it, senior appointments no longer need approval. |
| **Rotate** a holder to another post | 1 AP | Breaks entrenchment and resets alignment. Demotion (fewer CC votes) means grudge −15. Rotating a baron adds +2 elite resentment. |
| **Kick upstairs** to an honorary or embassy post | 1 AP, network −10 | Removes the holder's votes and powers without a purge. Honorary means grudge −10 and the ceremonial flag; an embassy means grudge −20 but they're out of the capital. Replaces the uncapped Promote Sideways. |
| **Retire with honors** | 1 AP | Status set to retired, no grudge, elite mood +1 (you kept the norm). Only for holders aged or ill (narrative gate). |
| **Dismiss** | 1 AP | Holder goes to the reserve with grudge −25; +2 resentment if senior. Creates a returnee risk through the existing fallen-returns system. |
| **Purge** | existing security, prosecution and show-trial paths | The board vacates the post automatically (see §9). The biggest vacancy waves come from purges, so they are the fastest way to a majority, at the highest cost in fear and competence. |
| **Cadre authority** dial | toggle, at most once every 5 turns | **Personal:** you fill every post yourself (AP-hungry). **Delegated:** the Head of the Organization Department fills vacancies outside Leadership each turn with *their* clients, at no AP cost. Their tail grows, and so does the chance they become the rival. |
| **Name the heir** (Deputy General Secretary) | replaces Appoint Successor | Creates a real `SuccessionRelationship` (currently never created). The heir calms the elite (mood +3) and becomes the obvious alternative leader. |
| **Convene a plenum** | existing `convene_party_plenum` | Becomes a real CC vote on a motion: pass a policy the Standing Committee blocked, elect or remove Standing Committee members, censure a holder (grudge, and opens prosecution). This is the move Khrushchev used to survive in 1957. |

**Candidate cards.** Each vacancy offers up to four people, so the trade-offs
are visible:
1. **Promote from below:** someone already in that track, one rank down.
2. **Your faction's loyalist:** high debt, average competence.
3. **Co-opt a rival-faction figure:** buys a hostile bloc but they keep their
   own patron.
4. **Weak loyalist from the reserve:** no base, slow debt decay, low
   competence. This is the "coalitions of the weak" option.

Each card shows loyalty to you, competence, faction, current patron, own tail,
and the projected change in CC votes ("+8 after the Congress").

**Vacancy pressure.** A post you leave empty for 2 turns gets an *acting* holder
chosen by the Head of the Organization Department, a client of theirs. Neglect
has a cost, and the Organization Department becomes a post worth fighting for.

## 7. The threats (NPCs use the same mechanics)

**The plenum gambit.** This is the new structural loss, and it is how most
real party leaders actually fell: a vote, not tanks.
- **Who can try:** a challenger is the rival, a conspiracy instigator, a Second
  Secretary or Organization Department head with a tail of ≥ 30 votes, or a
  hostile Predecessor.
- **How they decide:** each turn every challenger projects the votes *against*
  the player.
- **Trigger:** if the projection is ≥ 80, it is turn ≥ 10, and there is an
  opening, the challenger schedules an extraordinary plenum for 2 turns later.
  Openings are: the player is away on a foreign trip, a Chairman health scare
  (the existing health system), stability < 30, or a failed Five-Year Plan
  verdict. This is how Khrushchev was removed in 1964.
- **Leak:** the leak chance reuses the conspiracy formula (members×4 +
  network/10). If it leaks, the player gets an event with four options:
  - **Lobby:** spend AP to raise the stance of 2–3 undecided holders.
  - **Preempt:** arrest the organizers. Security route; elite −, fear +.
  - **Concede:** give the challenger a post or a policy, which cancels the
    plenum but grows their tail.
  - **Postpone:** spend a decree charge.
- **If it doesn't leak:** the player finds out at the plenum itself.
- **If the plenum removes you:** game over, "Relieved of duties for reasons of
  health." Heir succession applies, as it does for the existing
  patron/standing/rival losses.

**Standing Committee no-confidence now goes to the plenum** instead of ending
the game directly (today `SCMeetingView.swift:529` writes `status = lost`). The
Standing Committee can move against you, but the CC decides.
- If you hold the CC, the plotters are exposed as an anti-party group.
- You get a one-time sweep: remove them from the Standing Committee and their
  posts at low elite cost.
- It is the most dramatic beat the system offers.

**Conspiracy gets a second route.** In `ConspiracyService`, a climax with
conspirators who command ≥ 60 projected votes chooses the plenum route instead
of a coup. Your defenses are then different:
- Against a plenum: your CC majority.
- Against a coup: military, security and network (unchanged).

**Inherited and enemy tails.** Removing a patron leaves their clients exposed.
- **Sweep them:** a big vacancy wave and fast majority growth, with fear and
  incompetence.
- **Spare them:** a 50% chance each switches patron to you (gratitude for being
  spared), otherwise they nurse a grudge into the revenge loop.

## 8. The starting position (and why it fixes the calm opening)

- **Mitchell becomes the Predecessor.** Retitled Chairman of the Central
  Advisory Council (honorary, 0 votes), retired but alive, with a tail. This
  fixes the two-General-Secretaries bug, and `chairId` becomes the player.
- **Bootstrap seats the 37 other characters** into the 40 posts from a designed
  table (`NomenklaturaCatalog.openingSeating`). Foreign-affairs extras go to embassies, and leftovers go to the cadre
  reserve.
- **Bootstrap holders are already established.** They start with alignment
  0.70 and 5–12 seeded turns in post, so nobody begins as a baron, but nobody's
  delegation is up for grabs either.
- **Three regional first secretaryships start vacant** (Northern, Mountain and
  Border: 19 leaderless votes). That's the turn-1 hook: *"Three provincial
  first secretaryships are vacant. Each carries a delegation to the Central
  Committee."* It teaches the system with the first click.
- **Target starting projection: about 60–70 of 150 (Contested).**
  - Predecessor's clients ≈ 40 votes.
  - Rival's tail ≈ 20.
  - Your faction ≈ 45.
  - The rest neutral or leaderless.
- **The arc:**
  - Fill the vacancies well and court the Predecessor's clients, and alignment
    gives you a working majority around turns 8–12.
  - The rival can start counting votes at turn 10.
  - The first Party Congress (turn 20) is the consolidation milestone.
  - This puts real stakes inside the first-reel window from
    `FIRST_REEL_AND_ROADMAP.md`.

## 9. Engine and data

**Storage.** Follow the codebase's schema-free pattern (the
`ConspiracyService` and RivalMove approach): JSON in
`game.variables["nomenklatura_board"]`. This avoids a SwiftData migration.

```swift
struct NomenklaturaBoard: Codable {
    var assignments: [String: PostAssignment]   // postId → assignment
    var patronOf: [String: String]              // characterId → "player" | characterId
    var cadreAuthority: CadreAuthority          // .personal / .delegated
    var lastAuthorityChangeTurn: Int
    var scheduledPlenum: PlenumPlan?
    var reserveIds: [String]                    // unposted cadres eligible as candidates
}
struct PostAssignment: Codable {
    var holderId: String?          // GameCharacter.id.uuidString
    var appointedTurn: Int
    var appointedBy: String?       // "player" | characterId | "org_dept" | "bootstrap"
    var alignment: Double          // 0...1
    var vacantSince: Int?
    var isActing: Bool
}
```

**The board is the source of truth.** A new `NomenklaturaService`
(`Services/NomenklaturaService.swift`) handles bootstrap, appoint, rotate,
kickUpstairs, retire, dismiss, `projectVotes`, `resolvePlenum` and `processTurn`.
After any change it **mirrors** `positionIndex`, `positionTrack` and `title`
onto the holder. That way every existing reader keeps working:
- Standing Committee eligibility.
- Conspiracy strength (Σ position × 2).
- Rival selection (≥ 5).
- The competence modifiers.

**Reconcile instead of hunting every removal path.** There are 10+ paths that
remove characters (`markRemovedFromPosition`, the inlined copies in
`ShowTrialService` and `NPCLifeEventsService`, `dismissCharacter`, the
shuanggui outcomes that leave a stale index…). So `processTurn` starts by
vacating any post whose holder is not `isActive`. `markRemovedFromPosition`
also calls the service directly so the UI updates at once. This also fixes:
- the stale-index shuanggui bug,
- the missing `previousPositionIndex` snapshot in dismissal.

**Pipeline.**
- Add a `processNomenklatura` step between `processCommitteeRoster` (22) and
  `processConspiracy` (24), so the conspiracy reads this turn's board.
- It handles: reconcile, alignment growth, debt decay, entrenchment, acting
  holders, delegated fills, region-governor sync and challenger projections.
- Resume after an interrupted turn is positional, so add a pipeline version
  number that throws away mid-turn resume state from older builds.
- Thread `game.rng` inout. The step must no-op on a bare `Game`, which
  `TurnPipelineTests` requires.

**Rewire existing code to read the board:**

| Today | After |
|---|---|
| `bureauChief(for:in:)` and `DirectivePhaseView.bureauHead` | Return the Leadership holder for that track; one lookup |
| `detectVacantSlots` and Appoint Successor | Board vacancies; Appoint Successor becomes Name the Heir |
| `approve_senior_appointments`, `recommend_promotion` | Open the board's candidate picker for their post groups |
| Promote Sideways (`CharacterInteractionSystem.swift:2316`) | Kick upstairs |
| `fillVacancy`, `runPartyCongressElection` (Standing Committee) | **The CC elects the Standing Committee.** Candidates are eligible post holders; the player endorses a slate; each seat is decided by a CC vote. The `chairId` faction preference is deleted. |
| `Region.governor` (never filled) | Synced from the regional first secretary: `loyaltyToPlayer` from P, `isPlayerAppointed` from `appointedBy` |
| `PositionHistoryService.record*` (no callers) | Called by the board, so dossiers get real career histories |
| `collective_leadership` law (never read) | If abolished, the plenum needs two-thirds to remove you, but elite resentment +15 |

**The cadre reserve.** When a vacancy has fewer than 3 candidates, generate
reserve cadres:
- Seeded RNG, name pools as in `PlayerFamily`, faction weighted by region,
  competence 30–80, no tail.
- Cap total characters at about 70.
- **Reserve cadres get no `NPCRelationship` rows until they hold a post.**
  Relationships are N² (about 1,260 rows today), and every full character
  adds 2N.

**Power consolidation (phase 3).** In `Game.calculatePowerConsolidation`
(`Models/Game.swift:1923`), replace `eliteLoyalty / 5` (max 20) with
`eliteLoyalty / 10 + ccForShare / 10` (max 20 combined). Then rebalance in the
harness. The Absolute Power victory additionally requires ≥ 105 CC votes (70%).

## 10. Interface

- **Board screen.** A Dossier sub-tab on the phone; a sidebar item and a
  full-width organizational chart on the Mac. It fits the desktop port.
  - **Header:** a Central Committee meter (for / against / undecided, 76 line
    marked) and the countdown to the next Party Congress.
  - **Groups:** the posts in the §3 groups.
- **Post card:** title, holder (silhouette for now), allegiance color (yours /
  Predecessor / rival / faction / independent), CC votes, entrenchment bar, and
  badges (VACANT, ACTING, BARON, HEIR).
- **Post detail:** the holder's summary, their tail, and the moves from §6 with
  costs shown.
- **Candidate picker:** the four cards from §6, with the projected vote change.
- **Plenum screen:** reuse the Standing Committee meeting staging. Delegations
  reveal their votes region by region.

## 11. Tests and balance safeguards

- **New `NomenklaturaTests`:**
  - Bootstrap fills each post with at most one holder and leaves the three
    regional vacancies.
  - Every removal path vacates the post (reconcile).
  - Appointment sets patron and debt, and debt decays.
  - Vote projection is deterministic under the same seed.
  - A plenum removal triggers heir succession.
  - Delegated authority grows the Organization Department head's tail.
- **Existing tests to keep green:**
  - `SimulationBalanceTests` windows: passive collapse in turns 12–22,
    Greedy ≥ 40 turns.
  - `DeterminismTests`.
  - `TurnPipelineTests` bare-game run.
  - `TierDHookTests` committee packing.
  - Phase 1 must not move any of them.
- **Harness:** add a **Patronage** strategy to `SimulationRunner` (fills
  vacancies with the best-disposed candidate, rotates barons). Phase 2/3
  targets:
  - DoNothing gets removed by a plenum, or loses its majority, between turns
    15 and 25.
  - Patronage holds ≥ 76 votes through turn 40.
- **Fix the harness gap first.** The harness never calls `completeMeeting`, so
  Standing Committee effects and no-confidence are never exercised headlessly.
  Without that fix it can't measure the plenum.

## 12. Build order

**Phase 1 — The board (no new ways to lose).**
- Post catalog and board storage.
- Predecessor conversion and the `chairId` fix.
- Bootstrap seating, with the three regional vacancies.
- Appoint / rotate / kick upstairs / dismiss.
- Reconcile, and mirroring into character fields.
- One bureau-chief lookup.
- Region governors.
- Board UI with the projected CC count, displayed only.

**Phase 2 — The circular flow.**
- Alignment, debt and entrenchment.
- Party Congress realignment, and the CC electing the Standing Committee.
- The plenum as a real vote (`convene_party_plenum` motions).
- Standing Committee no-confidence routed to a plenum.
- The `appointment_approval` law.
- Name the Heir.
- Cadre reserve.

**Phase 3 — The threat.**
- The NPC plenum gambit.
- The conspiracy's plenum route.
- The cadre authority dial.
- Tails and sweeps.
- The consolidation formula and Absolute Power gate.
- The Patronage harness strategy and rebalance.

## 13. Decisions for the user

**Accepted 2026-10-17:** all five recommendations below. Phase 1 implements
1, 2, 4 and 5; decision 3 (plenum removal as a loss) lands in phase 3.

1. **Mitchell becomes the Predecessor** (recommended) or is deleted? The
   Predecessor gives you the inherited-Central-Committee opening.
2. **Keep Director Wallace as the patron stat's face**, or make the Predecessor
   the patron? Recommendation: keep Wallace. A security chief who made you and
   can unmake you is a sharper dilemma.
3. **Plenum removal as a new loss condition, with heir succession?**
   Recommended: yes.
4. **Where the board lives on the phone:** a Dossier sub-tab (recommended) or a
   sixth tab?
5. **Central Committee as 150 weighted votes behind 39 named holders**
   (recommended), not 150 individually simulated members.
