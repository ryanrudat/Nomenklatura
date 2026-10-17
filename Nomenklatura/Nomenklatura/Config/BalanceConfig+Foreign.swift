//
//  BalanceConfig+Foreign.swift
//  Nomenklatura
//
//  Foreign Affairs (Year 104) tunables, design §10.6 of
//  docs/plans/NEAR_FUTURE_CONTROL_STATE_DESIGN.md. They sit in their own file
//  because the six bureau lanes build in parallel; §8.4 places the `dip*`
//  block beside "Tier D (Diplomatic)" in BalanceConfig.swift and the
//  `concordRareEarth*` names in "Firms, Exports & Overseas" once the lanes
//  merge. The existing `sanctions*`, `occupation*` and
//  `interventionOccupationTurns` statics keep their names and their file.
//

import Foundation

extension BalanceConfig {

    // MARK: - Foreign Affairs (Year 104) (DiplomaticActionService)

    /// Turns a Compact Defense Treaty stands before it lapses (10.6.6 item 7).
    static var dipPactTurns: Int = 40

    /// Turns a Development Credit Package runs (10.6.6 item 7).
    static var dipCreditTurns: Int = 20

    /// Per-turn treasury drain of a running credit package, the economic
    /// report's "Development credit" line (R5). Read by
    /// `DiplomaticActionService.recurringReportLines`; EconomyService charges
    /// it once 10.6.6 item 8's move lands.
    static var dipCreditDrainPerTurn: Int = 2

    /// Concord alarm when trade measures land on a Concord state
    /// (through `ControlHooks.addConcordAlarm`).
    static var dipMeasuresConcordAlarm: Double = 5

    /// Concord alarm when an expeditionary operation starts, and per turn
    /// while it runs.
    static var dipOperationAlarm: Double = 10
    static var dipOperationAlarmPerTurn: Double = 0.5

    /// Every this many turns a running operation sends workers and rural a
    /// `grievanceShock` of `dipOperationCasualtyIntensity` (§2).
    static var dipOperationCasualtyTurns: Int = 4
    static var dipOperationCasualtyIntensity: Double = 1

    /// Completed diplomatic records older than this leave the store
    /// (10.6.6 item 2); the newspaper reads what remains.
    static var dipRecordKeepTurns: Int = 8

    /// Item 4's scale for ConsequenceEngine.generateDiplomaticConsequences:
    /// every delayed stat effect of a diplomatic act is scaled by
    /// s = min(1, (|relationship| + max(0, tension)) / dipConsequenceScale),
    /// so a protest (tension +5) draws a sixth of the retaliation measures
    /// (relationship −40, tension +35) draw. Read once the engine's scaling
    /// lands (see the lane notes); defined here so that edit has its name.
    static var dipConsequenceScale: Int = 30

    /// Item 13, the ambassador's term in the odds: −5 while his post is
    /// vacant, −10 while its holder is against you.
    static var dipEmbassyVacantPenalty: Int = 5
    static var dipEmbassyAgainstPenalty: Int = 10

    /// Reliance the embassy expansion and the back-channel add to the Chair
    /// of the State Security Commission (`state_protection`), whose officers
    /// staff both (R19; through `ControlHooks.addReliance`).
    static var dipChairReliance: Double = 1

    // MARK: Withhold Rare-Earth Licenses (10.6.3)
    // §8.4 places these in "Firms, Exports & Overseas" beside `concord*`.

    /// Turns between squeezes.
    static var concordRareEarthCooldown: Int = 12

    /// Base chance before the shared modifiers (× leverage/100 once §6's
    /// `rareEarthLeverage` lands in P5).
    static var concordRareEarthBaseChance: Int = 70

    /// Concord alarm on a successful squeeze (the Concord speeds up its
    /// de-risking) and on a failed one.
    static var concordRareEarthAlarm: Double = 3
    static var concordRareEarthFailAlarm: Double = 8

    /// zone_4 workers' `grievanceShock` as shifts are cut at the mines.
    static var concordRareEarthGrievance: Double = 3
}
