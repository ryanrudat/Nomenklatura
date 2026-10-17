//
//  SocietyService+Bootstrap.swift
//  Nomenklatura
//
//  P1 lane: Bootstrap (design §2.12 starting state, §2.10 "One model",
//  §8.2.7 bootstrap order). Owns the opening state: grievance, real
//  support, organization and falsification solved at their equilibria for
//  the opening inputs (closed form, no game.rng), fear and injustice
//  inherited above theirs, the anchors L0/E0/R0/G0 that keep every region's
//  loyalty, effort and instability term where they are today, and the
//  inherited Year 103 survey that §7.5 shows on turn 1. Also the lazy seed
//  for a bare Game with no regions: a single pseudo-region carrying the
//  national shares.
//
//  Skeleton: the §2.12 table is copied in as literals per segment; the lane
//  replaces the literals with the closed-form equilibria of §2.3 and the
//  regional anchors with the §2.2 mix-weighted aggregates.
//

import Foundation

extension SocietyService {

    /// The pseudo-region a game with no regions gets.
    static let pseudoRegionId = "zone_1"

    /// §2.12's opening table in `SegmentId.allCases` order (urbanMiddle,
    /// workers, rural, youth, entrepreneurs, retirees, periphery).
    private struct OpeningRow {
        let real: Double
        let expressed: Double
        let grievance: Double
        let organization: Double
        let fear: Double
        let coverage: Double
        let restricted: Double
        let injustice: Double
    }

    private static let openingTable: [SegmentId: OpeningRow] = [
        .urbanMiddle:   OpeningRow(real: 43.8, expressed: 59.9, grievance: 55, organization: 27.3, fear: 36, coverage: 32, restricted: 2.9, injustice: 20),
        .workers:       OpeningRow(real: 41.9, expressed: 56.7, grievance: 58, organization: 34.0, fear: 32, coverage: 27, restricted: 1.6, injustice: 15),
        .rural:         OpeningRow(real: 44.2, expressed: 55.8, grievance: 56, organization: 24.8, fear: 30, coverage: 22, restricted: 1.0, injustice: 10),
        .youth:         OpeningRow(real: 33.9, expressed: 51.6, grievance: 65, organization: 33.8, fear: 32, coverage: 33, restricted: 1.2, injustice: 25),
        .entrepreneurs: OpeningRow(real: 52.1, expressed: 63.4, grievance: 46, organization: 24.2, fear: 31, coverage: 24, restricted: 8.7, injustice: 10),
        .retirees:      OpeningRow(real: 56.1, expressed: 67.8, grievance: 45, organization: 15.4, fear: 40, coverage: 25, restricted: 0.6, injustice: 5),
        .periphery:     OpeningRow(real: 20.3, expressed: 39.7, grievance: 78, organization: 30.7, fear: 50, coverage: 45, restricted: 7.3, injustice: 50),
    ]

    /// Year 104's opening state for this game. Draws no RNG.
    func bootstrap(game: Game) -> SocietyState {
        var state = SocietyState()

        for segment in SegmentId.allCases {
            guard let row = Self.openingTable[segment] else { continue }
            var fields = SegmentState()
            fields.realSupport = row.real
            fields.expressedSupport = row.expressed
            fields.grievance = row.grievance
            fields.organization = row.organization
            fields.fear = row.fear
            fields.coverage = row.coverage
            fields.restricted = row.restricted
            fields.injustice = row.injustice
            fields.withdrawal = 0
            state[segment] = fields
        }

        // National aggregates (§2.12): σ 1.54 from a gap belief of 14.3;
        // tipping point 13% (capital 13.0, national 13.25), risk 35, outlook
        // 49; IQ 50; stage quiet, all cells 0.
        state.informationQuality = 50
        state.gapBelief = 14.3
        state.cascadeRisk = 35
        state.cascadeRiskEstimate = 35
        state.cascadeRiskBand = 0
        state.cascadeOutlook = 49
        state.cascadeOutlookEstimate = 49
        state.tippingPoint = 13
        state.stage = .quiet
        state.uprisingTurns = 0
        state.holdsInRow = 0

        // The public number: what society last wrote, and the anchor sector
        // morale reads (§2.5).
        state.popularSupport0 = game.popularSupport
        state.lastPublicWritten = game.popularSupport
        state.publicShock = 0

        // Regional anchors. Loyalty from the regions as they stand; the
        // expressed, real and grievance anchors are national for now (the
        // lane weights them by each region's mix, §2.2), so every region's
        // loyalty, effort and instability term equal today's values.
        let expressedNat = nationalExpressed(state)
        let realNat = nationalReal(state)
        let grievanceNat = weighted(state) { $0.grievance }
        let emptyCells = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0.rawValue, 0.0) })

        var anchors: [(regionId: String, loyalty: Int)] = game.regions
            .map { ($0.regionId, $0.popularLoyalty) }
            .sorted { $0.regionId < $1.regionId }
        if anchors.isEmpty {
            // A bare game (tests): one pseudo-region carrying the national shares.
            anchors = [(Self.pseudoRegionId, game.popularSupport)]
        }
        for anchor in anchors {
            state.L0[anchor.regionId] = Double(anchor.loyalty)
            state.E0[anchor.regionId] = expressedNat
            state.R0[anchor.regionId] = realNat
            state.G0[anchor.regionId] = grievanceNat
            state.lastLoyaltyWritten[anchor.regionId] = anchor.loyalty
            state.effort[anchor.regionId] = Double(anchor.loyalty)
            state.regionShock[anchor.regionId] = 0
            state.regionRepression[anchor.regionId] = 0
            state.pent[anchor.regionId] = 0
            state.cells[anchor.regionId] = emptyCells
        }

        // Levers at their defaults (§2.12): welfare 2, Portal responsiveness
        // 1, equal hearing off, protest learning 5, both laws untouched.
        state.welfareLevel = 2
        state.welfareTurnsAtLevel = 0
        state.welfareExpectation = 0
        state.portalResponsiveness = 1
        state.equalHearing = false
        state.protestLearning = 5
        state.memoryFloorActive = true

        // The inherited Year 103 survey §7.5 shows on turn 1 (§2.10): each
        // segment's real support plus the survey bias (−2), its 90% band
        // (1.64σ, σ = (2 + fear/25) × 1.3, band factor 1.0 at IQ 50) widened
        // ×1.5 for staleness, dated turn 0. Not entered in `surveyTurns`, so
        // the cooldown and the IQ bonus ignore it, and never valid this turn.
        for segment in SegmentId.allCases {
            let fields = state[segment]
            let sigma = (2 + fields.fear / 25) * 1.3
            state.readings.append(SocietyReading(
                turn: 0,
                instrument: .survey,
                field: .realSupport,
                segment: segment.rawValue,
                regionId: nil,
                value: fields.realSupport - 2,
                halfWidth: 1.64 * sigma * 1.5,
                biasNote: SocietyInstrument.survey.biasNote
            ))
        }

        return state
    }
}
