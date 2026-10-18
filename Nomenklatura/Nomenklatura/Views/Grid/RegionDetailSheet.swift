//
//  RegionDetailSheet.swift
//  Nomenklatura
//
//  One region (design §7.1.6): status AS REPORTED, partyControl,
//  popularLoyalty, autonomyDesire and secession progress; the first
//  secretary with stance and BARON badge; coverage by layer from the
//  opening inputs scaled by the zone's mix; known incidents; the segment
//  mix; and the two region interventions, offered only while the reported
//  status is unrest or worse, once per region every
//  gridRegionInterventionCooldownTurns, for 1 AP plus the service's own
//  costs.
//

import SwiftUI

struct RegionDetailSheet: View {
    @Bindable var game: Game
    let regionId: String

    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss
    @State private var deployLevel: DeploymentLevel = .minimal
    @State private var notice: String?

    private var region: Region? {
        game.regions.first { $0.regionId == regionId }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                if let region {
                    content(region)
                        .padding(20)
                } else {
                    Text("This region is not in the game.")
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                        .padding(40)
                }
            }
            .background(theme.parchment)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(theme.sovietRed)
                }
            }
        }
    }

    private func content(_ region: Region) -> some View {
        let readings = GridReadings(game: game)
        let secretary = GridRegions.firstSecretary(for: regionId, game: game)
        let incidents = readings.knownIncidents(sinceTurn: readings.turn - BalanceConfig.gridSparklineTurns, regionId: regionId)

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("REGION")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(2)
                    .foregroundColor(theme.sovietRed)
                HStack(spacing: 10) {
                    Text(region.name.uppercased())
                        .font(.system(size: 18, weight: .black, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)
                    GridRegions.statusBadge(region.status)
                    ReportedLabel()
                }
                Text("\(region.type.displayName) · \(region.population)M")
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.inkGray)
            }

            block("The first secretary's report", chip: "Regional report") {
                if let report = readings.regionalReport(regionId: regionId) {
                    EstimateBar(bands: [report], showChips: true)
                    Text("\(readings.ageText(report).uppercased()) · \(report.biasNote)")
                        .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("No report filed yet.")
                        .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.inkLight)
                }
            }

            block("Standing", chip: "Game stats") {
                statRow("Party control", value: region.partyControl)
                statRow("Popular loyalty", value: region.popularLoyalty)
                statRow("Autonomy desire", value: region.autonomyDesire, inverted: true)
                statRow("Secession progress", value: region.secessionProgress, inverted: true)
            }

            block("Returns", chip: "As reported · audits on the Plan tab") {
                let lastAudit = game.intVariable("audit_turn_\(regionId)")
                HStack(spacing: 8) {
                    Text("REPORTED GROWTH \(game.reportedContribution(for: region))%")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkBlack)
                    Spacer()
                    ReportedLabel()
                }
                Text(lastAudit > 0
                     ? "Last audited T\(lastAudit). Padding since then is invisible until the next audit."
                     : "Never audited. The center believes these figures because it has no others.")
                    .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                    .fixedSize(horizontal: false, vertical: true)
            }

            block("First secretary", chip: "The board") {
                if let secretary {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(GridRegions.stanceColor(secretary.stance, theme: theme))
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(theme.inkGray.opacity(0.5), lineWidth: secretary.holder == nil ? 1 : 0))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(secretary.holder?.name ?? "Vacant")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkBlack)
                            Text(secretary.post.title)
                                .font(.system(size: 8, design: .serif))
                                .italic()
                                .foregroundColor(theme.inkGray)
                        }
                        Spacer()
                        if let stance = secretary.stance {
                            Text(stance.displayName)
                                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                                .foregroundColor(GridRegions.stanceColor(stance, theme: theme))
                        }
                        if secretary.isBaron {
                            Text("BARON")
                                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                                .foregroundColor(theme.stampRed)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .overlay(Rectangle().stroke(theme.stampRed, lineWidth: 1))
                        }
                    }
                    if let governor = region.governor {
                        Text("Governor competence \(governor.competence) · corruption \(governor.corruption) · reliability \(GrowthTournament.reliabilityLabel(for: governor).lowercased())")
                            .font(.system(size: 8, design: .serif))
                            .italic()
                            .foregroundColor(theme.inkLight)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("No committee post is tied to this region.")
                        .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.inkLight)
                }
            }

            block("Coverage", chip: "Own · as reported") {
                let coverage = GridRegions.reportedCoverage(regionId: regionId)
                let reach = GridRegions.reportedGridReach(regionId: regionId)
                EstimateBar(reported: coverage, showChips: false)
                HStack {
                    Text("COVERAGE \(Int(coverage.rounded())) · GRID REACH \(Int(reach.rounded()))")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkBlack)
                    Spacer()
                    ReportedLabel()
                }
                VStack(spacing: 3) {
                    ForEach(LayerId.allCases, id: \.rawValue) { layer in
                        HStack(spacing: 6) {
                            Text(layer.displayName.uppercased())
                                .font(.system(size: 7, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkGray)
                                .frame(width: 70, alignment: .leading)
                            HStack(spacing: 2) {
                                ForEach(0..<4, id: \.self) { pip in
                                    Rectangle()
                                        .fill(pip < layer.openingLevel ? theme.inkBlack : theme.borderTan)
                                        .frame(width: 10, height: 5)
                                }
                            }
                            Text("LEVEL \(layer.openingLevel) · NATIONAL")
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.inkLight)
                            Spacer()
                        }
                    }
                }
                Text("Zone priority and the real figure after a Grid Inspection arrive with the surveillance phase.")
                    .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                    .fixedSize(horizontal: false, vertical: true)
            }

            block("Known incidents", chip: "Last \(BalanceConfig.gridSparklineTurns) turns") {
                if incidents.isEmpty {
                    Text("None the regime knows of.")
                        .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.inkLight)
                } else {
                    ForEach(incidents) { incident in
                        HStack(spacing: 8) {
                            Text("T\(incident.turn)")
                                .font(.system(size: 7, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkLight)
                                .frame(width: 26, alignment: .leading)
                            Text(incident.type.displayName.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkBlack)
                            Text("m\(incident.magnitude) · \(SegmentId(rawValue: incident.segment)?.displayName ?? incident.segment)")
                                .font(.system(size: 8, design: .serif))
                                .foregroundColor(theme.inkGray)
                            Spacer()
                            if incident.outcome == .suppressed {
                                Text("SUPPRESSED")
                                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                                    .foregroundColor(theme.stampRed)
                            }
                        }
                    }
                }
            }

            block("Who lives here", chip: "The segment mix") {
                if let mix = SocietyGeography.mix[regionId] {
                    ForEach(SegmentId.allCases, id: \.rawValue) { segment in
                        let share = mix[segment] ?? 0
                        HStack(spacing: 8) {
                            Text(segment.displayName.uppercased())
                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.inkGray)
                                .frame(width: 130, alignment: .leading)
                            GeometryReader { geometry in
                                Rectangle()
                                    .fill(theme.inkBlack.opacity(0.7))
                                    .frame(width: geometry.size.width * CGFloat(share / 100))
                            }
                            .frame(height: 6)
                            Text("\(Int(share.rounded()))%")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkBlack)
                                .frame(width: 32, alignment: .trailing)
                        }
                    }
                } else {
                    Text("No mix is recorded for this region.")
                        .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.inkLight)
                }
            }

            interventionsBlock(region)
        }
    }

    // MARK: Interventions (§7.1.6)

    private func interventionsBlock(_ region: Region) -> some View {
        let service = GridOrderService.shared
        let offered = GridRegions.interventionsOffered(for: region)
        let cooldown = service.interventionCooldownRemaining(regionId: regionId, game: game)
        let canPay = game.actionPoints >= BalanceConfig.gridRegionInterventionAP
        let available = service.interventionLockReason(regionId: regionId, game: game) == nil

        return block("Interventions", chip: "Attention · \(BalanceConfig.gridRegionInterventionAP) AP each") {
            if !offered {
                Text("Offered only while the reported status is unrest or worse.")
                    .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.inkLight)
            } else if cooldown > 0 {
                Text("COOLDOWN · \(cooldown) TURN\(cooldown == 1 ? "" : "S")")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundColor(theme.stampRed)
            } else if !canPay {
                Text("NO ACTION POINTS LEFT THIS TURN")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundColor(theme.stampRed)
            }

            if let notice {
                Text(notice)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.approvedGreen)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Deploy troops
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("DEPLOY TROOPS")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .tracking(0.5)
                        .foregroundColor(theme.inkBlack)
                    Spacer()
                    Picker("Level", selection: $deployLevel) {
                        ForEach(DeploymentLevel.allCases, id: \.rawValue) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                    .pickerStyle(.menu)
                    .font(.system(size: 8, design: .monospaced))
                    .tint(theme.inkBlack)
                }
                FourCostStrip(costs: deployCosts(deployLevel), levels: deployLevels(deployLevel), compact: true)
                confirmButton("SEND TROOPS · \(BalanceConfig.gridRegionInterventionAP) AP", enabled: available && region.status != .martial) {
                    guard service.deployTroops(regionId: regionId, level: deployLevel, game: game) else { return }
                    notice = "Troops sent: \(deployLevel.displayName). The first secretary's next report will read calmer."
                }
            }

            GridRule()

            // Martial law
            VStack(alignment: .leading, spacing: 8) {
                Text("MARTIAL LAW")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.inkBlack)
                FourCostStrip(costs: martialLawCosts(region),
                              levels: FourCostLevels(fiscal: 3, informational: 2, agent: 1, backlash: 3), compact: true)
                if region.status == .martial {
                    Text("Already under martial law. It lifts by itself once secession stands at zero long enough.")
                        .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                } else {
                    confirmButton("IMPOSE MARTIAL LAW · \(BalanceConfig.gridRegionInterventionAP) AP", enabled: available) {
                        guard service.imposeMartialLaw(regionId: regionId, game: game) else { return }
                        notice = "Martial law imposed. The grievance will outlast the order."
                    }
                }
            }
        }
    }

    private func deployCosts(_ level: DeploymentLevel) -> FourCosts {
        let fiscal: String
        let backlash: String
        switch level {
        case .minimal:
            fiscal = "Treasury −5."
            backlash = "Popular loyalty −3 here; injustice from a visible-repression impulse of intensity 6."
        case .moderate:
            fiscal = "Treasury −15."
            backlash = "Popular loyalty −8 here; world tension +5; intensity 8."
        case .overwhelming:
            fiscal = "Treasury −30; reputation −10."
            backlash = "Popular loyalty −20 here; world tension +15; intensity 12."
        }
        return FourCosts(
            fiscal: fiscal,
            informational: "The region's segments falsify more, so the Engine reads calm.",
            agent: "The first secretary's reported status improves under occupation, which the cadre review rewards.",
            backlash: backlash,
            overused: "Injustice outlasts the fear."
        )
    }

    private func deployLevels(_ level: DeploymentLevel) -> FourCostLevels {
        switch level {
        case .minimal: return FourCostLevels(fiscal: 1, informational: 1, agent: 1, backlash: 1)
        case .moderate: return FourCostLevels(fiscal: 2, informational: 1, agent: 1, backlash: 2)
        case .overwhelming: return FourCostLevels(fiscal: 3, informational: 2, agent: 1, backlash: 3)
        }
    }

    private func martialLawCosts(_ region: Region) -> FourCosts {
        let costs = RegionSecessionService.shared.martialLawNationalCosts(for: region)
        return FourCosts(
            fiscal: "Treasury \(costs["treasury"] ?? -20).",
            informational: "Grid zone coverage halves while the movement order lasts.",
            agent: "The warden pads his returns +2 a turn.",
            backlash: "Stability \(costs["stability"] ?? -5), world tension +\(costs["worldTension"] ?? 10), international standing \(costs["internationalStanding"] ?? -15); a standing impulse of intensity 12 a turn.",
            overused: "It lifts by itself once secession reaches zero for long enough; the grievance stays."
        )
    }

    // MARK: Pieces

    private func block<Content: View>(_ title: String, chip: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.inkBlack)
                Spacer()
                Text(chip.uppercased())
                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.inkLight)
            }
            content()
        }
        .padding(12)
        .background(theme.parchmentDark.opacity(0.5))
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 0.5))
    }

    private func statRow(_ label: String, value: Int, inverted: Bool = false) -> some View {
        let good = inverted ? value < 30 : value >= 60
        let bad = inverted ? value >= 60 : value < 30
        return HStack(spacing: 8) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundColor(theme.inkGray)
                .frame(width: 130, alignment: .leading)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(theme.parchmentDark)
                    Rectangle()
                        .fill(good ? Color.statHigh : (bad ? Color.statLow : Color.statMedium))
                        .frame(width: geometry.size.width * CGFloat(max(0, min(100, value))) / 100)
                }
            }
            .frame(height: 6)
            Text("\(value)")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(theme.inkBlack)
                .frame(width: 28, alignment: .trailing)
        }
    }

    private func confirmButton(_ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(enabled ? .white : theme.inkLight)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(enabled ? theme.sovietRed : theme.parchmentDark)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
