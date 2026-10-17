//
//  DynamicEventResponseService.swift
//  Nomenklatura
//
//  The one place a chosen dynamic-event response takes effect. The Desk
//  popup (DeskView.handleDynamicEventDismissed) and the simulation harness
//  both call apply(_:game:), so headless play runs exactly what a tap does.
//
//  A response whose id names the thing that raised it is routed to the
//  service that owns that thing: a regional crisis response acts on its
//  region, an international one on its country, a trade proposal response
//  on the trade ledger. Any other response applies its card effects to
//  national stats.
//

import Foundation

/// Where a dynamic-event response takes effect, carried in its id as
/// "<domain>:<action>:<subjectId>[:<suffix>]" (the suffix only keeps ids
/// unique; region and country ids contain no colons).
enum EventResponseRoute: Equatable {
    case regional(action: String, regionId: String)
    case international(action: String, countryId: String)
    case trade(action: String, countryId: String)

    /// Card keys that act on the response's country rather than on a national stat.
    static let diplomaticTensionKey = "diplomaticTension"
    static let relationshipKey = "relationship"

    func responseId(suffix: String? = nil) -> String {
        let base: String
        switch self {
        case .regional(let action, let regionId): base = "regional:\(action):\(regionId)"
        case .international(let action, let countryId): base = "intl:\(action):\(countryId)"
        case .trade(let action, let countryId): base = "trade:\(action):\(countryId)"
        }
        guard let suffix, !suffix.isEmpty else { return base }
        return "\(base):\(suffix)"
    }

    init?(responseId: String) {
        // Trade proposals queued by saves from before routing existed.
        for (prefix, action) in [("accept_trade_", "accept"), ("reject_trade_", "decline")]
            where responseId.hasPrefix(prefix) {
            let countryId = String(responseId.dropFirst(prefix.count))
            guard !countryId.isEmpty else { return nil }
            self = .trade(action: action, countryId: countryId)
            return
        }

        let parts = responseId.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3, !parts[1].isEmpty, !parts[2].isEmpty else { return nil }
        switch parts[0] {
        case "regional": self = .regional(action: parts[1], regionId: parts[2])
        case "intl": self = .international(action: parts[1], countryId: parts[2])
        case "trade": self = .trade(action: parts[1], countryId: parts[2])
        default: return nil
        }
    }
}

@MainActor
final class DynamicEventResponseService {
    static let shared = DynamicEventResponseService()
    private init() {}

    /// Apply the player's chosen response: its routed consequences (or its
    /// flat card effects) and its flags.
    func apply(_ response: EventResponse, game: Game) {
        switch EventResponseRoute(responseId: response.id) {
        case .regional(let action, let regionId)?:
            if let region = game.regions.first(where: { $0.regionId == regionId }),
               let kind = RegionalCrisisResponse(rawValue: action) {
                RegionSecessionService.shared.applyCrisisResponse(kind, to: region, cardEffects: response.effects, game: game)
            } else {
                game.applyStatEffects(nationalEffects(response.effects))
            }

        case .international(_, let countryId)?:
            if let country = game.country(withId: countryId) {
                applyCountryEffects(response.effects, to: country, game: game)
            } else {
                game.applyStatEffects(nationalEffects(response.effects))
            }

        case .trade(let action, let countryId)?:
            if let country = game.country(withId: countryId) {
                applyCountryEffects(response.effects, to: country, game: game)
                if action == "accept" {
                    TradeService.shared.signTradeAgreement(with: country, game: game)
                }
            } else {
                game.applyStatEffects(nationalEffects(response.effects))
            }

        case nil:
            game.applyStatEffects(nationalEffects(response.effects))
        }

        if let flag = response.setsFlag, !game.flags.contains(flag) {
            game.flags.append(flag)
        }
        if let flag = response.removesFlag {
            game.flags.removeAll { $0 == flag }
        }
    }

    /// A card's effects on one country (its tension and relationship) and on
    /// the nation (everything else).
    func applyCountryEffects(_ effects: [String: Int], to country: ForeignCountry, game: Game) {
        if let tension = effects[EventResponseRoute.diplomaticTensionKey], tension != 0 {
            country.diplomaticTension = max(0, min(100, country.diplomaticTension + tension))
        }
        if let relationship = effects[EventResponseRoute.relationshipKey], relationship != 0 {
            country.modifyRelationship(by: relationship)
        }
        game.applyStatEffects(nationalEffects(effects))
    }

    /// The card effects that move national stats (country-scoped keys need a
    /// subject, so a response that lost its country drops them).
    private func nationalEffects(_ effects: [String: Int]) -> [String: Int] {
        effects.filter {
            $0.key != EventResponseRoute.diplomaticTensionKey && $0.key != EventResponseRoute.relationshipKey
        }
    }
}
