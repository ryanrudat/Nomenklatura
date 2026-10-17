//
//  CodexEntry.swift
//  Nomenklatura
//
//  Lore encyclopedia entry model for the Codex system
//

import Foundation

// MARK: - Codex Entry

struct CodexEntry: Codable, Identifiable, Hashable {
    var id: String                    // e.g., "vwp", "presidium", "volkhrad"
    var term: String                  // Display term: "The People's Worker Party"
    var shortDescription: String      // One-line tooltip
    var fullDescription: String       // Multi-paragraph lore
    var category: CodexCategory
    var relatedEntries: [String]      // IDs of related entries
    var unlockedByDefault: Bool       // Some entries unlock through gameplay

    init(
        id: String,
        term: String,
        shortDescription: String,
        fullDescription: String,
        category: CodexCategory,
        relatedEntries: [String] = [],
        unlockedByDefault: Bool = true
    ) {
        self.id = id
        self.term = term
        self.shortDescription = shortDescription
        self.fullDescription = fullDescription
        self.category = category
        self.relatedEntries = relatedEntries
        self.unlockedByDefault = unlockedByDefault
    }
}

// MARK: - Codex Category

enum CodexCategory: String, Codable, CaseIterable, Hashable {
    case factions       // Player-selectable political factions
    case institutions   // "The Party", "Politburo", "State Security Commission"
    case concepts       // "Socialist Realism", "Five-Year Plan"
    case history        // "The Revolution", "The Great Purge"
    case characters     // NPC entries (unlocked when met)
    case regions        // Domestic zones of the PSR
    case worldAtlas     // Foreign nations and international blocs

    var displayName: String {
        switch self {
        case .factions: return "Factions"
        case .institutions: return "Institutions"
        case .concepts: return "Concepts"
        case .history: return "History"
        case .characters: return "Figures"
        case .regions: return "Regions"
        case .worldAtlas: return "World Atlas"
        }
    }

    var iconName: String {
        switch self {
        case .factions: return "flag.fill"
        case .institutions: return "building.columns.fill"
        case .concepts: return "lightbulb.fill"
        case .history: return "clock.fill"
        case .characters: return "person.fill"
        case .regions: return "globe.europe.africa.fill"
        case .worldAtlas: return "globe"
        }
    }
}

// MARK: - Codex Database

class CodexDatabase {
    static let shared = CodexDatabase()

    private var entries: [String: CodexEntry] = [:]
    private var unlockedEntries: Set<String> = []

    private init() {
        loadDefaultEntries()
    }

    // MARK: - Public API

    func entry(for id: String) -> CodexEntry? {
        entries[id]
    }

    func unlock(_ id: String) {
        unlockedEntries.insert(id)
    }

    func isUnlocked(_ id: String) -> Bool {
        if let entry = entries[id], entry.unlockedByDefault {
            return true
        }
        return unlockedEntries.contains(id)
    }

    func entriesInCategory(_ category: CodexCategory) -> [CodexEntry] {
        entries.values
            .filter { $0.category == category && isUnlocked($0.id) }
            .sorted { $0.term < $1.term }
    }

    func allEntries() -> [CodexEntry] {
        entries.values
            .filter { isUnlocked($0.id) }
            .sorted { $0.term < $1.term }
    }

    func searchEntries(_ query: String) -> [CodexEntry] {
        let lowercased = query.lowercased()
        return entries.values
            .filter { isUnlocked($0.id) }
            .filter {
                $0.term.lowercased().contains(lowercased) ||
                $0.shortDescription.lowercased().contains(lowercased)
            }
            .sorted { $0.term < $1.term }
    }

    // MARK: - Load Default Entries

    private func loadDefaultEntries() {
        let defaultEntries: [CodexEntry] = [
            // FACTIONS (Player-selectable political backgrounds)
            CodexEntry(
                id: "youth_league",
                term: "Youth League",
                shortDescription: "The Meritocrats - rising through competence and dedication",
                fullDescription: """
                The Communist Youth League serves as the primary pipeline for talented young people seeking Party membership. Those who rise through its ranks prove themselves through competence, organizational ability, and demonstrated loyalty to socialist principles.

                Youth League cadres are respected for their abilities but often lack the elite connections that open doors in the upper echelons. They are outsiders to the aristocratic factions—meritocrats in a system that rewards bloodlines alongside achievement.

                In the factional struggles of the Politburo, Youth League alumni tend toward pragmatic alliances. They support policies that reward competence and open pathways for talented commoners. Their natural enemies are the the Red Families, whose inherited privilege threatens the meritocratic ideal.

                "We earned our positions. Can they say the same?"
                """,
                category: .factions,
                relatedEntries: ["princelings", "nomenklatura", "vwp"]
            ),

            CodexEntry(
                id: "princelings",
                term: "the Red Families",
                shortDescription: "Red Aristocracy - descendants of revolutionary heroes",
                fullDescription: """
                The the Red Families are descendants of the Revolution's founders and heroes—a "Red Aristocracy" whose parents fought in the Revolutionary War and built the People's Socialist Republic. Their names carry weight in every corridor of power; doors open for them that remain closed to others.

                Princeling networks span the highest levels of Party, military, and security services. They grew up together in exclusive compounds, attended the same schools, and married into each other's families. Their loyalty is primarily to each other and to preserving their inherited status.

                In factional terms, the Red Families defend the privileges of the elite against reform movements and meritocratic challenges. They are vulnerable to anti-corruption campaigns—their wealth and connections make tempting targets when political winds shift.

                "My father died storming the Regency capital. What did yours do?"
                """,
                category: .factions,
                relatedEntries: ["youth_league", "nomenklatura", "revolution"]
            ),

            CodexEntry(
                id: "reformists",
                term: "Reformists",
                shortDescription: "The Pragmatists - believing in progress through careful change",
                fullDescription: """
                The Reformist faction believes in practical results over ideological purity. They advocate for economic modernization, measured opening to the outside world, and gradual liberalization of the planning system. To them, socialism must adapt or perish.

                Reformists draw support from technocrats, economists, and officials who see the system's inefficiencies firsthand. They point to stagnating growth, inferior consumer goods, and the gap between plan targets and reality. "Results matter more than slogans," they argue.

                Their enemies call them "capitalist roaders" and "revisionists"—dangerous accusations in a system where ideological deviation can be fatal. Reformists walk a careful line, packaging their proposals in orthodox language while pushing the boundaries of acceptable discourse.

                "The question is not whether we remain socialist, but whether socialism can deliver results."
                """,
                category: .factions,
                relatedEntries: ["old_guard", "five_year_plan", "nomenklatura"]
            ),

            CodexEntry(
                id: "old_guard",
                term: "Proletariat Union",
                shortDescription: "Ideological Guardians - keepers of revolutionary faith",
                fullDescription: """
                The Proletariat Union are the keepers of ideological orthodoxy—officials who remember why the Revolution was fought and resist any deviation from socialist principles. They view reform as betrayal and modernization as capitulation to enemy values.

                Union members dominate the Party apparatus and security services. They control the mechanisms of ideological discipline: propaganda, education, and the suppression of heterodox thought. When campaigns against "bourgeois influence" or "revisionism" arise, they lead the charge.

                Their strength is ideological legitimacy—no one can question their socialist credentials. Their weakness is results. The planned economy they defend produces shortages and inefficiency. When economic crises strike, their resistance to reform makes them convenient scapegoats.

                "We did not sacrifice everything to build socialism only to abandon it now."
                """,
                category: .factions,
                relatedEntries: ["reformists", "purge", "socialist_realism"]
            ),

            CodexEntry(
                id: "regional",
                term: "People's Provincial Administration",
                shortDescription: "Provincial Networks - power built far from the capital",
                fullDescription: """
                Regional faction leaders built their careers in the provinces, far from the intrigues of Kestrane. They cultivated loyal networks among local officials, factory directors, and Party secretaries. When they arrived in the corridors of central power, they brought armies of supporters.

                The regional power base provides both strength and vulnerability. Regional patrons can mobilize resources and personnel beyond the reach of capital elites. But they are also viewed as outsiders with "provincial thinking"—unsophisticated, parochial, and potentially disloyal to central authority.

                "Localism" is a serious accusation. Regional leaders must constantly demonstrate their commitment to the whole Republic, not just their home zones. Those who fail this test can be purged for putting regional interests above the state.

                "We built real socialism in the heartland while they were playing politics in the capital."
                """,
                category: .factions,
                relatedEntries: ["nomenklatura", "region_industrial", "region_agricultural"]
            ),

            // INSTITUTIONS
            CodexEntry(
                id: "vwp",
                term: "The Communist Party",
                shortDescription: "The ruling political party of the PSR",
                fullDescription: """
                The Communist Party is the sole legal political party in the nation. Founded in the crucible of the Revolutionary War, the Party serves as the "vanguard of the working class" and exercises complete control over all aspects of state and society.

                The Party is organized along democratic centralist principles: decisions flow from the top down, while information and obedience flow from the bottom up. At its apex sits the General Secretary, who chairs the Politburo and effectively rules the People's Socialist Republic.

                Party membership is both a privilege and a necessity for advancement. To hold any position of authority—in government, industry, or the military—one must be a Party member in good standing. The Party controls appointments through the nomenklatura system, maintaining lists of positions and the cadres approved to fill them.

                "The Party is the mind, honor, and conscience of our epoch."
                """,
                category: .institutions,
                relatedEntries: ["politburo", "general_secretary", "central_committee"]
            ),

            CodexEntry(
                id: "politburo",
                term: "The Politburo",
                shortDescription: "The highest executive body of the Party",
                fullDescription: """
                The Politburo is the supreme decision-making body of the Communist Party. Consisting of approximately 15-25 full members and candidate members, the Politburo meets weekly to determine policy on all matters of state.

                In theory, the Politburo is elected by the Central Committee. In practice, its composition is determined by the General Secretary and reflects the current balance of power among Party factions. A seat on the Politburo represents the pinnacle of political achievement in the PSR.

                Politburo meetings are conducted in strict secrecy. Members are expected to present a united front to the outside world—public disagreements are unthinkable. Behind closed doors, however, fierce factional struggles determine the fate of policies and people alike.

                Those who fall from Politburo favor rarely land softly.
                """,
                category: .institutions,
                relatedEntries: ["vwp", "general_secretary", "central_committee"]
            ),

            CodexEntry(
                id: "general_secretary",
                term: "General Secretary",
                shortDescription: "The supreme leader of the PSR",
                fullDescription: """
                The General Secretary of the Communist Party is the most powerful person in the nation. While technically just "first among equals" on the Politburo, in practice the General Secretary exercises near-absolute authority over Party, state, and military.

                The position carries no term limits. A General Secretary rules until death, incapacitation, or—rarely—removal by his own colleagues. The succession process is notoriously opaque; when a General Secretary falls, the resulting power vacuum can reshape the entire political landscape.

                The current General Secretary resides in the Brennane Compound, a fortified estate in central Kestrane. His every word is treated as policy. His favor can elevate a minor official to the heights of power; his displeasure can mean exile, imprisonment, or worse.

                "We are all servants of the Party. The General Secretary is simply the first servant."
                """,
                category: .institutions,
                relatedEntries: ["politburo", "vwp", "nova_pravda"]
            ),

            CodexEntry(
                id: "state_protection",
                term: "State Security Commission",
                shortDescription: "The secret police and intelligence service",
                fullDescription: """
                The State Security Commission is the PSR's feared security apparatus, responsible for internal surveillance, counterintelligence, and the suppression of dissent. Every citizen knows the Bureau's reputation; few speak of it openly.

                The Bureau maintains files on millions of citizens. Its informant network penetrates every workplace, apartment block, and social organization. To be "invited for a conversation" by Bureau officers is to face the possibility of never returning home.

                Officially, the Bureau reports to the Council of Ministers. In reality, the Bureau Director answers only to the General Secretary—and sometimes not even to him. The Bureau's institutional interests do not always align with the Party's, creating a delicate balance of mutual surveillance.

                Those who work for the Bureau are privileged but never trusted. Those who attract its attention are neither.
                """,
                category: .institutions,
                relatedEntries: ["wallace", "purge", "dissent"]
            ),

            CodexEntry(
                id: "central_committee",
                term: "Central Committee",
                shortDescription: "The Party's governing body between congresses",
                fullDescription: """
                The Central Committee of the Communist Party consists of several hundred full and candidate members elected at the Party Congress. It meets in full session (plenary session) several times per year to ratify decisions made by the Politburo.

                In theory, the Central Committee is the supreme body of the Party between congresses. In practice, it serves as a rubber stamp for Politburo decisions—though in moments of crisis, an assertive Central Committee has occasionally removed General Secretaries who lost the confidence of the elite.

                Membership in the Central Committee marks one as a member of the nomenklatura—the ruling elite. Central Committee members enjoy special privileges: better housing, access to restricted shops, the ability to travel abroad. They also face special scrutiny.

                A plenary session that goes "off script" can be the beginning of a political earthquake.
                """,
                category: .institutions,
                relatedEntries: ["vwp", "politburo", "nomenklatura"]
            ),

            CodexEntry(
                id: "peoples_army",
                term: "People's Army",
                shortDescription: "The armed forces of the PSR",
                fullDescription: """
                The People's Army stands as one of the larger military forces in its region. Numbering in the hundreds of thousands, it maintains conventional forces, a modest navy, and an air force equipped with Zimograd-supplied aircraft.

                The Army's officer corps is deeply intertwined with the Party—political commissars serve alongside military commanders at every level, ensuring ideological reliability. Yet the military also maintains its own institutional culture and interests, sometimes at odds with civilian leadership.

                Historically, the Army has been a kingmaker in the PSR's politics. No General Secretary can rule without its acquiescence; those who threaten military prerogatives do so at their peril. Arvel Ozvane, the current Deputy General Secretary, exemplifies the blurred line between military and political authority.

                "The Party commands the gun, but the gun has its own ideas."
                """,
                category: .institutions,
                relatedEntries: ["carter", "military_loyalty"]
            ),

            // CONCEPTS
            CodexEntry(
                id: "nomenklatura",
                term: "Nomenklatura",
                shortDescription: "The system of Party-controlled appointments",
                fullDescription: """
                The nomenklatura system is the mechanism by which the Party maintains control over all important positions in the PSR. Every significant post—from factory directors to university rectors, from military officers to newspaper editors—appears on a list (nomenclatura) maintained by the Party apparatus.

                Only Party members approved by the relevant Party committee may hold nomenklatura positions. Advancement depends not only on competence but on political reliability, factional connections, and the patronage of senior officials.

                The term "nomenklatura" has come to refer not just to the system but to the people who benefit from it—the ruling elite of the PSR. Nomenklatura members enjoy privileges invisible to ordinary citizens: special shops, better housing, foreign travel, and access to the best schools for their children.

                This game is named after this system. Your career depends on mastering it.
                """,
                category: .concepts,
                relatedEntries: ["vwp", "patron", "standing"]
            ),

            CodexEntry(
                id: "five_year_plan",
                term: "Five-Year Plan",
                shortDescription: "The economic planning framework",
                fullDescription: """
                The PSR's economy operates according to Five-Year Plans—comprehensive documents setting production targets for every sector of the economy. The Central Plan Office coordinates the plan, attempting to balance competing demands for resources across thousands of enterprises.

                Fulfilling plan targets is the primary measure of success for economic officials. Quotas must be met—or exceeded—regardless of the human cost. Officials who fail to meet targets face disgrace; those who exceed them earn medals and promotions.

                The planning system produces both achievements and absurdities. The Republic has industrialized at remarkable speed, but the focus on quantity over quality leads to warehouses full of unusable goods. Falsified statistics are endemic, as officials at every level inflate their numbers to avoid punishment.

                "The Plan is the law. Failure to fulfill it is sabotage."
                """,
                category: .concepts,
                relatedEntries: ["industrial_output", "treasury", "economic_planning"]
            ),

            CodexEntry(
                id: "socialist_realism",
                term: "Socialist Realism",
                shortDescription: "The official artistic doctrine",
                fullDescription: """
                Socialist Realism is the only permitted artistic style in the Socialist Republic. Art must be "national in form, socialist in content"—depicting the heroic struggles of workers and peasants, the wise leadership of the Party, and the inevitable triumph of socialism.

                The doctrine emerged from the cultural campaigns following the Revolution, which suppressed all forms of artistic experimentation as "bourgeois formalism." Approved works celebrate collective labor, military valor, and Party loyalty. Abstract art and Concord influences are condemned as decadent.

                For artists, Socialist Realism is both constraint and protection. Those who master the approved style enjoy state patronage; those who deviate face censorship or worse. A few push boundaries carefully, encoding subtle critiques within acceptable forms.

                The Workers' Cultural Palace hosts official exhibitions. Underground, a samizdat culture of forbidden works circulates among the brave.
                """,
                category: .concepts,
                relatedEntries: ["ideology", "propaganda", "censorship"]
            ),

            // HISTORY
            CodexEntry(
                id: "revolution",
                term: "The Revolution",
                shortDescription: "The founding event of the PSR",
                fullDescription: """
                The Revolution transformed a Regency territory into a socialist republic. Following years of exploitation by foreign powers, workers and peasants rose against the old order, establishing the People's Socialist Republic from the ashes of the Regency.

                The Revolutionary War period saw fierce fighting between the revolutionary councils and Regency forces. The Zimograd provided crucial aid—weapons, advisors, and supplies—turning the tide in favor of the revolutionaries.

                Today, the Revolution is the founding myth of the PSR. Every citizen knows its official history—though the actual events have been revised many times to reflect current political needs. Heroes become villains, and villains become non-persons, depending on the prevailing line.

                "We built a new nation from the wreckage of the old."
                """,
                category: .history,
                relatedEntries: ["vwp", "ideology", "founders"]
            ),

            CodexEntry(
                id: "purge",
                term: "The Consolidation Purges",
                shortDescription: "The terror of the early years",
                fullDescription: """
                The Consolidation Purges were a period of mass political repression following the Revolution's victory. Hundreds of thousands were arrested, imprisoned, or executed on charges of collaboration with the Regency regime, sabotage, and counter-revolutionary conspiracy.

                The Purges began as a campaign against Regency officials and collaborators but spiraled into generalized terror. Suspected enemies confessed to impossible crimes in show trials. Military officers were shot as spies. Ordinary citizens disappeared for a careless word.

                The Purges permanently traumatized society. Trust became impossible; denunciation became a survival strategy. Even decades later, the memory shapes political behavior—officials know that today's loyalty may not protect against tomorrow's terror.

                Some of those purged have since been "rehabilitated"—declared innocent posthumously. Their executioners often went unpunished.
                """,
                category: .history,
                relatedEntries: ["state_protection", "rehabilitation", "terror"]
            ),

            CodexEntry(
                id: "great_war",
                term: "The Border Wars",
                shortDescription: "Post-revolutionary conflicts that secured the frontiers",
                fullDescription: """
                The Border Wars followed the Revolution's victory, as the young socialist republic fought to secure its frontiers against hostile neighbors. Colonial powers and their allies probed for weakness; the People's Army pushed them back.

                The fighting secured the territory that would become the Seven Zones. The military commanders who led these campaigns became heroes—and later, in some cases, victims of the Purges that consumed their reputations along with their lives.

                The wars' legacy shapes the PSR's politics. Military spending remains sacrosanct. The threat from foreign powers is taken seriously. And the Party claims credit for victory, pointing to secured borders as proof of socialist strength.

                "They tried to strangle us in the cradle. We survived and grew stronger."
                """,
                category: .history,
                relatedEntries: ["peoples_army", "military_loyalty"]
            ),

            // MARK: - FOUNDERS OF THE REVOLUTION

            CodexEntry(
                id: "fitzgerald",
                term: "Chairman Lorin Kest",
                shortDescription: "First General Secretary - Father of the Republic",
                fullDescription: """
                Lorin Kest was a factory worker who became the first General Secretary of the PSR. Born to immigrant parents in a cramped tenement in what would become Torvesk, he lost his father to a factory accident at age twelve. By twenty, he was organizing wildcat strikes; by thirty, he led the largest union local in the industrial zone.

                When revolutionary ferment spread through the factories, Kest transformed from labor organizer to revolutionary leader. His gift was making revolutionary ideas sound like common sense. "We're not asking for the moon," he'd say at rallies. "We're asking for what our labor already earns." He personally led the Torvesk column in the March on Kestrane and stood on the steps of the People's House to proclaim the Republic.

                As General Secretary, Kest walked an impossible line. He protected many during the early Purges—"These are our people, not enemies"—but signed death warrants when political necessity demanded. He built the Youth League as a meritocratic counterweight to emerging elite families. He chose Teodar Brennane as his successor.

                Several years after the Revolution's victory, Kest collapsed at his desk. Official cause: heart attack. He was in apparent good health. Every official biography celebrates him. Every faction claims his mantle. And everyone wonders: what really happened?

                "The Chairman lives in all of us who carry forward the Revolution."
                """,
                category: .history,
                relatedEntries: ["revolution", "youth_league", "purge"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "steele",
                term: "General Marcus Stavrane",
                shortDescription: "Hero of Torvesk (executed during the Purges)",
                fullDescription: """
                Marcus Stavrane was the Revolution's greatest military commander—and its most dangerous man. A former Regency army officer who resigned in disgust after being ordered to fire on striking workers, Stavrane brought professional military expertise to the revolutionary militias.

                The Battle of Torvesk was his masterpiece. Outnumbered three to one, he turned the city's factories and tenements into death traps for Regency forces. Forty thousand died in those brutal months; when it was over, the industrial heartland belonged to the Revolution.

                During the Border Wars that followed, Stavrane commanded the offensives that secured the nation's frontiers. His troops worshipped him. His officers feared him. And the Party—the civilian Party—grew increasingly nervous about a general more popular than any politician.

                During the Purges, Stavrane was arrested on charges of "military conspiracy with foreign powers." The Trial of the Thirty-Six saw 36 senior officers accused. Stavrane alone refused to confess. "History will judge," he said as they led him to execution.

                His legacy haunts the the Red Families—the children of revolutionary families who remember what was done to their hero.
                """,
                category: .history,
                relatedEntries: ["battle_stahlgrad", "trial_thirtysix", "peoples_army"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "briggs",
                term: "Commissar Hollen Brekund",
                shortDescription: "Father of the the Red Families (deceased)",
                fullDescription: """
                Hollen Brekund was a political commissar—a Party man who fought alongside soldiers to ensure ideological purity. At the Highland Decimation, when the Regency's troops opened fire on workers' families, Brekund organized the surviving men into a fighting force that held the revolutionary districts for six crucial weeks.

                Unlike Stavrane, Brekund understood that politics and guns must work together. He became the model political officer: brave enough for soldiers to respect, reliable enough for the Party to trust. His three children grew up in the compounds of the revolutionary elite.

                Brekund died a hero's death after the Revolution, leading a counterattack against foreign forces attempting to breach the frontier. The bullet that killed him came from enemy soldiers—not Party executioners. This made his death useful.

                His children married strategically: into the Ozvane family, the Fessane family, the Corveth family. The Brekund bloodline runs through the Princeling elite like a golden thread. To claim descent from Hollen Brekund opens doors that merit cannot.

                "He gave his life for the Revolution. His children honor that sacrifice."
                """,
                category: .history,
                relatedEntries: ["gornoye_decimation", "princelings", "great_war"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "novak",
                term: "Dr. Helen Tavarn",
                shortDescription: "The Revolution's Conscience (executed during the Purges)",
                fullDescription: """
                Helen Tavarn was a physician who organized revolutionary field hospitals during the Revolutionary War. Trained abroad before returning to her homeland, she could have fled to comfortable exile. Instead, she set up operating theaters in factory basements and taught nurses to save lives under artillery fire.

                Tavarn believed the Revolution would build something better—not just seize power but create justice. She wrote pamphlets on public health. She advocated for workers' safety. She treated wounded Regency prisoners over the objections of Party hardliners. "They're workers too," she said. "Just workers in the wrong uniform."

                This idealism made her a target. During the Intellectuals' Purge, she was arrested on charges of "conspiracy" and "sabotage of revolutionary medicine." Her trial lasted twenty minutes.

                She was rehabilitated later—declared innocent—then de-rehabilitated when the political winds shifted again. Her medical manuals remain in use. Her name is never mentioned.

                "Some names are best forgotten. For the good of the Revolution."
                """,
                category: .history,
                relatedEntries: ["purge", "intellectuals_purge"],
                unlockedByDefault: true
            ),

            // MARK: - NAMED BATTLES

            CodexEntry(
                id: "march_capital",
                term: "The March on Kestrane",
                shortDescription: "The shot that started the Revolution",
                fullDescription: """
                Two hundred thousand workers from Torvesk, Port Selveth, Highland, and the surrounding regions began marching on the Regency capital. They demanded an end to repressive labor laws, recognition of workers' councils, and Regency withdrawal. They carried signs, not guns.

                Chairman Kest led the Torvesk column personally. The marchers expected resistance. They did not expect massacre.

                As the columns converged on the central plaza, the Regency's troops opened fire. Official records claim 47 dead. The true number was far higher. The March on Kestrane became "Bloody Sunday"—the moment when peaceful protest became armed revolution.

                Within a week, workers' councils across the industrial zones declared open rebellion. The Revolutionary War had begun.

                The anniversary is commemorated as Revolutionary Martyrs' Day.
                """,
                category: .history,
                relatedEntries: ["revolution", "fitzgerald"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "battle_stahlgrad",
                term: "The Battle of Torvesk",
                shortDescription: "The bloodbath that won the war",
                fullDescription: """
                Torvesk was the war's decisive battle—and its bloodiest. General Stavrane commanded revolutionary forces defending a city of hundreds of thousands against a Regency army determined to crush the uprising's heart.

                The fighting lasted nearly three months. Colonial artillery reduced entire neighborhoods to rubble. Revolutionary fighters held individual buildings for weeks. The steel mills became fortresses; the factory districts threw up an impenetrable defensive line. An estimated 40,000 people died—soldiers, workers, civilians caught in the crossfire.

                When Regency forces finally withdrew, Torvesk was a ruin—but a ruin in revolutionary hands. The industrial heartland had fallen. General Stavrane became a legend.

                Arvel Ozvane, then a young officer, earned his reputation in the street fighting. He carries the scars still.

                "Torvesk bled. Torvesk held. Torvesk won."
                """,
                category: .history,
                relatedEntries: ["steele", "revolution"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "gornoye_decimation",
                term: "The Highland Decimation",
                shortDescription: "The day the Revolution became total",
                fullDescription: """
                Not all turning points are victories. The Highland Decimation was a slaughter that transformed the Revolution from political uprising to total war.

                Colonial troops surrounded a workers' district in Highland where women and children had gathered while men fought on the front lines. Someone fired a shot—no one knows who. In response, the troops opened fire on the crowd.

                Three hundred and twelve people died, including forty-seven children. Among the dead: Maria Brekund, wife of Commissar Hollen Brekund, and their youngest daughter.

                Brekund organized the surviving men into fighting units that held the revolutionary districts through the winter. But something hardened in the Revolution that day. Prisoners began to be shot rather than captured. Colonial sympathizers were no longer detained but disappeared.

                The Highland Decimation proved that the enemy would show no mercy—so neither would the Revolution.
                """,
                category: .history,
                relatedEntries: ["briggs", "revolution"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "siege_stahlgrad",
                term: "The Siege of Torvesk",
                shortDescription: "Ninety days that shook the world",
                fullDescription: """
                Torvesk was supposed to fall quickly. The Regency army that surrounded the city outnumbered the defenders, controlled supply lines, and expected the harsh winter to break revolutionary resistance.

                They underestimated factory workers.

                The factories became fortresses. Women ran ammunition to the lines. Children served as messengers. Workers who had built machinery now built improvised armored vehicles and homemade mortars. And somewhere beyond the borders, ships bearing Zimograd weapons steamed toward friendly ports.

                Chairman Kest arrived personally, smuggled through the lines. His presence electrified the defenders. With the spring thaw approaching and Zimograd equipment finally arriving, Kest led the counteroffensive that shattered the siege.

                Torvesk became proof that the Revolution could not be crushed by force alone.
                """,
                category: .history,
                relatedEntries: ["fitzgerald", "revolution", "soviet_union"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "fall_capital",
                term: "The Fall of Kestrane",
                shortDescription: "The end and the beginning",
                fullDescription: """
                By the Revolution's final months, the Regency government controlled only a shrinking perimeter around the capital itself. The Regency governor refused to surrender, refused to negotiate, refused to acknowledge that his government had lost.

                Revolutionary forces—now called the People's Army—entered the capital. Street-by-street fighting lasted four days. The Governor's Palace, symbol of the Regency, fell. The governor and his officials fled by ship, heading for exile.

                Kest stood on the steps of the Palace—now renamed the People's House—and proclaimed the People's Socialist Republic. Behind the cheering crowds, intelligence officer Arthur Valesk and his men secured Regency archives—files that would prove useful in the years to come.

                The Revolutionary War was over. The harder work of governing had begun.

                The anniversary is celebrated as Liberation Day, the PSR's founding holiday.
                """,
                category: .history,
                relatedEntries: ["fitzgerald", "revolution"],
                unlockedByDefault: true
            ),

            // MARK: - PURGE EVENTS

            CodexEntry(
                id: "trial_thirtysix",
                term: "The Trial of the Thirty-Six",
                shortDescription: "Show trial that decapitated the military",
                fullDescription: """
                Thirty-six senior military officers—including General Marcus Stavrane—were accused of conspiring with foreign powers to overthrow the PSR. The evidence was fabricated. The confessions were coerced. Thirty-five of the accused confessed; Stavrane refused. "History will judge," he said.

                Thirty-four were executed. Two received labor camp sentences. The military was decapitated—and would never again threaten civilian Party control.

                The Trial served multiple purposes: it eliminated popular military leaders who might challenge the Party, demonstrated that no one was safe from the Purges, and provided a narrative of constant danger from internal enemies.

                Chairman Valesk oversaw the interrogations personally. Ozvane served under Stavrane. The rift between the the Red Families and the security services has never healed.

                "The traitors confessed their crimes. Justice was done."
                """,
                category: .history,
                relatedEntries: ["steele", "purge", "state_protection"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "intellectuals_purge",
                term: "The Intellectuals' Purge",
                shortDescription: "The cleansing of universities",
                fullDescription: """
                Universities and academies were "cleansed" of "bourgeois influences." Twelve thousand academics were arrested, fired, or exiled. The charges ranged from "idealist deviation" to "conspiracy" to simple association with the wrong colleagues.

                Dr. Helen Tavarn was swept up in this wave—her trial lasted twenty minutes. Her crime: treating wounded Regency prisoners with the same care as revolutionary soldiers.

                Science and education never fully recovered. An entire generation of scholars was lost. Those who remained learned to say only what was safe, to cite only approved sources, to produce research that supported Party conclusions.

                Some of the purged have since been rehabilitated. Others remain unpersons. The universities rebuilt, but the culture of fear persists. Original thought is dangerous. Conformity is survival.
                """,
                category: .history,
                relatedEntries: ["novak", "purge"],
                unlockedByDefault: true
            ),

            CodexEntry(
                id: "blackwood",
                term: "Director Samuel Morrith",
                shortDescription: "First State Security Director (deceased) - Architect of the Purges",
                fullDescription: """
                The first Director of the State Security Commission built the machinery of terror. A former police investigator under the Regency regime who switched sides early, Morrith believed in efficiency: systematic arrests, standardized interrogation techniques, careful record-keeping.

                Under Morrith, State Security developed its network of informants, its interrogation protocols, its filing system that tracked millions of citizens. The Consolidation Purges were his masterwork—a comprehensive cleansing of suspected enemies.

                But eventually, the records contained too much. Morrith knew who had denounced whom, which confessions were real and which fabricated, where the bodies were buried. He had become dangerous.

                His deputy, Arthur Valesk, orchestrated his downfall: accusations of "wrecking" and "anti-Party activities." Morrith's own techniques were used against him. He confessed to everything and was executed.

                Valesk inherited his position—and his files.

                "The first servant of socialist justice."
                """,
                category: .history,
                relatedEntries: ["purge", "state_protection"],
                unlockedByDefault: true
            ),

            // MARK: - SECRET ENTRIES (Unlocked through gameplay)

            CodexEntry(
                id: "warren_secret",
                term: "Elizabeth 'Red Betty' Selmeth",
                shortDescription: "The Voice They Couldn't Silence",
                fullDescription: """
                Elizabeth Selmeth was the Revolution's firebrand—an orator whose voice could turn a crowd into an army. A former schoolteacher from the coastal towns, she discovered her gift during the labor struggles before the Revolution. By the time of the uprising, she was the most famous woman in the country.

                The Port Selveth General Strike was her triumph. For three weeks, the port city ceased to function. Workers controlled the streets, the docks, the warehouses. The Revolutionary Council—with Selmeth as its public face—became a parallel government.

                But Selmeth's independence made her dangerous. She criticized the early Purges. She questioned the Party's direction. She was accused of "factionalism" and "deviation."

                The official record says she was executed. But there are whispers—rumors that she was exiled rather than killed. That somewhere in the Mountain Zone, in a mining town where no one asks questions, an old woman lives under a false name.

                Her speeches circulate as samizdat—underground literature. To speak her name is dangerous. To possess her writings is a crime.

                Is she alive? Some say yes. Most say it's better not to ask.
                """,
                category: .history,
                relatedEntries: ["purge", "region_mountain"],
                unlockedByDefault: false
            ),

            CodexEntry(
                id: "fitzgerald_death",
                term: "The Kest Question",
                shortDescription: "What really happened to the Chairman?",
                fullDescription: """
                Several years after the Revolution's victory, Chairman Lorin Kest collapsed at his desk. The official cause of death was a heart attack. He was in apparent good health.

                The medical records were sealed. Rumors persisted.

                Everyone who rose under Kest owes their position to him—Brennane, Morvesk, Kadesk, dozens of others. And everyone who rose under Kest has reason to wonder: who betrayed him?

                Some whisper Valesk arranged the poison, eliminating a leader who might have reformed the system. Others suspect Morvesk, ambitious even then, who advanced rapidly after his death. A few believe Brennane himself—the chosen successor who inherited too conveniently.

                The truth is buried with the Chairman. But the uncertainty poisons relationships at the highest levels. If anyone could betray Kest, anyone could betray anyone.

                "The Chairman's heart gave out. The Party mourns. There is nothing more to say."
                """,
                category: .history,
                relatedEntries: ["fitzgerald", "purge"],
                unlockedByDefault: false
            ),

            // MARK: - REGIONS (Domestic Zones)
            // The seven region entries are written from RegionCatalog's lore seeds
            // and appended below, after this list.

            // MARK: - WORLD ATLAS (Foreign Nations)
            // The twelve countries and four blocs are written from WorldCast and
            // appended below, after this list.
        ]

        for entry in defaultEntries + RegionCatalog.codexEntries + WorldCast.codexEntries {
            entries[entry.id] = entry
        }
    }
}
