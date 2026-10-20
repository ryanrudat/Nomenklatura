//
//  StatDescriptions.swift
//  Nomenklatura
//
//  Descriptions and explanations for all game stats
//

import Foundation

// MARK: - Stat Description Model

struct StatDescription {
    let key: String
    let name: String
    let icon: String
    let description: String
    let lowWarning: String
    let highBenefit: String
    let tips: [String]
    let isPersonal: Bool
}

// MARK: - Stat Descriptions Data

enum StatDescriptions {

    // MARK: - National Stats

    static let nationalStats: [StatDescription] = [
        StatDescription(
            key: "stability",
            name: "Stability",
            icon: "building.columns.fill",
            description: "The overall order and control of the state. Reflects public calm, institutional function, and absence of unrest.",
            lowWarning: "Below 30: Risk of demonstrations, strikes, or regional uprisings. Other factions may attempt to seize power.",
            highBenefit: "Above 70: Easier to push through policies, fewer crises emerge. The Party apparatus functions smoothly.",
            tips: [
                "Avoid sudden, drastic policy changes",
                "Suppress dissent before it spreads",
                "Maintain adequate food supply",
                "Keep the security apparatus strong"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "popularSupport",
            name: "Popular Support",
            icon: "person.3.fill",
            description: "The people's faith in the Party and its leadership. High support means compliance; low support breeds resistance.",
            lowWarning: "Below 30: Workers may strike, peasants may hoard grain, protests become harder to suppress without military action.",
            highBenefit: "Above 70: Production quotas are met willingly, propaganda is believed, denunciations come easily.",
            tips: [
                "Ensure food supply remains adequate",
                "Avoid harsh crackdowns on workers",
                "Celebrate victories (real or fabricated)",
                "Blame failures on saboteurs"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "militaryLoyalty",
            name: "Military Loyalty",
            icon: "shield.fill",
            description: "The army's loyalty to the Party leadership. An disloyal military is the greatest threat to any regime.",
            lowWarning: "Below 40: Generals may refuse orders, or worse, may be approached by rivals plotting a coup.",
            highBenefit: "Above 70: The military will enforce any order without question. Coup attempts are reported immediately.",
            tips: [
                "Keep military budgets adequate",
                "Avoid purging too many officers",
                "Give the military foreign victories",
                "Place loyalists in key commands"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "eliteLoyalty",
            name: "Elite Loyalty",
            icon: "crown.fill",
            description: "The loyalty of the Party nomenklatura - the bureaucrats, managers, and officials who run the state.",
            lowWarning: "Below 40: Officials may sabotage your directives, leak damaging information, or join rival factions.",
            highBenefit: "Above 70: Your orders are carried out efficiently, information flows freely, promotions go to your allies.",
            tips: [
                "Distribute patronage strategically",
                "Avoid purging loyal supporters",
                "Protect those who protect you",
                "Punish betrayal swiftly"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "treasury",
            name: "Treasury",
            icon: "banknote.fill",
            description: "State financial resources. Money buys loyalty, funds projects, and maintains the military.",
            lowWarning: "Below 30: Unable to fund military operations, bribe officials, or maintain infrastructure. Vulnerable to pressure.",
            highBenefit: "Above 70: Can launch major initiatives, buy off rivals, and weather any crisis with resources to spare.",
            tips: [
                "Avoid expensive foreign adventures",
                "Keep industrial output high",
                "Extract resources from satellite states",
                "Cut waste in the bureaucracy"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "industrialOutput",
            name: "Industrial Output",
            icon: "gearshape.2.fill",
            description: "Factory production and economic productivity. The foundation of the Socialist Republic's power and prestige.",
            lowWarning: "Below 30: Quotas cannot be met, shortages spread, the economy enters crisis. Treasury depletes rapidly.",
            highBenefit: "Above 70: Excess production can be exported, military can be equipped, the people have consumer goods.",
            tips: [
                "Appoint competent managers",
                "Avoid disrupting production with purges",
                "Invest in new factories",
                "Set realistic quotas"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "foodSupply",
            name: "Food Supply",
            icon: "leaf.fill",
            description: "Agricultural production and food distribution. An hungry population is a dangerous population.",
            lowWarning: "Below 30: Famine conditions emerge. Popular support collapses. Unrest becomes inevitable.",
            highBenefit: "Above 70: People are fed and content. Food can even be exported for hard currency.",
            tips: [
                "Avoid aggressive collectivization",
                "Maintain distribution networks",
                "Import grain if necessary",
                "Blame shortages on hoarders"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "internationalStanding",
            name: "International Standing",
            icon: "globe",
            description: "The nation's reputation and influence abroad. Affects diplomacy, trade, and foreign pressure.",
            lowWarning: "Below 30: Isolation, sanctions, embargoes. Foreign powers may support internal opposition.",
            highBenefit: "Above 70: Favorable trade terms, diplomatic victories, influence over satellite states.",
            tips: [
                "Avoid publicized atrocities",
                "Support revolutionary movements abroad",
                "Win prestigious competitions",
                "Maintain a strong military posture"
            ],
            isPersonal: false
        )
    ]

    // MARK: - Personal Stats

    static let personalStats: [StatDescription] = [
        StatDescription(
            key: "standing",
            name: "Standing",
            icon: "person.fill.checkmark",
            description: "Your reputation and influence within the Party hierarchy. Determines promotion eligibility and political survival.",
            lowWarning: "Below 20: Vulnerable to purges, may be demoted or 'retired.' Others sense weakness.",
            highBenefit: "Above 70: Eligible for senior positions, your voice carries weight, rivals hesitate to move against you.",
            tips: [
                "Complete decisions successfully",
                "Build patron and faction relationships",
                "Avoid spectacular failures",
                "Take credit for successes"
            ],
            isPersonal: true
        ),
        StatDescription(
            key: "patronFavor",
            name: "Patron Favor",
            icon: "hand.thumbsup.fill",
            description: "Your relationship with your key political ally — the figure whose support helped secure your position as General Secretary.",
            lowWarning: "Below 30: Your ally may withdraw their support, weakening your coalition and emboldening rivals.",
            highBenefit: "Above 70: Your ally actively defends you, shares intelligence, and rallies support among their faction.",
            tips: [
                "Acknowledge their contributions publicly",
                "Include them in key decisions",
                "Protect their interests within the apparatus",
                "Share intelligence about mutual threats"
            ],
            isPersonal: true
        ),
        StatDescription(
            key: "rivalThreat",
            name: "Rival Threat",
            icon: "exclamationmark.triangle.fill",
            description: "How dangerous your primary rival is to you. High threat means they're actively working to destroy you.",
            lowWarning: "Above 70: Your rival is close to striking. They have evidence, allies, and opportunity.",
            highBenefit: "Below 30: Your rival is weakened, distracted, or has given up. You can focus on advancement.",
            tips: [
                "Gather intelligence on rivals",
                "Build alliances against them",
                "Undermine their position quietly",
                "Strike when they show weakness"
            ],
            isPersonal: true
        ),
        StatDescription(
            key: "network",
            name: "Network",
            icon: "point.3.connected.trianglepath.dotted",
            description: "Your web of informants, allies, and contacts throughout the system. Information is power.",
            lowWarning: "Below 20: You're blind to threats and opportunities. Rivals can move against you unseen.",
            highBenefit: "Above 60: You hear of plots before they mature, learn secrets, and can coordinate complex schemes.",
            tips: [
                "Cultivate contacts in all departments",
                "Plant allies in rival organizations",
                "Trade favors for information",
                "Protect your informants"
            ],
            isPersonal: true
        )
    ]

    // MARK: - Reputation Stats

    static let reputationStats: [StatDescription] = [
        StatDescription(
            key: "reputationCompetent",
            name: "Reputation: Competent",
            icon: "star.fill",
            description: "Your reputation for getting things done. Competent officials are valued and protected.",
            lowWarning: "Below 30: Seen as a bungler. Failures are blamed on you, successes credited to others.",
            highBenefit: "Above 70: Trusted with important tasks. Your recommendations are followed.",
            tips: [
                "Deliver on promises",
                "Solve problems efficiently",
                "Avoid being associated with failures",
                "Document your successes"
            ],
            isPersonal: true
        ),
        StatDescription(
            key: "reputationLoyal",
            name: "Reputation: Loyal",
            icon: "heart.fill",
            description: "Your reputation for loyalty to superiors and the Party. Loyalty is valued, but can limit ambition.",
            lowWarning: "Below 30: Seen as unreliable, potentially treacherous. Patrons won't invest in you.",
            highBenefit: "Above 70: Trusted with sensitive tasks, but may be passed over as 'too useful where you are.'",
            tips: [
                "Support your patron publicly",
                "Never criticize superiors openly",
                "Report on disloyal colleagues",
                "Balance loyalty with ambition"
            ],
            isPersonal: true
        ),
        StatDescription(
            key: "reputationCunning",
            name: "Reputation: Cunning",
            icon: "eye.fill",
            description: "Your reputation for political skill and manipulation. The cunning survive but are also feared.",
            lowWarning: "Below 30: Seen as naive, easy to outmaneuver. Others will take advantage.",
            highBenefit: "Above 70: Feared and respected. Others hesitate to move against you openly.",
            tips: [
                "Play factions against each other",
                "Keep your true intentions hidden",
                "Build intelligence networks",
                "Strike at unexpected moments"
            ],
            isPersonal: true
        ),
        StatDescription(
            key: "reputationRuthless",
            name: "Reputation: Ruthless",
            icon: "bolt.fill",
            description: "Your reputation for doing whatever is necessary. Ruthlessness is effective but creates enemies.",
            lowWarning: "Below 30: Seen as soft, someone who can be pushed around. Others won't fear your retaliation.",
            highBenefit: "Above 70: Feared. Others won't cross you lightly, but will unite against you if given the chance.",
            tips: [
                "Punish betrayal visibly",
                "Don't hesitate when action is needed",
                "Make examples of enemies",
                "Balance with occasional mercy"
            ],
            isPersonal: true
        )
    ]

    // MARK: - The Grid's header chips (design §7.1.1)

    /// What the Grid's header chips mean. None of them is a Game stat: SIGHT,
    /// CREDIBILITY and TIPPING POINT are the regime's estimates, CRISES and
    /// ORDERS its own counts.
    static let gridStats: [StatDescription] = [
        StatDescription(
            key: "gridSight",
            name: "Sight",
            icon: "eye",
            description: "How well the regime can see its own people: the width of the bands on every reading, named FIRM, FAIR, POOR or BLIND. Repression, padded reports, a wide gap between what people say and what they think, and an agency that shades its figures all narrow sight. The number behind the word is never shown.",
            lowWarning: "BLIND: every band is wider than fifteen points. A calm Sentiment Engine and a quiet street may be nothing more than people pretending.",
            highBenefit: "FIRM: bands of four points or less. The readings can be trusted to tell one segment's mood from another's.",
            tips: [
                "Commission an anonymous survey: it sharpens sight for four turns",
                "Answer more petitions through the Portal",
                "Audit the regions whose first secretaries pad their reports",
                "Fear and a wide gap blind the regime; repression buys calm and loses sight"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "gridCredibility",
            name: "Credibility",
            icon: "megaphone",
            description: "How far the people believe what the state tells them. It arrives with the thought-work phase; until then the chip shows a dash.",
            lowWarning: "Low credibility lowers every threshold for joining a crowd: each official denial is read as a confirmation.",
            highBenefit: "High credibility lets the line hold through a bad quarter and keeps rumors from outrunning the news.",
            tips: [
                "Arrives with the Information section",
                "Every campaign and every lie spends it",
                "A Portal that answers petitions earns a little"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "gridTippingPoint",
            name: "Tipping Point",
            icon: "flame",
            description: "The share of the street that would have to be seen protesting before the rest join by themselves, as the regime estimates it from its best reading of private support. The word (LOW, ELEVATED, HIGH, SEVERE) is the estimated cascade risk. It is an estimate: a regime fooled by people pretending sees a calm chip.",
            lowWarning: "HIGH or SEVERE: a single large spark in the capital could reach the uprising stage within a few turns. The state status banner counts it as a critical stat.",
            highBenefit: "LOW: the street would need a great many people out before anyone else followed. Ordinary incidents fade by themselves.",
            tips: [
                "Fear that is not renewed is a debt: the risk rises when repression stops",
                "Targeted relief for the most aggrieved segment lowers the risk where a cascade starts",
                "A fresh survey shows whether the calm is real",
                "Watch the capital: its youth and middle class have the lowest thresholds"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "gridCrises",
            name: "Crises",
            icon: "exclamationmark.octagon",
            description: "Active cases on the Crisis Panel: emergencies that wait for an answer. The count is the regime's own.",
            lowWarning: "An unanswered crisis worsens each turn and its default answer applies when it expires.",
            highBenefit: "No open cases: the panel is clear.",
            tips: [
                "Tap the chip to open the Crisis Panel when a case is open",
                "Each answer has a price; one answer per case a turn"
            ],
            isPersonal: false
        ),
        StatDescription(
            key: "gridOrders",
            name: "Orders",
            icon: "doc.text",
            description: "Agency orders drafted on the Grid and waiting for your signature. Orders are signed in the directive phase, spending the Grid's earmarked points first (one a turn, at most two) and then the general directive points.",
            lowWarning: "Unsigned orders lapse at the end of the turn. There is no undo after signing.",
            highBenefit: "Grid points cannot be spent on bureau directives: an order a turn keeps them from going to waste.",
            tips: [
                "Draft during the briefing, sign in the directive phase",
                "The survey costs a point and 8 treasury, with a four-turn cooldown",
                "A refused order refunds its points"
            ],
            isPersonal: false
        )
    ]

    // MARK: - Lookup

    static func description(for key: String) -> StatDescription? {
        if let stat = nationalStats.first(where: { $0.key == key }) {
            return stat
        }
        if let stat = gridStats.first(where: { $0.key == key }) {
            return stat
        }
        if let stat = personalStats.first(where: { $0.key == key }) {
            return stat
        }
        if let stat = reputationStats.first(where: { $0.key == key }) {
            return stat
        }
        return nil
    }

    /// The player-facing name of a stat key ("eliteLoyalty" → its card's
    /// name), or the key split into words when no card describes it.
    static func displayName(for key: String) -> String {
        if let stat = description(for: key) { return stat.name }
        if let name = undescribedNames[key] { return name }
        // Title Case, like the described stats ("Food Supply").
        var words = ""
        for character in key {
            if character.isUppercase, !words.isEmpty { words.append(" ") }
            words.append(character)
        }
        return words.capitalized
    }

    /// Names for stats without a description whose key reads badly split.
    private static let undescribedNames: [String: String] = [
        "gdpIndex": "Output Index"
    ]

    /// "Stability −3, Standing +2": signed stat changes in words, in key
    /// order, zero changes left out.
    static func changeList(_ effects: [String: Int]) -> String {
        effects
            .filter { $0.value != 0 }
            .sorted { $0.key < $1.key }
            .map { "\(displayName(for: $0.key)) \($0.value > 0 ? "+" : "−")\(abs($0.value))" }
            .joined(separator: ", ")
    }

    static var allStats: [StatDescription] {
        nationalStats + personalStats + reputationStats + gridStats
    }
}
