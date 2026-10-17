//
//  EmergencyDecree.swift
//  Nomenklatura
//
//  Phase 3.8: the Chairman's active response toolkit when the supply chain
//  breaks. Each decree has a clear political cost and a targeted relief
//  effect. Decrees are gated to situations where they make sense: you
//  can't procure grain you don't have a grain crisis for. The six Year 104
//  decrees keep their slots' gates and numbers; their four-cost hooks
//  (§1.5) belong to the engine.
//

import Foundation

enum EmergencyDecree: String, CaseIterable, Codable, Identifiable {
    case compulsoryProcurement
    case emergencyEnergyPurchase
    case grayComponentChannel
    case stateReserveRelease
    case grayMarketTolerance
    case rollingPowerRationing

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .compulsoryProcurement:    return "Compulsory Procurement"
        case .emergencyEnergyPurchase:  return "Emergency Energy Purchase"
        case .grayComponentChannel:     return "Gray Component Channel"
        case .stateReserveRelease:      return "Release the State Reserve"
        case .grayMarketTolerance:      return "Suspend Platform Enforcement"
        case .rollingPowerRationing:    return "Rolling Power Rationing"
        }
    }

    var description: String {
        switch self {
        case .compulsoryProcurement:
            return "Procure grain through the farm-payment app at the state price, by order. The granaries fill; the counties pad to meet quota; the countryside seethes."
        case .emergencyEnergyPurchase:
            return "Buy premium energy from Korvath or Aurenne through the trading houses. The treasury bleeds; the fabs and the data campuses stay lit."
        case .grayComponentChannel:
            return "Bring chips in through Tamaran shell companies and strip them from consumer lines. The fabs keep running; the brokers are well connected; phones vanish from the shops."
        case .stateReserveRelease:
            return "Empty the strategic depots to plug current deficits. Immediate relief; the next crisis starts from nothing."
        case .grayMarketTolerance:
            return "Stop the platforms from delisting unlicensed traders and freezing their accounts. Goods flow outside the ledger; the finance layer goes blind."
        case .rollingPowerRationing:
            return "Households dark, fabs and data campuses lit. Industrial throughput preserved; the people charge their phones at work."
        }
    }

    /// Treasury cost (negative = costs treasury). 0 if the decree pays in
    /// political capital instead of money.
    var treasuryCost: Int {
        switch self {
        case .compulsoryProcurement:    return -5
        case .emergencyEnergyPurchase:  return -15
        case .grayComponentChannel:     return -3
        case .stateReserveRelease:      return 0
        case .grayMarketTolerance:      return 5   // the traders' cut
        case .rollingPowerRationing:    return 0
        }
    }

    /// Political stat changes applied immediately when the decree fires.
    var statEffects: [String: Int] {
        switch self {
        case .compulsoryProcurement:
            return ["popularSupport": -8, "stability": -3]
        case .emergencyEnergyPurchase:
            return ["internationalStanding": -2]
        case .grayComponentChannel:
            return ["popularSupport": -10, "eliteLoyalty": 3, "stability": -2]
        case .stateReserveRelease:
            return ["militaryLoyalty": -3]
        case .grayMarketTolerance:
            return ["stability": -5, "popularSupport": 2]
        case .rollingPowerRationing:
            return ["popularSupport": -5, "militaryLoyalty": 2]
        }
    }

    /// Strategic resource changes applied immediately. Positive = added
    /// to reserves; negative = drawn from reserves.
    var resourceEffects: [StrategicResource: Int] {
        switch self {
        case .compulsoryProcurement:    return [.grain: 30]
        case .emergencyEnergyPurchase:  return [.energy: 25]
        case .grayComponentChannel:     return [.components: 20]
        case .stateReserveRelease:      return [.components: 15, .energy: 15, .grain: 15]
        case .grayMarketTolerance:      return [.grain: 12, .energy: 10]
        case .rollingPowerRationing:    return [.energy: 15]
        }
    }

    /// Whether this decree is available given current game state. Each
    /// decree requires a specific kind of crisis to be reachable, so the
    /// player can't spam them outside of genuine emergencies.
    func isAvailable(in game: Game) -> Bool {
        let reserves = game.strategicReserves
        switch self {
        case .compulsoryProcurement:
            return (reserves[.grain] ?? 0) <= 5
        case .emergencyEnergyPurchase:
            return (reserves[.energy] ?? 0) <= 5 && game.treasury >= 15
        case .grayComponentChannel:
            return (reserves[.components] ?? 0) <= 0
        case .stateReserveRelease:
            // Only when a multi-resource crisis exists
            let deficitCount = StrategicResource.allCases
                .filter { (reserves[$0] ?? 0) <= 0 }.count
            return deficitCount >= 2
        case .grayMarketTolerance:
            return (reserves[.grain] ?? 0) <= 5 || (reserves[.energy] ?? 0) <= 5
        case .rollingPowerRationing:
            return (reserves[.energy] ?? 0) <= 5
        }
    }

    var lockReason: String {
        switch self {
        case .compulsoryProcurement:
            return "Available only during a grain crisis (≤ 5 reserves)."
        case .emergencyEnergyPurchase:
            return "Available only during an energy crisis (≤ 5 reserves). Requires ≥ 15 treasury for the purchase."
        case .grayComponentChannel:
            return "Available only when component reserves are exhausted."
        case .stateReserveRelease:
            return "Available only when 2+ resources are simultaneously in deficit."
        case .grayMarketTolerance:
            return "Available only during a grain or energy shortage (≤ 5 reserves)."
        case .rollingPowerRationing:
            return "Available only during an energy crisis (≤ 5 reserves)."
        }
    }
}
