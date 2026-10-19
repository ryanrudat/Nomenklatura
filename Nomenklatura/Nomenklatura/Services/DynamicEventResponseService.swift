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
//  on the trade ledger. The control-state routes (design §8.3: society,
//  surveillance, firms, reach abroad, thought work) go to whichever owner
//  registered for the domain in ControlRouteHandlers. Any other response
//  applies its card effects to national stats.
//
//  A climax dismissed without an answer applies the event's
//  defaultResponseId (design §7.4.4) through applyDefaultResponse(for:game:).
//

import Foundation

/// Where a dynamic-event response takes effect, carried in its id as
/// "<domain>:<action>:<subjectId>[:<suffix>]" (the suffix only keeps ids
/// unique; region, country, zone, firm and exile ids contain no colons).
/// Thought-work ids carry their domain in the first part instead:
/// "tw_<action>:<subjectId>[:<suffix>]", or a bare "tw_<action>" for a storm
/// with no subject (§4.8's "Patriots against capitulation"), which parses as
/// the national subject.
enum EventResponseRoute: Equatable {
    case regional(action: String, regionId: String)
    case international(action: String, countryId: String)
    case trade(action: String, countryId: String)
    // Control-state routes (design §8.3). Each is answered by the owner that
    // registered for its domain in ControlRouteHandlers.
    case society(action: String, subjectId: String)        // §2: the Square, surveys ("society:square_force:zone_1")
    case surveillance(action: String, subjectId: String)   // §3: demands, breaches, escalation memos, stage decisions
    case firm(action: String, firmId: String)              // §6: outages, defiance, lobbying, flight; "concord" for the controls shock
    case abroad(action: String, exileId: String)           // §6.6: reach abroad
    case thoughtWork(action: String, subjectId: String)    // §4: storms, rumors, suppressed topics ("tw_<action>:<subjectId>")

    /// The control-state domains, keyed by the prefix their response ids carry.
    enum ControlDomain: String, CaseIterable {
        case society
        case surveillance = "srv"
        case firm
        case abroad
        case thoughtWork = "tw"
    }

    /// Card keys that act on the response's country rather than on a national stat.
    static let diplomaticTensionKey = "diplomaticTension"
    static let relationshipKey = "relationship"

    /// The subject a bare "tw_<action>" id carries: the whole nation, not a
    /// topic or a zone. Owners compare against it rather than the literal.
    static let nationalSubject = "national"

    private static let thoughtWorkPrefix = "tw_"

    /// The domain of a control-state route; nil for the three legacy routes.
    var controlDomain: ControlDomain? {
        switch self {
        case .regional, .international, .trade: return nil
        case .society: return .society
        case .surveillance: return .surveillance
        case .firm: return .firm
        case .abroad: return .abroad
        case .thoughtWork: return .thoughtWork
        }
    }

    /// The action and subject parts, for every route.
    var parts: (action: String, subjectId: String) {
        switch self {
        case .regional(let action, let id), .international(let action, let id), .trade(let action, let id),
             .society(let action, let id), .surveillance(let action, let id), .firm(let action, let id),
             .abroad(let action, let id), .thoughtWork(let action, let id):
            return (action, id)
        }
    }

    func responseId(suffix: String? = nil) -> String {
        let base: String
        switch self {
        case .regional(let action, let regionId): base = "regional:\(action):\(regionId)"
        case .international(let action, let countryId): base = "intl:\(action):\(countryId)"
        case .trade(let action, let countryId): base = "trade:\(action):\(countryId)"
        case .society(let action, let subjectId): base = "society:\(action):\(subjectId)"
        case .surveillance(let action, let subjectId): base = "srv:\(action):\(subjectId)"
        case .firm(let action, let firmId): base = "firm:\(action):\(firmId)"
        case .abroad(let action, let exileId): base = "abroad:\(action):\(exileId)"
        case .thoughtWork(let action, let subjectId): base = "\(Self.thoughtWorkPrefix)\(action):\(subjectId)"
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

        // "tw_<action>:<subjectId>": the domain and the action share the first
        // part. A bare "tw_<action>" (no colon) names no subject, so the
        // storm is national; it is still a route, never a national card.
        if parts[0].hasPrefix(Self.thoughtWorkPrefix) {
            let action = String(parts[0].dropFirst(Self.thoughtWorkPrefix.count))
            guard !action.isEmpty else { return nil }
            if parts.count == 1 {
                self = .thoughtWork(action: action, subjectId: Self.nationalSubject)
                return
            }
            guard !parts[1].isEmpty else { return nil }
            self = .thoughtWork(action: action, subjectId: parts[1])
            return
        }

        guard parts.count >= 3, !parts[1].isEmpty, !parts[2].isEmpty else { return nil }
        switch parts[0] {
        case "regional": self = .regional(action: parts[1], regionId: parts[2])
        case "intl": self = .international(action: parts[1], countryId: parts[2])
        case "trade": self = .trade(action: parts[1], countryId: parts[2])
        case ControlDomain.society.rawValue: self = .society(action: parts[1], subjectId: parts[2])
        case ControlDomain.surveillance.rawValue: self = .surveillance(action: parts[1], subjectId: parts[2])
        case ControlDomain.firm.rawValue: self = .firm(action: parts[1], firmId: parts[2])
        case ControlDomain.abroad.rawValue: self = .abroad(action: parts[1], exileId: parts[2])
        default: return nil
        }
    }
}

// MARK: - Control-state route owners (design §8.3)

/// The owners of the control-state routes register here (P1 society, P2
/// surveillance, P3 thought work, P5 firms and abroad), so apply(_:game:)
/// dispatches by domain without knowing the services, and the Desk and the
/// harness need no new call per owner. A handler owns the whole answer, the
/// card's effects included, as RegionSecessionService.applyCrisisResponse
/// takes cardEffects. A route with no owner yet logs and does nothing.
///
/// Register from a point that runs in every process before any event can be
/// answered (game creation and the load path, or app start), not from a
/// lazy `shared` init: a saved queue can hold a society: event that the Desk
/// pops before anything has touched SocietyService in this launch, and an
/// unregistered route drops the answer.
enum ControlRouteHandlers {
    typealias Handler = (_ action: String, _ subjectId: String, _ response: EventResponse, _ game: Game) -> Void

    private static var handlers: [EventResponseRoute.ControlDomain: Handler] = [:]

    /// Register the owner of a domain; a second registration replaces the first.
    static func register(_ domain: EventResponseRoute.ControlDomain, _ handler: @escaping Handler) {
        handlers[domain] = handler
    }

    static func unregister(_ domain: EventResponseRoute.ControlDomain) {
        handlers[domain] = nil
    }

    static func isRegistered(_ domain: EventResponseRoute.ControlDomain) -> Bool {
        handlers[domain] != nil
    }

    /// Hand a control-state response to its owner. Returns false, after
    /// logging, when the route is not a control route or has no owner yet.
    @discardableResult
    static func dispatch(_ route: EventResponseRoute, response: EventResponse, game: Game) -> Bool {
        guard let domain = route.controlDomain else { return false }
        guard let handler = handlers[domain] else {
            print("[ControlRoutes] No owner registered for the \(domain.rawValue) route; \(response.id) ignored")
            return false
        }
        let parts = route.parts
        handler(parts.action, parts.subjectId, response, game)
        return true
    }
}

@MainActor
final class DynamicEventResponseService {
    static let shared = DynamicEventResponseService()
    private init() {}

    /// Apply the player's chosen response: its routed consequences (or its
    /// flat card effects) and its flags.
    func apply(_ response: EventResponse, game: Game) {
        // Recorded under the answer (Cause.swift), unless the caller already
        // opened a cause naming it (an event's title, an Agenda issue, a move).
        let named = game.currentCause.map { $0.kind != .night } ?? false
        if !named { game.pushCause(.eventAnswer(response, game: game)) }
        defer { if !named { game.popCause() } }

        let route = EventResponseRoute(responseId: response.id)
        switch route {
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

        case .society?, .surveillance?, .firm?, .abroad?, .thoughtWork?:
            // Control-state routes: the registered owner applies the answer,
            // card effects included. Until it registers, the route logs and
            // does nothing (design §8.3). A saved Square card can be popped
            // before any society step of this launch, so the society owner
            // registers itself here as well (idempotent).
            if case .society? = route { SocietyService.ensureRegistered() }
            if let route {
                ControlRouteHandlers.dispatch(route, response: response, game: game)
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

    // MARK: - Dismissal defaults (design §7.4.4)

    /// The response a dismissal applies: the event's defaultResponseId
    /// resolved against its options. nil when the event has no default, or
    /// names one it does not carry.
    func defaultResponse(for event: DynamicEvent) -> EventResponse? {
        guard let id = event.defaultResponseId else { return nil }
        guard let response = event.responseOptions?.first(where: { $0.id == id }) else {
            print("[EventDefaults] \(event.title) names default response \(id) but carries no such option")
            return nil
        }
        return response
    }

    /// Apply the event's default response, when it has one, through the same
    /// path a tap takes (TurnCoordinator.applyDynamicEventResponse: routed
    /// effects, flags, then the board's responses). The Desk and the harness
    /// resolve the default themselves (response ?? defaultResponse(for:)) so
    /// it rides their normal answer path; this is for a caller with no path of
    /// its own, such as an expiry sweep. Returns the response applied, so the
    /// caller can keep its own bookkeeping (journal, cooldowns).
    @discardableResult
    func applyDefaultResponse(for event: DynamicEvent, game: Game) -> EventResponse? {
        guard let response = defaultResponse(for: event) else { return nil }
        // Recorded as "Left unanswered: <event title>" (Cause.swift).
        game.withCause(.eventDefault(event, response: response, game: game)) {
            TurnCoordinator.shared.applyDynamicEventResponse(response, game: game)
        }
        return response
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
