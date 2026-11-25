//
//  AgendaBuilder.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): the day's Agenda, 2–4 decisions a
//  person brings to the Chairman (CORE_LOOP_REDESIGN.md §2 beat 2).
//
//  Three sources, in this order:
//  - the storyline's issues (StorylineService, authored);
//  - the turn's scenario, adapted (turn 1 is the introduction);
//  - one desk document, adapted: one that needs a decision and drafts no
//    Grid order, chosen once a turn (TodayService). A second document fills
//    in only when the day would otherwise bring fewer than two decisions.
//  Answered issues drop out. At most four show; a document cut by the cap
//  was never shown, so it is filed, not neglected.
//
//  Adapting an option names who gains and who loses (StakeholderTable), its
//  stat effects as named costs and gains, and its other costs in words.
//  No option is pure upside.
//
//  Building the Agenda draws no RNG and writes nothing.
//

import Foundation

@MainActor
enum AgendaBuilder {
    static let maxIssues = 4
    static let minIssues = 2

    // MARK: The Agenda

    /// Today's open issues.
    static func build(
        game: Game,
        storyline: [AgendaIssue],
        scenario: TodayScenarioRecord?,
        scenarioPending: Bool,
        documents: [DeskDocument],
        answered: [TodayAnsweredIssue]
    ) -> [AgendaIssue] {
        let answeredIds = Set(answered.map(\.issueId))
        var open: [AgendaIssue] = storyline.filter { !answeredIds.contains($0.id) }

        if let scenario, let issue = scenarioIssue(scenario, game: game), !answeredIds.contains(issue.id) {
            open.append(issue)
        }

        // The day's planned size: what is open, what was answered, and a
        // scenario still on its way. The filler document joins only when
        // the day was planned short, so answering never conjures a new one.
        let active = Set(DocumentQueueService.shared.getActiveDocuments(for: game).map(\.id))
        let documentIssues = documents.map { document -> AgendaIssue? in
            guard active.contains(document.id) else { return nil }
            return documentIssue(document, game: game)
        }
        // The day's plan was sized at the start of the day (TodayService.
        // planDocuments): every planned document still open joins, so
        // answering never conjures a new one.
        for issue in documentIssues.compactMap({ $0 }) where !answeredIds.contains(issue.id) {
            open.append(issue)
        }

        return Array(open.prefix(maxIssues))
    }

    // MARK: Documents

    /// The documents the day can bring, best first: needs a decision and
    /// drafts no Grid order, then needs a decision, then any with options.
    /// Within a tier, the desk's own order (urgency, then age).
    static func documentCandidates(game: Game) -> [DeskDocument] {
        let documents = DocumentQueueService.shared.getActiveDocuments(for: game).filter { !$0.options.isEmpty }
        func tier(_ document: DeskDocument) -> Int {
            guard document.requiresDecision else { return 2 }
            return document.options.contains { $0.gridAction != nil } ? 1 : 0
        }
        return documents.enumerated()
            .sorted { lhs, rhs in
                let left = tier(lhs.element), right = tier(rhs.element)
                if left != right { return left < right }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// The document's issue id. Keyed on what the seeded generator decides
    /// (arrival turn and title), never the document's random UUID, so the
    /// decision's cause id is the same on every run of a seed.
    static func documentIssueId(_ document: DeskDocument) -> String {
        "document:\(stableDocumentKey(document))"
    }

    /// A document's run-stable key: its arrival turn and title.
    static func stableDocumentKey(_ document: DeskDocument) -> String {
        "\(document.turnReceived):\(document.title)"
    }

    static func documentIssue(_ document: DeskDocument, game: Game) -> AgendaIssue? {
        let options = document.options
        guard !options.isEmpty else { return nil }
        let presenter = documentPresenter(document, game: game)
        var body = document.bodyText
        if let footnote = document.footnoteText, !footnote.isEmpty {
            body += "\n\n" + footnote
        }
        let parentTitle = document.parentDocumentId.flatMap { parentId in
            game.deskDocuments.first { $0.id.uuidString == parentId }?.title
        }
        return AgendaIssue(
            id: documentIssueId(document),
            source: .document,
            sourceId: document.id.uuidString,
            presenterId: presenter?.templateId,
            presenterName: presenter?.name ?? document.sender,
            presenterTitle: document.senderTitle ?? presenter?.title,
            title: document.title,
            body: body,
            options: options.map { adaptDocumentOption($0, document: document, presenter: presenter, game: game) },
            followUpTo: parentTitle,
            // `TodayService.closeDay` charges exactly this for a shown paper
            // left open (one that asks for no decision lapses free).
            ifUnanswered: document.requiresDecision
                ? TurnCoordinator.shared.documentNeglectCosts(document, game: game).nilIfEmpty
                : nil
        )
    }

    /// The document's sender, when the sender is a character.
    static func documentPresenter(_ document: DeskDocument, game: Game) -> GameCharacter? {
        if let id = document.senderCharacterId,
           let character = game.characters.first(where: { $0.id.uuidString == id }) {
            return character
        }
        return game.characters.first { $0.name == document.sender && $0.isAlive }
    }

    static func adaptDocumentOption(_ option: DocumentOption, document: DeskDocument, presenter: GameCharacter?, game: Game) -> AgendaOption {
        let statEffects = StakeholderTable.canonicalEffects(option.effects)
        let shares = documentShares(option, document: document, presenter: presenter, statEffects: statEffects, game: game)

        var costLines: [String] = []
        if option.triggersDocument != nil {
            costLines.append("A follow-up will reach your desk.")
        }
        if option.effects.values.reduce(0, { $0 + abs($1) }) >= BalanceConfig.consequenceMagnitudeFloor {
            costLines.append("Its effects come back in later quarters.")
        }
        if let reaction = option.characterReaction,
           let character = reactionCharacter(reaction, game: game),
           !shares.contains(where: { $0.character.id == character.id }),
           reaction.dispositionChange != 0 {
            // Someone outside the principals: no opinion line, but a cost in words.
            costLines.append(reaction.dispositionChange < 0
                             ? "\(character.name) will remember it against you."
                             : "\(character.name) will remember it in your favor.")
        }

        let (label, detail) = documentOptionText(option.text)
        return AgendaOption(
            id: option.id,
            label: label,
            detail: detail,
            stakeholders: StakeholderTable.effects(shares),
            statEffects: statEffects,
            costLines: costLines,
            odds: nil
        )
    }

    /// Who an answer to this document moves, before it is given.
    static func documentShares(_ option: DocumentOption, document: DeskDocument, presenter: GameCharacter?,
                               statEffects: [String: Int]? = nil, game: Game) -> [StakeholderShare] {
        let effects = statEffects ?? StakeholderTable.canonicalEffects(option.effects)
        let archetype = isInaction(option) ? .delay : (option.archetype ?? inferredArchetype(option, document: document))
        var engine: [UUID: Int] = [:]
        if let reaction = option.characterReaction, let character = reactionCharacter(reaction, game: game) {
            engine[character.id, default: 0] += reaction.dispositionChange
        }
        let table = StakeholderTable.tableShares(archetype: archetype, presenter: presenter, statEffects: effects, game: game)
        let merged = StakeholderTable.merge(engine: engine, into: table, game: game)
        let hasCost = effects.contains { StakeholderTable.isCost(stat: $0.key, delta: $0.value) }
        return StakeholderTable.ensureLoser(merged, hasStatCost: hasCost, game: game)
    }

    /// The character a document reaction lands on, found the way
    /// DocumentQueueService finds it: the stable id, else the name.
    static func reactionCharacter(_ reaction: CharacterReactionInfo, game: Game) -> GameCharacter? {
        if let id = reaction.characterId, let byId = game.characters.first(where: { $0.id.uuidString == id }) {
            return byId
        }
        let lowered = reaction.characterName.lowercased()
        return game.characters.first { $0.name.lowercased().contains(lowered) }
    }

    /// An answer that puts the matter off ("Do not pursue", "File - Note for
    /// records", "Ignore") shelves it, whatever its career archetype: for
    /// who wins and who loses it is a delay. Whole words only.
    static func isInaction(_ option: DocumentOption) -> Bool {
        let text = (option.id + " " + option.text + " " + option.shortDescription).lowercased()
        let words = text.split { !$0.isLetter }.map(String.init)
        let phrase = " " + words.joined(separator: " ") + " "
        if words.contains(where: { ["ignore", "ignored", "defer", "deferred", "delay", "delayed",
                                     "postpone", "postponed", "file", "filed", "shelve", "shelved"].contains($0) }) {
            return true
        }
        return [" do not ", " no action ", " take no ", " wait and "].contains { phrase.contains($0) }
    }

    /// An option without an archetype: the document's category decides.
    static func inferredArchetype(_ option: DocumentOption, document: DeskDocument) -> OptionArchetype {
        switch document.categoryEnum {
        case .security: return .investigate
        case .military: return .military
        case .economic: return .production
        case .political: return .ideological
        case .diplomatic: return .negotiate
        case .personnel: return .personnel
        case .crisis: return .repress
        case .personal: return .appease
        }
    }

    // MARK: The scenario

    static func scenarioIssueId(_ record: TodayScenarioRecord) -> String {
        "scenario:\(record.turn):\(record.scenario.templateId)"
    }

    static func scenarioIssue(_ record: TodayScenarioRecord, game: Game) -> AgendaIssue? {
        let scenario = record.scenario
        guard scenario.requiresDecision else { return nil }
        let options = scenario.options.filter { !$0.isLocked }
        guard !options.isEmpty else { return nil }
        let presenter = scenarioPresenter(scenario, game: game)
        return AgendaIssue(
            id: scenarioIssueId(record),
            source: .scenario,
            sourceId: scenario.templateId,
            presenterId: (presenter ?? scenarioFace(scenario, game: game))?.templateId,
            presenterName: scenario.presenterName,
            presenterTitle: scenario.presenterTitle ?? presenter?.title,
            title: scenarioTitle(scenario),
            body: scenarioBody(scenario),
            options: options.map { adaptScenarioOption($0, scenario: scenario, presenter: presenter, game: game) },
            followUpTo: nil,
            ifUnanswered: TurnCoordinator.unsignedScenarioCosts.nilIfEmpty
        )
    }

    /// The scenario's presenter, when the presenter is a character.
    static func scenarioPresenter(_ scenario: Scenario, game: Game) -> GameCharacter? {
        game.characters.first { $0.name == scenario.presenterName && $0.isAlive }
    }

    /// Whose portrait the issue shows when the scenario names its presenter
    /// by office and surname ("Chairman Valesk") rather than in full: the
    /// one living member of the cast with that surname. The face only: who
    /// gains and loses by the answer still follows `scenarioPresenter`.
    static func scenarioFace(_ scenario: Scenario, game: Game) -> GameCharacter? {
        guard let surname = scenario.presenterName.split(separator: " ").last, surname.count > 2 else { return nil }
        let matches = game.characters.filter { character in
            character.isAlive && character.name.split(separator: " ").last == surname
        }
        return matches.count == 1 ? matches[0] : nil
    }

    /// A scenario has no title: the introduction's is fixed, others take
    /// the briefing's first sentence.
    static func scenarioTitle(_ scenario: Scenario) -> String {
        if scenario.category == .introduction { return "Your first morning briefing" }
        return firstSentence(scenario.briefing, limit: 72)
    }

    /// The briefing without the sentence the title already shows.
    static func scenarioBody(_ scenario: Scenario) -> String {
        let briefing = scenario.briefing.trimmingCharacters(in: .whitespacesAndNewlines)
        guard scenario.category != .introduction else { return briefing }
        let title = scenarioTitle(scenario)
        guard !title.hasSuffix("…") else { return briefing }
        // A briefing that opens inside a quote keeps it whole.
        guard briefing.hasPrefix(title) else { return briefing }
        let rest = briefing.dropFirst(title.count).trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty ? briefing : rest
    }

    static func adaptScenarioOption(_ option: ScenarioOption, scenario: Scenario, presenter: GameCharacter?, game: Game) -> AgendaOption {
        let statEffects = StakeholderTable.canonicalEffects(option.statEffects, option.personalEffects ?? [:])
        let shares = scenarioShares(option, presenter: presenter, statEffects: statEffects, game: game)
        return AgendaOption(
            id: option.id,
            label: option.shortDescription,
            detail: nil,
            stakeholders: StakeholderTable.effects(shares),
            statEffects: statEffects,
            costLines: [],
            odds: nil
        )
    }

    /// Who an answer to the scenario moves, before it is given: the table,
    /// plus the character interactions `applyScenarioDecision` runs when
    /// the scenario manager holds narrative metadata (AI scenarios).
    static func scenarioShares(_ option: ScenarioOption, presenter: GameCharacter?,
                               statEffects: [String: Int]? = nil, game: Game) -> [StakeholderShare] {
        let effects = statEffects ?? StakeholderTable.canonicalEffects(option.statEffects, option.personalEffects ?? [:])
        let table = StakeholderTable.tableShares(archetype: option.archetype, presenter: presenter, statEffects: effects, game: game)
        var merged = StakeholderTable.merge(engine: scenarioInteractions(option, game: game), into: table, game: game)
        // When the interactions already move the patron by the favor, the
        // table does not move the patron a second time.
        if effects["patronFavor"] != nil, let patron = game.patron,
           let index = merged.firstIndex(where: { $0.character.id == patron.id }),
           merged[index].engineDisposition != 0 {
            merged[index].tableStance = 0
        }
        let hasCost = effects.contains { StakeholderTable.isCost(stat: $0.key, delta: $0.value) }
        return StakeholderTable.ensureLoser(merged, hasStatCost: hasCost, game: game)
    }

    /// The disposition changes `TurnCoordinator.processCharacterInteractions`
    /// will make for this option (it runs on the manager's last narrative
    /// metadata, as `applyScenarioDecision` reads it).
    static func scenarioInteractions(_ option: ScenarioOption, game: Game) -> [UUID: Int] {
        guard let metadata = ScenarioManager.shared.lastNarrativeMetadata else { return [:] }
        var changes: [UUID: Int] = [:]
        for name in metadata.charactersInvolved {
            guard let character = CharacterDiscoveryService.shared.findExistingCharacter(name: name, in: game.characters) else { continue }
            changes[character.id, default: 0] += TurnCoordinator.shared.calculateDispositionChange(option: option, character: character)
        }
        return changes
    }

    // MARK: Text

    /// A document option's stamp-style text ("APPROVE PARTIAL - Essential
    /// items only") as a label and a detail ("Approve partial", "Essential
    /// items only").
    static func documentOptionText(_ text: String) -> (label: String, detail: String?) {
        let parts = text.components(separatedBy: " - ")
        let head = parts[0].trimmingCharacters(in: .whitespaces)
        let label = head == head.uppercased() && head.contains(where: \.isLetter)
            ? head.prefix(1).uppercased() + head.dropFirst().lowercased()
            : head
        let rest = parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces)
        return (label, rest.isEmpty ? nil : rest)
    }

    /// The first sentence of a text, without quotes, cut at a word within `limit`.
    static func firstSentence(_ text: String, limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = trimmed.components(separatedBy: "\n").first ?? trimmed
        var sentence = firstLine
        // A briefing that opens on a quote is titled by the quote.
        if let open = sentence.first, "\"“".contains(open) {
            let inner = sentence.dropFirst()
            if let close = inner.firstIndex(where: { "\"”".contains($0) }) {
                sentence = String(inner[..<close])
            }
        }
        // A sentence ends at its stop, or after the quote that closes on it.
        for terminator in [". ", "? ", "! ", ".\" ", "?\" ", "!\" ", ".” ", "?” ", "!” "] {
            if let range = sentence.range(of: terminator) {
                sentence = String(sentence[..<range.lowerBound]) + terminator.trimmingCharacters(in: .whitespaces)
            }
        }
        sentence = sentence.trimmingCharacters(in: CharacterSet(charactersIn: "\"“” ,;:"))
        guard sentence.count > limit else { return sentence }
        let cut = sentence.prefix(limit)
        if let space = cut.lastIndex(of: " ") {
            return String(cut[..<space]) + "…"
        }
        return String(cut) + "…"
    }
}

private extension Dictionary {
    /// Nil when empty: an issue with no lapse cost carries no "if unanswered".
    var nilIfEmpty: Self? { isEmpty ? nil : self }
}
