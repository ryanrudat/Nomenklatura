//
//  InstrumentDetailSheet.swift
//  Nomenklatura
//
//  One instrument (design §7.1.6): its reading per segment, its bias in one
//  sentence, its four costs from §2.8's table, its history over twelve
//  turns, and the post holder behind it, with the way he bends it. The
//  survey and the assessment can be requested from here, drafting an
//  agency order.
//

import SwiftUI

struct InstrumentDetailSheet: View {
    @Bindable var game: Game
    let instrument: SocietyInstrument
    let onRequest: (SocietyMove) -> Void

    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    private var field: SocietyField { GridInstrumentCosts.primaryField(for: instrument) }

    var body: some View {
        let readings = GridReadings(game: game)
        let national = readings.national(field, instrument: instrument)
            ?? (instrument == .regionalReport ? readings.national(.expressedSupport, instrument: instrument) : nil)
        let history = { () -> [BandPoint] in
            let primary = readings.history(field, instrument: instrument, segment: nil)
            guard primary.isEmpty, instrument == .regionalReport else { return primary }
            return readings.history(.expressedSupport, instrument: instrument, segment: nil)
        }()
        let tint = SourceChip.color(for: SourceChipKind(instrument: instrument), theme: theme)

        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("INSTRUMENT")
                            .font(.system(size: 8, weight: .heavy, design: .monospaced))
                            .tracking(2)
                            .foregroundColor(theme.sovietRed)
                        Text(instrument.displayName.uppercased())
                            .font(.system(size: 16, weight: .black, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(theme.inkBlack)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            SourceChip(kind: SourceChipKind(instrument: instrument))
                            Text("READS \(field.displayName.uppercased())")
                                .font(.system(size: 7, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkGray)
                            Text(GridInstrumentCosts.refreshNote(for: instrument).uppercased())
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.inkLight)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }

                    block("The bias", chip: "In one sentence") {
                        Text(instrument.biasNote)
                            .font(theme.bodyFontSmall)
                            .foregroundColor(theme.inkBlack)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    block("National reading", chip: national.map { $0.turn <= 0 ? "Inherited" : "T\($0.turn)" } ?? "No report") {
                        if let national {
                            EstimateBar(bands: [national], dimmed: readings.isStale(national) ? [national.id] : [], showChips: false)
                            HStack(spacing: 6) {
                                Text(national.text)
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                    .foregroundColor(theme.inkBlack)
                                BandWordChip(halfWidth: national.halfWidth)
                                Text(readings.ageText(national).uppercased())
                                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                                    .foregroundColor(readings.isStale(national) ? theme.stampRed : theme.inkLight)
                                Spacer()
                            }
                        } else {
                            Text("This instrument has not reported yet.")
                                .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.inkLight)
                        }
                        BandSparkline(points: history, currentTurn: readings.latestStepTurn, tint: tint)
                    }

                    block("By segment", chip: "Latest reading each") {
                        VStack(spacing: 6) {
                            ForEach(SegmentId.allCases, id: \.rawValue) { segment in
                                let band = readings.latest(field, segment: segment, instrument: instrument).map { GridBand($0) }
                                HStack(spacing: 8) {
                                    Text(segment.displayName.uppercased())
                                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                                        .foregroundColor(theme.inkGray)
                                        .frame(width: 120, alignment: .leading)
                                    if let band {
                                        EstimateBar(bands: [band], dimmed: readings.isStale(band) ? [band.id] : [], rowHeight: 8, showChips: false)
                                    } else {
                                        Text("—")
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(theme.inkLight)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                        }
                        if instrument == .regionalReport {
                            Text("Regional reports read each zone's mood, not a segment. See S4.")
                                .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                        }
                    }

                    block("Four costs", chip: "§2.8") {
                        FourCostStrip(costs: GridInstrumentCosts.fourCosts(for: instrument),
                                      levels: GridInstrumentCosts.costLevels(for: instrument))
                    }

                    operatorBlock

                    if let move = requestMove {
                        let price = GridSocietyLevers.price(for: move)
                        let locked = GridOrderService.shared.lockReason(for: move, game: game)
                        if let locked {
                            Text(locked)
                                .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.stampRed)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button {
                            onRequest(move)
                        } label: {
                            Text("REQUEST · \(price.dp) DP\(price.treasury > 0 ? " + \(price.treasury) TREASURY" : "")")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .tracking(1)
                                .foregroundColor(locked == nil ? .white : theme.inkGray)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(locked == nil ? theme.sovietRed : theme.parchmentDark)
                        }
                        .buttonStyle(.plain)
                        .disabled(locked != nil)
                    }
                }
                .padding(20)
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

    private var requestMove: SocietyMove? {
        switch instrument {
        case .survey: return .survey
        case .dataAdministration: return .assessment
        default: return nil
        }
    }

    // MARK: The post behind it

    private var operatorBlock: some View {
        block("Who runs it", chip: "The board") {
            if instrument == .regionalReport {
                let regions = GridRegions.ordered(in: game)
                if regions.isEmpty {
                    Text("The seven first secretaries, none seated in this game.")
                        .font(.system(size: 9, design: .serif)).italic().foregroundColor(theme.inkLight)
                } else {
                    ForEach(regions, id: \.regionId) { region in
                        let secretary = GridRegions.firstSecretary(for: region.regionId, game: game)
                        HStack(spacing: 8) {
                            Circle()
                                .fill(GridRegions.stanceColor(secretary?.stance, theme: theme))
                                .frame(width: 8, height: 8)
                                .overlay(Circle().stroke(theme.inkGray.opacity(0.5), lineWidth: secretary?.holder == nil ? 1 : 0))
                            Text(region.name.uppercased())
                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.inkGray)
                                .frame(width: 120, alignment: .leading)
                            Text(secretary?.holder?.name ?? "Vacant")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkBlack)
                            Spacer()
                            if secretary?.isBaron == true {
                                Text("BARON")
                                    .font(.system(size: 7, weight: .heavy, design: .monospaced))
                                    .foregroundColor(theme.stampRed)
                            }
                        }
                    }
                    Text("Padding +statDistortion/2, +2 for a baron; a share of suppressed incidents is hidden, never a visible one.")
                        .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let postId = GridInstrumentCosts.operatorPostId(for: instrument), let post = NomenklaturaCatalog.post(postId) {
                let service = NomenklaturaService.shared
                let holder = service.holder(of: postId, in: game)
                let stance: CCStance? = {
                    guard let holder, let board = service.board(in: game) else { return nil }
                    return service.stance(forScore: service.stanceScore(of: holder, board: board, game: game))
                }()
                HStack(spacing: 8) {
                    Circle()
                        .fill(GridRegions.stanceColor(stance, theme: theme))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(theme.inkGray.opacity(0.5), lineWidth: holder == nil ? 1 : 0))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(holder?.name ?? "Vacant")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(theme.inkBlack)
                        Text(post.title)
                            .font(.system(size: 8, design: .serif))
                            .italic()
                            .foregroundColor(theme.inkGray)
                    }
                    Spacer()
                    if let stance {
                        Text(stance.displayName)
                            .font(.system(size: 7, weight: .heavy, design: .monospaced))
                            .foregroundColor(GridRegions.stanceColor(stance, theme: theme))
                    }
                }
                Text(bendNote(holder: holder))
                    .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func bendNote(holder: GameCharacter?) -> String {
        switch instrument {
        case .sentimentEngine:
            return "The Chairman of State Broadcasting can tune the Engine; its bias grows with censorship, flooding and the study app."
        case .portal:
            return "At corruption above 60 the Head of the General Department filters complaints about allies, and the Portal reads 4 points lower."
        case .dataAdministration:
            if let holder {
                return "Ambition inflates the threat (+ambition/20 on organization and grievance, the same shading off private support); a Director against you understates the gap by 5. \(holder.name)'s ambition is \(holder.personalityAmbitious)."
            }
            return "Ambition inflates the threat; a Director against you understates the gap by 5."
        case .survey:
            return "A survey office with competence 60 or more cuts the noise; a Rector against you adds 10 to the leak chance."
        case .regionalReport:
            return ""
        }
    }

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
}
