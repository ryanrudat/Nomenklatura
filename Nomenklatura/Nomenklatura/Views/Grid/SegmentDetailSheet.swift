//
//  SegmentDetailSheet.swift
//  Nomenklatura
//
//  One segment (design §7.1.6): label, share and where it lives; one row
//  per field with its reading and source, real support with one row per
//  instrument so disagreement shows, coverage and restricted as the
//  regime's own figures, injustice and withdrawal "unmeasured"; KNOWN
//  DRIVERS in words only; the levers aimed at the segment.
//

import SwiftUI

struct SegmentDetailSheet: View {
    @Bindable var game: Game
    let segment: SegmentId
    let onLever: (SocietyMove) -> Void

    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let readings = GridReadings(game: game)
        let fields = readings.state[segment]
        let inputs = readings.inputs()

        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    fieldBlock("Public support", chip: "What the Engine hears") {
                        bandRows(readings.latestByInstrument(.expressedSupport, segment: segment).map { GridBand($0) }, readings: readings,
                                 empty: "The Sentiment Engine has not reported this segment.")
                    }

                    fieldBlock("Private support", chip: "One row per instrument") {
                        bandRows(readings.latestByInstrument(.realSupport, segment: segment).map { GridBand($0) }, readings: readings,
                                 empty: "No instrument has read private support here.",
                                 disagree: readings.sourcesDisagree(.realSupport, segment: segment))
                        let history = readings.history(.realSupport, instrument: .survey, segment: segment)
                        if !history.isEmpty {
                            BandSparkline(points: history, currentTurn: readings.latestStepTurn, tint: theme.sovietRed)
                        }
                    }

                    fieldBlock("Grievance", chip: "Selection: those who complain") {
                        bandRows(readings.latestByInstrument(.grievance, segment: segment).map { GridBand($0) }, readings: readings,
                                 empty: "The Portal has not reported this segment.")
                    }

                    fieldBlock("Organization and fear", chip: "The Administration's reading") {
                        let org = readings.latestByInstrument(.organization, segment: segment).map { GridBand($0) }
                        let fear = readings.latestByInstrument(.fear, segment: segment).map { GridBand($0) }
                        if org.isEmpty && fear.isEmpty {
                            emptyLine("Nothing assessed yet. Encrypted channels stay unseen whatever the reading.")
                        } else {
                            if !org.isEmpty {
                                label("ORGANIZATION · encrypted channels unseen")
                                bandRows(org, readings: readings, empty: "")
                            }
                            if !fear.isEmpty {
                                label("FEAR")
                                bandRows(fear, readings: readings, empty: "")
                            }
                        }
                    }

                    fieldBlock("Coverage", chip: "Own · as reported") {
                        ownRow("Coverage", value: String(format: "%.0f", fields.coverage), reported: true)
                        ownRow("Grid reach", value: String(format: "%.0f", inputs.gridReach[segment] ?? 0), reported: true)
                        Text("By layer with the surveillance phase.")
                            .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                    }

                    fieldBlock("Restricted", chip: "Own · by list") {
                        ownRow("Total", value: String(format: "%.1f%%", fields.restricted))
                        ownRow("Flagged", value: String(format: "%.2f%%", inputs.flaggedShare[segment] ?? 0))
                        ownRow("Travel bans", value: String(format: "%.2f%%", inputs.travelBanShare[segment] ?? 0))
                        ownRow("Detained", value: String(format: "%.2f%%", inputs.detainedShare[segment] ?? 0))
                        ownRow("Credit lists", value: String(format: "%.1f%%", inputs.listedShare[segment] ?? 0))
                        ownRow("Benefit watch list", value: String(format: "%.1f%%", readings.state.benefitWatch[segment.rawValue] ?? 0))
                        ownRow("Religious-law register", value: String(format: "%.1f%%", readings.state.lawList[segment.rawValue] ?? 0))
                    }

                    fieldBlock("Injustice and withdrawal", chip: "Unmeasured") {
                        emptyLine("No instrument reads them. The memory of political wrongs and the people who stop trying appear only in the Archive.")
                    }

                    driversBlock(readings.drivers(for: segment))

                    leversBlock(readings)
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

    // MARK: Header

    private var header: some View {
        let distribution = SocietyGeography.distribution(segment)
        let homes = SocietyGeography.zoneIds.filter { (distribution[$0] ?? 0) >= 10 }
        let names = homes.map { zone -> String in
            let name = game.regions.first { $0.regionId == zone }?.name ?? zone
            return "\(name) \(Int((distribution[zone] ?? 0).rounded()))%"
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text("SEGMENT")
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .tracking(2)
                .foregroundColor(theme.sovietRed)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(segment.displayName.uppercased())
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.inkBlack)
                Text("\(segment.openingShare)% OF THE PEOPLE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.inkGray)
            }
            if !names.isEmpty {
                Text("Lives mostly in " + names.joined(separator: ", ") + ".")
                    .font(.system(size: 9, design: .serif))
                    .italic()
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Blocks

    private func fieldBlock<Content: View>(_ title: String, chip: String, @ViewBuilder content: () -> Content) -> some View {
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

    @ViewBuilder
    private func bandRows(_ bands: [GridBand], readings: GridReadings, empty: String, disagree: Bool = false) -> some View {
        if bands.isEmpty {
            if !empty.isEmpty { emptyLine(empty) }
        } else {
            if disagree { SourcesDisagreeChip() }
            EstimateBar(bands: bands, dimmed: Set(bands.filter { readings.isStale($0) }.map(\.id)))
            ForEach(bands) { band in
                HStack(alignment: .top, spacing: 6) {
                    SourceChip(kind: band.source)
                    BandWordChip(halfWidth: band.halfWidth)
                    Text(readings.ageText(band).uppercased())
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundColor(readings.isStale(band) ? theme.stampRed : theme.inkLight)
                    Text(band.biasNote)
                        .font(.system(size: 8, design: .serif))
                        .italic()
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func ownRow(_ label: String, value: String, reported: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundColor(theme.inkGray)
            Spacer()
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(theme.inkBlack)
            if reported { ReportedLabel() } else { SourceChip(kind: .ownLists) }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 7, weight: .bold, design: .monospaced))
            .tracking(0.5)
            .foregroundColor(theme.inkGray)
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, design: .serif))
            .italic()
            .foregroundColor(theme.inkLight)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func driversBlock(_ drivers: [SocietyDriver]) -> some View {
        fieldBlock("Known drivers", chip: "Last 3 turns · words only") {
            if drivers.isEmpty {
                emptyLine("Nothing recorded moving this segment in the last three turns.")
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(drivers.enumerated()), id: \.offset) { _, driver in
                        HStack(alignment: .top, spacing: 6) {
                            Text("T\(driver.turn)")
                                .font(.system(size: 7, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkLight)
                                .frame(width: 26, alignment: .leading)
                            Text(driver.field.displayName.uppercased())
                                .font(.system(size: 7, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.inkGray)
                                .frame(width: 80, alignment: .leading)
                            Text(driver.text)
                                .font(.system(size: 9, design: .serif))
                                .foregroundColor(theme.inkBlack)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    /// The levers aimed at the segment. A locked lever shows the owner's
    /// reason (`leverRefusal`) and still opens its order sheet, which says
    /// the same and will not draft it.
    private func leversBlock(_ readings: GridReadings) -> some View {
        let service = GridOrderService.shared
        let benefit = SocietyMove.benefit(segment)
        let hearing = SocietyMove.equalHearing(!readings.state.equalHearing)
        return fieldBlock("Levers aimed here", chip: "Agency orders") {
            VStack(alignment: .leading, spacing: 8) {
                leverLine(title: "Targeted benefit", price: GridSocietyLevers.priceText(for: benefit),
                          note: service.lockReason(for: benefit, game: game) ?? "Six turns of relief; recipients are listed.",
                          locked: service.lockReason(for: benefit, game: game) != nil) {
                    onLever(benefit)
                }
                if segment == .periphery {
                    leverLine(title: readings.state.equalHearing ? "Revoke the equal-hearing order" : "Equal-hearing order",
                              price: GridSocietyLevers.priceText(for: hearing),
                              note: service.lockReason(for: hearing, game: game) ?? "The March's petitions handled like any other.",
                              locked: service.lockReason(for: hearing, game: game) != nil) {
                        onLever(hearing)
                    }
                    Text("The March program (V6) arrives with the surveillance phase.")
                        .font(.system(size: 8, design: .serif)).italic().foregroundColor(theme.inkLight)
                }
                leverLine(title: "Anonymous survey", price: GridSocietyLevers.priceText(for: .survey),
                          note: service.lockReason(for: .survey, game: game) ?? "Reads private support for one turn, every segment.",
                          locked: service.lockReason(for: .survey, game: game) != nil) {
                    onLever(.survey)
                }
            }
        }
    }

    private func leverLine(title: String, price: String, note: String, locked: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.uppercased())
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkBlack)
                    Text(note)
                        .font(.system(size: 8, design: .serif))
                        .italic()
                        .foregroundColor(theme.inkGray)
                }
                Spacer()
                Text(locked ? "LOCKED" : price)
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundColor(locked ? theme.inkGray : .white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(locked ? theme.parchmentDark : theme.sovietRed)
            }
        }
        .buttonStyle(.plain)
    }
}
