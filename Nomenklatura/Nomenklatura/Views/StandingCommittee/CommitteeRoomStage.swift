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
        /// A candidate member sits and speaks, but the count records their
        /// vote as an abstention.
        var isCandidate: Bool = false
    }

    /// One long desk (sideways) or two tiers (upright).
    enum Layout { case wide, tall }

    /// A member's position on the item before the sitting: how they lean, as
    /// the sitting's projection reads it; and after: how they voted.
    enum SeatVote: Equatable {
        case leansFor, leansAgainst, undecided, abstains
        case votedFor, votedAgainst, abstained

        var label: String {
            switch self {
            case .leansFor: return "LEANS FOR"
            case .leansAgainst: return "LEANS AGAINST"
            case .undecided: return "UNDECIDED"
            case .abstains: return "ABSTAINS"
            case .votedFor: return "FOR"
            case .votedAgainst: return "AGAINST"
            case .abstained: return "ABSTAINED"
            }
        }

        /// A cast vote is a filled badge; a projection only an outline.
        var isCast: Bool {
            switch self {
            case .votedFor, .votedAgainst, .abstained: return true
            default: return false
            }
        }

        var color: Color {
            switch self {
            case .leansFor, .votedFor: return Color(red: 0.83, green: 0.68, blue: 0.33)
            case .leansAgainst, .votedAgainst: return Color(red: 0.78, green: 0.22, blue: 0.20)
            case .undecided, .abstains, .abstained: return Color(red: 0.62, green: 0.64, blue: 0.64)
            }
        }
    }

    let seats: [Seat]
    /// Each seat's position on the item, by seat id; empty shows none.
    var votes: [String: SeatVote] = [:]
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
        .animation(.easeInOut(duration: 0.35), value: votes)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The Standing Committee room: " + seats.map { seat in
            votes[seat.id].map { "\(seat.name), \($0.label.lowercased())" } ?? seat.name
        }.joined(separator: "; "))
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
    /// the members. However narrow the frame, the desk and the seats spread
    /// across the part of the room that shows, so no one is cut off.
    private func wide(size: CGSize, time: Double) -> some View {
        let canvas = Self.plateSize
        let scale = max(size.width / canvas.width, size.height / canvas.height)
        let focusY: CGFloat = 335
        let offsetY = min(0, max(size.height - canvas.height * scale, size.height / 2 - focusY * scale))
        let offsetX = (size.width - canvas.width * scale) / 2
        // The room's columns on screen, and the seats' span inside them.
        let visibleLeft = max(0, -offsetX / scale)
        let visibleRight = min(canvas.width, visibleLeft + size.width / scale)
        let deskLeft = max(70, visibleLeft + 12)
        let deskRight = min(1150, visibleRight - 12)
        let seatLeft = max(140, visibleLeft + 66)
        let seatRight = min(1140, visibleRight - 66)
        let deskY: CGFloat = 438
        let shown = Array(seats.prefix(8))
        let pitch = (seatRight - seatLeft) / CGFloat(max(shown.count, 1))
        func seatX(_ index: Int) -> CGFloat { seatLeft + pitch * (CGFloat(index) + 0.5) }
        return ZStack(alignment: .topLeading) {
            Image("committee_room_plate").resizable()
                .frame(width: canvas.width, height: canvas.height)
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, seat in
                member(seat, index: index, time: time, scale: 1)
                    .position(x: seatX(index), y: deskY)
            }
            desk(x: deskLeft, width: deskRight - deskLeft, top: deskY - 4, depth: 84)
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, seat in
                nameCard(seat, scale: 1)
                    .frame(maxWidth: min(124, pitch - 6))
                    .position(x: seatX(index), y: deskY + 22)
            }
            lamp(center: CGPoint(x: 640, y: 380), radius: 620, time: time)
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, seat in
                if let vote = votes[seat.id] {
                    voteBadge(vote, scale: 1)
                        .position(x: seatX(index), y: deskY - Self.figureHeight - 20)
                }
            }
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .offset(x: offsetX, y: offsetY)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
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
                nameCard(seat, scale: 1)
                    .position(x: backX(index), y: backDesk + 22)
            }
            ForEach(Array(front.enumerated()), id: \.element.id) { index, seat in
                member(seat, index: index + backCount, time: time, scale: frontScale)
                    .position(x: frontX(index), y: frontDesk)
            }
            desk(x: 0, width: 720, top: frontDesk - 4, depth: 100)
            ForEach(Array(front.enumerated()), id: \.element.id) { index, seat in
                nameCard(seat, scale: frontScale)
                    .position(x: frontX(index), y: frontDesk + 26)
            }
            lamp(center: CGPoint(x: 360, y: 560), radius: 640, time: time)
            ForEach(Array(back.enumerated()), id: \.element.id) { index, seat in
                if let vote = votes[seat.id] {
                    voteBadge(vote, scale: 1)
                        .position(x: backX(index), y: backDesk - Self.figureHeight - 20)
                }
            }
            ForEach(Array(front.enumerated()), id: \.element.id) { index, seat in
                if let vote = votes[seat.id] {
                    voteBadge(vote, scale: frontScale)
                        .position(x: frontX(index), y: frontDesk - Self.figureHeight * frontScale - 22)
                }
            }
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .offset(x: offsetX, y: offsetY)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        // Spare height above the room (only on a frame taller than a phone's
        // stage) takes the wall's colour.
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
    private func nameCard(_ seat: Seat, scale: CGFloat) -> some View {
        VStack(spacing: 1 * scale) {
            Text(seat.name.uppercased())
                .font(.system(size: 13 * scale, weight: .heavy, design: .default))
                .tracking(0.4)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if seat.isCandidate {
                Text("CANDIDATE")
                    .font(.system(size: 8 * scale, weight: .bold, design: .default))
                    .tracking(1.2)
                    .opacity(0.65)
            }
        }
            .foregroundColor(Color(red: 0.13, green: 0.14, blue: 0.15))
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

    /// A member's position, above their head: an outline while it is a
    /// projection, filled once the vote is cast.
    private func voteBadge(_ vote: SeatVote, scale: CGFloat) -> some View {
        Text(vote.label)
            .font(.system(size: 12 * scale, weight: .black, design: .default))
            .tracking(0.8)
            .foregroundColor(vote.isCast ? Color(red: 0.10, green: 0.10, blue: 0.11) : vote.color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8 * scale)
            .padding(.vertical, 4 * scale)
            .background(
                Capsule().fill(vote.isCast ? vote.color : Color(red: 0.10, green: 0.11, blue: 0.12).opacity(0.78))
            )
            .overlay(Capsule().stroke(vote.color, lineWidth: vote.isCast ? 0 : 1.5))
            .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
            .transition(.opacity.combined(with: .scale(scale: 0.85)))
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

    /// How each member leans on an item, from the sitting's projection. A
    /// member whose vote does not count in the tally is shown abstaining, as
    /// the count records them.
    static func votes(projection: VoteProjection) -> [String: SeatVote] {
        var votes: [String: SeatVote] = [:]
        for member in projection.members {
            guard member.countsInTally else { votes[member.characterId] = .abstains; continue }
            switch member.stance {
            case .likelyFor: votes[member.characterId] = .leansFor
            case .likelyAgainst: votes[member.characterId] = .leansAgainst
            case .abstains: votes[member.characterId] = .abstains
            case .uncertain: votes[member.characterId] = .undecided
            }
        }
        return votes
    }

    /// How each member voted on an item.
    static func votes(result: SCMeetingVoteResult) -> [String: SeatVote] {
        var votes: [String: SeatVote] = [:]
        for vote in result.votesFor { votes[vote.characterId] = .votedFor }
        for vote in result.votesAgainst { votes[vote.characterId] = .votedAgainst }
        for vote in result.abstentions { votes[vote.characterId] = .abstained }
        return votes
    }

    /// The Standing Committee's members, full members first, then the
    /// candidate members: seven at the desk, beside the Chairman's empty chair.
    /// Members without art of their own take different cadres, so no two
    /// faces repeat at the table.
    static func seats(game: Game) -> [Seat] {
        guard let committee = game.standingCommittee else { return [] }
        let ordered = committee.fullMemberIds.map { ($0, false) } + committee.candidateMemberIds.map { ($0, true) }
        var usedCadres: Set<String> = []
        return ordered.compactMap { templateId, candidate in
            guard let character = game.characters.first(where: { $0.templateId == templateId && $0.isAlive }) else { return nil }
            var art = cutout(name: character.name, templateId: templateId)
            if art.hasPrefix("committee_cut_cadre") {
                let start = Int(art.dropFirst("committee_cut_cadre".count)) ?? 1
                let free = (0..<4).map { "committee_cut_cadre\((start - 1 + $0) % 4 + 1)" }.first { !usedCadres.contains($0) }
                art = free ?? art
                usedCadres.insert(art)
            }
            return Seat(id: templateId, name: character.name, cutout: art, isCandidate: candidate)
        }
    }
}
