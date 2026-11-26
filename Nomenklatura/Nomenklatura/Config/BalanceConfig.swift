//
//  BalanceConfig.swift
//  Nomenklatura
//
//  Centralized, tunable balance parameters for playtesting.
//  These can be adjusted during development to find optimal game feel.
//  Defaults reference GameplayConstants for consistency.
//

import Foundation

// MARK: - Balance Configuration

/// Tunable balance parameters for game feel adjustment.
/// Use these during playtesting to find optimal values.
struct BalanceConfig {

    // MARK: - Event Pacing

    /// Base chance of a quiet turn (no dynamic events)
    static var quietTurnChance: Double = 0.20

    /// Additional quiet chance for early game (turns 1-3)
    static var earlyGameQuietBonus: Double = 0.15

    /// Penalty to quiet chance during crisis (stability < 40)
    static var crisisQuietPenalty: Double = 0.20

    /// Consecutive event turns that force a quiet turn
    static var forceQuietAfterEventTurns: Int = 4

    // MARK: - Rival Balance

    /// Base chance per turn for rival to take action
    static var rivalActionBaseChance: Double = 0.05

    /// Maximum rival action chance (cap)
    static var rivalActionMaxChance: Double = 0.35

    /// Cooldown between rival events (turns)
    static var rivalEventCooldown: Int = 3

    /// Rival threat threshold for aggressive actions
    static var rivalAggressiveThreshold: Int = 40

    // MARK: - Patron Balance

    /// Patron favor threshold for warnings
    static var patronWarningThreshold: Int = 35

    /// Patron favor threshold for urgent summons
    static var patronCriticalThreshold: Int = 20

    /// Patron favor decay per turn without maintenance
    static var patronFavorDecayPerTurn: Int = 2

    /// Cooldown between patron events (turns)
    static var patronEventCooldown: Int = 3

    // MARK: - Stat Effect Caps & Balance

    /// Maximum stat change per individual stat (national stats like stability, treasury)
    static var maxNationalStatChange: Int = 15

    /// Maximum stat change per individual stat (personal stats like standing, favor)
    static var maxPersonalStatChange: Int = 12

    /// Minimum stat change magnitude to be noticeable
    static var minNoticeableStatChange: Int = 3

    /// Maximum total positive effects per option (sum of all gains)
    static var maxTotalPositiveEffects: Int = 25

    /// Maximum total negative effects per option (sum of all losses, as positive number)
    static var maxTotalNegativeEffects: Int = 25

    /// Maximum net imbalance (positive - negative) per option
    /// Options should have trade-offs, not be pure wins/losses
    static var maxNetImbalance: Int = 10

    /// Typical effect ranges for AI guidance
    static var minorEffectMin: Int = 3
    static var minorEffectMax: Int = 6
    static var moderateEffectMin: Int = 7
    static var moderateEffectMax: Int = 10
    static var majorEffectMin: Int = 11
    static var majorEffectMax: Int = 15

    // MARK: - Game Over Thresholds

    /// Rival threat level that can trigger assassination (with low network)
    /// (2026-07: 95 → 100 as a workaround for the missing early-game grace
    /// window; 2026-10: grace window applied, restored to 95)
    static var assassinationRivalThreat: Int = 95

    /// Network level below which assassination is possible
    /// (2026-07: 15 → 10 workaround; 2026-10: restored to 15 with the grace window)
    static var assassinationNetworkThreshold: Int = 15

    /// Stability threshold for revolution
    static var revolutionStabilityThreshold: Int = 5

    /// Popular support threshold for revolution
    static var revolutionPopularSupportThreshold: Int = 10

    /// Military loyalty threshold for coup
    static var coupMilitaryLoyaltyThreshold: Int = 20

    /// Stability threshold for coup
    static var coupStabilityThreshold: Int = 20

    /// Number of seceded regions for territorial collapse
    static var territorialCollapseRegions: Int = 3

    // MARK: - Progression

    /// Action points per turn
    static var actionPointsPerTurn: Int = 3

    /// Maximum character interactions per turn
    static var maxInteractionsPerTurn: Int = 2

    /// Starting position index for new games
    static var startingPositionIndex: Int = 8

    // MARK: - NPC Behavior

    /// Base ambient action chance per NPC per turn
    static var npcAmbientActionChance: Double = 0.25

    /// Maximum goal-driven events per turn
    static var maxGoalEventsPerTurn: Int = 4

    /// Disposition decay per turn without interaction
    static var dispositionDecayPerTurn: Int = 1

    /// Per-character cooldown between goal-driven actions (turns)
    static var npcGoalActionCooldown: Int = 2

    /// Grudge level threshold above which NPCs become hostile actors
    static var npcHighGrudgeThreshold: Int = 60

    /// Aggression level threshold above which NPCs initiate actions more often
    static var npcHighAggressionThreshold: Int = 70

    /// Fear level threshold above which NPCs are suppressed (won't act against player)
    static var npcHighFearThreshold: Int = 70

    /// Fear level threshold below which NPCs become bold against player
    static var npcLowFearThreshold: Int = 30

    /// Trust level threshold above which NPCs form visible coalitions
    static var npcCoalitionTrustThreshold: Int = 60

    // MARK: - Economy

    /// Newspaper event chance modifier after major events
    static var newspaperChanceAfterMajorEvent: Double = 0.30

    /// Newspaper chance bonus if no newspaper in 5+ turns
    static var newspaperChanceStaleBonus: Double = 0.15

    /// Maximum newspaper chance cap
    static var maxNewspaperChance: Double = 0.60

    // MARK: - Personal Action Risk & Discovery (GameEngine)

    /// Base percent chance a low-risk personal action is discovered
    static var discoveryChanceLowRisk: Int = 5

    /// Base percent chance a medium-risk personal action is discovered
    static var discoveryChanceMediumRisk: Int = 15

    /// Base percent chance a high-risk personal action is discovered
    static var discoveryChanceHighRisk: Int = 30

    /// Default minimum turns in a position before promotion eligibility
    static var defaultMinTurnsInPosition: Int = 6

    /// Rival threat at or above which the rival's faction blocks any player promotion
    static var rivalPromotionBlockThreshold: Int = 80

    // MARK: - Loss & Victory Conditions (GameEngine)

    /// Opening turns during which personal-failure loss conditions cannot fire
    static var earlyGameProtectionTurns: Int = 5

    /// Patron favor below which the patron purges the player (instant loss)
    static var patronPurgeLossThreshold: Int = 10

    /// Standing below which the player is dismissed (instant loss)
    static var standingDismissalThreshold: Int = 5

    /// Stability/popularSupport/foodSupply below this count as critical for state collapse
    static var stateCollapseCriticalStatThreshold: Int = 10

    /// Number of critical stats that triggers state-collapse loss
    static var stateCollapseCriticalStatCount: Int = 2

    /// Turns as leader required before the Survival-retirement victory is offered
    static var survivalRetirementTurns: Int = 40

    /// Consecutive turns with all four national stats above 70 needed for Legacy victory
    static var legacyVictoryStreakTurns: Int = 5

    /// Consecutive turns at high power consolidation needed for Absolute Power victory
    static var absolutePowerStreakTurns: Int = 10

    /// Power-consolidation score that counts a turn toward the Absolute Power streak
    static var absolutePowerScoreThreshold: Int = 90

    // MARK: - Political Feedback & Turn Pacing (GameEngine)

    /// Consecutive treasury-surplus turns required to award +1 elite loyalty
    static var surplusStreakForLoyaltyBonus: Int = 3

    /// Elite-resentment level at top chairmanship tiers that erodes loyalty/stability per turn
    static var eliteResentmentSevereThreshold: Int = 75

    /// Treasury below this drains -2 elite loyalty per turn
    static var treasuryCrisisThreshold: Int = 20

    /// Food supply below this drains -3 popular support per turn
    static var foodShortageSevereThreshold: Int = 25

    /// Treasury cost per strategic-resource deficit auto-imported each turn
    static var strategicImportCost: Int = 6

    /// Per-turn downward drift on stability/popularSupport when below 25 (death-spiral pacing)
    static var crisisStatDriftPerTurn: Int = -2

    /// Per-turn passive rival-threat growth range while a living primary rival exists
    static var rivalThreatGrowthRange: ClosedRange<Int> = 1...3

    /// Rival-threat floor applied when a new primary rival is designated
    static var rivalDesignationThreatFloor: Int = 55

    /// Assassination-risk score above which an attempt on the player can fire
    static var assassinationAttemptRiskThreshold: Int = 60

    // MARK: - Economy Tuning (EconomyService)

    /// Divisor converting instability into per-turn corruption treasury drain
    static var corruptionStabilityDivisor: Int = 15

    /// Stability threshold for the full +5/turn governance dividend
    static var governanceBonusFullStabilityThreshold: Int = 60

    /// Baseline state tax revenue per turn before GDP scaling
    static var baseStateRevenueBase: Int = 13

    /// Floor on GDP-scaled state tax revenue per turn
    static var baseStateRevenueMin: Int = 6

    /// Cap on GDP-scaled state tax revenue per turn
    static var baseStateRevenueMax: Int = 16

    /// Divisor converting GDP-index deviation from 100 into revenue delta
    static var baseStateRevenueGdpDivisor: Int = 5

    /// GDP index above which growth slows (EconomyService convergence drag)
    static var gdpConvergenceStart: Int = 130

    /// Points of GDP above the convergence start per 1 point of lost growth
    static var gdpConvergenceDivisor: Int = 10

    /// Base per-turn credit-bubble inflation under loose lending
    static var looseCreditBubbleGrowth: Int = 3

    /// Divisor converting economic-system volatility into extra bubble growth
    static var looseCreditVolatilityDivisor: Int = 15

    /// Per-turn bubble deflation under tight credit (applied as subtraction)
    static var tightCreditBubbleDeflation: Int = 6

    /// Credit-bubble level above which a crash becomes possible
    static var creditCrashRiskThreshold: Int = 60

    /// Offset subtracted from bubble level to get percent crash chance per turn
    static var creditCrashChanceOffset: Int = 50

    /// Treasury hit of the credit-crash package
    static var creditCrashTreasuryHit: Int = -15

    /// Divisor turning governor corruption/incompetence into stat-padding chance
    static var statPaddingChanceDivisor: Int = 4

    /// Extra padding chance when the national GDP index sags below 100
    static var gdpPressurePaddingBonus: Int = 15

    /// Divisor scaling statistics-shock treasury damage from accumulated distortion
    static var statShockTreasuryDivisor: Int = 2

    /// Cap on GDP growth bonus from stacking trade agreements
    static var tradeAgreementGrowthCap: Int = 3

    /// GDP growth floor per turn (anti-death-spiral limiter)
    static var gdpGrowthFloor: Int = -3

    /// Absolute per-turn GDP growth clamp magnitude after plan-phase multiplier
    static var gdpGrowthCap: Int = 10

    /// Divisor converting a negative treasury into inflation each turn
    static var deficitInflationDivisor: Int = 20

    /// Ongoing economic-crisis tick divisor (onset penalty / this = per-turn tick)
    static var crisisOngoingTickDivisor: Double = 3.0

    /// Relationship score above which a country counts as a strong ally for trade
    static var strongAllyRelationshipThreshold: Int = 60

    /// Trade-income multiplier for strong-ally countries
    static var strongAllyTradeMultiplier: Double = 1.3

    /// Emergency social-spending surcharge when stability drops below 30
    static var crisisSocialSpendingSurcharge: Int = 3

    /// Turns per Five-Year-Plan year (plan-cycle pacing clock)
    static var turnsPerPlanYear: Int = 4

    // MARK: - Calendar (RevolutionaryCalendar)

    /// The Revolutionary year the game opens in: Year 104 of the Revolution.
    /// RevolutionaryCalendar is the single date source; one turn is a quarter.
    static var openingRevolutionaryYear: Int = 104

    /// The Five-Year Plan in progress when the game opens: the 20th
    /// (Years 102–106). The game opens in its third year.
    static var openingFiveYearPlan: Int = 20

    /// The year of the opening plan the game opens in (PartyCalendar dates
    /// every plan from it).
    static var openingFiveYearPlanYear: Int = 3

    /// Turns at the start of a game during which neither the Revolution's
    /// anniversary (Q1) nor the Red Pass Spring's (Q2) rolls an anniversary
    /// protest, draws a tightening line or offers the spectacle. Covers the
    /// onboarding window; the first live anniversaries are turns 5 and 6.
    static var anniversaryQuietTurns: Int = 4

    // MARK: - Sector Engine & Ministries (EconomyService, MinistryEconomy)

    // Steady state: each turn a sector's production, morale and efficiency
    // move part of the way toward a target set by its focus, investment,
    // dependencies, policy, supply and ministry. The focus modifiers are where
    // a sector settles, not a per-turn increment (they used to stack, so weak
    // focuses collapsed into sector crisis and strong ones pinned at 100).

    /// Neutral level of morale, efficiency and investment (the point their
    /// targets start from and their effects are measured against).
    static var sectorTargetBase: Int = 50
    /// Production target before any modifier: an ordinary sector under an
    /// ordinary minister meets its plan (≥ 60) and a well-run one reaches the
    /// ≥ 70 band where its focus pays in full.
    static var sectorProductionTargetBase: Int = 60
    /// Each turn a metric closes (gap ÷ this, rounded) toward its target.
    static var sectorDriftDivisor: Int = 4
    /// Turns of sector dynamics run at game creation so the inherited economy
    /// starts at its steady state (GameBootstrapService).
    static var sectorSettleTurns: Int = 30
    /// National industrial output settles at the industrial sectors' mean
    /// output plus (this turn's focus/share/regional pull × this). The pull
    /// used to be added every turn and pinned the figure at 100 by turn 8.
    static var industrialPullScale: Int = 1
    /// A focus's production modifier × this = its production target shift.
    static var sectorFocusProductionScale: Int = 2
    /// (investment − 50) ÷ this = production target shift.
    static var sectorInvestmentProductionDivisor: Int = 5
    /// (investment − 50) ÷ this = efficiency target shift.
    static var sectorInvestmentEfficiencyDivisor: Int = 10
    /// (efficiency − 50) ÷ this = production target shift: management shows in output.
    static var sectorEfficiencyProductionDivisor: Int = 3
    /// Each dependency's (output − 50) ÷ this = production target shift.
    static var sectorDependencyDivisor: Int = 10
    /// Policy terms (applySectorPolicyEffects) × this = target shift.
    static var sectorPolicyTargetScale: Int = 3
    /// (100 − last turn's recipe satisfaction) ÷ this = production target cut.
    static var sectorSupplyShortfallDivisor: Int = 4
    /// (popular support − 50) ÷ this = morale target shift.
    static var sectorMoraleSupportDivisor: Int = 5
    /// Morale target cut while national stability is 40 or lower.
    static var sectorMoraleInstabilityPenalty: Int = 5

    /// Investment inflow each turn: base state revenue × this % (an earmark of
    /// revenue the treasury already books, not an extra charge) ...
    static var sectorInvestmentRevenueSharePercent: Int = 25
    /// ... plus this much per point of focus upkeep the treasury pays.
    static var sectorInvestmentPerUpkeepPoint: Int = 1
    /// Investment depreciates by (level ÷ this, at least 1) each turn.
    static var sectorInvestmentDepreciationDivisor: Int = 8

    // Ministers: the board's economic posts drive their sectors. With no board
    // seated (bare games) every ministerial effect is neutral.

    /// Efficiency drift per turn = (competence − 50) ÷ competence divisor
    /// − (corruption − floor) ÷ corruption divisor, clamped to ± cap.
    static var ministerCompetenceDriftDivisor: Int = 10
    static var ministerCorruptionDriftDivisor: Int = 15
    static var ministerCorruptionFloor: Int = 50
    static var ministerDriftCap: Int = 4
    /// A vacant ministry's efficiency drift per turn.
    static var vacantMinistryEfficiencyDrift: Int = -1
    /// Share (%) of the investment inflow that reaches the sector:
    /// 100 + (competence − 50) ÷ competence divisor − (corruption − floor) ÷ corruption divisor.
    static var ministerInvestmentCompetenceDivisor: Int = 2
    static var ministerInvestmentCorruptionDivisor: Int = 2
    static var ministerInvestmentPercentMin: Int = 60
    static var ministerInvestmentPercentMax: Int = 130
    static var vacantMinistryInvestmentPercent: Int = 85
    /// Per-turn chance (%) a ministry pads its returns: (corruption + 100 − competence) ÷ this.
    static var ministerPaddingChanceDivisor: Int = 8
    /// Exposed ministry padding: stability hit (production and treasury scale with the lie).
    static var ministryPaddingShockStability: Int = -3
    /// Success-roll multiplier for a sector action whose ministry is vacant.
    static var vacantMinistryRollModifier: Double = 0.85

    /// Gosplan chair's padding pressure on every ministry and region:
    /// (50 − competence) ÷ competence divisor + (corruption − 50) ÷ corruption divisor, ± cap.
    static var gosplanPressureCompetenceDivisor: Int = 10
    static var gosplanPressureCorruptionDivisor: Int = 15
    static var gosplanPressureCap: Int = 8
    static var vacantGosplanPressure: Int = 5

    /// Agriculture minister's grain extraction (%):
    /// 100 + (competence − 50) ÷ competence divisor − (corruption − floor) ÷ corruption divisor.
    static var agricultureGrainCompetenceDivisor: Int = 2
    static var agricultureGrainCorruptionDivisor: Int = 3
    static var agricultureGrainPercentMin: Int = 70
    static var agricultureGrainPercentMax: Int = 125
    static var vacantAgricultureGrainPercent: Int = 85
    /// A region's grain extraction (%): base + agricultural output × weight ÷ 100 ...
    static var regionGrainBasePercent: Int = 75
    static var regionGrainOutputWeight: Int = 30
    /// ... × its first secretary's (100 + (competence − 50) ÷ this) %, or the vacant rate.
    static var governorGrainCompetenceDivisor: Int = 4
    static var vacantGovernorGrainPercent: Int = 90
    /// Unmet civilian grain demand: food supply falls (unmet % ÷ this);
    /// rationing absorbs a gap smaller than this share.
    static var grainDeficitFoodDivisor: Int = 25

    /// Finance: the treasury's leakage is the inefficiency term
    /// ((100 − stability) ÷ corruptionStabilityDivisor) × leak % ÷ 100, where
    /// leak % = 100 − (competence − 50) × competence weight + (corruption − floor) × corruption weight.
    static var financeLeakCompetenceWeight: Int = 3
    static var financeLeakCorruptionWeight: Int = 2
    static var financeLeakPercentMax: Int = 200
    static var vacantFinanceLeakPercent: Int = 125
    /// Finance warns of credit overheating at base − (competence − 50) ÷ 2 + (corruption − floor) ÷ 2.
    static var financeWarningBase: Int = 60
    /// The warning re-arms once the gauge falls this far below its threshold.
    static var financeWarningResetMargin: Int = 10

    /// Internal Affairs: every region's instability score shifts by
    /// (50 − competence) ÷ competence divisor + (corruption − floor) ÷ corruption divisor, ± cap.
    static var internalAffairsCompetenceDivisor: Int = 5
    static var internalAffairsCorruptionDivisor: Int = 5
    static var internalAffairsCap: Int = 5
    static var vacantInternalAffairsInstability: Int = 5

    // MARK: - Corruption & Investigation (CorruptionService)

    /// Per-turn investigation chance (%) at the 'exposed' corruption risk level
    static var investigationChanceExposed: Int = 5

    /// Per-turn investigation chance (%) at the 'dangerous' risk level
    static var investigationChanceDangerous: Int = 15

    /// Per-turn investigation chance (%) at the 'imminent' risk level
    static var investigationChanceImminent: Int = 30

    /// Minimum personal wealth required before laundering is allowed
    static var launderMinWealth: Int = 10

    /// Range of wealth-visibility reduction from a laundering action
    static var launderVisibilityReductionRange: ClosedRange<Int> = 15...25

    /// Range of corruption-evidence reduction from laundering
    static var launderEvidenceReductionRange: ClosedRange<Int> = 10...20

    /// Wealth lost as the cost of a laundering action
    static var launderWealthCostRange: ClosedRange<Int> = 5...15

    /// Divisor converting wealth spent for influence into visibility gained
    static var spendVisibilityDivisor: Int = 3

    /// Divisor converting spent wealth into network gain
    static var spendNetworkDivisor: Int = 4

    /// Divisor converting spent wealth into standing gain
    static var spendStandingDivisor: Int = 5

    /// Investigation protection points granted per position level
    static var investigationPositionProtectionPerLevel: Int = 5

    /// Divisor converting patron favor into investigation protection
    static var patronProtectionDivisor: Int = 4

    /// Standing cost of surviving an investigation cleared
    static var investigationClearedStandingCost: Int = -10

    /// Patron favor burned when the patron shields you from an investigation
    static var investigationClearedPatronFavorCost: Int = -15

    /// Wealth seized on a reprimand/demotion investigation outcome
    static var investigationWealthSeized: Int = -30

    /// Cap on per-turn natural wealth-visibility decay
    static var visibilityDecayCap: Int = 3

    /// Divisor converting wealth visibility into decay rate (min(cap, visibility/this + 1))
    static var visibilityDecayDivisor: Int = 10

    /// Denominator of the confession roll (evidence + disloyalty vs this die)
    static var confessionRollMax: Int = 200

    /// Chance (%) a confessing detainee implicates others
    static var implicationChancePercent: Int = 40

    /// Evidence threshold at which a confession escalates detention to show trial
    static var detentionTrialEvidenceThreshold: Int = 70

    /// Chance (%) an unconfessed high-evidence detainee dies in detention
    static var detentionDeathChancePercent: Int = 10

    /// Per-turn chance (%) an anti-corruption campaign launches once triggered
    static var campaignLaunchChancePercent: Int = 25

    /// Corruption-evidence level that becomes a campaign-launch trigger
    static var campaignEvidenceTrigger: Int = 60

    /// Stability threshold that (with low support) triggers a show-of-action campaign
    static var campaignStabilityTrigger: Int = 40

    /// Popular-support threshold that (with low stability) triggers a campaign
    static var campaignSupportTrigger: Int = 50

    /// Campaign duration range in turns before it concludes
    static var campaignDurationRange: ClosedRange<Int> = 6...12

    /// Minimum corrupt-personality score for an NPC to be a campaign target
    static var campaignTargetCorruptThreshold: Int = 30

    /// Divisor converting corruption evidence into player campaign-vulnerability risk
    static var vulnerabilityEvidenceDivisor: Int = 2

    // MARK: - Conspiracy & Coup (ConspiracyService)

    /// Maximum number of conspirators a plot can recruit
    static var conspiracyMaxMembers: Int = 5

    /// Percent chance per turn that a conspiracy recruits one new member
    static var conspiracyRecruitChance: Int = 40

    /// Turns after formation before the ambient whisper warning can fire
    static var conspiracyWhisperDelayTurns: Int = 2

    /// Minimum player network stat required to receive the early whisper warning
    static var conspiracyWhisperNetworkThreshold: Int = 30

    /// Percent leak chance contributed per conspirator each turn
    static var conspiracyLeakChancePerMember: Int = 4

    /// Divisor converting player network into bonus leak-detection chance
    static var conspiracyLeakNetworkDivisor: Int = 10

    /// Turns active after which the coup attempt fires unconditionally
    static var conspiracyClimaxMaxTurns: Int = 8

    /// Conspiracy strength score that allows an early coup attempt
    static var conspiracyEarlyClimaxStrength: Int = 50

    /// Minimum turns active for a strength-based early coup attempt
    static var conspiracyEarlyClimaxMinTurns: Int = 5

    /// Elite loyalty below this counts as regime weakness enabling conspiracy formation
    static var conspiracyEliteLoyaltyWeaknessThreshold: Int = 45

    /// Stability below this counts as regime weakness enabling conspiracy formation
    static var conspiracyStabilityWeaknessThreshold: Int = 35

    /// Grace period: no conspiracy can form at or before this turn
    static var conspiracyFormationGraceTurns: Int = 8

    /// Minimum position seniority to qualify as conspiracy instigator
    static var conspiracyInstigatorMinSeniority: Int = 5

    /// Base percent chance per turn that a conspiracy forms when preconditions are met
    static var conspiracyFormationBaseChance: Int = 8

    /// Formation chance bonus when an embittered returnee is among candidates
    static var conspiracyReturneeFormationBonus: Int = 6

    /// Formation chance bonus when the Chairman's illness is public
    static var conspiracyIllnessFormationBonus: Int = 4

    /// Size of the random attack-roll bonus added to conspiracy strength in coup resolution
    static var coupAttackRollMax: Int = 20

    /// Flat defense bonus for having chosen WATCH at conspiracy exposure
    static var coupWatchDefenseBonus: Int = 15

    /// Military loyalty below which a successful coup is instant game over
    /// (distinct from coupMilitaryLoyaltyThreshold = 20 used by the generic coup loss)
    static var coupFatalMilitaryLoyaltyThreshold: Int = 35

    /// Strength points contributed per conspirator in the plot strength score
    static var conspiracyStrengthPerMember: Int = 5

    // MARK: - Rival Moves (RivalMoveGenerator)

    /// Minimum game.rivalThreat before any named rival move can spawn
    static var rivalMoveMinThreat: Int = 30

    /// Minimum positionIndex a character needs to mount a scheme against the Chairman
    static var rivalMoveMinPosition: Int = 4

    /// Turns beyond the spawn turn the player has to counter a rival move
    static var rivalMoveDeadlineTurns: Int = 2

    /// Turns a rival must wait after their last move before generating another
    static var rivalMoveReuseCooldown: Int = 5

    /// Damage multiplier when a rival move silently expires (caught unaware)
    static var rivalMoveExpiryPenaltyMultiplier: Double = 1.5

    /// Base pending damage of a rival move (at rivalThreat 30)
    static var rivalMoveDamageBase: Double = 3.0

    /// Damage span linearly mapping rivalThreat 30-100 onto magnitude base...base+span
    static var rivalMoveDamageSpan: Double = 7.0

    /// Per-position-rank bonus to a rival's candidate score
    static var rivalScorePositionWeight: Double = 1.5

    /// Grudge threshold below which a rival gets a scoring bonus for waiting
    static var rivalScoreGrudgeThreshold: Int = -20

    /// Weight of grudge magnitude in the rival candidate score
    static var rivalScoreGrudgeWeight: Double = 0.3

    /// Weighted-pick odds among the top three scored rivals
    static var rivalTopPoolPickWeights: [Double] = [0.60, 0.30, 0.10]

    /// Ambition threshold for a factioned rival to consider a whisper campaign
    static var whisperCampaignAmbitionThreshold: Int = 60

    /// Corruption threshold at which a non-agent rival can open foreign contact
    static var foreignContactCorruptionThreshold: Int = 70

    /// Ruthlessness floor required for the rival-consolidation move kind
    static var consolidationRuthlessnessThreshold: Int = 70

    /// Ambition floor required for the rival-consolidation move kind
    static var consolidationAmbitionThreshold: Int = 60

    /// Patron favor ceiling (player weakness) unlocking the patron-undermining move
    /// (tuned 2026-07: 45 → 40 — the patron-favor kill spiral starts later)
    static var patronUnderminingFavorCeiling: Int = 40

    /// Rival ambition floor unlocking the patron-undermining move
    static var patronUnderminingAmbitionThreshold: Int = 50

    /// Ambition floor unlocking the public-criticism move kind
    static var publicCriticismAmbitionThreshold: Int = 50

    /// Loyalty ceiling unlocking the public-criticism move kind
    static var publicCriticismLoyaltyCeiling: Int = 40

    /// Largest rivalThreat reduction in the counter table (ISOLATE success)
    static var isolateCounterThreatReduction: Double = -10

    // MARK: - Standing Committee (StandingCommitteeMeetingService)

    /// Stability below which the SC meets on an emergency schedule
    static var scCrisisMeetingStabilityThreshold: Int = 25

    /// Minimum turns between meetings even during a stability crisis
    static var scCrisisMeetingMinGapTurns: Int = 2

    /// Treasury/industrial-output level that triggers Emergency Economic Measures
    static var scEconomicCrisisAgendaThreshold: Int = 30

    /// Food supply level that triggers the Food Supply Emergency agenda item
    static var scFoodCrisisAgendaThreshold: Int = 35

    /// Military loyalty level that triggers the Military Readiness Review agenda item
    static var scMilitaryCrisisAgendaThreshold: Int = 40

    /// Stability level that triggers the Restoration of Public Order agenda item
    static var scOrderAgendaStabilityThreshold: Int = 40

    /// International-standing level that triggers the Diplomatic Offensive agenda item
    static var scDiplomaticAgendaThreshold: Int = 35

    /// Popular-support level that triggers the Consumer Goods Initiative agenda item
    static var scPopulistAgendaThreshold: Int = 35

    /// Elite-loyalty level that triggers the Cadre Rotation agenda item
    static var scEliteLoyaltyAgendaThreshold: Int = 40

    /// Maximum state-generated agenda items per meeting
    static var scMaxStateAgendaItems: Int = 3

    /// Chance a ceremonial (sidelined) member's vote still counts
    static var ceremonialVoteWeight: Double = 0.3

    /// Disposition below which an SC member counts as hostile for no-confidence risk
    static var noConfidenceHostileDispositionThreshold: Int = 25

    /// Vote-score bonus a same-faction member gives toward defending the player
    static var noConfidenceSameFactionBonus: Int = 20

    /// Ambition threshold above which members lean toward removing the player
    static var noConfidenceAmbitionThreshold: Int = 70

    /// Vote-score penalty highly ambitious members apply in no-confidence votes (subtracted)
    static var noConfidenceAmbitionPenalty: Int = 15

    /// Vote-score cutoff deciding whether a member defends the player
    static var noConfidenceDefendCutoff: Int = 50

    /// Agenda vote-score bonus for the sponsor's faction
    static var scSponsorFactionVoteBonus: Int = 20

    /// Agenda vote-score penalty for rival factions (subtracted)
    static var scRivalFactionVotePenalty: Int = 10

    /// Vote score above which an SC member votes for an agenda item
    static var scVoteForThreshold: Int = 55

    /// Vote score below which an SC member votes against an agenda item
    static var scVoteAgainstThreshold: Int = 45

    // MARK: - Character Agency (CharacterAgencyService)

    /// Divisor converting patron motivation into per-turn patron-event probability
    static var patronActionChanceDivisor: Double = 200.0

    /// Divisor converting rival motivation into per-turn rival-move probability
    static var rivalActionChanceDivisor: Double = 150.0

    /// Standing below which the rival gains motivation to attack (player looks weak)
    static var rivalWeakStandingThreshold: Int = 40

    /// Base risk a rival perceives before acting (higher = fewer rival actions)
    static var rivalBaseRisk: Int = 30

    /// Rival threat above which probing actions begin
    static var rivalProbeThreatThreshold: Int = 30

    /// Disposition threshold at which a character counts as an ally for friendly events
    static var allyDispositionThreshold: Int = 60

    /// Disposition minimum for an ally to bring the player intelligence
    static var allyIntelDispositionThreshold: Int = 75

    /// Network minimum for an ally to bring the player intelligence
    static var allyIntelNetworkThreshold: Int = 30

    /// Flat bonus to an ally's per-turn action chance when they hold intel
    static var allyIntelChanceBonus: Double = 0.15

    /// Minimum player network stat before contacts deliver network-intel events
    static var contactIntelNetworkGate: Int = 40

    /// Network offset in the contact-intel chance formula ((network - offset) / divisor)
    static var contactIntelNetworkOffset: Int = 30

    /// Divisor in the contact-intel chance formula
    static var contactIntelChanceDivisor: Double = 200.0

    /// Turn cooldown between actions by discovered aggressive/hostile characters
    static var discoveredAggressiveActionCooldown: Int = 2

    /// Turn cooldown between actions by other discovered characters
    static var discoveredNormalActionCooldown: Int = 3

    /// Disposition below which a discovered character's action is hostile
    static var hostileDispositionThreshold: Int = 30

    /// Cap on NPC-vs-NPC autonomous actions per turn
    static var maxNpcActionsPerTurn: Int = 5

    /// Base per-NPC chance to act autonomously each turn
    static var npcAutonomousBaseChance: Double = 0.30

    /// Divisor scaling motivation into extra autonomous-action chance
    static var npcAutonomousMotivationDivisor: Double = 175.0

    /// Per-NPC cooldown between autonomous actions for aggressive NPCs
    static var npcAggressiveAutonomousCooldown: Int = 1

    /// Per-NPC cooldown between autonomous actions for other NPCs
    static var npcNormalAutonomousCooldown: Int = 2

    /// Minimum alliance age in turns before an NPC may betray it
    static var allianceBetrayalMinAgeTurns: Int = 3

    /// Turns an NPC detained by another NPC stays out of play before release
    static var npcDetentionDurationRange: ClosedRange<Int> = 3...5

    /// Base probability the player hears about an NPC-vs-NPC action
    static var npcActionBaseVisibility: Double = 0.5

    /// Per-turn percent chance a high-trust NPC pair formalizes a visible coalition
    static var coalitionFormationChancePercent: Int = 8

    /// Per-turn percent chance a high-fear NPC informs on a colleague
    static var fearInformingChancePercent: Int = 10

    /// Divisor converting a foreign spy's suspicion level into per-turn detection percent
    static var spySuspicionDetectionDivisor: Int = 5

    /// Baseline state-security vigilance used in spy detection
    static var baseSecurityVigilance: Int = 50

    // MARK: - Bureau Neglect (BureauChiefAgencyService)

    /// Consecutive turns a bureau can go without a directive before its chief acts
    static var bureauNeglectThreshold: Int = 6

    /// Suspicion accumulated per neglect cycle by the security chief against a member
    static var securityChiefSuspicionPerNeglect: Int = 5

    /// Military loyalty drain when the military-political bureau is neglected
    static var militaryNeglectLoyaltyPenalty: Int = -3

    /// Elite loyalty drain when the party apparatus bureau is neglected
    static var partyNeglectEliteLoyaltyPenalty: Int = -2

    /// Treasury loss when the economic planning bureau is neglected
    static var economicNeglectTreasuryPenalty: Int = -10

    /// Stability drain when the state ministry bureau is neglected
    static var stateMinistryNeglectStabilityPenalty: Int = -2

    /// International standing drain when the foreign affairs bureau is neglected
    static var foreignNeglectStandingPenalty: Int = -2

    // MARK: - Personality Drift (PersonalityDriftService)

    /// Ambition gain applied to a character when they are demoted
    static var demotionAmbitionGain: Int = 5

    /// Loyalty loss applied to a character when they are demoted
    static var demotionLoyaltyLoss: Int = -3

    /// Loyalty gain granted to a character promoted via a corroborated appointment
    static var promotionLoyaltyGain: Int = 3

    /// Paranoia gain applied to each faction-mate who witnesses a purge
    static var purgeWitnessParanoiaGain: Int = 3

    /// Length in turns of the patron-protection loyalty cycle
    static var patronProtectionCycleTurns: Int = 10

    /// Player standing threshold for sustained patron protection loyalty bonus
    static var patronProtectionStandingThreshold: Int = 70

    /// Per-cycle loyalty gain for the patron's faction under sustained protection
    static var patronProtectionLoyaltyGain: Int = 1

    // MARK: - Chairman Health (ChairmanHealthService)

    /// Earliest turn at which the Chairman's health decline can begin
    static var chairmanHealthOnsetBaseTurn: Int = 32

    /// Random spread (turns) added to the base onset turn
    static var chairmanHealthOnsetVariance: Int = 8

    /// Minimum turns between health-scare events
    static var healthScareCooldownTurns: Int = 6

    /// Health level above which scares never fire (anchors the scare-chance formula)
    static var healthScareCeiling: Int = 65

    /// Percent chance a concealed health episode leaks and becomes public
    static var concealLeakChancePercent: Int = 30

    /// Standing penalty when the concealed illness leaks
    static var concealLeakStandingPenalty: Int = -8

    /// Rival threat gain when the concealment leak opens the succession question
    static var concealLeakRivalThreatGain: Int = 8

    /// Health restored by withdrawing to the sanatorium for treatment
    static var treatmentHealthGain: Int = 12

    /// Baseline health cost of standing at the parade to project strength
    static var appearHealthCost: Int = -6

    /// Percent chance the public appearance ends in an on-camera collapse
    static var publicCollapseChancePercent: Int = 15

    /// Extra health lost on a public collapse
    static var publicCollapseHealthPenalty: Int = -8

    /// Standing penalty for collapsing on live cameras
    static var publicCollapseStandingPenalty: Int = -10

    /// National stability hit when the Chairman visibly collapses in public
    static var publicCollapseStabilityPenalty: Int = -3

    /// Percent chance per turn of losing 1 health once aging has begun
    static var baseDeclineChancePercent: Int = 55

    /// Stability threshold below which national chaos accelerates the Chairman's decline
    static var crisisStressStabilityThreshold: Int = 30

    /// Percent chance of an extra +1 health loss per turn while ruling through crisis
    static var crisisStressDeclineChancePercent: Int = 40

    /// Health threshold triggering the first physician's-warning narrative beat
    static var healthNoticeThresholdMild: Int = 70

    /// Health threshold triggering the serious-decline warning beat
    static var healthNoticeThresholdSerious: Int = 40

    /// Health threshold triggering the terminal succession warning
    static var healthNoticeThresholdTerminal: Int = 15

    /// Base percent scare chance per turn
    static var scareChanceBase: Int = 8

    /// Cap on percent scare chance per turn
    static var scareChanceCap: Int = 30

    /// Divisor converting health below the ceiling into extra scare chance
    static var scareChanceHealthDivisor: Int = 2

    /// Standing cost of choosing sanatorium treatment (visible empty chair)
    static var treatmentStandingCost: Int = -3

    /// Elite loyalty cost of choosing sanatorium treatment
    static var treatmentEliteLoyaltyCost: Int = -2

    /// Standing reward for the show-strength option before the collapse gamble
    static var appearStandingGain: Int = 4

    /// Popular support reward for the show-strength option
    static var appearPopularSupportGain: Int = 2

    // MARK: - Turn Processing (TurnCoordinator)

    /// Disposition penalty non-rivals take from repressive/aggressive scenario options
    static var repressiveOptionDispositionPenalty: Int = -8

    /// Disposition gain from reform/appease/production/allocate options
    static var conciliatoryOptionDispositionGain: Int = 5

    /// Disposition gain from negotiate/international/trade options
    static var negotiateOptionDispositionGain: Int = 3

    /// Disposition penalty from deflect/administrative/governance (evasive) options
    static var evasiveOptionDispositionPenalty: Int = -2

    /// Disposition penalty from delay/regulate options
    static var delayOptionDispositionPenalty: Int = -1

    /// Disposition penalty from sacrifice/loyalty/ideological/personnel/orthodox options
    static var hardlineOptionDispositionPenalty: Int = -5

    /// Divisor converting an option's patronFavor effect into patron disposition change
    static var patronFavorToDispositionDivisor: Int = 2

    /// Divisor converting an option's rivalThreat effect (inverted) into rival disposition change
    static var rivalThreatToDispositionDivisor: Int = 3

    /// Directive-point regeneration per turn
    static var directivePointRegenPerTurn: Int = 1

    /// Directive-point stockpile cap
    static var maxDirectivePoints: Int = 2

    /// Turns between re-offering the retire-with-honor Survival victory after declining
    static var retirementReofferCooldownTurns: Int = 15

    /// Track affinity awarded per issued bureau directive
    static var directiveTrackAffinityGain: Int = 3

    /// Standing penalty for leaving the day's central scenario decision unsigned
    static var unsignedScenarioStandingPenalty: Int = -4

    /// Patron favor penalty for ducking the central decision
    /// (tuned 2026-07: -2 → -1 so passive collapse lands ~turn 15-20, not 12)
    static var unsignedScenarioPatronFavorPenalty: Int = -1

    /// Base stat penalty for ignoring a critical-urgency desk document
    static var criticalDocNeglectPenalty: Int = -8

    /// Additional standing hit for ignoring a critical document
    static var criticalDocStandingPenalty: Int = -5

    /// Base stat penalty for ignoring an urgent document
    static var urgentDocNeglectPenalty: Int = -5

    /// Additional standing hit for ignoring an urgent document
    static var urgentDocStandingPenalty: Int = -2

    /// Base stat penalty for ignoring a priority document
    static var priorityDocNeglectPenalty: Int = -3

    /// Multiplier scaling a neglected economic document's penalty into treasury units
    /// (the classic loop, whose balance windows were measured with it)
    static var docPenaltyToTreasuryMultiplier: Int = 10

    /// The same multiplier in the new loop. Its treasury opens at 55, runs
    /// 0–100 and earns 2–3 a night, so ×10 (30, 50 or 80 for one paper)
    /// emptied it by turn 2 when a single economic paper went unanswered.
    /// ×2 costs 6, 10 or 16: about what a reward move costs.
    static var todayDocPenaltyToTreasuryMultiplier: Int = 2

    /// Extra standing hit when a neglected document is crisis-category
    static var crisisDocNeglectStandingPenalty: Int = -3

    // MARK: - Show Trials & Prosecution (ShowTrialService, ProsecutionPipelineService)

    /// Multiplier converting each trial charge's severity into pipeline evidence level
    static var trialChargeEvidenceMultiplier: Int = 5

    /// Turns the confession-extraction phase lasts before advancing to public trial
    static var confessionExtractionPhaseTurns: Int = 2

    /// Base percent chance a defendant resists confessing before modifiers
    static var confessionBaseResistance: Int = 30

    /// Divisor scaling loyalty's contribution to confession resistance
    static var loyaltyResistanceDivisor: Int = 3

    /// Divisor scaling low paranoia's contribution to confession resistance
    static var paranoiaResistanceDivisor: Int = 4

    /// Competence threshold above which a defendant rationally gives up resistance
    static var competentSurrenderThreshold: Int = 70

    /// Resistance reduction applied to highly competent defendants (subtracted)
    static var competentResistancePenalty: Int = 10

    /// Ruthlessness threshold above which a defendant self-servingly cooperates
    static var ruthlessCooperationThreshold: Int = 60

    /// Resistance reduction applied to highly ruthless defendants (subtracted)
    static var ruthlessResistancePenalty: Int = 15

    /// Floor on confession-resistance chance
    static var resistanceMin: Int = 10

    /// Cap on confession-resistance chance
    static var resistanceMax: Int = 90

    /// Roll margin required for the defendant to implicate others
    static var implicateOthersMarginThreshold: Int = 40

    /// Ruthlessness required for the defendant to implicate others
    static var implicateOthersRuthlessThreshold: Int = 50

    /// Roll margin threshold for a clean scripted confession
    static var scriptedConfessionMargin: Int = 20

    /// Percent chance a 10-year-imprisoned character later returns (revenge loop)
    static var imprisonedReturnProbability: Int = 20

    /// Percent chance an exiled character later returns
    static var exiledReturnProbability: Int = 30

    /// Number of position ranks a demoted defendant loses
    static var demotionRankDrop: Int = 2

    /// Divisor converting trial intimidation score into elite-loyalty gain
    static var intimidationToEliteLoyaltyDivisor: Int = 10

    /// Popular-support penalty when a defiant defendant becomes a martyr
    static var martyrPopularSupportPenalty: Int = -5

    /// Per-rank multiplier turning defendant position into international-standing damage
    static var condemnationPerPositionRank: Int = 2

    /// Charge severity that counts as capital-grade for international condemnation
    static var severeChargeSeverityThreshold: Int = 8

    /// Extra condemnation per capital-grade charge
    static var severeChargeCondemnationBonus: Int = 3

    /// Cap on international-standing loss from a single show trial
    static var maxInternationalCondemnation: Int = 20

    /// Intimidation score for an execution sentence
    static var executionIntimidationScore: Int = 30

    /// Evidence-level boost when the player escalates a running prosecution
    static var prosecutionEscalationEvidenceBonus: Int = 20

    /// Turns a pre-trial prosecution can stall before being pruned
    /// (deliberately matched to SecurityActionService's maxDetentionTurns = 12)
    static var prosecutionStallTurns: Int = 12

    /// Assumed evidence level when synthesizing an unregistered show-trial record
    static var unregisteredTrialDefaultEvidence: Int = 50

    // MARK: - Dynamic Events (DynamicEventTriggerService)

    /// Divisor converting rival threat into extra per-turn rival action chance
    static var rivalThreatChanceDivisor: Double = 400.0

    /// Standing below which the player is vulnerable to extra rival action chance
    static var rivalLowStandingThreshold: Int = 30

    /// Rival action chance bonus when standing is low
    static var rivalLowStandingBonus: Double = 0.10

    /// Patron favor below which rival action chance gets a bonus
    static var rivalLowPatronFavorThreshold: Int = 40

    /// Rival action chance bonus when patron favor is low
    static var rivalLowPatronFavorBonus: Double = 0.08

    /// Divisor scaling rival ambition into extra action chance
    static var rivalAmbitionChanceDivisor: Double = 800.0

    /// Divisor scaling rival paranoia into reduced action chance
    static var rivalParanoiaChanceDivisor: Double = 500.0

    /// Rival threat above which rival events escalate to full attacks
    static var rivalAttackThreatThreshold: Int = 70

    /// Rival threat above which rival events are schemes instead of probes
    static var rivalSchemeThreatThreshold: Int = 50

    /// Minimum NPC disposition to count as an ally for ally events
    /// (CharacterAgencyService uses 60 via allyDispositionThreshold — values differ, kept separate)
    static var allyEventDispositionThreshold: Int = 65

    /// Disposition offset in the ally-event chance formula ((disposition - offset) / divisor + base)
    static var allyEventDispositionOffset: Int = 60

    /// Divisor in the ally-event chance formula
    static var allyEventChanceDivisor: Double = 200.0

    /// Base ally-event chance per ally per turn
    static var allyEventChanceBase: Double = 0.05

    /// Disposition above which an ally event upgrades from favor request to intelligence
    /// (CharacterAgencyService uses 75 via allyIntelDispositionThreshold — values differ, kept separate)
    static var allyIntelUpgradeDispositionThreshold: Int = 80

    /// Minimum turns since a decision before its consequence callback can fire
    static var callbackWindowMinTurns: Int = 2

    /// Maximum turns since a decision during which its callback can fire
    static var callbackWindowMaxTurns: Int = 10

    /// Base consequence-callback probability
    static var callbackChanceBase: Double = 0.05

    /// Callback probability growth per turn elapsed since the decision
    static var callbackChancePerTurnGrowth: Double = 0.08

    /// Stability below which an urgent stability-crisis interruption can fire
    static var stabilityCrisisInterruptThreshold: Int = 25

    /// Per-turn chance of the stability-crisis interruption
    static var stabilityCrisisInterruptChance: Double = 0.35

    /// Food supply below which a food-crisis interruption can fire
    static var foodCrisisInterruptThreshold: Int = 25

    /// Per-turn chance of the food-crisis interruption
    static var foodCrisisInterruptChance: Double = 0.35

    /// Military loyalty below which a military-discontent interruption can fire
    static var militaryCrisisInterruptThreshold: Int = 25

    /// Per-turn chance of the military-discontent interruption
    static var militaryCrisisInterruptChance: Double = 0.30

    /// Minimum network stat required to receive network-intel leak events
    static var networkIntelMinNetwork: Int = 30

    /// Quiet-turn probability added per consecutive event turn (streak throttle)
    static var quietChancePerConsecutiveEventTurn: Double = 0.15

    /// Stability below which the per-turn dynamic-event cap rises from 2 to 3
    static var crisisEventCapStabilityThreshold: Int = 25

    /// Rival threat above which the per-turn dynamic-event cap rises from 2 to 3
    static var crisisEventCapRivalThreatThreshold: Int = 85

    /// Per-turn chance of an NPC-initiated purge/accusation event
    static var npcPurgeInitiationChance: Double = 0.03

    /// World tension above which the urgent diplomatic-crisis event triggers
    static var worldTensionCrisisThreshold: Int = 70

    // MARK: - Patron & Rival Event Generation (EventGenerationService)

    /// Base per-check probability a patron directive event fires during a stability crisis
    static var patronDirectiveBaseChance: Double = 0.20

    /// Divisor converting the patron-favor deficit into extra warning-event probability
    static var patronWarningChanceDivisor: Double = 100.0

    /// Divisor converting rival threat into extra confrontation-event probability
    static var rivalConfrontationThreatDivisor: Double = 200.0

    /// Divisor converting rival threat above the high tier into extra plot-event probability
    static var rivalPlotThreatDivisor: Double = 100.0

    /// Patron favor penalty for stalling on an urgent summons
    static var summonsStallFavorPenalty: Int = -10

    /// Patron favor penalty for dismissing a patron warning
    static var dismissWarningFavorPenalty: Int = -5

    /// Patron favor reward for asking the patron's assessment after a warning
    static var seekGuidanceFavorGain: Int = 3

    /// Patron favor reward for accepting a crisis directive with determination
    static var acceptDirectiveFavorGain: Int = 5

    /// Standing discount for accepting a patron opportunity cautiously (subtracted)
    static var cautiousAcceptStandingDiscount: Int = 2

    /// Patron favor penalty for deferring a patron opportunity
    static var deferOpportunityFavorPenalty: Int = -3

    /// Quiet threat reduction for gathering intelligence on the rival
    static var gatherIntelThreatReduction: Int = -3

    /// Elite loyalty penalty for declining an ally's request
    static var declineAllyLoyaltyPenalty: Int = -5

    /// Elite loyalty reward for seeking allies in response to a rival plot
    static var seekAlliesLoyaltyGain: Int = 5

    // MARK: - International Relations (InternationalEventService)

    /// Stability below which foreign powers react to national weakness
    static var weaknessStabilityThreshold: Int = 30

    /// Stability floor below which world tension gains a flat penalty per turn
    static var tensionWeaknessStabilityThreshold: Int = 30

    /// Per-turn world-tension penalty while stability is under the weakness threshold
    /// (tuned 2026-07: 5 → 3 — low stability shouldn't force nuclear war inside ~13 turns)
    static var weaknessTensionPenalty: Int = 3

    /// World-tension points per hostile nuclear-armed country
    /// (tuned 2026-07: 3 → 2 — nuclear pressure builds late-game, not mid-game)
    static var nuclearTensionMultiplier: Int = 2

    /// Divisor that halves the computed world-tension increase before applying
    static var worldTensionDampingDivisor: Int = 2

    /// Maximum hostile countries for natural world-tension de-escalation
    /// (tuned 2026-07: 3 → 4 — with 3+ hostiles there was NO path down, ever)
    static var deescalationHostileMax: Int = 4

    /// Stability floor for natural world-tension de-escalation
    /// (tuned 2026-07: 60 → 50 — de-escalation reachable for a merely-stable state)
    static var deescalationStabilityFloor: Int = 30

    /// "Stand Firm" in a superpower confrontation raises world tension at
    /// most to this level (the nuclear-war loss fires at 95).
    static var standFirmTensionCeiling: Int = 90

    /// World tension never eases below this on its own — the standing-rivalry floor.
    static var worldTensionNaturalFloor: Int = 20

    /// Diplomatic tension above which a country counts as hostile for world tension
    static var hostileTensionThreshold: Int = 60

    /// Diplomatic tension a foreign country relaxes back toward each turn
    /// while our stability is at or above weaknessStabilityThreshold.
    static var diplomaticTensionRestingLevel: Int = 40

    /// Per-turn relaxation of a country's diplomatic tension above the resting level.
    static var diplomaticTensionDecayPerTurn: Int = 1

    /// Trade volume above which commerce pulls a relationship warmer each turn
    /// (InternationalEventService.processRelationshipChanges, the one drift pass)…
    static var tradeTiesWarmingVolume: Int = 50

    /// …up to this relationship.
    static var tradeTiesWarmingCeiling: Int = 80

    /// Trade volume below which a capitalist power drifts colder each turn…
    static var tradeTiesColdVolume: Int = 10

    /// …down to this relationship.
    static var tradeTiesColdFloor: Int = -60

    /// Share of an international crisis response's tension change that lands
    /// on the country that raised the crisis (its diplomaticTension); the
    /// remainder moves world tension. The crisis triggers read the country's
    /// own tension, so this is what lets negotiating actually end a crisis.
    static var crisisResponseCountryTensionShare: Double = 0.75

    /// Relationship points a country moves per point of its own tension
    /// change from a crisis response (opposite sign: calming warms relations).
    static var crisisResponseRelationshipPerTension: Double = 0.5

    /// Divisor converting enemy espionageActivity into secret-theft chance per turn
    static var enemyEspionageDiscoveryDivisor: Int = 3

    /// Divisor converting counterintelligence into agent-compromise chance per turn
    static var counterIntelCompromiseDivisor: Int = 4

    /// Intelligence-asset loss when our spy network is compromised (subtracted)
    static var agentCompromiseAssetLoss: Int = 10

    /// Die size for the proxy-war opportunity roll (1 in N per turn)
    static var proxyWarOpportunityDieSize: Int = 20

    /// Divisor turning diplomatic tension into per-turn diplomatic-crisis chance
    static var diplomaticCrisisChanceDivisor: Int = 4

    /// Treasury cost of the sendAid diplomatic action
    static var sendAidTreasuryCost: Int = -20

    /// Base trade-negotiation success chance (%)
    static var tradeNegotiationBaseChance: Int = 60

    /// Divisor applying relationship score to trade-negotiation success
    static var tradeNegotiationRelationshipDivisor: Int = 2

    /// Tension spike from issuing a military threat
    static var militaryThreatTensionIncrease: Int = 25

    /// Reputation damage when a sabotage operation is exposed
    static var sabotageExposureReputationPenalty: Int = -20

    /// Base treaty acceptance percentage before modifiers
    static var treatyBaseAcceptanceChance: Int = 50

    /// Duration in turns of all non-defense treaties
    static var treatyDurationTurns: Int = 40

    /// Divisor converting tension into per-turn international-crisis-event chance
    static var crisisEventChanceDivisor: Int = 3

    /// Divisor turning a socialist ally's relationship deficit into strain-event chance
    static var allyDefectionRiskDivisor: Int = 3

    /// Per-turn percent chance of a severity-5 superpower confrontation when tensions peak
    static var superpowerConfrontationChance: Int = 10

    /// Per-turn percent chance each senior Foreign Affairs NPC takes a diplomatic action
    static var npcDiplomatActionChance: Int = 30

    /// Percent chance an NPC-run espionage operation is discovered
    static var npcEspionageDiscoveryChance: Int = 20

    // MARK: - World Simulation (WorldSimulationService)

    /// Range of random world events that can fire per turn
    static var worldEventCountRange: ClosedRange<Int> = 1...3

    /// Relationship below which a country becomes eligible for military events
    static var hostileMilitaryEventThreshold: Int = -20

    /// Border-incident probability multiplier when relationship < -30
    static var borderIncidentHostileMultiplier: Double = 2.0

    /// Player stability below which foreign revolutions/coups are 1.5x more likely
    static var worldUnrestStabilityThreshold: Int = 40

    /// Treasury below which foreign economic crises are 1.3x more likely
    static var economicCrisisTreasuryThreshold: Int = 30

    /// Treaty-proposal probability multiplier for positive-relation countries
    static var treatyProposalFriendlyMultiplier: Double = 1.5

    /// Lookback window in turns for past events to influence event chains
    static var eventChainLookbackTurns: Int = 3

    /// Relationship damage inflicted by a border incident
    static var borderIncidentRelationshipPenalty: Int = -10

    /// Diplomatic/military tension gained from a border incident
    static var borderIncidentTensionGain: Int = 15

    /// Treasury hit when a socialist-bloc partner suffers an economic crisis
    static var allyCrisisTreasuryPenalty: Int = -3

    /// Relationship gain when a country makes a treaty proposal
    static var treatyProposalRelationshipGain: Int = 5

    /// Player stability loss when a foreign revolution or coup occurs
    static var foreignUpheavalStabilityPenalty: Int = -5

    /// Chance a border incident cascades into an arms buildup the same turn
    static var borderIncidentCascadeChance: Double = 0.18

    /// Economic power below which a neighbor is vulnerable to revolution contagion
    static var revolutionSpreadEconomicPowerMax: Int = 40

    /// Diplomatic tension above which a neighbor is vulnerable to revolution contagion
    static var revolutionSpreadTensionMin: Int = 50

    /// Per-vulnerable-country chance a revolution spreads to a neighbor
    static var revolutionSpreadChance: Double = 0.20

    /// Chance a foreign coup cascades into a purge in that country
    static var coupPurgeCascadeChance: Double = 0.22

    /// Relationship a country must exceed before it can offer a trade agreement
    static var tradeProposalRelationshipMin: Int = 30

    /// Economic compatibility a country must reach before offering a trade agreement
    static var tradeProposalCompatibilityMin: Int = 2

    /// Per-turn chance an eligible friendly country proposes a trade agreement
    static var tradeProposalChance: Double = 0.05

    /// Per-turn chance a hostile powerful country imposes trade disruption
    static var hostileTradeDisruptionChance: Double = 0.08

    /// Divisor turning a hostile power's economicPower into the one-off
    /// treasury loss of a trade disruption (80 → 4).
    static var tradeDisruptionTreasuryDivisor: Int = 20

    /// Trade volume a hostile power's trade disruption strips from our commerce with it.
    static var tradeDisruptionVolumeLoss: Int = 10

    // MARK: - Trade (TradeService)

    /// Relationship below which a partner's trade agreements are suspended
    /// (commodity flows and income stop until relations recover).
    static var tradeSuspendRelationshipBelow: Int = -50

    /// Diplomatic tension at or above which trade with a partner is suspended.
    static var tradeSuspendTensionAtOrAbove: Int = 85

    /// Relationship a suspended partner must climb back to before trade resumes
    /// (hysteresis, so agreements don't flicker at the threshold).
    static var tradeResumeRelationshipAtOrAbove: Int = -40

    /// Diplomatic tension a suspended partner must fall below before trade resumes.
    static var tradeResumeTensionBelow: Int = 75

    /// Relationship a partner must hold for an expiring trade pact to be
    /// renewed for another term (below it the pact lapses).
    static var tradeRenewalRelationshipMin: Int = 20

    /// Trade volume added when a trade agreement is signed.
    static var tradeAgreementVolumeGain: Int = 15

    /// Relationship gain when we accept a partner's trade proposal.
    static var tradeAcceptRelationshipGain: Int = 5

    /// Relationship loss when we decline a partner's trade proposal.
    static var tradeDeclineRelationshipLoss: Int = -2

    /// Divisor turning trade volume into a treaty trade agreement's per-turn
    /// treasury income (15 volume → 1, 20+ → the cap).
    static var tradeIncomeVolumeDivisor: Int = 10

    /// Ceiling on one treaty trade agreement's per-turn treasury income — the
    /// old flat treaty stipend. (Probed at 4: with every friendly proposal
    /// accepted, greedy's treasury sat at 76–83 by turn 60.)
    static var tradeIncomePerAgreementCap: Int = 2

    /// Scale converting a country's economicReformTendency into per-turn reform probability
    static var foreignReformChanceScale: Double = 0.1

    // MARK: - Regional Secession (RegionSecessionService)

    /// Instability score at which a region escalates to rebellion status
    static var regionRebellionInstabilityThreshold: Int = 80

    /// Instability score at which a region enters crisis status
    static var regionCrisisInstabilityThreshold: Int = 60

    /// Instability score at which a region enters unrest status
    static var regionUnrestInstabilityThreshold: Int = 40

    /// Minimum turns under martial law before it lifts (once secession
    /// progress is gone) — RegionSecessionService.
    static var martialLawMinTurns: Int = 6

    /// Turns a region must spend in its current status before it can recover
    /// one step when conditions improve (RegionSecessionService).
    static var regionRecoveryMinTurns: Int = 3

    /// Divisor weighting autonomy desire into regional instability
    static var autonomyDesireInstabilityDivisor: Int = 2

    /// Divisor weighting low party control / popular loyalty into instability
    static var controlLoyaltyInstabilityDivisor: Int = 3

    /// Divisor for how much military presence suppresses regional instability
    static var militaryPresenceInstabilityDivisor: Int = 4

    /// National stability below which every region gains bonus instability
    static var nationalCrisisStabilityThreshold: Int = 30

    /// Instability added to every region when national stability is critical
    /// (tuned 2026-07: 20 → 12 — halves the gain of the national↔regional feedback loop)
    static var nationalCrisisInstabilityPenalty: Int = 12

    /// Instability added per historical grievance a region carries
    static var grievanceInstabilityWeight: Int = 3

    /// Number of crisis-or-worse regions that triggers a national stability drain
    /// (Raised 3 → 4 in the 2026-10 rebalance: three regions start in crisis
    /// by design — the restive periphery — so "widespread" must mean the
    /// crisis has spread beyond them, or the drain ran from turn 2 forever.)
    static var widespreadCrisisRegionCount: Int = 4

    /// Per-turn national stability drain while 3+ regions are in crisis
    /// (tuned 2026-07: -5 → -3 — the regional→national spiral was unrecoverable)
    static var widespreadCrisisStabilityDrain: Int = -3

    /// Autonomy-desire contagion per turn to susceptible regions while 2+ regions rebel
    static var rebellionContagionAutonomyGain: Int = 5

    /// Multiplier amplifying secession-cascade effects on culturally distinct regions
    static var distinctCultureCascadeMultiplier: Double = 1.5

    /// Base secession-progress jump applied to other regions after a secession
    static var secessionCascadeProgressGain: Double = 5.0

    /// Total lost economic contribution that triggers economic-collapse game over
    static var secessionEconomicCollapseThreshold: Int = 40

    /// One-time stability shock each time an additional region secedes past the first
    static var newSecessionStabilityShock: Int = -12

    /// Recurring per-turn stability drain while 2+ regions remain seceded
    static var ongoingFragmentationStabilityDrain: Int = -3

    /// Per-region cooldown in turns between regional crisis events
    static var regionalEventCooldownTurns: Int = 3

    /// Cap on per-region event chance percentage
    static var regionalEventChanceCap: Int = 60

    /// What each regional crisis response does to the region that raised it,
    /// on top of any service call it makes (martial law, concessions) —
    /// RegionSecessionService.applyCrisisResponse. Keyed by
    /// RegionalCrisisResponse.rawValue; "infiltrateFailed" is the backfire.
    static var regionalResponseShifts: [String: RegionShift] = [
        "strikeTalks": RegionShift(partyControl: -3, popularLoyalty: 5),
        "strikeSuppress": RegionShift(autonomyDesire: 3, partyControl: 8, popularLoyalty: -8, militaryPresence: 5),
        "strikeConcede": RegionShift(),                     // economic-investment concession
        "disperse": RegionShift(autonomyDesire: 5, partyControl: 5, popularLoyalty: -10, militaryPresence: 5),
        "dialogue": RegionShift(autonomyDesire: -3, partyControl: 2, popularLoyalty: 5),
        "wait": RegionShift(autonomyDesire: 3, partyControl: -3),
        "martialLaw": RegionShift(secessionProgress: -10),  // plus Region.imposeMartialLaw
        "autonomyTalks": RegionShift(secessionProgress: -15), // plus the cultural-autonomy concession
        "infiltrate": RegionShift(autonomyDesire: -5, secessionProgress: -20, partyControl: 5),
        "infiltrateFailed": RegionShift(secessionProgress: 10, popularLoyalty: -10),
        "investigate": RegionShift(partyControl: 4, popularLoyalty: 2),
        "crackdown": RegionShift(autonomyDesire: 4, partyControl: 8, popularLoyalty: -8, militaryPresence: 5),
        "contain": RegionShift(autonomyDesire: 2, partyControl: -2),
    ]

    /// Base chance (%) that infiltrating a separatist movement's leadership
    /// succeeds; each point of the region's party control adds a quarter point.
    static var infiltrationBaseSuccessChance: Int = 50

    // MARK: - NPC Visibility Tiers (shared: NPCWorldActionService, NPCLifeEventsService)

    /// Network stat required to see rumor-level NPC events
    static var networkVisibilityRumorThreshold: Int = 30

    /// Network stat required to see intel-level NPC events
    static var networkVisibilityIntelThreshold: Int = 50

    /// Network stat required to see secret-level NPC events
    static var networkVisibilitySecretThreshold: Int = 70

    // MARK: - NPC World Actions (NPCWorldActionService)

    /// Early-game turns during which no NPC world actions fire
    static var worldActionsStartTurn: Int = 2

    /// Hard cap on visible NPC world-action events per turn
    static var maxWorldActionEventsPerTurn: Int = 4

    /// Minimum NPC-vs-NPC grudge level for a grudge attack
    /// (deliberately lower than npcHighGrudgeThreshold = 60, which is NPC-vs-player)
    static var grudgeAttackMinGrudge: Int = 40

    /// Disposition must be below this for a grudge relationship to produce an attack
    static var grudgeAttackMaxDisposition: Int = -10

    /// Per-turn percent chance a grudge-driven NPC attack fires
    static var grudgeAttackChancePercent: Int = 12

    /// Per-turn percent chance of an alliance formation/betrayal event check
    static var allianceEventChancePercent: Int = 8

    /// Alliances below this strength are eligible for betrayal
    static var weakAllianceBetrayalThreshold: Int = 40

    /// Averaging divisor converting ambition + disloyalty into betrayal probability
    static var betrayalChanceDivisor: Int = 2

    /// Per-turn percent chance of a position-competition event
    static var positionCompetitionChancePercent: Int = 10

    /// Minimum position index to count as a promotion-competition participant
    static var competitionMinPositionIndex: Int = 3

    /// Per-turn percent chance of a faction-maneuvering event
    static var factionManeuverChancePercent: Int = 8

    /// Minimum faction power to participate in maneuvering events
    static var factionManeuverMinPower: Int = 20

    /// Per-turn percent chance of a patron/protégé patronage event
    static var patronageEventChancePercent: Int = 7

    /// Per-turn percent chance of a private-meeting (alliance signal) event
    static var privateMeetingChancePercent: Int = 10

    /// Stability below which policy criticism becomes more likely
    static var policyCriticismStabilityThreshold: Int = 50

    /// Policy-criticism percent chance during instability
    static var policyCriticismCrisisChance: Int = 15

    /// Policy-criticism percent chance normally
    static var policyCriticismBaseChance: Int = 8

    /// Disposition below which an NPC may publicly criticize the player's policy
    static var criticDispositionThreshold: Int = 40

    /// Corruption personality above which an NPC can generate production scandals
    static var corruptionSuspectThreshold: Int = 40

    // MARK: - NPC Life Events (NPCLifeEventsService)

    /// Early-game grace period: no NPC life events at or before this turn
    static var lifeEventsGracePeriodTurns: Int = 3

    /// Maximum visible NPC life events shown to the player per turn
    static var maxVisibleLifeEventsPerTurn: Int = 2

    /// Paranoia above which an NPC gains health-crisis risk (also gates breakdowns)
    static var paranoidHealthRiskThreshold: Int = 60

    /// Health-crisis chance added when NPC is under investigation
    static var healthCrisisInvestigationChanceBonus: Int = 4

    /// Percent of health-crisis events that are a fatal heart attack
    static var healthCrisisFatalPercent: Int = 8

    /// Upper bound of the serious-illness band within health events
    static var healthCrisisSeriousIllnessPercent: Int = 35

    /// Corruption personality above which scandal chance gets the big bonus
    static var highCorruptionScandalThreshold: Int = 70

    /// Scandal chance bonus for high-corruption NPCs
    static var highCorruptionScandalBonus: Int = 4

    /// Cap on scandal chance contributed by hostile NPCs
    static var scandalEnemyChanceCap: Int = 3

    /// Nervous-breakdown chance bonus for paranoid NPCs under investigation
    static var breakdownInvestigationParanoidBonus: Int = 6

    /// Critical NPC-needs threshold (security + stability both below) for breakdown risk
    static var criticalNeedsBreakdownThreshold: Int = 25

    /// Disposition penalty an NPC suffers after a nervous breakdown
    static var breakdownDispositionPenalty: Int = -15

    /// Base per-turn defection chance (%) for a disillusioned NPC
    static var defectionBaseChance: Int = 1

    /// Suspicion above which a foreign agent gets a large defection-chance bonus
    static var foreignAgentFleeSuspicionThreshold: Int = 60

    /// Defection-chance bonus for a highly suspected foreign agent
    static var foreignAgentFleeChanceBonus: Int = 8

    /// Percent chance a defection attempt succeeds versus arrest at the border
    static var defectionSuccessPercent: Int = 40

    /// Per-turn percent chance of a positive NPC windfall event
    static var positiveWindfallChancePercent: Int = 2

    /// Per-turn percent chance an elderly NPC dies of natural causes
    static var elderlyNaturalDeathChancePercent: Int = 1

    /// Return-probability range assigned to detained/imprisoned NPCs
    static var imprisonedReturnProbabilityRange: ClosedRange<Int> = 15...40

    // MARK: - Ambient Activity (AmbientActivityService)

    /// Power-need below which an NPC weights political maneuvering into ambient behavior
    static var npcLowPowerNeedThreshold: Int = 40

    /// Recognition-need below which an NPC weights socializing for visibility
    static var npcLowRecognitionNeedThreshold: Int = 40

    /// Disposition at or above which an NPC's maneuvering leaks as a hint
    static var maneuveringHintDispositionThreshold: Int = 40

    /// Observer disposition required for the player to see hinted ambient activities
    static var hintedActivityVisibilityDisposition: Int = 50

    /// Observer disposition required for the player to see fully hidden activities
    static var hiddenActivityVisibilityDisposition: Int = 80

    // MARK: - Goal-Driven Agency (GoalDrivenAgencyService)

    /// Size of the recent-goal-type window blocking repeated goal event flavors
    static var goalVarietyWindowSize: Int = 5

    /// Position index at or above which event/goal position filtering is disabled
    static var positionFilterExemptIndex: Int = 7

    /// Divisor converting excess grudge into risk-override action probability
    static var grudgeOverrideDivisor: Double = 100.0

    /// Divisor converting excess aggression into forced-action probability
    static var aggressionOverrideDivisor: Double = 150.0

    /// Divisor converting low fear into bonus bold-action chance
    static var lowFearBoldnessDivisor: Double = 200.0

    /// Minimum NPC disposition before they approach seeking promotion sponsorship
    static var promotionApproachDispositionMin: Int = 50

    /// Minimum effective goal priority before an NPC power grab surfaces as an event
    static var powerGrabPriorityMin: Int = 60

    /// Minimum disposition before an NPC shares their rival-destruction plot
    static var plotShareDispositionMin: Int = 40

    /// Position levels above the player an NPC can be and still share plots/requests
    static var npcApproachLevelGap: Int = 2

    /// Percent chance the player discovers an NPC's wealth-accumulation corruption
    static var corruptionDiscoveryChancePercent: Int = 30

    /// Stability must be below this for an NPC to call for a purge campaign
    static var purgeInitiationStabilityMax: Int = 50

    /// Foreign agents recruit the player only when patron favor is below this
    static var spyRecruitmentPatronFavorMax: Int = 40

    /// Minimum disposition before a foreign-agent NPC asks the player for an alibi
    static var coverRequestDispositionMin: Int = 60

    /// Minimum effective goal priority for an NPC to seek the player as protector
    static var protectorSearchPriorityMin: Int = 70

    /// Diplomatic tension that qualifies a country as a crisis worth a defusal event
    static var crisisDiplomaticTensionMin: Int = 60

    /// Corruption personality above which an official is a valid investigation target
    static var investigableCorruptionMin: Int = 60

    /// Minimum faction power to be targeted by an NPC-proposed purge campaign
    static var purgeTargetFactionPowerMin: Int = 30

    /// Percent chance a counter-intelligence hunt fingers a real spy vs an innocent
    static var spyHuntRealSpyChancePercent: Int = 50

    /// Percent chance a production official meets quotas normally
    static var quotaSuccessChancePercent: Int = 70

    /// Percent chance a frustrated production official meets quotas
    static var quotaFrustratedSuccessChancePercent: Int = 40

    /// Percent chance an exceed-quota goal produces a pacesetter achievement event
    static var pacesetterSuccessChancePercent: Int = 45

    /// Industrial output below which resource-allocation requests escalate to urgent
    static var lowIndustrialOutputUrgencyThreshold: Int = 40

    // MARK: - Factions (FactionService)

    /// Floor on shield damage multipliers — shielded players always take at least 10% damage
    /// (shared by corruption and ideological shields)
    static var shieldMinDamageMultiplier: Double = 0.1

    /// Divisor converting economic-bonus ability magnitude into a flat policy bonus
    static var economicBonusMagnitudeDivisor: Int = 4

    /// Divisor converting network-bonus ability magnitude into a network-action bonus
    static var networkBonusMagnitudeDivisor: Int = 5

    /// Divisor converting faction vulnerability penalty magnitude into stat damage
    static var vulnerabilityDamageDivisor: Int = 4

    /// One-time starting-disposition bonus for NPCs in the player's own faction
    static var sameFactionStartingDispositionBonus: Int = 15

    /// One-time starting-disposition penalty for NPCs in opposed factions (subtracted)
    static var opposingFactionStartingDispositionPenalty: Int = 10

    // MARK: - Policy (PolicyService)

    /// Minimum position index (Standing Committee membership) to change institutional policies
    static var institutionalChangeMinPosition: Int = 7

    /// Fallback vote in-favor count when no Standing Committee exists
    static var fallbackVoteInFavor: Int = 4

    /// Fallback vote against count when no Standing Committee exists
    static var fallbackVoteAgainst: Int = 3

    /// Vote support bonus when the voter's faction benefits from the policy
    static var voteFactionBeneficiaryBonus: Int = 30

    /// Vote support penalty when the voter's faction loses from the policy (subtracted)
    static var voteFactionLoserPenalty: Int = 30

    /// Support bonus loyal-dominant members give when the player is General Secretary
    static var voteLoyalToGSBonus: Int = 20

    /// Support bonus ambitious-dominant members give to extreme policy options
    static var voteAmbitiousExtremeBonus: Int = 10

    /// Support penalty paranoid-dominant members apply to extreme options (subtracted)
    static var voteParanoidExtremePenalty: Int = 20

    /// Random noise range added to each member's vote-support score
    static var voteRandomNoiseRange: ClosedRange<Int> = -10...10

    /// Support score above which a member votes in favor
    static var voteInFavorThreshold: Int = 15

    /// Support score below which a member votes against
    static var voteAgainstThreshold: Int = -15

    /// Old Guard faction power gain from the GS-appointment succession policy
    static var gsAppointmentOldGuardPowerGain: Int = 5

    /// Stability penalty from the market-reforms + price-controls contradiction
    static var policyContradictionStabilityPenalty: Int = -3

    /// GDP index (and treasury) bonus from the market-reforms + open-trade synergy
    static var marketReformSynergyGdpBonus: Int = 2

    /// Stability penalty when expanded surveillance coexists with an independent press
    static var surveillancePressContradictionPenalty: Int = -5

    /// Severity multiplier on delayed consequences when the policy was decreed
    static var decreeConsequenceSeverityMultiplier: Double = 1.5

    /// Turn-delay range before faction-backlash consequences trigger
    static var factionBacklashDelayRange: ClosedRange<Int> = 2...6

    /// Multiplier converting delayedConsequenceSeverity rating into severity points
    static var backlashSeverityScale: Int = 20

    /// Base severity of the elite-resentment consequence for decree bypass
    static var decreeEliteResentmentSeverity: Int = 30

    /// Severity of the international-pressure consequence from extreme policies
    static var extremePolicyInternationalSeverity: Int = 25

    /// Extra power-consolidation cost added to change a policy by decree
    static var decreeExtraPowerCost: Int = 20

    // MARK: - Emergency Decrees (EmergencyDecreeService)

    /// Chairman decree charges consumed per emergency decree application
    static var emergencyDecreeChargeCost: Int = 1

    // MARK: - Document Queue (DocumentQueueService)

    /// Base per-turn probability that the first new desk document is generated
    static var documentBaseChance: Double = 0.7

    /// Hard cap on active desk documents before generation stops
    static var documentQueueMaxSize: Int = 12

    /// How many queued documents are shown on the desk at once
    static var documentsVisibleOnDesk: Int = 5

    /// Stability below which an extra document per turn becomes possible
    static var lowStabilityExtraDocThreshold: Int = 40

    /// Chance of the extra low-stability document per turn
    static var lowStabilityExtraDocChance: Double = 0.5

    /// Chance of an extra document per turn while an active_crisis flag is set
    static var activeCrisisExtraDocChance: Double = 0.6

    /// Unconditional chance of another document each turn (GS paperwork load)
    static var generalSecretaryExtraDocChance: Double = 0.4

    /// Cap on brand-new randomly generated documents per turn
    static var maxNewDocsPerTurn: Int = 3

    /// Stability below which crisis/security document weights jump
    static var crisisDocStabilityThreshold: Int = 30

    /// Treasury below which economic-document weight rises
    static var lowTreasuryDocThreshold: Int = 40

    /// Baseline world-tension index before modifiers
    /// (mirrors SituationMapView.calculateWorldTension() — must stay in sync)
    static var worldTensionBase: Int = 30

    /// World-tension points added per hostile or at-war foreign country
    static var worldTensionPerHostileCountry: Int = 8

    /// World-tension points added per recent critical/major world event
    static var worldTensionPerActiveCrisis: Int = 5

    /// Flat world-tension bump when stability is below 40
    static var worldTensionLowStabilityBonus: Int = 10

    /// World-tension threshold that force-injects a diplomatic crisis document
    static var tensionCrisisDocThreshold: Int = 70

    /// Cooldown window (turns) between forced world-tension crisis documents
    static var worldTensionDocCooldownTurns: Int = 3

    /// Relationship below which a country qualifies to inject a hostile-country document
    static var hostileCrisisRelationshipThreshold: Int = -60

    /// Diplomatic tension above which a country qualifies for the hostile-country document
    static var hostileCrisisTensionThreshold: Int = 70

    /// Trade volume below which a socialist ally counts as collapsed
    static var tradeCollapseVolumeThreshold: Int = 5

    /// Turn delay range before scheduled document consequences fire
    static var consequenceDelayRange: ClosedRange<Int> = 2...5

    /// Minimum summed effect magnitude for a decision to spawn delayed consequences
    static var consequenceMagnitudeFloor: Int = 10

    /// Probability (%) that authorizing an arrest triggers delayed security blowback
    static var arrestBlowbackChancePercent: Int = 30

    /// Disposition-change magnitude at which a character reaction queues a follow-up document
    static var significantReactionThreshold: Int = 15

    // MARK: - Debug Helpers

    /// Reset all values to defaults
    /// NOTE: Covers the original pacing/balance tunables. The extracted-constant
    /// sections (Personal Action Risk & Discovery onward) keep their declared
    /// compile-time literals and are not runtime-reset here.
    static func resetToDefaults() {
        // Event Pacing
        quietTurnChance = 0.20
        earlyGameQuietBonus = 0.15
        crisisQuietPenalty = 0.20
        forceQuietAfterEventTurns = 4

        // Rival Balance
        rivalActionBaseChance = 0.05
        rivalActionMaxChance = 0.35
        rivalEventCooldown = 3
        rivalAggressiveThreshold = 40

        // Patron Balance
        patronWarningThreshold = 35
        patronCriticalThreshold = 20
        patronFavorDecayPerTurn = 2
        patronEventCooldown = 3

        // Stat Effect Caps & Balance
        maxNationalStatChange = 15
        maxPersonalStatChange = 12
        minNoticeableStatChange = 3
        maxTotalPositiveEffects = 25
        maxTotalNegativeEffects = 25
        maxNetImbalance = 10
        minorEffectMin = 3
        minorEffectMax = 6
        moderateEffectMin = 7
        moderateEffectMax = 10
        majorEffectMin = 11
        majorEffectMax = 15

        // Game Over Thresholds
        assassinationRivalThreat = 95
        assassinationNetworkThreshold = 15
        revolutionStabilityThreshold = 5
        revolutionPopularSupportThreshold = 10
        coupMilitaryLoyaltyThreshold = 20
        coupStabilityThreshold = 20
        territorialCollapseRegions = 3

        // Progression
        actionPointsPerTurn = 3
        maxInteractionsPerTurn = 2
        startingPositionIndex = 8

        // NPC Behavior
        npcAmbientActionChance = 0.25
        maxGoalEventsPerTurn = 4
        dispositionDecayPerTurn = 1
        npcGoalActionCooldown = 2
        npcHighGrudgeThreshold = 60
        npcHighAggressionThreshold = 70
        npcHighFearThreshold = 70
        npcLowFearThreshold = 30
        npcCoalitionTrustThreshold = 60

        // Economy
        newspaperChanceAfterMajorEvent = 0.30
        newspaperChanceStaleBonus = 0.15
        maxNewspaperChance = 0.60
    }

    /// Print current configuration for debugging
    static func printCurrentConfig() {
        #if DEBUG
        print("=== Balance Configuration ===")
        print("Event Pacing:")
        print("  quietTurnChance: \(quietTurnChance)")
        print("  earlyGameQuietBonus: \(earlyGameQuietBonus)")
        print("  crisisQuietPenalty: \(crisisQuietPenalty)")
        print("")
        print("Rival Balance:")
        print("  rivalActionBaseChance: \(rivalActionBaseChance)")
        print("  rivalActionMaxChance: \(rivalActionMaxChance)")
        print("  rivalEventCooldown: \(rivalEventCooldown)")
        print("")
        print("Patron Balance:")
        print("  patronWarningThreshold: \(patronWarningThreshold)")
        print("  patronFavorDecayPerTurn: \(patronFavorDecayPerTurn)")
        print("")
        print("Game Over Thresholds:")
        print("  assassinationRivalThreat: \(assassinationRivalThreat)")
        print("  revolutionStabilityThreshold: \(revolutionStabilityThreshold)")
        print("==============================")
        #endif
    }

    // MARK: - Tier D (Party) (PartyActionService)

    /// Disposition hit applied to every living member of a purged faction
    /// (pushes members toward ConspiracyService's aggrieved-recruit thresholds)
    static var purgeFactionMemberDispositionHit: Int = 20

    /// Grudge hit applied to every living member of a purged faction
    /// (grudgeLevel is -100..100, negative = grudge; this is subtracted)
    static var purgeFactionMemberGrudgeHit: Int = 25

    /// Power lost by the faction record when its ranks are purged
    static var purgeFactionPowerHit: Int = 15

    /// Player standing lost with the purged faction (they remember who did this)
    static var purgeFactionStandingHit: Int = 20

    /// Evidence level seeded on the prosecution opened against the purged
    /// faction's worst-disposition member
    static var purgeFactionEvidenceLevel: Int = 40

    /// Minimum personalityCorrupt (0-100) for an official to be eligible as a
    /// discipline-inspection prosecution target
    static var disciplineInspectionCorruptThreshold: Int = 60

    /// Evidence level seeded on the prosecution opened by a successful
    /// discipline inspection
    static var disciplineInspectionEvidenceLevel: Int = 30

    /// Disposition hit on the official targeted by a discipline inspection
    /// (they know who sent the inspectors)
    static var disciplineInspectionTargetDispositionHit: Int = 15

    // MARK: - Tier D (Diplomatic) (DiplomaticActionService)

    /// Divisor applied to a sanctioned country's trade volume for our
    /// per-turn treasury loss (sanctions cut both ways)
    static var sanctionsTradePenaltyDivisor: Int = 10

    /// Minimum per-turn treasury loss per sanctioned country
    static var sanctionsTreasuryPenaltyFloor: Int = 2

    /// Per-turn trade-volume decay inflicted on a sanctioned country
    static var sanctionsTargetTradeDecayPerTurn: Int = 2

    /// Turns of occupation before the withdrawal-decision event fires
    /// (the drain continues past it until the player withdraws)
    static var interventionOccupationTurns: Int = 6

    /// Per-turn treasury drain per active military occupation
    static var occupationTreasuryDrainPerTurn: Int = 4

    /// Per-turn military-loyalty drain per active military occupation
    static var occupationMilitaryLoyaltyDrainPerTurn: Int = 1

    // MARK: - Tier D (Personal) (PersonalActionGenerator, ConspiracyService)

    /// Disposition at or below which a sitting SC member counts as "hostile"
    /// for pack_standing_committee targeting
    static var packCommitteeHostileDispositionMax: Int = -10

    /// Minimum seniority (positionIndex) for a loyalist to be parachuted onto
    /// the Standing Committee by pack_standing_committee
    static var packCommitteeLoyalistMinSeniority: Int = 4

    /// Minimum disposition for a character to qualify as the loyalist
    /// installed by pack_standing_committee
    static var packCommitteeLoyalistMinDisposition: Int = 20

    /// Disposition hit taken by the member ousted via pack_standing_committee
    static var packCommitteeOustedDispositionHit: Int = 20

    /// Grudge deepening for the ousted member (grudgeLevel is -100..100,
    /// negative = grudge; this is subtracted) — feeds ConspiracyService's
    /// aggrieved-candidate pool
    static var packCommitteeOustedGrudgeHit: Int = 30

    /// Disposition gain for the loyalist installed via pack_standing_committee
    static var packCommitteeLoyalistDispositionGain: Int = 10

    /// Gratitude gain for the installed loyalist
    static var packCommitteeLoyalistGratitudeGain: Int = 15

    /// Elite resentment added per constitutional amendment forced through via
    /// modify_constitution (abolish_term_limits uses a flat 25 for its bigger act)
    static var constitutionAmendmentEliteResentment: Int = 10

    /// Turns until the scheduled backlash from a forced constitutional
    /// amendment fires (mirrors StandingCommitteeService.generateLawConsequences)
    static var constitutionAmendmentBacklashDelayTurns: Int = 2

    /// Leak-chance bonus (percentage points) the parallel security directorate
    /// adds to conspiracy exposure rolls — reader of `parallel_security_created`
    static var parallelAgencyConspiracyLeakBonus: Int = 12

    /// Military loyalty drift applied while the parallel security directorate
    /// exists (a rival chain of command corrodes the army's trust)
    static var parallelAgencyMilitaryLoyaltyDrift: Int = -1

    /// The drift above applies every N turns (2 = every other turn)
    static var parallelAgencyDriftIntervalTurns: Int = 2

    // MARK: - Tier D (Military) (MilitaryActionService)

    /// Evidence level seeded into a prosecution opened by a successful
    /// military `investigate_corruption` action (0-100)
    static var militaryCorruptionCaseEvidence: Int = 35

    /// Evidence added to an already-open prosecution when a military
    /// corruption investigation lands on the same target
    static var militaryCorruptionEvidenceBonus: Int = 20

    /// Officers detained when a nationwide military purge campaign succeeds
    static var nationwidePurgeOfficerRemovals: Int = 3

    /// Officers detained when the purge is scoped to a single theater
    static var theaterPurgeOfficerRemovals: Int = 1

    /// Grudge added (toward -100) to each officer detained by a military
    /// purge — fuel for the rehabilitation/revenge loop if they return
    static var purgedOfficerGrudgePenalty: Int = 40

    /// Per-turn militaryReadiness consolidation while the reformed
    /// political-work doctrine (`military_doctrine_reformed`) holds
    static var militaryDoctrineReadinessDriftPerTurn: Int = 1

    /// Readiness ceiling for doctrine consolidation — drift stops here
    static var militaryDoctrineReadinessCeiling: Int = 75

    // MARK: - Tier D (State Ministry) (StateMinistryActionService)

    /// Minimum personalityCorrupt (0-100) for an official to be exposed by a
    /// successful department audit
    static var ministryAuditCorruptThreshold: Int = 55

    /// Base evidence level filed by a successful department audit; half the
    /// target's personalityCorrupt is added on top (audits produce paper
    /// trails proportional to the graft)
    static var ministryAuditEvidenceBase: Int = 15

    // MARK: - Tier D (Security) (SecurityActionService)

    /// Divisor converting a target's stored evidence into a formal-investigation success bonus
    static var evidenceStoreSuccessDivisor: Int = 5

    /// Cap on the success-chance bonus granted by a target's stored evidence
    static var evidenceStoreSuccessBonusCap: Int = 15

    /// Accumulated corruption exposure at which the apparatus opens a file on the Chairman
    static var playerCorruptionExposureThreshold: Int = 50

    /// Standing loss when the Chairman's corruption exposure becomes a formal inquiry
    static var corruptionInquiryStandingPenalty: Int = -15

    /// Elite-loyalty loss when the corruption inquiry against the Chairman opens
    static var corruptionInquiryEliteLoyaltyPenalty: Int = -10

    /// Rival-threat spike when the corruption inquiry against the Chairman opens
    static var corruptionInquiryRivalThreatSpike: Int = 20

    /// Percent chance per turn that a recruited informant is compromised
    static var informantCompromiseChance: Int = 4

    /// Network loss when a recruited informant is burned
    static var informantCompromiseNetworkPenalty: Int = -8

    /// Standing loss when a recruited informant is burned
    static var informantCompromiseStandingPenalty: Int = -5

    /// Maximum faction members named in a fabricated conspiracy file
    static var fabricatedConspiracyMaxFramed: Int = 4

    /// Turns after a fabrication before per-turn exposure rolls begin
    static var fabricationExposureGraceTurns: Int = 5

    /// Percent chance per turn (after grace) that a past fabrication is exposed
    static var fabricationExposureChance: Int = 4

    /// Standing loss when a fabricated conspiracy is exposed as manufactured
    static var fabricationExposedStandingPenalty: Int = -25

    /// Elite-loyalty loss when a fabricated conspiracy is exposed as manufactured
    static var fabricationExposedEliteLoyaltyPenalty: Int = -20

    /// Popular-support loss when a fabricated conspiracy is exposed as manufactured
    static var fabricationExposedPopularSupportPenalty: Int = -10

    // MARK: - Tier D (Economic) (EconomicActionService)

    /// Turns after a successful report falsification during which an audit
    /// exposes the fraud as a scandal (older fraud dies in the archives)
    static var falsifiedReportsAuditWindowTurns: Int = 8

    /// Standing lost when an audit exposes falsified production reports
    static var falsifiedReportsScandalStandingPenalty: Int = -20

    /// Corruption evidence gained when an audit exposes falsified reports —
    /// feeds the Discipline Commission investigation pipeline against the player
    static var falsifiedReportsScandalEvidenceGain: Int = 25

    /// Length of a Five-Year Plan cycle in turns; per-sector targets set at
    /// adoption are reviewed when the cycle ends
    static var fiveYearPlanCycleTurns: Int = 12

    /// Per-sector output-target increase set by a standard Five-Year Plan
    static var fiveYearPlanTargetDelta: Int = 8

    /// Per-sector output-target increase set by an ambitious-variant plan
    static var fiveYearPlanAmbitiousTargetDelta: Int = 15

    /// Multiplier on all cycle-end review swings for an ambitious plan
    static var fiveYearPlanAmbitiousOutcomeMultiplier: Int = 2

    /// Sectors (of 8) that must hit target for a triumphant plan review
    static var fiveYearPlanTriumphThreshold: Int = 7

    /// Sectors that must hit target for a fulfilled plan review
    static var fiveYearPlanSuccessThreshold: Int = 5

    /// Sectors that must hit target to avoid outright plan failure
    static var fiveYearPlanMixedThreshold: Int = 3

    /// Standing gained on a triumphant plan review
    static var fiveYearPlanTriumphStanding: Int = 15

    /// Elite loyalty gained on a triumphant plan review
    static var fiveYearPlanTriumphEliteLoyalty: Int = 5

    /// Standing gained on a fulfilled plan review
    static var fiveYearPlanSuccessStanding: Int = 8

    /// Standing lost on a mixed plan review
    static var fiveYearPlanMixedStandingPenalty: Int = -4

    /// Standing lost on a failed plan review
    static var fiveYearPlanFailureStandingPenalty: Int = -12

    /// Elite loyalty lost on a failed plan review
    static var fiveYearPlanFailureEliteLoyaltyPenalty: Int = -8

    /// Stability lost on a failed plan review
    static var fiveYearPlanFailureStabilityPenalty: Int = -5

    /// One-time sector efficiency penalty when a sector is nationalized
    /// (a permanent drag on that sector's actualOutput)
    static var nationalizedSectorEfficiencyPenalty: Int = -10

    /// Divisor converting a nationalized sector's per-turn output into its
    /// treasury share (output 50 with divisor 25 → +2 treasury per turn)
    static var nationalizedSectorTreasuryDivisor: Int = 25

    // MARK: - Nomenklatura Board (NomenklaturaService)

    /// Delegation alignment of officials already in post at game start.
    static var ccBootstrapAlignment: Double = 0.70
    /// Delegation alignment of a freshly appointed official.
    static var ccNewAppointeeAlignment: Double = 0.40
    /// Per-turn growth of a holder's grip on their delegation.
    static var ccAlignmentGrowthPerTurn: Double = 0.05
    /// Ceiling on alignment between Party Congresses.
    static var ccAlignmentCap: Double = 0.90

    /// Stance baseline: party discipline inclines officials toward the
    /// sitting General Secretary before anything personal is counted.
    static var ccOfficeBaseline: Double = 4
    /// Stance at or above which a holder delivers their delegation to you.
    static var ccWithYouThreshold: Int = 55
    /// Stance at or below which a holder delivers their delegation against you.
    static var ccAgainstThreshold: Int = 45
    /// Stance bonus for officials who owe their post to you.
    static var ccPlayerClientBonus: Double = 10
    /// Stance bonus for officials of your own faction.
    static var ccSameFactionBonus: Double = 10
    /// Stance penalty for clients of the principal rival.
    static var ccRivalClientPenalty: Double = 15
    /// Stance penalty for the principal rival themself.
    static var ccRivalPenalty: Double = 25
    /// Stance penalty for an ambitious official (ambition > 70) at rank 6+.
    static var ccContenderPenalty: Double = 10

    /// Action-point cost of an ordinary appointment, rotation, sidelining or dismissal.
    static var boardMoveAPCost: Int = 1
    /// Action-point cost of a Leadership or Secretariat appointment.
    static var boardSeniorAppointmentAPCost: Int = 2
    /// Disposition gained by an official you appoint.
    static var boardAppointmentDispositionGain: Int = 15
    /// Gratitude (appointment debt) gained by an official you appoint.
    static var boardAppointmentGratitudeGain: Int = 30
    /// Gratitude gained by an official you rotate to another post.
    static var boardRotationGratitudeGain: Int = 10
    /// Grudge (negative) and disposition hit when a rotation is a demotion.
    static var boardDemotionGrudge: Int = -15
    static var boardDemotionDispositionHit: Int = -10
    /// Grudge when sent to an honorary post / an embassy.
    static var boardHonoraryGrudge: Int = -10
    static var boardEmbassyGrudge: Int = -20
    /// Network spent arranging a dignified sidelining.
    static var boardSidelineNetworkCost: Int = -10
    /// Grudge and disposition hit when dismissed outright.
    static var boardDismissalGrudge: Int = -25
    static var boardDismissalDispositionHit: Int = -15
    /// Repression's old elite-loyalty gain ÷ this = fear added to every
    /// vote-bearing holder (SecurityActionService, ShowTrialService).
    static var boardRepressionFearDivisor: Int = 3
    /// Repression's old elite-loyalty gain ÷ this = elite resentment added.
    static var boardRepressionResentmentDivisor: Int = 10
    /// Per-turn fade of a holder's fear.
    static var boardFearDecayPerTurn: Int = 1

    /// Per-turn rival threat change while the rival holds no working post
    /// (sidelined or dismissed) — GameEngine.simulateNPCActions.
    static var sidelinedRivalThreatDecay: Int = -2

    /// Elite resentment added by dismissing an official of rank 5+.
    static var boardSeniorDismissalResentment: Int = 2

    // Phase 2 — the circular flow.

    /// Appointment debt (gratitude) a holder loses each turn; ambitious
    /// holders (ambition ≥ boardAmbitiousDecayThreshold) lose the faster rate.
    /// Holders with no tail and no other patron decay at half speed.
    static var boardDebtDecayPerTurn: Int = 1
    static var boardAmbitiousDebtDecayPerTurn: Int = 2
    static var boardAmbitiousDecayThreshold: Int = 60

    /// Turns in the same post after which a holder becomes a baron.
    static var boardBaronTenureTurns: Int = 15
    /// A baron's grip on their delegation can grow past the ordinary cap.
    static var ccBaronAlignmentCap: Double = 0.95
    /// A baron's corruption rises each turn they keep their machine.
    static var boardBaronCorruptionPerTurn: Int = 1
    /// A regional baron pads their region's reports each turn.
    static var boardBaronDistortionPerTurn: Int = 1
    /// Elite resentment added by moving (rotating, dismissing, sidelining) a baron.
    static var boardBaronMoveResentment: Int = 2

    /// Party Congress: every holder's delegation is re-elected behind them.
    static var ccCongressAlignmentFloor: Double = 0.80
    /// Standing Committee seats filled by the Congress (full members first).
    static var congressSeats: Int = 7
    static var congressFullMemberSeats: Int = 5

    /// Elite mood when the General Secretary names an heir.
    static var boardHeirEliteGain: Int = 3

    /// Vacant working posts get an acting holder after this many turns.
    static var boardActingVacancyTurns: Int = 2
    /// Alignment an acting holder's delegation starts with.
    static var ccActingAlignment: Double = 0.30
    /// Grudge of an acting holder displaced by your own appointee.
    static var boardActingDisplacedGrudge: Int = -5

    /// Generate reserve cadres when a vacancy has fewer candidates than this.
    static var boardReserveMinCandidates: Int = 3
    /// No reserve cadres are generated once the cast reaches this size.
    static var boardReserveCharacterCap: Int = 70

    /// Plenum: per-holder stance noise at a real vote (± this many points).
    static var plenumStanceNoise: Int = 8
    /// Stance a holder needs to vote with you once the hands go up.
    static var plenumVoteThreshold: Int = 50
    /// Stance penalty for clients of the motion's target (they defend their patron).
    static var plenumClientDefensePenalty: Double = 25
    /// Stance penalty for Standing Committee members asked to overrule themselves.
    static var plenumOverrulePenalty: Double = 10
    /// Stance penalty everyone applies to removing a colleague from the committee.
    static var plenumRemovalUnease: Double = 5
    /// Stance bonus for the routine motion endorsing your report.
    static var plenumReportBonus: Double = 5
    /// Carried report: elite / standing / network.
    static var plenumReportEliteGain: Int = 3
    static var plenumReportStandingGain: Int = 10
    static var plenumReportNetworkGain: Int = 5
    /// Any defeated motion: elite / standing.
    static var plenumDefeatEliteCost: Int = -5
    static var plenumDefeatStandingCost: Int = -12
    /// Carried removal or censure: the target's grudge and the elite's unease.
    static var plenumRemovalGrudge: Int = -20
    static var plenumCensureGrudge: Int = -15
    static var plenumCensureFear: Int = 15
    static var plenumCensureEvidence: Int = 30
    static var plenumRemovalResentment: Int = 2
    /// Blocked Standing Committee policies stay eligible for a plenum this long.
    static var plenumBlockedPolicyTurns: Int = 8
    /// Sweeping an exposed anti-party group: the whole elite cost.
    static var plenumSweepEliteCost: Int = -2
    /// Turns the sweep stays available after the plotters are exposed.
    static var plenumSweepWindowTurns: Int = 2

    // Phase 3 — the threat (NomenklaturaService+Gambit, ConspiracyService).

    /// Extraordinary plenum: a challenger calls one when they count at
    /// least this many votes against you and see an opening.
    static var gambitTriggerVotes: Int = 80
    /// An overwhelming count (five votes in six): it needs no opening, and a
    /// challenger who has it can no longer be bought off.
    static var gambitOverwhelmingVotes: Int = 125
    /// No challenger calls a plenum before this turn.
    static var gambitMinTurn: Int = 10
    /// The plenum convenes this many turns after it is called.
    static var gambitLeadTurns: Int = 2
    /// Second Secretary / Organization Department head: tail needed to challenge.
    static var gambitKingmakerTailVotes: Int = 30
    /// Openings: stability below this…
    static var gambitStabilityOpening: Int = 30
    /// …a failed Five-Year Plan or a health scare within this many turns.
    static var gambitOpeningWindowTurns: Int = 6
    /// Leak chance ceiling (the conspiracy formula, capped so a plenum can
    /// still come as a surprise).
    static var gambitLeakChanceCap: Int = 90
    /// Lobby: AP spent, holders courted, and the debt and goodwill each gains.
    static var gambitLobbyAPCost: Int = 2
    static var gambitLobbyHolders: Int = 3
    static var gambitLobbyGratitude: Int = 20
    static var gambitLobbyDisposition: Int = 10
    /// Lobby reaches holders this far below the against line.
    static var gambitLobbyReach: Int = 12
    /// Preempt: base arrest chance, its visible costs, and the fear it spreads
    /// (as repression intensity, see applyRepressionFear).
    static var gambitPreemptBaseChance: Int = 55
    static var gambitPreemptEliteCost: Int = -6
    static var gambitPreemptNetworkCost: Int = -10
    static var gambitPreemptRepression: Int = 12
    /// Preempt: the Director of State Protection's backing (with you / against).
    static var gambitPreemptSecurityBacking: Int = 15
    static var gambitPreemptSecurityHostility: Int = 25
    /// Concede: the standing it costs, and how long the challenger waits
    /// before trying again.
    static var gambitConcedeStandingCost: Int = -6
    static var gambitConcedeCooldownTurns: Int = 8
    /// Concede with no post vacant: their faction's gain in power and standing.
    static var gambitConcedeFactionGain: Int = 5
    /// Postpone: turns a decree charge buys.
    static var gambitPostponeTurns: Int = 3
    /// The plenum sustains you: standing gained; the defeated challenger's wait.
    static var gambitSustainedStandingGain: Int = 5
    static var gambitDefeatCooldownTurns: Int = 10
    /// The count no longer holds on the day: the challenger withdraws and waits.
    static var gambitWithdrawCooldownTurns: Int = 4

    /// Conspiracy: a climax whose plotters command at least this many votes
    /// (the followed share of their own and their clients' delegations)
    /// goes to a plenum instead of a coup.
    static var conspiracyPlenumRouteVotes: Int = 60
    /// A sidelined official (honorary post or embassy) with a tail this
    /// large can still instigate or join a conspiracy.
    static var conspiracySidelinedTailVotes: Int = 8

    /// Sidelining the principal rival: their faction's standing with you,
    /// and the elite's resentment.
    static var boardSidelineRivalFactionStanding: Int = -8
    static var boardSidelineRivalResentment: Int = 3

    /// Rival threat growth from structure: the floor, plus one point per
    /// this many votes in the rival's post and tail, up to the ceiling.
    static var rivalThreatVotesPerPoint: Int = 10
    static var rivalThreatStructuralMin: Int = 1
    static var rivalThreatStructuralMax: Int = 4

    /// Purge implication: chance each of the target's clients and their
    /// patron is named, and the fear the naming leaves.
    static var implicationTailChance: Int = 75
    static var implicationFear: Int = 10

    // MARK: - Heir Handover (SuccessionHandoverService)

    /// Share of each holder's stance toward you that carries over to your heir
    /// in the confirmation plenum (your endorsement).
    static var handoverEndorsementWeight: Double = 0.6
    /// Confirmation bonus from the heir's own clients.
    static var handoverHeirClientBonus: Double = 20
    /// Confirmation bonus from the heir's faction.
    static var handoverHeirFactionBonus: Double = 10
    /// Confirmation penalty for clients of the principal rival.
    static var handoverRivalClientPenalty: Double = 20
    /// Confirmation penalty for the principal rival themself.
    static var handoverRivalPenalty: Double = 25
    /// The retired leader's starting disposition toward their heir.
    static var handoverPredecessorDisposition: Int = 70
    /// Standing and network carried into the new reign on a voluntary handover.
    static var handoverInheritanceMultiplier: Double = 0.85
}
