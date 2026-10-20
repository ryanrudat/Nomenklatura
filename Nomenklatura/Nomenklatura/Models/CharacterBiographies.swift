//
//  CharacterBiographies.swift
//  Nomenklatura
//
//  Deep biographical data for major characters
//  Contains extended histories, family connections, and discoverable secrets
//

import Foundation

// MARK: - Biography Data Structures

/// Extended biography for a character with deep narrative content
struct CharacterBiography: Codable, Identifiable {
    var id: String // matches character id
    var fullName: String
    var aliases: [String] // other names they've used
    var ageCategory: String // "elderly", "middle-aged", "young", "very young"
    var birthPlace: String
    var isDeceased: Bool // if deceased
    var education: [EducationEntry]
    var careerTimeline: [BiographyCareerEvent]
    var familyTree: FamilyTree
    var personalTraits: PersonalTraits
    var revolutionaryHistory: RevolutionaryHistory
    var darkSecrets: [DarkSecret] // deeper than CharacterSecret
    var quotations: [CharacterQuote] // things they've said
    var physicalDescription: String
    var psychologicalProfile: String
}

struct EducationEntry: Codable {
    var institution: String
    var years: String
    var degree: String?
    var notes: String
}

struct BiographyCareerEvent: Codable {
    var era: String // "before the Revolution", "during the Revolution", "after the Revolution", etc.
    var position: String
    var location: String
    var significance: String
}

struct FamilyTree: Codable {
    var father: FamilyMember?
    var mother: FamilyMember?
    var spouse: FamilyMember?
    var children: [FamilyMember]
    var siblings: [FamilyMember]
    var extendedFamily: [FamilyMember] // significant relatives
}

struct FamilyMember: Codable {
    var name: String
    var relation: String
    var status: String // alive, deceased, unknown
    var occupation: String?
    var notes: String
    var isSecret: Bool // hidden from player initially
}

struct PersonalTraits: Codable {
    var vices: [String]
    var virtues: [String]
    var fears: [String]
    var desires: [String]
    var habits: [String]
    var beliefs: [String]
}

struct RevolutionaryHistory: Codable {
    var joinedMovement: String // "before the Revolution", "during the Revolution", etc.
    var recruitedBy: String?
    var civilWarRole: String
    var purgeExperience: String
    var keyMoments: [HistoricalMoment]
}

struct HistoricalMoment: Codable {
    var era: String // "before the Revolution", "during the Revolution", "during the Purges", etc.
    var event: String
    var impact: String
    var witnesses: [String] // character ids who know about this
}

struct DarkSecret: Codable, Identifiable {
    var id: String
    var title: String
    var fullContent: String // longer than CharacterSecret
    var discoveryDifficulty: Int // 1-10
    var evidenceLocations: [String] // where proof can be found
    var potentialConsequences: String
    var whoKnows: [String] // character ids
    var canBeUsedFor: [String] // blackmail, alliance, exposure, etc.
}

struct CharacterQuote: Codable {
    var quote: String
    var context: String
    var era: String? // "before the Revolution", "during the Purges", etc.
    var isPublic: Bool
}

// MARK: - Biography Provider

class CharacterBiographyProvider {
    static let shared = CharacterBiographyProvider()

    private var biographies: [String: CharacterBiography] = [:]

    private init() {
        loadBiographies()
    }

    func getBiography(for characterId: String) -> CharacterBiography? {
        return biographies[characterId]
    }

    private func loadBiographies() {
        // Load all deep biographies
        // NOTE: IDs must match templateIds in CampaignConfig.swift

        // Top Leadership
        biographies["brenner"] = createMitchellBiography()      // Teodar Brennane (General Secretary)
        biographies["ozols"] = createCarterBiography()          // Arvel Ozvane

        // Security Services Track
        biographies["wallace"] = createWallaceBiography()
        biographies["edwards"] = createEdwardsBiography()
        biographies["strickland"] = createStricklandBiography()
        biographies["reynolds"] = createReynoldsBiography()

        // Party Apparatus Track
        biographies["morozova"] = createPattersonBiography()    // Ilka Morvesk
        biographies["kadaris"] = createHendersonBiography()     // Doran Kadesk
        biographies["steinmetz"] = createHoffmanBiography()     // Halvek Stennar
        biographies["polzin"] = createRawlingsBiography()       // Joric Polvane
        biographies["kirillova"] = createDonovanBiography()     // Vessa Kirane

        // State Ministry Track
        biographies["crawford"] = createCrawfordBiography()
        biographies["mason"] = createMasonBiography()
        biographies["sullivan_i"] = createSullivanBiography()
        biographies["collins"] = createCollinsBiography()

        // Economic Planning Track
        biographies["kowalski"] = createKowalskiBiography()
        biographies["carpenter"] = createCarpenterBiography()
        biographies["erickson"] = createEricksonBiography()

        // Military-Political Track
        biographies["fletcher"] = createFletcherBiography()
        biographies["spencer"] = createSpencerBiography()
        biographies["bodine"] = createBodineBiography()
        biographies["thompson"] = createThompsonBiography()
    }

    // MARK: - Teodar Brennane Biography

    private func createMitchellBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "brenner",
            fullName: "Teodar Brennane",
            aliases: ["Comrade Secretary", "The Gray Man"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Torvesk Public Schools",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Left school at 14 to work in the factories"
                ),
                EducationEntry(
                    institution: "Workers' Night School",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Self-educated in revolutionary theory and economics"
                ),
                EducationEntry(
                    institution: "League Cadre Institute, Zimograd",
                    years: "pre-Revolution",
                    degree: "Certificate in Revolutionary Leadership",
                    notes: "One year training with the the League's Liaison Bureau; met future Zimograd leaders"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Factory Worker", location: "Torvesk", significance: "First exposure to labor organizing"),
                BiographyCareerEvent(era: "during the Hungry Years", position: "Union Shop Steward", location: "Torvesk", significance: "Began organizing activities"),
                BiographyCareerEvent(era: "during the Hungry Years", position: "Youth League Organizer", location: "the Torvesk Belt", significance: "Rose to prominence under Kest's patronage"),
                BiographyCareerEvent(era: "during the Revolution", position: "Revolutionary Militia Commander", location: "Torvesk", significance: "Led workers' militia during March on Kestrane"),
                BiographyCareerEvent(era: "at the Revolution's end", position: "Deputy Commissar of Labor", location: "Kestrane", significance: "First government position after Revolution"),
                BiographyCareerEvent(era: "during the Purges", position: "Commissar of Heavy Industry", location: "Kestrane", significance: "Oversaw wartime production"),
                BiographyCareerEvent(era: "years later", position: "General Secretary", location: "Kestrane", significance: "Succeeded Kest under mysterious circumstances")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "James Brennane Sr.",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Factory Foreman",
                    notes: "Died of tuberculosis. Union man who taught Haldor the importance of solidarity.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Mary Brennane (née O'Brien)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Seamstress",
                    notes: "Immigrant worker. Died during the Rising, caught in crossfire in Torvesk.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Eleanor Brennane (née Kovarn)",
                    relation: "Wife",
                    status: "Deceased",
                    occupation: "Party Organizer",
                    notes: "Committed suicide after learning Haldor had signed death warrants for Eleanor's cousins during the Purges. Official cause: 'illness.'",
                    isSecret: true
                ),
                children: [
                    FamilyMember(
                        name: "James Teodar Brennane Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Army Officer (Captain)",
                        notes: "Estranged from father. Suspects truth about mother's death.",
                        isSecret: false
                    )
                ],
                siblings: [
                    FamilyMember(
                        name: "Thomas Brennane",
                        relation: "Brother",
                        status: "Deceased",
                        occupation: "Steel Worker",
                        notes: "Killed at the Battle of Torvesk. A genuine martyr.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Insomnia", "Whiskey (private)", "Paranoid vigilance"],
                virtues: ["Tireless work ethic", "Genuine care for workers", "Strategic patience"],
                fears: ["Exposure of wife's suicide", "Being seen as weak", "Kest's ghost"],
                desires: ["Historical vindication", "Son's reconciliation", "Peaceful death in bed"],
                habits: ["Reads reports until 2am", "Takes long walks alone", "Writes letters never sent"],
                beliefs: ["Socialism was worth the cost", "The ends justify the means", "There was no choice"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Hungry Years",
                recruitedBy: "Chairman Lorin Kest",
                civilWarRole: "Torvesk Workers' Militia Commander; secured the city during the March on Kestrane",
                purgeExperience: "Signed death warrants for 47 people, including wife's cousins. Protected by Kest until Kest died.",
                keyMoments: [
                    HistoricalMoment(
                        era: "during the Revolution",
                        event: "The March on Kestrane",
                        impact: "Led the Torvesk column. Kest trusted Brennane with the rear guard.",
                        witnesses: ["ozols", "wallace", "kadaris"]
                    ),
                    HistoricalMoment(
                        era: "during the Purges",
                        event: "The Kovarn Warrants",
                        impact: "Signed death warrants for the Kovarn cousins (their wife's family) to prove loyalty during the Purges.",
                        witnesses: ["wallace"]
                    ),
                    HistoricalMoment(
                        era: "years later",
                        event: "Kest's Death",
                        impact: "Was with Kest the night Kest died. Official story: heart attack. Some whisper poison.",
                        witnesses: ["wallace"]
                    )
                ]
            ),
            darkSecrets: [
                DarkSecret(
                    id: "mitchell_wife_suicide",
                    title: "Eleanor's Suicide",
                    fullContent: "Eleanor Brennane did not die of 'illness' during the Purges. Eleanor died by hanging in their apartment, a suicide, after discovering that Haldor had personally signed the death warrants for Eleanor's own cousins, the Kovarn family members accused in the the Dalmar Interior Conspiracy. Eleanor left a note that Valesk confiscated. The note is in Valesk's private files. Haldor found the body. Brennane has never forgiven themselves, but has never stopped signing warrants either.",
                    discoveryDifficulty: 8,
                    evidenceLocations: ["Valesk's private vault", "Dr. Petrane's medical records (sealed)", "The apartment building superintendent's memory"],
                    potentialConsequences: "If exposed, would shatter Brennane's image as the 'Gray Man' who does what's necessary without emotion. Brennane's son would see long-held suspicions confirmed. Political rivals could use it to paint Brennane as unstable.",
                    whoKnows: ["wallace"],
                    canBeUsedFor: ["blackmail", "alliance (if approached sympathetically)", "exposure"]
                ),
                DarkSecret(
                    id: "mitchell_fitzgerald",
                    title: "The Night Kest Died",
                    fullContent: "Brennane was with Kest the night of the night Kest died. They were alone in Kest's study, drinking whiskey, discussing the future. Kest was ill—genuinely ill—but not dying. Kest was planning reforms that would have weakened the security apparatus. Valesk had asked Brennane to 'make sure the Chairman gets the medicine.' Brennane gave Kest the pills. Kest never woke up. Brennane calls it mercy in private. Brennane knows it was murder.",
                    discoveryDifficulty: 10,
                    evidenceLocations: ["Valesk's memory", "The pharmacist who filled the prescription (deceased)", "Brennane's own conscience"],
                    potentialConsequences: "Absolute destruction. The murder of the Revolution's father would delegitimize the entire current government. Brennane would be executed. Valesk would fall with Brennane.",
                    whoKnows: ["wallace"],
                    canBeUsedFor: ["blackmail (if discovered)", "leverage over Valesk (mutual destruction)"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "The Revolution asked everything of us. We gave it. Some of us are still paying.",
                    context: "Private conversation with Valesk, years after the Purges",
                    era: "present day",
                    isPublic: false
                ),
                CharacterQuote(
                    quote: "History will judge us by what we built, not by what we destroyed to build it.",
                    context: "Address to the Party Congress",
                    era: "in recent years",
                    isPublic: true
                ),
                CharacterQuote(
                    quote: "Eleanor understood. At the end, everything was clear. That's why living with it was impossible.",
                    context: "Whispered to no one, drunk, alone",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Tall and gaunt, with gray hair that was once black. Deep-set eyes that have seen too much. Moves slowly, deliberately—conserving energy for the work. Wears plain gray suits. Hands are surprisingly rough—they still remember the factory floor. A face that might have been handsome once, now carved by exhaustion and grief into something more severe.",
            psychologicalProfile: "Brennane is a man divided within. Brennane genuinely believes in the Revolution and its goals—workers' liberation, equality, the end of exploitation. They also know the terrible price that has been paid, and they have paid more of it than most. Their wife's suicide haunts them, but they have not changed their methods because they cannot admit the methods were wrong. They work twenty-hour days partly from dedication, partly from fear of being alone with their thoughts. They trust Valesk because the two are bound by shared guilt. They fear their son because James represents the judgment Brennane deserves. They lead the Republic because no one else can, and because stopping would mean facing what they have become."
        )
    }

    // MARK: - Chairman Valesk Biography

    private func createWallaceBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "wallace",
            fullName: "Edrik Valesk",
            aliases: ["Director", "The Old Man", "The Shadow"],
            ageCategory: "elderly",
            birthPlace: "Port Selveth, Selveth",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Harbor District Public School, Port Selveth",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Immigrant education. Learned the national language as second language."
                ),
                EducationEntry(
                    institution: "Port Selveth City College",
                    years: "pre-Revolution",
                    degree: "Incomplete (left for the war)",
                    notes: "Studied law. Too poor to continue after father's death."
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Factory Worker", location: "Port Selveth", significance: "Radicalized by working conditions"),
                BiographyCareerEvent(era: "during the Hungry Years", position: "Communist Party Organizer", location: "Port Selveth", significance: "Joined the underground movement"),
                BiographyCareerEvent(era: "during the Hungry Years", position: "Revolutionary Intelligence", location: "Nationwide", significance: "Built the first revolutionary spy networks"),
                BiographyCareerEvent(era: "during the Revolution", position: "Security Chief, Revolutionary Forces", location: "Mobile", significance: "Ran counter-intelligence during Rising"),
                BiographyCareerEvent(era: "at the Revolution's end", position: "Deputy Director, State Security Commission", location: "Kestrane", significance: "Second to Morrith"),
                BiographyCareerEvent(era: "during the Purges", position: "Director, State Security Commission", location: "Kestrane", significance: "Succeeded Morrith (whom Valesk destroyed)")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Aaron Valesk (né Walinsky)",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Tailor",
                    notes: "Came to Kestrane from the Belt dormitories. Died of influenza. Changed the family name to Valesk for the capital.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Rebecca Valesk (née Goldstein)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Seamstress",
                    notes: "Died in a tenement fire during the Revolution. Valesk was too busy to attend the funeral.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Sarah Valesk (née Bernstein)",
                    relation: "Wife",
                    status: "Deceased",
                    occupation: "Teacher",
                    notes: "Died of cancer. The only person Valesk ever truly loved. Valesk visits the grave weekly.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "David Valesk",
                        relation: "Son",
                        status: "Deceased",
                        occupation: "Soldier",
                        notes: "Killed in the Border War, fighting foreign forces in the Varesh March. David's death broke something in Valesk.",
                        isSecret: false
                    )
                ],
                siblings: [
                    FamilyMember(
                        name: "Ruth Abramson (née Valesk)",
                        relation: "Sister",
                        status: "Alive",
                        occupation: "School Administrator",
                        notes: "Lives in the Torvesk Belt. They exchange letters on holidays. Ruth is the only family Valesk has left.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Chess (obsessive)", "Collecting secrets", "Inability to trust"],
                virtues: ["Absolute loyalty to chosen causes", "Never forgets a kindness", "Protects their people"],
                fears: ["Dying alone", "Being forgotten", "Making the same mistakes as Morrith"],
                desires: ["A worthy successor", "Vindication of their methods", "To see their son's grave one more time"],
                habits: ["Keeps files on everyone", "Speaks softly", "Never raises their voice—there's no need to", "Visits their wife's grave on Sundays"],
                beliefs: ["Trust no one completely", "The state must be protected from its enemies", "The ends justify the means—but only if you win"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Hungry Years",
                recruitedBy: "Underground party organizers",
                civilWarRole: "Built and ran the revolutionary intelligence apparatus. Identified and neutralized government infiltrators. Saved the Revolution through information warfare.",
                purgeExperience: "Ran the Purges under Morrith, then destroyed Morrith and took over the post. Has personally overseen thousands of interrogations. Has never personally tortured anyone—there are people for that.",
                keyMoments: [
                    HistoricalMoment(
                        era: "during the Revolution",
                        event: "The Morrith Files",
                        impact: "Discovered Morrith was fabricating evidence. Kept the information until useful.",
                        witnesses: ["edwards"]
                    ),
                    HistoricalMoment(
                        era: "during the Purges",
                        event: "The Fall of Morrith",
                        impact: "Exposed Morrith's fabrications (selectively). Took the position. Inherited the files.",
                        witnesses: ["brenner", "edwards"]
                    ),
                    HistoricalMoment(
                        era: "during the Purges",
                        event: "The Stavrane Interrogation",
                        impact: "Personally oversaw the interrogation of General Stavrane. Never broke Stavrane. Signed the death warrant anyway.",
                        witnesses: ["edwards", "ozols"]
                    )
                ]
            ),
            darkSecrets: [
                DarkSecret(
                    id: "wallace_blackwood_murder",
                    title: "Morrith's End",
                    fullContent: "Director Samel Morrith did not die in an 'accident' during the Purges. Valesk arranged the death to look like a car crash. Morrith knew too much and was becoming erratic—and might have exposed the fabricated nature of many Purge trials. Valesk removed Morrith surgically. Valesk inherited Morrith's files, methods, and guilt. Valesk tells themselves they were better than Morrith. Valesk hopes it's true.",
                    discoveryDifficulty: 9,
                    evidenceLocations: ["The mechanic who 'serviced' Morrith's car (deceased)", "Valesk's private journals (if they exist)", "Morrith's hidden papers (location unknown)"],
                    potentialConsequences: "Would prove the security apparatus has been run by murderers and liars from the beginning. Would delegitimize the entire Purge apparatus.",
                    whoKnows: [],
                    canBeUsedFor: ["blackmail", "exposure"]
                ),
                DarkSecret(
                    id: "wallace_son_sacrifice",
                    title: "David's Assignment",
                    fullContent: "Valesk's son David was assigned to a suicide mission in the Varesh March—an assault on a fortified position that command knew was hopeless. Valesk could have intervened. They had the power. They chose not to, because pulling their son from danger would have looked like favoritism. David died, and Valesk has never forgiven themselves. Valesk keeps David's last letter in a desk drawer.",
                    discoveryDifficulty: 6,
                    evidenceLocations: ["Military records (classified)", "David's letters (in Valesk's possession)", "The surviving members of David's unit"],
                    potentialConsequences: "Humanizing. Would make Valesk vulnerable if used against them. Could also create sympathy if revealed carefully.",
                    whoKnows: [],
                    canBeUsedFor: ["leverage", "building alliance through shared grief"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "I know where the bodies are buried, Comrade. I buried most of them myself.",
                    context: "To a rival who threatened exposure, after the Purges",
                    era: "after the Purges",
                    isPublic: false
                ),
                CharacterQuote(
                    quote: "The Revolution requires clean hands and dirty work. I do the dirty work so others can keep their hands clean.",
                    context: "To a young officer questioning methods",
                    era: "years later",
                    isPublic: false
                ),
                CharacterQuote(
                    quote: "My son died believing in something. That's more than most people get.",
                    context: "Alone, at David's grave, annually",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Small and unremarkable—deliberately so. Gray hair, gray suit, gray demeanor. Spectacles to peer over when making a point. Moves quietly; appears in rooms without warning. Hands that never shake. Eyes that miss nothing. The kind of man you wouldn't look at twice, which is exactly how Valesk wants it.",
            psychologicalProfile: "Valesk is the most dangerous man in the Republic, and knows it. Valesk has survived longer than anyone in the security apparatus by understanding the system perfectly. They believe absolutely in the necessity of their work—the Revolution has enemies, and someone must protect it. They also believe they are damned for what they have done. They lost their son to the cause and their soul to the methods. They are looking for a successor who can do the job without becoming what Valesk has become. Edrane is the obvious choice, but Valesk isn't sure Edrane can carry the weight. Valesk maintains Brennane in power because Brennane is useful and because the two are bound by shared guilt. Valesk keeps files on everyone because knowledge is power and trust is weakness. Valesk is not evil—they genuinely believe in what they do—but they are not good either. They are necessary, and they hate themselves for it."
        )
    }

    // MARK: - Marshal Ozvane Biography

    private func createCarterBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "ozols",
            fullName: "Arvel Ozvane",
            aliases: ["The General", "Old Ray", "The Lion of Torvesk"],
            ageCategory: "middle-aged",
            birthPlace: "the Dalmar Interior, Agricultural Region",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Rural Public Schools, the Dalmar Interior",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Education ended at 14. Limited opportunities in the agricultural region."
                ),
                EducationEntry(
                    institution: "Army Correspondence Courses",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Self-educated in military history and tactics while fighting"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Farm Laborer", location: "the Dalmar Interior", significance: "Worked the fields until age 18"),
                BiographyCareerEvent(era: "during the Hungry Years", position: "Railroad Worker", location: "Torvesk", significance: "Migrated to the industrial zone. Joined the Brotherhood."),
                BiographyCareerEvent(era: "during the Hungry Years", position: "Labor Organizer", location: "Torvesk", significance: "Organized workers despite threats"),
                BiographyCareerEvent(era: "during the Revolution", position: "Militia Commander", location: "Torvesk", significance: "Led workers' militia in the Battle of Torvesk"),
                BiographyCareerEvent(era: "at the Revolution's end", position: "General, People's Army", location: "Various", significance: "Commander of the 3rd Revolutionary Corps"),
                BiographyCareerEvent(era: "after the Purges", position: "Deputy Commander, Armed Forces", location: "Kestrane", significance: "Second-highest military position"),
                BiographyCareerEvent(era: "present day", position: "Deputy General Secretary", location: "Kestrane", significance: "Moved into civilian leadership")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Elijah Ozvane",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Farm Laborer",
                    notes: "Killed by a mob for 'disrespecting' a landlord. Raymond was sixteen.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Ruth Ozvane (née Jackson)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Domestic Worker",
                    notes: "Died of exhaustion and heartbreak after years of poverty. Raymond carries their mother's photograph.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Elizabeth Ozvane (née Brekund)",
                    relation: "Wife",
                    status: "Deceased",
                    occupation: "Teacher",
                    notes: "Married into the Brekund family—Commissar Brekund's niece. Died of pneumonia. A genuine love match despite the political advantages.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Mattis Ozvane",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Army Colonel",
                        notes: "Following in their father's footsteps. Raymond is proud and terrified for Mattis.",
                        isSecret: false
                    ),
                    FamilyMember(
                        name: "Ruth Ozvane",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Doctor",
                        notes: "Named after Raymond's mother. Works in the Torvesk Belt. Rarely visits.",
                        isSecret: false
                    )
                ],
                siblings: [
                    FamilyMember(
                        name: "James Ozvane",
                        relation: "Brother",
                        status: "Deceased",
                        occupation: "Worker",
                        notes: "Killed at the Battle of Torvesk. Raymond held James until the end.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Bourbon (carefully hidden)", "Rage (suppressed)", "Pride"],
                virtues: ["Loyalty to their troops", "Physical courage", "Honesty (unusual in leadership)"],
                fears: ["Failing their soldiers again", "Their son dying in war", "Being remembered as a politician rather than a soldier"],
                desires: ["Peace (genuine)", "Their son's safety", "To stop fighting someday"],
                habits: ["Rises at 5am", "Exercises despite age", "Writes letters to their dead wife"],
                beliefs: ["The Revolution liberated the workers", "Violence is sometimes necessary", "There has been enough killing"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Hungry Years",
                recruitedBy: "Industrial union organizers",
                civilWarRole: "Commander, Workers' Militia. Led the defense of Torvesk for 90 days. Won the battle that broke the old regime's forces in the industrial heartland.",
                purgeExperience: "Testified at the Trial of the Thirty-Six—against General Stavrane, their former commander. Ozvane has never forgiven themselves.",
                keyMoments: [
                    HistoricalMoment(
                        era: "before the Revolution",
                        event: "Father's Murder",
                        impact: "Made Raymond a revolutionary. Raymond swore the system would pay.",
                        witnesses: []
                    ),
                    HistoricalMoment(
                        era: "during the Revolution",
                        event: "The Battle of Torvesk",
                        impact: "90 days of street-to-street fighting. Lost their brother. Won the industrial zone. Became a legend.",
                        witnesses: ["fletcher", "thompson", "bodine"]
                    ),
                    HistoricalMoment(
                        era: "during the Revolution",
                        event: "The Retreat at Highland",
                        impact: "Ordered retreating soldiers shot to prevent a rout. Saved the battle. Killed their own men.",
                        witnesses: ["fletcher"]
                    ),
                    HistoricalMoment(
                        era: "during the Purges",
                        event: "The Stavrane Trial",
                        impact: "Testified against Stavrane—their commander, their mentor. The guilt has never faded.",
                        witnesses: ["wallace", "fletcher", "brenner"]
                    )
                ]
            ),
            darkSecrets: [
                DarkSecret(
                    id: "carter_shooting_retreat",
                    title: "The Highland Decimation",
                    fullContent: "During the Battle of Highland, Ozvane's forces were retreating in disorder. Enemy troops were pursuing. To stop the rout, Ozvane ordered their officers to shoot any man who ran. Seventeen soldiers died by their own side's bullets. The line held. The battle was won. Ozvane has never admitted this in public. The soldiers who witnessed it are mostly dead. Fessane knows. They never speak of it.",
                    discoveryDifficulty: 7,
                    evidenceLocations: ["Fessane's memory", "Survivors from the Highland campaign", "Ozvane's unpublished memoirs (if they exist)"],
                    potentialConsequences: "Would complicate Ozvane's image as a beloved military leader. Some would understand; others would call it murder.",
                    whoKnows: ["fletcher"],
                    canBeUsedFor: ["blackmail", "leverage"]
                ),
                DarkSecret(
                    id: "carter_steele_guilt",
                    title: "The Testimony",
                    fullContent: "Ozvane testified against General Stavrane at the Trial of the Thirty-Six. Ozvane told partial truths—Stavrane had been critical of Party leadership, had questioned orders—and let the prosecutors fill in the fabrications. Ozvane feared being purged as well. Stavrane was executed. Ozvane received a promotion. Ozvane keeps Stavrane's last letter—smuggled out of prison—in a locked box. It says: 'I forgive you. You had no choice. But we both know you did.'",
                    discoveryDifficulty: 6,
                    evidenceLocations: ["The letter in Ozvane's possession", "Trial transcripts (classified)", "Valesk's files on the Trial"],
                    potentialConsequences: "Would reveal Ozvane as complicit in the Purges' injustice. Would connect Ozvane to Fessane's similar guilt.",
                    whoKnows: ["wallace", "fletcher"],
                    canBeUsedFor: ["blackmail", "alliance through shared guilt", "exposure"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "I've killed enough men to know it doesn't get easier. It shouldn't.",
                    context: "To a young officer asking about combat",
                    era: "years later",
                    isPublic: false
                ),
                CharacterQuote(
                    quote: "The Revolution gave the workers dignity. That's worth dying for. Whether it was worth killing for—I'm less sure.",
                    context: "Private reflection, late at night",
                    era: nil,
                    isPublic: false
                ),
                CharacterQuote(
                    quote: "Stavrane was a better soldier than me. I'm alive because I was better at politics. That's not a compliment.",
                    context: "To Fessane, drunk, years after the Purges",
                    era: "present day",
                    isPublic: false
                )
            ],
            physicalDescription: "Tall and powerfully built despite fifty-plus years. Weathered by campaigns and sun. Gray at the temples now, lending a distinguished air. Scars on both hands and one on the cheek from Torvesk street fighting. Moves like a soldier still—purposeful, economical. Dress uniform immaculate; informal dress slightly rumpled. Eyes that have seen death and given it.",
            psychologicalProfile: "Ozvane is a soldier who became a politician because the Revolution required it. They are most comfortable with troops, least comfortable in the Standing Committee. They genuinely believe the Revolution liberated the workers from tyranny, and that belief justifies much—but not everything. The Highland shootings haunt them. The Stavrane testimony destroys their sleep. They lead because they must, not because they want to. They respect Brennane as a necessary man. They fear Valesk because Valesk knows too much. They hope their son will find a way to serve without becoming what Ozvane became. Ozvane is tired of war, tired of politics, tired of pretending the system is what they promised it would be. But Ozvane cannot stop serving—the Revolution made them, and they owe it everything."
        )
    }

    // MARK: - Ilka Morvesk Biography

    private func createPattersonBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "morozova",
            fullName: "Ilka Morvesk",
            aliases: ["Comrade Morvesk", "The Iron Lady", "Ellie (childhood only)"],
            ageCategory: "middle-aged",
            birthPlace: "Port Selveth, Selveth",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Port Selveth Public Schools",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Working-class school. Excelled academically."
                ),
                EducationEntry(
                    institution: "Workers' Academy",
                    years: "pre-Revolution",
                    degree: "Certificate in Revolutionary Theory",
                    notes: "Top of the class. Attracted Kest's attention."
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "during the Hungry Years", position: "Youth League Organizer", location: "Port Selveth", significance: "Recruited by Father Brennan (later denounced)"),
                BiographyCareerEvent(era: "during the Hungry Years", position: "Party Secretary, Harbor District", location: "Port Selveth", significance: "Rose rapidly through Youth League"),
                BiographyCareerEvent(era: "at the Revolution's end", position: "Deputy Commissar of Education", location: "Kestrane", significance: "First government position"),
                BiographyCareerEvent(era: "during the Purges", position: "Commissar of Education", location: "Kestrane", significance: "Oversaw ideological curriculum"),
                BiographyCareerEvent(era: "years later", position: "Second Secretary", location: "Kestrane", significance: "Number two in Party hierarchy")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Thomas Morvesk",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Longshoreman",
                    notes: "Killed in the March on Kestrane. A genuine martyr.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Mary Morvesk (née O'Brien)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Factory Worker",
                    notes: "Died of heart failure. Eleanor was too busy to be at the bedside.",
                    isSecret: false
                ),
                spouse: nil,
                children: [],
                siblings: [
                    FamilyMember(
                        name: "Thomas Morvesk Jr.",
                        relation: "Brother",
                        status: "Alive",
                        occupation: "Factory Manager",
                        notes: "Lives in Selveth. They exchange holiday cards. Nothing more.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Poetry (secret)", "Wine (private)", "Perfectionism"],
                virtues: ["Tireless work ethic", "Genuine belief in education", "Loyalty to mentors"],
                fears: ["Brennan's children", "Being exposed as a fraud", "Dying alone"],
                desires: ["Historical significance", "Genuine human connection", "To believe they were right"],
                habits: ["Works until midnight", "Memorizes poetry", "Never speaks of personal life"],
                beliefs: ["Education liberates the masses", "Personal sacrifice is necessary", "The Party is their family"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Hungry Years",
                recruitedBy: "Father Brennan (denounced during the Purges)",
                civilWarRole: "Youth League organizer in Port Selveth. Kept the young people motivated during the siege.",
                purgeExperience: "Denounced their mentor, Father Brennan, to survive. Brennan's children were sent to orphanages. Morvesk has never seen them again.",
                keyMoments: [
                    HistoricalMoment(
                        era: "during the Purges",
                        event: "The Brennan Denunciation",
                        impact: "Testified that Father Brennan was a foreign spy. Brennan wasn't. The execution saved Morvesk's career.",
                        witnesses: ["wallace"]
                    ),
                    HistoricalMoment(
                        era: "during the Revolution",
                        event: "The Harbor Siege",
                        impact: "Organized youth support during Red Betty Selmeth's strike. Learned how to inspire crowds.",
                        witnesses: []
                    )
                ]
            ),
            darkSecrets: [
                DarkSecret(
                    id: "patterson_brennan",
                    title: "The Brennan Lie",
                    fullContent: "Father Michael Brennan was a priest who secretly joined the revolutionary movement. Brennan recruited a young Ilka Morvesk, taught them to read revolutionary theory, gave them purpose. During the Religious Roundup during the Purges, Eleanor was pressured to denounce Brennan as a foreign agent. Eleanor did, testifying to conversations that never happened, meetings that never occurred. Brennan was executed. Brennan's three children—Ilse, Michael Jr., and Thomas—were sent to state orphanages. Eleanor never learned what happened to them, and has spent ten years trying not to find out. Eleanor collects poetry because Brennan taught Eleanor to love it. Eleanor never reads religious poetry—it hurts too much.",
                    discoveryDifficulty: 7,
                    evidenceLocations: ["Valesk's files on the Brennan case", "The orphanage records", "Surviving parishioners from Brennan's church"],
                    potentialConsequences: "Would expose Morvesk as someone who destroyed an innocent man to save themselves. The Brennan children, if found, could testify to their father's character.",
                    whoKnows: ["wallace"],
                    canBeUsedFor: ["blackmail", "leverage", "exposure"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "We are married to the Party, comrade. It is a demanding spouse.",
                    context: "To a colleague asking about Morvesk's personal life",
                    era: "in recent years",
                    isPublic: false
                ),
                CharacterQuote(
                    quote: "The children of the Revolution will be freer than we were. That's what we work for.",
                    context: "Address on Education Day",
                    era: "present day",
                    isPublic: true
                ),
                CharacterQuote(
                    quote: "I still remember Brennan's face when I testified. Brennan looked at me with understanding. I think that was worse.",
                    context: "Private journal, never shown to anyone",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "A striking woman of forty-odd years, with auburn hair now streaked with gray. Sharp features that might be called severe if they ever relaxed. Dress is professional, almost severe—dark suits, minimal jewelry. Moves with precision and purpose. Eyes that could be warm but usually aren't. The face of someone who has learned to control every emotion.",
            psychologicalProfile: "Morvesk is the most ideologically committed member of the leadership, which is why Morvesk had to commit the greatest sin to survive. They genuinely believe in revolutionary education, in building a new generation of socialist citizens. They also know they sacrificed an innocent man to maintain their position to do that work. They resolve the contradiction by working harder, achieving more, never resting. If they stop, they might have to think about Brennan. They might have to wonder what happened to Brennan's children. They collect poetry in secret because it was Brennan who taught them to love it, and poetry is the only way they allow themselves to feel. They trust Brennane because Brennane understands necessary crimes. They serve Valesk because Valesk knows their worst secret and has never used it. They groom Kirane because Kirane is what Morvesk could have been without the compromises. Morvesk is terrified of dying alone, which is exactly what will happen."
        )
    }

    // MARK: - Kovarn Biography

    private func createKowalskiBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "kowalski",
            fullName: "Vantor Kovarn",
            aliases: ["Director Kovarn", "The Calculator"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Torvesk Public Schools",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Immigrant community school. Showed mathematical talent."
                ),
                EducationEntry(
                    institution: "Workers' University",
                    years: "pre-Revolution",
                    degree: "Bachelor of Science, Economics",
                    notes: "Pre-purge university. Genuinely talented at mathematics."
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "during the Hungry Years", position: "Junior Economist", location: "Torvesk", significance: "First post-graduation job"),
                BiographyCareerEvent(era: "during the Revolution", position: "Statistical Analyst, Revolutionary Forces", location: "Mobile", significance: "Produced numbers that helped the cause"),
                BiographyCareerEvent(era: "at the Revolution's end", position: "Deputy Commissioner of Statistics", location: "Kestrane", significance: "Rose through planning apparatus"),
                BiographyCareerEvent(era: "after the Purges", position: "Commissioner of Economic Statistics", location: "Kestrane", significance: "Controlled the numbers"),
                BiographyCareerEvent(era: "present day", position: "Chairman, Central Plan Office", location: "Kestrane", significance: "Apex of economic power")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Adam Kovarn",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Fab Worker",
                    notes: "Died in a mill accident. Stefan was fifteen. Swore never to work with their hands.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Maria Kovarn (née Wozniak)",
                    relation: "Mother",
                    status: "Alive",
                    occupation: "Retired",
                    notes: "Lives in a state apartment in Torvesk. Stefan sends money. Rarely visits.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Anna Kovarn (née Brekund)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Party Hostess",
                    notes: "Political marriage to a Brekund family member. Loveless but functional. Anna takes lovers; Stefan pretends not to notice.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Katya Kovarn",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Student",
                        notes: "At the Vanguard Institute in Kestrane. Stefan loves Katya genuinely—perhaps the only person Stefan does.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Expensive tastes", "Embezzlement", "Vanity"],
                virtues: ["Genuine mathematical talent", "Loves their daughter", "Can be charming"],
                fears: ["Exposure", "Valesk", "Karpane's silent judgment", "Poverty"],
                desires: ["Wealth", "Security", "Katya's success", "Undeserved respect"],
                habits: ["Checks accounts obsessively", "Wears expensive suits", "Produces statistics on demand"],
                beliefs: ["The system is a game", "Everyone cheats", "Only fools believe the numbers"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "before the Revolution",
                recruitedBy: "No one—joined for career advancement",
                civilWarRole: "Statistical support for revolutionary logistics. Genuinely useful work.",
                purgeExperience: "Survived by producing the statistics the Party wanted. If they needed 30% growth, Kovarn calculated 30% growth. Whether it was true was irrelevant.",
                keyMoments: [
                    HistoricalMoment(
                        era: "during the Purges",
                        event: "The the Dalmar Interior Famine Statistics",
                        impact: "Produced numbers showing no famine in the Dalmar Interior. People were dying; Kovarn's reports showed bumper harvests. Kovarn knew.",
                        witnesses: ["erickson", "carpenter"]
                    )
                ]
            ),
            darkSecrets: [
                DarkSecret(
                    id: "kowalski_famine",
                    title: "The the Dalmar Interior Numbers",
                    fullContent: "During the the Dalmar Interior Famine during the Purges, Kovarn's office produced agricultural statistics showing record grain production in the Agricultural Zone. In reality, collectivization quotas were killing people. Thousands died while Kovarn's reports showed success. Kovarn knew, and produced the numbers anyway because the alternative was being accused of 'spreading defeatism.' Liesa Erarn's brother was one of those who died. If Erarn ever sees the original data Kovarn suppressed, the truth will be clear: Kovarn helped kill Erarn's family.",
                    discoveryDifficulty: 6,
                    evidenceLocations: ["Original data files (if they still exist)", "Erarn's private research", "Surviving witnesses from the Dalmar Interior"],
                    potentialConsequences: "Would expose Kovarn as complicit in mass death. Would make Kovarn an enemy of Erarn and anyone who lost family in the famine.",
                    whoKnows: ["carpenter"],
                    canBeUsedFor: ["blackmail", "alliance with those seeking justice", "destruction"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "The numbers say what we need them to say. That's called planning.",
                    context: "To a subordinate questioning data",
                    era: "years later",
                    isPublic: false
                ),
                CharacterQuote(
                    quote: "I survived because I understood the real economy: the economy of power. Numbers serve power. Always.",
                    context: "Private reflection",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "A soft man who has never done manual work. Well-dressed—too well for an official salary. Smooth features, manicured nails, an easy smile that doesn't reach the eyes. The body of someone who eats well and exercises never. Moves with the confidence of someone who has never faced real consequences.",
            psychologicalProfile: "Kovarn is the most corrupt senior official in the Republic, and knows the position is undeserved. Kovarn rose by telling people what they wanted to hear, producing statistics that supported political goals regardless of reality. They skim from the Treasury because they're terrified of returning to poverty—their father died in the mills, and Stefan swore never to be poor. They married for connections, and the marriage is a hollow performance. Their daughter Katya is the only thing they genuinely love; they hope Katya never learns what kind of man Stefan really is. They despise Karpane because Karpane is everything Kovarn isn't—brilliant, honest, principled. They fear Valesk because Valesk knows about the embezzlement. They survive because they're useful, and because the system Kovarn helped build protects people like Kovarn."
        )
    }

    // MARK: - Kadesk Biography

    private func createHendersonBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "kadaris",
            fullName: "Doran Kadesk",
            aliases: ["Doran Kadesk", "The Idealist", "True Bill"],
            ageCategory: "middle-aged",
            birthPlace: "Dalmar, the Dalmar Interior",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Rural Public Schools",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Working-class education"
                ),
                EducationEntry(
                    institution: "Workers' Night School",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Self-educated in revolutionary theory"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "during the Hungry Years", position: "Union Organizer", location: "Dalmar", significance: "Organized grain workers"),
                BiographyCareerEvent(era: "at the Revolution's end", position: "Commissar of Labor Relations", location: "Kestrane", significance: "Champion of workers' rights"),
                BiographyCareerEvent(era: "present day", position: "Commissar of Agriculture", location: "Kestrane", significance: "Fights for realistic quotas")
            ],
            familyTree: FamilyTree(
                father: nil,
                mother: nil,
                spouse: FamilyMember(
                    name: "Dorothy Kadesk (née Wilson)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Retired Teacher",
                    notes: "Married 30 years. Dorothy keeps Kadesk grounded.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Velan Kadesk Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Factory Manager",
                        notes: "Doesn't share their father's idealism.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Naivety", "Stubbornness"],
                virtues: ["Genuine idealism", "Honesty", "Tireless advocacy"],
                fears: ["That the Revolution failed its promises", "That they've been a fool"],
                desires: ["A society that matches the rhetoric", "Workers' genuine liberation"],
                habits: ["Visits factories personally", "Reads workers' letters", "Argues with anyone"],
                beliefs: ["The Revolution was good", "The system can be reformed", "Workers deserve better"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Hungry Years",
                recruitedBy: "Union organizers",
                civilWarRole: "Organized supply lines and worker support in the agricultural region",
                purgeExperience: "Survived by being too useful and too genuinely beloved. Even Valesk hesitated to touch Kadesk.",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "henderson_knowledge",
                    title: "Kadesk Knows",
                    fullContent: "Kadesk knows the system is corrupt. They know the quotas are impossible. They know people have died because of policies Kadesk implemented. They continue because they believe working within the system is better than abandoning it. But lately, they're not sure.",
                    discoveryDifficulty: 4,
                    evidenceLocations: ["Kadesk's own conscience"],
                    potentialConsequences: "If Kadesk ever fully accepts what the system has become, they might break—or rebel.",
                    whoKnows: [],
                    canBeUsedFor: ["recruitment to reform", "crisis of conscience"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "We promised them a better world. We owe them one.",
                    context: "To Brennane, arguing for policy change",
                    era: "present day",
                    isPublic: false
                )
            ],
            physicalDescription: "A weathered man of forty-odd years, with hands that remember manual labor. Plain suits, plain speech, plain manner. The face of someone who has spent a lifetime fighting for others.",
            psychologicalProfile: "Kadesk is what the Revolution was supposed to produce: a genuine advocate for workers who believes in the cause. The tragedy is that Kadesk works for a system that has betrayed everything they believe in. They continue because the alternative is despair."
        )
    }

    // MARK: - Edrane Biography

    private func createEdwardsBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "edwards",
            fullName: "Oskel Edrane (born Oskel Edrund)",
            aliases: ["Director Edrane", "The Ghost", "Williams (dead name)"],
            ageCategory: "middle-aged",
            birthPlace: "Port Selveth, Selveth",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Harbor District Streets",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Mostly self-taught. Learned to survive."
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "during the Hungry Years", position: "Revolutionary Courier", location: "Port Selveth", significance: "Ran messages between cells"),
                BiographyCareerEvent(era: "during the Revolution", position: "Field Agent", location: "Behind Enemy Lines", significance: "Sabotage and assassination"),
                BiographyCareerEvent(era: "at the Revolution's end", position: "State Security Officer", location: "Kestrane", significance: "Valesk's protégé"),
                BiographyCareerEvent(era: "present day", position: "First Deputy Director", location: "Kestrane", significance: "Valesk's likely successor")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Thomas Williams",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Dockworker",
                    notes: "Drank themselves to death after mother died.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Mary Williams",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Seamstress",
                    notes: "Died of tuberculosis.",
                    isSecret: false
                ),
                spouse: nil,
                children: [],
                siblings: [
                    FamilyMember(
                        name: "Sarah Williams (now unknown name)",
                        relation: "Sister",
                        status: "Alive",
                        occupation: "Unknown",
                        notes: "Lives in the Torvesk Belt under a different name. Edrane has not made contact in 15 years.",
                        isSecret: true
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Isolation", "Paranoia", "Inability to trust"],
                virtues: ["Loyalty to Valesk", "Competence", "Self-honesty"],
                fears: ["Becoming like Morrith", "Being alone forever", "The weight of succession"],
                desires: ["Escape", "Their sister's safety", "To stop carrying secrets"],
                habits: ["Never sits with back to door", "Eyes sweep every room", "Silence is natural state"],
                beliefs: ["The work is necessary", "Trust no one completely", "Valesk knows best"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Hungry Years",
                recruitedBy: "Harbor underground",
                civilWarRole: "Field operative behind enemy lines. Sabotage, assassination, intelligence.",
                purgeExperience: "Present at the Stavrane interrogation. Held the lamp. Helped break heroes.",
                keyMoments: [
                    HistoricalMoment(
                        era: "during the Revolution",
                        event: "The Cell Executions",
                        impact: "Executed three members of their own cell on Valesk's orders. One was probably innocent. Changed their name afterward.",
                        witnesses: ["wallace"]
                    ),
                    HistoricalMoment(
                        era: "during the Purges",
                        event: "The Stavrane Interrogation",
                        impact: "Witnessed and participated in Stavrane's interrogation. Never broke Stavrane. Signed the warrant anyway.",
                        witnesses: ["wallace"]
                    )
                ]
            ),
            darkSecrets: [
                DarkSecret(
                    id: "edwards_sister",
                    title: "The Hidden Sister",
                    fullContent: "Edrane has a sister, Sarah, living under an assumed name in the Torvesk Belt. Edrane has not contacted Sarah in 15 years, to protect Sarah from the work. If enemies discovered that location, Sarah could be used as leverage—or eliminated as a message. Edrane would do almost anything to keep Sarah safe.",
                    discoveryDifficulty: 8,
                    evidenceLocations: ["Pre-revolution Harbor records", "Edrane' personal effects (hidden photograph)", "the Torvesk Belt identity registries"],
                    potentialConsequences: "Could be used to blackmail Edrane or force their compliance. If exposed, the sister's life would be in danger.",
                    whoKnows: ["wallace"],
                    canBeUsedFor: ["blackmail", "leverage", "alliance"]
                ),
                DarkSecret(
                    id: "edwards_cell_executions",
                    title: "The Cell Executions",
                    fullContent: "During the Revolution, Edrane executed three members of their own cell on Valesk's orders. One was almost certainly innocent—the real informer was discovered later, already dead. Edrane changed their name afterward. They still see the innocent man's face in their dreams.",
                    discoveryDifficulty: 7,
                    evidenceLocations: ["Valesk's personal records", "Harbor underground archives (if they survived)", "Edrane' pre-revolution identity documents"],
                    potentialConsequences: "Would undermine Edrane' reputation for precision and judgment. Could be used to question Valesk's leadership if framed as an innocent man's murder.",
                    whoKnows: ["wallace"],
                    canBeUsedFor: ["exposure", "leverage", "discrediting"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "The work is necessary. That doesn't make it clean.",
                    context: "To a new recruit",
                    era: "in recent years",
                    isPublic: false
                )
            ],
            physicalDescription: "Average height, average build, average face. Forgettable by design. Moves like a predator—quiet, economical, dangerous. Eyes that never stop watching. Hands steady as stone.",
            psychologicalProfile: "Edrane is Valesk's creation: competent, loyal, ruthless. Edrane is also Valesk's successor, whether they want to be or not. They carry the weight of their work—the executions, the interrogations, the name they abandoned—but they continue because Valesk asks it and because someone has to do the job. Edrane is not sure they can carry what Valesk carries. Edrane is not sure anyone can."
        )
    }

    // MARK: - Fessane Biography

    private func createFletcherBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "fletcher",
            fullName: "Haldor Fessane",
            aliases: ["General Fessane", "The Commissar"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Torvesk Public Schools",
                    years: "pre-Revolution",
                    degree: nil,
                    notes: "Middle-class education—not working-class as Fessane claims"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "during the Hungry Years", position: "Revolutionary Organizer", location: "the Torvesk Belt", significance: "Joined the movement"),
                BiographyCareerEvent(era: "during the Revolution", position: "Political Officer", location: "Torvesk", significance: "Attached to Stavrane's forces"),
                BiographyCareerEvent(era: "during the Purges", position: "Deputy Head, Political Directorate", location: "Kestrane", significance: "Rose after Stavrane's fall"),
                BiographyCareerEvent(era: "present day", position: "Head, Political Directorate", location: "Kestrane", significance: "Controls army ideology")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Arthur Fessane",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Railroad Supervisor (not worker as claimed)",
                    notes: "Middle-class background Fessane has hidden",
                    isSecret: true
                ),
                mother: FamilyMember(
                    name: "Elizabeth Fessane (née Harper)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Schoolteacher",
                    notes: "The family had a piano.",
                    isSecret: true
                ),
                spouse: FamilyMember(
                    name: "Ilse Fessane (née Brekund)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Party Hostess",
                    notes: "Commissar Brekund's niece. Political marriage that became genuine.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Haldor Fessane Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Political Officer",
                        notes: "Serves in the Political Directorate under their father.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Pride", "Self-deception", "Political calculation"],
                virtues: ["Genuine leadership ability", "Courage under fire", "Loyalty to family"],
                fears: ["Exposure of false background", "Stavrane's ghost", "Being seen as a fraud"],
                desires: ["Historical vindication", "Family legacy", "Belief in their own story"],
                habits: ["Tells war stories with political morals", "Commands rooms through will", "Never admits doubt"],
                beliefs: ["The Revolution required sacrifice", "The right choices were made", "History will vindicate Fessane"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "before the Revolution",
                recruitedBy: "Ideological conversion (not hardship)",
                civilWarRole: "Political commissar at Torvesk. Held the line when others wavered.",
                purgeExperience: "Testified against Stavrane. Their mentor. Their friend. Their guilt.",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "fletcher_false_origins",
                    title: "The Middle-Class Commissar",
                    fullContent: "Fessane claims working-class origins—a railroad worker's son who knew hardship. The truth is their father was a railroad supervisor, their mother a schoolteacher. The family had a piano. Fessane learned revolutionary theory from books, not from hunger. Their entire political identity is built on a fabricated biography.",
                    discoveryDifficulty: 6,
                    evidenceLocations: ["Torvesk public records", "the Torvesk Belt school archives", "Railroad company employment records", "Fessane family property deeds"],
                    potentialConsequences: "Would destroy Fessane's credibility as a 'true worker' and undermine their authority in the Political Directorate. Their rivals would use this to paint Fessane as a fraud and class traitor.",
                    whoKnows: [],
                    canBeUsedFor: ["exposure", "blackmail", "discrediting", "political destruction"]
                ),
                DarkSecret(
                    id: "fletcher_steele_betrayal",
                    title: "The Mentor's Blood",
                    fullContent: "Fessane testified against General Stavrane during the Purges—the man who had been their mentor, their friend, the leader who made them. Fessane's testimony sealed Stavrane's fate. Fessane tells themselves it was necessary, that Stavrane had become a danger. But late at night, the truth is plain: Fessane testified to save themselves, and let the tribunal execute the best man Fessane ever knew.",
                    discoveryDifficulty: 4,
                    evidenceLocations: ["Purge tribunal transcripts (classified)", "Valesk's personal files", "Stavrane's case file"],
                    potentialConsequences: "Many veterans remember Stavrane fondly. If the details of Fessane's testimony became known—especially if it was self-serving rather than principled—Fessane's reputation for loyalty would be shattered.",
                    whoKnows: ["wallace", "brenner"],
                    canBeUsedFor: ["leverage", "alliance", "exposure"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "At Torvesk, the commissars held the line. That's what political officers do. We hold the line.",
                    context: "Address to young officers",
                    era: "in recent years",
                    isPublic: true
                )
            ],
            physicalDescription: "A commanding presence, fifty-something. Military bearing despite being a political officer. Gray hair, strong features, the body of a man who kept fit through discipline. Commands attention in any room. Speaks with absolute certainty.",
            psychologicalProfile: "Fessane is a man who has built an entire identity on a foundation of lies. They claim working-class origins they don't have. They betrayed their mentor to survive. They tell themselves stories to justify what they did. They are genuinely capable—a leader men follow—but they know, deep down, that their career is built on betrayal and deception. They pass this legacy to their son, hoping the next generation will be cleaner than Fessane was."
        )
    }

    // MARK: - Minister Strellar Biography

    private func createStricklandBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "strickland",
            fullName: "Brannek Strellar",
            aliases: ["Minister Strellar", "The Hound"],
            ageCategory: "middle-aged",
            birthPlace: "State Orphanage #7, Ulmark",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "State Orphanage #7",
                    years: "during the Revolution",
                    degree: nil,
                    notes: "Raised by the state after parents were purged. Learned survival early."
                ),
                EducationEntry(
                    institution: "State Security Training Academy",
                    years: "after the Revolution",
                    degree: "Certificate in Security Operations",
                    notes: "Top marks in interrogation techniques."
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "after the Revolution", position: "State Security Recruit", location: "Kestrane", significance: "Recruited directly from orphanage"),
                BiographyCareerEvent(era: "during the Purges", position: "Interrogation Specialist", location: "Various detention facilities", significance: "Developed reputation for efficiency"),
                BiographyCareerEvent(era: "present day", position: "Chief of Counter-Intelligence Directorate", location: "Kestrane", significance: "Valesk's enforcer")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Heinrich Strellar",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Factory Manager",
                    notes: "Purged as a 'class enemy' when Mattis was six. Executed in the first wave of the Consolidation.",
                    isSecret: true
                ),
                mother: FamilyMember(
                    name: "Anna Strellar (née Weber)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Music Teacher",
                    notes: "Sent to labor camp after husband's execution. Died within a year. Mattis was told of being 'abandoned' by Anna.",
                    isSecret: true
                ),
                spouse: nil,
                children: [],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Cruelty", "Obsessive record-keeping", "Voyeuristic tendencies"],
                virtues: ["Loyalty to Valesk", "Thoroughness", "Never lies about the work"],
                fears: ["Being seen as weak", "The orphanage", "Learning the truth about their parents"],
                desires: ["Power", "Respect", "To never be helpless again"],
                habits: ["Catalogues interrogation notes obsessively", "Never eats with others", "Watches people without speaking"],
                beliefs: ["Everyone is guilty of something", "The strong survive", "Mercy is weakness"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "after the Revolution",
                recruitedBy: "State orphanage system",
                civilWarRole: "Too young to serve",
                purgeExperience: "Product of the Purges—made what they are by the system",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "strickland_parents",
                    title: "The Purged Parents",
                    fullContent: "Strellar's parents were purged when Strellar was six. The father was a factory manager—enough to brand the man a 'class enemy' when the quotas demanded victims. The mother died in the camps. Strellar was told they abandoned their child. If Strellar ever learned the truth, it might break something—or make Strellar infinitely worse.",
                    discoveryDifficulty: 7,
                    evidenceLocations: ["Orphanage records (sealed)", "Valesk's files on all agents", "Ulmark purge documentation"],
                    potentialConsequences: "Could shatter Strellar's worldview or turn them against the system that made them",
                    whoKnows: ["wallace"],
                    canBeUsedFor: ["leverage", "manipulation", "psychological destruction"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "Everyone has something to hide. Everyone.",
                    context: "Standard opening line in interrogations",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Hard eyes in a face that never learned to smile naturally. Athletic build maintained through rigid discipline. Moves like a predator assessing prey. Hands that never tremble.",
            psychologicalProfile: "Strellar is what the state creates when it raises children without love. The orphanage taught Strellar that strength is the only virtue and weakness is death. They found purpose in State Security—a place where their talents for observation and control were valued. They enjoy their work, which disturbs even Valesk. Strellar believes everyone is guilty because believing otherwise would mean their parents were innocent, and that truth might destroy them."
        )
    }

    // MARK: - Commander Renesk Biography

    private func createReynoldsBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "reynolds",
            fullName: "Rova Renesk",
            aliases: ["Commander Renesk", "The Invisible"],
            ageCategory: "middle-aged",
            birthPlace: "Port Selveth, Selveth",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Port Selveth Technical Institute",
                    years: "after the Revolution",
                    degree: "Certificate in Communications",
                    notes: "Specialized in radio operations and cipher work"
                ),
                EducationEntry(
                    institution: "State Security Surveillance School",
                    years: "after the Revolution",
                    degree: "Advanced Certification",
                    notes: "Perfect scores in field surveillance"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "during the Revolution", position: "Communications Operator", location: "Port Selveth", significance: "Intercepted enemy transmissions during the siege"),
                BiographyCareerEvent(era: "after the Revolution", position: "State Security Surveillance Specialist", location: "Kestrane", significance: "Rose through technical competence"),
                BiographyCareerEvent(era: "present day", position: "Chief of Surveillance Operations", location: "Kestrane", significance: "Runs the listening apparatus")
            ],
            familyTree: FamilyTree(
                father: nil,
                mother: nil,
                spouse: nil,
                children: [],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Emotional detachment", "Workaholism", "Trusts no one"],
                virtues: ["Absolute discretion", "Technical brilliance", "Never complains"],
                fears: ["Being known", "Intimacy", "The past catching up"],
                desires: ["To be left alone", "Professional respect", "Quiet retirement"],
                habits: ["Works eighteen-hour days", "Eats alone", "Never discusses personal life"],
                beliefs: ["Knowledge is protection", "Trust no one", "The work is all that matters"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Revolution",
                recruitedBy: "Port Selveth resistance",
                civilWarRole: "Broadcast operator—intercepted key enemy transmissions during siege",
                purgeExperience: "Watched colleagues disappear. Learned not to ask questions.",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "reynolds_isolation",
                    title: "The Chosen Solitude",
                    fullContent: "Renesk has no family because they chose to have none. They witnessed what the system does to families—how loved ones become leverage, how children become hostages, how spouses become informants. They cut every tie to anyone who might be used against them. They tell themselves it's freedom. It's actually a prison.",
                    discoveryDifficulty: 5,
                    evidenceLocations: ["Renesk' past in Port Selveth", "Patterns of Renesk's behavior"],
                    potentialConsequences: "Could be seen as suspicious isolation—why does Renesk trust no one?",
                    whoKnows: [],
                    canBeUsedFor: ["character understanding"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "I prefer the equipment to the people. Equipment doesn't lie.",
                    context: "To a colleague asking about the work",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Forgettable by design. Medium height, medium build, medium features. The kind of person your eyes slide past in a crowd. Exactly as intended.",
            psychologicalProfile: "Renesk is the State Security's invisible woman—technically brilliant, utterly alone. They chose their isolation deliberately, watching what families meant in a system that uses love as a weapon. They respect Edrane because Edrane understands the weight of the work. They avoid Strellar because they see what Strellar enjoys. Renesk serves the state because it's all they have left."
        )
    }

    // MARK: - Halvek Stennar Biography

    private func createHoffmanBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "steinmetz",
            fullName: "Halvek Stennar",
            aliases: ["Comrade Stennar", "The Bureaucrat"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Torvesk Secondary School",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Rigid discipline, strict work ethic instilled early"
                ),
                EducationEntry(
                    institution: "Workers' University",
                    years: "after the Revolution",
                    degree: "Certificate in Administrative Science",
                    notes: "Perfect attendance record"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "after the Revolution", position: "Party Clerk", location: "Torvesk", significance: "First position in apparatus"),
                BiographyCareerEvent(era: "years later", position: "Secretary of CC Department", location: "Kestrane", significance: "Controls the paperwork"),
                BiographyCareerEvent(era: "present day", position: "Secretary of Central Committee", location: "Kestrane", significance: "Expected Second Secretary—lost to Morvesk")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Ernst Stennar",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Printer",
                    notes: "Ran a small printing shop before nationalization. Strict disciplinarian.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Gerda Stennar (née Klein)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Bookkeeper",
                    notes: "Kept meticulous household accounts. Where Walter learned a love of records.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Margarete Stennar (née Weber)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Party Archivist",
                    notes: "Political marriage arranged by the Party. Neither pretends affection. Each has their own work.",
                    isSecret: false
                ),
                children: [],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Obsessive record-keeping", "Bitter jealousy", "Hidden life"],
                virtues: ["Tireless organization", "Total reliability", "Knows where everything is"],
                fears: ["Exposure", "Morvesk's success", "Being forgotten"],
                desires: ["Denied recognition", "The Second Secretary position", "Security"],
                habits: ["Straightens papers compulsively", "Never jokes", "Keeps detailed files on everyone"],
                beliefs: ["Order must be maintained", "Merit should be rewarded", "The system failed Stennar"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Revolution",
                recruitedBy: "Local Party cell",
                civilWarRole: "Administrative support—kept supply records",
                purgeExperience: "Survived by being indispensable and invisible",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "hoffman_secret_life",
                    title: "The Hidden Encounters",
                    fullContent: "Stennar has had discreet encounters with men in carefully chosen locations—always outside Kestrane, always anonymous. In the PSR, homosexuality is officially 'bourgeois deviation.' Discovery would mean career destruction or worse. Stennar lives in constant fear of exposure, which explains the obsessive secrecy and the loveless political marriage.",
                    discoveryDifficulty: 7,
                    evidenceLocations: ["Provincial hotel registries", "Surveillance reports (if anyone is watching)", "Pattern analysis of Stennar's travels"],
                    potentialConsequences: "Career destruction, possible imprisonment, personal devastation",
                    whoKnows: [],
                    canBeUsedFor: ["blackmail", "leverage"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "Order must be maintained. Without order, we are nothing.",
                    context: "Standard response to any request",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Thin and precise in every movement. Interior accent never lost. Always perfectly groomed, never a hair out of place. Straightens things compulsively—papers, pencils, anything not aligned.",
            psychologicalProfile: "Stennar is what happens when the system fails to reward its faithful servants. Stennar did everything right—perfect records, perfect attendance, perfect reliability. They should have been Second Secretary. Morvesk won instead. The bitterness has curdled into something darker. Stennar's private files are their insurance. Their hidden life is their only freedom. Their marriage is their cover. They serve the system that betrayed them because they know nothing else."
        )
    }

    // MARK: - Joric Polvane Biography

    private func createRawlingsBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "polzin",
            fullName: "Joric Polvane",
            aliases: ["Comrade Polvane", "The Gatekeeper"],
            ageCategory: "middle-aged",
            birthPlace: "Port Selveth, Selveth",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Port Selveth Public Schools",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Son of civil servants, learned bureaucracy at home"
                ),
                EducationEntry(
                    institution: "Civil Service Training Institute",
                    years: "after the Revolution",
                    degree: "Administrative Certificate",
                    notes: "Learned that procedure is power"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "after the Revolution", position: "Junior Clerk", location: "Port Selveth", significance: "First position in state apparatus"),
                BiographyCareerEvent(era: "during the Purges", position: "Administrative Officer", location: "Kestrane", significance: "Provided cover for decisions others wanted made"),
                BiographyCareerEvent(era: "present day", position: "Head of CC Department", location: "Kestrane", significance: "Controls what reaches the leadership")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Haldor Polvane Sr.",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Municipal Clerk",
                    notes: "Served the old regime, adapted seamlessly to the new. Taught Victor that systems survive, individuals don't.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Dorothy Polvane (née Miller)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Secretary",
                    notes: "Also worked in municipal government. The family business was bureaucracy.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Ilse Polvane (née Tolund)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Women's Committee Administrator",
                    notes: "Works in the Party's Women's Committee. They share information and cover for each other. A functional partnership.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Haldor Polvane Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Student",
                        notes: "Attends Party Youth Academy. Being groomed for the apparatus.",
                        isSecret: false
                    ),
                    FamilyMember(
                        name: "Dorothy Polvane",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Student",
                        notes: "Named after grandmother. Shows aptitude for administration.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Obstruction as art", "Information trading", "Calculated inoffensiveness"],
                virtues: ["Never forgets a favor", "Reliable for allies", "Protects their own"],
                fears: ["Exposure of their methods", "Being noticed", "Direct confrontation"],
                desires: ["Security for their family", "Continued relevance", "Comfortable retirement"],
                habits: ["Speaks in euphemisms", "Always has a procedure to cite", "Never commits in writing"],
                beliefs: ["Procedure is power", "Systems survive, individuals don't", "Neutrality is the safest position"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "after the Revolution",
                recruitedBy: "Civil service transition",
                civilWarRole: "None—administrative support",
                purgeExperience: "Provided administrative cover for decisions. Learned to leave no traces.",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "rawlings_obstruction",
                    title: "The Buried Careers",
                    fullContent: "Polvane has destroyed careers through pure bureaucracy—lost paperwork, delayed approvals, misrouted documents. No violence, no denunciations, just procedures. At least a dozen officials owe their downfall to Polvane's 'clerical errors.' Proving it would require reconstructing years of administrative decisions.",
                    discoveryDifficulty: 8,
                    evidenceLocations: ["Pattern analysis of the department's 'errors'", "Testimony of fallen officials", "The paperwork itself—if anyone kept copies"],
                    potentialConsequences: "Would expose the quiet machinery of bureaucratic murder",
                    whoKnows: [],
                    canBeUsedFor: ["leverage", "understanding the system"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "The matter has been referred for appropriate consideration.",
                    context: "Standard response that means 'no'",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Perfectly average in every way. The kind of face you forget immediately. Wears slightly rumpled suits that suggest harmlessness. Nods sympathetically while planning your downfall.",
            psychologicalProfile: "Polvane learned from their parents that bureaucracy is immortal. Regimes change, but paperwork survives. They serve the system because the system serves them—they have carved out a comfortable niche where they control access to power without holding power themselves. Their alliance with Morvesk is pure pragmatism. Polvane's family is their dynasty. They will never be purged because they are too useful and too invisible to notice."
        )
    }

    // MARK: - Vessa Kirane Biography

    private func createDonovanBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "kirillova",
            fullName: "Vessa Kirane",
            aliases: ["Comrade Kirane"],
            ageCategory: "young",
            birthPlace: "Port Selveth, Selveth",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Harbor District Schools",
                    years: "during the Revolution",
                    degree: nil,
                    notes: "Working-class education during revolutionary chaos"
                ),
                EducationEntry(
                    institution: "Vanguard Institute",
                    years: "after the Revolution",
                    degree: "Certificate in Political Science",
                    notes: "Scholarship student—impressed instructors with genuine competence"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "after the Revolution", position: "Junior Party Worker", location: "Port Selveth", significance: "Started from nothing"),
                BiographyCareerEvent(era: "years later", position: "Department Assistant", location: "Kestrane", significance: "Caught Morvesk's attention"),
                BiographyCareerEvent(era: "present day", position: "Deputy Head of CC Department", location: "Kestrane", significance: "Morvesk's protégé")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Patrick Kirane",
                    relation: "Father",
                    status: "Alive",
                    occupation: "Retired Dockworker",
                    notes: "Still lives in Port Selveth. Proud of their daughter but doesn't understand that world.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Mira Kirane (born Sulveth)",
                    relation: "Mother",
                    status: "Alive",
                    occupation: "Factory Worker (retired)",
                    notes: "Worked the textile mills until they closed. Revolutionary credentials are genuine.",
                    isSecret: false
                ),
                spouse: nil,
                children: [],
                siblings: [
                    FamilyMember(
                        name: "Michael Kirane",
                        relation: "Brother",
                        status: "Alive",
                        occupation: "Ship Fitter",
                        notes: "Still works the docks in Port Selveth. They write occasionally.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Ambition", "Naivety about their patron", "Overwork"],
                virtues: ["Genuine competence", "Hard work", "Honesty"],
                fears: ["Becoming like Morvesk", "Betraying their family", "The cost of success"],
                desires: ["To do good work", "To make their parents proud", "To matter"],
                habits: ["Works long hours", "Speaks efficiently", "Actually reads the reports"],
                beliefs: ["Competence should be rewarded", "The system can be made to work", "Their parents' sacrifice meant something"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "after the Revolution",
                recruitedBy: "Natural progression through Party youth",
                civilWarRole: "Too young—grew up in its aftermath",
                purgeExperience: "Heard stories. Knows Morvesk survived something terrible.",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "donovan_awareness",
                    title: "The Protégé's Files",
                    fullContent: "Clara suspects being groomed by Morvesk as a potential scapegoat—someone to take the blame if Morvesk's past catches up. Clara has begun quietly documenting Morvesk's orders, just in case. This insurance policy could save or destroy Clara, depending on who finds it.",
                    discoveryDifficulty: 6,
                    evidenceLocations: ["Clara's private files", "Clara's apartment in Kestrane"],
                    potentialConsequences: "Could be seen as disloyalty—or as prudent self-preservation",
                    whoKnows: [],
                    canBeUsedFor: ["alliance", "leverage", "warning"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "Here is the report. Page seven is the critical section.",
                    context: "Standard briefing style—efficient, competent",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Young and sharp-eyed. Still has calluses on both hands from the docks—hasn't lost touch with where they came from. Dresses professionally but not expensively. Moves quickly, speaks quickly, thinks quickly.",
            psychologicalProfile: "Kirane is what the Revolution was supposed to produce—a working-class woman risen through merit, genuinely competent, actually believes in doing good work. Kirane is grateful to Morvesk but increasingly suspicious of the patron's motives. Kirane documents everything because they have seen what happens to people who trust completely. They visit their parents in Port Selveth when they can, which is not often enough. They are caught between two worlds—the docks where they began and Kestrane where they might end."
        )
    }

    // MARK: - Kerran Corveth Biography

    private func createCrawfordBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "crawford",
            fullName: "Kerran Corveth",
            aliases: ["Comrade Corveth", "The Manager"],
            ageCategory: "middle-aged",
            birthPlace: "Port Selveth, Selveth",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Private Academy, Port Selveth",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Bourgeois education at an elite school—carefully expunged from records"
                ),
                EducationEntry(
                    institution: "University of Thaleport",
                    years: "before the Revolution",
                    degree: "Economics (incomplete)",
                    notes: "Studied abroad before the Revolution. This is hidden."
                ),
                EducationEntry(
                    institution: "Workers' Technical Institute",
                    years: "after the Revolution",
                    degree: "Industrial Management Certificate",
                    notes: "Legitimate credential acquired after the Revolution"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Junior Manager", location: "Corveth Trading Company", significance: "Family business—now nationalized"),
                BiographyCareerEvent(era: "after the Revolution", position: "Technical Specialist", location: "Central Plan Office", significance: "Kept on for competence"),
                BiographyCareerEvent(era: "present day", position: "First Deputy Chairman of Council of Ministers", location: "Kestrane", significance: "One of the few who understands economics")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Edward Corveth Sr.",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Merchant (Pre-Revolution)",
                    notes: "Founded Corveth Trading Company. Died of heart attack in the Revolution—officially. Some whisper Edward was shot in the warehouse.",
                    isSecret: true
                ),
                mother: FamilyMember(
                    name: "Victoria Corveth (née Torrane)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Socialite (Pre-Revolution)",
                    notes: "Died in a refugee camp fleeing the Revolution. Albert never found the grave.",
                    isSecret: true
                ),
                spouse: FamilyMember(
                    name: "Helen Corveth (née Marrane)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Housewife (former professor)",
                    notes: "Former economics professor, purged from teaching for 'bourgeois methodology.' They married after Helen lost that position. Helen provides intellectual partnership.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Edward Corveth Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Student",
                        notes: "Attends Party Youth Academy. Believes fully in the Revolution. Doesn't know their grandfather was a capitalist.",
                        isSecret: false
                    )
                ],
                siblings: [
                    FamilyMember(
                        name: "Catherine Brekund (née Corveth)",
                        relation: "Sister",
                        status: "Alive",
                        occupation: "Party Hostess",
                        notes: "Married Hollen Brekund the younger, connecting the Corveths to revolutionary aristocracy. A survival strategy.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Pragmatism above principle", "Hidden contempt for ideologues", "Bourgeois tastes"],
                virtues: ["Actual competence", "Economic understanding", "Gets things done"],
                fears: ["Exposure of their origins", "Their wife's continued vulnerability", "Their son learning the truth"],
                desires: ["Functional economy", "Security for their family", "Quiet respect"],
                habits: ["Checks their watch frequently", "Speaks in practical terms", "Avoids ideology"],
                beliefs: ["Results matter, rhetoric doesn't", "The economy doesn't care about politics", "Survival requires adaptation"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "after the Revolution",
                recruitedBy: "Necessity—offered expertise to survive",
                civilWarRole: "None—hiding their background",
                purgeExperience: "Kept their head down, produced results, survived",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "crawford_origins",
                    title: "The Bourgeois Past",
                    fullContent: "Corveth's family were capitalists—factory owners, merchants, investors. Corveth's father founded a trading company that was nationalized. Their mother died fleeing the Revolution. Corveth destroyed most records, but some documentation survives in Selveth archives. If revealed, their 'class background' could be used against them despite decades of service.",
                    discoveryDifficulty: 6,
                    evidenceLocations: ["Port Selveth municipal archives", "Pre-revolutionary business registries", "Corveth family property records"],
                    potentialConsequences: "Would expose Corveth as a class enemy who infiltrated the apparatus",
                    whoKnows: [],
                    canBeUsedFor: ["blackmail", "exposure", "leverage"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "Yes, yes, I understand the political sensitivities. Now, shall we discuss how to actually solve the problem?",
                    context: "Standard meeting style—impatient with ideology",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Well-groomed in a way that suggests education and means. Checks their watch frequently. Speaks with the brisk confidence of a man who knows how things work. Expensive tastes carefully concealed behind standard-issue suits.",
            psychologicalProfile: "Corveth is the system's guilty secret—a bourgeois expert kept on because the Revolution needs people who can actually run an economy. Corveth has adapted completely, married into respectability, produced a son who believes in socialism. But Corveth knows what they are, and knows others might remember someday. Their competition with Kovarn is ideological as well as personal—Corveth has competence, Kovarn has political cover. Corveth's wife Helen provides intellectual partnership and shared vulnerability. Their son must never know where the family came from."
        )
    }

    // MARK: - Mattis Marvane Biography

    private func createMasonBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "mason",
            fullName: "Mattis Marvane",
            aliases: ["Comrade Marvane"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Torvesk Secondary School",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Unremarkable student, remarkable survivor"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "after the Revolution", position: "Junior Clerk", location: "Torvesk", significance: "First position—utterly unremarkable"),
                BiographyCareerEvent(era: "during the Purges", position: "Administrative Officer", location: "Kestrane", significance: "Survived by being inoffensive"),
                BiographyCareerEvent(era: "present day", position: "Deputy Chairman of Council of Ministers", location: "Kestrane", significance: "Rose through pure survival")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Thomas Marvane",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Office Clerk",
                    notes: "Worked municipal offices for a lifetime. Taught Gregory to keep their head down.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Elizabeth Marvane (née Wright)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Schoolteacher",
                    notes: "Gentle woman who died of influenza. Gregory rarely speaks of their mother.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Patricia Marvane (née Bennett)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Housewife",
                    notes: "Married before the Purges. They rarely see each other—Gregory keeps family separate from politics.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Thomas Marvane Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Factory Worker",
                        notes: "Works in the Torvesk Belt. Gregory visited once in five years.",
                        isSecret: false
                    ),
                    FamilyMember(
                        name: "Elizabeth Marvane",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Teacher",
                        notes: "Named after grandmother. Works in provincial school.",
                        isSecret: false
                    ),
                    FamilyMember(
                        name: "Patricia Marvane Jr.",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Student",
                        notes: "Youngest child. Still in school.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Cowardice", "Stamps (obsessive)", "Passivity"],
                virtues: ["Harmlessness", "Reliability", "Family devotion (distant)"],
                fears: ["Confrontation", "Decisions", "Standing out"],
                desires: ["Retirement", "Grandchildren", "Quiet"],
                habits: ["Sweats when pressed", "Collects stamps obsessively", "Avoids eye contact"],
                beliefs: ["The nail that sticks up gets hammered", "Survival is success", "Family must be protected"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "after the Revolution",
                recruitedBy: "Circumstance—the office continued operating",
                civilWarRole: "None",
                purgeExperience: "Watched colleagues fall. Never denounced, never defended. Silent survivor.",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "mason_guilt",
                    title: "The Survivor's Silence",
                    fullContent: "Marvane watched colleagues fall during every purge—some Marvane could have defended with a word, some warned with a gesture. Marvane did nothing. They weren't a denouncer, but their silence was enough. The faces of the fallen visit Marvane at night. The stamp collection is how they don't think about them.",
                    discoveryDifficulty: 3,
                    evidenceLocations: ["Marvane's own conscience", "The memories of survivors"],
                    potentialConsequences: "More psychological than political—Marvane already judges themselves",
                    whoKnows: [],
                    canBeUsedFor: ["understanding", "manipulation through guilt"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "Perhaps the General Secretary has a preference?",
                    context: "Standard response to any decision",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Sweaty, anxious, always looking for the safe position. Rumpled suits, nervous hands. The face of a man who has spent a lifetime being afraid.",
            psychologicalProfile: "Marvane's greatest achievement is survival. Marvane has outlasted purges, waves, campaigns, and movements by being utterly unremarkable. They never take positions, never make enemies, never stand out. Their family is kept deliberately separate from their work—hostages to fortune Marvane cannot afford to risk. The stamp collection is their only passion. Marvane will retire someday and no one will remember they existed, which is exactly the goal."
        )
    }

    // MARK: - Senna Sulvar Biography

    private func createSullivanBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "sullivan_i",
            fullName: "Senna Sulvar",
            aliases: ["Comrade Sulvar", "Minister Sulvar"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Mill District Schools",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Working-class education—learned more on the factory floor"
                ),
                EducationEntry(
                    institution: "Workers' Night School",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Evening classes while working the mills"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Textile Worker", location: "Torvesk", significance: "Third generation in the mills"),
                BiographyCareerEvent(era: "during the Revolution", position: "Union Organizer", location: "Torvesk", significance: "Led mill workers in the Revolution"),
                BiographyCareerEvent(era: "present day", position: "Minister of Light Industry", location: "Kestrane", significance: "Still fights for realistic quotas")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Michael Sulvar",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Mill Worker",
                    notes: "Worked the looms for forty years. Died of lung disease from the cotton dust.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Rose Sulvar (née O'Brien)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Mill Worker",
                    notes: "Larrith strike organizer. Died before the Revolution. Irene keeps the union card.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "James Sulvar",
                    relation: "Husband",
                    status: "Alive",
                    occupation: "Factory Manager",
                    notes: "They met on the factory floor. James runs a textile plant now. They understand each other.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Michael Sulvar Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Factory Engineer",
                        notes: "Works in heavy industry. The family tradition continues.",
                        isSecret: false
                    ),
                    FamilyMember(
                        name: "Rose Sulvar",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Student",
                        notes: "Named after grandmother. Studying at technical institute.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: [
                    FamilyMember(
                        name: "Ilse Tolvane (grandmother)",
                        relation: "Grandmother",
                        status: "Deceased",
                        occupation: "Seamstress",
                        notes: "Died in the Torvesk Mill No. 3 Fire. The family never forgot.",
                        isSecret: false
                    )
                ]
            ),
            personalTraits: PersonalTraits(
                vices: ["Stubbornness", "Impatience with politicians", "Occasional sardonic humor"],
                virtues: ["Genuine care for workers", "Practical competence", "Visits factories personally"],
                fears: ["Failing the workers", "Becoming like the bosses", "Their grandmother's fate repeating"],
                desires: ["Consumer goods people can actually use", "Realistic quotas", "Worker dignity"],
                habits: ["Visits factories regularly", "Defends the ministry fiercely", "Keeps their mother's union card"],
                beliefs: ["The Revolution was for the workers", "Quotas should be achievable", "Someone has to care about the details"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "before the Revolution",
                recruitedBy: "Family tradition—born into it",
                civilWarRole: "Union organizer in Torvesk mills",
                purgeExperience: "Survived through genuine worker support and careful neutrality",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "sullivan_quotas",
                    title: "The Adjusted Reports",
                    fullContent: "Sulvar has quietly adjusted production reports to protect factory managers who couldn't meet impossible quotas. If discovered, this 'falsification' could be construed as sabotage—a capital offense. Sulvar does it because someone has to keep the workers alive while the planners play with numbers.",
                    discoveryDifficulty: 5,
                    evidenceLocations: ["Ministry records", "Factory-level reports", "The managers Sulvar protected"],
                    potentialConsequences: "Could be charged with sabotage for protecting workers from impossible demands",
                    whoKnows: ["thompson"],
                    canBeUsedFor: ["alliance", "blackmail", "understanding"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "The quota is the quota. Now, where are the textiles coming from?",
                    context: "Standard meeting frustration",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Working-class woman with the bearing of earned authority. Hands that remember the looms. Practical clothes, sensible shoes. The face of someone who has spent a lifetime getting things done.",
            psychologicalProfile: "Sulvar is what the Revolution was supposed to produce—a worker risen to lead workers, still connected to the factory floor. Sulvar fights daily against impossible quotas because they remember their grandmother dying in a fire caused by locked doors and profit. Their husband understands their world. Their children carry the family tradition. They bend the rules when they have to because someone has to keep the workers alive while the ideologues argue about numbers."
        )
    }

    // MARK: - Pell Kolvesk Biography

    private func createCollinsBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "collins",
            fullName: "Pell Kolvesk",
            aliases: ["Comrade Kolvesk", "Brother Peter"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "None formal",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Started in the mills at fourteen. Learned everything on the job."
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Fab Worker", location: "Torvesk", significance: "Started at fourteen"),
                BiographyCareerEvent(era: "before the Revolution", position: "Foreman", location: "Torvesk", significance: "Rose through skill and personality"),
                BiographyCareerEvent(era: "after the Revolution", position: "Factory Director", location: "the Torvesk Belt", significance: "One of the first worker-directors"),
                BiographyCareerEvent(era: "present day", position: "First Deputy Minister of Heavy Industry", location: "Kestrane", significance: "Still knows the machines")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Joseph Kolvesk",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Steelworker",
                    notes: "Died in a mill accident when Peter was twelve. Crushed by machinery.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Mary Kolvesk (née Flynn)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Laundress",
                    notes: "Raised five children alone after husband's death. Died of exhaustion.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Ellen Kolvesk (née Murphy)",
                    relation: "Wife",
                    status: "Deceased",
                    occupation: "Factory Worker",
                    notes: "Died in the flu epidemic during the Purges. They loved each other genuinely.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Joseph Kolvesk Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Ministry Official",
                        notes: "Works in Heavy Industry Ministry. Peter is proud but worried for their son.",
                        isSecret: false
                    )
                ],
                siblings: [
                    FamilyMember(
                        name: "Mary Kolvesk",
                        relation: "Sister",
                        status: "Alive",
                        occupation: "Retired Factory Worker",
                        notes: "Lives in the Torvesk Belt. They visit when Peter can manage.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Drinking (hidden)", "Nostalgia", "Rough language"],
                virtues: ["Genuine knowledge of industry", "Worker solidarity", "Honest about limitations"],
                fears: ["Their son following the same path", "Losing touch with the workers", "Drinking becoming visible"],
                desires: ["Functional factories", "Their son's safety", "Honest retirement"],
                habits: ["Calls everyone 'brother'", "Still has calloused hands", "Hidden bottles in office"],
                beliefs: ["Workers built this country", "Machines don't care about politics", "The Revolution was worth it—once"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Revolution",
                recruitedBy: "Factory organizing committee",
                civilWarRole: "Factory defense—kept the mills running for the Revolution",
                purgeExperience: "Lost friends but survived through genuine worker support",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "collins_drinking",
                    title: "The Hidden Bottles",
                    fullContent: "Kolvesk drinks more than anyone knows—hidden bottles in the office, vodka in the tea. Kolvesk functions, but barely. A medical examination would reveal liver damage. They drink to forget the gap between what they believed the Revolution would build and what it actually became. Ellen's death broke something in Kolvesk that vodka can't fix.",
                    discoveryDifficulty: 4,
                    evidenceLocations: ["Kolvesk's office", "Sympathetic subordinates who cover for Kolvesk", "Medical records if examined"],
                    potentialConsequences: "Could be removed for medical reasons if discovered formally",
                    whoKnows: [],
                    canBeUsedFor: ["leverage", "sympathy"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "I know machines, brother. I know what they can do.",
                    context: "Standard defense of their authority",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Hands still calloused from the mills. Bluff, confident manner of a man who rose from the floor. Slightly red-faced—the drinking shows to those who know. Dresses like a worker who was handed a suit.",
            psychologicalProfile: "Kolvesk is what happens when the Revolution keeps its promises and breaks them at the same time. Kolvesk rose from the factory floor to the ministry, just as the ideology promised. But Ellen died, the quotas became impossible, and the gap between revolutionary rhetoric and industrial reality grew too wide to bridge. Kolvesk drinks to forget. They work to remember why they believed. Their son carries their hopes now—and their fears."
        )
    }

    // MARK: - Dr. Karpane Biography

    private func createCarpenterBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "carpenter",
            fullName: "Teslan Karpane",
            aliases: ["Dr. Karpane", "Comrade Karpane"],
            ageCategory: "middle-aged",
            birthPlace: "Kestrane",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Capital Technical School",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Daughter of engineers—education was expected"
                ),
                EducationEntry(
                    institution: "University of Kestrane",
                    years: "before the Revolution",
                    degree: "Doctorate in Economics",
                    notes: "One of the few women in the program"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Research Assistant", location: "University of Kestrane", significance: "Academic career interrupted by Revolution"),
                BiographyCareerEvent(era: "after the Revolution", position: "Planning Analyst", location: "Central Plan Office", significance: "Technical expertise retained"),
                BiographyCareerEvent(era: "present day", position: "Deputy Chairman of State Planning", location: "Kestrane", significance: "Actually understands the data Kovarn fabricates")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Robert Karpane",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Chief Engineer, Municipal Works",
                    notes: "Built bridges and waterworks for the old regime. Died of natural causes before the Purges—fortunate timing.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Eleanor Karpane (née Harrison)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Mathematics Teacher",
                    notes: "Taught Victoria that women could be scholars. Died during the Revolution.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Thomas Karpane (né Wilson)",
                    relation: "Husband",
                    status: "Alive",
                    occupation: "Physicist",
                    notes: "Works at the State Physics Institute. They discuss work over dinner.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "Robert Karpane Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Engineering Student",
                        notes: "Named after grandfather. Shows the family talent for technical work.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Impatience with stupidity", "Cold manner", "Visible contempt for Kovarn"],
                virtues: ["Genuine expertise", "Honesty about data", "Actually reads the reports"],
                fears: ["The falsified data will cause collapse", "Being blamed for Kovarn's failures", "Their son following technical path into danger"],
                desires: ["Accurate statistics", "Rational planning", "Professional respect"],
                habits: ["Corrects errors publicly", "Keeps backup calculations", "Silent contempt for political appointees"],
                beliefs: ["Numbers don't lie, people do", "Technical expertise should be valued", "Reality will assert itself eventually"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "after the Revolution",
                recruitedBy: "Retained for expertise",
                civilWarRole: "None—in university during war",
                purgeExperience: "Survived through technical indispensability",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "carpenter_knowledge",
                    title: "The Real Numbers",
                    fullContent: "Karpane knows the production statistics are fabricated—they've done the real calculations. They know Kovarn's reports are fiction. They have kept their own records, hidden carefully. If revealed, the records would expose the planning system as a fantasy built on lies. Karpane keeps them as insurance—and because someone should know the truth.",
                    discoveryDifficulty: 6,
                    evidenceLocations: ["Karpane's private office files", "Home safe", "Karpane's husband (if aware)"],
                    potentialConsequences: "Could expose the entire planning apparatus as fraud",
                    whoKnows: [],
                    canBeUsedFor: ["leverage", "truth-telling", "alliance"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "The data does not support that conclusion. Let me show you the actual calculations.",
                    context: "Standard correction of Kovarn's fantasies",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Sharp-featured woman with the bearing of an academic. Glasses perched on the nose. The look of someone who is always calculating something.",
            psychologicalProfile: "Karpane is what survives of the technical class—an expert made indispensable by being genuinely competent. Karpane despises Kovarn's fabrications because Karpane knows the real numbers. They keep their own records because someone should know the truth. Their family carries the engineering tradition. They serve the system not from belief but from professionalism—the work is the work, regardless of who signs the orders."
        )
    }

    // MARK: - Liesa Erarn Biography

    private func createEricksonBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "erickson",
            fullName: "Liesa Erarn",
            aliases: ["Comrade Erarn"],
            ageCategory: "middle-aged",
            birthPlace: "the Dalmar Interior, Agricultural Region",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Rural District School",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Farm education—learned practical agriculture"
                ),
                EducationEntry(
                    institution: "Workers' Agricultural Institute",
                    years: "after the Revolution",
                    degree: "Certificate in Agricultural Management",
                    notes: "Scholarship for promising rural students"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Farm Worker", location: "the Dalmar Interior", significance: "Born to the land"),
                BiographyCareerEvent(era: "after the Revolution", position: "Agri-Conglomerate Organizer", location: "the Dalmar Interior", significance: "Implemented collectivization"),
                BiographyCareerEvent(era: "present day", position: "Deputy Director of Agricultural Planning", location: "Kestrane", significance: "Fights for realistic harvest quotas")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Erik Erarn",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Farmer",
                    notes: "Lost the family farm to collectivization. Died of 'heart failure'—actually starvation during the the Dalmar Interior famine.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Ingrid Erarn (née Lindgren)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Farm Wife",
                    notes: "Died in the the Dalmar Interior famine. Laura was in Kestrane, organizing the collectivization that killed their mother.",
                    isSecret: false
                ),
                spouse: nil,
                children: [],
                siblings: [
                    FamilyMember(
                        name: "Karl Erarn",
                        relation: "Brother",
                        status: "Deceased",
                        occupation: "Farmer",
                        notes: "Died in the the Dalmar Interior famine. Karl's children were taken to state orphanages.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Guilt", "Overwork", "Inability to connect"],
                virtues: ["Understanding of agriculture", "Genuine knowledge", "Tireless advocacy for realistic quotas"],
                fears: ["Another famine", "The truth about their role", "Dying alone"],
                desires: ["Achievable harvests", "Peace with the past", "Their brother's children"],
                habits: ["Works constantly", "Eats sparingly", "Avoids personal relationships"],
                beliefs: ["The land doesn't lie", "Quotas must be realistic", "Amends can never be made"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Revolution",
                recruitedBy: "Rural organizing committee",
                civilWarRole: "Collectivization organizer in the Dalmar Interior",
                purgeExperience: "Survived by being in Kestrane while their family starved in the zone they helped collectivize",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "erickson_famine",
                    title: "The the Dalmar Interior Guilt",
                    fullContent: "Laura was in Kestrane organizing collectivization quotas when the the Dalmar Interior famine struck. Their parents starved. Their brother died. Karl's children were taken to orphanages. Laura has never found them. The policies they helped implement killed their own family. They have never recovered. They will never marry, never have children, never allow themselves happiness. Their work on realistic quotas is their penance.",
                    discoveryDifficulty: 4,
                    evidenceLocations: ["the Dalmar Interior famine records", "Erarn's own personnel file", "Anyone who knew the Erarn family"],
                    potentialConsequences: "Already known—the tragedy is Erarn's perpetual sentence",
                    whoKnows: ["kowalski"],
                    canBeUsedFor: ["understanding", "cruelty"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "The harvest doesn't care about quotas. The wheat grows or it doesn't.",
                    context: "Standard defense of realistic planning",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Thin, worn, older than their years. The body of someone who forgets to eat. Eyes that have seen too much. The permanent sadness of someone who can never make amends.",
            psychologicalProfile: "Erarn is living penance. They helped organize the collectivization that created the the Dalmar Interior famine. Their family died while they sat in Kestrane counting quotas. They have no family because they do not deserve one. They work on realistic harvest targets because they know what happens when the numbers lie. Kovarn knows Erarn's brother died in the famine—and uses it to keep Erarn in line. Erarn serves because service is all they have left."
        )
    }

    // MARK: - Major Spaneth Biography

    private func createSpencerBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "spencer",
            fullName: "Sevrin Spaneth",
            aliases: ["Major Spaneth", "Comrade Spaneth"],
            ageCategory: "young",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Torvesk Schools",
                    years: "after the Revolution",
                    degree: nil,
                    notes: "Revolutionary-era education—ideology and practicality"
                ),
                EducationEntry(
                    institution: "Military-Political Academy",
                    years: "after the Revolution",
                    degree: "Commissar Certificate",
                    notes: "Top of the class in ideological instruction"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "after the Revolution", position: "Youth League Organizer", location: "Torvesk", significance: "True believer from the start"),
                BiographyCareerEvent(era: "years later", position: "Junior Commissar", location: "Army Units", significance: "Ideological instruction"),
                BiographyCareerEvent(era: "present day", position: "Major, Political Directorate", location: "Kestrane", significance: "Rising star under Ozvane's notice")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "Andrew Spaneth",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Railway Worker",
                    notes: "Died in the Revolution—genuine martyr. Andrew's sacrifice gave Thomas purpose.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Helen Spaneth (née O'Brien)",
                    relation: "Mother",
                    status: "Alive",
                    occupation: "Party Teacher",
                    notes: "Teaches revolutionary history. Still believes completely. Thomas gets that faith from Helen.",
                    isSecret: false
                ),
                spouse: nil,
                children: [],
                siblings: [
                    FamilyMember(
                        name: "Catherine Spaneth",
                        relation: "Sister",
                        status: "Alive",
                        occupation: "Nurse",
                        notes: "Works in military hospital. The Spaneth children serve.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Naivety", "Idealism bordering on blindness", "Quick temper"],
                virtues: ["Genuine courage", "True belief", "Loyalty to troops"],
                fears: ["Losing faith", "Becoming like the cynics", "Dishonoring their father"],
                desires: ["A revolution that matches the rhetoric", "To serve honorably", "Their mother's pride"],
                habits: ["Quotes revolutionary texts", "Exercises intensely", "Writes letters home"],
                beliefs: ["The Revolution was good", "Service is honor", "Their father died for something real"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "after the Revolution",
                recruitedBy: "Born into revolutionary family",
                civilWarRole: "Too young to serve",
                purgeExperience: "Heard stories but didn't experience directly",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "spencer_doubt",
                    title: "The Growing Questions",
                    fullContent: "Spaneth still believes, but questions are starting. They've seen commissars who don't believe. They've heard stories about what really happened in the Purges. Their father died a martyr—but for what exactly? Spaneth pushes the doubts down, but they're growing. If Spaneth's faith breaks, they don't know what they'll become.",
                    discoveryDifficulty: 4,
                    evidenceLocations: ["Spaneth's own behavior", "Private journal if one exists"],
                    potentialConsequences: "Crisis of faith could turn Spaneth reformer or cynic",
                    whoKnows: [],
                    canBeUsedFor: ["mentorship", "manipulation", "recruitment"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "My father died for the Revolution. I will live for it.",
                    context: "Standard response to cynicism",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Young, fit, eager. The face of someone who hasn't been broken yet. Clean uniform, straight posture, earnest eyes.",
            psychologicalProfile: "Spaneth is the true believer the Revolution was supposed to produce—raised in the faith, shaped by their father's martyrdom, genuinely committed to the cause. Ozvane sees a younger self in Spaneth and worries for the Major. Fessane sees useful idealism. Spaneth is starting to notice the gap between rhetoric and reality, but isn't ready to admit it. Their mother's faith sustains them. Their father's memory drives them. The system will either break or change Spaneth."
        )
    }

    // MARK: - Colonel Bodeth Biography

    private func createBodineBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "bodine",
            fullName: "Samel Bodeth",
            aliases: ["Colonel Bodeth", "Bull Bodeth"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Military Academy",
                    years: "during the Revolution",
                    degree: "Officer's Commission",
                    notes: "Trained during the Rising—learned in combat"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "during the Revolution", position: "Militia Officer", location: "Torvesk", significance: "Street fighting during the battle"),
                BiographyCareerEvent(era: "after the Revolution", position: "Battalion Commander", location: "Various", significance: "Proved their worth in small unit actions"),
                BiographyCareerEvent(era: "present day", position: "Deputy Head of Military Political Directorate", location: "Kestrane", significance: "Fessane's trusted subordinate")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "James Bodeth",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Army Sergeant (Pre-Revolution)",
                    notes: "Career NCO in the old army. Switched sides during the Revolution.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Martha Bodeth (née Renesk)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Army Wife",
                    notes: "Followed the regiment. Died of influenza.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Sarah Bodeth (née Brennane)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Military Hospital Administrator",
                    notes: "Met during the Rising. Sarah ran the field hospital.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "James Bodeth Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Army Captain",
                        notes: "Third generation soldier. Robert is proud and terrified.",
                        isSecret: false
                    ),
                    FamilyMember(
                        name: "Martha Bodeth",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Military Nurse",
                        notes: "Follows their mother's path.",
                        isSecret: false
                    )
                ],
                siblings: [],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Simplicity", "Loyalty over judgment", "Soldier's habits"],
                virtues: ["Physical courage", "Troop loyalty", "Honest about limitations"],
                fears: ["Their son dying in war", "Failing their troops", "Political complexity"],
                desires: ["Soldiers treated fairly", "Their children's safety", "Clear orders"],
                habits: ["Speaks plainly", "Checks on their men", "Uncomfortable in meetings"],
                beliefs: ["Soldiers deserve respect", "Orders should be clear", "The simple virtues matter"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "during the Revolution",
                recruitedBy: "Followed their father's lead",
                civilWarRole: "Street fighting commander in Battle of Torvesk",
                purgeExperience: "Kept their head down, focused on their unit",
                keyMoments: []
            ),
            darkSecrets: [
                DarkSecret(
                    id: "bodine_loyalty",
                    title: "The Switched Allegiance",
                    fullContent: "Bodeth's father was a career NCO in the old regime's army. The elder Bodeth switched sides during the Revolution when it was clear who would win. Robert was old enough to understand—they survived by betrayal. The family never speaks of it. Robert's Revolutionary credentials rest on violence in Torvesk, not on original belief.",
                    discoveryDifficulty: 5,
                    evidenceLocations: ["Old army records", "Their father's personnel file", "Torvesk veterans who remember"],
                    potentialConsequences: "Could undermine their Revolutionary authenticity",
                    whoKnows: [],
                    canBeUsedFor: ["leverage", "understanding"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "My job is simple: keep the soldiers believing. The rest is politics.",
                    context: "To a colleague asking about the work",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Bull-necked and powerful despite advancing age. Soldier's bearing, soldier's hands. The kind of man troops follow into fire.",
            psychologicalProfile: "Bodeth is the simple soldier the political apparatus needs—loyal, brave, not given to questions. Bodeth doesn't understand politics and doesn't want to. Their family is military going back generations—their father switched sides, their son now serves. They follow Fessane because Fessane gives clear orders. Bodeth worries for their son because they know what war costs. They are valuable precisely because they don't think too much."
        )
    }

    // MARK: - Oren Tolund Biography

    private func createThompsonBiography() -> CharacterBiography {
        return CharacterBiography(
            id: "thompson",
            fullName: "Oren Tolund",
            aliases: ["Comrade Tolund", "Wes"],
            ageCategory: "middle-aged",
            birthPlace: "Torvesk, the Torvesk Belt",
            isDeceased: false,
            education: [
                EducationEntry(
                    institution: "Factory Floor",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Started work at twelve. Education came later."
                ),
                EducationEntry(
                    institution: "Workers' Night School",
                    years: "before the Revolution",
                    degree: nil,
                    notes: "Evening classes—learned to read as an adult"
                )
            ],
            careerTimeline: [
                BiographyCareerEvent(era: "before the Revolution", position: "Machine Operator", location: "Torvesk", significance: "Factory floor to Union"),
                BiographyCareerEvent(era: "during the Revolution", position: "Workers' Militia", location: "Torvesk", significance: "Street fighting in the Battle"),
                BiographyCareerEvent(era: "present day", position: "Deputy Minister of Heavy Industry", location: "Kestrane", significance: "Still represents the factory floor")
            ],
            familyTree: FamilyTree(
                father: FamilyMember(
                    name: "George Tolund",
                    relation: "Father",
                    status: "Deceased",
                    occupation: "Factory Worker",
                    notes: "Died in industrial accident when Wesley was ten. No compensation, no investigation.",
                    isSecret: false
                ),
                mother: FamilyMember(
                    name: "Ada Tolund (née Williams)",
                    relation: "Mother",
                    status: "Deceased",
                    occupation: "Laundress",
                    notes: "Raised Wesley and three siblings alone. Died of exhaustion before seeing the Revolution.",
                    isSecret: false
                ),
                spouse: FamilyMember(
                    name: "Dorothy Tolund (née Jones)",
                    relation: "Wife",
                    status: "Alive",
                    occupation: "Factory Floor Supervisor",
                    notes: "Met on the factory floor. Dorothy still works—won't take a desk job.",
                    isSecret: false
                ),
                children: [
                    FamilyMember(
                        name: "George Tolund Jr.",
                        relation: "Son",
                        status: "Alive",
                        occupation: "Factory Engineer",
                        notes: "Named after grandfather. Has the education Wesley never got.",
                        isSecret: false
                    ),
                    FamilyMember(
                        name: "Ada Tolund",
                        relation: "Daughter",
                        status: "Alive",
                        occupation: "Teacher",
                        notes: "Named after grandmother. Teaches in factory district.",
                        isSecret: false
                    )
                ],
                siblings: [
                    FamilyMember(
                        name: "Haldor Tolund",
                        relation: "Brother",
                        status: "Deceased",
                        occupation: "Soldier",
                        notes: "Killed in the Battle of Torvesk. Buried in the mass grave.",
                        isSecret: false
                    )
                ],
                extendedFamily: []
            ),
            personalTraits: PersonalTraits(
                vices: ["Stubbornness", "Distrust of intellectuals", "Occasional temper"],
                virtues: ["Genuine worker solidarity", "Practical knowledge", "Loyalty to old comrades"],
                fears: ["Betraying worker interests", "Their children forgetting where they came from", "Becoming what they fought"],
                desires: ["Workers respected", "Fair conditions", "Their father's death meaning something"],
                habits: ["Still visits factories", "Keeps union card", "Drinks with old comrades"],
                beliefs: ["Workers built this country", "The Revolution was for them", "Someone has to remember"]
            ),
            revolutionaryHistory: RevolutionaryHistory(
                joinedMovement: "before the Revolution",
                recruitedBy: "Union organizers",
                civilWarRole: "Street fighting in Battle of Torvesk—lost their brother",
                purgeExperience: "Survived through worker support and Ozvane's protection",
                keyMoments: [
                    HistoricalMoment(
                        era: "during the Revolution",
                        event: "The Factory Defense",
                        impact: "Led workers defending the ball bearing plant. Kept it running for the Revolution.",
                        witnesses: ["ozols", "fletcher", "bodine"]
                    )
                ]
            ),
            darkSecrets: [
                DarkSecret(
                    id: "thompson_covering",
                    title: "The Adjusted Reports",
                    fullContent: "Tolund has covered for Sulvar's quota adjustments—knowing Sulvar fudges the numbers to protect factory managers from impossible demands. Tolund does the same in Heavy Industry. If exposed, both could face charges of sabotage. They do it because someone has to keep the workers alive.",
                    discoveryDifficulty: 5,
                    evidenceLocations: ["Ministry records", "Factory-level reports", "Managers who know"],
                    potentialConsequences: "Could be charged with sabotage alongside Sulvar",
                    whoKnows: ["sullivan_i"],
                    canBeUsedFor: ["alliance", "blackmail", "understanding"]
                )
            ],
            quotations: [
                CharacterQuote(
                    quote: "My father died in that factory. My brother died for the Revolution. Don't tell me about sacrifice.",
                    context: "To an ideologue questioning Tolund's commitment",
                    era: nil,
                    isPublic: false
                )
            ],
            physicalDescription: "Scarred hands from factory work. Solid build of a man who learned work young. Face weathered by decades of industrial labor and political struggle.",
            psychologicalProfile: "Tolund is the authentic worker voice the Revolution needs to claim legitimacy—and knows it. Tolund rose from the factory floor through the Battle of Torvesk, lost their brother in the fighting, and earned their position in blood. They cover for Sulvar because the two share the same mission: keeping workers alive while the planners play with quotas. Ozvane trusts Tolund because they fought together. Tolund visits factories because they refuse to forget where they came from. Their children have the education Tolund never got, but Tolund worries they'll forget the struggle."
        )
    }
}
