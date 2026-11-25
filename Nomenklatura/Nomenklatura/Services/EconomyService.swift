//
//  EconomyService.swift
//  Nomenklatura
//
//  Dynamic economy simulation tied to regions, foreign trade, and world events.
//  Treasury is calculated each turn based on production, trade, and expenses.
//

import Foundation

// MARK: - Economy Service

@MainActor
class EconomyService {

    static let shared = EconomyService()

    /// This turn's pull on national industrial output: the sector focuses,
    /// the industry share and the major industrial regions. It shifts where
    /// the figure settles (settleIndustrialOutput) instead of adding to it
    /// every turn, which pinned it at 100 by turn 8 in every game.
    private var industrialPull = 0

    // MARK: - Economic Report

    struct EconomicReport {
        // Income sources
        var domesticProduction: Int = 0
        var foreignTrade: Int = 0
        var foreignAid: Int = 0
        var resourceExtraction: Int = 0
        var governanceBonus: Int = 0   // Stable-governance dividend; scales with stability

        // Expense categories
        var militarySpending: Int = 0
        var socialPrograms: Int = 0
        var infrastructureCosts: Int = 0
        var debtPayments: Int = 0
        var crisisResponse: Int = 0
        var corruption: Int = 0

        // Modifiers
        var embargoEffects: Int = 0  // Negative from hostile nations
        var tradeAgreementBonus: Int = 0
        var warCosts: Int = 0

        // The control state (design §8.2.6), mirroring step 2c″ in whole
        // points. Stability Maintenance is the sum of every owner's pure
        // upkeepBreakdown — P1 carries the Society share; §3–§6's shares
        // join as their owners land. The Stability levy is the inherited
        // funding S₀ that pays the opening bill (ruling R6), an income line.
        // Capital flight is §2.6's revenue line of −m/3, charged from last
        // turn's incidents: a revenue line that takes away (positive here,
        // subtracted from income).
        var stabilityMaintenance: Int = 0
        var stabilityLevy: Int = 0
        var capitalFlight: Int = 0

        var totalIncome: Int {
            domesticProduction + foreignTrade + foreignAid + resourceExtraction + tradeAgreementBonus + governanceBonus +
            stabilityLevy - capitalFlight
        }

        var totalExpenses: Int {
            militarySpending + socialPrograms + infrastructureCosts +
            debtPayments + crisisResponse + corruption + abs(embargoEffects) + warCosts +
            stabilityMaintenance
        }

        var netChange: Int {
            totalIncome - totalExpenses
        }

        var breakdown: [(String, Int, Bool)] {
            // (label, value, isIncome)
            var items: [(String, Int, Bool)] = []

            // Income
            if domesticProduction > 0 { items.append(("Domestic Production", domesticProduction, true)) }
            if foreignTrade > 0 { items.append(("Foreign Trade", foreignTrade, true)) }
            if foreignAid > 0 { items.append(("Foreign Aid", foreignAid, true)) }
            if resourceExtraction > 0 { items.append(("Resource Extraction", resourceExtraction, true)) }
            if tradeAgreementBonus > 0 { items.append(("Trade Agreements", tradeAgreementBonus, true)) }
            if governanceBonus > 0 { items.append(("Governance", governanceBonus, true)) }
            if stabilityLevy > 0 { items.append(("Stability levy", stabilityLevy, true)) }
            if capitalFlight > 0 { items.append(("Capital flight", -capitalFlight, true)) }

            // Expenses
            if militarySpending > 0 { items.append(("Military Spending", -militarySpending, false)) }
            if socialPrograms > 0 { items.append(("Social Programs", -socialPrograms, false)) }
            if infrastructureCosts > 0 { items.append(("Infrastructure", -infrastructureCosts, false)) }
            if debtPayments > 0 { items.append(("Debt Payments", -debtPayments, false)) }
            if crisisResponse > 0 { items.append(("Crisis Response", -crisisResponse, false)) }
            if corruption > 0 { items.append(("Inefficiency", -corruption, false)) }
            if embargoEffects > 0 { items.append(("Trade Embargoes", -embargoEffects, false)) }
            if warCosts > 0 { items.append(("War Costs", -warCosts, false)) }
            if stabilityMaintenance > 0 { items.append(("Stability Maintenance", -stabilityMaintenance, false)) }

            return items
        }
    }

    // MARK: - Calculate Turn Economy

    /// Calculate economic changes for the current turn
    func calculateTurnEconomy(game: Game) -> EconomicReport {
        var report = EconomicReport()

        // === INCOME ===

        // 1. Domestic Production (from regions)
        report.domesticProduction = calculateDomesticProduction(game: game)

        // 2. Foreign Trade (from friendly/neutral nations)
        report.foreignTrade = calculateForeignTrade(game: game)

        // 3. Foreign Aid (from socialist allies)
        report.foreignAid = calculateForeignAid(game: game)

        // 4. Resource Extraction (mining, oil, etc.)
        report.resourceExtraction = calculateResourceExtraction(game: game)

        // 4b. Governance Bonus (rewards stable rule — closes the ~5/turn passive gap
        // when the player is actually governing well; zero when collapsing)
        report.governanceBonus = calculateGovernanceBonus(game: game)

        // === EXPENSES ===

        // 5. Military Spending
        report.militarySpending = calculateMilitarySpending(game: game)

        // 6. Social Programs (healthcare, education, housing)
        report.socialPrograms = calculateSocialPrograms(game: game)

        // 7. Infrastructure Maintenance
        report.infrastructureCosts = calculateInfrastructureCosts(game: game)

        // 8. Debt Payments (if applicable)
        report.debtPayments = calculateDebtPayments(game: game)

        // 9. Crisis Response (ongoing emergencies)
        report.crisisResponse = calculateCrisisResponse(game: game)

        // 10. Corruption/Inefficiency (inverse of stability)
        report.corruption = calculateCorruption(game: game)

        // === MODIFIERS ===

        // 11. Embargo Effects (from hostile nations)
        report.embargoEffects = calculateEmbargoEffects(game: game)

        // 12. Trade Agreement Bonuses
        report.tradeAgreementBonus = calculateTradeAgreementBonus(game: game)

        // 13. War Costs (if in conflict)
        report.warCosts = calculateWarCosts(game: game)

        // 14. The control state's lines (§8.2.6), mirroring step 2c″ of
        // processEconomy in the whole points it lands: what this turn
        // charged once it has run, else what the next run will charge.
        let control = controlStateLinesForReport(game: game)
        report.stabilityMaintenance = control.maintenance
        report.stabilityLevy = control.levy
        report.capitalFlight = control.capitalFlight

        return report
    }

    // MARK: - Forecast (non-mutating prediction)

    /// Predict what the next turn's economy will look like IF the player
    /// does nothing. Pure read of current state — no mutations. Used by
    /// `EconomicForecastSheet` to surface the passive trajectory and
    /// recommend levers before the player commits.
    ///
    /// Treasury projection comes from the actual passive-economy delta recorded
    /// last turn (with a faithful estimate fallback on turn 1). Food,
    /// stability, and industrial are derived from threshold-driven
    /// feedback rules (`applyEconomicPoliticalFeedback` /
    /// `applyStrategicResourceFeedback`) rather than running those full
    /// simulations — gives the player a directional hint without dragging
    /// the entire post-turn pipeline into the preview path.
    func predictNextTurn(for game: Game) -> EconomicForecast {
        let report = calculateTurnEconomy(game: game)

        // Project the treasury delta from what the economy ACTUALLY applied last
        // turn, not the report's gross income-minus-expense figure — those are
        // different models and only the former hits the treasury the player sees.
        // The key is owned by GameEngine's recordEconomyTreasuryDelta step, which
        // re-bases it every turn to the authoritative bracket delta — including
        // the strategic-resource auto-import charges — so the recorded delta IS
        // the honest "if you do nothing" projection; no separate import-charge
        // term is needed (adding one would double-count). On the very first
        // forecast (no recorded run yet) fall back to a faithful estimate of the
        // dominant deterministic terms. (Economy audit 2026-06.)
        let recordedDelta = game.intVariable("last_economy_treasury_delta")
        let netTreasury: Int = game.turnNumber > 1
            ? recordedDelta
            : estimatePassiveTreasuryDelta(game: game)

        // Build stat-line projections.
        var stats: [ForecastStatLine] = []

        // Treasury — projected from the actual passive-economy delta.
        stats.append(ForecastStatLine(
            key: "treasury",
            label: "Treasury",
            projectedDelta: netTreasury,
            currentValue: game.treasury,
            projectedValue: max(-100, min(100, game.treasury + netTreasury))
        ))

        // Food — mirror the deterministic food terms `processEconomy` actually
        // applies: applySectorEffects' agriculture-share formula, each sector's
        // active-focus foodSupply effects (output-scaled exactly as
        // applySectorToNationalEconomy scales them), and the ±1 nudges from
        // major farming regions. Uses current sector output as the projection
        // basis — a directional hint, not a re-run of the full pipeline.
        let foodDelta: Int = {
            var d = (game.agricultureShare - 20) / 10
            for sector in EconomicSector.allCases {
                let output = game.sectorPerformance(for: sector).actualOutput
                if let focus = game.activeFocus(for: sector) {
                    guard let change = focus.effects["foodSupply"], change != 0 else { continue }
                    if change > 0 {
                        if output >= 70 { d += change }
                        else if output >= 50 { d += max(1, change / 2) }
                    } else {
                        d += change  // negative focus effects always apply
                    }
                } else if sector == .agriculture {
                    // No focus: default primary-effect rule (agriculture's
                    // primary stat is foodSupply).
                    if output >= 70 { d += 1 }
                    else if output <= 30 { d -= 1 }
                }
            }
            // Major regions (contribution >= 15) push food ±1 by farm output.
            for region in game.regions where region.economicContribution >= 15 {
                if region.agriculturalOutput >= 70 { d += 1 }
                else if region.agriculturalOutput <= 30 { d -= 1 }
            }
            return d
        }()
        stats.append(ForecastStatLine(
            key: "foodSupply",
            label: "Food",
            projectedDelta: foodDelta,
            currentValue: game.foodSupply,
            projectedValue: max(0, min(100, game.foodSupply + foodDelta))
        ))

        // Stability — the corruption drain when stability < 50. The
        // unemployment / inflation tiers `applyEconomicPoliticalFeedback`
        // used to apply are gone (design §2.5): jobs and prices reach the
        // public through society's grievance, whose stability change the
        // society step lands, so this hint no longer mirrors them.
        let stabilityDelta: Int = {
            var d = 0
            if game.stability < 50 { d -= 1 }  // corruption multiplier kicks in
            return d
        }()
        stats.append(ForecastStatLine(
            key: "stability",
            label: "Stability",
            projectedDelta: stabilityDelta,
            currentValue: game.stability,
            projectedValue: max(0, min(100, game.stability + stabilityDelta))
        ))

        // Industrial — the drift toward what the industrial sectors produce,
        // using last turn's focus/share/regional pull.
        let industrialDelta = driftStep(
            from: game.industrialOutput,
            to: industrialOutputTarget(game: game, pull: game.intVariable(Self.industrialPullKey))
        )
        stats.append(ForecastStatLine(
            key: "industrialOutput",
            label: "Industrial",
            projectedDelta: industrialDelta,
            currentValue: game.industrialOutput,
            projectedValue: max(0, min(100, game.industrialOutput + industrialDelta))
        ))

        // Top contributors from the breakdown — sort by absolute magnitude,
        // take 5. Empty list when nothing is moving treasury.
        let contributors: [ForecastContributorLine] = report.breakdown
            .sorted { abs($0.1) > abs($1.1) }
            .prefix(5)
            .map { ForecastContributorLine(label: $0.0, amount: $0.1) }

        // Lever recommendations — sourced from the player's current pain.
        let levers = buildLeverRecommendations(
            game: game,
            projectedTreasury: game.treasury + netTreasury,
            projectedFood: game.foodSupply + foodDelta
        )

        return EconomicForecast(
            stats: stats,
            contributors: contributors,
            levers: levers,
            netTreasuryChange: netTreasury
        )
    }

    /// Faithful, pure (non-mutating) estimate of the dominant deterministic terms
    /// `processEconomy` applies to treasury — the GDP→treasury band, the governance
    /// dividend, and active sector-focus upkeep. Used only as the turn-1 forecast
    /// fallback before an actual passive run has been recorded (no loans exist yet).
    private func estimatePassiveTreasuryDelta(game: Game) -> Int {
        var delta = 0

        // GDP → treasury (mirrors applyGDPToTreasury's bands).
        let growth = game.gdpGrowthRate
        if growth > 5.0 { delta += 3 }
        else if growth > 2.0 { delta += 1 }
        else if growth < -3.0 { delta -= 3 }
        else if growth < 0.0 { delta -= 1 }

        if game.gdpIndex >= 120 { delta += 2 }
        else if game.gdpIndex >= 110 { delta += 1 }
        else if game.gdpIndex <= 80 { delta -= 2 }
        else if game.gdpIndex <= 90 { delta -= 1 }

        if game.inflationRate >= 30 { delta -= 3 }
        else if game.inflationRate >= 20 { delta -= 1 }

        // Governance dividend.
        delta += calculateGovernanceBonus(game: game)

        // Base state revenue and leakage (mirror steps 2c / 2c' in processEconomy).
        delta += calculateBaseStateRevenue(game: game)
        delta -= MinistryEconomy.treasuryLeakage(in: game)

        // Step 2c″ (§8.2.6): the bill less the levy plus pending capital
        // flight, and the welfare level's cost, in the whole points the next
        // run lands through its carries.
        delta += pendingControlStateCharge(game: game).treasuryChange
        delta += pendingWelfareCharge(game: game).treasuryChange

        // Active sector-focus upkeep.
        for sector in EconomicSector.allCases {
            if let focus = game.activeFocus(for: sector) {
                delta -= focus.treasuryCostPerTurn
            }
        }

        return delta
    }

    /// Baseline tax/levy intake that funds sector upkeep. Scales with GDP so
    /// growth is the income lever. Clamped 6...16; 10 at the starting index.
    func calculateBaseStateRevenue(game: Game) -> Int {
        max(BalanceConfig.baseStateRevenueMin, min(BalanceConfig.baseStateRevenueMax, BalanceConfig.baseStateRevenueBase + (game.gdpIndex - 100) / BalanceConfig.baseStateRevenueGdpDivisor))
    }

    /// Pick 3-5 levers most relevant to the current state. Priority order:
    /// critical (you'll bleed out without acting) → advised (worth doing
    /// even when stable) → opportunistic (upside only).
    private func buildLeverRecommendations(
        game: Game,
        projectedTreasury: Int,
        projectedFood: Int
    ) -> [ForecastLeverRecommendation] {
        var levers: [ForecastLeverRecommendation] = []

        // 1. Treasury about to hit crisis → recommend a real, reachable lever
        // (the old "take a loan" rec pointed at a screen that no longer exists).
        if projectedTreasury < 30 {
            levers.append(ForecastLeverRecommendation(
                leverId: "rec_treasury_crisis",
                kind: .emergencyDecree,
                title: "Treasury Crisis — Act Now",
                subtitle: "Issue an Emergency Decree, or cut a costly sector focus",
                projectedEffect: "An emergency decree can inject funds now; switching a high-cost focus trims the per-turn drain",
                urgency: .critical
            ))
        }

        // 2. Food critically low → recommend agriculture focus shift
        if projectedFood < 35 {
            levers.append(ForecastLeverRecommendation(
                leverId: "rec_ag_focus",
                kind: .sectorFocus,
                title: "Shift Agriculture → Private Plots",
                subtitle: "Economy → Sectors → Agriculture",
                projectedEffect: "Food +3/turn (at cost of industrial output)",
                urgency: .critical
            ))
        }

        // 3. Strategic resource deficits → recommend Emergency Decree
        if let result = game.lastSupplyChainResult, result.deficitResources.count > 0 {
            let count = result.deficitResources.count
            levers.append(ForecastLeverRecommendation(
                leverId: "rec_emergency_decree",
                kind: .emergencyDecree,
                title: "Issue an Emergency Decree",
                subtitle: "Sectors → Emergency Decrees",
                projectedEffect: "Plug \(count) deficit resource\(count == 1 ? "" : "s") (1 decree charge)",
                urgency: .critical
            ))
        }

        // 4. Surplus and stable → recommend pressing the advantage (the old rec
        // pointed at a plan-target screen the player can't actually set).
        if projectedTreasury >= 60 && game.stability >= 60 {
            levers.append(ForecastLeverRecommendation(
                leverId: "rec_invest_surplus",
                kind: .sectorFocus,
                title: "Press Your Advantage",
                subtitle: "Economy → Sectors",
                projectedEffect: "You have a surplus — switch a sector to a growth focus to build industry and impress the Five-Year Plan",
                urgency: .opportunistic
            ))
        }

        // 5. Always-on advice: surface "switch sector focus" as opportunistic
        // when nothing else is critical — gives the player a default lever
        // to consider.
        if levers.allSatisfy({ $0.urgency != .critical }) {
            levers.append(ForecastLeverRecommendation(
                leverId: "rec_review_focuses",
                kind: .sectorFocus,
                title: "Review Sector Focuses",
                subtitle: "Economy → Sectors",
                projectedEffect: "Switch focuses to bias income, food, military, or industry",
                urgency: .advised
            ))
        }

        return levers
    }

    // applyEconomicReport + applyBudgetPriorityEffects removed in the 2026-06
    // economy simplification: applyEconomicReport had zero callers (the live
    // treasury model is the piecemeal one in processEconomy) and the budget
    // bonuses fired no branch at their defaults with no reachable UI to change them.

    /// Store a fresh report snapshot without mutating game stats.
    func snapshotEconomicReport(game: Game) {
        let report = calculateTurnEconomy(game: game)
        game.lastEconomicReport = encodeReport(report)
    }

    // MARK: - Income Calculations

    private func calculateDomesticProduction(game: Game) -> Int {
        // Sum industrial + agricultural output from all regions
        // Each point of capacity/output = roughly $0.5M per turn

        var totalProduction = 0

        for region in game.regions {
            let industrialValue = region.industrialCapacity / 4  // 0-25 per region (boosted)
            let agriculturalValue = region.agriculturalOutput / 8  // 0-12 per region (boosted)

            // Modify by effort (0-100): what the region's people actually put
            // in follows their private support, not the loyalty they profess
            // (design §2.5). Equal to popularLoyalty at bootstrap.
            let loyaltyModifier = SocietyService.shared.effort(regionId: region.regionId, game: game) / 100.0  // Normalize to 0-1
            let effectiveProduction = Double(industrialValue + agriculturalValue) * (0.6 + loyaltyModifier * 0.4)

            totalProduction += Int(effectiveProduction)
        }

        // Base production even with minimal regions (boosted baseline)
        return max(15, totalProduction)
    }

    private func calculateForeignTrade(game: Game) -> Int {
        // Sum trade volumes with non-hostile nations.
        // Auto-embargo replaces the old player-driven embargo toggle (removed 2026-05):
        // any country with relationshipScore < -50 has its trade income multiplied by 0.2,
        // simulating informal sanctions / lost markets without requiring the player
        // to toggle individual embargoes.
        var totalTrade = 0

        for country in game.foreignCountries {
            // Trade volume modified by relationship quality
            // (Trade agreement bonuses are in calculateTradeAgreementBonus)
            let relationshipMultiplier: Double = {
                if country.relationshipScore > BalanceConfig.strongAllyRelationshipThreshold { return BalanceConfig.strongAllyTradeMultiplier }       // Strong Ally
                else if country.relationshipScore > 30 { return 1.0 }  // Friendly
                else if country.relationshipScore > -30 { return 0.6 } // Neutral
                else if country.relationshipScore > -50 { return 0.3 } // Unfriendly
                else { return 0.0 }                                     // Hostile — auto-embargoed
            }()

            let effectiveTrade = Double(country.tradeVolume) * relationshipMultiplier
            totalTrade += Int(effectiveTrade / 5)  // Scale down for game balance
        }

        return totalTrade
    }

    private func calculateForeignAid(game: Game) -> Int {
        // Aid from fraternal allies
        var aid = 0

        for country in game.foreignCountries {
            // Only allied socialist nations provide aid
            let govType = country.governmentType
            guard govType == .socialistRepublic || govType == .communistState else { continue }
            guard country.relationshipScore > 30 else { continue }  // At least friendly

            // Aid based on their economic power and relationship
            let baseAid = country.economicPower / 20
            let relationshipBonus = country.relationshipScore > 60 ? 2 : 1  // Strong ally bonus
            aid += baseAid * relationshipBonus
        }

        return aid
    }

    private func calculateResourceExtraction(game: Game) -> Int {
        // Based on resource-rich regions
        var resources = 0

        for region in game.regions {
            let regionType = RegionType(rawValue: region.regionType) ?? .industrial
            switch regionType {
            case .extractive:
                resources += 15  // Mining regions are valuable
            case .industrial:
                resources += 5   // Some raw materials processing
            case .border:
                resources += 3   // Limited resources, strategic value
            case .coastal:
                resources += 4   // Port trade value
            default:
                resources += 1
            }
        }

        return resources
    }

    // MARK: - Expense Calculations

    private func calculateMilitarySpending(game: Game) -> Int {
        // Military spending based on:
        // - Number of hostile neighbors
        // - Current military loyalty needs
        // - Any ongoing conflicts

        var baseMilitary = max(5, game.gdpIndex / 12)  // Scale with GDP

        // Add for each hostile neighbor (relationshipScore < -60)
        let hostileCount = game.foreignCountries.filter { $0.relationshipScore < -60 }.count
        baseMilitary += hostileCount * 2

        // Add for low military loyalty (need to pay more to keep them loyal)
        if game.militaryLoyalty < 40 {
            baseMilitary += (40 - game.militaryLoyalty) / 8
        }

        // Check for war flag
        if game.flags.contains("at_war") {
            baseMilitary += 15
        }

        // Budget priority modifier
        let militaryPriority = game.budgetPriorities["military"] ?? 30
        if militaryPriority > 30 {
            baseMilitary += 2
        } else if militaryPriority < 20 {
            baseMilitary -= 2
        }

        return max(0, baseMilitary)
    }

    /// The social programs line at the current welfare level (design §2.9:
    /// ×0.6/0.8/1/1.4/1.9 at levels 0–4, about 6 at the opening level 2).
    private func calculateSocialPrograms(game: Game) -> Int {
        let multiplier = SocietyService.shared.welfareCostMultiplier(game: game)
        return Int((Double(baseSocialPrograms(game: game)) * multiplier).rounded())
    }

    /// Today's social programs line, at welfare level 2.
    private func baseSocialPrograms(game: Game) -> Int {
        // Social spending affects popular support
        // Higher spending = more stability but less treasury

        var baseSocial = max(3, game.gdpIndex / 15)  // Scale with GDP

        // If popular support is low, pressure to spend more
        if game.popularSupport < 40 {
            baseSocial += (40 - game.popularSupport) / 10
        }

        // If stability is low, emergency social spending
        if game.stability < 30 {
            baseSocial += BalanceConfig.crisisSocialSpendingSurcharge
        }

        return baseSocial
    }

    private func calculateInfrastructureCosts(game: Game) -> Int {
        // Based on number of regions and their development
        let regionCount = game.regions.count
        var infraCost = regionCount * max(1, game.gdpIndex / 80)  // Scale with GDP

        // Additional costs for developed industrial regions
        let industrialRegions = game.regions.filter {
            RegionType(rawValue: $0.regionType) == .industrial
        }
        infraCost += industrialRegions.count * 2

        return infraCost
    }

    private func calculateDebtPayments(game: Game) -> Int {
        var debt = 0

        // Foreign loan payments
        debt += game.totalDebtService

        return debt
    }

    private func calculateCrisisResponse(game: Game) -> Int {
        // Ongoing crisis costs, scaled by GDP
        var crisisCost = 0
        let gdpScale = max(1, game.gdpIndex / 100)

        if game.flags.contains("famine_ongoing") {
            crisisCost += 15 * gdpScale
        }
        if game.flags.contains("industrial_accident") {
            crisisCost += 10 * gdpScale
        }
        if game.flags.contains("natural_disaster") {
            crisisCost += 12 * gdpScale
        }
        if game.flags.contains("epidemic") {
            crisisCost += 8 * gdpScale
        }

        return crisisCost
    }

    private func calculateCorruption(game: Game) -> Int {
        // The leakage processEconomy really charges: instability-driven waste
        // ((100 − stability) ÷ 15) scaled by the Ministry of Finance.
        MinistryEconomy.treasuryLeakage(in: game)
    }

    /// Stable-governance dividend — small flat income when the apparatus is
    /// actually holding together. Closes the ~5/turn neutral-play deficit
    /// without becoming free money during a collapse (returns 0 below 40
    /// stability). Self-balancing: the player earns this only when they're
    /// keeping order, and loses it the moment things slide.
    private func calculateGovernanceBonus(game: Game) -> Int {
        if game.stability >= BalanceConfig.governanceBonusFullStabilityThreshold {
            return 5
        } else if game.stability >= 40 {
            return 3
        } else {
            return 0
        }
    }

    // MARK: - Modifier Calculations

    private func calculateEmbargoEffects(game: Game) -> Int {
        // Trade losses from hostile nations
        var embargoLoss = 0

        for country in game.foreignCountries {
            if country.relationshipScore < -60 {  // Hostile
                embargoLoss += max(country.tradeVolume / 5, country.economicPower / 20)

                // Military powers can enforce naval blockades
                if country.militaryStrength > 70 {
                    embargoLoss += 5
                }
            }
        }

        return embargoLoss
    }

    private func calculateTradeAgreementBonus(game: Game) -> Int {
        var bonus = 0

        for country in game.foreignCountries {
            if country.hasTreaty(of: .tradeAgreement) {
                let tradeBonus = country.tradeVolume / 8
                let economicBonus = country.economicPower / 25
                let relationshipFactor = country.relationshipScore > 60 ? 2 : 1
                bonus += (tradeBonus + economicBonus) * relationshipFactor
            }
        }

        return bonus
    }

    private func calculateWarCosts(game: Game) -> Int {
        var warCost = 0

        // Check for active conflicts with any country (flags follow "war_with_<countryId>" pattern)
        for country in game.foreignCountries {
            if game.flags.contains("war_with_\(country.countryId)") {
                // War cost scales with the target's military strength
                warCost += max(10, country.militaryStrength / 3)
            }
        }

        if game.flags.contains("intervention_abroad") {
            warCost += 15
        }

        return warCost
    }

    // MARK: - Helper Methods

    private func encodeReport(_ report: EconomicReport) -> Data? {
        // Encode report for storage
        let dict: [String: Int] = [
            "domesticProduction": report.domesticProduction,
            "foreignTrade": report.foreignTrade,
            "foreignAid": report.foreignAid,
            "resourceExtraction": report.resourceExtraction,
            "governanceBonus": report.governanceBonus,
            "militarySpending": report.militarySpending,
            "socialPrograms": report.socialPrograms,
            "infrastructureCosts": report.infrastructureCosts,
            "debtPayments": report.debtPayments,
            "crisisResponse": report.crisisResponse,
            "corruption": report.corruption,
            "embargoEffects": report.embargoEffects,
            "tradeAgreementBonus": report.tradeAgreementBonus,
            "warCosts": report.warCosts,
            "stabilityMaintenance": report.stabilityMaintenance,
            "stabilityLevy": report.stabilityLevy,
            "capitalFlight": report.capitalFlight
        ]
        return try? JSONEncoder().encode(dict)
    }

    func decodeReport(_ data: Data) -> EconomicReport? {
        guard let dict = try? JSONDecoder().decode([String: Int].self, from: data) else {
            return nil
        }

        var report = EconomicReport()
        report.domesticProduction = dict["domesticProduction"] ?? 0
        report.foreignTrade = dict["foreignTrade"] ?? 0
        report.foreignAid = dict["foreignAid"] ?? 0
        report.resourceExtraction = dict["resourceExtraction"] ?? 0
        report.governanceBonus = dict["governanceBonus"] ?? 0
        report.militarySpending = dict["militarySpending"] ?? 0
        report.socialPrograms = dict["socialPrograms"] ?? 0
        report.infrastructureCosts = dict["infrastructureCosts"] ?? 0
        report.debtPayments = dict["debtPayments"] ?? 0
        report.crisisResponse = dict["crisisResponse"] ?? 0
        report.corruption = dict["corruption"] ?? 0
        report.embargoEffects = dict["embargoEffects"] ?? 0
        report.tradeAgreementBonus = dict["tradeAgreementBonus"] ?? 0
        report.warCosts = dict["warCosts"] ?? 0
        report.stabilityMaintenance = dict["stabilityMaintenance"] ?? 0
        report.stabilityLevy = dict["stabilityLevy"] ?? 0
        report.capitalFlight = dict["capitalFlight"] ?? 0
        return report
    }

    // MARK: - The control state's lines (design §8.2.6)

    /// The carry for step 2c″: the bill less the levy plus capital flight
    /// accumulates here and lands as whole treasury points.
    static let societyUpkeepCarryKey = "society_upkeep_carry"
    /// The Incidents lane's key: a JSON `[String: Double]` (sorted keys) of
    /// turn → the turn's capital-flight amount (Σ m/3, positive). 2c″
    /// charges and removes every entry older than the current turn.
    static let societyCapitalFlightKey = "society_capital_flight"
    /// S₀, the inherited funding the Stability levy pays each turn (ruling
    /// R6, §8.2.6): the opening bill, fixed once. P1 has one registered
    /// share, §2's, so S₀ is §2's opening upkeep (0.8). P2:
    /// `SurveillanceService.inheritedFunding` (S₀ over §2–§6) replaces this
    /// key, and `stabilityMaintenance(game:)` replaces `societyUpkeepTotal`.
    static let controlInheritedFundingKey = "control_inherited_funding"
    /// "<turn>:<maintenance>:<levy>:<capitalFlight>" — the whole points the
    /// last run of 2c″ landed per line, so the post-turn report mirrors them.
    static let controlLinesChargedKey = "control_lines_charged"
    /// The carry for the welfare level's cost (§2.9), its own line.
    static let welfareCostCarryKey = "society_welfare_carry"

    /// The Society share of Stability Maintenance: the sum of
    /// `SocietyService.upkeepBreakdown`, a pure function of the saved state.
    func societyUpkeepTotal(game: Game) -> Double {
        SocietyService.shared.upkeepBreakdown(game: game).reduce(0) { $0 + $1.amount }
    }

    /// S₀ (ruling R6): the stored opening bill; before it is fixed, the
    /// bill the next run would charge, which on turn 1 is the opening's
    /// (the bill reads last turn's saved state, §8.2.3). Pure.
    func inheritedFunding(game: Game) -> Double {
        if let raw = game.variables[Self.controlInheritedFundingKey], let value = Double(raw) {
            return value
        }
        return societyUpkeepTotal(game: game)
    }

    /// Fix S₀ from the opening bill, once (later calls change nothing). Call
    /// it right after the opening society state is seeded
    /// (GameBootstrapService.createNewGame / the opening seed); the first run
    /// of 2c″ fixes it otherwise, from the same bill.
    func seedInheritedFunding(game: Game) {
        guard game.variables[Self.controlInheritedFundingKey] == nil else { return }
        game.variables[Self.controlInheritedFundingKey] = String(societyUpkeepTotal(game: game))
    }

    /// Capital-flight amounts recorded for turns before the current one —
    /// last turn's in the normal case; anything older is a stale entry that
    /// a skipped run left, and is charged with it rather than leaking.
    private func pendingCapitalFlight(game: Game) -> (amount: Double, turns: [String]) {
        guard let raw = game.variables[Self.societyCapitalFlightKey],
              let data = raw.data(using: .utf8),
              let entries = try? JSONDecoder().decode([String: Double].self, from: data) else {
            return (0, [])
        }
        var amount = 0.0
        var turns: [String] = []
        for key in entries.keys.sorted() {
            guard let turn = Int(key), turn < game.turnNumber else { continue }
            amount += entries[key] ?? 0
            turns.append(key)
        }
        return (max(0, amount), turns)
    }

    /// What one run of 2c″ lands from the saved state. The bill, the levy
    /// and capital flight go through one carry; the levy and capital-flight
    /// lines show their own whole parts and Stability Maintenance the rest,
    /// so the three lines always sum to the treasury change.
    struct ControlStateCharge {
        var maintenance: Int
        var levy: Int
        var capitalFlight: Int
        /// bill − levy + capital flight, before the carry.
        var net: Double
        var flightTurns: [String]

        /// The whole points the treasury moves.
        var treasuryChange: Int { levy - maintenance - capitalFlight }
    }

    private func storedCarry(_ key: String, game: Game) -> Double {
        Double(game.variables[key] ?? "0") ?? 0
    }

    private func pendingControlStateCharge(game: Game) -> ControlStateCharge {
        let bill = societyUpkeepTotal(game: game)
        let levy = inheritedFunding(game: game)
        let flight = pendingCapitalFlight(game: game)
        let net = bill - levy + flight.amount
        var carry = StatCarry(values: ["treasury": storedCarry(Self.societyUpkeepCarryKey, game: game)])
        let change = carry.add(-net, to: "treasury")
        let levyLine = Int(levy.rounded())
        let flightLine = Int(flight.amount.rounded(.towardZero))
        return ControlStateCharge(
            maintenance: levyLine - flightLine - change,
            levy: levyLine,
            capitalFlight: flightLine,
            net: net,
            flightTurns: flight.turns
        )
    }

    /// The welfare level's cost (design §2.9): the social programs line runs
    /// ×0.6/0.8/1/1.4/1.9 at levels 0–4, −2.4 … +5.4 a turn at the opening.
    /// That line is the report's gross model, so the treasury takes the
    /// difference from level 2, which today's tuning already carries.
    private func welfareCostDelta(game: Game) -> Double {
        let multiplier = SocietyService.shared.welfareCostMultiplier(game: game)
        return Double(baseSocialPrograms(game: game)) * (multiplier - 1)
    }

    private func pendingWelfareCharge(game: Game) -> (treasuryChange: Int, delta: Double) {
        let delta = welfareCostDelta(game: game)
        var carry = StatCarry(values: ["treasury": storedCarry(Self.welfareCostCarryKey, game: game)])
        return (carry.add(-delta, to: "treasury"), delta)
    }

    /// The report's control-state lines: this turn's charge once 2c″ has
    /// run, otherwise what the next run will charge.
    private func controlStateLinesForReport(game: Game) -> (maintenance: Int, levy: Int, capitalFlight: Int) {
        if let raw = game.variables[Self.controlLinesChargedKey] {
            let parts = raw.split(separator: ":").compactMap { Int($0) }
            if parts.count == 4, parts[0] == game.turnNumber {
                return (parts[1], parts[2], parts[3])
            }
        }
        let pending = pendingControlStateCharge(game: game)
        return (pending.maintenance, pending.levy, pending.capitalFlight)
    }

    /// Step 2c″: charge the Society share of Stability Maintenance less the
    /// Stability levy, plus last turn's capital flight, through one carry;
    /// consume the flight entries charged; then the welfare level's cost
    /// through its own carry.
    private func chargeControlStateLines(game: Game) {
        // R6: S₀ is fixed by the first run if the opening did not fix it.
        seedInheritedFunding(game: game)

        let charge = pendingControlStateCharge(game: game)
        if charge.net != 0 {
            var carry = StatCarry(values: ["treasury": storedCarry(Self.societyUpkeepCarryKey, game: game)])
            game.applyCarried(-charge.net, to: "treasury", carry: &carry)
            game.variables[Self.societyUpkeepCarryKey] = String(carry.values["treasury"] ?? 0)
        }

        if !charge.flightTurns.isEmpty,
           let raw = game.variables[Self.societyCapitalFlightKey],
           let data = raw.data(using: .utf8),
           var entries = try? JSONDecoder().decode([String: Double].self, from: data) {
            for key in charge.flightTurns { entries[key] = nil }
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            if entries.isEmpty {
                game.variables[Self.societyCapitalFlightKey] = nil
            } else if let encoded = try? encoder.encode(entries), let text = String(data: encoded, encoding: .utf8) {
                game.variables[Self.societyCapitalFlightKey] = text
            }
        }
        game.variables[Self.controlLinesChargedKey] =
            "\(game.turnNumber):\(charge.maintenance):\(charge.levy):\(charge.capitalFlight)"

        let welfare = welfareCostDelta(game: game)
        if welfare != 0 {
            var carry = StatCarry(values: ["treasury": storedCarry(Self.welfareCostCarryKey, game: game)])
            game.applyCarried(-welfare, to: "treasury", carry: &carry)
            game.variables[Self.welfareCostCarryKey] = String(carry.values["treasury"] ?? 0)
        }
    }

    // MARK: - Economic Projections

    /// Project treasury 3 turns ahead based on current conditions
    func projectTreasury(game: Game, turns: Int = 3) -> [Int] {
        let report = calculateTurnEconomy(game: game)
        var projections: [Int] = [game.treasury]

        for i in 1...turns {
            // Simple projection assuming conditions stay same
            let projected = game.treasury + (report.netChange * i)
            projections.append(max(-100, projected))
        }

        return projections
    }

    /// Get economic health status
    func getEconomicHealth(game: Game) -> EconomicHealth {
        let report = calculateTurnEconomy(game: game)

        if game.treasury < 0 {
            return .crisis
        } else if report.netChange < -10 {
            return .declining
        } else if report.netChange < 0 {
            return .stagnant
        } else if report.netChange < 10 {
            return .stable
        } else {
            return .growing
        }
    }

    enum EconomicHealth: String {
        case crisis = "Economic Crisis"
        case declining = "Declining"
        case stagnant = "Stagnant"
        case stable = "Stable"
        case growing = "Growing"

        var color: String {
            switch self {
            case .crisis: return "C41E3A"   // Red
            case .declining: return "CC7000" // Orange
            case .stagnant: return "808080"  // Gray
            case .stable: return "2D5A27"    // Green
            case .growing: return "28A745"   // Bright green
            }
        }
    }

    // MARK: - Macro Economic Processing (1940s-60s Era)

    /// Process all macro economic changes for the turn
    /// Updates GDP, inflation, unemployment, and sector shares based on policies
    func processEconomy(game: Game) {
        #if DEBUG
        print("[Economy] Processing macro economy for turn \(game.turnNumber)")
        #endif

        // Record all economic indicators to history before changes
        game.recordEconomicHistory()

        // Snapshot treasury so we can record the ACTUAL net delta this passive
        // economy run applies. The pre-turn forecast (predictNextTurn) projects
        // from this observed value rather than the EconomicReport's gross
        // income-minus-expense figure, which is a different, much larger model
        // that the turn never applies to treasury. (Economy audit 2026-06.)
        let treasuryBefore = game.treasury
        industrialPull = 0

        // 1. Calculate GDP growth based on policies, treasury, and economic system
        let gdpChange = calculateGDPGrowth(game: game)
        game.applyGDPChange(gdpChange)

        // 2. GDP affects Treasury - higher GDP = more tax revenue
        applyGDPToTreasury(game: game)

        // 2b. Governance bonus — pay treasury the same governance dividend
        // that EconomicReport surfaces in the breakdown, so the displayed
        // line item matches an actual treasury effect (rebalance 2026-05).
        let governanceBonus = calculateGovernanceBonus(game: game)
        if governanceBonus != 0 {
            game.applyStat("treasury", change: governanceBonus)
        }

        // 2c. Base state revenue — the baseline tax/levy intake that funds
        // sector upkeep. Without it the 8 default sector focuses bill ~17/turn
        // against ~5 of passive income and the treasury sinks ~11/turn no
        // matter what the player does (device playtest 2026-06). Scales with
        // GDP so growth is the income lever; tuned so the start state runs
        // about -1/turn — pressure, not a death slide.
        game.applyStat("treasury", change: calculateBaseStateRevenue(game: game))

        // 2c'. Leakage — waste and theft, the economic report's "Inefficiency"
        // line, scaled by how well the Ministry of Finance guards the books
        // (zero with no board seated). It used to be display-only.
        let leakage = MinistryEconomy.treasuryLeakage(in: game)
        if leakage > 0 {
            game.applyStat("treasury", change: -leakage)
        }

        // 2c″. The control state's bill (design §8.2.6, ruling R5): every
        // recurring flow of the new systems is charged here, inside the
        // treasury bracket, a turn after the state that bills it was saved.
        // P1 charges the Society share of Stability Maintenance
        // (SocietyService.upkeepBreakdown: the Engine, benefits, enforcement,
        // the Portal) less the inherited Stability levy S₀ that pays the
        // opening bill (ruling R6: the opening treasury runs as tuned today),
        // plus §2.6's capital-flight line from last turn's incidents, all
        // through one carry so fractional lines land as whole points; then
        // the welfare level's cost (§2.9) through its own. §3–§6's shares
        // join the bill, and S₀ moves to SurveillanceService.inheritedFunding,
        // in P2, when SurveillanceService.stabilityMaintenance sums every owner.
        chargeControlStateLines(game: game)

        // 2d. Credit cycle — bubble evolution under the current lending
        // stance, and the crash roll once overheated (see CreditPolicy).
        processCreditCycle(game: game)

        // 2e. Growth tournament — governors pad their reported returns;
        // ripe distortion can be exposed (see GrowthTournament).
        processGrowthTournament(game: game)

        // 2e'. Ministries pad their sectors' returns the same way.
        processMinistryPadding(game: game)

        // 2f. Pilot zone — Special Development Zone scoring and resolution
        // (see PilotZone).
        processPilotZone(game: game)

        // 3. Calculate inflation based on policies and economic conditions
        let inflationChange = calculateInflationChange(game: game)
        game.applyInflationChange(inflationChange)

        // 4. Calculate unemployment based on economic performance
        let unemploymentChange = calculateUnemploymentChange(game: game)
        game.applyUnemploymentChange(unemploymentChange)

        // 5. Update trade balance based on foreign relations
        game.tradeBalance = calculateTradeBalance(game: game)

        // 6. Update sector shares based on policy focus and performance
        updateSectorShares(game: game)

        // 7. Apply sector production effects to national stats
        applySectorEffects(game: game)

        // (Budget systems removed in the 2026-06 economy simplification: both the
        // per-sector sectorBudget and the macro budgetPriorities had no reachable UI
        // and fired no effect at their defaults — pure dead complexity.)

        // 7c. Strategic resource supply chain (Phase 3.2)
        // Extract from regions → consume in sectors → produce processed
        // goods → record shortfalls. Reads region.endowments + active
        // sector focuses; writes game.strategicReserves +
        // game.lastSupplyChainResultData.
        EconomySupplyChainEngine.shared.processSupplyChain(game: game)

        // 8. Process regional economies (interoperability with national economy)
        processRegionalEconomies(game: game)

        // 8b. National industrial output settles toward what the industrial
        // sectors produce, shifted by this turn's focus, share and regional pull.
        settleIndustrialOutput(game: game)

        // 9. Advance Five-Year Plan (every 4 turns = 1 year)
        if game.turnNumber % BalanceConfig.turnsPerPlanYear == 0 {
            game.advanceFiveYearPlanYear()
        }

        // 10. Check for economic crises and create events if needed
        checkForEconomicCrisis(game: game)

        // Record the net treasury delta this passive economy run applied. This is
        // an interim value: GameEngine's recordEconomyTreasuryDelta step re-bases
        // the key every turn to the authoritative bracket delta (which also spans
        // foreign-economy effects and strategic-resource auto-import charges) —
        // that final value is what the pre-turn forecast projects.
        game.setIntVariable("last_economy_treasury_delta", game.treasury - treasuryBefore)

        #if DEBUG
        print("[Economy] GDP: \(game.gdpIndex), Inflation: \(game.inflationRate)%, Unemployment: \(game.unemploymentRate)%, Treasury: \(game.treasury)")
        #endif
    }

    /// Apply GDP effects to Treasury (the interoperability between GDP and Treasury)
    private func applyGDPToTreasury(game: Game) {
        // GDP growth affects tax revenue
        let growthRate = game.gdpGrowthRate

        // Calculate treasury change based on GDP performance
        var treasuryChange = 0

        // Strong GDP growth generates revenue surplus
        if growthRate > 5.0 {
            treasuryChange = 3
        } else if growthRate > 2.0 {
            treasuryChange = 1
        } else if growthRate < -3.0 {
            treasuryChange = -3  // Recession costs money
        } else if growthRate < 0.0 {
            treasuryChange = -1  // Stagnation drains reserves
        }

        // High GDP base provides more revenue even with slow growth
        if game.gdpIndex >= 120 {
            treasuryChange += 2
        } else if game.gdpIndex >= 110 {
            treasuryChange += 1
        } else if game.gdpIndex <= 80 {
            treasuryChange -= 2  // Collapsed economy drains treasury
        } else if game.gdpIndex <= 90 {
            treasuryChange -= 1
        }

        // Inflation erodes treasury value
        if game.inflationRate >= 30 {
            treasuryChange -= 3
        } else if game.inflationRate >= 20 {
            treasuryChange -= 1
        }

        // Apply the change
        if treasuryChange != 0 {
            game.applyStat("treasury", change: treasuryChange)
        }
    }

    /// Apply sector production effects to national stats
    private func applySectorEffects(game: Game) {
        // Agriculture sector affects food supply
        let agricultureEffect = (game.agricultureShare - 20) / 10  // Baseline is 20%
        if agricultureEffect != 0 {
            game.applyStat("foodSupply", change: agricultureEffect)
        }

        // Industry sector affects industrial output and GDP
        let industryEffect = (game.industryShare - 45) / 15  // Baseline is 45%
        if industryEffect != 0 {
            applyNationalEffect("industrialOutput", change: industryEffect, game: game)
        }

        // The services share used to write popularSupport (consumer goods
        // availability). It now enters the society step's prices index
        // ("empty shelves", design §2.3) and reaches the public once, through
        // grievance (§2.5).
    }

    /// Calculate GDP growth based on economic system and policies
    /// Per-turn credit cycle: bubble evolution under the current lending
    /// stance, and the crash roll once overheated. Loose credit inflates the
    /// bubble faster in more market-exposed systems (volatility); tight
    /// credit deflates it but starves the elite's enterprises.
    private func processCreditCycle(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }

        switch game.creditStance {
        case .loose:
            // 4/turn under command economy up to 7/turn under free market
            game.creditBubble += BalanceConfig.looseCreditBubbleGrowth + game.currentEconomicSystem.volatility / BalanceConfig.looseCreditVolatilityDivisor
        case .neutral:
            game.creditBubble -= 2
        case .tight:
            game.creditBubble -= BalanceConfig.tightCreditBubbleDeflation
            game.applyStat("eliteLoyalty", change: -1)
        }

        issueCreditWarningIfDue(game: game)

        // Crash roll: risk begins above 60, rising linearly (bubble − 50)%.
        let bubble = game.creditBubble
        if bubble > BalanceConfig.creditCrashRiskThreshold, Int.random(in: 1...100, using: &rng) <= bubble - BalanceConfig.creditCrashChanceOffset {
            applyCreditCrash(game: game)
        }
    }

    /// The Ministry of Finance's early warning: once the gauge reaches the
    /// minister's threshold (lower for a competent, honest minister; none at
    /// all while the post is vacant) a memo lands once, and re-arms when the
    /// gauge cools well below it.
    private func issueCreditWarningIfDue(game: Game) {
        let issuedKey = "credit_warning_issued"
        guard let threshold = MinistryEconomy.creditWarningThreshold(in: game) else { return }
        let bubble = game.creditBubble
        if bubble < threshold - BalanceConfig.financeWarningResetMargin {
            if game.intVariable(issuedKey) != 0 { game.setIntVariable(issuedKey, 0) }
            return
        }
        guard bubble >= threshold, game.intVariable(issuedKey) == 0,
              let minister = NomenklaturaService.shared.holder(of: MinistryEconomy.financePostId, in: game) else { return }
        game.setIntVariable(issuedKey, 1)

        let risk = bubble > BalanceConfig.creditCrashRiskThreshold
            ? "The crash odds are already \(bubble - BalanceConfig.creditCrashChanceOffset)% a turn."
            : "Above \(BalanceConfig.creditCrashRiskThreshold) the odds of a crash become real."
        let summary = "Memorandum from \(minister.name), Minister of Finance: enterprise credit is overheating (gauge \(bubble)/100). \(risk) The ministry recommends tightening before the State Bank has to."
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .outcome, summary: summary)
        event.importance = 6
        event.details = ["kind": "finance_credit_warning", "bubble": String(bubble)]
        game.events.append(event)
    }

    private func applyCreditCrash(game: Game) {
        game.applyGDPChange(-10)
        game.applyStat("treasury", change: BalanceConfig.creditCrashTreasuryHit)
        game.applyUnemploymentChange(4)
        game.applyStat("stability", change: -8)
        // Savings lost reach the public as grievance, not a direct write
        // (§2.5): urbanMiddle +4, entrepreneurs +6, retirees +3. The
        // unemployment above already enters the jobs index.
        ControlHooks.enqueueSocietyImpulse(SocietyImpulse(
            kind: .grievanceShock,
            segmentWeights: BalanceConfig.societyCreditCrashWeights,
            regionId: nil,
            intensity: BalanceConfig.societyCreditCrashIntensity,
            visible: false,
            source: "credit_crash"
        ), game: game)
        game.applyStat("eliteLoyalty", change: -5)
        game.creditBubble = 15
        // Forced rectification: the bank slams the window shut
        game.setCreditStance(.tight, forced: true)

        let summary = "The credit boom ends the way they all do: overnight. Enterprise paper nobody can redeem, warehouses of goods nobody ordered, and a line outside the State Bank by dawn. The rectification begins — and everyone remembers whose signature kept the window open."
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = 9
        game.events.append(event)

        game.stageStateEvent(StateEventPayload(
            id: UUID().uuidString,
            stampText: "RECTIFICATION",
            title: "THE CREDIT COLLAPSE",
            body: summary,
            accent: .red
        ), priority: 2)
        game.variables["press_domestic_flash"] = "credit_crash"
    }

    // MARK: - Pilot Zones (see PilotZone.swift)

    /// Designate a region as the Special Development Zone. Returns a
    /// player-readable failure reason, or nil on success.
    func designatePilotZone(_ region: Region, game: Game) -> String? {
        guard game.canDesignatePilotZone else {
            return game.pilotZoneRegionId != nil
                ? "A zone trial is already running"
                : "A command economy has nothing to pilot — liberalize the Economic Constitution first"
        }
        guard game.actionPoints >= PilotZone.designateAPCost else { return "Not enough action points" }
        guard game.treasury >= PilotZone.designateTreasuryCost else { return "Not enough treasury" }
        guard region.status != .seceded else { return "The region is outside state control" }

        game.actionPoints -= PilotZone.designateAPCost
        game.applyStat("treasury", change: -PilotZone.designateTreasuryCost)
        game.pilotZoneRegionId = region.regionId
        game.setIntVariable("pilot_zone_start_turn", game.turnNumber)
        game.setIntVariable("pilot_zone_score", 0)
        // The old guard reads every experiment as heresy in miniature
        game.applyStat("eliteLoyalty", change: -3)

        let event = GameEvent(turnNumber: game.turnNumber, eventType: .decision, summary: "\(region.name) designated a Special Development Zone. Market rules apply within its borders for \(PilotZone.trialLength) turns — an experiment the whole apparatus will be watching, some of it hoping for failure.")
        event.importance = 7
        game.events.append(event)
        // The zone counts as directing Economic Planning (design §10.4.3).
        EconomicActionService.shared.recordBureauUse(game: game)
        return nil
    }

    /// End the trial early — contained, no verdict, no reform credit.
    func terminatePilotZone(game: Game) {
        guard let regionId = game.pilotZoneRegionId,
              let region = game.regions.first(where: { $0.regionId == regionId }) else { return }
        clearPilotZone(game: game)
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .decision, summary: "The \(region.name) zone experiment is wound down ahead of schedule. No verdict, no lessons — only relief in some offices and disappointment in others.")
        event.importance = 5
        game.events.append(event)
    }

    /// Per-turn zone scoring and end-of-trial resolution.
    private func processPilotZone(game: Game) {
        guard let regionId = game.pilotZoneRegionId,
              let region = game.regions.first(where: { $0.regionId == regionId }) else { return }
        var rng = game.rng
        defer { game.rng = rng }

        // Score accrual: fundamentals + luck. Competent governors and
        // economically weighty regions make better laboratories.
        var delta = 2
        let competence = region.governor?.competence ?? 50
        if competence >= 60 { delta += 1 }
        if competence < 40 { delta -= 1 }
        if region.economicContribution >= 15 { delta += 1 }
        delta += Int.random(in: -2...2, using: &rng)
        game.setIntVariable("pilot_zone_score", max(0, game.pilotZoneScore + delta))

        guard game.pilotZoneTurnsElapsed >= PilotZone.trialLength else { return }

        let score = game.pilotZoneScore
        clearPilotZone(game: game)
        if score >= PilotZone.successThreshold {
            region.economicContribution += 3
            game.applyGDPChange(3)
            game.applyStat("standing", change: 3)
            game.flags.append(PilotZone.reformCreditFlag)

            let summary = "The \(region.name) zone verdict is in: it worked. Wages up, shelves full, the ledgers clean enough to survive an audit. The reformers now have something more dangerous than an argument — they have a result. (Next liberalizing Economic Constitution step: −\(PilotZone.reformCreditDiscount) power required.)"
            let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
            event.importance = 8
            game.events.append(event)
            game.variables["press_domestic_flash"] = "pilot_success"
        } else {
            region.economicContribution = max(1, region.economicContribution - 1)
            game.applyStat("stability", change: -3)
            game.applyStat("popularSupport", change: -2)

            let summary = "The \(region.name) zone verdict is in: it failed. Speculation, shortages, two ministries blaming each other in writing. The damage stays local — that was the point of the exercise — but the ideologues will dine on this for years."
            let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
            event.importance = 7
            game.events.append(event)
            game.variables["press_domestic_flash"] = "pilot_failure"
        }
    }

    private func clearPilotZone(game: Game) {
        game.pilotZoneRegionId = nil
        game.setIntVariable("pilot_zone_start_turn", 0)
        game.setIntVariable("pilot_zone_score", 0)
    }

    // MARK: - Growth Tournament (see GrowthTournament.swift)

    /// Per-turn statistical padding by regional governors. Corrupt or
    /// incompetent governors pad more; national underperformance adds
    /// tournament pressure ("the center demands numbers"). Ripe distortion
    /// can be exposed by events — the shock scales with how long the lie ran.
    private func processGrowthTournament(game: Game) {
        let gosplanPressure = MinistryEconomy.gosplanPressure(in: game)
        var rng = game.rng
        defer { game.rng = rng }

        for region in game.regions where region.status != .seceded {
            var distortion = game.statDistortion(for: region.regionId)

            // Padding roll: prior from the governor's corruption/competence,
            // plus pressure when the national index sags.
            let governor = region.governor
            let corruption = governor?.corruption ?? 30
            let competence = governor?.competence ?? 50
            var padChance = (corruption + (100 - competence)) / BalanceConfig.statPaddingChanceDivisor   // ~10-45%
            if game.gdpIndex < 100 { padChance += BalanceConfig.gdpPressurePaddingBonus }
            padChance += gosplanPressure
            if Int.random(in: 1...100, using: &rng) <= padChance {
                distortion += Int.random(in: 1...2, using: &rng)
                game.setStatDistortion(distortion, for: region.regionId)
            }

            // Exposure roll — the empty warehouse
            if distortion >= GrowthTournament.shockThreshold,
               Int.random(in: 1...100, using: &rng) <= GrowthTournament.shockChancePercent {
                applyStatisticsShock(game: game, region: region, distortion: distortion)
            }
        }
    }

    private func applyStatisticsShock(game: Game, region: Region, distortion: Int) {
        game.applyStat("treasury", change: -distortion / BalanceConfig.statShockTreasuryDivisor)
        game.applyStat("foodSupply", change: -distortion / 3)
        game.applyStat("industrialOutput", change: -distortion / 3)
        game.applyStat("stability", change: -4)
        game.applyGDPChange(-distortion / 3)
        game.setStatDistortion(0, for: region.regionId)

        let summary = "The returns from \(region.name) were fiction. Inspectors found warehouses reported full standing empty, quotas met only on paper, a governor's office where the arithmetic worked backward from the answer. The correction lands all at once — \(distortion) points of growth that never existed."
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = 8
        game.events.append(event)
        game.variables["press_domestic_flash"] = "statistics_scandal"
    }

    /// Player-ordered audit of a region's books. Catching padding early is
    /// far cheaper than letting it blow up: a quiet correction at half
    /// strength, no stability hit, and the governor put on notice.
    func auditRegion(_ region: Region, game: Game) -> RegionAuditResult {
        guard game.actionPoints >= GrowthTournament.auditAPCost else {
            return .cannotAfford(reason: "Not enough action points")
        }
        guard game.treasury >= GrowthTournament.auditTreasuryCost else {
            return .cannotAfford(reason: "Not enough treasury")
        }
        guard game.auditCooldownRemaining(for: region.regionId) == 0 else {
            return .cannotAfford(reason: "Recently audited")
        }

        // Under its own cause, so the new loop's ledger names the audit
        // ("You audited Ulmark") instead of filing its changes under Other.
        let turn = game.turnNumber
        let cause = Cause(
            kind: .move,
            id: "audit:\(region.regionId):\(turn)",
            label: "You audited \(region.name)",
            actorId: Cause.actorId(ofUUIDString: region.governor?.characterId, in: game),
            turn: turn
        )
        return game.withCause(cause) { performAudit(region, game: game) }
    }

    private func performAudit(_ region: Region, game: Game) -> RegionAuditResult {
        game.actionPoints -= GrowthTournament.auditAPCost
        game.applyStat("treasury", change: -GrowthTournament.auditTreasuryCost)
        game.recordAudit(for: region.regionId)
        // A regional audit counts as directing Economic Planning (design §10.4.3).
        EconomicActionService.shared.recordBureauUse(game: game)
        // The auditors also read the militia's books (design §2.8): every
        // suppressed incident the first secretary kept from the center
        // becomes known.
        let uncovered = revealHiddenIncidents(regionId: region.regionId, game: game)
        let uncoveredNote = uncovered > 0
            ? " The auditors also found \(uncovered) disturbance\(uncovered == 1 ? "" : "s") the governor's office never reported."
            : ""

        let distortion = game.statDistortion(for: region.regionId)
        if distortion > 4 {
            // Quiet correction — half the damage a public shock would do
            game.applyStat("treasury", change: -distortion / 4)
            game.applyGDPChange(-distortion / 6)
            game.setStatDistortion(0, for: region.regionId)
            game.applyStat("standing", change: 2)

            if var governor = region.governor {
                governor.loyaltyToPlayer = max(-100, governor.loyaltyToPlayer - 10)
                region.governor = governor
                // The governor is the regional first secretary on the
                // nomenklatura board; the resentment lives on the person
                // (the board re-derives governor loyalty from disposition).
                if let secretary = game.characters.first(where: { $0.id.uuidString == governor.characterId }) {
                    secretary.disposition = max(-100, secretary.disposition - 10)
                }
            }

            let summary = "Audit of \(region.name): the returns were padded by \(distortion) points. The correction is handled quietly — figures restated, a deputy reassigned, the governor's office suddenly very cooperative." + uncoveredNote
            let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
            event.importance = 6
            game.events.append(event)
            return .paddingFound(distortion: distortion)
        } else {
            game.setStatDistortion(0, for: region.regionId)
            let event = GameEvent(turnNumber: game.turnNumber, eventType: .outcome, summary: "Audit of \(region.name): the books are in order. The governor makes sure everyone knows they passed." + uncoveredNote)
            event.importance = 3
            game.events.append(event)
            return .booksClean
        }
    }

    /// §2.8: an audit uncovers the region's hidden incidents — every
    /// suppressed incident still on record there that the regime did not
    /// know of, except a type no instrument sees (withdrawal, §2.6), which
    /// the books do not show either. Returns how many. Outside the society
    /// step, so it loads, modifies and saves (§8.2.3); draws no RNG.
    private func revealHiddenIncidents(regionId: String, game: Game) -> Int {
        let society = SocietyService.shared
        var state = society.state(in: game)
        var revealed = 0
        for index in state.incidents.indices
        where state.incidents[index].regionId == regionId
            && state.incidents[index].outcome == .suppressed
            && !state.incidents[index].regimeKnows
            && !SocietyService.incidentProfile(state.incidents[index].type).isUnobservable {
            state.incidents[index].regimeKnows = true
            revealed += 1
        }
        if revealed > 0 {
            society.save(state, in: game)
        }
        return revealed
    }

    private func calculateGDPGrowth(game: Game) -> Int {
        let system = game.currentEconomicSystem
        // .rounded(): plain Int() truncation halved freeMarket's designed
        // edge over mixedEconomy (4.5 → 4 vs 4.0 → 4).
        var growth = Int(system.baseGrowthRate.rounded())

        // Credit stance — the state bank's lending posture (see CreditPolicy)
        growth += game.creditStance.gdpGrowthTerm

        // Faction economic bonus (Reformist faction ability)
        growth += FactionService.shared.getEconomicPolicyBonus(game: game)

        // Modify based on active policies
        // Enterprise management policy
        if let slot = game.policySlot(withId: "economy_enterprise_management") {
            switch slot.currentOptionId {
            case "enterprise_central_quotas":
                growth -= 2  // Less flexible, less growth
            case "enterprise_regional_flexibility":
                growth += 1  // Moderate flexibility
            case "enterprise_manager_autonomy":
                growth += 3  // High growth but more inequality
            default:
                break
            }
        }

        // Private enterprise policy
        if let slot = game.policySlot(withId: "economy_private_enterprise") {
            switch slot.currentOptionId {
            case "private_prohibited":
                growth -= 3  // Pure socialism, less growth
            case "private_small_plots":
                growth += 1  // Some private activity
            case "private_licensed_businesses":
                growth += 4  // Significant private sector
            default:
                break
            }
        }

        // Foreign trade policy
        if let slot = game.policySlot(withId: "economy_foreign_trade") {
            switch slot.currentOptionId {
            case "trade_state_monopoly":
                growth -= 1  // Limited trade
            case "trade_licensed_companies":
                growth += 2  // Some openness
            case "trade_joint_ventures":
                growth += 3  // Foreign investment boost
            default:
                break
            }
        }

        // Price controls policy
        if let slot = game.policySlot(withId: "economy_price_controls") {
            switch slot.currentOptionId {
            case "price_full_control":
                growth -= 2  // Shortages reduce efficiency
            case "price_strategic_only":
                growth += 0  // Neutral
            case "price_market_signals":
                growth += 2  // More efficient but more inequality
            default:
                break
            }
        }

        // GDP momentum - growing economies tend to keep growing
        if game.gdpGrowthRate > 0 {
            growth += 1
        }

        // Economic health affects growth
        if game.stability < 40 {
            growth -= 2  // Instability hurts growth
        }
        if game.popularSupport < 30 {
            growth -= 1  // Low morale hurts productivity
        }

        // Treasury affects state investment capacity (GDP <-> Treasury interoperability)
        if game.treasury >= 80 {
            growth += 3  // Ample state resources fuel investment
        } else if game.treasury >= 60 {
            growth += 1  // Healthy finances support growth
        } else if game.treasury <= 20 {
            growth -= 2  // Empty treasury cripples state investment
        } else if game.treasury <= 35 {
            growth -= 1  // Low resources limit growth
        }

        // Industrial output affects economic productivity
        if game.industrialOutput >= 70 {
            growth += 2  // Strong industrial base
        } else if game.industrialOutput <= 35 {
            growth -= 2  // Weak industrial capacity limits growth
        }

        // Convergence: a mature economy grows more slowly. Without this drag
        // every healthy run climbed linearly to the GDP cap by mid-game.
        if game.gdpIndex > BalanceConfig.gdpConvergenceStart {
            growth -= (game.gdpIndex - BalanceConfig.gdpConvergenceStart) / BalanceConfig.gdpConvergenceDivisor
        }

        // Trade agreements boost growth (capped to prevent runaway bonus)
        let tradeAgreementCount = game.foreignCountries.filter { $0.hasTreaty(of: .tradeAgreement) }.count
        growth += min(BalanceConfig.tradeAgreementGrowthCap, tradeAgreementCount)  // Cap at +3 from trade

        // Five-Year Plan phase affects growth
        let planPhase = FiveYearPlanPhase(rawValue: game.fiveYearPlanPhase) ?? .launching
        let phaseModifier = planPhase.growthModifier
        growth = Int(Double(growth) * phaseModifier)

        // Growth floor - prevent catastrophic spirals
        growth = max(growth, BalanceConfig.gdpGrowthFloor)

        // Cap growth at reasonable bounds
        return max(-BalanceConfig.gdpGrowthCap, min(BalanceConfig.gdpGrowthCap, growth))
    }

    /// Calculate inflation change based on policies and conditions
    private func calculateInflationChange(game: Game) -> Int {
        var rng = game.rng
        defer { game.rng = rng }
        let system = game.currentEconomicSystem
        let targetInflation = system.inflationTendency

        // Move toward system's natural inflation level
        var change = (targetInflation - game.inflationRate) / 20

        // Credit stance — loose money is inflationary (see CreditPolicy)
        change += game.creditStance.inflationTerm

        // Price controls reduce inflation
        if let slot = game.policySlot(withId: "economy_price_controls") {
            switch slot.currentOptionId {
            case "price_full_control":
                change -= 3  // Strong anti-inflation
            case "price_strategic_only":
                change -= 1  // Moderate control
            case "price_market_signals":
                change += 2  // Market-driven prices rise
            default:
                break
            }
        }

        // Treasury deficit causes inflation
        if game.treasury < 0 {
            change += abs(game.treasury) / BalanceConfig.deficitInflationDivisor  // Deficit spending inflationary
        }

        // War is inflationary
        if game.flags.contains("at_war") {
            change += 3
        }

        // Random economic shocks
        change += Int.random(in: -1...1, using: &rng)

        return max(-5, min(5, change))
    }

    /// Calculate unemployment change based on economic conditions
    private func calculateUnemploymentChange(game: Game) -> Int {
        var rng = game.rng
        defer { game.rng = rng }
        var change = 0

        // GDP growth reduces unemployment
        if game.gdpGrowthRate > 3 {
            change -= 1
        } else if game.gdpGrowthRate < 0 {
            change += 2
        }

        // Private enterprise affects employment
        if let slot = game.policySlot(withId: "economy_private_enterprise") {
            switch slot.currentOptionId {
            case "private_prohibited":
                change += 1  // State jobs only
            case "private_licensed_businesses":
                change -= 2  // Private sector creates jobs
            default:
                break
            }
        }

        // Industrial regions affect employment
        let industrialOutput = game.regions.reduce(0) { $0 + $1.industrialCapacity }
        if industrialOutput > 50 {
            change -= 1
        }

        // Random fluctuation
        change += Int.random(in: -1...1, using: &rng)

        return max(-3, min(3, change))
    }

    /// Calculate trade balance with foreign countries.
    /// Tariff level and player-driven embargoes were removed 2026-05; this now relies
    /// solely on relationship score, economic system alignment, and treaties.
    private func calculateTradeBalance(game: Game) -> Int {
        var balance = 0
        let playerSystem = game.currentEconomicSystem
        let playerOpenness = playerSystem.tradeOpenness

        for country in game.foreignCountries {
            var countryBalance = 0

            // Only count actual trading partners
            guard country.relationshipScore > -30 else {
                // Hostile countries still create deficit (lost markets)
                if country.relationshipScore < -50 {
                    balance -= country.economicPower / 30
                }
                continue
            }

            let compatibility = country.economicCompatibility(with: playerSystem)

            if country.hasTreaty(of: .tradeAgreement) {
                countryBalance += max(1, 3 + compatibility)
            }

            // Friendly socialist countries favorable
            if country.politicalBloc == .socialist && country.relationshipScore > 30 {
                countryBalance += 2
            }

            // Economic system alignment affects baseline trade
            countryBalance += compatibility / 2  // -1 to +1 from system alignment alone

            // Scale trade effects by average openness of both systems
            let countryOpenness = country.currentEconomicSystem.tradeOpenness
            let averageOpenness = (playerOpenness + countryOpenness) / 2
            // Openness modifier: 0.5x at 0 openness, 1.0x at 50, 1.5x at 100
            countryBalance = countryBalance * (50 + averageOpenness) / 100

            balance += countryBalance
        }

        // Foreign trade policy affects balance
        if let slot = game.policySlot(withId: "economy_foreign_trade") {
            switch slot.currentOptionId {
            case "trade_state_monopoly":
                balance -= 3  // Less competitive
            case "trade_joint_ventures":
                balance += 5  // More exports
            default:
                break
            }
        }

        return max(-30, min(30, balance))
    }

    /// Update sector shares based on economic policies
    private func updateSectorShares(game: Game) {
        // Sector shares should add to 100
        var agriculture = game.agricultureShare
        var industry = game.industryShare
        var services = game.servicesShare

        // Heavy industry emphasis in command economy
        if game.currentEconomicSystem == .commandEconomy {
            industry += 1
            agriculture -= 1
        }

        // Private enterprise grows services
        if let slot = game.policySlot(withId: "economy_private_enterprise") {
            if slot.currentOptionId == "private_licensed_businesses" {
                services += 2
                industry -= 1
                agriculture -= 1
            }
        }

        // Normalize to 100
        let total = agriculture + industry + services

        // Guard against divide-by-zero - use balanced defaults if total is 0
        guard total > 0 else {
            game.agricultureShare = 20
            game.industryShare = 45
            game.servicesShare = 35
            return
        }

        game.agricultureShare = max(10, min(40, agriculture * 100 / total))
        game.industryShare = max(30, min(60, industry * 100 / total))
        game.servicesShare = 100 - game.agricultureShare - game.industryShare

        // Process detailed sector performance
        processSectorPerformance(game: game)
    }

    /// Where a sector is heading this turn: the levels its production, morale
    /// and efficiency drift toward, and the investment it will hold after
    /// this turn's inflow and depreciation. Pure — the Gosplan screens show
    /// the same numbers the turn applies.
    struct SectorOutlook {
        var productionTarget: Int
        var moraleTarget: Int
        var efficiencyTarget: Int
        var investment: Int
        var investmentInflow: Int
        var investmentDepreciation: Int
        /// The ministry's own per-turn push on efficiency (0 with no board).
        var ministerEfficiencyDrift: Int
    }

    func sectorOutlook(for sector: EconomicSector, game: Game) -> SectorOutlook {
        let current = game.sectorPerformance(for: sector)
        let focus = game.activeFocus(for: sector)
        let ministry = MinistryEconomy.effect(for: sector, in: game)
        let base = BalanceConfig.sectorTargetBase

        // Investment: a real inflow — a share of base revenue plus the focus
        // upkeep the treasury pays — of which the ministry lands its share;
        // depreciation eats a fixed fraction of the stock.
        let rawInflow = calculateBaseStateRevenue(game: game) * BalanceConfig.sectorInvestmentRevenueSharePercent / 100
            + max(0, focus?.treasuryCostPerTurn ?? 0) * BalanceConfig.sectorInvestmentPerUpkeepPoint
        let inflow = rawInflow * (ministry?.investmentPercent ?? 100) / 100
        let depreciation = max(1, current.investmentLevel / BalanceConfig.sectorInvestmentDepreciationDivisor)
        let investment = max(0, min(100, current.investmentLevel + inflow - depreciation))

        var policyProduction = 0
        var policyEfficiency = 0
        applySectorPolicyEffects(game: game, sector: sector, productionChange: &policyProduction, efficiencyChange: &policyEfficiency)

        var production = BalanceConfig.sectorProductionTargetBase
            + (focus?.sectorProductionModifier ?? 0) * BalanceConfig.sectorFocusProductionScale
            + (investment - base) / BalanceConfig.sectorInvestmentProductionDivisor
            + (current.efficiency - base) / BalanceConfig.sectorEfficiencyProductionDivisor
            + policyProduction * BalanceConfig.sectorPolicyTargetScale
        for dependency in sector.dependencies {
            production += (game.sectorPerformance(for: dependency).actualOutput - base) / BalanceConfig.sectorDependencyDivisor
        }
        // Inputs the supply chain could not deliver last turn idle the plant.
        if let satisfaction = game.lastSupplyChainResult?.shortfallBySector[sector.rawValue] {
            production -= (100 - satisfaction) / BalanceConfig.sectorSupplyShortfallDivisor
        }

        // Morale follows the sector's constituency's private support (design
        // §2.5): the public number's anchor plus the movement of the
        // constituency's real support, less withdrawal. Equal to
        // popularSupport until the Ledgers lane fills it.
        var morale = base + (focus?.sectorMoraleModifier ?? 0)
            + (SocietyService.shared.sectorMoraleBasis(for: sector, game: game) - base) / BalanceConfig.sectorMoraleSupportDivisor
        if game.stability <= 40 {
            morale -= BalanceConfig.sectorMoraleInstabilityPenalty
        }

        var efficiency = base + (focus?.sectorEfficiencyModifier ?? 0)
            + (investment - base) / BalanceConfig.sectorInvestmentEfficiencyDivisor
            + policyEfficiency * BalanceConfig.sectorPolicyTargetScale
        // Nationalization's bureaucratic drag is permanent: it lowers where
        // the sector settles, not just this turn's figure.
        if game.flags.contains(EconomicActionService.shared.nationalizedSectorFlag(for: sector)) {
            efficiency += BalanceConfig.nationalizedSectorEfficiencyPenalty
        }

        return SectorOutlook(
            productionTarget: max(0, min(100, production)),
            moraleTarget: max(0, min(100, morale)),
            efficiencyTarget: max(0, min(100, efficiency)),
            investment: investment,
            investmentInflow: inflow,
            investmentDepreciation: depreciation,
            ministerEfficiencyDrift: ministry?.efficiencyDrift ?? 0
        )
    }

    /// One turn's move toward a target: a quarter of the gap, rounded.
    private func driftStep(from current: Int, to target: Int) -> Int {
        Int((Double(target - current) / Double(BalanceConfig.sectorDriftDivisor)).rounded())
    }

    /// Process each sector's performance. Steady state: production, morale
    /// and efficiency each close part of the gap to the sector's outlook
    /// every turn, and the ministry pushes efficiency on top. The focus
    /// modifiers set where a sector settles; they used to be added every
    /// turn, so half the focuses collapsed into sector crisis and the rest
    /// pinned at 100 (engine audit 2026-10).
    private func processSectorPerformance(game: Game) {
        for sector in EconomicSector.allCases {
            advanceSector(sector, game: game)
            let focus = game.activeFocus(for: sector)

            if let focus, focus.treasuryCostPerTurn != 0 {
                game.applyStat("treasury", change: -focus.treasuryCostPerTurn)
            }

            // Sector output affects national economy (shaped by active focus)
            let newPerf = game.sectorPerformance(for: sector)
            applySectorToNationalEconomy(game: game, sector: sector, performance: newPerf, focus: focus)
        }
    }

    /// One turn of a sector's own dynamics: each metric drifts toward its
    /// outlook, the ministry pushes efficiency, investment takes its inflow
    /// and depreciation.
    private func advanceSector(_ sector: EconomicSector, game: Game) {
        let current = game.sectorPerformance(for: sector)
        let outlook = sectorOutlook(for: sector, game: game)
        game.updateSector(
            sector,
            production: current.productionLevel + driftStep(from: current.productionLevel, to: outlook.productionTarget),
            investment: outlook.investment,
            morale: current.workerMorale + driftStep(from: current.workerMorale, to: outlook.moraleTarget),
            efficiency: current.efficiency + driftStep(from: current.efficiency, to: outlook.efficiencyTarget)
                + outlook.ministerEfficiencyDrift
        )
    }

    /// Start a new game's sectors at their steady state. The economy the
    /// player inherits has been running for years; without this every sector
    /// spent the opening turns climbing from 50 and every focus paid half.
    /// Sector dynamics only — no treasury, no national effects, no RNG.
    func settleSectors(game: Game) {
        for _ in 0..<BalanceConfig.sectorSettleTurns {
            for sector in EconomicSector.allCases {
                advanceSector(sector, game: game)
            }
        }
    }

    /// Ministries pad their sectors' returns the way governors pad their
    /// regions': corrupt or incompetent ministers more often, and every
    /// ministry more under a planning chief who sets targets nobody can meet
    /// honestly. The padding flatters the Five-Year Plan review until it is
    /// exposed. A vacant ministry has nobody to pad.
    private func processMinistryPadding(game: Game) {
        guard NomenklaturaService.shared.board(in: game) != nil else { return }
        let pressure = MinistryEconomy.gosplanPressure(in: game)
        var rng = game.rng
        defer { game.rng = rng }

        for sector in EconomicSector.allCases {
            var distortion = game.sectorDistortion(for: sector)
            if let ministry = MinistryEconomy.effect(for: sector, in: game), !ministry.isVacant,
               Int.random(in: 1...100, using: &rng) <= ministry.paddingChance + pressure {
                distortion += Int.random(in: 1...2, using: &rng)
                game.setSectorDistortion(distortion, for: sector)
            }

            if distortion >= GrowthTournament.shockThreshold,
               Int.random(in: 1...100, using: &rng) <= GrowthTournament.shockChancePercent {
                applyMinistryPaddingShock(game: game, sector: sector, distortion: distortion)
            }
        }
    }

    private func applyMinistryPaddingShock(game: Game, sector: EconomicSector, distortion: Int) {
        game.applySectorChange(sector, productionChange: -distortion)
        game.applyStat("treasury", change: -distortion / BalanceConfig.statShockTreasuryDivisor)
        game.applyStat("stability", change: BalanceConfig.ministryPaddingShockStability)
        game.setSectorDistortion(0, for: sector)

        let postId = MinistryEconomy.postId(for: sector)
        let ministry = NomenklaturaCatalog.post(postId)?.title ?? "the ministry"
        let summary = "The \(sector.displayName.lowercased()) returns filed by \(ministry) were fiction: \(distortion) points of output that existed only in the reports. The plan figures are restated, the shortfall lands at once, and the questions start with whoever signed them."
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = 7
        event.details = ["kind": "ministry_padding_exposed", "sector": sector.rawValue, "postId": postId]
        game.events.append(event)
        game.variables["press_domestic_flash"] = "statistics_scandal"
    }

    /// Apply policy effects to specific sectors
    private func applySectorPolicyEffects(game: Game, sector: EconomicSector, productionChange: inout Int, efficiencyChange: inout Int) {
        switch sector {
        case .agriculture:
            // Collectivization policy affects agriculture
            if let slot = game.policySlot(withId: "economy_private_enterprise") {
                if slot.currentOptionId == "private_prohibited" {
                    efficiencyChange -= 2  // Collectivized agriculture less efficient
                } else if slot.currentOptionId == "private_small_plots" {
                    efficiencyChange += 2  // Private plots boost agriculture
                    productionChange += 1
                }
            }

        case .heavyIndustry:
            // Central planning favors heavy industry
            if game.currentEconomicSystem == .commandEconomy {
                productionChange += 2  // State priority
            }

        case .lightIndustry:
            // Market mechanisms help consumer goods
            if let slot = game.policySlot(withId: "economy_price_controls") {
                if slot.currentOptionId == "price_market_signals" {
                    efficiencyChange += 2
                    productionChange += 1
                } else if slot.currentOptionId == "price_full_control" {
                    productionChange -= 2  // Shortages from price controls
                }
            }

        case .defense:
            // Military loyalty affects defense production
            if game.militaryLoyalty >= 70 {
                efficiencyChange += 1
            }

        case .energy, .mining:
            // Regional industrial capacity affects extraction industries
            let totalRegionalIndustry = game.regions.reduce(0) { $0 + $1.industrialCapacity }
            if totalRegionalIndustry >= 60 {
                productionChange += 1
            } else if totalRegionalIndustry <= 30 {
                productionChange -= 1
            }

        case .construction:
            // Treasury affects state construction projects
            if game.treasury >= 70 {
                productionChange += 2
            } else if game.treasury <= 30 {
                productionChange -= 2
            }

        case .transport:
            // Foreign trade policy affects transport
            if let slot = game.policySlot(withId: "economy_foreign_trade") {
                if slot.currentOptionId == "trade_joint_ventures" {
                    productionChange += 1  // More goods to move
                }
            }
        }
    }

    /// A per-turn sector or regional effect on a national stat. Industrial
    /// output is a reading of the industrial sectors, not a stock, so its
    /// effects collect into the turn's pull (settleIndustrialOutput).
    private func applyNationalEffect(_ stat: String, change: Int, game: Game) {
        if stat == "industrialOutput" {
            industrialPull += change
        } else {
            game.applyStat(stat, change: change)
        }
    }

    /// The sectors national industrial output reads (primary or secondary effect).
    static let industrialSectors: [EconomicSector] = [.heavyIndustry, .energy, .mining, .transport]

    /// Where national industrial output settles: the industrial sectors' mean
    /// output, shifted by the turn's pull. Pure, so the forecast can show it.
    func industrialOutputTarget(game: Game, pull: Int) -> Int {
        let outputs = Self.industrialSectors.map { game.sectorPerformance(for: $0).actualOutput }
        let reading = outputs.reduce(0, +) / max(1, outputs.count)
        return max(0, min(100, reading + pull * BalanceConfig.industrialPullScale))
    }

    /// One turn's move of national industrial output toward its target.
    /// Events and decrees still move the figure directly; the drift then
    /// brings it back toward what the economy actually produces.
    private func settleIndustrialOutput(game: Game) {
        game.setIntVariable(Self.industrialPullKey, industrialPull)
        let target = industrialOutputTarget(game: game, pull: industrialPull)
        let step = driftStep(from: game.industrialOutput, to: target)
        if step != 0 {
            game.applyStat("industrialOutput", change: step)
        }
        industrialPull = 0
    }

    static let industrialPullKey = "industrial_pull"

    /// Apply sector output to national economic indicators, shaped by the active focus
    private func applySectorToNationalEconomy(game: Game, sector: EconomicSector, performance: SectorPerformance, focus: SectorFocus? = nil) {
        let output = performance.actualOutput

        // Positive focus effects scale with output; negative effects always apply
        if let focus {
            for (stat, change) in focus.effects {
                if change > 0 {
                    if output >= 70 {
                        applyNationalEffect(stat, change: change, game: game)
                    } else if output >= 50 {
                        applyNationalEffect(stat, change: max(1, change / 2), game: game)
                    }
                } else if change < 0 {
                    applyNationalEffect(stat, change: change, game: game)
                }
            }
        } else {
            if output >= 70 {
                applyNationalEffect(sector.primaryEffect, change: 1, game: game)
            } else if output <= 30 {
                applyNationalEffect(sector.primaryEffect, change: -1, game: game)
            }

            if output >= 85 {
                applyNationalEffect(sector.secondaryEffect, change: 1, game: game)
            } else if output <= 20 {
                applyNationalEffect(sector.secondaryEffect, change: -1, game: game)
            }
        }

        // Sector collapse triggers crisis flag
        if output <= 15 {
            let crisisFlag = "sector_crisis_\(sector.rawValue)"
            if !game.flags.contains(crisisFlag) {
                game.flags.append(crisisFlag)
            }
        }
    }

    // MARK: - Regional Economic Processing

    /// Process all regional economies and their impact on national indicators
    private func processRegionalEconomies(game: Game) {
        #if DEBUG
        print("[Economy] Processing regional economies for \(game.regions.count) regions")
        #endif

        // A seceded region no longer contributes to (or drains) the national economy.
        for region in game.regions where region.status != .seceded {
            // 1. Process this region's economy
            processRegionEconomy(region: region, game: game)

            // 2. Apply regional contribution to national economy
            applyRegionToNational(region: region, game: game)

            // 3. Apply national conditions to region
            applyNationalToRegion(region: region, game: game)
        }

        // 4. Calculate aggregate regional effects
        calculateAggregateRegionalEffects(game: game)
    }

    /// Process individual region's economic performance
    private func processRegionEconomy(region: Region, game: Game) {
        // Regional economic drift based on type and conditions
        var industryChange = 0
        var agricultureChange = 0
        var infrastructureChange = 0

        // 1. Regional type affects base performance
        switch region.type {
        case .industrial:
            industryChange += 1
            agricultureChange -= 1
        case .agricultural:
            agricultureChange += 1
            industryChange -= 1
        case .extractive:
            industryChange += 1
            // Natural resource regions support industry
        case .border:
            // Border regions maintain military focus
            industryChange -= 1
        case .capital:
            industryChange += 1
            infrastructureChange += 1
        case .autonomous:
            // Autonomous regions have their own dynamics
            break
        case .coastal:
            industryChange += 1
            // Trade access boosts industry
        }

        // 2. Party control affects economic efficiency
        if region.partyControl >= 80 {
            industryChange += 1  // Strong organization helps
        } else if region.partyControl <= 30 {
            industryChange -= 2  // Weak control hurts productivity
            agricultureChange -= 1
        }

        // 3. Effort affects output (design §2.5): what people put in follows
        // their private support, not the loyalty they profess. Equal to
        // popularLoyalty at bootstrap.
        let effort = SocietyService.shared.effort(regionId: region.regionId, game: game)
        if effort >= 70 {
            industryChange += 1
            agricultureChange += 1
        } else if effort <= 30 {
            industryChange -= 2  // Workers resist
            agricultureChange -= 2
        }

        // 4. Infrastructure affects everything
        if region.infrastructureQuality >= 70 {
            industryChange += 1
            agricultureChange += 1
        } else if region.infrastructureQuality <= 30 {
            industryChange -= 2
            agricultureChange -= 1
        }

        // 5. National policies affect regions
        if game.currentEconomicSystem == .commandEconomy {
            industryChange += 1  // Central direction helps industry
            agricultureChange -= 1  // But hurts agriculture
        } else if game.currentEconomicSystem == .marketSocialism {
            agricultureChange += 1  // Market incentives help farming
        }

        // 6. Apply changes with dampening to prevent wild swings
        region.industrialCapacity = max(10, min(100, region.industrialCapacity + industryChange / 2))
        region.agriculturalOutput = max(10, min(100, region.agriculturalOutput + agricultureChange / 2))

        // Infrastructure decays slowly without investment
        if region.infrastructureQuality > 50 {
            infrastructureChange -= 1
        }
        region.infrastructureQuality = max(10, min(100, region.infrastructureQuality + infrastructureChange / 2))
    }

    /// Apply region's economic output to national indicators
    private func applyRegionToNational(region: Region, game: Game) {
        let contribution = region.economicContribution
        let scaleFactor = Double(contribution) / 100.0

        // Large/important regions have more impact
        if contribution >= 15 {
            // Major economic region
            if region.industrialCapacity >= 70 {
                applyNationalEffect("industrialOutput", change: 1, game: game)
            } else if region.industrialCapacity <= 30 {
                applyNationalEffect("industrialOutput", change: -1, game: game)
            }

            if region.agriculturalOutput >= 70 {
                game.applyStat("foodSupply", change: 1)
            } else if region.agriculturalOutput <= 30 {
                game.applyStat("foodSupply", change: -1)
            }
        }

        // Regional instability affects national stability
        if region.status.severity >= 2 {
            let stabilityPenalty = Int(Double(region.status.severity) * scaleFactor * 2)
            game.applyStat("stability", change: -stabilityPenalty)
        }

        // Regional resource output affects treasury
        if region.naturalResources >= 70 {
            let resourceBonus = Int(scaleFactor * 2)
            game.applyStat("treasury", change: resourceBonus)
        }
    }

    /// Apply national economic conditions to a region
    private func applyNationalToRegion(region: Region, game: Game) {
        // National prosperity lifts all regions
        if game.gdpIndex >= 110 {
            region.industrialCapacity = min(100, region.industrialCapacity + 1)
            region.infrastructureQuality = min(100, region.infrastructureQuality + 1)
        } else if game.gdpIndex <= 80 {
            region.industrialCapacity = max(10, region.industrialCapacity - 1)
        }

        // National food and prices used to move regional loyalty here. Food
        // and prices are already in society's grievance, and popularLoyalty
        // now follows the region's expressed support through the loyalty
        // ledger (design §2.5), so those writes are gone. Hunger still feeds
        // the wish to go it alone.
        if game.foodSupply <= 30 {
            region.autonomyDesire = min(100, region.autonomyDesire + 1)
        }

        // National stability affects regions
        if game.stability >= 70 {
            region.partyControl = min(100, region.partyControl + 1)
        } else if game.stability <= 30 {
            region.partyControl = max(0, region.partyControl - 2)
            region.autonomyDesire = min(100, region.autonomyDesire + 2)
        }
    }

    /// Calculate aggregate effects of all regions on national economy
    private func calculateAggregateRegionalEffects(game: Game) {
        guard !game.regions.isEmpty else { return }

        // Calculate average regional health
        let totalIndustrial = game.regions.reduce(0) { $0 + $1.industrialCapacity }
        let totalAgricultural = game.regions.reduce(0) { $0 + $1.agriculturalOutput }
        let totalInfrastructure = game.regions.reduce(0) { $0 + $1.infrastructureQuality }
        let regionCount = game.regions.count

        let avgIndustrial = totalIndustrial / regionCount
        let avgAgricultural = totalAgricultural / regionCount
        let avgInfrastructure = totalInfrastructure / regionCount

        // Strong regional infrastructure boosts GDP
        if avgInfrastructure >= 70 {
            game.applyStat("gdpIndex", change: 1)
        } else if avgInfrastructure <= 30 {
            game.applyStat("gdpIndex", change: -1)
        }

        // Count crisis regions (a seceded one is gone, not in crisis; the
        // same count as RegionSecessionService.processCascadeEffects).
        let crisisRegions = game.regions.filter { $0.status != .seceded && $0.status.severity >= 2 }.count
        if crisisRegions >= BalanceConfig.widespreadCrisisRegionCount {
            // NOTE: Stability penalty for widespread regional crisis is handled by
            // RegionSecessionService.processCascadeEffects() to avoid double-penalizing.
            // EconomyService only applies the elite loyalty and flag effects here.
            game.applyStat("eliteLoyalty", change: -2)
            if !game.flags.contains("regional_crisis_widespread") {
                game.flags.append("regional_crisis_widespread")
            }
        }

        // Count highly productive regions
        let productiveRegions = game.regions.filter { $0.industrialCapacity >= 70 || $0.agriculturalOutput >= 70 }.count
        if productiveRegions >= game.regions.count / 2 {
            game.applyStat("treasury", change: 2)
        }

        #if DEBUG
        print("[Economy] Regional averages - Industry: \(avgIndustrial), Agriculture: \(avgAgricultural), Infrastructure: \(avgInfrastructure)")
        #endif
    }

    /// Check for and create economic crisis events.
    ///
    /// Full penalties fire only on crisis ONSET; while the condition persists a
    /// reduced (~1/3) tick applies instead, and the crisis's own trigger stat is
    /// excluded from the recurring drain — otherwise the crisis re-deepens the
    /// very condition that triggered it every turn (e.g. harvestFailure draining
    /// -15 foodSupply/turn while foodSupply <= 30) and recovery is impossible.
    private func checkForEconomicCrisis(game: Game) {
        let currentCrisis: EconomicCrisisType? = game.hasEconomicCrisis
            ? game.currentEconomicCrisisType
            : nil

        // Clear a type's flag only when its underlying CONDITION has resolved,
        // so a re-trigger fires full onset effects again. Clearing merely
        // because the type isn't the current (single, most-severe) crisis would
        // make a still-true lower-severity crisis (e.g. harvestFailure while a
        // more severe crisis takes priority) re-fire FULL onset — including its
        // trigger-stat hit — every time it unmasks.
        let trueConditions = Set(game.currentEconomicCrises)
        for type in EconomicCrisisType.allCases where !trueConditions.contains(type) {
            let key = "economic_crisis_active_\(type.rawValue)"
            if game.intVariable(key) != 0 {
                game.setIntVariable(key, 0)
            }
        }

        guard let crisisType = currentCrisis else { return }

        let activeKey = "economic_crisis_active_\(crisisType.rawValue)"
        let isOnset = game.intVariable(activeKey) == 0
        if isOnset {
            game.setIntVariable(activeKey, 1)
        }

        #if DEBUG
        print("[Economy] CRISIS \(isOnset ? "ONSET" : "ONGOING"): \(crisisType.displayName)")
        #endif

        // Full onset effects per type, plus the stat whose threshold defines the
        // crisis (excluded from the ongoing tick).
        //
        // Shortages, prices, food and jobs reach the public once (design
        // §2.5, §8.2.5 rule 1): through the society step's stress indices
        // (shelves and prices, food, jobs) → grievance → real → expressed
        // support. So the four crises that ARE those conditions — shortage,
        // hyperinflation, harvestFailure, laborUnrest — no longer write
        // popularSupport, at onset or on the ongoing tick; the public ledger
        // would otherwise fold the same hunger in a second time (a −5 a turn
        // harvest tick settles at a publicShock of about −50). Their
        // stability, treasury, output and food terms stay.
        let effects: [(stat: String, change: Int)]
        let triggerStat: String?
        switch crisisType {
        case .shortage:
            // Consumer goods unavailable (triggered by sector output, not a stat)
            effects = [("stability", -3)]
            triggerStat = nil
        case .hyperinflation:
            // Currency collapse - most severe
            effects = [("stability", -12), ("treasury", -10)]
            triggerStat = "inflationRate"
        case .bankRun:
            // Financial panic
            effects = [("treasury", -20), ("eliteLoyalty", -10), ("stability", -5)]
            triggerStat = "treasury"
        case .harvestFailure:
            // Agricultural crisis
            effects = [("stability", -8), ("foodSupply", -15)]
            triggerStat = "foodSupply"
        case .industrialCollapse:
            // Factory closures
            effects = [("treasury", -15), ("industrialOutput", -10), ("stability", -5)]
            triggerStat = "gdpIndex"
        case .tradeBlockade:
            // External trade cut off
            effects = [("treasury", -12), ("industrialOutput", -5)]
            triggerStat = "tradeBalance"
        case .laborUnrest:
            // Strikes and work stoppages. Society raises the strikes
            // themselves from the jobs index (§2.6); the old popularSupport +3
            // ("workers feel empowered") was a jobs condition reaching the
            // public twice.
            effects = [("stability", -10), ("industrialOutput", -8)]
            triggerStat = "unemploymentRate"
        case .blackMarket:
            // Underground economy - lost tax revenue
            effects = [("stability", -5), ("treasury", -8)]
            triggerStat = "inflationRate"
        }

        for (stat, change) in effects {
            if isOnset {
                game.applyStat(stat, change: change)
            } else {
                guard stat != triggerStat else { continue }
                let reduced = Int((Double(change) / BalanceConfig.crisisOngoingTickDivisor).rounded())
                if reduced != 0 {
                    game.applyStat(stat, change: reduced)
                }
            }
        }
    }

    /// Process foreign country economies each turn with full interoperability
    func processForeignEconomies(game: Game) {
        #if DEBUG
        print("[Economy] Processing foreign economies for \(game.foreignCountries.count) countries")
        #endif

        var rng = game.rng
        defer { game.rng = rng }

        for country in game.foreignCountries {
            // 1. Process the country's internal economy
            country.processEconomicTurn(using: &rng)

            // 2. Apply player's economy effects on this country
            applyPlayerEconomyEffects(from: game, to: country)

            // 3. Apply this country's economy effects on player
            applyForeignEconomyEffects(from: country, to: game)

            // 4. Check for economic reform triggers
            checkForeignEconomicReforms(country: country, game: game, using: &rng)

            // 5. Check for crisis contagion
            checkEconomicContagion(from: country, to: game, using: &rng)
        }

        // 6. Calculate global economic trend
        updateGlobalEconomicTrend(game: game)
    }

    /// Player's economic performance affects trading partners
    private func applyPlayerEconomyEffects(from game: Game, to country: ForeignCountry) {
        // Only allies and neutral countries are affected
        guard country.relationshipScore > -30 else { return }

        // Strong player economy helps trading partners
        if game.gdpIndex >= 110 && country.hasTreaty(of: .tradeAgreement) {
            country.applyGDPGrowthChange(1)
        }

        // Player recession hurts trade partners
        if game.isInRecession && country.hasTreaty(of: .tradeAgreement) {
            country.applyGDPGrowthChange(-1)
        }

        // Aid packages boost receiving country
        if country.hasTreaty(of: .aidPackage) {
            country.applyGDPGrowthChange(2)
            country.applyUnemploymentChange(-1)
        }
    }

    /// Foreign country's economy affects player
    private func applyForeignEconomyEffects(from country: ForeignCountry, to game: Game) {
        // Socialist bloc allies' performance affects our economy
        if country.politicalBloc == .socialist && country.relationshipScore > 30 {
            // Strong ally economies help us
            if country.gdpGrowth >= 5 {
                game.applyStat("gdpIndex", change: 1)
            }

            // Ally in crisis hurts us
            if country.hasEconomicCrisis {
                game.applyStat("gdpIndex", change: -1)
                game.applyStat("treasury", change: -2)  // Aid obligations
            }
        }

        // Major trading partner's economic health affects trade balance
        if country.hasTreaty(of: .tradeAgreement) {
            if country.gdpGrowth <= -3 {
                // Partner in recession = reduced exports
                game.tradeBalance = max(-30, game.tradeBalance - 2)
            } else if country.gdpGrowth >= 5 {
                // Thriving partner = increased exports
                game.tradeBalance = min(30, game.tradeBalance + 1)
            }
        }

        // Economic powerhouse countries affect global conditions
        if country.economicPower >= 80 {
            // Superpower or major-power economic shifts affect us
            if country.hasEconomicCrisis {
                game.applyStat("stability", change: -2)  // Global uncertainty
            }
        }
    }

    /// Check if foreign country triggers economic reform
    private func checkForeignEconomicReforms(country: ForeignCountry, game: Game, using rng: inout SeededRNG) {
        // Countries in crisis may reform
        guard country.hasReformPressure else { return }

        // Roll for reform (higher tendency = higher chance)
        let reformChance = country.economicReformTendency + (country.consecutiveGDPDeclines * 10)
        let roll = Int.random(in: 0...100, using: &rng)

        if roll < reformChance {
            let currentSystem = country.currentEconomicSystem
            let newSystem = determineEconomicReform(from: currentSystem, for: country, using: &rng)

            if newSystem != currentSystem {
                country.changeEconomicSystem(to: newSystem)

                #if DEBUG
                print("[Economy] \(country.name) reformed from \(currentSystem.displayName) to \(newSystem.displayName)")
                #endif
            }
        }
    }

    /// Determine what economic system a country reforms to
    private func determineEconomicReform(from current: EconomicSystemType, for country: ForeignCountry, using rng: inout SeededRNG) -> EconomicSystemType {
        switch current {
        case .commandEconomy:
            // Command economies can liberalize
            return .marketSocialism

        case .cronyCapitalism:
            // Crony capitalism can reform toward free market or mixed
            return Bool.random(using: &rng) ? .mixedEconomy : .freeMarket

        case .freeMarket:
            // Free market in crisis may adopt more state control
            return .mixedEconomy

        case .mixedEconomy:
            // Mixed can go either direction based on government type
            if country.governmentType == .communistState || country.governmentType == .socialistRepublic {
                return .marketSocialism
            } else {
                return Bool.random(using: &rng) ? .freeMarket : .mixedEconomy
            }

        case .marketSocialism:
            // Market socialism can revert to command or liberalize further
            return Bool.random(using: &rng) ? .commandEconomy : .mixedEconomy
        }
    }

    /// Economic crisis contagion - crisis in one country can spread
    private func checkEconomicContagion(from country: ForeignCountry, to game: Game, using rng: inout SeededRNG) {
        guard country.hasEconomicCrisis else { return }
        guard country.relationshipScore > -50 else { return }  // Must have some connection

        // Calculate contagion risk
        var contagionRisk = 0

        // Geographic proximity increases risk
        if country.borderingRegionId != nil {
            contagionRisk += 15
        }

        // Trade ties increase risk
        if country.hasTreaty(of: .tradeAgreement) {
            contagionRisk += 20
        }

        // Same political bloc increases risk
        if country.politicalBloc == .socialist {
            contagionRisk += 10
        }

        // Large economy = more impact
        contagionRisk += country.economicPower / 10

        // Roll for contagion
        let roll = Int.random(in: 0...100, using: &rng)
        if roll < contagionRisk {
            // Contagion effect - minor economic impact
            game.applyStat("stability", change: -1)

            // Specific crisis types have specific contagion effects
            if country.gdpGrowth <= -5 {
                game.applyStat("gdpIndex", change: -1)
            }
            if country.countryInflationRate >= 30 {
                game.applyInflationChange(1)
            }

            #if DEBUG
            print("[Economy] Economic contagion from \(country.name) affecting PSR")
            #endif
        }
    }

    /// Update global economic trend based on all foreign economies
    private func updateGlobalEconomicTrend(game: Game) {
        var totalGrowth = 0
        var crisisCount = 0
        var boomCount = 0

        for country in game.foreignCountries {
            totalGrowth += country.gdpGrowth

            if country.hasEconomicCrisis { crisisCount += 1 }
            if country.gdpGrowth >= 5 { boomCount += 1 }
        }

        let countryCount = max(1, game.foreignCountries.count)
        let averageGrowth = totalGrowth / countryCount

        // Global recession affects everyone
        if averageGrowth < 0 && crisisCount >= 3 {
            if !game.flags.contains("global_recession") {
                game.flags.append("global_recession")
                game.applyStat("gdpIndex", change: -3)
                game.applyStat("treasury", change: -5)

                #if DEBUG
                print("[Economy] Global recession triggered")
                #endif
            }
        } else if game.flags.contains("global_recession") && averageGrowth > 2 {
            // Recovery from global recession
            game.flags.removeAll { $0 == "global_recession" }

            #if DEBUG
            print("[Economy] Global recession ended")
            #endif
        }

        // Global boom benefits everyone
        if averageGrowth >= 4 && boomCount >= 4 {
            if !game.flags.contains("global_boom") {
                game.flags.append("global_boom")
                game.applyStat("gdpIndex", change: 2)

                #if DEBUG
                print("[Economy] Global economic boom")
                #endif
            }
        } else if game.flags.contains("global_boom") && averageGrowth < 2 {
            game.flags.removeAll { $0 == "global_boom" }
        }
    }

    // MARK: - Foreign loans (removed)

    // EconomyService no longer processes foreign loans, and the `LoanSource`
    // lender catalog is gone (design §10.4.5). `ForeignLoan` and
    // `Game.foreignLoansData` stay only for the stored schema; crisis borrowing
    // lives on the Crisis Panel.
}
