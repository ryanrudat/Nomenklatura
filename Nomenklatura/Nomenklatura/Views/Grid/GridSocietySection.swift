//
//  GridSocietySection.swift
//  Nomenklatura
//
//  The Society section, the Grid's default (design §7.1.3): S1 THE PUBLIC
//  NUMBER, S2 INSTRUMENTS, S3 SEGMENTS, S4 REGIONS, S5 THE STREET, the
//  society levers, and S6 NATIONAL LEDGER, which reuses the old Ledger's
//  StatCategoryCards under the same CollapsibleSection storage keys so the
//  player's collapse states carry over. Every reading comes through
//  GridReadings; nothing here reads a segment's true fields.
//

import SwiftUI

struct GridSocietySection: View {
    @Bindable var game: Game
    let readings: GridReadings
    let orders: [GridOrder]
    @Binding var selectedStatKey: String?
    let open: (GridSheet) -> Void

    @Environment(\.theme) var theme

    private var state: SocietyState { readings.state }

    var body: some View {
        // The Bureau Operations Center sits at the top of Society for the
        // economic and party tracks (§7.1.1).
        if let track = game.currentCommittedTrack, track == .economicPlanning || track == .partyApparatus {
            BureauOperationsCenter(game: game, bureau: track)
        }

        publicNumberCard
        instrumentsCard
        segmentsCard
        regionsCard
        streetCard
        GridSocietyLeversCard(game: game, readings: readings, orders: orders, open: open)
        nationalLedgerCard
    }

    // MARK: - S1 THE PUBLIC NUMBER

    private var publicNumberCard: some View {
        let real = readings.bestNational(.realSupport)
        let publicNumber = Double(game.popularSupport)

        return GridCard(code: "S1", title: "The public number", subtitle: "Public · private (est.)") {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    // The instrument behind the best private-support estimate.
                    open(.instrument(real.map { instrumentFor($0) } ?? .survey))
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(game.popularSupport)")
                                .font(.system(size: 30, weight: .black, design: .monospaced))
                                .foregroundColor(theme.inkBlack)
                            Text("PUBLIC")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .tracking(1)
                                .foregroundColor(theme.inkGray)
                            Spacer()
                            if let real {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("PRIVATE \(real.text)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(theme.inkBlack)
                                    HStack(spacing: 4) {
                                        SourceChip(kind: real.source)
                                        BandWordChip(halfWidth: real.halfWidth)
                                    }
                                }
                            } else {
                                Text("NO ESTIMATE OF PRIVATE SUPPORT")
                                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    .foregroundColor(theme.inkLight)
                            }
                        }

                        EstimateBar(
                            tick: publicNumber,
                            bands: real.map { [$0] } ?? [],
                            dimmed: dimmedIds(real.map { [$0] } ?? []),
                            showChips: false
                        )

                        if let real {
                            let gapLow = Int((publicNumber - real.high).rounded())
                            let gapHigh = Int((publicNumber - real.low).rounded())
                            HStack(spacing: 6) {
                                Text("GAP \(signed(gapLow)) TO \(signed(gapHigh))")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundColor(gapLow > 10 ? theme.sovietRed : theme.inkGray)
                                Text("· what people say minus what they think, as far as the regime can tell")
                                    .font(.system(size: 8, design: .serif))
                                    .italic()
                                    .foregroundColor(theme.inkLight)
                                    .lineLimit(1)
                            }
                            if readings.age(of: real) > 0 {
                                Text(readings.ageText(real).uppercased())
                                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                                    .foregroundColor(theme.inkLight)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)

                GridRule()
                reformerLine
            }
        }
    }

    /// §7.6.3: the Reformer gate reads the regime's best evidence.
    private var reformerLine: some View {
        let survey = readings.national(.realSupport, instrument: .survey)
        let surveyed: String
        var gapText = "gap — of \(BalanceConfig.gridReformerMaxGap)"
        // The inherited Year 103 survey (dated turn 0) was not taken by this
        // ruler and does not count toward the gate.
        if let survey, survey.turn > 0, readings.age(of: survey) <= BalanceConfig.gridReformerSurveyMaxAgeTurns {
            surveyed = "surveyed \(Int(survey.value.rounded())) of \(BalanceConfig.gridReformerSurveyedSupport)"
            gapText = "gap \(game.popularSupport - Int(survey.value.rounded())) of \(BalanceConfig.gridReformerMaxGap)"
        } else {
            surveyed = "no survey within \(BalanceConfig.gridReformerSurveyMaxAgeTurns) turns"
        }
        let blocked = JudgmentLedger.entries(in: game).contains { JudgmentLedger.isPeripheryKind(JudgmentLedger.kind(of: $0)) }
        return HStack(spacing: 6) {
            Text("REFORMER")
                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                .tracking(1)
                .foregroundColor(theme.accentGold)
            Text("\(surveyed) · \(gapText) · standing \(game.internationalStanding) of \(BalanceConfig.gridReformerStanding) · stability \(game.stability) of \(BalanceConfig.gridReformerStability)\(blocked ? " · BLOCKED BY THE MARCH" : "")")
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundColor(theme.inkGray)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
    }

    // MARK: - S2 INSTRUMENTS

    private var instrumentsCard: some View {
        GridCard(code: "S2", title: "Instruments", subtitle: "How the regime learns") {
            VStack(spacing: 0) {
                ForEach(Array(SocietyInstrument.allCases.enumerated()), id: \.element.rawValue) { index, instrument in
                    instrumentRow(instrument)
                    if index < SocietyInstrument.allCases.count - 1 { GridRule() }
                }
            }
        }
    }

    private func instrumentRow(_ instrument: SocietyInstrument) -> some View {
        let field = GridInstrumentCosts.primaryField(for: instrument)
        let band = readings.national(field, instrument: instrument)
            ?? (instrument == .regionalReport ? readings.national(.expressedSupport, instrument: instrument) : nil)
        let stale = band.map { readings.isStale($0) } ?? false
        let operatorNote = operatorLine(for: instrument)

        return VStack(alignment: .leading, spacing: 4) {
            Button {
                open(.instrument(instrument))
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        SourceChip(kind: SourceChipKind(instrument: instrument))
                        Text(instrument.displayName.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(0.5)
                            .foregroundColor(theme.inkBlack)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(theme.inkLight)
                    }

                    HStack(spacing: 6) {
                        if let band {
                            Text("\(field.displayName.uppercased()) \(band.text)")
                                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                                .foregroundColor(theme.inkBlack)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            BandWordChip(halfWidth: band.halfWidth)
                            Text(readings.ageText(band).uppercased())
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundColor(stale ? theme.stampRed : theme.inkLight)
                                .lineLimit(1)
                        } else {
                            Text("NO REPORT YET")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkLight)
                        }
                        Spacer(minLength: 0)
                    }
                    .opacity(stale ? 0.55 : 1)

                    Text(instrument.biasNote + (operatorNote.map { " \($0)" } ?? ""))
                        .font(.system(size: 8, design: .serif))
                        .italic()
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Text(GridInstrumentCosts.refreshNote(for: instrument).uppercased())
                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.inkLight)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if let move = requestMove(for: instrument) {
                    Button {
                        open(.confirmOrder(move))
                    } label: {
                        Text("REQUEST")
                            .font(.system(size: 7, weight: .heavy, design: .monospaced))
                            .tracking(0.5)
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(theme.sovietRed)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func requestMove(for instrument: SocietyInstrument) -> SocietyMove? {
        switch instrument {
        case .survey: return .survey
        case .dataAdministration: return .assessment
        default: return nil
        }
    }

    /// "Director Oskel Edrane — stance against": the post holder behind the
    /// instrument, when the board seats one.
    private func operatorLine(for instrument: SocietyInstrument) -> String? {
        guard let postId = GridInstrumentCosts.operatorPostId(for: instrument),
              let post = NomenklaturaCatalog.post(postId) else { return nil }
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game) else { return nil }
        guard let holder = service.holder(of: postId, in: game) else {
            return "\(post.title): vacant."
        }
        let stance = service.stance(forScore: service.stanceScore(of: holder, board: board, game: game))
        return "\(holder.name) — stance \(stance.displayName.lowercased())."
    }

    // MARK: - S3 SEGMENTS

    private var segmentsCard: some View {
        GridCard(code: "S3", title: "Segments", subtitle: "Seven, in declaration order") {
            VStack(spacing: 0) {
                ForEach(Array(SegmentId.allCases.enumerated()), id: \.element.rawValue) { index, segment in
                    segmentRow(segment)
                    if index < SegmentId.allCases.count - 1 { GridRule() }
                }
            }
        }
    }

    /// §7.1.3's row at about 370 pt: label, share and the disagree chip;
    /// the Engine's expressed band above the best real-support band; a
    /// caption with grievance as the Portal reads it (the best estimate
    /// until the Portal has reported) and restricted (OWN LISTS). The Data
    /// Administration's grievance is in the segment sheet.
    private func segmentRow(_ segment: SegmentId) -> some View {
        let expressed = readings.latest(.expressedSupport, segment: segment, instrument: .sentimentEngine).map { GridBand($0) }
        let real = readings.best(.realSupport, segment: segment)
        let grievance = readings.latest(.grievance, segment: segment, instrument: .portal).map { GridBand($0) }
            ?? readings.best(.grievance, segment: segment)
        let restricted = state[segment].restricted
        let disagree = readings.segmentDisagrees(segment)
        var bands: [GridBand] = []
        if let expressed { bands.append(expressed) }
        if let real { bands.append(real) }

        return Button {
            open(.segment(segment))
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(segment.displayName.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(0.5)
                        .foregroundColor(theme.inkBlack)
                    Text("\(segment.openingShare)%")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                    if disagree { SourcesDisagreeChip() }
                    Spacer()
                    GridTrendArrow(points: readings.history(.realSupport, instrument: real.map(instrumentFor) ?? .survey, segment: segment))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(theme.inkLight)
                }

                if bands.isEmpty {
                    Text("NO INSTRUMENT HAS READ THIS SEGMENT")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkLight)
                } else {
                    EstimateBar(bands: bands, dimmed: dimmedIds(bands), rowHeight: 10)
                }

                HStack(spacing: 4) {
                    if let grievance {
                        Text("grievance \(grievance.text)")
                        Text("(\(grievance.source.label))")
                            .foregroundColor(theme.inkLight)
                    } else {
                        Text("grievance —")
                    }
                    Text("·")
                    Text("restricted \(String(format: "%.1f", restricted))%")
                    Text("(OWN LISTS)")
                        .foregroundColor(theme.inkLight)
                }
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundColor(theme.inkGray)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    private func instrumentFor(_ band: GridBand) -> SocietyInstrument {
        switch band.source {
        case .reported: return .regionalReport
        case .engine: return .sentimentEngine
        case .portal: return .portal
        case .dataAdmin: return .dataAdministration
        case .survey, .ownLists: return .survey
        }
    }

    /// A survey band is dimmed once the turn it reports has passed (§7.1.2
    /// "Stale"; the Instruments lane's `isSurveyValid`).
    private func dimmedIds(_ bands: [GridBand]) -> Set<String> {
        Set(bands.filter { readings.isStale($0) }.map(\.id))
    }

    // MARK: - S4 REGIONS

    private var regionsCard: some View {
        GridCard(code: "S4", title: "Regions", subtitle: "Zone order · as reported") {
            let regions = GridRegions.ordered(in: game)
            let inputs = readings.inputs()
            if regions.isEmpty {
                Text("NO REGIONS IN THIS GAME")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.inkLight)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(regions.enumerated()), id: \.element.regionId) { index, region in
                        regionRow(region, inputs: inputs)
                        if index < regions.count - 1 { GridRule() }
                    }
                }
            }
        }
    }

    private func regionRow(_ region: Region, inputs: SocietyInputs) -> some View {
        let incidents = readings.knownIncidents(sinceTurn: readings.turn - 2, regionId: region.regionId).count
        let coverage = GridRegions.reportedCoverage(regionId: region.regionId, inputs: inputs)
        let secretary = GridRegions.firstSecretary(for: region.regionId, game: game)

        return Button {
            open(.region(region.regionId))
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(region.name.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(0.5)
                            .foregroundColor(theme.inkBlack)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        GridRegions.statusBadge(region.status)
                    }
                    HStack(spacing: 6) {
                        Text("\(incidents) INCIDENT\(incidents == 1 ? "" : "S") KNOWN · COVERAGE \(Int(coverage.rounded()))")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        ReportedLabel()
                            .fixedSize()
                    }
                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.inkGray)
                }
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(GridRegions.stanceColor(secretary?.stance, theme: theme))
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(theme.inkGray.opacity(0.5), lineWidth: secretary?.holder == nil ? 1 : 0))
                    Text(secretary?.holder?.name ?? "VACANT")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: 96, alignment: .trailing)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(theme.inkLight)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    // MARK: - S5 THE STREET

    private var streetCard: some View {
        let incidents = readings.knownIncidents(sinceTurn: readings.turn - 2)
        return GridCard(code: "S5", title: "The street", subtitle: "This turn and last") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("CASCADE STAGE")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(theme.inkGray)
                    Text(state.stage.displayName.uppercased())
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(state.stage >= .spreading ? theme.sovietRed : theme.inkBlack)
                    SourceChip(kind: .ownLists)
                    Spacer()
                    Text("crowds anyone can see")
                        .font(.system(size: 8, design: .serif))
                        .italic()
                        .foregroundColor(theme.inkLight)
                }

                tippingLine

                GridRule()

                if incidents.isEmpty {
                    Text("NOTHING THE REGIME KNOWS OF")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkLight)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 0) {
                        ForEach(incidents) { incident in
                            incidentRow(incident)
                        }
                    }
                }
            }
        }
    }

    /// §2.7: "Tipping point: about 13% of the street. If fear is not
    /// renewed: 49." Both are the regime's estimates.
    @ViewBuilder
    private var tippingLine: some View {
        if let tipping = readings.tippingPointEstimate {
            HStack(spacing: 4) {
                Text(tipping >= BalanceConfig.societyTippingReference
                     ? "Tipping point: \(Int(BalanceConfig.societyTippingReference.rounded()))% of the street or more (est.)."
                     : "Tipping point: about \(Int(tipping.rounded()))% of the street (est.).")
                if let outlook = readings.outlookEstimate {
                    Text("If fear is not renewed: \(Int(outlook.rounded())).")
                }
            }
            .font(.system(size: 9, design: .serif))
            .foregroundColor(theme.inkGray)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
        }
    }

    private func incidentRow(_ incident: SocietyIncident) -> some View {
        let regionName = game.regions.first { $0.regionId == incident.regionId }?.name ?? incident.regionId
        let segmentName = SegmentId(rawValue: incident.segment)?.displayName ?? incident.segment
        return Button {
            open(.region(incident.regionId))
        } label: {
            HStack(spacing: 8) {
                Text("T\(incident.turn)")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.inkLight)
                    .frame(width: 26, alignment: .leading)
                Text(incident.type.displayName.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(incident.outcome == .suppressed ? theme.inkGray : theme.inkBlack)
                Text("m\(incident.magnitude)")
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.inkGray)
                Spacer()
                Text("\(segmentName) · \(regionName)")
                    .font(.system(size: 8, design: .serif))
                    .foregroundColor(theme.inkGray)
                    .lineLimit(1)
                if incident.outcome == .suppressed {
                    Text("SUPPRESSED")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.stampRed)
                }
            }
            .padding(.vertical, 5)
        }
        .buttonStyle(.plain)
    }

    // MARK: - S6 NATIONAL LEDGER

    private var nationalLedgerCard: some View {
        GridCard(code: "S6", title: "National ledger", subtitle: "Game stats · public") {
            VStack(spacing: 16) {
                CollapsibleSection(title: "Stability", storageKey: "ledger.stability") {
                    StatCategoryCard(
                        icon: "shield.fill",
                        title: "STABILITY",
                        subtitle: "Order & Control",
                        accentColor: theme.sovietRed,
                        stats: [
                            StatItem(key: "stability", label: "Political Stability", value: game.stability, icon: "building.columns.fill"),
                            StatItem(key: "popularSupport", label: "Popular Support", value: game.popularSupport, icon: "person.3.fill")
                        ],
                        selectedStatKey: $selectedStatKey
                    )
                }

                CollapsibleSection(title: "Power Centers", storageKey: "ledger.power") {
                    StatCategoryCard(
                        icon: "star.circle.fill",
                        title: "POWER CENTERS",
                        subtitle: "Institutional Loyalty",
                        accentColor: theme.accentGold,
                        stats: [
                            StatItem(key: "militaryLoyalty", label: "Military Loyalty", value: game.militaryLoyalty, icon: "shield.checkered"),
                            StatItem(key: "eliteLoyalty", label: "Party Elite Loyalty", value: game.eliteLoyalty, icon: "person.crop.rectangle.stack.fill")
                        ],
                        selectedStatKey: $selectedStatKey
                    )
                }

                CollapsibleSection(title: "Resources", storageKey: "ledger.resources", defaultExpanded: false) {
                    StatCategoryCard(
                        icon: "cube.box.fill",
                        title: "RESOURCES",
                        subtitle: "Economic Foundation",
                        accentColor: Color(hex: "4A7C59"),
                        stats: [
                            StatItem(key: "treasury", label: "Treasury", value: game.treasury, icon: "dollarsign.circle.fill"),
                            StatItem(key: "industrialOutput", label: "Industrial Output", value: game.industrialOutput, icon: "gearshape.2.fill"),
                            StatItem(key: "foodSupply", label: "Food Supply", value: game.foodSupply, icon: "leaf.fill")
                        ],
                        selectedStatKey: $selectedStatKey
                    )
                }

                CollapsibleSection(title: "External", storageKey: "ledger.external", defaultExpanded: false) {
                    StatCategoryCard(
                        icon: "globe.europe.africa.fill",
                        title: "EXTERNAL",
                        subtitle: "Foreign Relations",
                        accentColor: Color(hex: "4682B4"),
                        stats: [
                            StatItem(key: "internationalStanding", label: "International Standing", value: game.internationalStanding, icon: "flag.fill")
                        ],
                        selectedStatKey: $selectedStatKey
                    )
                }
            }
        }
    }

    private func signed(_ value: Int) -> String {
        value >= 0 ? "+\(value)" : "\(value)"
    }
}

// MARK: - Regions as the Grid lists them (§7.1.3 S4, §7.1.6)

@MainActor
enum GridRegions {
    /// Zone order (zone_1 … zone_7), then any other region by sorted id.
    static func ordered(in game: Game) -> [Region] {
        let byId = Dictionary(game.regions.map { ($0.regionId, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [Region] = []
        for zone in SocietyGeography.zoneIds {
            if let region = byId[zone] { result.append(region) }
        }
        let rest = byId.keys.filter { !SocietyGeography.zoneIds.contains($0) }.sorted()
        for id in rest {
            if let region = byId[id] { result.append(region) }
        }
        return result
    }

    /// Coverage AS REPORTED for a zone: each segment's coverage from the
    /// step's inputs (`GridReadings.inputs()`, the opening in P1) weighted by
    /// the zone's mix (SocietyGeography). A region outside the geography
    /// reads the national share-weighted figure.
    static func reportedCoverage(regionId: String, inputs: SocietyInputs) -> Double {
        let coverage = inputs.coverage
        if let mix = SocietyGeography.mix[regionId] {
            var total = 0.0, weight = 0.0
            for segment in SegmentId.allCases {
                let share = mix[segment] ?? 0
                total += share * (coverage[segment] ?? 0)
                weight += share
            }
            return weight > 0 ? total / weight : 0
        }
        var total = 0.0, weight = 0.0
        for segment in SegmentId.allCases {
            let share = Double(segment.openingShare)
            total += share * (coverage[segment] ?? 0)
            weight += share
        }
        return weight > 0 ? total / weight : 0
    }

    /// Grid reach for a zone, the same way.
    static func reportedGridReach(regionId: String, inputs: SocietyInputs) -> Double {
        let reach = inputs.gridReach
        let weights: [SegmentId: Double]
        if let mix = SocietyGeography.mix[regionId] {
            weights = mix
        } else {
            weights = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, Double($0.openingShare)) })
        }
        var total = 0.0, weight = 0.0
        for segment in SegmentId.allCases {
            let share = weights[segment] ?? 0
            total += share * (reach[segment] ?? 0)
            weight += share
        }
        return weight > 0 ? total / weight : 0
    }

    struct FirstSecretary {
        let post: PostDefinition
        let holder: GameCharacter?
        let stance: CCStance?
        let isBaron: Bool
    }

    /// The first secretary of a zone from the board, with stance and baron status.
    static func firstSecretary(for regionId: String, game: Game) -> FirstSecretary? {
        guard let post = NomenklaturaCatalog.posts.first(where: { $0.group == .regions && $0.regionId == regionId }) else {
            return nil
        }
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game) else {
            return FirstSecretary(post: post, holder: nil, stance: nil, isBaron: false)
        }
        let holder = service.holder(of: post.id, in: game)
        let stance = holder.map { service.stance(forScore: service.stanceScore(of: $0, board: board, game: game)) }
        let baron = service.isBaron(postId: post.id, board: board, game: game)
        return FirstSecretary(post: post, holder: holder, stance: stance, isBaron: baron)
    }

    static func stanceColor(_ stance: CCStance?, theme: any CampaignTheme) -> Color {
        switch stance {
        case .withYou?: return .statHigh
        case .undecided?: return .statMedium
        case .against?: return .statLow
        case nil: return Color.clear
        }
    }

    static func statusColor(_ status: RegionStatus) -> Color {
        switch status {
        case .stable: return .statHigh
        case .unrest: return .statMedium
        case .crisis: return Color(hex: "F57C00")
        case .rebellion, .seceding, .seceded: return .statLow
        case .martial: return Color(hex: "5D4037")
        }
    }

    static func statusBadge(_ status: RegionStatus) -> some View {
        Text(status.displayName.uppercased())
            .font(.system(size: 7, weight: .heavy, design: .monospaced))
            .tracking(0.5)
            .foregroundColor(statusColor(status))
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(statusColor(status).opacity(0.12))
    }

    /// A region intervention is offered while the reported status is unrest
    /// or worse (§7.1.6); GridOrderService holds the rule and the cooldown.
    static func interventionsOffered(for region: Region) -> Bool {
        GridOrderService.interventionOffered(region)
    }
}
