//
//  MinistryEconomy.swift
//  Nomenklatura
//
//  The nomenklatura board's economic posts drive the economy. Every sector
//  answers to a post on the board — its minister on the Council of
//  Ministers, or the premier for sectors without a ministry of their own —
//  and the holder's competence and corruption set the sector's efficiency
//  drift, how much of its investment actually arrives, and how often its
//  returns are padded. Beyond the sectors: Agriculture sets grain
//  extraction, Finance the treasury's leakage and the credit-overheating
//  warning, the Gosplan chair the pressure to pad, Internal Affairs the
//  order in the regions.
//
//  Pure reads of the board: EconomyService, the supply chain,
//  RegionSecessionService, EconomicActionService and the Gosplan screens all
//  ask here, so what the screen promises is what the turn applies. With no
//  board seated (bare test games) every effect is neutral.
//

import Foundation

/// Who runs an economic post right now.
enum MinistryHolder {
    /// No board seated — ministerial effects are neutral.
    case noBoard
    /// The post is empty, or its holder is suspended under investigation.
    case vacant
    case held(GameCharacter)

    var character: GameCharacter? {
        if case .held(let character) = self { return character }
        return nil
    }
}

/// What a sector's ministry does to it each turn.
struct MinistryEffect {
    let sector: EconomicSector
    let postId: String
    let postTitle: String
    /// nil when the ministry is vacant.
    let holder: GameCharacter?
    /// Efficiency points per turn on top of the sector's drift to target.
    let efficiencyDrift: Int
    /// Share (%) of the sector's investment inflow that arrives.
    let investmentPercent: Int
    /// Per-turn chance (%) the ministry pads the sector's returns, before
    /// the Gosplan chair's pressure.
    let paddingChance: Int

    var isVacant: Bool { holder == nil }

    /// "Minister Kolvesk: efficiency +2/turn" — the line the Gosplan screens show.
    var headline: String {
        let drift = efficiencyDrift >= 0 ? "+\(efficiencyDrift)" : "\(efficiencyDrift)"
        guard let holder else { return "\(postTitle) vacant: efficiency \(drift)/turn" }
        return "\(holder.name): efficiency \(drift)/turn"
    }
}

enum MinistryEconomy {

    // MARK: - Posts

    static let financePostId = "finance"
    static let agriculturePostId = "agriculture"
    static let internalAffairsPostId = "internal_affairs"
    static let gosplanPostId = "gosplan_chair"

    /// The board post answerable for a sector. Mining reports to Heavy
    /// Industry (ore for the mills); light industry, construction and
    /// transport have no ministry on the board and answer to the premier.
    static func postId(for sector: EconomicSector) -> String {
        switch sector {
        case .heavyIndustry, .mining: return "heavy_industry"
        case .agriculture: return agriculturePostId
        case .energy: return "energy"
        case .defense: return "defense_industry"
        case .lightIndustry, .construction, .transport: return "premier"
        }
    }

    static func occupancy(of postId: String, in game: Game) -> MinistryHolder {
        let service = NomenklaturaService.shared
        guard service.board(in: game) != nil else { return .noBoard }
        if let holder = service.holder(of: postId, in: game) { return .held(holder) }
        return .vacant
    }

    // MARK: - Sector ministries

    /// The ministry's effect on a sector, or nil with no board seated.
    static func effect(for sector: EconomicSector, in game: Game) -> MinistryEffect? {
        let postId = postId(for: sector)
        let title = NomenklaturaCatalog.post(postId)?.title ?? "The ministry"
        switch occupancy(of: postId, in: game) {
        case .noBoard:
            return nil
        case .vacant:
            return MinistryEffect(
                sector: sector, postId: postId, postTitle: title, holder: nil,
                efficiencyDrift: BalanceConfig.vacantMinistryEfficiencyDrift,
                investmentPercent: BalanceConfig.vacantMinistryInvestmentPercent,
                paddingChance: 0
            )
        case .held(let minister):
            return MinistryEffect(
                sector: sector, postId: postId, postTitle: title, holder: minister,
                efficiencyDrift: efficiencyDrift(competence: minister.personalityCompetent, corruption: minister.personalityCorrupt),
                investmentPercent: investmentPercent(competence: minister.personalityCompetent, corruption: minister.personalityCorrupt),
                paddingChance: paddingChance(competence: minister.personalityCompetent, corruption: minister.personalityCorrupt)
                    + paddingTerms(for: sector, in: game)
            )
        }
    }

    // MARK: - Padding order terms (design §10.4.2)

    /// One standing order on a ministry's padding chance: the Meter Check's
    /// "+5 for 6 turns on the checked post's other sectors", the Ministry
    /// Audit's backlash, the Statistics Order, the Dashboard Session. Saved
    /// JSON-encoded (sorted keys) under `game.variables["ministry_padding_terms"]`,
    /// keyed by `source`, so a repeat from the same source refreshes rather
    /// than stacks.
    struct PaddingOrderTerm: Codable, Equatable {
        var source: String
        /// The post it bears on; nil for every ministry.
        var postId: String? = nil
        /// A sector of that post it spares (the Meter Check's checked sector).
        var excludedSector: String? = nil
        var amount: Int
        /// Live while `turn < untilTurn`; nil while in force indefinitely
        /// (the Statistics Order).
        var untilTurn: Int? = nil

        func applies(to sector: EconomicSector, turn: Int) -> Bool {
            if let untilTurn, turn >= untilTurn { return false }
            if let postId, postId != MinistryEconomy.postId(for: sector) { return false }
            if let excludedSector, excludedSector == sector.rawValue { return false }
            return true
        }
    }

    static let paddingTermsKey = "ministry_padding_terms"

    /// The order terms on a sector's ministry, summed in sorted source order
    /// and capped at `econPaddingOrderTermCap`. Added to the minister's own
    /// chance in `effect(for:in:)`; the Plan Office pressure, §4.6's line and
    /// §5.8's growth weight are separate terms in `processMinistryPadding`.
    static func paddingTerms(for sector: EconomicSector, in game: Game) -> Int {
        let terms = paddingOrderTerms(in: game)
        let sum = terms.keys.sorted().reduce(0) { total, key in
            guard let term = terms[key], term.applies(to: sector, turn: game.turnNumber) else { return total }
            return total + term.amount
        }
        return min(BalanceConfig.econPaddingOrderTermCap, max(0, sum))
    }

    /// Every stored order term, live or not, by source.
    static func paddingOrderTerms(in game: Game) -> [String: PaddingOrderTerm] {
        guard let raw = game.variables[paddingTermsKey], let data = raw.data(using: .utf8),
              let terms = try? JSONDecoder().decode([String: PaddingOrderTerm].self, from: data) else { return [:] }
        return terms
    }

    /// Write (or refresh) an order term. Expired entries are dropped on the way.
    static func setPaddingTerm(_ term: PaddingOrderTerm, in game: Game) {
        var terms = paddingOrderTerms(in: game).filter { $0.value.untilTurn.map { $0 > game.turnNumber } ?? true }
        terms[term.source] = term
        savePaddingOrderTerms(terms, in: game)
    }

    static func removePaddingTerm(source: String, in game: Game) {
        var terms = paddingOrderTerms(in: game)
        guard terms.removeValue(forKey: source) != nil else { return }
        savePaddingOrderTerms(terms, in: game)
    }

    private static func savePaddingOrderTerms(_ terms: [String: PaddingOrderTerm], in game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if terms.isEmpty {
            game.variables[paddingTermsKey] = nil
        } else if let data = try? encoder.encode(terms), let raw = String(data: data, encoding: .utf8) {
            game.variables[paddingTermsKey] = raw
        }
    }

    static func efficiencyDrift(competence: Int, corruption: Int) -> Int {
        let raw = (competence - 50) / BalanceConfig.ministerCompetenceDriftDivisor
            - excessCorruption(corruption) / BalanceConfig.ministerCorruptionDriftDivisor
        return clamp(raw, -BalanceConfig.ministerDriftCap, BalanceConfig.ministerDriftCap)
    }

    static func investmentPercent(competence: Int, corruption: Int) -> Int {
        let raw = 100 + (competence - 50) / BalanceConfig.ministerInvestmentCompetenceDivisor
            - excessCorruption(corruption) / BalanceConfig.ministerInvestmentCorruptionDivisor
        return clamp(raw, BalanceConfig.ministerInvestmentPercentMin, BalanceConfig.ministerInvestmentPercentMax)
    }

    static func paddingChance(competence: Int, corruption: Int) -> Int {
        max(0, (corruption + (100 - competence)) / BalanceConfig.ministerPaddingChanceDivisor)
    }

    /// Success-roll multiplier for an economic action worked through a
    /// sector's ministry: the minister's competence, a penalty while the
    /// ministry is vacant, and the Gosplan chief's competence with no board.
    static func executionModifier(for sector: EconomicSector, in game: Game) -> Double {
        switch occupancy(of: postId(for: sector), in: game) {
        case .held(let minister): return minister.competenceSuccessModifier
        case .vacant: return BalanceConfig.vacantMinistryRollModifier
        case .noBoard: return bureauChief(for: "economicPlanning", in: game)?.competenceSuccessModifier ?? 1.0
        }
    }

    // MARK: - Gosplan

    /// Extra padding chance (%) on every ministry and region: a weak or
    /// corrupt planning chief sets targets nobody can meet honestly; a
    /// competent one sets plans that can be met on the level.
    static func gosplanPressure(in game: Game) -> Int {
        switch occupancy(of: gosplanPostId, in: game) {
        case .noBoard: return 0
        case .vacant: return BalanceConfig.vacantGosplanPressure
        case .held(let chair):
            let raw = (50 - chair.personalityCompetent) / BalanceConfig.gosplanPressureCompetenceDivisor
                + (chair.personalityCorrupt - 50) / BalanceConfig.gosplanPressureCorruptionDivisor
            return clamp(raw, -BalanceConfig.gosplanPressureCap, BalanceConfig.gosplanPressureCap)
        }
    }

    // MARK: - Agriculture and the grain belt

    /// Grain extraction (%) set by the Minister of Agriculture.
    static func agricultureGrainPercent(in game: Game) -> Int {
        switch occupancy(of: agriculturePostId, in: game) {
        case .noBoard: return 100
        case .vacant: return BalanceConfig.vacantAgricultureGrainPercent
        case .held(let minister):
            let raw = 100 + (minister.personalityCompetent - 50) / BalanceConfig.agricultureGrainCompetenceDivisor
                - excessCorruption(minister.personalityCorrupt) / BalanceConfig.agricultureGrainCorruptionDivisor
            return clamp(raw, BalanceConfig.agricultureGrainPercentMin, BalanceConfig.agricultureGrainPercentMax)
        }
    }

    /// Grain extraction (%) from one region: its farm output and its first
    /// secretary's competence. Neutral (100) with no board seated.
    static func regionalGrainPercent(for region: Region, in game: Game) -> Int {
        guard NomenklaturaService.shared.board(in: game) != nil else { return 100 }
        let farmPercent = BalanceConfig.regionGrainBasePercent
            + region.agriculturalOutput * BalanceConfig.regionGrainOutputWeight / 100
        let governorPercent = region.governor.map { 100 + ($0.competence - 50) / BalanceConfig.governorGrainCompetenceDivisor }
            ?? BalanceConfig.vacantGovernorGrainPercent
        return farmPercent * governorPercent / 100
    }

    // MARK: - Finance

    /// Leak (%) applied to the treasury's inefficiency term.
    static func financeLeakPercent(in game: Game) -> Int {
        switch occupancy(of: financePostId, in: game) {
        case .noBoard: return 0
        case .vacant: return BalanceConfig.vacantFinanceLeakPercent
        case .held(let minister):
            let raw = 100 - (minister.personalityCompetent - 50) * BalanceConfig.financeLeakCompetenceWeight
                + excessCorruption(minister.personalityCorrupt) * BalanceConfig.financeLeakCorruptionWeight
            return clamp(raw, 0, BalanceConfig.financeLeakPercentMax)
        }
    }

    /// Treasury lost each turn to waste and theft: the instability-driven
    /// inefficiency, scaled by how well the Ministry of Finance guards the
    /// books. This is the "Inefficiency" line of the economic report and it
    /// is really charged. Zero with no board seated.
    static func treasuryLeakage(in game: Game) -> Int {
        let inefficiency = max(0, (100 - game.stability) / BalanceConfig.corruptionStabilityDivisor)
        return inefficiency * financeLeakPercent(in: game) / 100
    }

    /// Credit-gauge level at which the Ministry of Finance warns you, or nil
    /// when nobody is there to warn.
    static func creditWarningThreshold(in game: Game) -> Int? {
        guard case .held(let minister) = occupancy(of: financePostId, in: game) else { return nil }
        let raw = BalanceConfig.financeWarningBase
            - (minister.personalityCompetent - 50) / 2
            + excessCorruption(minister.personalityCorrupt) / 2
        return clamp(raw, 30, 100)
    }

    // MARK: - Internal Affairs

    /// Shift to every region's instability score: the militia keeps order,
    /// or sells it.
    static func internalAffairsInstability(in game: Game) -> Int {
        switch occupancy(of: internalAffairsPostId, in: game) {
        case .noBoard: return 0
        case .vacant: return BalanceConfig.vacantInternalAffairsInstability
        case .held(let minister):
            let raw = (50 - minister.personalityCompetent) / BalanceConfig.internalAffairsCompetenceDivisor
                + excessCorruption(minister.personalityCorrupt) / BalanceConfig.internalAffairsCorruptionDivisor
            return clamp(raw, -BalanceConfig.internalAffairsCap, BalanceConfig.internalAffairsCap)
        }
    }

    // MARK: - Helpers

    private static func excessCorruption(_ corruption: Int) -> Int {
        max(0, corruption - BalanceConfig.ministerCorruptionFloor)
    }

    private static func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        max(low, min(high, value))
    }
}

// MARK: - Ministry padding (the sector half of the Growth Tournament)

extension Game {
    /// Points a ministry has padded onto its sector's reported output.
    func sectorDistortion(for sector: EconomicSector) -> Int {
        intVariable("sector_distortion_\(sector.rawValue)")
    }

    func setSectorDistortion(_ value: Int, for sector: EconomicSector) {
        setIntVariable("sector_distortion_\(sector.rawValue)", max(0, value))
    }

    /// Output the ministry REPORTS: the real figure plus its padding. The
    /// Five-Year Plan is reviewed on these numbers.
    func reportedSectorOutput(for sector: EconomicSector) -> Int {
        min(100, sectorPerformance(for: sector).actualOutput + sectorDistortion(for: sector))
    }
}
