//
//  BalanceConfig+Military.swift
//  Nomenklatura
//
//  Military-Political bureau tunables for the Year 104 setting
//  (docs/plans/NEAR_FUTURE_CONTROL_STATE_DESIGN.md §10.5.11). Only the values
//  this bureau's own code reads live here, plus fix 8's deterrence term that
//  InternationalEventService reads. The names the design assigns to other
//  files — `milLoyaltyDrift*` (GameEngine.applyStatDrift, fix 9), the
//  `societySquareForce*` terms and `milRotation*`/`milGarrison*` (P1–P2) — are
//  declared by their owners when those land; see docs/plans/lanes/p0-military.md.
//

import Foundation

extension BalanceConfig {

    // MARK: - Military-Political Bureau (Year 104)

    // Readiness deterrence on a bordering country's crisis roll
    // (InternationalEventService.generateInternationalEvents, 10.5.1 fix 8):
    // chance × (base − readiness / divisor) = 1.0 at readiness 50, 0.85 at 80.
    static var milDeterrenceBase: Double = 1.25
    static var milDeterrenceDivisor: Double = 200

    // Political officers slot (`military_commissars`), read by Discipline
    // Order, the Study Drive and the clearance hold.

    /// Odds penalty on the three political-officer actions while the slot is
    /// `commissar_advisory`; `commissar_abolished` makes them unavailable.
    static var milCommissarAdvisoryPenalty: Int = 10

    /// Readiness ceiling for the doctrine drift under `commissar_abolished`
    /// (advisory and senior-only use `militaryDoctrineReadinessCeiling`, 75).
    static var milDoctrineAbolishedReadinessCeiling: Int = 85

    // Clearance hold (`political_vetting`)

    /// Turns a Political Clearance Hold stands.
    static var milVettingHoldTurns: Int = 8

    /// Holds that may stand at once.
    static var milVettingMaxHolds: Int = 2

    /// Odds penalty under `promotion_merit_based`.
    static var milVettingMeritPenalty: Int = 20

    /// Odds penalty under `promotion_seniority`.
    static var milVettingSeniorityPenalty: Int = 10

    /// Odds penalty when the target is the Data Administration Director's own
    /// client while the Director is against you: his files come back clean.
    static var milVettingHostileFilePenalty: Int = 20

    /// Reliance the hold adds to the Director (`first_deputy_protection`).
    static var milVettingDirectorReliance: Double = 2

    /// Joint Staff holder's disposition per hold.
    static var milVettingStaffDisposition: Int = 3

    /// Princelings standing per hold on one of their own.
    static var milVettingPrincelingStanding: Int = 3

    // Remove from Command (`purge_officer`)

    /// Board fear from a removal (NomenklaturaService.applyRepressionFear).
    static var milRemovalBoardFear: Int = 5

    /// IQ shock from a removal (his staff stop reporting bad news).
    static var milRemovalInformationShock: Double = 1

    /// Princelings standing per princeling removed.
    static var milRemovalPrincelingStanding: Int = 5

    /// Grudge his patron takes (unless the patron is you).
    static var milRemovalPatronGrudge: Int = 10

    /// Joint Staff holder's disposition per removal.
    static var milRemovalStaffDisposition: Int = 3

    /// A second removal within this many turns of the last costs
    /// `milRemovalRepeatLoyalty` more: the corps closes ranks.
    static var milRemovalRepeatWindow: Int = 8
    static var milRemovalRepeatLoyalty: Int = 2

    // Recommend for Command (`recommend_promotion`)

    /// Under `promotion_merit_based`: +`milRecommendMeritBonus` for a target
    /// at or above this competence, else the same amount off.
    static var milRecommendMeritCompetence: Int = 60
    static var milRecommendMeritBonus: Int = 10

    /// Under `promotion_seniority`.
    static var milRecommendSeniorityPenalty: Int = 10

    /// Under `promotion_factional_balance`: holding or recommending a
    /// princeling moves the princelings' standing by this much (∓).
    static var milPromotionFactionalStanding: Int = 3

    // Frontier Readiness Exercise (`frontier_exercise`)

    /// One-off treasury, and the cheaper figure under `budget_military_staff`.
    static var milExerciseTreasury: Int = 3
    static var milExerciseStaffBudgetTreasury: Int = 1

    /// Readiness gained on success, capped; readiness lost on a live-fire accident.
    static var milExerciseReadiness: Int = 6
    static var milExerciseReadinessCap: Int = 80
    static var milExerciseFailReadiness: Int = 3

    /// Standing lost on failure.
    static var milExerciseFailStanding: Int = 5

    /// The neighbor's tension, relationship and espionage moves on success;
    /// tension on failure too.
    static var milExerciseTension: Int = 8
    static var milExerciseRelationship: Int = 3
    static var milExerciseEspionage: Int = 3
    static var milExerciseFailTension: Int = 4

    /// World tension per exercise.
    static var milExerciseWorldTension: Int = 1

    /// The neighbor answers: base chance, + step per exercise against it in
    /// the window, capped; the answer adds tension.
    static var milExerciseResponseBase: Int = 30
    static var milExerciseResponseStep: Int = 10
    static var milExerciseResponseCap: Int = 60
    static var milExerciseResponseTension: Int = 4
    static var milExerciseWindow: Int = 8

    /// The Joint Staff holder's disposition (his plan), the Defense Industry
    /// Commission chair's corruption and the princelings' standing (the fuel
    /// and munitions contracts).
    static var milExerciseStaffDisposition: Int = 5
    static var milExerciseIndustryCorruption: Int = 1
    static var milExercisePrincelingStanding: Int = 1

    // Barracks Study Drive (`launch_ideological_campaign`)

    /// IQ shock at completion: departments report scores, not mood.
    static var milStudyDriveInformationShock: Double = 1

    /// Ambition gained by each track holder with ambitious > loyal — §4.7's
    /// reward to point farmers (cap 95).
    static var milStudyDriveAmbitionGain: Int = 2
    static var milStudyDriveAmbitionCap: Int = 95

    // Army Inspectorate Case (`investigate_corruption`)

    /// Odds penalty against a target with `personalityCorrupt` at or below
    /// `milInspectionHonestCorruption`.
    static var milInspectionHonestPenalty: Int = 15
    static var milInspectionHonestCorruption: Int = 30

    // Clean Ranks Campaign (`nationwide_military_purge`)

    /// Board fear on completion, nationwide or scoped to one command.
    static var milPurgeBoardFearNationwide: Int = 15
    static var milPurgeBoardFearScoped: Int = 8

    /// Princelings standing per princeling detained.
    static var milPurgePrincelingStanding: Int = 3

    /// IQ shock on completion, nationwide or scoped.
    static var milPurgeInformationShockNationwide: Double = 3
    static var milPurgeInformationShockScoped: Double = 1

    /// The `visibleRepression` impulse on the officers' families (urbanMiddle).
    static var milPurgeVisibleRepression: Double = 2
}
