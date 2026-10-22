//
//  RivalStorylineContent.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the rival's challenge, in words (plan "the
//  playable slice" §6). Owned by lane E.
//
//  The office table: what the rival's first move against the player's ally
//  is depends on the rival's office.
//
//  | Office group           | The move against the ally            |
//  |------------------------|--------------------------------------|
//  | discipline / security  | opens a file on them                 |
//  | organization / party   | stalls their confirmation            |
//  | propaganda / data      | turns the feeds on them              |
//  | plan / economy         | leaks their padded figures           |
//  | military               | works the officers' mess against them|
//  | other (default)        | questions their loyalty              |
//
//  Each group has two beats: the probe (the Agenda issue) and the public
//  challenge (the speech, a scripted RivalMove). The courting, the plenum and
//  the endings share one text.
//
//  Rules for every line here: fictional names only, no Gregorian years, no
//  pronouns for characters (name them by name and title), short sentences.
//  Placeholders: {rival}, {rivalFull} ("name, title," inside a clause),
//  {rivalTitled} ("name, title" at a sentence's end), {ally}, {allyFull},
//  {allyTitled}, {patron}, {target}, {count}, {needed}, {turn}, {turns},
//  {against}, {withYou}, {majority}, {total}, {status}, {names}.
//

import Foundation

enum RivalStorylineContent {

    // MARK: - The office table

    /// Every post in the catalog, by office group. A test pins that the
    /// table names every post a rival can hold.
    static let postOffices: [String: RivalOffice] = [
        // Leadership
        "deputy_gs": .other,
        "second_secretary": .organization,
        "premier": .plan,
        "state_protection": .discipline,
        "foreign_minister": .other,
        "gosplan_chair": .plan,
        "mpd_head": .military,
        // Secretariat
        "org_department": .organization,
        "ideology_secretary": .propaganda,
        "general_department": .organization,
        "party_control": .discipline,
        "youth_league": .organization,
        "trade_unions": .organization,
        // Regional committees: the bosses report the figures against the plan.
        "region_capital": .plan,
        "region_industrial": .plan,
        "region_agricultural": .plan,
        "region_coastal": .plan,
        "region_northern": .plan,
        "region_mountain": .plan,
        "region_border": .plan,
        // Council of Ministers
        "heavy_industry": .plan,
        "agriculture": .plan,
        "finance": .plan,
        "internal_affairs": .discipline,
        "energy": .plan,
        "defense_industry": .military,
        // Organs of force
        "first_deputy_protection": .propaganda,   // the Data Administration: the files and the feeds
        "capital_district": .military,
        "general_staff": .military,
        "border_troops": .discipline,
        // Press and schools
        "party_daily": .propaganda,
        "broadcasting": .propaganda,
        "party_school": .organization,
        // Embassies and honorary posts carry no votes and no machine.
        "embassy_fraternal": .other,
        "embassy_nonaligned": .other,
        "embassy_assembly": .other,
        "embassy_distant": .other,
        "presidium_chair": .other,
        "presidium_vice_chair": .other,
        "advisory_council": .other,
    ]

    /// The office group of a post id, nil for an unknown post.
    static func office(forPostId postId: String) -> RivalOffice? {
        postOffices[postId]
    }

    /// The rival's office group: the post they hold on the board, else their
    /// career track, else their title, else `.other`.
    @MainActor
    static func office(of character: GameCharacter, game: Game) -> RivalOffice {
        if let post = NomenklaturaService.shared.post(heldBy: character, in: game),
           let office = office(forPostId: post.id) {
            return office
        }
        switch character.positionTrack {
        case "securityServices": return .discipline
        case "partyApparatus": return .organization
        case "economicPlanning", "stateMinistry", "regional": return .plan
        case "militaryPolitical": return .military
        default: break
        }
        let title = (character.title ?? "").lowercased()
        let keywords: [(String, RivalOffice)] = [
            ("discipline", .discipline), ("security", .discipline), ("protection", .discipline),
            ("organization", .organization), ("secretar", .organization), ("cadre", .organization),
            ("propaganda", .propaganda), ("press", .propaganda), ("broadcast", .propaganda), ("data", .propaganda),
            ("plan", .plan), ("minister", .plan), ("industry", .plan), ("finance", .plan),
            ("army", .military), ("garrison", .military), ("staff", .military), ("marshal", .military),
        ]
        for (keyword, office) in keywords where title.contains(keyword) {
            return office
        }
        return .other
    }

    // MARK: - The two beats per office

    /// One office group's words.
    struct OfficeText: Equatable {
        /// Beat 1, the probe: the Agenda issue.
        let probeTitle: String
        let probeBody: String
        let defendLabel: String
        let defendDetail: String
        let letRunLabel: String
        let letRunDetail: String
        let patronLabel: String
        /// The night beat when the probe ran unchecked.
        let probeRanHeadline: String
        let probeRanDetail: String
        /// Beat 2, the public challenge: the speech.
        let speechHeadline: String
        let speechBody: String
    }

    static let officeText: [RivalOffice: OfficeText] = [
        .discipline: OfficeText(
            probeTitle: "A file on {ally}",
            probeBody: "{rivalFull} has opened a discipline file on {allyTitled}. The Commission wants five years of accounts and every trip abroad. No charge is written yet. {ally} has asked to see you.",
            defendLabel: "Defend {ally} before the Commission",
            defendDetail: "{ally} owes you. {rival} will not forget who stood in the way.",
            letRunLabel: "Let the file stay open",
            letRunDetail: "Investigators move into {ally}'s outer office.",
            patronLabel: "Ask {patron} to close the file",
            probeRanHeadline: "The file on {ally} stays open",
            probeRanDetail: "Investigators sit in {ally}'s outer office. Callers stay away.",
            speechHeadline: "{rival} asks who checked your file",
            speechBody: "At the Commission's plenary {rival} asked a plain question: who vetted the General Secretary before the vote? No answer was minuted. The question was."
        ),
        .organization: OfficeText(
            probeTitle: "{ally}'s confirmation stalls",
            probeBody: "The confirmation of {allyFull} sits in the Organization Department. {rivalFull} has sent it back twice for further review. Without it {ally} signs nothing.",
            defendLabel: "Push {ally}'s confirmation through yourself",
            defendDetail: "{ally} owes you. {rival} sees whose papers move.",
            letRunLabel: "Let the review run its course",
            letRunDetail: "The papers stay in the review tray. {ally}'s delegation notices.",
            patronLabel: "Ask {patron} to free the papers",
            probeRanHeadline: "{ally}'s papers stay in the tray",
            probeRanDetail: "The review goes on. {ally}'s delegation starts taking calls from elsewhere.",
            speechHeadline: "{rival} reopens the question of your election",
            speechBody: "{rival} told the Secretariat that your election skipped a step: the lists were never circulated. The minutes have been requested. Copies are already circulating."
        ),
        .propaganda: OfficeText(
            probeTitle: "The feeds turn on {ally}",
            probeBody: "For a week the feeds have carried stories about {allyTitled}: a dacha, a nephew, a missed quota. Each one traces back to {rivalTitled}. {ally} wants the stories stopped.",
            defendLabel: "Order the feeds to stop",
            defendDetail: "{ally} owes you. {rival} sees the stories pulled.",
            letRunLabel: "Let the stories run",
            letRunDetail: "The stories trend. {ally}'s calls go unreturned.",
            patronLabel: "Ask {patron} to call the editors",
            probeRanHeadline: "The stories on {ally} trend",
            probeRanDetail: "A week of stories. Colleagues stop returning {ally}'s calls.",
            speechHeadline: "{rival} asks on every feed how you were chosen",
            speechBody: "An editorial under {rival}'s name asks why the Congress vote was never published in full. Every feed carries it by noon. Nobody has denied it."
        ),
        .plan: OfficeText(
            probeTitle: "{ally}'s figures leak",
            probeBody: "The real output figures behind {allyFull} have reached the Committee. They are lower than the reported ones. The copy came from the office of {rivalTitled}. {ally} says the padding was standard practice.",
            defendLabel: "Stand behind {ally}'s figures",
            defendDetail: "{ally} owes you. {rival} sees the copies ignored.",
            letRunLabel: "Let the Committee read them",
            letRunDetail: "The real figures are read aloud. Nobody defends them.",
            patronLabel: "Ask {patron} to bury the copies",
            probeRanHeadline: "The Committee reads {ally}'s real figures",
            probeRanDetail: "The figures are read aloud. Nobody defends them. {ally} is asked to explain.",
            speechHeadline: "{rival} says the plan that elected you was never met",
            speechBody: "{rival} told the Plan Office that your election was carried on padded figures. Tables were handed round. The numbers are wrong. Not everyone has checked."
        ),
        .military: OfficeText(
            probeTitle: "The officers' mess turns on {ally}",
            probeBody: "{rivalFull} has been dining with the staff officers. The talk at the mess is that {allyFull} cannot be trusted. Two colonels have asked for transfers.",
            defendLabel: "Take {ally} to inspect the garrison with you",
            defendDetail: "{ally} owes you. {rival} sees whose car the colonels salute.",
            letRunLabel: "Let the officers talk",
            letRunDetail: "The mess decides. The transfers go through.",
            patronLabel: "Ask {patron} to quiet the mess",
            probeRanHeadline: "The mess decides against {ally}",
            probeRanDetail: "The transfers are approved. The officers no longer stand when {ally} enters.",
            speechHeadline: "{rival} asks the officers who they swore an oath to",
            speechBody: "At the Academy graduation {rival} reminded the cadets that the Party elects its leaders and can elect again. The applause was long. It was minuted."
        ),
        .other: OfficeText(
            probeTitle: "{rival} questions {ally}'s loyalty",
            probeBody: "In the Committee's corridors {rivalFull} asks whose side {allyFull} is on. Nothing is in writing. Everyone has heard it. {ally} wants to know if you have.",
            defendLabel: "Vouch for {ally} in the Committee",
            defendDetail: "{ally} owes you. {rival} hears whom you vouch for.",
            letRunLabel: "Say nothing",
            letRunDetail: "Silence is an answer. {ally} hears it.",
            patronLabel: "Ask {patron} to vouch for {ally}",
            probeRanHeadline: "{ally} is left out",
            probeRanDetail: "{ally} is left off two meetings. Nobody explains why.",
            speechHeadline: "{rival} asks how you were chosen",
            speechBody: "{rival} told a closed meeting that the vote that made you General Secretary was arranged in advance. No one objected. No one left either."
        ),
    ]

    static func text(for office: RivalOffice) -> OfficeText {
        officeText[office] ?? officeText[.other]!
    }

    // MARK: - Act 1: answers

    static let patronDetail = "A debt to {patron}. It may not work."
    static let noPatronName = "your patron"

    static let defendOutcome = "You stood behind {ally}. {ally} will remember. So will {rival}."
    static let letRunOutcome = "You let it run. {ally} noticed."
    static let patronSuccessOutcome = "{patron} made a call. The matter is closed. You owe {patron} for it."
    static let patronFailureOutcome = "{patron} made the call. It did not take. The probe runs, and you still owe {patron}."

    // MARK: - Act 1: the public challenge's counters

    struct CounterText: Equatable {
        let label: String
        let description: String
    }

    static let counterRostrum = CounterText(
        label: "[ANSWER FROM THE ROSTRUM]",
        description: "Read the Congress record into the minutes, page by page."
    )
    static let counterBury = CounterText(
        label: "[BURY THE SPEECH]",
        description: "Have the feeds drop it by morning. Silence is also an answer."
    )
    static let counterPatron = CounterText(
        label: "[LET {patron} SPEAK]",
        description: "Ask {patron} to vouch for the vote that elected you. It will cost a favor."
    )

    // MARK: - Act 2: courting

    static let courtedHeadline = "{target} takes {rival}'s side"
    static let courtedDetail = "{rival} met {target} twice this quarter. {target} now speaks of {rival}'s case. The bloc has {count}."
    static let refusedHeadline = "{target} turns {rival} away"
    static let refusedDetail = "{rival} asked for the support of {target}. {target} did not give it."
    static let courtingRumor = "Someone in the Committee is counting heads."
    static let courtingCauseLabel = "{rival}'s case"
    static let defectedHeadline = "{target} breaks with {rival}"
    static let defectedDetail = "{target} no longer attends {rival}'s meetings. The bloc has {count}."
    static let defectedRumor = "The count in the Committee has changed."
    static let probeRanRumor = "Something is being said about {ally}."

    // MARK: - Act 3: the plenum

    static let plenumOpening = "to put the question of how you were chosen"
    static let plenumCalledHeadline = "{rival} calls an extraordinary plenum"
    static let plenumCalledDetail = "{rival} and {names} have called the Central Committee for turn {turn}. One item: your removal. {rival} has put the case to {heard} members who were not with you. Their count: {against} of {total}. A majority of {majority} removes you."
    static let plenumEveHeadline = "The delegates are in the capital"
    static let plenumEveDetail = "{rival}'s people met the delegations at the station and worked {heard} who were not with you. The plenum sits tonight. Their count: {against} of {total}."
    static let blocBrokeHeadline = "The bloc did not hold"
    static let blocBrokeDetail = "{rival} could not find two Committee members to sign. No plenum is called."

    static let plenumIssueTitle = "An extraordinary plenum"
    static let plenumIssueBody = "{rivalFull} has called the Central Committee for turn {turn}. One item: your removal. Their count: {against} of {total}. A majority of {majority} removes you."
    static let lobbyLabel = "Lobby the delegations"
    static let lobbyDetail = "Work the telephones through the night. The wavering holders come to owe you."
    static let lobbyNoHours = "You have fewer than two Hours left. There is no time to work the telephones."
    static let preemptLabel = "Arrest the organizers before the plenum meets"
    static let preemptDetail = "State Protection moves before dawn. If the arrests misfire, the plenum meets at once."
    static let concedeLabel = "Give {rival} what {rival} wants"
    static let concedeDetail = "The plenum is called off. {rival}'s following grows."
    static let postponeLabel = "Sign a decree postponing the plenum"
    static let postponeDetail = "Buys {turns} quarters. {rival} keeps counting."

    // MARK: - The endings

    static let exposedHeadline = "{rival} is finished"
    static let exposedDetail = "{rival} is {status}. The bloc scatters. The challenge is over."
    static let boundHeadline = "{rival} takes your terms"
    static let boundDetail = "{rival} has agreed to stand with you. The bloc has no leader. The challenge is over."
    static let sustainedVoteHeadline = "The plenum sustains you"
    static let sustainedVoteDetail = "The Central Committee votes {withYou} to {against} to keep you. {rival} and the bloc stand exposed."
    static let sustainedLapsedHeadline = "The plenum lapses"
    static let sustainedLapsedDetail = "On the eve of the vote {rival} counted again and found the votes gone."
    static let sustainedOffHeadline = "The plenum is called off"
    static let sustainedOffDetail = "The delegates go home. {rival} stays, and keeps the grudge."
    static let sidelinedHeadline = "{rival} has no post to fight from"
    static let sidelinedDetail = "Without a working post {rival} has no machine. The bloc dissolves."
    static let removedHeadline = "The plenum relieves you"
    static let removedDetail = "The Central Committee votes {against} to {withYou} to relieve you of your duties."

    // MARK: - The Rival front

    static let frontProbe = "Moving on {ally}"
    static let frontSpeech = "Questioning how you were chosen"
    static let frontBlocKnown = "Building a bloc: {count} of the {needed} needed"
    static let frontBlocRumor = "Counting heads, rumor says"
    static let frontPlenum = "Plenum called: {against} of {total} against you"
    static let frontExposed = "{rival} is finished"
    static let frontBound = "{rival} is bound to you by a deal"
    static let frontSustained = "The challenge failed"
    static let frontRemoved = "Removed: {heir} takes the chair"
    static let frontRemovedNoHeir = "The plenum removed you"

    // MARK: - Filling

    /// Fill the placeholders. Missing values leave a plain fallback.
    static func fill(_ template: String, _ values: [String: String]) -> String {
        var text = template
        for key in values.keys.sorted() {
            text = text.replacingOccurrences(of: "{\(key)}", with: values[key] ?? "")
        }
        return text
    }

    /// "A", "A and B", "A, B and C".
    static func list(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    /// "Name, Title," for use inside a clause ("{rivalFull} has called…"),
    /// or the name alone without a title.
    static func fullName(_ character: GameCharacter?) -> String {
        guard let character else { return "a colleague" }
        guard let title = character.title, !title.isEmpty else { return character.name }
        return "\(character.name), \(title),"
    }

    /// "Name, Title" for a sentence's end ("…traces back to {rivalTitled}."),
    /// or the name alone without a title.
    static func titledName(_ character: GameCharacter?) -> String {
        guard let character else { return "a colleague" }
        guard let title = character.title, !title.isEmpty else { return character.name }
        return "\(character.name), \(title)"
    }

    /// Every template above, raw, for the content tests.
    static var allTemplates: [String] {
        var lines: [String] = []
        for office in RivalOffice.allCases {
            let text = text(for: office)
            lines += [text.probeTitle, text.probeBody, text.defendLabel, text.defendDetail,
                      text.letRunLabel, text.letRunDetail, text.patronLabel, text.probeRanHeadline,
                      text.probeRanDetail, text.speechHeadline, text.speechBody]
        }
        lines += [patronDetail, defendOutcome, letRunOutcome, patronSuccessOutcome, patronFailureOutcome,
                  counterRostrum.label, counterRostrum.description, counterBury.label, counterBury.description,
                  counterPatron.label, counterPatron.description,
                  courtedHeadline, courtedDetail, refusedHeadline, refusedDetail, courtingRumor, courtingCauseLabel,
                  defectedHeadline, defectedDetail, defectedRumor, probeRanRumor,
                  plenumOpening, plenumCalledHeadline, plenumCalledDetail, plenumEveHeadline, plenumEveDetail,
                  blocBrokeHeadline, blocBrokeDetail,
                  plenumIssueTitle, plenumIssueBody, lobbyLabel, lobbyDetail, lobbyNoHours, preemptLabel,
                  preemptDetail, concedeLabel, concedeDetail, postponeLabel, postponeDetail,
                  exposedHeadline, exposedDetail, boundHeadline, boundDetail, sustainedVoteHeadline,
                  sustainedVoteDetail, sustainedLapsedHeadline, sustainedLapsedDetail, sustainedOffHeadline,
                  sustainedOffDetail, sidelinedHeadline, sidelinedDetail, removedHeadline, removedDetail,
                  frontProbe, frontSpeech, frontBlocKnown, frontBlocRumor, frontPlenum,
                  frontExposed, frontBound, frontSustained, frontRemoved, frontRemovedNoHeir]
        return lines
    }
}
