# The Nomenklatura Board + Circular Flow of Power — Design (2026-10-17)

Status: PHASES 1–3 BUILT (2026-10-17) — the board, the moves and the
projected vote count (phase 1); the circular flow (phase 2: debt decay,
barons, Congress realignment and the Central Committee electing the
Standing Committee, real plenum votes, no-confidence referred to a plenum,
the `appointment_approval` law, Name the Heir, the cadre reserve, acting
holders); the threat (phase 3: the NPC plenum gambit, the conspiracy's
plenum route, sidelined voices, structural rival threat, purge sweeps, the
Patronage harness strategy). The cadre authority dial is not built.
Grounded in a read of `chore/health-pass-2026-05`. Code paths below are
relative to `Nomenklatura/Nomenklatura/`.

Phase 1 lives in `Models/NomenklaturaPosts.swift` (catalog, opening seating,
opening patrons), `Services/NomenklaturaService.swift` (board, projection,
moves, reconcile) and `Views/Dossier/NomenklaturaBoardView.swift` (Dossier →
BOARD). Phase 2 adds `Services/NomenklaturaService+Plenum.swift` (Congress
and plenum votes), `Models/ReserveCadreNames.swift`, the motion picker in
`Views/Party/PartyPortalView.swift` and the plenum referral in
`Views/StandingCommittee/SCMeetingView.swift`; see "Phase 2 — as built" in
§12. Phase 3 adds `Services/NomenklaturaService+Gambit.swift` (the NPC
plenum gambit and the conspiracy's plenum route); see "Phase 3 — as built".
Tests: `NomenklaturaTests/NomenklaturaBoardTests.swift`,
`NomenklaturaTests/PlenumGambitTests.swift`.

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

**Phase 1 — The board (no new ways to lose).** Built 2026-10-17.
- Post catalog and board storage.
- Predecessor conversion and the `chairId` fix.
- Bootstrap seating, with the three regional vacancies.
- Appoint / rotate / kick upstairs / dismiss.
- Reconcile, and mirroring into character fields.
- One bureau-chief lookup.
- Region governors.
- Board UI with the projected CC count, displayed only.

**Phase 2 — The circular flow.** Built 2026-10-17; see "as built" below.
- Alignment, debt and entrenchment.
- Party Congress realignment, and the CC electing the Standing Committee.
- The plenum as a real vote (`convene_party_plenum` motions).
- Standing Committee no-confidence routed to a plenum.
- The `appointment_approval` law.
- Name the Heir.
- Cadre reserve.

**Phase 2 — as built (2026-10-17).** All tunables are in BalanceConfig's
"Nomenklatura Board" section. Choices the design left open:
- **Debt decay** applies to post holders: −1 a turn, −2 at ambition ≥ 60.
  "No tail and no other patron" means no client votes and a patron that is
  you or nobody; those holders decay at half speed (odd turns skip).
- **Barons** (15+ turns in a working post): alignment cap 0.95, corruption
  +1 a turn, and a regional baron adds +1 a turn to that region's
  `statDistortion` (the Growth Tournament's padding). Moving a baron —
  rotate, dismiss, kick upstairs, or appoint them elsewhere — adds +2
  `elite_resentment`. BARON badge on the card.
- **Party Congress** (turn % 20 in `processCommitteeRoster`): every
  vote-bearing holder's alignment is raised to 0.8, then the CC elects the
  Standing Committee seat by seat. Candidates are SC-eligible holders of
  working posts. Each seat pits your strongest remaining endorsed candidate
  against the strongest candidate off your slate: a delegation's aligned
  share backs a candidate who is its holder or its holder's patron,
  otherwise your slate if the holder is with you, the challenger if against,
  half each if undecided; the floor gives your slate `mood`. The slate needs
  more than 75 of 150. A beaten slate candidate is out; a beaten challenger
  may contest the next seat. **No dice**: the count the board shows (Dossier
  → BOARD → Standing Committee slate) is the count the Congress delivers.
  Default slate = your seven highest-stance candidates; it is spent at the
  Congress. The old faction-power score formula and the `chairId` faction
  preference in the election are gone.
- **Plenum motions** (`convene_party_plenum`, picked in the Party portal):
  endorse your report (the default when no motion is chosen, e.g. from a
  directive), carry a policy the Standing Committee blocked over your
  support (recorded at `completeMeeting`, live for 8 turns), remove a
  Standing Committee member, or censure a post holder (grudge, fear, and a
  prosecution at the investigation stage). At a real vote nobody abstains:
  each holder's stance plus the motion's pull plus seeded noise (±8,
  game.rng) decides their bloc at ≥ 50; the floor goes your way at `mood`.
  76 carries. Targets vote against; their clients get −25; members asked to
  overrule themselves −10. A defeat costs elite −5 and standing −12. The
  confirmation sheet shows the carry chance from 200 simulated counts on a
  private RNG. The action's old flat stat effects no longer apply.
- **No confidence → plenum.** When the Standing Committee's no-confidence
  vote passes, SCMeetingView sends it to a plenum instead of ending the
  game. Plotters vote for removal and their clients lean with them; removal
  needs 76. If the CC sustains you, the plotters are exposed for 2 turns and
  you choose: sweep them (off the committee and out of their posts, status
  retired, elite −2 in all) or show restraint (fear +15). If the CC agrees
  with the committee, the existing loss stands ("A plenum of the Central
  Committee relieved you of your duties"). The NPC-initiated plenum gambit
  and heir succession on plenum removal remain phase 3.
- **`appointment_approval`**: senior (Leadership and Secretariat)
  appointments pay `applyCommitteeBypassCost` unless the law is abolished
  (the existing `modify_constitution` amendment). Other law states keep the
  cost. Senior posts still cost 2 AP.
- **Name the Heir**: whenever you seat someone in the Deputy General
  Secretary's chair (appoint, rotate, or a bureau promotion), a
  `SuccessionRelationship` (designated) is created and elite mood +3. It is
  deactivated when the holder leaves the chair. HEIR badge on the card. The
  existing continuation logic already reads active relationships.
- **Cadre reserve**: when a vacancy's candidate pool is under 3 (checked
  each turn for vacancies, and when you open a post's file), the
  Organization Department generates seeded cadres (game.rng; given and
  surnames in `ReserveCadreNames`, half from the regional bloc for regional
  posts, otherwise weighted by faction power; competence 30–80; no patron,
  no tail). Total cast capped at 70. Unposted reserve cadres are skipped by
  NPC-vs-NPC actions and get NPCRelationship rows only when seated.
- **Acting holders**: a working post vacant for 2+ turns gets an acting
  holder chosen by the Head of the Organization Department from the
  unposted cadres (their clients first, then their faction, then
  competence), alignment 0.30, as the head's client. Not for the heir's
  chair or the Organization Department itself; nothing happens while that
  post is empty. Your appointment displaces an acting holder (grudge −5) or
  confirms them as your own. This makes the three opening regional
  vacancies a deadline: fill them by turn 3 or the Organization Department
  will.
- **Determinism**: board decisions never tie-break on `templateId`
  (spawned network contacts carry random `contact_<UUID>` ids); they use the
  cast's order. Contacts and informants are not cadres and never enter the
  candidate or acting pools.

**Phase 2 balance probe** (harness turns survived, seeds 7, 11, 23, 31, 42,
99, 101, 202; bcf89d6 vs phase 2, same probe on both trees):

| Strategy (max turns) | bcf89d6 mean / median / range | Phase 2 mean / median / range |
|---|---|---|
| Greedy (60) | 29.6 / 24 / 20–51 (2 of 8 reach 40) | 25.0 / 24.5 / 19–33 (0 of 8) |
| Random (40) | 8.5 / 8.5 / 5–13 | 9.6 / 8 / 5–16 |
| DoNothing (60) | 15.3 / 16 / 12–17 | 16.5 / 16.5 / 15–18 |

Medians barely move; greedy's mean falls because baseline's two long runs
(seeds 23 and 42) do not recur on the shifted RNG stream. New in phase 2:
secession endings (DoNothing seeds 23 and 42, greedy seed 7). Barons'
corruption climbs past the existing governor threshold (> 70: popular
loyalty −2 a turn, instability +5) when no one is ever rotated, and the
harness never rotates. The same two seed-pinned assertions fail before and
after (greedy seed 99 reaches turn 19–20, needs 40; random seed 31 ends at
turn 5, needs > 5); every other test passes. The Patronage strategy and the
rebalance remain phase 3.

**Phase 3 — The threat.**
- The NPC plenum gambit.
- The conspiracy's plenum route.
- The cadre authority dial.
- Tails and sweeps.
- The consolidation formula and Absolute Power gate.
- The Patronage harness strategy and rebalance.

**Phase 3 — as built (2026-10-17).** Built: the gambit, the conspiracy's
plenum route, sidelined voices, structural rival threat, purge sweeps, and
the Patronage strategy. Not built: the cadre authority dial; the
consolidation formula was already blended in the engine sync pass. Code:
`Services/NomenklaturaService+Gambit.swift`; tunables in BalanceConfig's
"Phase 3 — the threat" block; tests in
`NomenklaturaTests/PlenumGambitTests.swift`. Choices the design left open:
- **Challengers** (`plenumChallengers`): the principal rival, the active
  conspiracy's instigator, the Second Secretary or Head of the
  Organization Department with a tail of 30+ votes, and the Predecessor
  when his stance is against you (≤ 45). Nobody whose stance is with you
  (≥ 55), and nobody on a cooldown. A conspiracy's instigator brings the
  other plotters as co-organizers.
- **The count** is the plenum's own model without noise: 150 minus the
  votes with you on a motion to relieve you, where organizers vote for it,
  their clients lean with them (−25), undecided holders split, and the
  unfollowed floor goes with the elite's mood. The rule that "the elite's
  mood still matters" shows here: with elite loyalty near 0, every
  unfollowed delegate counts against you.
- **Trigger**: turn 10+, a count of 80+, and an opening. Openings: a summit
  in progress (`summit_diplomacy` is the General Secretary negotiating in
  person: the design's foreign trip), the sanatorium (a health-scare
  treatment), public illness or a scare within 6 turns, a failed Five-Year
  Plan within 6 turns (the review now records the turn), or stability
  below 30. **An overwhelming count (125+, five votes in six) is its own
  opening.** The scope's openings almost never occur in competent play
  (health scares start around turn 95), and a committee that has turned
  that far needs no pretext. The strongest count among the challengers
  calls the plenum; it convenes 2 turns later. One plenum at a time.
- **Leak**: the conspiracy formula, members × 4 + network / 10 (+ the
  parallel directorate's bonus), capped at 90 so a plenum can still
  surprise you. Members are everyone canvassed: the organizers, their
  clients in vote-bearing posts, and every holder not already with you.
  It is rolled when the plenum is called and again the next turn. A leak
  is a popup (An Extraordinary Plenum, priority elevated so all options
  show) and a red callout on the BOARD with the live count.
- **Answers** resolve at once through
  `TurnCoordinator.applyDynamicEventResponse`, the one path DeskView and
  the harness now share (flags left by any other path are answered in the
  pipeline):
  - *Lobby*: 2 AP. Up to 3 holders whose stance on the motion is 33–54,
    heaviest followed delegation first, each gain debt +20 and
    disposition +10.
  - *Preempt*: elite −6 and network −10 (shown on the card). The odds are
    55 + (network − 50)/2 − the lead's commanded votes/3, +15 if the
    Director of State Protection is with you, −25 if against you or
    their client or one of the organizers, clamped to 5–90. Success
    imprisons the organizers, frightens the hall (repression 12) and
    sours their clients (grudge −15). Failure convenes the plenum this
    turn.
  - *Concede*: standing −6. A client of the challenger (their clients
    first, then their faction) takes the weightiest vacancy, or failing
    that the weightiest seat held by someone not yours and not with
    you. With no seat at all, their faction gains power and standing +5.
    The challenger waits 8 turns. **Not offered against an overwhelming
    count**: they no longer need anything you could give.
  - *Postpone*: a decree charge buys 3 turns, once per plenum. The
    warning is offered again the next turn, without postponement.
- **Convening**: the organizers recount first. Short of 76, they let it
  lapse and wait 4 turns. Otherwise the hall votes: a real count with the
  plenum's per-holder noise. 76+ against is a staged removal
  (`Game.stageRemoval`), so a designated heir inherits like any personal
  loss. Fewer, and the organizers are exposed as an anti-party group: a
  popup offers the existing sweep (`sweepAntiPartyGroup`) or restraint,
  standing +5, and a 10-turn wait for the challenger. A challenger who
  falls (arrested, dead, removed) calls the plenum off.
- **Conspiracy plenum route**: at the climax, plotters whose **own bloc**
  (the followed share of every delegation held by a member or a member's
  client) is 60+ convene a plenum instead of attempting a coup. The design
  said "conspirators who command ≥ 60 projected votes". The first build
  read it as the whole committee's count, and that was too lethal (it
  removed greedy at turns 25–36 on 5 of 13 seeds). Watching the plot
  (the WATCH answer) means you worked the delegations first: a free lobby
  before the vote. Removal is staged; defeat exposes the plotters for the
  sweep, and any scheduled gambit is cancelled.
- **Conspiracies on the board**: recruitment asks the instigator's clients
  and holders against you first (clients join whatever their grievances;
  embittered returnees still weigh triple). Strength is the votes members
  command: their own post's votes plus their tails, + 5 a member. Without
  a board the old rank formula remains.
- **Sidelined voices**: an honorary or embassy holder whose tail carries 8+
  votes can instigate (in place of rank 5) or be recruited (in place of
  rank 4). A rival you sidelined counts as aggrieved at disposition ≤ 10.
  Sidelining the principal rival (kick upstairs, or the co-opt Promote
  Sideways) costs their faction's standing −8 and elite resentment +3.
- **Rival threat from structure**: while the rival holds a working post,
  threat grows 1 + (their post's votes + tail) / 10 a turn, at most 4. It
  used to be a flat 1–3. With no rival at all (the interregnum), it fades
  −2 a turn like a sidelined rival's. Before, it sat wherever it was:
  greedy seed 10 died of a "rival takeover" at turn 13 with no rival.
  Games without a board keep the old roll.
- **Purges sweep tails**: a confession that implicates others names the
  target's clients and patron first (75% each), then their faction (40%),
  then anyone (15%), at most 3. The named gain fear +10. The Predecessor
  (role `leader`) counts as a political actor for challenges, recruitment
  and implication, though he is still not a cadre for appointments.
- **Harness**: `BoardMove.rotate`. `BoardPlay.answerPlenumLeak`: lobby when
  the wavering delegations can cover the margin, postpone when two rounds
  could, preempt at 65%+ odds, otherwise concede, or preempt when a
  concession isn't offered. Greedy answers leaks, sweeps exposed groups,
  appoints only candidates who would be with it (stance ≥ 55), rotates a
  corrupt regional baron when a post is open (otherwise dismisses), and
  weighs elite loyalty higher while the committee is LOST. The new
  **Patronage** strategy is greedy everywhere else. On the board it
  rotates the longest-entrenched baron whenever a post is open without a
  demotion, then fills vacancies with the most loyal candidate.

**Phase 3 balance probe** (turns survived; S = survived to the cap, W =
won). Greedy and Patronage seeds 1–10, 42, 99, 101 to turn 60; random
seeds 7, 11, 23, 31, 42, 99, 101, 202 to turn 40; DoNothing seeds 42, 99,
1–4 to turn 60. Same probe on 69b3969 and on phase 3:

| Strategy | 69b3969 | Phase 3 |
|---|---|---|
| Greedy | 12 S, 1 W at 17: all 13 reach 40, 12 survive to 60 | 46, 33, 49, 44, 46, S, 45, S, 41, 47, S, S, 35: 11 of 13 reach 40, 4 survive to 60 |
| Patronage | (new) | S, 36W, S, 56, S, S, S, S, S, S, S, 33W, S: 12 of 13 survive or win |
| Random | 6, 9, 9, 7, 7, 6, 18, 6 | 13, 22, 17, 6, 6, 25, 28, 6 |
| DoNothing | 16, 18, 12, 16, 12, 24 | 19, 28, 17, 12, 16, 12 |

Greedy's nine losses: seven extraordinary plenums (turns 33–47, mostly on
an overwhelming count, one called by the Predecessor) and two late rival
takeovers (turns 44 and 49; failed preempts had drained its network).
Across the 13 games, 20 plenums were called and 12 leaked. Greedy answered
10 by preempting, which worked twice: against five votes in six there is
no concession, and three wavering holders cannot close the gap. Patronage
keeps elite mood and its appointees' loyalty. It met two plenums in 13
games and lost one (turn 56). The lesson the probe shows is the design's:
the defense against a plenum is the Central Committee. Making greedy
appoint only candidates who would be with it barely changed its results.
The deciding factor is elite mood: greedy's anti-rival repression (show
trials, anticorruption drives) drives elite loyalty to about 0 by turns
20–35, and then every unfollowed delegate counts against you. The two seed-list balance tests now encode this:
greedy reaches turn 40 on 7+ of 11 seeds but survives to 60 on at most 8;
Patronage survives or wins on 7+ of 11.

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

## Engine sync pass (2026-10-17, after phase 2)

A three-way audit (turn pipeline, power engines, state engines) found the
other engines ignoring the board. Fixed so far:

- **One loyalty number.** Standing Committee member votes, the no-confidence
  trigger and vote, and members' votes on the player's own policy proposals
  all use `stanceScore`, the same number the Central Committee projection and
  plenum use. The plenum now exposes the members who actually voted to remove
  you. NPC policy proposals no longer receive the player's tier-weighted vote
  automatically.
- **Authority rests on votes.** The official tier is capped by the CC band:
  Lost → First Among Equals, Contested → Paramount, Working → The Core,
  Secure → Supreme. Consolidation's elite term is half elite mood, half CC
  votes. Absolute Power requires term limits abolished and a secure CC.
- **Repression buys fear, not loyalty.** Security actions and show trials that
  used to raise elite loyalty now add fear to every vote-bearing holder
  (decays 1/turn) plus elite resentment.
- **Sidelined means powerless.** Honorary posts are rank 3, not 7. A rival with
  no working post stops counting as the rival (a new one emerges after the
  usual delay) and their threat stops growing. The patron-purge loss needs a
  patron who is alive, free and holds a working post. A Standing Committee
  seat requires a working post. Promote Sideways needs a free honorary seat or
  embassy.
- **Removals keep the structure consistent.** Clients of a removed patron
  lose that patron. A seceded region's delegation is lost to you and its
  baron stops entrenching. An heir who succeeds leaves the board and cannot
  inherit again. Plenum, committee and coup removals are staged
  (`Game.stageRemoval`) so heir succession applies, as §7 intended.

## The economy reads the board (2026-10-17)

The engine audit found the sector engine broken and blind to the board:
focus modifiers were added every turn (half the 32 focuses collapsed into
sector crisis, the rest pinned at 100), investment only decayed, and
appointing a competent Minister of Agriculture changed nothing. Built:

- **Steady state, not a ratchet** (`EconomyService.sectorOutlook`). Each turn
  a sector's production, morale and efficiency close a quarter of the gap to
  a target. Production: 60 + the focus's production modifier × 2 +
  investment + efficiency (management shows in output) + its two
  dependencies + policy − last turn's supply-chain shortfall; morale and
  efficiency start from 50 + the focus's modifiers. An ordinary sector meets
  its plan (60s); a well-run one reaches the ≥ 70 band where its focus pays
  in full. Nationalization lowers the efficiency target for good. One-off
  kicks (focus retooling, policies, actions) fade back to the target;
  investment lasts. New games start at the steady state
  (`settleSectors`, 30 turns of sector dynamics at bootstrap): the economy
  you inherit has been running for years.
- **Investment has an inflow**: a quarter of base state revenue plus one
  point per point of focus upkeep the treasury already pays (an earmark, not
  a new charge), against depreciation of an eighth of the stock.
- **Ministers drive their sectors** (`Services/MinistryEconomy.swift`).
  Heavy Industry runs heavy industry and mining; Agriculture, Energy and
  Defense Industry their sectors; the premier the three sectors without a
  ministry (light industry, construction, transport). The holder's
  competence and corruption (above 50) set the efficiency drift (±4/turn),
  the share of investment that arrives (60–130%) and the padding chance.
  A vacant ministry: efficiency −1/turn, 85% of investment, ×0.85 on action
  rolls. Ministers who become barons gain corruption every turn (phase 2), so
  their ministries degrade until you rotate them.
- **Ministry padding** is the sector half of the Growth Tournament: padded
  points accumulate per sector, the Five-Year Plan is reviewed on reported
  (padded) output, and ripe padding can be exposed (production, treasury and
  stability hit). The **Gosplan chair** adds padding pressure to every
  ministry and region (a competent, honest chair lowers it).
- **Agriculture**: grain extraction scales with the minister, and each
  region's grain with its farm output and its first secretary's competence.
  Unmet civilian grain demand cuts the food supply (one food model).
- **Finance**: the economic report's "Inefficiency" line is now really
  charged, scaled by the minister (a sharp, honest one plugs it; a vacancy
  leaks 125%). The minister sends a credit-overheating memo at a threshold
  set by their competence; nobody warns from an empty ministry.
- **Internal Affairs** shifts every region's instability score (±5; vacant
  +5).
- **Economic actions** aimed at a sector change that sector (production,
  efficiency, lasting investment) and are rolled with that sector's
  minister; fixed-sector actions (agricultural reform) skip the picker.
- **Paid imports** no longer also charge the starved sector's constituency.
- **Gosplan screens**: each sector card names its minister and their
  efficiency/investment effect; the sector sheet has a MINISTRY block
  (effects, padding chance, action roll, and where the sector is settling);
  the Sectors tab lists the Gosplan chair, Finance, Agriculture and Internal
  Affairs effects; the credit card says who warns and when; the sector
  picker shows each sector's minister.

With no board seated every ministerial effect is neutral. Tests:
`MinistryEconomyTests` in `NomenklaturaTests/EconomyVerificationTests.swift`.

**Probe** (69b3969 vs this pass, same harness):

| Measure | Before | After |
|---|---|---|
| Greedy sector-turns at output 100 (turn ≥ 5, all sectors) | 41% | 0% |
| Greedy sector-turns at 80+ / 60–79 / 40–59 | 83% / 5% / 8% | 28% / 71% / 0% |
| Focus sweep (32 focuses × 2 seeds, greedy t24): collapsed ≤ 15 / pinned 100 | 14 / 18 of 64 | 0 / 0 (all settle 60–84) |
| Greedy reaches turn 40, seeds 1–60 | 45/60 | 49/60 |
| Pinned set: greedy 13 seeds / random 8 / passive 6 | 13 reach t40 (one win) / min 6 / 5 in 12–22 | 9 reach t40 / min 6 / 5 in 12–22 |

Before, sector outputs were the same on every seed (the ratchet pinned them);
now they vary with the board. Thirteen-seed greedy counts swing by ±3 with any
change to the order of RNG draws, so the 60-seed count is the one to trust.
Tuning notes: with a production base of 50 every focus paid half (output under
70) and greedy reached turn 40 on 1 of 13; the opening ministers' baron
corruption creep was the main late-game drain, hence corruption counting only
above 50 and Internal Affairs capped at ±5.

