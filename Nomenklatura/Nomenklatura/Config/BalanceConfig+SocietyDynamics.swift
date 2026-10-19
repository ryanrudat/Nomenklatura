//
//  BalanceConfig+SocietyDynamics.swift
//  Nomenklatura
//
//  Society dynamics tunables (design §2.2 elasticities, §2.3 per-turn
//  dynamics, §2.4 impulses; names from §2.10's table, prefix `society`).
//  Per-segment tables are `[String: Double]` keyed by `SegmentId.rawValue`;
//  nested tables are `[String: [String: Double]]`. Defaults are the design's
//  calibrated values; the harness owns the final numbers.
//
//  Owned by the Dynamics lane (SocietyService+Dynamics.swift).
//
//  Names marked "(shared)" are also read by other lanes (the Bootstrap
//  lane's closed-form opening reads most of this file). At the P1 merge
//  each tunable kept one definition, in its §2.10 group owner's file: the
//  welfare index step and protest learning are the Levers lane's
//  (BalanceConfig+SocietyLevers.swift), spreadCut the Cascade lane's.
//

import Foundation

extension BalanceConfig {
    // MARK: - Society: segments (§2.2)

    /// Fear gain under visible repression.
    static var societyFearGain: [String: Double] = [
        "urbanMiddle": 1.0, "workers": 1.0, "rural": 0.9, "youth": 0.8,
        "entrepreneurs": 1.2, "retirees": 1.3, "periphery": 1.1,
    ]

    /// Injustice gain under visible repression.
    static var societyInjusticeGain: [String: Double] = [
        "urbanMiddle": 1.2, "workers": 1.0, "rural": 0.8, "youth": 1.4,
        "entrepreneurs": 0.8, "retirees": 0.6, "periphery": 1.5,
    ]

    /// Share of the excess over the floor that fear loses each turn. (shared)
    static var societyFearDecay: [String: Double] = [
        "urbanMiddle": 0.06, "workers": 0.06, "rural": 0.05, "youth": 0.09,
        "entrepreneurs": 0.06, "retirees": 0.03, "periphery": 0.04,
    ]

    /// Real-support lag in turns: the divisor of the gap to its target.
    static var societyRealLag: [String: Double] = [
        "urbanMiddle": 6, "workers": 5, "rural": 6, "youth": 4,
        "entrepreneurs": 4, "retirees": 8, "periphery": 8,
    ]

    /// Platform exposure (§2.2): the online-storm weight multiplier (the
    /// Incidents lane) and the divisor of the Sentiment Engine's σ (the
    /// Instruments lane). (shared)
    static var societyPlatformExposure: [String: Double] = [
        "urbanMiddle": 1.0, "workers": 0.7, "rural": 0.35, "youth": 1.0,
        "entrepreneurs": 0.9, "retirees": 0.3, "periphery": 0.5,
    ]

    /// Channels for collective action, multiplying organization growth. (shared)
    static var societyChannelCapacity: [String: Double] = [
        "urbanMiddle": 1.0, "workers": 1.0, "rural": 0.6, "youth": 1.1,
        "entrepreneurs": 0.9, "retirees": 0.5, "periphery": 0.8,
    ]

    /// §4.2's sophistication (soph_s), read here for the watched-grievance
    /// term 0.08·max(0, coverage − 30)·soph until P3 ships §4's own constant. (shared)
    static var societySophistication: [String: Double] = [
        "urbanMiddle": 1.0, "workers": 0.4, "rural": 0.2, "youth": 1.0,
        "entrepreneurs": 0.8, "retirees": 0.1, "periphery": 1.0,
    ]

    /// How each segment reacts to each tool (§2.2's reaction table): an
    /// impulse's `source` selects a row; the multipliers apply on top of the
    /// elasticities. Keys: `injusticeMult.<segment>` scales the injustice the
    /// named segment takes; `injusticeAdd` adds a flat amount to every target
    /// segment (family pressure abroad: +1 per use); `injusticePerI` adds
    /// that much injustice per unit of the segment's I_s; `effects` scales
    /// the kind's own target effects (0 keeps only the row's terms). Rows the
    /// Incidents lane reads (capital-flight and emigration weights) are not
    /// here. The §3 and §6 source keys are provisional until those sections
    /// fix their impulses' `source`.
    static var societyToolReactions: [String: [String: Double]] = [
        "srv_account_freeze": ["injusticeMult.urbanMiddle": 1.3],
        "srv_exit_ban": ["injusticeMult.periphery": 1.5],
        "srv_passage_code": ["injusticeMult.periphery": 1.5],
        "srv_mobility": ["injusticeMult.periphery": 1.5],
        "abroad_family_pressure": ["injusticeAdd": 1.0],
        // §2.4's show-trial martyr: "injustice +4 for urbanMiddle and youth"
        // and nothing else. ShowTrialService sends it as mobilizingNews of
        // I `societyMartyrNewsIntensity` (4) on both, since no impulse kind
        // carries injustice alone; this row keeps only the injustice.
        "show_trial_martyr": ["effects": 0, "injusticePerI": 1.0],
        // Ruling R22: the Square's concession teaches its winners an
        // anniversary's worth (θ −3), not −0.5·15: the crowd that won is the
        // one that goes home, and the lesson's year always holds a Red Pass date.
        "square_concede": ["thresholdCap": 3],
    ]

    // MARK: - Society: stress indices (§2.3)

    /// The growth index reads gdpIndex against the gdpHistory entry this
    /// many turns back (the oldest while fewer exist). (shared)
    static var societyGrowthLookback: Int = 4
    static var societyGrowthIndexMin: Double = -6
    static var societyGrowthIndexMax: Double = 8
    /// food index = (pivot − foodSupply) × scale. (shared)
    static var societyStressFoodPivot: Double = 60
    static var societyStressFoodScale: Double = 2.5
    /// jobs index = (unemployment − pivot) × scale.
    static var societyStressJobsPivot: Double = 2
    static var societyStressJobsScale: Double = 5
    /// youthJobs index = (unemployment × multiplier + glut) × the jobs scale. (shared)
    static var societyYouthJobsMultiplier: Double = 2.5
    static var societyYouthJobsGlut: Double = 6
    /// prices index = (inflation − pivot) × scale + shelvesWeight × max(0, shelvesPivot − servicesShare).
    static var societyStressPricesPivot: Double = 3
    static var societyStressPricesScale: Double = 5
    /// (shared)
    static var societyShelvesPivot: Double = 25
    static var societyShelvesWeight: Double = 2
    /// inequality index = (Gini − pivot) × scale.
    static var societyStressInequalityPivot: Double = 20
    static var societyStressInequalityScale: Double = 2.5
    /// welfare index = base − step·(welfare level − reference)·k_fin + welfareExpectation,
    /// + arrearsCrisis while treasury < `treasuryCrisisThreshold`, else
    /// + arrearsWarning while treasury < arrearsWarningTreasury.
    /// The step is `societyWelfareIndexStep` (Levers group, its file).
    static var societyWelfareIndexBase: Double = 30
    static var societyWelfareReferenceLevel: Double = 2
    static var societyWelfareArrearsCrisis: Double = 25
    static var societyWelfareArrearsWarning: Double = 10
    static var societyWelfareArrearsWarningTreasury: Int = 35
    /// k_fin = clamp(1 − weight·(financeLeakPercent − 100)/100, min, max);
    /// neutral (1) with no board seated. (weight shared)
    static var societyFinanceSkimWeight: Double = 0.15
    static var societyFinanceSkimMin: Double = 0.85
    static var societyFinanceSkimMax: Double = 1.15
    /// corruption[s] = governor·(C_s − pivot) + minister·max(0, M − 50) +
    /// wealth·wealthVisibility; ×campaign for every segment but entrepreneurs
    /// while an anti-corruption campaign runs (×campaignCorruptChair instead
    /// when the `party_control` holder's corruption is above the threshold). (shared)
    static var societyCorruptionWeights: [String: Double] = [
        "governor": 2, "minister": 0.5, "wealth": 0.2, "campaign": 0.75, "campaignCorruptChair": 0.9,
    ]
    static var societyCorruptionPivot: Double = 25
    static var societyCorruptionMinisterPivot: Double = 50
    /// A first secretaryship with no holder, and a game with no board.
    static var societyGovernorCorruptionVacant: Double = 55
    static var societyGovernorCorruptionNoBoard: Double = 40
    static var societyCorruptChairThreshold: Int = 60

    // MARK: - Society: grievance (§2.3)

    /// Stress weights per segment: food, jobs (youth read youthJobs),
    /// prices, inequality, welfare, corruption, and the growth-relief weight. (shared)
    static var societyGrievanceWeights: [String: [String: Double]] = [
        "urbanMiddle":   ["food": 0.05, "jobs": 0.15, "prices": 0.20, "inequality": 0.10, "welfare": 0.05, "corruption": 0.25, "growth": 1.0],
        "workers":       ["food": 0.20, "jobs": 0.25, "prices": 0.20, "inequality": 0.20, "welfare": 0.10, "corruption": 0.15, "growth": 0.6],
        "rural":         ["food": 0.30, "jobs": 0.10, "prices": 0.15, "inequality": 0.25, "welfare": 0.20, "corruption": 0.25, "growth": 0.3],
        "youth":         ["food": 0.05, "jobs": 0.30, "prices": 0.15, "inequality": 0.15, "welfare": 0.05, "corruption": 0.20, "growth": 0.8],
        "entrepreneurs": ["food": 0.00, "jobs": 0.05, "prices": 0.20, "inequality": 0.00, "welfare": 0.00, "corruption": 0.30, "growth": 1.5],
        "retirees":      ["food": 0.25, "jobs": 0.05, "prices": 0.30, "inequality": 0.10, "welfare": 0.45, "corruption": 0.15, "growth": 0.2],
        "periphery":     ["food": 0.20, "jobs": 0.20, "prices": 0.10, "inequality": 0.15, "welfare": 0.10, "corruption": 0.15, "growth": 0.2],
    ]

    /// Structural base of the grievance target. (shared)
    ///
    /// Calibrated (P1 integration, §8.5's BootstrapCalibrationTests; the fit
    /// and residuals are in docs/plans/lanes/p1-integration.md "Calibration").
    /// §2.3's 27/25/14/12/23/4/17 assume §2.12's board (first secretaries at
    /// corruption 40, growth 5). These are re-fitted so each segment's real
    /// support equals §2.12's column exactly at the live opening: the seated
    /// first secretaries (zone_1 60, zone_2 45, zone_3 55, zone_5 35, the
    /// vacant committees 55), the capable youth-league holder, and growth as
    /// the seed reads it (3: gdpHistory after the turn-0 record, which is also
    /// what the first step reads). Residual 0.00 in every segment. Re-fit if
    /// the content pass reseats the opening board.
    static var societyStructuralBase: [String: Double] = [
        "urbanMiddle": 22.06, "workers": 22.50, "rural": 8.54, "youth": 11.88,
        "entrepreneurs": 23.09, "retirees": -0.66, "periphery": 17.61,
    ]

    /// Grievance closes 1/divisor of the gap to its target a turn; a
    /// sustained flow d shifts the equilibrium by d × divisor (§2.1). (shared)
    static var societyGrievanceDriftDivisor: Double = 4
    /// Multiplies every segment's growth-relief weight. (shared)
    static var societyGrowthReliefScale: Double = 1
    /// Political terms of the grievance target: injustice and restricted weights.
    static var societyInjusticeGrievanceWeight: Double = 0.5
    static var societyRestrictedGrievanceWeight: Double = 0.4
    /// The cost of feeling watched: weight·max(0, coverage − pivot)·soph. (shared)
    static var societyWatchedGrievance: Double = 0.08
    static var societyWatchedGrievancePivot: Double = 30
    /// The entrepreneurs' term for §6's regulatory raids.
    static var societyRaidsGrievance: Double = 0.1

    // The two society laws (§2.9). The numbers are the Levers lane's
    // (§2.10's Levers group: `societyAssemblyLawEffects`,
    // `societyReligiousLawEffects` in BalanceConfig+SocietyLevers.swift),
    // read through its one key convention (`SocietyService.lawEffect`);
    // these three tables only reshape them by `LawState` raw value and
    // segment for the step and the bootstrap, so one retune moves both.

    /// The periphery's grievance term from `religious_tolerance` by
    /// `LawState` raw value (+5 at its default). (shared: Bootstrap)
    static var societyReligiousLawTerm: [String: Double] {
        var table: [String: Double] = [:]
        for state in LawState.allCases {
            table[state.rawValue] = SocietyService.lawEffect(societyReligiousLawEffects, "peripheryLawTerm", state: state) ?? 0
        }
        return table
    }
    /// The grievance terms of `assembly_rights` by `LawState` raw value →
    /// segment; none at its default. (shared: Bootstrap)
    static var societyAssemblyLawGrievance: [String: [String: Double]] {
        let groups: [(effect: String, segments: [SegmentId])] = [
            ("grievanceUrbanYouthWorkers", [.urbanMiddle, .youth, .workers]),
            ("grievanceWorkersRetirees", [.workers, .retirees]),
            ("grievanceAll", SegmentId.allCases),
        ]
        var table: [String: [String: Double]] = [:]
        for state in LawState.allCases {
            var bySegment: [String: Double] = [:]
            for group in groups {
                guard let value = SocietyService.lawEffect(societyAssemblyLawEffects, group.effect, state: state) else { continue }
                for segment in group.segments {
                    bySegment[segment.rawValue, default: 0] += value
                }
            }
            if !bySegment.isEmpty { table[state.rawValue] = bySegment }
        }
        return table
    }
    /// Organization growth multipliers of the two society laws, by law id →
    /// `LawState` raw value → segment (a missing segment is ×1): the assembly
    /// law's for every segment, the religious law's faith channels for the
    /// periphery and retirees. (shared: Bootstrap)
    static var societyLawOrgGrowthMultipliers: [String: [String: [String: Double]]] {
        var assembly: [String: [String: Double]] = [:]
        var religious: [String: [String: Double]] = [:]
        for state in LawState.allCases {
            if let factor = SocietyService.lawEffect(societyAssemblyLawEffects, "orgGrowth", state: state) {
                assembly[state.rawValue] = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0.rawValue, factor) })
            }
            if let factor = SocietyService.lawEffect(societyReligiousLawEffects, "faithOrgGrowth", state: state) {
                religious[state.rawValue] = [SegmentId.periphery.rawValue: factor, SegmentId.retirees.rawValue: factor]
            }
        }
        return ["assembly_rights": assembly, "religious_tolerance": religious]
    }
    /// The mass organizations' hook on `trade_unions` (workers) and
    /// `youth_league` (youth): grievance term and organization growth factor
    /// for a capable holder (competence ≥ 60, corruption ≤ 50), a corrupt one
    /// (corruption > 60) and a vacancy. (terms and factors shared: Bootstrap)
    static var societyMassOrgTerms: [String: Double] = ["capable": -2, "corrupt": 3, "vacant": 1]
    static var societyMassOrgFactors: [String: Double] = ["capable": 0.8, "corrupt": 1.2, "vacant": 1.1]
    static var societyMassOrgCompetence: Int = 60
    static var societyMassOrgCleanCorruption: Int = 50
    static var societyMassOrgCorruptCorruption: Int = 60

    // MARK: - Society: regions and cells (§2.3)

    /// Structural role offsets, regionId → segment → points. (shared)
    static var societyRoleOffsets: [String: [String: Double]] = [
        "zone_1": ["urbanMiddle": 3, "youth": 3],
        "zone_3": ["rural": 3, "retirees": 3],
        "zone_4": ["workers": 5],
        "zone_5": ["workers": 4, "entrepreneurs": -5],
        "zone_7": ["periphery": 6],
    ]
    /// Local grievance per point of industrialCapacity (workers) or
    /// agriculturalOutput (rural) below the region's anchor. (shared)
    static var societyDeclineGrievance: Double = 0.5
    /// Rural and retirees' local grievance from §5's interception: I_r / divisor. (shared)
    static var societyInterceptionDivisor: Double = 25
    /// Local deterrence from visible repression: its decay a turn, and its
    /// weight in θ[r][s] = θ_s + weight·regionRepression_r. (theta weight shared)
    static var societyRegionRepressionDecay: Double = 0.15
    static var societyRegionRepressionThetaWeight: Double = 0.2

    // MARK: - Society: fear, injustice, restricted (§2.3)

    /// fearFloor = coverageFloor·coverage + injusticeFloor·injustice + terms. (shared)
    static var societyFearCoverageFloor: Double = 0.25
    static var societyFearInjusticeFloor: Double = 0.1
    /// Below its floor fear closes 1/divisor of the gap a turn.
    static var societyFearRiseDivisor: Double = 4
    /// §2.3's fear equilibrium under §4's settings ("32, 29, 28, 28, 29, 36,
    /// 37 in table order"): the level the standing apparatus's renewal
    /// (`SocietyInputs.fearRenewal`, §2.1's fearImpulse_s) holds fear at
    /// against its decay at the opening floor (to within 0.3).
    /// `SocietyInputs.fearRenewal(coverage:creditTerms:)` derives the frozen
    /// renewal from it and the floor constants above. (shared)
    static var societyFearEquilibrium: [String: Double] = [
        "urbanMiddle": 32, "workers": 29, "rural": 28, "youth": 28,
        "entrepreneurs": 29, "retirees": 36, "periphery": 37,
    ]
    /// Injustice loses this share a turn above its memory floor.
    static var societyInjusticeDecay: Double = 0.015
    /// Every memory floor while `memoryFloorActive`: the Year-99 file
    /// (youth 12, urbanMiddle 10, workers 8) and the Removal of Year 35
    /// (periphery 20). (shared: Bootstrap)
    static var societyMemoryFloors: [String: Double] = [
        "urbanMiddle": 10, "workers": 8, "youth": 12, "periphery": 20,
    ]
    /// The floors that never lift, even after the Year-99 reassessment.
    static var societyMemoryFloorsPermanent: [String: Double] = ["periphery": 20]
    /// §2's own restricted components (benefit watch list, religious-law
    /// register) lose this share a turn.
    static var societyListDecay: Double = 0.10

    // MARK: - Society: organization (§2.3)

    /// org += base·channel·(grievance/100)·factors − (decay + orgRate + disruption/reference)·org. (shared)
    ///
    /// `societyOrgDecay` calibrated (P1 integration, §8.5): §2.3's 0.02 with
    /// §3.4's opening disruption of 0.2 points a turn (rate 0.008) puts every
    /// segment's equilibrium organization above 100, against §2.12's
    /// 15–34 (θ 15–19 points low, risk ≈ 99). §2.12's column implies a total
    /// attrition of 0.107–0.169 a turn by segment; the per-segment
    /// least-squares fit is 0.1455 (org rms 3.6), which leaves the opening
    /// risk at 38.75, outside 35 ± 2 (the live capital route: zone_1's first
    /// secretary at corruption 60). 0.16 is the middle of the decays that
    /// give X* 13.0 / risk 35 (0.158–0.162): national org 24.3 (§2.12 28.2),
    /// per-segment rms 4.3. Organization now relaxes in about 6 turns, so
    /// §4's orgRate and §3's disruption move the equilibrium ~6× less than
    /// at 0.028 (p1-bootstrap.md §3).
    static var societyOrgGrowthBase: Double = 8.5
    static var societyOrgDecay: Double = 0.16
    static var societyOrgDisruptionReference: Double = 25
    /// The decay rate never falls below this (§4.2b: decay + orgRate ≥ 0.005).
    static var societyOrgDecayFloor: Double = 0.005
    /// Last turn's visible own-segment incidents: gain per m/5, capped a turn.
    static var societyOrgIncidentGain: Double = 0.3
    static var societyOrgIncidentCap: Double = 2

    // MARK: - Society: falsification and expressed support (§2.3)

    /// target = scale·(100 − real)·pressure; pressure = (fear/100)^exponent ·
    /// (coverageBase + (1 − coverageBase)·coverage/100) · §4's multiplier. (scale, exponent, cap shared)
    ///
    /// Calibrated (P1 integration, §8.5): §2.3's 0.55 / 0.3 give a national
    /// gap of 8.8 (expressed 48.4) against §2.12's 14.3 (57.1); the coverage
    /// factor at 0.3 halves the gap. The coverage term is kept on purpose
    /// (feeling watched raises pretending, a designed backlash): the coverage
    /// base was fitted in [0.5, 0.9] with the scale solved for national
    /// expressed 57.1 at each, and 0.9 fits §2.12's per-segment expressed
    /// best (rms 2.5; 0.5 gives 3.8). Scale 0.582 gives national expressed
    /// 57.11. Residuals (expressed − §2.12): urbanMiddle −1.3, workers −0.7,
    /// rural +1.2, youth −1.4, entrepreneurs −0.7, retirees +0.7,
    /// periphery +6.1 (its coverage of 65 with fear 50).
    static var societyFalsificationScale: Double = 0.582
    static var societyFalsificationFearExponent: Double = 0.7
    static var societyFalsificationCoverageBase: Double = 0.9
    static var societyFalsificationDriftDivisor: Double = 2.5
    static var societyFalsificationCap: Double = 35
    /// reveal = min(max, weight·P_nat/D_nat).
    static var societyRevealWeight: Double = 4
    static var societyRevealMax: Double = 0.8

    // MARK: - Society: impulses (§2.4)

    /// Coefficients per unit of I_s by impulse kind (`SocietyImpulseKind.rawValue`).
    /// Target flows: `fear`, `injustice`, `grievance`, `org`, `falsification`;
    /// `list` (Δ on a §2 list); `useGains` 1 applies the fear and injustice
    /// elasticities. Bystanders: `bystanderFear`, `bystanderInjustice`,
    /// `bystanderFalsification` (× the act's headline I_s). National terms:
    /// `iq` (a one-off on the IQ stock, × I_loc for informationShock, × the
    /// headline I_s otherwise), `thresholdShift` (× each target's I_s on that
    /// segment for `thresholdTurns`, from `thresholdDelay` turns after the act
    /// lands; ruling R22), `eliteLoyalty` (× the headline I_s,
    /// through the carry). Local terms: `regionRepression` and `pent`
    /// (× I_loc; this row is the only writer of a preemption's pent).
    static var societyImpulseEffects: [String: [String: Double]] = [
        "visibleRepression": ["fear": 0.8, "injustice": 0.3, "org": -0.25, "falsification": 0.4, "useGains": 1,
                              "bystanderFear": 0.125, "bystanderInjustice": 0.04, "bystanderFalsification": 0.1,
                              "regionRepression": 1.0],
        "quietPreemption": ["injustice": 0.05, "pent": 0.25],
        "wrongfulDetention": ["fear": 0.2, "injustice": 0.5, "grievance": 0.3],
        "coordinationSignal": ["org": 1.0],
        "mobilizingNews": ["grievance": 0.2, "org": 0.1],
        "informationShock": ["iq": 1.0],
        "restriction": ["injustice": 0.2, "org": -0.3, "list": 1.0],
        "release": ["injustice": -0.1, "list": -1.0],
        "concession": ["grievance": -0.6, "injustice": -0.1, "org": 0.15,
                       "thresholdShift": -0.5, "thresholdTurns": 4, "thresholdDelay": 2,
                       "eliteLoyalty": -1.0 / 6.0],
        "consultation": ["grievance": -0.3, "org": 0.05, "iq": 0.1],
        "grievanceShock": ["grievance": 1.0],
        "fearShock": ["fear": 1.0],
    ]
    /// News carries a visible act to the rest of the segment: reach = d + (1 − d)·news·(1 − spreadCut).
    static var societyNewsReach: Double = 0.3
    // spreadCut = `societySpreadCutPerDelete` × §4's deleteRate (Cascade group, its file).
    /// The periphery arc (§2.2): standing abroad −cost·I per coercive impulse;
    /// §6's diasporaMobilization +diaspora·I (P5).
    static var societyPeripheryStandingCost: Double = 0.1
    static var societyPeripheryDiasporaCost: Double = 0.05
    /// The periphery file meter queues a victim's file each time it passes this.
    static var societyVictimFileMeter: Double = 5
    /// A periphery restricted share at or above this writes `periphery_restricted` once.
    static var societyPeripheryJudgmentRestricted: Double = 25

    // Protest learning (§2.9): PL ← clamp(PL·(1 − decay) + perConcession·concessions
    // + portalLearning·max(0, r − 1), 0, 100). `societyProtestLearningDecay`,
    // `societyProtestLearningPerConcession` and `societyPortalLearning` are the
    // Portal (R2) group's, in BalanceConfig+SocietyLevers.swift; the step
    // applies the formula in one place, `applyPendingImpulsesAndTerms`.

    // MARK: - Society: KNOWN DRIVERS (§7.1.6)

    /// A segment's grievance moving at least this much in a turn (apart from
    /// the impulses, which write their own lines) names what moved it.
    static var societyDriverGrievanceMinMove: Double = 0.75
    /// Real support, fear, organization or expressed support moving at least
    /// this much in a turn gets a line.
    static var societyDriverFieldMinMove: Double = 1
    /// A second cause is named beside the first when it carries at least this
    /// share of the turn's grievance move.
    static var societyDriverSecondShare: Double = 0.25
    /// A cell whose deviation dev[r][s] moved at least this much in a step
    /// names its local cause (a standing deviation is not news).
    static var societyDriverCellMinChange: Double = 1
}
