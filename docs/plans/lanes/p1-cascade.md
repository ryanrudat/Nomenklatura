# LANE-NOTES — P1 Cascade lane (§2.7)

Files this lane owns: `Nomenklatura/Nomenklatura/Services/SocietyService+Cascade.swift`,
`Nomenklatura/Nomenklatura/Config/BalanceConfig+SocietyCascade.swift`.
Everything below is a change needed in a file another lane or the integration
pass owns, or a handshake the other society lanes should know about.

## Requests to other files

1. **GameEngine.checkLossConditions** (`Services/GameEngine.swift:667`, design §2.7
   "Losses", §7.6.1). After `checkStructuredSystemLossConditions` and before the
   personal-failure checks, read `game.variables["end_kind"]` and return two plain
   `.lost` checks with `allowsHeirSuccession: false`:
   - `"square_refused"` → reason "The capital garrison would not clear Founders' Square."
   - `"square_streets"` → reason "The regime fell in the streets."
   The Cascade lane writes the key (`SocietyService.endKindKey`); it never writes
   `game.status`. Until this lands an uprising past its third turn, or a refused
   clearance without an heir path, is recorded but does not end the game.
   `GameOverView` and `RegimeVerdict` read the same key for the stamp and epitaph (§7.6).

2. **Route registration at launch** (`GameBootstrapService.createNewGame` and the
   game load path). Call `SocietyService.ensureRouteRegistered()` once a game is
   open. The lane calls it from the step and from `applySquareResponse`, but a saved
   queue can hold a `society:square_*:zone_1` event the Desk pops before the first
   step of this launch; an unregistered route drops the answer
   (`DynamicEventResponseService` header).

3. **Incidents lane** (`SocietyService+Incidents.swift`): the Year 99 anniversary
   protest (§2.7). The roll lives in `SocietyService.rollAnniversaryProtest(game:)`
   (one `game.rng` draw an anniversary turn whether or not it fires; 50%; youth,
   zone_1, magnitude round(5 + 4u); none in turns ≤ `societyAnniversaryQuietTurns`,
   ruling R7). It marks the turn in `game.variables["society_anniversary_rolled"]`,
   so whoever calls it first that turn draws, and a second call returns nil with no
   draw. Please call it at the end of `drawIncidents` and append the returned
   incident (outcome `.visible`, id `anniversary_protest_<turn>`) to the turn's
   incidents, so it enters `state.incidents`, the street feed and the card
   candidates. The cascade already picks it up as a spark from the incidents list
   and will stop rolling itself (the marker) — no other change is needed here.
   Until then the cascade rolls, sparks it and records a KNOWN DRIVERS line, but the
   incident is not in the list. The anniversary pent-stock release is yours (§2.6).
   (The core records only what `drawIncidents` returns, and `recordHistory` is the
   only writer of `state.incidents`; a dedicated hand-off field would need
   `Models/Society.swift`, which this lane does not own. If the integration pass
   prefers that route, add `var cascadeIncidents: [SocietyIncident] = []` to
   `SocietyState`, have `recordHistory` append and clear it, and the cascade will
   write the rolled protest there instead of sparking it alone.)

4. **Dynamics lane** (`SocietyService+Dynamics.swift`), three handshakes:
   - `recomputeCells` must not replace `state.cells[r]` wholesale: the cascade's
     participation P lives at `state.cells[r][segment.rawValue]` and the persistence
     floor (0.4·P_old) needs last turn's value. Write your keys into the existing
     dictionary.
   - The cascade writes the cell's dissent pool at `state.cells[r]["<segment>.D"]`
     (`SocietyService.cellDissentSuffix`) beside P, so `reveal = min(0.8, 4·P_nat/D_nat)`
     and `mobilized_s = min(1, P_s/D_s)` can be read without rerunning the round.
     Aggregates are also exposed: `segmentParticipation(_:segment:game:)`,
     `nationalParticipation(_:game:)`, `regionMobilization(_:regionId:game:)`.
   - The cascade reads your grievance deviation dev[r][s] from
     `state.cells[r]["<segment>.dev"]` (`SocietyService.cellDeviationSuffix`) for
     D[r][s] = clamp(100 − real_s + dev); 0 when absent. Please write it there.
   - Concession threshold shifts (θ −0.5·I for 4 turns, §2.4) belong to your impulse
     handling: append to `state.thresholdShifts`; the cascade only reads that list
     (and drops expired entries).

5. **Ledgers lane** (`SocietyService+Ledgers.swift`): the stage drain (0/0/1/2/4
   stability a turn, §2.7) is applied by `updateStageAndSquare` through
   `state.statCarry` / `applyCarried`. `applyStabilityChange` should not subtract it
   again; `SocietyService.stageDrain(_:)` exposes the figure if the Ledgers line wants
   to show it.

6. **Instruments lane** (`SocietyService+Instruments.swift`): after a Concede at the
   Square, Data Administration organization bands are ×1.5 while
   `game.turnNumber < game.intVariable("society_assessment_org_band_until")`
   (`SocietyService.assessmentOrgBandUntilKey`, §2.7 "Four costs"). The Square's IQ
   hits (Force −15, Hold −10) arrive as `informationShock` impulses, so they land
   through the Dynamics lane's impulse handling into the IQ stock, not here.

7. **Surveillance (P2)**: Force success should record the arrests in §3's funnel
   ("§3 records the arrests"); there is no `ControlHooks` seam for it yet. The
   impulses carry it for now (`visibleRepression` I_loc 40 in zone_1, 15 in regions
   with M_r ≥ 2, source `square_force`; §2.4's row has §3 record 0.05·I_loc thousand held).
   The State Security reliance (+15, post `state_protection`) goes through
   `ControlHooks.addReliance`, a no-op until P2.

8. **Core or Instruments lane: refresh the risk estimate after the readings.**
   The cascade runs before `drawReadings` (§2.10's order), so the estimate it
   computes in `updateStageAndSquare` cannot see a survey drawn in the same step.
   It therefore counts the latest survey that reported this step or the last
   (`societyCascadeSurveyValidTurns` 1; the inherited Year 103 survey, dated 0,
   never counts). For the estimate to pick up a survey in the step that draws
   it, call `refreshCascadeEstimate(&state, inputs: inputs, game: game)` right
   after `drawReadings` in `SocietyService.processTurn` (or at the end of
   `drawReadings`). It is pure in the state and draws no RNG.

9. **Military-Political lane (§10.5.4, §10.5.8, §10.5.9).** The Force odds
   already carry the two §10 terms:
   - `societySquareForceNoCommander` (−10) replaces the commander's stance term
     while `capital_district` is vacant or suspended (`NomenklaturaService.holder`
     returns nil); nothing to do on your side.
   - `societySquareForceRotationBonus` 10 × turnsLeft/8 reads
     `game.variables["garrison_rotated_until"]` (`SocietyService.garrisonRotatedUntilKey`).
     `garrison_rotation` should write it (turn + 8) and write
     `garrison_rotation_halved` = 1 when the rotation starts within 16 turns of
     the last one's end, 0 otherwise (`garrisonRotationHalvedKey`); the Square
     halves the bonus. The rotation's refusal "at the uprising stage and while
     the Square card is queued" can read `SocietyService.shared.state(in:).stage`
     and any pending event whose response ids start with `society:square_`.
   - Force success adds the garrison's reliance_G +15 through
     `ControlHooks.addReliance(postId: "capital_district", …)`, under the name
     `societySquareForceGarrisonReliance` (the design's `milGarrisonSquareReliance`):
     declared once, here, so the two extension files never declare the same
     static. If you declare `milGarrisonSquareReliance`, point this one at it
     at integration.

10. **The `society` route has one owner.** `ensureRouteRegistered()` registers
    `SocietyService.handleRoute` for `.society`; a second registration replaces
    the first (`ControlRouteHandlers.register`). Any other `society:` action (a
    survey card, a lever card) should be added to the `switch` in `handleRoute`
    rather than registered separately; unknown actions fall back to the card's
    flat effects.

11. **Tunables shared with the Dynamics lane.** The cascade borrows θ₀
   (`societyThresholdBase`), fear decay (`societyFearDecay`), the memory floors
   (`societyMemoryFloors`), `societyFearCoverageFloor` 0.25,
   `societyFearInjusticeFloor` 0.1, `societyInjusticeDecay` 0.015 and
   `societyRegionRepressionThetaWeight` 0.2 for thresholds and the outlook. They are
   private constants (`CascadeBorrowed`) in `SocietyService+Cascade.swift` so the two
   lanes never declare the same name; at integration point them at the Dynamics
   lane's `BalanceConfig` statics and delete the enum.

## Decisions taken in this lane (for review)

- `end_kind` is written; the game is not ended directly (request 1).
- The anniversary roll uses one draw for both the chance and the magnitude
  (u < 0.5 fires; magnitude from u rescaled inside the firing band), so the draw
  count never depends on the outcome.
- A Force success stores the clearing turn in
  `game.variables["society_square_anniversary_turn"]`; that quarter becomes a second
  anniversary (threshold shift −3 for youth and urbanMiddle, and the protest roll).
  The Red Pass shift stops once Year 99 is reassessed (`memoryFloorActive` false);
  the Square's own anniversary never does.
- A Hold stores its turn in `game.variables["society_square_hold_turn"]`; that turn's
  round runs at spreadCut 0.7 with no new sparks (the roll is still drawn).
- Concede is decided by `StandingCommitteeMeetingService.projectVote` with the chair
  voting for: `likelyFor > likelyAgainst` (no RNG); no majority → Hold, or Force when
  no hold remains. With no committee seated, it passes.
- The risk estimate's real-support source, in order: the latest survey if it
  reported this step or the last (never the inherited Year 103 survey, dated 0);
  else the latest Data Administration reading; else, before any instrument has
  reported, truth − `SocietyInputs.assessmentBias` with `assessmentHalfWidth` as
  the band. Fear and organization: the latest Data Administration reading, else
  the truth. The band recomputes the risk with every segment at the ends of its
  real-support band.
- The estimate's surprise factor reads the people's gap belief displaced by the
  regime's own error in national real support (belief + true real − estimated
  real). With the stored belief held fixed, a higher estimate of real support
  raises σ (pool/(pool − belief) grows as the pool shrinks), so the estimate was
  flat and non-monotonic in real support and the band collapsed to 0; with the
  displacement a fooled regime underrates its risk (§2.7) and exact readings
  reproduce the true risk.
- `holdsInRow` counts consecutive Hold answers: Force or Concede ends the run,
  and so does a street that has gone home altogether (stage quiet). A dip to
  mass or spreading and back is the same crisis, so after Hold, Hold the next
  Square card's default is Concede (§2.10 test 10). The clock (`uprisingTurns`)
  resets on any step that does not end in the uprising stage, and a Concede or
  Hold that leaves the street out does not stop it.
- The Square card's `effects` are empty; the handler owns every cost (treasury,
  standing, loyalty) so nothing is applied twice.
- A Square card still waiting is replaced each step that ends in the uprising
  stage (fresh odds and options) and removed when the stage falls, the clock
  runs out or the garrison refuses, so a stale answer cannot land.
- A Hold asked for when two nights in a row are already held becomes the
  dismissal default, Concede (which becomes Force if the Committee will not
  back it). `applySquareResponse` returns false only when no Square is open
  (stage below uprising, an `end_kind` written, or a removal staged).
- The Concede vote is projected on a `.crisis` agenda item sponsored by the
  player (`sponsorId` "player", fixed id `society_square_concede_<turn>`), so a
  carried plenum mandate helps as it does for any item the Chairman sponsors.
- "Do the forces hold?" (§7.6.1) is `squareForceTerms(_:game:)`: one line per
  term with its points, the same terms `squareForceOdds` sums and clamps.
