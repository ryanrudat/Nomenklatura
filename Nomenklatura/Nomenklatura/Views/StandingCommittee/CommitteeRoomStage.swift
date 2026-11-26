//
//  CommitteeRoomStage.swift
//  Nomenklatura
//
//  TEST: the Standing Committee's room drawn from the Unreal art (ChatGPT's
//  render and cast cutouts, Assets.xcassets/CommitteeRoom), with the game's
//  own members seated in it. The room is one image without people; each
//  member is a cutout behind the desk, named on a live card, breathing and
//  swaying a little; the lamp over the desk flickers.
//
//  Sideways the members sit along one long desk, as in the render. Upright
//  they sit on two tiers so their faces stay a readable size.
//
//  Members whose own art exists (named cutouts) wear it; anyone else gets one
//  of the four generated cadres, chosen the same way every time.
//

import SwiftUI

struct CommitteeRoomStage: View {
    struct Seat: Identifiable, Equatable {
        let id: String
        let name: String
        /// The cutout image (`committee_cut_<key>`).
        let cutout: String
    }

    /// One long desk (sideways) or two tiers (upright).
    enum Layout { case wide, tall }

    let seats: [Seat]
    /// Nil picks by the frame's shape.
    var layout: Layout? = nil
    /// A fixed moment for still renders; nil runs the room live.
    var time: Double? = nil

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let time {
                    room(size: geometry.size, time: time)
                } else {
                    TimelineView(.animation) { context in
                        room(size: geometry.size, time: context.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The Standing Committee room: " + seats.map(\.name).joined(separator: ", "))
    }

    // MARK: - The room, in the render's own pixels

    /// The render's size: every position below is in its pixels.
    private static let plateSize = CGSize(width: 1280, height: 720)
    /// A cutout's height from the top of the head to the desk, in render pixels.
    private static let figureHeight: CGFloat = 128

    @ViewBuilder
    private func room(size: CGSize, time: Double) -> some View {
        if (layout ?? (size.width >= size.height ? .wide : .tall)) == .wide {
            wide(size: size, time: time)
        } else {
            tall(size: size, time: time)
        }
    }

    /// Sideways: the whole room, one desk, filled to the screen and centred on
    /// the members.
    private func wide(size: CGSize, time: Double) -> some View {
        let canvas = Self.plateSize
        // Fill the frame, but never so far that a member or a name card is cut
        // off at the sides (the seats span 60–1220); any spare height above
        // and below takes the wall's and the floor's colours.
        let fill = max(size.width / canvas.width, size.height / canvas.height)
        let scale = min(fill, size.width / 1160)
        let focusY: CGFloat = 335
        let offsetY = canvas.height * scale >= size.height
            ? min(0, max(size.height - canvas.height * scale, size.height / 2 - focusY * scale))
            : (size.height - canvas.height * scale) / 2
        let offsetX = (size.width - canvas.width * scale) / 2
        let deskY: CGFloat = 438
        let shown = Array(seats.prefix(8))
        let pitch: CGFloat = 1000 / CGFloat(max(shown.count, 1))
        return ZStack(alignment: .topLeading) {
            Image("committee_room_plate").resizable()
                .frame(width: canvas.width, height: canvas.height)
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, seat in
                member(seat, index: index, time: time, scale: 1)
                    .position(x: 140 + pitch * (CGFloat(index) + 0.5), y: deskY)
            }
            desk(x: 70, width: 1080, top: deskY - 4, depth: 84)
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, seat in
                nameCard(seat.name, scale: 1)
                    .position(x: 140 + pitch * (CGFloat(index) + 0.5), y: deskY + 22)
            }
            lamp(center: CGPoint(x: 640, y: 380), radius: 620, time: time)
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .offset(x: offsetX, y: offsetY)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(VStack(spacing: 0) {
            Color(red: 0.29, green: 0.349, blue: 0.361)
            Color(red: 0.18, green: 0.216, blue: 0.227)
        })
    }

    /// Upright: the middle of the room, the members on two tiers, the back one
    /// on a dais behind the front desk.
    private func tall(size: CGSize, time: Double) -> some View {
        let canvas = CGSize(width: 720, height: 900)
        // Fit the width, so no member is cut off; the desks sit at the bottom
        // and the wall fills (or loses) the top.
        let scale = size.width / canvas.width
        let offsetX: CGFloat = 0
        let offsetY = size.height - canvas.height * scale
        // The back bench takes the larger half, at most four; each row is centred.
        let backCount = min(4, (seats.count + 1) / 2)
        let back = Array(seats.prefix(backCount))
        let front = Array(seats.dropFirst(backCount).prefix(4))
        func backX(_ index: Int) -> CGFloat { 360 + 170 * (CGFloat(index) - CGFloat(back.count - 1) / 2) }
        func frontX(_ index: Int) -> CGFloat { 360 + 176 * (CGFloat(index) - CGFloat(front.count - 1) / 2) }
        let backDesk: CGFloat = 430
        let frontDesk: CGFloat = 720
        let frontScale: CGFloat = 1.18
        return ZStack(alignment: .topLeading) {
            // The wall, banner and portrait: the centre of the render, and the
            // carpet stretched below the front desk.
            Image("committee_room_plate").resizable()
                .frame(width: Self.plateSize.width, height: Self.plateSize.height)
                .offset(x: -330, y: 0)
                .frame(width: canvas.width, height: 500, alignment: .topLeading)
                .clipped()
            LinearGradient(colors: [Color(red: 0.27, green: 0.165, blue: 0.17), Color(red: 0.24, green: 0.15, blue: 0.155)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: canvas.width, height: canvas.height - 500)
                .offset(y: 500)
            ForEach(Array(back.enumerated()), id: \.element.id) { index, seat in
                member(seat, index: index, time: time, scale: 1)
                    .position(x: backX(index), y: backDesk)
            }
            // The dais: the back desk runs down into a riser behind the front row.
            desk(x: 20, width: 680, top: backDesk - 4, depth: frontDesk - backDesk)
            ForEach(Array(back.enumerated()), id: \.element.id) { index, seat in
                nameCard(seat.name, scale: 1)
                    .position(x: backX(index), y: backDesk + 22)
            }
            ForEach(Array(front.enumerated()), id: \.element.id) { index, seat in
                member(seat, index: index + backCount, time: time, scale: frontScale)
                    .position(x: frontX(index), y: frontDesk)
            }
            desk(x: 0, width: 720, top: frontDesk - 4, depth: 100)
            ForEach(Array(front.enumerated()), id: \.element.id) { index, seat in
                nameCard(seat.name, scale: frontScale)
                    .position(x: frontX(index), y: frontDesk + 26)
            }
            lamp(center: CGPoint(x: 360, y: 560), radius: 640, time: time)
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .offset(x: offsetX, y: offsetY)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        // The wall above the room's top edge, in its own colour (74, 89, 92).
        .background(Color(red: 0.29, green: 0.349, blue: 0.361))
    }

    // MARK: - Pieces

    /// One member, bottom on the desk line, breathing and swaying a little.
    private func member(_ seat: Seat, index: Int, time: Double, scale: CGFloat) -> some View {
        let height = Self.figureHeight * scale
        let imageHeight = height * Self.cutoutHeights[seat.cutout, default: 390] / 390
        let phase = Double(index) * 1.37
        let breath = 1 + 0.009 * sin(time * 2 * .pi / 4.6 + phase)
        let sway = 0.35 * sin(time * 2 * .pi / 7.3 + phase * 0.7)
        return Image(seat.cutout)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: imageHeight)
            .scaleEffect(x: 1, y: breath, anchor: .bottom)
            .rotationEffect(.degrees(sway), anchor: .bottom)
            // `.position` places the centre; lift the figure so its desk line sits there.
            .offset(y: -imageHeight / 2 + (imageHeight - height))
    }

    /// The desk in front of the members: a warm wooden edge over a dark panel
    /// with seams, and its shadow on the carpet.
    private func desk(x: CGFloat, width: CGFloat, top: CGFloat, depth: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.black.opacity(0.35))
                .frame(width: width + 24, height: 18)
                .blur(radius: 9)
                .offset(x: -12, y: depth + 2)
            LinearGradient(colors: [Color(red: 0.20, green: 0.235, blue: 0.25), Color(red: 0.15, green: 0.18, blue: 0.19)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: depth)
            HStack(spacing: 0) {
                ForEach(0..<Int(width / 135), id: \.self) { _ in
                    Spacer(minLength: 0)
                    Rectangle().fill(Color.black.opacity(0.22)).frame(width: 2)
                }
                Spacer(minLength: 0)
            }
            .frame(width: width, height: depth)
            LinearGradient(colors: [Color(red: 0.48, green: 0.40, blue: 0.32), Color(red: 0.36, green: 0.30, blue: 0.24)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: 9)
        }
        .frame(width: width, height: depth, alignment: .topLeading)
        .offset(x: x, y: top)
    }

    /// The folded card with a member's name, as on the render's table.
    private func nameCard(_ name: String, scale: CGFloat) -> some View {
        Text(name.uppercased())
            .font(.system(size: 13 * scale, weight: .heavy, design: .default))
            .tracking(0.4)
            .foregroundColor(Color(red: 0.13, green: 0.14, blue: 0.15))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 8 * scale)
            .padding(.vertical, 4 * scale)
            .frame(maxWidth: 124 * scale)
            .background(
                LinearGradient(colors: [Color(red: 0.93, green: 0.89, blue: 0.80), Color(red: 0.80, green: 0.75, blue: 0.65)],
                               startPoint: .top, endPoint: .bottom)
            )
            .overlay(Rectangle().stroke(Color.black.opacity(0.25), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
    }

    /// The lamp over the desk: a warm pool that flickers very slightly.
    private func lamp(center: CGPoint, radius: CGFloat, time: Double) -> some View {
        let flicker = 0.11 + 0.015 * sin(time * 9.1) + 0.01 * sin(time * 3.7)
        return RadialGradient(colors: [Color(red: 1.0, green: 0.82, blue: 0.55).opacity(flicker), .clear],
                              center: .center, startRadius: 0, endRadius: radius)
            .frame(width: radius * 2, height: radius * 1.2)
            .position(center)
            .blendMode(.screen)
            .allowsHitTesting(false)
    }

    // MARK: - Seating the game's Committee

    /// The cutouts' heights (head to the table line is 390 in each).
    private static let cutoutHeights: [String: CGFloat] = [
        "committee_cut_brennane": 390, "committee_cut_corveth": 390, "committee_cut_edrane": 390,
        "committee_cut_kadesk": 390, "committee_cut_kovarn": 390, "committee_cut_marreth": 390,
        "committee_cut_morvesk": 390, "committee_cut_ozvane": 390, "committee_cut_valesk": 390,
        "committee_cut_kirane": 396, "committee_cut_polvane": 397,
        "committee_cut_cadre1": 405, "committee_cut_cadre2": 406, "committee_cut_cadre3": 405, "committee_cut_cadre4": 405
    ]

    /// Members with their own art, by surname.
    private static let named: Set<String> = [
        "brennane", "corveth", "edrane", "kadesk", "kovarn", "marreth", "morvesk", "ozvane", "valesk", "kirane", "polvane"
    ]

    /// The cutout for a member: their own art, or a cadre picked from their
    /// template the same way every time.
    static func cutout(name: String, templateId: String) -> String {
        let surname = name.split(separator: " ").last.map { $0.lowercased() } ?? ""
        if named.contains(surname) { return "committee_cut_\(surname)" }
        let seed = templateId.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return "committee_cut_cadre\(seed % 4 + 1)"
    }

    /// The Standing Committee's full members, in the committee's order.
    static func seats(game: Game) -> [Seat] {
        guard let committee = game.standingCommittee else { return [] }
        return committee.fullMemberIds.compactMap { templateId in
            guard let character = game.characters.first(where: { $0.templateId == templateId }) else { return nil }
            return Seat(id: templateId, name: character.name,
                        cutout: cutout(name: character.name, templateId: templateId))
        }
    }
}
