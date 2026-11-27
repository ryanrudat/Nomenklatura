//
//  PolitburoRoomStage.swift
//  Nomenklatura
//
//  The Politburo in session: its members on tiered benches, drawn from the
//  same Unreal-side art as the Committee room (CommitteeRoomStage). The
//  Standing Committee sits in the front rows, its cards edged in gold; the
//  members by office sit on the benches behind. The seats are read from
//  PolitburoService each time it draws, so a change of membership shows at
//  once.
//
//  Sideways the benches run eight across; upright, six. A member with art
//  of their own wears it; everyone else takes a different formal delegate.
//  The wall behind them is the Politburo room's own, cut from its Unreal
//  render (Reference/scripts/politburo_room_for_swift.py on the Unreal
//  side): the sign, the agenda board, the Minutes and Dispatch cabinet and
//  the banner. The benches are drawn here, so the seating can change.
//

import SwiftUI

struct PolitburoRoomStage: View {
    struct Seat: Identifiable, Equatable {
        let id: String
        /// The surname, for the card on the desk.
        let label: String
        let fullName: String
        let cutout: String
        let isOnStandingCommittee: Bool
    }

    let seats: [Seat]
    /// Nil picks by the frame's shape.
    var layout: CommitteeRoomStage.Layout? = nil
    /// A fixed moment for still renders; nil runs the room live.
    var time: Double? = nil

    var body: some View {
        GeometryReader { geometry in
            let wide = (layout ?? (geometry.size.width >= geometry.size.height ? .wide : .tall)) == .wide
            Group {
                if let time {
                    room(size: geometry.size, wide: wide, time: time)
                } else {
                    TimelineView(.animation) { context in
                        room(size: geometry.size, wide: wide, time: context.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
        }
        .clipped()
        .animation(.easeInOut(duration: 0.4), value: seats)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The Politburo in session: " + seats.map(\.fullName).joined(separator: ", "))
    }

    // MARK: - The benches

    /// One bench: its members, how large they are drawn, and its desk line.
    private struct Bench {
        let seats: [Seat]
        let scale: CGFloat
        let deskY: CGFloat
        /// The seat's index in the whole room, for its breathing.
        let firstIndex: Int
    }

    /// A head-to-desk height at scale 1, in the room's pixels.
    private static let figureHeight: CGFloat = 112

    /// How one way of holding the phone lays the room out, in the room's
    /// pixels: how many to a bench, where the back bench's heads begin, and
    /// the wall behind them.
    private struct Plan {
        let canvasWidth: CGFloat
        let perRow: Int
        let standingPerRow: Int
        let top: CGFloat
        let wall: String
        let wallHeight: CGFloat

        static let wide = Plan(canvasWidth: 1280, perRow: 8, standingPerRow: 7, top: 206,
                               wall: "politburo_wall_wide", wallHeight: 310)
        static let tall = Plan(canvasWidth: 720, perRow: 6, standingPerRow: 4, top: 268,
                               wall: "politburo_wall_tall", wallHeight: 360)
    }

    /// The room below the front bench's desk line.
    private static let frontDeskDepth: CGFloat = 86

    /// The room's shape for these seats: wider than tall sideways, taller
    /// than wide upright. A frame of this shape shows the whole room.
    static func aspectRatio(seats: [Seat], layout: CommitteeRoomStage.Layout) -> CGFloat {
        let plan = layout == .wide ? Plan.wide : Plan.tall
        let rows = benches(seats: seats, plan: plan)
        return plan.canvasWidth / ((rows.last?.deskY ?? 400) + frontDeskDepth)
    }

    /// The benches from the back to the front: the members by office behind,
    /// the Standing Committee in front, each bench larger and lower.
    private static func benches(seats: [Seat], plan: Plan) -> [Bench] {
        let perRow = plan.perRow
        let standingPerRow = plan.standingPerRow
        let standing = seats.filter(\.isOnStandingCommittee)
        let others = seats.filter { !$0.isOnStandingCommittee }
        func chunks(_ list: [Seat], of size: Int) -> [[Seat]] {
            stride(from: 0, to: list.count, by: size).map { Array(list[$0..<min($0 + size, list.count)]) }
        }
        let rows = chunks(others, of: perRow) + chunks(standing, of: standingPerRow)
        var benches: [Bench] = []
        var deskY = plan.top
        var index = 0
        for (rowIndex, row) in rows.enumerated() {
            let depth = rows.count <= 1 ? 1 : CGFloat(rowIndex) / CGFloat(rows.count - 1)
            let scale = 0.78 + 0.30 * depth
            deskY += rowIndex == 0 ? figureHeight * scale : figureHeight * scale + 42
            benches.append(Bench(seats: row, scale: scale, deskY: deskY, firstIndex: index))
            index += row.count
        }
        return benches
    }

    private func room(size: CGSize, wide: Bool, time: Double) -> some View {
        let plan = wide ? Plan.wide : Plan.tall
        let canvasWidth = plan.canvasWidth
        let rows = Self.benches(seats: seats, plan: plan)
        let canvasHeight = (rows.last?.deskY ?? 400) + Self.frontDeskDepth
        // Fit the width, so every bench is whole; the front bench sits at the
        // bottom, and a taller frame shows more ceiling.
        let scale = size.width / canvasWidth
        let offsetY = size.height - canvasHeight * scale
        let pitch = canvasWidth / CGFloat(plan.perRow)
        return ZStack(alignment: .topLeading) {
            // The wall: the sign, the agenda board, the cabinet and the banner.
            Image(plan.wall).resizable()
                .frame(width: canvasWidth, height: plan.wallHeight)
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, bench in
                benchView(bench, nextDesk: rowIndex + 1 < rows.count ? rows[rowIndex + 1].deskY
                                                                     : bench.deskY + Self.frontDeskDepth,
                          canvasWidth: canvasWidth, pitch: pitch, time: time)
            }
            Self.lamp(center: CGPoint(x: canvasWidth / 2, y: canvasHeight * 0.55),
                                    radius: canvasWidth * 0.55, time: time)
        }
        .frame(width: canvasWidth, height: canvasHeight, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .offset(x: 0, y: offsetY)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(Color(red: 0.212, green: 0.231, blue: 0.216))
    }

    /// One bench: its members, the desk that runs down into the riser behind
    /// the next bench, and the cards on it.
    private func benchView(_ bench: Bench, nextDesk: CGFloat, canvasWidth: CGFloat, pitch: CGFloat, time: Double) -> some View {
        let count = bench.seats.count
        let height = Self.figureHeight * bench.scale
        func seatX(_ index: Int) -> CGFloat {
            canvasWidth / 2 + pitch * (CGFloat(index) - CGFloat(count - 1) / 2)
        }
        return ZStack(alignment: .topLeading) {
            ForEach(Array(bench.seats.enumerated()), id: \.element.id) { index, seat in
                Self.figure(cutout: seat.cutout, index: bench.firstIndex + index, time: time, height: height)
                    .position(x: seatX(index), y: bench.deskY)
            }
            Self.desk(x: 0, width: canvasWidth, top: bench.deskY - 4, depth: nextDesk - bench.deskY)
            ForEach(Array(bench.seats.enumerated()), id: \.element.id) { index, seat in
                card(seat, scale: bench.scale, width: pitch - 8)
                    .position(x: seatX(index), y: bench.deskY + 20 * bench.scale)
            }
        }
    }

    /// The card on the desk: the surname, edged in gold for the Standing Committee.
    private func card(_ seat: Seat, scale: CGFloat, width: CGFloat) -> some View {
        Text(seat.label.uppercased())
            .font(.system(size: 12 * scale, weight: .heavy))
            .tracking(0.3)
            .foregroundColor(Color(red: 0.13, green: 0.14, blue: 0.15))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 6 * scale)
            .padding(.vertical, 3 * scale)
            .frame(maxWidth: width)
            .background(
                LinearGradient(colors: [Color(red: 0.93, green: 0.89, blue: 0.80), Color(red: 0.80, green: 0.75, blue: 0.65)],
                               startPoint: .top, endPoint: .bottom)
            )
            .overlay(Rectangle().stroke(seat.isOnStandingCommittee ? Color(red: 0.83, green: 0.68, blue: 0.33) : Color.black.opacity(0.25),
                                        lineWidth: seat.isOnStandingCommittee ? 2 : 1))
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
    }

    // MARK: - Pieces (the Committee room draws its figures the same way;
    // kept apart so each room's file can change on its own)

    /// The cutouts whose image runs a little below the table line: their
    /// height when head-to-table is 390.
    private static let cutoutHeights: [String: CGFloat] = [
        "committee_cut_kirane": 396, "committee_cut_polvane": 397
    ]

    /// A seated cutout whose desk line sits where it is positioned: `height`
    /// is from the top of the head to the desk. It breathes and sways a
    /// little, out of step with its neighbours.
    private static func figure(cutout: String, index: Int, time: Double, height: CGFloat) -> some View {
        let imageHeight = height * cutoutHeights[cutout, default: 390] / 390
        let phase = Double(index) * 1.37
        let breath = 1 + 0.009 * sin(time * 2 * .pi / 4.6 + phase)
        let sway = 0.35 * sin(time * 2 * .pi / 7.3 + phase * 0.7)
        return Image(cutout)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: imageHeight)
            .scaleEffect(x: 1, y: breath, anchor: .bottom)
            .rotationEffect(.degrees(sway), anchor: .bottom)
            .offset(y: -imageHeight / 2 + (imageHeight - height))
    }

    /// A bench's desk, in the walnut of the room's table: a lit edge over a
    /// dark panel with seams.
    private static func desk(x: CGFloat, width: CGFloat, top: CGFloat, depth: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.27, green: 0.215, blue: 0.165), Color(red: 0.19, green: 0.155, blue: 0.125)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: depth)
            HStack(spacing: 0) {
                ForEach(0..<max(1, Int(width / 160)), id: \.self) { _ in
                    Spacer(minLength: 0)
                    Rectangle().fill(Color.black.opacity(0.22)).frame(width: 2)
                }
                Spacer(minLength: 0)
            }
            .frame(width: width, height: depth)
            LinearGradient(colors: [Color(red: 0.52, green: 0.43, blue: 0.33), Color(red: 0.40, green: 0.32, blue: 0.25)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: 8)
        }
        .frame(width: width, height: depth, alignment: .topLeading)
        .offset(x: x, y: top)
    }

    /// The lamps over the benches: a warm pool that flickers very slightly.
    private static func lamp(center: CGPoint, radius: CGFloat, time: Double) -> some View {
        let flicker = 0.10 + 0.015 * sin(time * 9.1) + 0.01 * sin(time * 3.7)
        return RadialGradient(colors: [Color(red: 1.0, green: 0.82, blue: 0.55).opacity(flicker), .clear],
                              center: .center, startRadius: 0, endRadius: radius)
            .frame(width: radius * 2, height: radius * 1.4)
            .position(center)
            .blendMode(.screen)
            .allowsHitTesting(false)
    }

    // MARK: - Seating the game's Politburo

    /// The formal delegates in the asset catalog (`delegate_cut_00` … `55`).
    private static let delegateCount = 56

    /// The Politburo's members as seats. A Standing Committee member wears
    /// exactly what the Committee room gives them, so the same person looks
    /// the same in both rooms. Of the rest, a member with art of their own
    /// wears it, and everyone else takes a different formal delegate, chosen
    /// from their template so the same person keeps the same face.
    static func seats(game: Game) -> [Seat] {
        let committeeArt = Dictionary(CommitteeRoomStage.seats(game: game).map { ($0.id, $0.cutout) },
                                      uniquingKeysWith: { first, _ in first })
        var used: Set<Int> = []
        return PolitburoService.members(game: game).map { member in
            var art = committeeArt[member.id] ?? CommitteeRoomStage.cutout(name: member.name, templateId: member.id)
            if committeeArt[member.id] == nil, art.hasPrefix("committee_cut_cadre") {
                let seed = member.id.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 100_003 }
                let pick = (0..<delegateCount).map { (seed + $0) % delegateCount }.first { !used.contains($0) } ?? seed % delegateCount
                used.insert(pick)
                art = String(format: "delegate_cut_%02d", pick)
            }
            let surname = member.name.split(separator: " ").last.map(String.init) ?? member.name
            return Seat(id: member.id, label: surname, fullName: member.name, cutout: art,
                        isOnStandingCommittee: member.isOnStandingCommittee)
        }
    }
}
