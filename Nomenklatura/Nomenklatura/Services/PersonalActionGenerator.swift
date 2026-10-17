//
//  PersonalActionGenerator.swift
//  Nomenklatura
//
//  Dynamic personal action generation based on game state
//  Generates context-sensitive actions using actual characters, positions, and opportunities
//

import Foundation

final class PersonalActionGenerator {
    static let shared = PersonalActionGenerator()

    private init() {}

    // MARK: - Main Generation Method

    /// Generate all available personal actions for the current game state
    func generateActions(for game: Game, ladder: [LadderPosition]) -> [PersonalAction] {
        var actions: [PersonalAction] = []

        // Get context
        let patron = game.patron
        let rival = game.primaryRival

        // 1. Core actions (always available)
        actions.append(contentsOf: generateCoreActions(game: game, patron: patron, rival: rival))

        // 2. Dynamic opportunity actions based on game state
        actions.append(contentsOf: generateOpportunityActions(game: game, patron: patron, rival: rival))

        // 3. High-stakes actions (position-gated)
        actions.append(contentsOf: generateHighStakesActions(game: game, patron: patron, rival: rival))

        // 4. Dictator-level actions (General Secretary powers)
        actions.append(contentsOf: generatePurgeActions(game: game, rival: rival))
        actions.append(contentsOf: generateInformationControlActions(game: game))
        actions.append(contentsOf: generateConsolidationActions(game: game))

        // 5. Appointment to vacant slots (gated by real vacancy detection)
        actions.append(contentsOf: generateAppointmentActions(game: game, ladder: ladder))

        return actions
    }

    // MARK: - Appointment Actions

    /// Cooldown window (in turns) between successive `appoint_successor` plays
    private static let appointmentCooldownTurns = 4

    /// Returns the indices on the player's ladder that exist (1-8) but are
    /// currently unoccupied. A slot is considered vacant when no active
    /// character holds that `positionIndex` AND at least one character on the
    /// ladder previously held it (via `previousPositionIndex`).
    static func detectVacantSlots(game: Game, ladder: [LadderPosition]) -> [Int] {
        let occupied: Set<Int> = Set(
            game.characters
                .filter { $0.isActive }
                .compactMap { $0.positionIndex }
        )
        let everHeld: Set<Int> = Set(
            game.characters.compactMap { $0.previousPositionIndex }
        )
        let validSlots: Set<Int> = Set(ladder.map { $0.index }.filter { $0 >= 1 && $0 <= 8 })
        return validSlots
            .filter { !occupied.contains($0) && everHeld.contains($0) }
            .sorted()
    }

    /// Whether the player has recently used the appointment action and is
    /// still inside the cooldown window.
    static func isAppointmentOnCooldown(game: Game) -> Bool {
        let cooldown = appointmentCooldownTurns
        for n in 1...cooldown {
            let pastTurn = game.turnNumber - n
            if pastTurn < 0 { break }
            if game.flags.contains("last_appointment_turn_\(pastTurn)") {
                return true
            }
        }
        return false
    }

    private func generateAppointmentActions(game: Game, ladder: [LadderPosition]) -> [PersonalAction] {
        // Surface the action only when there's a real vacancy to fill, the
        // player has the required authority/patronage, and the cooldown has
        // elapsed. Stat thresholds match the catalog definition.
        let vacancies = PersonalActionGenerator.detectVacantSlots(game: game, ladder: ladder)
        guard !vacancies.isEmpty else { return [] }
        guard !PersonalActionGenerator.isAppointmentOnCooldown(game: game) else { return [] }

        // Build a per-vacancy summary the player can read on the card.
        let vacancyTitles: [String] = vacancies.compactMap { slot in
            ladder.first { $0.index == slot }?.title
        }
        let vacancySummary: String
        if vacancyTitles.count == 1 {
            vacancySummary = "Vacancy: \(vacancyTitles[0])."
        } else if !vacancyTitles.isEmpty {
            vacancySummary = "Vacancies: \(vacancyTitles.joined(separator: ", "))."
        } else {
            vacancySummary = "\(vacancies.count) vacancy slot(s) await an appointment."
        }

        return [
            PersonalAction(
                id: "appoint_successor",
                category: .consolidatePower,
                title: "Appoint successor to vacant seat",
                description: "\(vacancySummary) Promote a trusted official into the empty office. Patronage flows; favors are remembered.",
                costAP: 1,
                riskLevel: .low,
                requirements: ActionRequirements(minStanding: 50, minNetwork: 15),
                effects: ["network": -15, "eliteLoyalty": 5],
                isLocked: false,
                lockReason: nil,
                flavorText: "An empty office is an invitation. Fill it before someone else does.",
                successNarratives: [
                    "Your hand-picked official accepts the appointment. Their gratitude is on the record.",
                    "The vacant seat is filled. The apparatus reads the message: the Chairman decides.",
                    "Another loyalist takes their place in the hierarchy. The web tightens."
                ]
            )
        ]
    }

    // MARK: - Core Actions (Always Available)

    private func generateCoreActions(game: Game, patron: GameCharacter?, rival: GameCharacter?) -> [PersonalAction] {
        var actions: [PersonalAction] = []
        let rivalName = rival?.name ?? "your rival"

        // Build Network category
        // Merged survivor of secure_allies / prepare_defenses / deep_intelligence:
        // one network-building drip. Informant spawning rides the generic
        // .buildNetwork contact hook via NetworkContactSystem templates.
        actions.append(PersonalAction(
            id: "cultivate_informants",
            category: .buildNetwork,
            title: "Cultivate informants",
            description: "Develop sources throughout the apparatus who can warn you of dangers and opportunities.",
            costAP: 1,
            riskLevel: .low,
            requirements: nil,
            effects: ["network": 4, "standing": 1],
            isLocked: false,
            flavorText: "Information is the currency of survival.",
            successNarratives: [
                "A junior clerk in the records office agrees to pass along interesting documents.",
                "An old classmate from the Party school reconnects—and proves well-informed.",
                "Your network grows in the shadows of the apparatus."
            ]
        ))

        actions.append(PersonalAction(
            id: "gather_intel_rival",
            category: .buildNetwork,
            title: "Investigate \(rivalName)",
            description: "Task your network with uncovering \(rivalName)'s secrets and vulnerabilities.",
            costAP: 1,
            riskLevel: .medium,
            requirements: ActionRequirements(minNetwork: 15),
            effects: ["network": 2, "rivalThreat": -5],
            isLocked: false,
            flavorText: "Know your enemy better than they know themselves.",
            successNarratives: [
                "Your sources uncover compromising information about \(rivalName)'s past.",
                "A disgruntled subordinate of \(rivalName) provides useful intelligence.",
                "The file on \(rivalName) grows thicker with each passing week."
            ],
            failureNarratives: [
                "\(rivalName)'s people noticed your inquiries. They're watching you now.",
                "Your investigation hit a wall—someone warned \(rivalName)."
            ]
        ))

        // Secure Position category
        if let patron = patron {
            // Merged survivor of demonstrate_loyalty / repair_patron_relationship:
            // one patron-maintenance action. The gesture — and the favor gained —
            // scales up when the relationship has cooled.
            let favorLow = game.patronFavor < 40
            actions.append(PersonalAction(
                id: "private_audience",
                category: .securePosition,
                title: "Private meeting with \(patron.name)",
                description: favorLow
                    ? "Your relationship with \(patron.name) has cooled. Meet privately to make amends and restore favor."
                    : "Meet privately with your key ally to coordinate strategy.",
                costAP: 1,
                riskLevel: .low,
                requirements: ActionRequirements(minStanding: 40),
                effects: ["patronFavor": favorLow ? 10 : 6, "reputationLoyal": 5],
                isLocked: false,
                flavorText: "Face to face, ally to ally. Trust is built in private.",
                successNarratives: favorLow
                    ? [
                        "Your gesture of loyalty is accepted. The chill begins to thaw.",
                        "\(patron.name) appreciates your efforts to make amends.",
                        "The relationship is not fully repaired, but it's a start."
                    ]
                    : [
                        "\(patron.name) shares intelligence over tea. Your strategy aligns.",
                        "Over a private dinner, \(patron.name) voices concerns about mutual threats.",
                        "The meeting goes well. \(patron.name)'s commitment to your leadership deepens."
                    ]
            ))
        }

        // Undermine Rivals category
        if let rival = rival {
            actions.append(PersonalAction(
                id: "spread_rumors",
                category: .undermineRivals,
                title: "Spread rumors about \(rival.name)",
                description: "Let whispers of \(rival.name)'s failings circulate through the corridors.",
                costAP: 1,
                riskLevel: .medium,
                requirements: ActionRequirements(minNetwork: 20),
                effects: ["rivalThreat": -8, "reputationCunning": 5],
                isLocked: false,
                flavorText: "A whisper in the right ear can fell a giant.",
                successNarratives: [
                    "The rumors spread like wildfire. \(rival.name)'s reputation suffers.",
                    "People are talking about \(rival.name)'s alleged incompetence.",
                    "Your careful whisper campaign bears fruit."
                ],
                failureNarratives: [
                    "Someone traced the rumors back to you. \(rival.name) knows.",
                    "Your scheme was too obvious. Now you look petty."
                ]
            ))
        }

        return actions
    }

    // MARK: - Opportunity Actions (Dynamic based on game state)

    private func generateOpportunityActions(game: Game, patron: GameCharacter?, rival: GameCharacter?) -> [PersonalAction] {
        var actions: [PersonalAction] = []

        // High rivalry - opportunity to strike
        if game.rivalThreat >= 60, let rival = rival {
            actions.append(PersonalAction(
                id: "expose_rival_crisis",
                category: .undermineRivals,
                title: "Expose \(rival.name) at Standing Committee",
                description: "Use accumulated evidence to publicly challenge \(rival.name)'s position.",
                costAP: 2,
                riskLevel: .high,
                requirements: ActionRequirements(minStanding: 60, minNetwork: 40),
                effects: ["rivalThreat": -25, "standing": 10, "reputationRuthless": 15],
                isLocked: false,
                flavorText: "Strike when the iron is hot.",
                successNarratives: [
                    "Your accusations land. \(rival.name) is on the defensive.",
                    "The Standing Committee erupts. Your evidence is damning.",
                    "\(rival.name)'s allies begin to distance themselves."
                ],
                failureNarratives: [
                    "Your attack backfired. \(rival.name) had prepared a counter-accusation.",
                    "The leadership views your public attack as destabilizing."
                ]
            ))
        }

        // Counterplay for the corruption system: visible once the player has
        // something worth hiding. Effects are plain applyStat keys; discovery
        // risk rides the generic medium-risk roll (laundering can be caught).
        if game.wealthVisibility >= 20 || game.corruptionEvidence >= 20 {
            actions.append(PersonalAction(
                id: "launder_wealth",
                category: .securePosition,
                title: "Quiet the ledgers",
                description: "Move assets through trusted intermediaries and let certain records go missing.",
                costAP: 1,
                riskLevel: .medium,
                requirements: ActionRequirements(minNetwork: 20),
                effects: ["wealthVisibility": -18, "corruptionEvidence": -12, "personalWealth": -8],
                isLocked: false,
                flavorText: "Paper burns. Memories can be encouraged to fade.",
                successNarratives: [
                    "The ledgers are clean. The men who cleaned them know better than to remember.",
                    "Certain files have been re-archived. Incorrectly. Permanently.",
                    "Your wealth is quieter now. Quieter is safer."
                ]
            ))
        }

        // Household: presence is maintenance (harmony + pressure relief);
        // the corrective appears only once your network uncovers an informant.
        if let family = game.playerFamily, family.hasFamily {
            actions.append(PersonalAction(
                id: "family_evening",
                category: .securePosition,
                title: "An evening at home",
                description: "Set aside the red folders for one night. Your family carries your burdens too — and carries them better when you are present.",
                costAP: 1,
                riskLevel: .low,
                requirements: nil,
                effects: [:],
                isLocked: false,
                flavorText: "The apparatus can wait until morning.",
                successNarratives: [
                    "Dinner runs long. For a few hours the Republic does not exist.",
                    "Your family confides what they would never put in writing.",
                    "The household settles. Whatever pressure was building eases."
                ]
            ))

            if family.hasInformant && game.network >= 50 {
                actions.append(PersonalAction(
                    id: "root_out_informant",
                    category: .securePosition,
                    title: "Root out the informant at home",
                    description: "Your sources say someone in your household reports to the BPS. Confront them — whatever it costs.",
                    costAP: 2,
                    riskLevel: .low,
                    requirements: ActionRequirements(minNetwork: 50),
                    effects: [:],
                    isLocked: false,
                    flavorText: "Betrayal at the breakfast table."
                ))
            }
        }

        // Check for scandal flags that create opportunities
        if game.flags.contains("rival_scandal_brewing") {
            if let rival = rival {
                actions.append(PersonalAction(
                    id: "exploit_scandal",
                    category: .undermineRivals,
                    title: "Exploit \(rival.name)'s scandal",
                    description: "The moment has come to capitalize on \(rival.name)'s misfortune.",
                    costAP: 1,
                    riskLevel: .medium,
                    requirements: ActionRequirements(minNetwork: 25),
                    effects: ["rivalThreat": -20, "reputationCunning": 8],
                    isLocked: false,
                    flavorText: "Never let a good crisis go to waste."
                ))
            }
        }

        return actions
    }

    // MARK: - High Stakes Actions

    private func generateHighStakesActions(game: Game, patron: GameCharacter?, rival: GameCharacter?) -> [PersonalAction] {
        var actions: [PersonalAction] = []

        // Player is General Secretary — high stakes actions always available

        if let rival = rival {
            actions.append(PersonalAction(
                id: "denounce_rival",
                category: .makeYourPlay,
                title: "Formally denounce \(rival.name)",
                description: "Bring charges against \(rival.name) before the Central Committee.",
                costAP: 2,
                riskLevel: .high,
                requirements: ActionRequirements(
                    minStanding: 70,
                    minNetwork: 50,
                    requiredFlags: ["rival_evidence_collected"]
                ),
                effects: ["rivalThreat": -40, "standing": 15, "reputationRuthless": 20],
                isLocked: false,
                lockReason: "Requires Standing 70+, Network 50+, and collected evidence",
                flavorText: "The accusation is the weapon. The evidence is ammunition."
            ))
        }

        return actions
    }

    // MARK: - Purge Enemies Actions (General Secretary powers)

    private func generatePurgeActions(game: Game, rival: GameCharacter?) -> [PersonalAction] {
        var actions: [PersonalAction] = []
        let rivalName = rival?.name ?? "your rival"

        // Order Show Trial — wire to ShowTrialService
        actions.append(PersonalAction(
            id: "order_show_trial",
            category: .purgeEnemies,
            title: "Order show trial against \(rivalName)",
            description: "Initiate a public show trial to destroy \(rivalName)'s reputation and remove them from power.",
            costAP: 2,
            riskLevel: .high,
            requirements: ActionRequirements(
                minStanding: 50,
                minNetwork: 30,
                minPowerConsolidation: 30
            ),
            effects: ["rivalThreat": -20, "stability": -5, "reputationRuthless": 15, "eliteLoyalty": -8],
            isLocked: false,
            flavorText: "The courtroom becomes a theater of power.",
            actionNarrative: "You direct the security apparatus to prepare charges. The trial will be public, the verdict predetermined.",
            successNarratives: [
                "The trial is a spectacle. \(rivalName) confesses to crimes real and imagined.",
                "Cameras broadcast the humiliation. No one will dare challenge you after this.",
                "The verdict is guilty. \(rivalName) is led away to thunderous silence."
            ],
            failureNarratives: [
                "International observers condemn the trial. Domestic unrest grows.",
                "The accused refuses to confess. The trial becomes an embarrassment.",
                "Whispers spread that the charges were fabricated. Your legitimacy suffers."
            ]
        ))

        // Launch Anti-Corruption Campaign — merged survivor of
        // authorize_detention / purge_bureau / economic purge_ministry.
        // One prosecution-pipeline opener (GameEngine keys on this id) whose
        // target frame — rival faction, disloyal bureau, or sabotaged ministry
        // — varies the stat mix. The action card has no sub-choice picker, so
        // the frame reads off game state: strike the rival while they are a
        // threat, purge a bureau while the elite can absorb the shock,
        // otherwise blame a ministry for the economy.
        let frame: (description: String, risk: RiskLevel, effects: [String: Int], successes: [String], failures: [String])
        if rival != nil && game.rivalThreat >= 40 {
            frame = (
                description: "Target \(rivalName)'s faction with a sweeping corruption investigation. The tigers and flies will both be caught.",
                risk: .medium,
                effects: ["popularSupport": 8, "rivalThreat": -10, "eliteLoyalty": -5, "reputationRuthless": 8],
                successes: [
                    "Dozens of officials connected to your rival are placed under investigation.",
                    "The campaign sweeps through the bureaucracy. Your enemies tremble.",
                    "Public approval soars as corrupt officials are paraded before cameras."
                ],
                failures: [
                    "The investigations uncover uncomfortable connections to your own allies.",
                    "The campaign is seen as politically motivated. International credibility suffers."
                ]
            )
        } else if game.eliteLoyalty >= 50 {
            frame = (
                description: "Turn the campaign on a disloyal bureau: sweep out an entire tier of officials and restaff with loyalists.",
                risk: .high,
                effects: ["network": 8, "stability": -8, "eliteLoyalty": -12, "reputationRuthless": 15],
                successes: [
                    "The purged bureau is restaffed with your loyalists. Efficiency improves overnight.",
                    "The mass dismissals send a clear message: loyalty is not optional.",
                    "A generation of bureaucrats is swept aside. Your people take their places."
                ],
                failures: [
                    "The purge disrupts essential government functions. Problems cascade.",
                    "Experienced officials flee the apparatus. Institutional knowledge is lost.",
                    "The scale of the purge alarms even your supporters."
                ]
            )
        } else {
            frame = (
                description: "Blame economic failures on 'wreckers' and 'saboteurs' in a ministry. Deflects blame and instills fear.",
                risk: .medium,
                effects: ["stability": 3, "eliteLoyalty": -5, "standing": 5],
                successes: [
                    "The ministry's leadership is paraded before cameras as saboteurs. The failures now have a face.",
                    "Confessions are read into the record. The plan, it turns out, was perfect all along.",
                    "The purged ministry works double shifts. Fear is a kind of efficiency."
                ],
                failures: [
                    "The ministry grinds to a halt as officials stop signing anything at all.",
                    "No one believes the sabotage story. The whispers say the rot starts higher."
                ]
            )
        }

        actions.append(PersonalAction(
            id: "launch_anticorruption",
            category: .purgeEnemies,
            title: "Launch anti-corruption campaign",
            description: frame.description,
            costAP: 2,
            riskLevel: frame.risk,
            requirements: ActionRequirements(
                minStanding: 40,
                minPowerConsolidation: 20
            ),
            effects: frame.effects,
            isLocked: false,
            flavorText: "Anti-corruption is the sharpest sword in the arsenal.",
            actionNarrative: "You announce a campaign to root out corruption. Everyone understands who the real targets are.",
            successNarratives: frame.successes,
            failureNarratives: frame.failures
        ))

        return actions
    }

    // MARK: - Control Information Actions (General Secretary powers)

    private func generateInformationControlActions(game: Game) -> [PersonalAction] {
        var actions: [PersonalAction] = []

        // Suppress Samizdat — merged survivor of censor_foreign (its
        // smaller-number twin)
        actions.append(PersonalAction(
            id: "suppress_samizdat",
            category: .controlInformation,
            title: "Suppress underground press",
            description: "Crack down on samizdat publications and dissident networks that spread unauthorized information.",
            costAP: 1,
            riskLevel: .medium,
            requirements: ActionRequirements(
                minNetwork: 25,
                minPowerConsolidation: 20
            ),
            effects: ["stability": 4, "popularSupport": -3, "reputationRuthless": 5],
            isLocked: false,
            flavorText: "Every typewriter is a potential weapon against the state.",
            actionNarrative: "Security forces raid printing operations and confiscate materials. Dissident voices fall silent.",
            successNarratives: [
                "Underground printing presses are seized. The flow of samizdat slows.",
                "Key dissident organizers are identified and placed under surveillance.",
                "The information space is cleaner. Only approved voices remain."
            ],
            failureNarratives: [
                "The crackdown drives the underground press deeper, making it harder to monitor.",
                "Confiscated materials leak to foreign journalists. The story goes international."
            ]
        ))

        // Control Media Narrative — merged survivor of propaganda_directive
        actions.append(PersonalAction(
            id: "control_narrative",
            category: .controlInformation,
            title: "Control media narrative",
            description: "Shape newspaper coverage of recent events to present your policies in the most favorable light.",
            costAP: 1,
            riskLevel: .low,
            requirements: ActionRequirements(
                minPowerConsolidation: 15
            ),
            effects: ["popularSupport": 4, "standing": 3, "reputationCompetent": 5],
            isLocked: false,
            flavorText: "The pen is mightier than the sword when you control all the pens.",
            actionNarrative: "Editors receive clear instructions about what to emphasize and what to bury.",
            successNarratives: [
                "The morning papers tell exactly the story you wanted told.",
                "Coverage of your latest initiative is universally positive.",
                "Unflattering details about your policies disappear from the news cycle."
            ]
        ))

        return actions
    }

    // MARK: - Consolidate Power Actions (General Secretary powers)

    private func generateConsolidationActions(game: Game) -> [PersonalAction] {
        var actions: [PersonalAction] = []

        // Pack the Standing Committee — Tier D hook: real roster mutation.
        // Only offered while a genuinely hostile member sits on the committee
        // AND a credible loyalist is available to take the seat. On success
        // GameEngine calls applyPackStandingCommittee (below) to perform the
        // swap; the vote engine reads member dispositions, so one hostile
        // voice becomes one friendly voice on every future ballot.
        if let hostileTarget = PersonalActionGenerator.packCommitteeTarget(game: game),
           PersonalActionGenerator.packCommitteeLoyalist(game: game) != nil {
            actions.append(PersonalAction(
                id: "pack_standing_committee",
                category: .consolidatePower,
                title: "Pack the Standing Committee",
                description: "Engineer the replacement of \(hostileTarget.name) — the committee's most hostile voice — with a loyalist. The highest body must answer to you alone.",
                costAP: 2,
                riskLevel: .high,
                requirements: ActionRequirements(
                    minStanding: 60,
                    minNetwork: 40,
                    minPowerConsolidation: 35
                ),
                effects: ["eliteLoyalty": 10, "network": 5, "reputationCunning": 10, "stability": -3],
                isLocked: false,
                flavorText: "The Standing Committee should stand with you, or not stand at all.",
                actionNarrative: "Through a careful combination of pressure, inducement, and bureaucratic maneuvering, you arrange a personnel change at the highest level.",
                successNarratives: [
                    "Your loyalist takes their seat on the Standing Committee. The balance of power shifts.",
                    "The replaced member 'retires for health reasons.' Everyone understands.",
                    "The Standing Committee now has one more voice singing your tune."
                ],
                failureNarratives: [
                    "Your attempt to force a change is blocked by a coalition of moderates.",
                    "\(hostileTarget.name) fights back with powerful allies. Your move is checked."
                ]
            ))
        }

        // Modify Constitution — Tier D hook: each play forces the next
        // un-amended law from the fixed amendment slate through the Laws
        // registry (same pipeline as abolish_term_limits), one-time per law.
        // Once the slate is exhausted the action disappears. GameEngine calls
        // applyModifyConstitution (below) on success.
        if let (amendment, targetLaw) = PersonalActionGenerator.nextConstitutionalAmendment(game: game) {
            actions.append(PersonalAction(
                id: "modify_constitution",
                category: .consolidatePower,
                title: "Modify the constitution: \(amendment.edict)",
                description: "\(amendment.pitch) Target: \(targetLaw.name).",
                costAP: 2,
                riskLevel: .high,
                requirements: ActionRequirements(
                    minStanding: 70,
                    minPowerConsolidation: 50,
                    minEliteLoyalty: 40
                ),
                effects: ["standing": 5, "eliteLoyalty": -8, "stability": -5, "reputationCunning": 12],
                isLocked: false,
                flavorText: "The law is what you make it.",
                actionNarrative: "The People's Congress convenes to ratify amendments that were written in your office.",
                successNarratives: [
                    "The constitution is amended. Your powers are expanded. The legislature applauds.",
                    "Legal scholars note the changes give you unprecedented authority. They keep their observations private.",
                    "The constitutional framework now reflects the reality of your rule."
                ],
                failureNarratives: [
                    "Unexpected resistance within the legislature delays the amendments.",
                    "Legal experts publicly question the changes. International credibility suffers."
                ]
            ))
        }

        // Abolish Term Limits
        if !game.termLimitsAbolished {
            actions.append(PersonalAction(
                id: "abolish_term_limits",
                category: .consolidatePower,
                title: "Abolish term limits",
                description: "Remove the constitutional restriction on how long you can serve. Your rule will have no expiration date.",
                costAP: 2,
                riskLevel: .high,
                requirements: ActionRequirements(
                    minStanding: 75,
                    minPowerConsolidation: 60,
                    minEliteLoyalty: 50
                ),
                effects: ["standing": 10, "eliteLoyalty": -15, "stability": -8, "popularSupport": -5, "reputationRuthless": 10],
                isLocked: false,
                flavorText: "Why should the people's mandate have an expiration date?",
                actionNarrative: "The legislature votes to remove presidential term limits. The vote is nearly unanimous. It had to be.",
                successNarratives: [
                    "Term limits are abolished. You can rule for as long as you see fit.",
                    "The rubber-stamp legislature approves the change. The world watches in silence.",
                    "Your hold on power is now constitutionally unlimited. The dynasty begins."
                ],
                failureNarratives: [
                    "Even your loyalists balk at removing all checks on power. The motion is tabled.",
                    "Street protests erupt at the attempt. International sanctions are threatened."
                ]
            ))
        }

        // Create New Security Agency
        actions.append(PersonalAction(
            id: "create_security_agency",
            category: .consolidatePower,
            title: "Create parallel security agency",
            description: "Establish a new security apparatus that answers only to you, bypassing existing institutional chains of command.",
            costAP: 2,
            riskLevel: .high,
            requirements: ActionRequirements(
                minStanding: 55,
                minNetwork: 35,
                forbiddenFlags: ["parallel_security_created"],
                minPowerConsolidation: 40
            ),
            effects: ["network": 12, "militaryLoyalty": -5, "eliteLoyalty": -5, "stability": -3, "reputationRuthless": 8],
            isLocked: false,
            flavorText: "Trust no one institution. Control them all through competition.",
            actionNarrative: "You sign the decree establishing a new security directorate with broad authority and a direct reporting line to your office.",
            successNarratives: [
                "The new agency begins operations immediately. Its loyalty is to you personally.",
                "Existing security services eye the newcomer warily. That's the point.",
                "A parallel power structure now exists, answering only to the General Secretary."
            ],
            failureNarratives: [
                "Military and existing security leaders push back against the new competitor.",
                "The new agency struggles to recruit competent personnel from suspicious existing services."
            ]
        ))

        return actions
    }

    // MARK: - Tier D Hook Execution (called from GameEngine on action success)

    /// The most hostile NPC on the Standing Committee (full or candidate
    /// member; the chair seat is out of reach). Used both to gate/describe
    /// `pack_standing_committee` at generation time and to pick the ousted
    /// member at execution time, so the card never lies about its target.
    static func packCommitteeTarget(game: Game) -> GameCharacter? {
        guard let committee = game.standingCommittee else { return nil }
        return (committee.fullMemberIds + committee.candidateMemberIds)
            .compactMap { id in game.characters.first { $0.templateId == id && $0.isActive } }
            .filter { $0.disposition <= BalanceConfig.packCommitteeHostileDispositionMax }
            .min { $0.disposition < $1.disposition }
    }

    /// The best-disposed senior official available to take the vacated seat.
    /// Deterministic (highest disposition wins) — no RNG, so generation-time
    /// preview and execution agree.
    static func packCommitteeLoyalist(game: Game) -> GameCharacter? {
        guard let committee = game.standingCommittee else { return nil }
        return game.characters
            .filter {
                $0.isActive
                    && !committee.isMember($0.templateId)
                    && ($0.positionIndex ?? 0) >= BalanceConfig.packCommitteeLoyalistMinSeniority
                    && $0.disposition >= BalanceConfig.packCommitteeLoyalistMinDisposition
            }
            .max { $0.disposition < $1.disposition }
    }

    /// Tier D hook for `pack_standing_committee`: swap the committee's most
    /// hostile member for a loyalist. Real roster mutation — the vote engine
    /// (StandingCommitteeMeetingService) iterates memberIds and scores votes
    /// off disposition, so the swap shifts every future ballot. The ousted
    /// member keeps their administrative post but leaves with a grudge deep
    /// enough to feed ConspiracyService's aggrieved-candidate pool.
    /// Returns a narrative line to append to the outcome, or nil if state
    /// shifted since generation (no mutation happens in that case).
    static func applyPackStandingCommittee(game: Game) -> String? {
        guard let committee = game.standingCommittee,
              let target = packCommitteeTarget(game: game),
              let loyalist = packCommitteeLoyalist(game: game) else { return nil }

        // The loyalist inherits the exact seat type (full or candidate).
        if let index = committee.fullMemberIds.firstIndex(of: target.templateId) {
            committee.fullMemberIds[index] = loyalist.templateId
        } else if let index = committee.candidateMemberIds.firstIndex(of: target.templateId) {
            committee.candidateMemberIds[index] = loyalist.templateId
        } else {
            return nil
        }
        StandingCommitteeService.shared.updateFactionBalance(committee: committee, game: game)

        // Losing a seat by the Chairman's hand cuts deeper than losing an
        // election (compare runPartyCongressElection's -10/-15).
        target.disposition = max(-100, target.disposition - BalanceConfig.packCommitteeOustedDispositionHit)
        target.grudgeLevel = max(-100, target.grudgeLevel - BalanceConfig.packCommitteeOustedGrudgeHit)

        loyalist.disposition = min(100, loyalist.disposition + BalanceConfig.packCommitteeLoyalistDispositionGain)
        loyalist.gratitudeLevel = min(100, loyalist.gratitudeLevel + BalanceConfig.packCommitteeLoyalistGratitudeGain)

        return "\(target.name) announces their retirement from the Standing Committee for reasons of health. \(loyalist.name) is confirmed to the vacant seat before the ink dries. \(target.name) keeps their office, their car, and a very long memory."
    }

    /// The amendment slate behind `modify_constitution`: applied in order,
    /// one-time per law, wired through the Laws registry exactly like
    /// `abolish_term_limits`. A law already moved — by this action or by a
    /// Standing Committee vote — is skipped.
    struct ConstitutionalAmendment {
        let lawId: String
        let targetState: LawState
        let edict: String     // stamped name of the amendment (shown in the action title)
        let pitch: String     // action-card description
        let result: String    // narrative appended to the outcome on success
    }

    static let constitutionalAmendments: [ConstitutionalAmendment] = [
        ConstitutionalAmendment(
            lawId: "collective_leadership",
            targetState: .abolished,
            edict: "Unified Leadership",
            pitch: "Abolish the Collective Leadership Principle. War, peace, and constitutional change will no longer require Standing Committee consensus — only your signature.",
            result: "The Collective Leadership Principle is stricken from the constitution. Major decisions of state now require exactly one signature."
        ),
        ConstitutionalAmendment(
            lawId: "appointment_approval",
            targetState: .abolished,
            edict: "Cadre Authority",
            pitch: "Abolish the Appointment Confirmation Process. Ministers and regional secretaries will serve at the Chairman's pleasure, not the committee's.",
            result: "The confirmation process is abolished. Every senior chair in the Republic is now filled by one pen."
        ),
        ConstitutionalAmendment(
            lawId: "assembly_rights",
            targetState: .strengthened,
            edict: "Public Order",
            pitch: "Entrench the Public Assembly Regulations as a permanent emergency-powers article. Any gathering may be dispersed on the Chairman's standing authority.",
            result: "The public-order article is entrenched. The street now assembles only by permission."
        )
    ]

    /// Next un-amended law on the slate, or nil when the slate is exhausted
    /// (which retires the action).
    static func nextConstitutionalAmendment(game: Game) -> (amendment: ConstitutionalAmendment, law: Law)? {
        for amendment in constitutionalAmendments {
            guard let law = game.laws.first(where: { $0.lawId == amendment.lawId }),
                  !law.hasBeenModified else { continue }
            return (amendment, law)
        }
        return nil
    }

    /// Tier D hook for `modify_constitution`: force the next amendment
    /// through the Laws registry (decree path — same bookkeeping as the
    /// abolish_term_limits case in GameEngine), bump elite resentment, and
    /// schedule the delayed backlash the SC vote pipeline would have
    /// scheduled (StandingCommitteeService.generateLawConsequences is
    /// private; its institutional/political patterns are mirrored here).
    /// Returns a narrative line for the outcome, or nil if the slate is
    /// somehow already exhausted.
    static func applyModifyConstitution(game: Game) -> String? {
        guard let (amendment, law) = nextConstitutionalAmendment(game: game) else { return nil }

        law.modify(to: amendment.targetState, by: "The Chairman", forced: true, turn: game.turnNumber)
        game.lawsModifiedCount += 1
        game.setIntVariable(
            "elite_resentment",
            min(100, game.intVariable("elite_resentment") + BalanceConfig.constitutionAmendmentEliteResentment)
        )

        let severity = amendment.targetState == .abolished ? 3 : 1
        let consequence: ScheduledConsequence
        if law.lawCategory == .institutional {
            consequence = ScheduledConsequence(
                triggerTurn: game.turnNumber + BalanceConfig.constitutionAmendmentBacklashDelayTurns,
                type: .eliteBacklash,
                magnitude: 20 * severity,
                description: "Elite backlash to \(law.name) amendment",
                relatedLawId: law.lawId
            )
        } else {
            consequence = ScheduledConsequence(
                triggerTurn: game.turnNumber + BalanceConfig.constitutionAmendmentBacklashDelayTurns,
                type: .popularUnrest,
                magnitude: 10 * severity,
                description: "Popular reaction to \(law.name) amendment",
                relatedLawId: law.lawId
            )
        }
        law.addConsequence(consequence)

        return "The Amendment on \(amendment.edict) is ratified by acclamation. \(amendment.result)"
    }
}
