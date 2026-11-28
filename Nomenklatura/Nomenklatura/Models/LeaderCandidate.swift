//
//  LeaderCandidate.swift
//  Nomenklatura
//
//  What the two start screens show. The title screen (TitleScreenView) shows
//  the term already on file as a Party card (`PartyCard`). The menu that
//  follows (LeaderSelectView) shows who can take the chair
//  (`LeaderCandidate`) and reports what the player chose (`LeaderChoice`).
//
//  A named candidate is one of the campaign's own cast. Taking the chair as
//  them brings their faction, leaves their old office vacant on the Board and
//  keeps the patron they owe. The unnamed comrade is the compromise candidate
//  of the campaign's premise: every office stays filled, and the player
//  chooses the faction they came up through.
//

import Foundation

/// A member of the cast the player can take the chair as.
struct LeaderCandidate: Identifiable, Equatable {
    /// The cast member's templateId.
    let id: String
    let name: String
    /// The office they hold before they take the chair.
    let office: String
    /// Their own faction. A named candidate does not change faction.
    let factionId: String
    /// Who they are, said to the player.
    let pitch: String
    /// The office left vacant on the Board once they take the chair.
    let vacates: String?
    /// The patron they owe, by name.
    let patron: String?
    /// The official likeness shown in the chooser and on the Party card.
    let officialPortrait: String?

    var surname: String { name.split(separator: " ").last.map(String.init) ?? name }
}

extension LeaderCandidate {
    /// Who each playable cast member is, said to the player. The cast's own
    /// backstories are written about them from the outside, so these are
    /// written here.
    private static let pitches: [String: String] = [
        "kowalski": "You run the Central Plan Office. You set every region's targets and rank the first secretaries by their returns. You know the returns are padded, and by how much, because you designed the tournament that rewards it.",
        "morozova": "You are Second Secretary and Brennane's protégé. You built the cadre dashboards that score every official in the Republic, and you decide which panel shows red.",
        "ozols": "You are Deputy General Secretary, a veteran of the Torvesk Belt offensive. The Party's oldest families expect you to defend their place at the table, and the officers who served with you expect decisions.",
        "wallace": "You have chaired the State Security Commission since Year 96. Your officers kept the records on which the leadership depends. Now someone else will hold those files.",
        "bodine": "You run the Selveth Special Economic Zone, where meeting the steel quota can decide a career. Your allies run factories and regional committees. You will have to make those connections count in the capital."
    ]

    private static let officialPortraits: [String: String] = [
        "kowalski": "startup_portrait_kowalski",
        "morozova": "startup_portrait_morozova",
        "ozols": "startup_portrait_ozols",
        "wallace": "startup_portrait_wallace",
        "bodine": "startup_portrait_bodine"
    ]

    static func officialPortrait(for templateId: String) -> String? {
        officialPortraits[templateId]
    }

    /// The named candidates among `templateIds`, in that order. A template
    /// the campaign does not have, or one whose faction the player cannot
    /// take, is left out.
    static func candidates(_ templateIds: [String], in campaign: CampaignConfig,
                           factions: [PlayerFactionConfig]) -> [LeaderCandidate] {
        templateIds.compactMap { templateId in
            guard let template = campaign.startingCharacters.first(where: { $0.id == templateId }),
                  let factionId = template.factionId,
                  factions.contains(where: { $0.id == factionId }) else { return nil }
            let post = NomenklaturaCatalog.openingSeating[templateId].flatMap(NomenklaturaCatalog.post)
            let patron = NomenklaturaCatalog.openingPatrons[templateId].flatMap { patronId in
                campaign.startingCharacters.first { $0.id == patronId }?.name
            }
            return LeaderCandidate(id: templateId, name: template.name, office: template.title,
                                   factionId: factionId,
                                   pitch: pitches[templateId] ?? template.title,
                                   vacates: post?.title, patron: patron,
                                   officialPortrait: officialPortrait(for: templateId))
        }
    }

    /// The unnamed comrade, said to the player.
    static let comradePitch = "A compromise candidate. The plenum chose you because no faction feared you enough to block you. Every office on the Board stays filled, and you choose the faction you came up through."
}

/// What the player chose on the start menu.
struct LeaderChoice: Equatable {
    /// The cast member the player becomes; nil for the unnamed comrade.
    let templateId: String?
    let factionId: String
}

/// The term on file, as the title screen's Party card shows it.
struct PartyCard: Equatable {
    let holder: String
    let office: String
    let faction: String?
    /// "Second Quarter, Year 104".
    let date: String
    /// The year the term has reached: 104.
    let year: Int
    /// The holder's portrait, when they are one of the campaign's cast.
    let portraitTemplateId: String?
    /// The card's number: the same for the same game.
    let serial: String
}

extension PartyCard {
    /// The card for a game in progress: who holds the chair, for which
    /// faction, and the date the game has reached.
    init(game: Game, campaign: CampaignConfig) {
        let holder = SuccessionHandoverService.shared.record(in: game).currentRulerName
        let number = game.id.uuidString.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 10_000 }
        self.init(holder: holder,
                  office: "General Secretary",
                  faction: game.playerFaction?.name,
                  date: RevolutionaryCalendar.formatTurnWithQuarter(game.turnNumber),
                  year: RevolutionaryCalendar.yearFromTurn(game.turnNumber),
                  portraitTemplateId: campaign.startingCharacters.first { $0.name == holder }?.id,
                  serial: String(format: "%d-%04d", RevolutionaryCalendar.yearFromTurn(1), number))
    }
}
