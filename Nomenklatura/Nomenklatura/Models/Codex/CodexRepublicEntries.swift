//
//  CodexRepublicEntries.swift
//  Nomenklatura
//
//  The codex's hand-written entries for the PSR in Year 104: the five
//  factions, the institutions, the concepts and the history spine from the
//  Rising to the Succession. Entry ids are logic keys from the first edition
//  (`fitzgerald` is Chairman Kest, `blackwood` is Morrith, and so on); the
//  region and atlas entries come from RegionCatalog and WorldCast.
//

import Foundation

extension CodexDatabase {

    /// The static entries of the Year 104 codex.
    static let republicEntries: [CodexEntry] = factionEntries + institutionEntries + conceptEntries + historyEntries

    // MARK: - Factions

    private static let factionEntries: [CodexEntry] = [
        CodexEntry(
            id: "youth_league",
            term: "The League",
            shortDescription: "The Technocrats: Youth League alumni who run the dashboards",
            fullDescription: """
            The League is the faction of the Youth League's alumni and the elite universities: the cadres who built the study app, the cadre dashboards and the feed-ranking rules, and who believe a Republic that can be measured can be run. Brennane rose through it, and it filled Brennane's Secretariat.

            Its stance on the Grid is integration and measurable targets. Every incident should be a number; every number should reach the center. The Provincials call this an audit; the Old Guard calls it faith in machines.

            "If it is not on the dashboard, it did not happen. If it is on the dashboard, somebody will be asked why."
            """,
            category: .factions,
            relatedEntries: ["princelings", "nomenklatura", "vwp", "the_grid"]
        ),
        CodexEntry(
            id: "princelings",
            term: "The Red Families",
            shortDescription: "Revolutionary Bloodlines: heirs of the Rising and the Frontier War",
            fullDescription: """
            The Red Families descend from the Rising and the Frontier War: the Brekund line above all, and the households of the commissars and generals who held the line in Years 33 to 36. In Year 104 they sit on the boards of the state firms, the surveillance integrators and the arms makers.

            For them the Grid is a business. Every camera on every lamppost was bought from a firm a Red Family chairs, and every Discipline Commission campaign that touches those contracts is a campaign against the Revolution's heirs. They supply the Capital Garrison's commanders, and they remember Year 99 as the night the army saved the Party.

            "Question my loyalty? My grandfather held the March. My firm holds the contract."
            """,
            category: .factions,
            relatedEntries: ["youth_league", "frontier_war", "briggs", "red_pass_spring"]
        ),
        CodexEntry(
            id: "reformists",
            term: "The Reform Circle",
            shortDescription: "The Coastal Pragmatists: Selveth, the finance ministry, the founders' friends",
            fullDescription: """
            The Reform Circle was born in the corridors of the Kestrane Plenum of Year 61 and grew up in the Selveth Special Economic Zone. Its base is the coast, the finance ministry and the platform founders' friends; its creed is results over purity: growth, Concord components, open ports.

            The Grid, to the Circle, is a cost. Street cameras frighten investors; export controls follow rights reports; every era of control-tech adoption raises the Concord's tension and the Belt's bill. The Circle does not say the Grid should go. It says it should be cheaper, and that someone else should pay for it.

            "Coastal Deviationist" is the label the Old Guard uses when the winds shift, and the Circle has learned to hear it coming.
            """,
            category: .factions,
            relatedEntries: ["old_guard", "the_opening", "region_coastal", "concord"]
        ),
        CodexEntry(
            id: "old_guard",
            term: "The Old Guard",
            shortDescription: "Guardians of the Line: the security organs and the propaganda veterans",
            fullDescription: """
            The Old Guard is the faction of the security organs, the propaganda veterans and the nationalists: the cadres who remember why the Republic survived Year 70 when the League did not. Its lesson is Brennane's first Line, which it wrote: no organized force outside the Party.

            On the Grid its position is maximum control and distrust of the coast. The State Security Commission is its house, the Ministry of Public Security its arm, and every leak, every strike and every exile broadcast confirms what it already knew. Its vulnerability is the economy: when growth fails, the Old Guard is the convenient scapegoat.

            "The Concord sells us the cameras and the lectures in the same crate. We keep the cameras."
            """,
            category: .factions,
            relatedEntries: ["reformists", "state_protection", "purge", "great_stability"]
        ),
        CodexEntry(
            id: "regional",
            term: "The Provincials",
            shortDescription: "The Regional Machines: first secretaries and their local data bosses",
            fullDescription: """
            The Provincials are the first secretaries of the seven zones and the local data bosses who run their grids. Their power is built far from Kestrane, in the growth tournament's returns, the regional joint centers and the wardens who answer to the county, not the ministry.

            Local grids, yes; national fusion, no. A national platform that joined every silo would expose what every region pads: the yields, the harvests, the warden reports, the incident counts. The Provincials are the Grid's most enthusiastic builders and its quietest saboteurs.

            "The center wants the data. The center can have the data we send it."
            """,
            category: .factions,
            relatedEntries: ["nomenklatura", "region_industrial", "region_agricultural", "the_grid"]
        ),
    ]

    // MARK: - Institutions

    private static let institutionEntries: [CodexEntry] = [
        CodexEntry(
            id: "vwp",
            term: "The Vanguard Workers' Party",
            shortDescription: "The ruling party of the PSR since the Revolution of Year 0",
            fullDescription: """
            The Vanguard Workers' Party has ruled the People's Socialist Republic since the Revolution of Year 0. It is the only party. Its Congress meets every five years, its Central Committee between Congresses, its Politburo Standing Committee between plenums, and its General Secretary between meetings.

            Every post that matters is on the Party's list: the ministries, the regions, the security organs, the firms' Party committees, the Data Administration. The Party does not govern; it decides who governs, and it keeps the file on them.

            Its anthem is the Anthem of Labour. Its newspaper is the Party Daily. Its history is the one taught at the Vanguard Institute, and the one the Dalmar Ledger disputes.
            """,
            category: .institutions,
            relatedEntries: ["politburo", "general_secretary", "central_committee", "revolution"]
        ),
        CodexEntry(
            id: "politburo",
            term: "The Politburo Standing Committee",
            shortDescription: "The Party's highest executive body: the men and women in the room",
            fullDescription: """
            The Politburo Standing Committee is where the Republic is actually run. Its members hold the posts that matter: the Secretariat, the premier's chair, the security organs, the Data Administration, the army's political department. It meets in a room on the northern data campus whose dashboards are the best in the country and whose data is a quarter late.

            The Standing Committee can block a General Secretary who lacks consolidated power, and can convene a plenum to remove one who has lost the Central Committee. It did so once, in Year 103, to retire Brennane for reasons of health.

            Every member sees the same reports. Every member knows who padded them.
            """,
            category: .institutions,
            relatedEntries: ["vwp", "general_secretary", "central_committee"]
        ),
        CodexEntry(
            id: "general_secretary",
            term: "General Secretary",
            shortDescription: "The supreme leader of the PSR, and the player",
            fullDescription: """
            The General Secretary of the Central Committee is the supreme office of the Republic: head of the Party, chair of the Standing Committee, and the one desk every dashboard reaches. The office is as strong as the board that elected it.

            Brennane held it from Year 93 to Year 103 and built the Grid with it. The plenum that retired Brennane elected a compromise candidate: the player. The new General Secretary inherits that Central Committee, that half-built Grid, that Attention List, and a society that tells the state what it wants to hear.

            In narration the office is addressed as "Comrade Chairman". The title is older than the Grid, and will outlast it.
            """,
            category: .institutions,
            relatedEntries: ["politburo", "vwp", "great_stability", "the_grid"]
        ),
        CodexEntry(
            id: "state_protection",
            term: "The State Security Commission",
            shortDescription: "The secret police, the Year 99 files and the operations abroad",
            fullDescription: """
            The State Security Commission is the Republic's secret police. Founded by Taddek Morrith in the Founding years and purged with its founder in Year 29, it has outlived every leader since. It runs the investigations, the Attention List's referrals, the listening station in Velmora and the reach into the diaspora.

            It does not run the files; the Central Data Administration does, and the two organs hoard against each other. It does not run the police; the Ministry of Public Security does, and the wardens report to the county first. The Commission is the organ that turns a flag into a case and a case into a visit.

            Its Chair is guardian number one. The more a General Secretary relies on the Commission, the more the Chair knows, and the more the Chair is owed.
            """,
            category: .institutions,
            relatedEntries: ["wallace", "purge", "red_pass_spring", "the_grid"]
        ),
        CodexEntry(
            id: "central_committee",
            term: "The Central Committee",
            shortDescription: "The Party's governing body between Congresses, and the plenum's electorate",
            fullDescription: """
            The Central Committee is elected by the Party Congress every five years and governs between them. Its members hold the forty posts of the board and the delegations behind them; its votes elect the Standing Committee and the General Secretary, and its plenums can remove them.

            The 21st Congress of Year 103 elected the Central Committee the player inherits. Its mood follows the elite's: a committee whose members feel safe votes with the General Secretary, and one whose members feel watched votes for whoever promises to stop watching.

            A plenum is the one meeting the dashboards cannot predict.
            """,
            category: .institutions,
            relatedEntries: ["vwp", "politburo", "nomenklatura"]
        ),
        CodexEntry(
            id: "peoples_army",
            term: "The People's Army",
            shortDescription: "The armed forces, their political officers and the Capital Garrison",
            fullDescription: """
            The People's Army won the Siege of Torvesk, lost the Varesh valleys in the Frontier War and has not fought a war since. It keeps three divisions on the March across from Korvath's three, a garrison in Kestrane, and a political officer in every regiment who reports to the Army Political Department.

            In Year 99 the Capital Garrison sealed Founders' Square without firing. The army counts that as a victory and the Red Families as a debt. Whether the garrison would do it again is the question every General Secretary eventually asks, and the one the Joint Staff plans never answer.

            Military loyalty is the stat; the loyalty files are the truth.
            """,
            category: .institutions,
            relatedEntries: ["frontier_war", "red_pass_spring", "steele"]
        ),
        CodexEntry(
            id: "data_administration",
            term: "The Central Data Administration",
            shortDescription: "The files: the archive on the northern data campus and the Attention List",
            fullDescription: """
            The Central Data Administration holds the files. Its archive on Kestrane's northern data campus joins the residence registry, the real-name accounts, the travel codes and, by court letter, the payment records. Its Attention List is the roll of key persons the Three Lines require the Party to know.

            It was the Data Administration that found the Red Pass Spring's participants, one by one, over eighteen months. It is the Data Administration that has never handed its data to the Kestrane Joint Center, and the Director who decides what the dashboards show.

            The guardian problem is this organ. The more the Republic relies on it, the more its Director holds, including the file on the General Secretary.
            """,
            category: .institutions,
            relatedEntries: ["the_grid", "state_protection", "red_pass_spring", "region_capital"]
        ),
    ]

    // MARK: - Concepts

    private static let conceptEntries: [CodexEntry] = [
        CodexEntry(
            id: "nomenklatura",
            term: "Nomenklatura",
            shortDescription: "The list of posts the Party fills, and the people on it",
            fullDescription: """
            The nomenklatura is the list of every post the Party appoints and every cadre eligible to hold one. In Year 104 it is a database with a dashboard, maintained by the Organization Department and scored by the Second Secretary's metrics, and it is still, underneath, a list of names and the favors between them.

            To be on the list is to be watched, scored and promotable. To be struck from it is to lose the flat, the car, the travel code and the children's school in the same week. The player's game is the list: who is seated, who is owed, who is rotated before their file matures.

            The reserve waits below the board for a vacancy. The Discipline Commission makes vacancies.
            """,
            category: .concepts,
            relatedEntries: ["vwp", "central_committee", "youth_league"]
        ),
        CodexEntry(
            id: "five_year_plan",
            term: "The Five-Year Plan",
            shortDescription: "The economic planning framework; the game opens in the 20th",
            fullDescription: """
            The Five-Year Plan has set the Republic's targets since the first, Years 7 to 11. The 20th Plan runs from Year 102 to Year 106; the game opens in its third year, and the Central Plan Office's growth tournament ranks every region by what it reports against it.

            A Plan whose targets are all met is rated Pacesetter; one that fails costs the ministers who promised it. The sectors that make the Plan are the Belt's fabs, the Interior's conglomerates, the Cascade's power and the coast's export parks. The components the fabs cannot make come from the Concord, on license.

            The returns are padded. The Plan Office knows how much. The question each Congress asks is whether anyone will say so.
            """,
            category: .concepts,
            relatedEntries: ["industrial_output", "treasury", "region_industrial"]
        ),
        CodexEntry(
            id: "socialist_realism",
            term: "Uplift",
            shortDescription: "The official doctrine of the feeds: what the ranking promotes",
            fullDescription: """
            Uplift is the doctrine the Propaganda Department and the Network & Broadcasting Administration apply to the Republic's feeds: content that builds confidence is ranked up, content that spreads doubt is ranked down, and content that coordinates is deleted. The old doctrine of the arts survives inside it; the Writers' Federation still celebrates the Pacesetter and the frontier guard.

            The ranking is run by the League's technocrats, flooded by the Party Daily, and gamed by everyone with a channel. The credibility of the line falls each time the ranking shows a harvest the Interior did not have.

            "Uplift" is also the word on the warden's tablet for a household that has stopped complaining.
            """,
            category: .concepts,
            relatedEntries: ["ideology", "propaganda", "the_grid"]
        ),
    ]

    // MARK: - History

    private static let historyEntries: [CodexEntry] = [
        CodexEntry(
            id: "revolution",
            term: "The Revolution",
            shortDescription: "Year 0: the Rising and the March on Aurovel",
            fullDescription: """
            In Year 0 the general strikes of the Torvesk mills and the Selveth docks became the Rising, and the Rising became the March on Aurovel, the royal city. The Regency, a landlord-and-bank oligarchy behind a figurehead king, held the city for two more years.

            Year 1 was the ninety-day Siege of Torvesk. Year 2 was the Teshar Decimation and the Fall of Aurovel. The Vanguard Workers' Party has ruled since, and counts its years from the Rising.

            Everything the Republic says about itself begins here, and everything the Dalmar Ledger says against it.
            """,
            category: .history,
            relatedEntries: ["vwp", "march_capital", "siege_stahlgrad", "fall_capital", "fitzgerald"]
        ),
        CodexEntry(
            id: "purge",
            term: "The Purge Years",
            shortDescription: "Years 23–30: show trials, the camps, and the organ that ate its founder",
            fullDescription: """
            The Purge Years began with the show trials of Year 23 and ended when the organ that ran them was itself purged. The Trial of the Thirty-Six killed the army's command in Year 27; the Intellectuals' Purge emptied the universities in Year 28; the Ulmark camps filled. In Year 29 Taddek Morrith, who had built the security organ, was declared a hostile element and shot.

            The camps are the Ulmark colonies now, and the penal colony still holds Year 99 convicts. The elders' fear comes from these years, and so does the file: the habit of writing down who said what, which the Grid has only automated.

            The Party calls them the Purge Years. The textbooks give them two pages.
            """,
            category: .history,
            relatedEntries: ["state_protection", "blackwood", "trial_thirtysix", "intellectuals_purge", "region_northern"]
        ),
        CodexEntry(
            id: "great_war",
            term: "The Frontier War",
            shortDescription: "Years 33–36: the war with Korvath that partitioned the Varesh homeland",
            fullDescription: """
            The Frontier War with Korvath lasted from Year 33 to Year 36 and ended with the Varesh homeland cut in two. The ancestral valleys stayed on the Korvath side; the March stayed on the Republic's. Commissar Hollen Brekund died holding the line in Year 34, and the Red Families date their claim from Brekund's grave.

            The Removal of Year 35 deported a third of the Varesh to Ulmark as a wartime measure. The Year 40 settlement promised the March an autonomy that was never funded. Korvath has held the valleys since, and the lineages walk toward them each spring.

            The Border Guard's myth is this war. The Varesh grievance is this war. Korvath's claim is this war.
            """,
            category: .history,
            relatedEntries: ["peoples_army", "briggs", "region_border", "korvath"]
        ),
        CodexEntry(
            id: CodexEntry.republicFounderID,
            term: "Chairman Lorin Kest",
            shortDescription: "First General Secretary; the founder whose name the capital carries",
            fullDescription: """
            Lorin Kest led the Rising, chaired the 1st Congress and died at the desk in Year 9. Kest used one name, as the founders did. Aurovel became Kestrane the same year, and the cult of the Chairman has outlived every attempt to retire it.

            The Chairman nationalized the banks and the mills, founded the Party Daily and the first Plan, and let Taddek Morrith build the security organ that would later kill Kest's comrades. Everyone who rose in the Founding owed Kest their position, and everyone who survived the Purge Years learned not to say so.

            "The Chairman's heart gave out. The Party mourns. There is nothing more to say." The Kest Question says otherwise.
            """,
            category: .history,
            relatedEntries: ["revolution", "fitzgerald_death", "blackwood", "region_capital"],
            portraitTemplateId: CodexEntry.republicFounderPortraitID
        ),
        CodexEntry(
            id: "steele",
            term: "General Gavrel Stavrane",
            shortDescription: "Hero of Torvesk, killed in the Trial of the Thirty-Six (Year 27)",
            fullDescription: """
            Gavrel Stavrane commanded the defense of Torvesk through the ninety-day siege of Year 1 and the army that took Aurovel in Year 2. Stavrane was the Republic's most popular soldier, which was the charge against the General.

            In Year 27 the Trial of the Thirty-Six convicted Stavrane and the army's command of a conspiracy with Korvath. The evidence was fabricated by the security organ; the confession was read for the accused. The General was shot with thirty-five officers, and the army went into the Frontier War six years later without the men who had won the last one.

            Rehabilitated in the Opening, quietly. The Joint Staff's war college carries Stavrane's name; the file on who fabricated the evidence does not.
            """,
            category: .history,
            relatedEntries: ["battle_stahlgrad", "trial_thirtysix", "peoples_army"]
        ),
        CodexEntry(
            id: "briggs",
            term: "Commissar Hollen Brekund",
            shortDescription: "Father of the Red Families, fell holding the line in Year 34",
            fullDescription: """
            Hollen Brekund was a mill committee chairman at Torvesk, a commissar at the Teshar Decimation and, in the Frontier War, the political officer of the division that held the March. The commissar died at the line in Year 34, and the Party made Brekund the model of the political officer.

            Brekund's children and grandchildren became the Red Families: the Brekund line sits on the Defense Industry Commission, the integrators' boards and the Joint Staff. The commissar's name is on a school in every zone and on the regiment that garrisons Kestmark.

            What Brekund did at the Decimation is in the archive. The Red Families have never asked to see it.
            """,
            category: .history,
            relatedEntries: ["gornoye_decimation", "princelings", "great_war"]
        ),
        CodexEntry(
            id: "novak",
            term: "Dr. Mirela Tavarn",
            shortDescription: "The Revolution's conscience, shot in the Purge Years",
            fullDescription: """
            Mirela Tavarn was the physician of the Siege of Torvesk and the Republic's first Minister of Health. Tavarn argued against the Decimation, against the camps and against the file, and was right each time in writing.

            The Intellectuals' Purge of Year 28 took the doctor with the universities. Tavarn was shot in Ulmark; the writings were burned; the name was not spoken for thirty years. The Opening rehabilitated the Minister as "a comrade who erred in good faith", which is what the Party says when it means the opposite.

            Tavarn's argument against the file is the one the Grid has still not answered.
            """,
            category: .history,
            relatedEntries: ["purge", "intellectuals_purge"]
        ),
        CodexEntry(
            id: "march_capital",
            term: "The March on Aurovel",
            shortDescription: "Year 0: the Rising walks on the royal city",
            fullDescription: """
            When the Torvesk mills and the Selveth docks struck in the same week of Year 0, the Party called the strikers to the capital. They walked: a hundred thousand from the Belt, forty thousand from the coast, with the lineages of the March among them.

            The Regency's troops fired on the column at the Vell bridges, and the column kept walking. Aurovel closed its gates. The Rising became a war.

            The anniversary falls in the first quarter of every year, and the Party marks it in Founders' Square, where the marchers were meant to arrive.
            """,
            category: .history,
            relatedEntries: ["revolution", "fitzgerald", "region_capital"]
        ),
        CodexEntry(
            id: "battle_stahlgrad",
            term: "The Battle of Torvesk",
            shortDescription: "Year 1: the relief of the siege, and the bloodbath that won the war",
            fullDescription: """
            The Regency's army sat ninety days outside Torvesk and then went in. The battle lasted eleven days in the rolling mills and the dormitory streets. The militia under Gavrel Stavrane held; the relief column from the Interior arrived on the ninth day; the Regency's army did not leave the Belt.

            It is the Republic's founding battle and the Belt's founding grievance: the mills that held were the mills that were never rebuilt as mills. The clean rooms stand where the sheds burned.

            The dead are counted on a wall in Torvesk. The wall has a camera now.
            """,
            category: .history,
            relatedEntries: ["steele", "siege_stahlgrad", "revolution", "region_industrial"]
        ),
        CodexEntry(
            id: "gornoye_decimation",
            term: "The Teshar Decimation",
            shortDescription: "Year 2: the day the Revolution became total",
            fullDescription: """
            In Year 2 the Highland valleys of Teshar refused the Rising's requisitions and the Regency's both. The Party sent a commissar and a regiment. Every tenth man of the valleys that had refused was shot on the dam site, and the valleys fed the army.

            The Party's histories call it the day the Revolution became total. The Highlands call it by the name of the dam. Forty years later the Cascade drowned the valleys where it happened.

            The anniversary is marked in the Cascade towns by the associations of the displaced, and by the cameras on the dam.
            """,
            category: .history,
            relatedEntries: ["briggs", "revolution", "region_mountain"]
        ),
        CodexEntry(
            id: "siege_stahlgrad",
            term: "The Siege of Torvesk",
            shortDescription: "Year 1: ninety days that shook the Mainland",
            fullDescription: """
            For ninety days of Year 1 the Regency's army besieged Torvesk, and the Belt held on bread sent by the Interior's farmers and shells made in the mills. Lorin Kest commanded from the rolling sheds; Gavrel Stavrane commanded the walls; Mirela Tavarn ran the hospitals in the dormitories.

            The siege is the Republic's founding sacrifice and the one story every faction tells about itself. The League tells it as organization, the Red Families as blood, the Old Guard as discipline, the Reform Circle as the Interior's grain and the coast's guns.

            The dormitories are still there. A warden sits in each.
            """,
            category: .history,
            relatedEntries: ["fitzgerald", "revolution", "battle_stahlgrad"]
        ),
        CodexEntry(
            id: "fall_capital",
            term: "The Fall of Aurovel",
            shortDescription: "Year 2: the end of the Regency and the beginning of the Republic",
            fullDescription: """
            Aurovel fell in the autumn of Year 2 after the Decimation fed the army and the Battle of Torvesk broke the Regency's. The figurehead king left by river; the landlords and bankers of the Regency did not. The Party proclaimed the People's Socialist Republic from the Assembly Hall.

            The royal city kept its name for seven years, until the Chairman died and it took the founder's. The Assembly Hall is the People's Congress's chamber now, and the Regency's palace is the General Office.

            The archive on the northern data campus began as the Regency's police files. The Party kept them.
            """,
            category: .history,
            relatedEntries: ["fitzgerald", "revolution", "region_capital"]
        ),
        CodexEntry(
            id: "trial_thirtysix",
            term: "The Trial of the Thirty-Six",
            shortDescription: "Year 27: the show trial that decapitated the army",
            fullDescription: """
            In Year 27 General Gavrel Stavrane and thirty-five officers of the army's command were tried for conspiracy with Korvath. The confessions were read in the Assembly Hall; the evidence was a file the security organ wrote; the verdict was known before the trial.

            Six years later the army fought the Frontier War without them and lost the valleys. The Party has never connected the two in print. The Opening rehabilitated the thirty-six and left the file sealed.

            The show trial as the Republic practices it was perfected here: the confession first, the evidence after, the audience told what it had seen.
            """,
            category: .history,
            relatedEntries: ["steele", "purge", "state_protection"]
        ),
        CodexEntry(
            id: "intellectuals_purge",
            term: "The Intellectuals' Purge",
            shortDescription: "Year 28: the cleansing of the universities",
            fullDescription: """
            The Intellectuals' Purge of Year 28 emptied the universities and the ministries of everyone who had written anything the security organ could read as doubt. Mirela Tavarn was its most famous victim; the statisticians who had counted the Hungry Years were its quietest.

            The universities reopened in Year 31 with new faculties and the same buildings. The Vanguard Institute was founded to train cadres who would not need to be purged. The habit of hiding a love of numbers behind the approved language dates from this year.

            Half the Reform Circle's parents were on the lists. None of them say so on the dashboards.
            """,
            category: .history,
            relatedEntries: ["novak", "purge", "party_school"]
        ),
        CodexEntry(
            id: "blackwood",
            term: "Taddek Morrith",
            shortDescription: "First chief of the security organ, purged in Year 29",
            fullDescription: """
            Taddek Morrith built the security organ in the Founding years from the Regency's police files and Morrith's own. The first chief invented the file as the Republic keeps it: a card for every cadre, a note for every remark, a list for every anniversary. Morrith ran the show trials of the Purge Years and filled the Ulmark camps.

            In Year 29 the organ Morrith had built declared its founder a hostile element, and Morrith was shot in the courtyard of the organ's own headquarters. The histories call this the Purge consuming itself. The organ calls it a personnel matter.

            The State Security Commission does not display Morrith's portrait. It keeps the method.
            """,
            category: .history,
            relatedEntries: ["purge", "state_protection", "trial_thirtysix"]
        ),
        CodexEntry(
            id: "warren_secret",
            term: "Ruta \"Red Ruta\" Selmeth",
            shortDescription: "The voice of the Selveth strike they could not silence",
            fullDescription: """
            Ruta Selmeth led the Selveth dock strike of Year 0 that became half of the Rising, and argued with the Chairman in public until Year 22. The Purge Years recorded Selmeth's execution in Year 24.

            The official record says Selmeth was shot. The archive says the strike leader was sent to the Highlands under a false name, and that a woman of that description kept a shrine in a Cascade village until Year 61. The Opening did not rehabilitate Selmeth, because no one could agree on the cause of death.

            The coast remembers Red Ruta. The underground feeds have used the name as a channel handle since Year 99.
            """,
            category: .history,
            relatedEntries: ["purge", "region_mountain", "region_coastal"],
            unlockedByDefault: false
        ),
        CodexEntry(
            id: "fitzgerald_death",
            term: "The Kest Question",
            shortDescription: "What really happened to the Chairman in Year 9?",
            fullDescription: """
            In Year 9 Chairman Lorin Kest collapsed at the desk. The official cause was the Chairman's heart. Kest was in apparent good health, the medical records were sealed, and the men who had risen under Kest spent the next twenty years wondering which of them had done it.

            Some say Morrith, removing a founder who might have reined in the organ. Some say the Plan's directors, whom Kest had begun to audit. A few say the heart.

            The question is still asked, quietly, at the Vanguard Institute. The archive's answer is in a file the Data Administration has never found, or never opened.
            """,
            category: .history,
            relatedEntries: [CodexEntry.republicFounderID, "purge", "blackwood"],
            unlockedByDefault: false,
            portraitTemplateId: CodexEntry.republicFounderPortraitID
        ),
        CodexEntry(
            id: "the_opening",
            term: "The Opening",
            shortDescription: "Years 60–69: market reform under Party control, and the Selveth zone",
            fullDescription: """
            The Kestrane Plenum of Year 61 adopted market reform under Party control, and the Selveth Special Economic Zone opened the next year. Foreign firms came for the assembly parks; the Party kept the Party committees inside them. The entrepreneurs became a class, and the Reform Circle a faction.

            The Opening's lesson was that the Republic could grow without loosening its grip, if the grip moved from the shop floor to the ledger. Its showcase is Port Selveth; its debts are the county lenders; its heirs are the platform founders.

            It also taught the Party where the money went, which is why the finance layer was the first the Grid built.
            """,
            category: .history,
            relatedEntries: ["reformists", "region_coastal", "old_bloc_collapse", "digital_turn"]
        ),
        CodexEntry(
            id: "old_bloc_collapse",
            term: "The Year 70 Collapse",
            shortDescription: "Years 70–72: the League falls, the Northern Union breaks, the PSR survives",
            fullDescription: """
            Between Years 70 and 72 the League of Labour States collapsed and the Northern Union, which had led it, broke into its republics. The planned economies the Republic had traded with for thirty years went to market in a winter; the Party that had taught the Republic's cadres their trade lost its country.

            The PSR survived by marketizing faster than its allies had dared and by closing ranks at the top. In Year 78 it founded the Fraternal Compact from what remained. The lesson it teaches every cadre since is the one the League's plenums taught it: regimes fall when the top splits.

            Zimograd is the Union's rump, the Compact's biggest customer, and the ally that remembers being the senior partner.
            """,
            category: .history,
            relatedEntries: ["old_bloc", "fraternal_compact", "zimograd", "the_opening"]
        ),
        CodexEntry(
            id: "digital_turn",
            term: "The Digital Turn",
            shortDescription: "Years 85–94: platforms, the Real-Name Law, payments, the firewall, the fabs",
            fullDescription: """
            In the Digital Turn the Republic wired itself. The platforms grew in Selveth; the Real-Name Law of Year 86 put a registered identity behind every account; digital payments replaced cash in the cities; the firewall of Year 88 made the Republic's information space a bordered one; the Torvesk fabs opened in Year 90 on Brechtland machine tools.

            None of it was built for control. All of it could be used for it. When Teodar Brennane was elected at the 19th Congress of Year 93, the wiring was waiting.

            The Turn's debts are the Concord's components, which the fabs cannot make, and the firms' servers, which the state can read.
            """,
            category: .history,
            relatedEntries: ["the_grid", "great_stability", "region_coastal", "region_industrial"]
        ),
        CodexEntry(
            id: "great_stability",
            term: "The Great Stability",
            shortDescription: "Years 95–103: Brennane's Three Lines, the Grid, and the Red Pass Spring",
            fullDescription: """
            The Great Stability is the Party's name for Brennane's decade. In Year 95 the General Secretary set the Three Lines: no organized force outside the Party; every incident a veto item for the cadre who let it happen; know the key persons. In Year 96 the grid wardens were paid in the priority zones; in Year 97 the Frontier Tranquility Program put checkpoints on every road in the March.

            In Year 99 the Red Pass Spring tested the Lines, and the Grid broke it without a shot. The 21st Congress of Year 103 declared the Lines fulfilled. Five months later Brennane had the stroke, and the plenum chose a compromise.

            The decade left the half-built Grid, the Attention List and the Year 99 files. It left the public number high and the private one unknown.
            """,
            category: .history,
            relatedEntries: ["general_secretary", "the_grid", "red_pass_spring", "digital_turn"]
        ),
        CodexEntry(
            id: "red_pass_spring",
            term: "The Red Pass Spring",
            shortDescription: "Year 99: nine days of dark screens in Founders' Square, and the visits that followed",
            fullDescription: """
            In Year 98 the Torvesk Belt's credit cooperatives froze withdrawals; county cadres had lent the deposits to their own developers. When the depositors set out to petition in Kestrane, Public Security turned several thousand of their real-name travel codes red by order, and the gates refused them. A grid warden leaked the list.

            Couriers angry at a pay algorithm joined them, then students. For nine days crowds in Founders' Square and on the Port Selveth waterfront held up dark phone screens: every coordinating message was deleted within minutes, so the dark screen became the message. On the ninth night the Capital Garrison sealed the approaches, the metro stopped, the square's cells went silent, and every family on the leaked list got a call from its warden. By morning the square was empty.

            Over eighteen months the travel records, the payment records obtained by court letter and the tower data found tens of thousands of participants, and each was visited. About three hundred are still held. The depositors got sixty percent back; five Belt officials were punished. There was no massacre. The anniversary falls in the second quarter.
            """,
            category: .history,
            relatedEntries: ["great_stability", "the_grid", "region_industrial", "region_capital", "data_administration"]
        ),
        CodexEntry(
            id: "the_grid",
            term: "The Grid",
            shortDescription: "The predecessor's half-built surveillance state, which the player inherits",
            fullDescription: """
            The Grid is the stack of control tools Brennane built on the Digital Turn's wiring: real-name identity, the cameras and sniffers, the platforms' standing access, the finance layer's freezes, the travel codes, the grid wardens, the fusion center that joins them, the firewall, the credit lists, and the reach abroad.

            It is run by different agencies that hoard against each other. The Data Administration keeps the files; State Security turns flags into cases; Public Security runs the wardens; the Network & Broadcasting Administration runs the censors; the Discipline Commission scores the cadres. It is poorly joined, short of staff and selective, and most of its flags are noise.

            Every tool costs treasury, blinds the regime a little, hands leverage to the people who run it, and builds grievance it cannot see. The Grid tab shows the Chairman what the Grid shows the Chairman. The archive shows the rest.
            """,
            category: .history,
            relatedEntries: ["data_administration", "state_protection", "great_stability", "red_pass_spring", "regional"]
        ),
    ]
}
