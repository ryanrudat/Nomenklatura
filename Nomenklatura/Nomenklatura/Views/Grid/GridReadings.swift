//
//  GridReadings.swift
//  Nomenklatura
//
//  What the Grid reads from the society model (design §7.1.2, §2.8):
//  instrument readings as bands with a source, the best current estimate
//  of a field, disagreement between sources, staleness, and the history a
//  sparkline draws. Everything here is the regime's evidence; nothing reads
//  a segment's true fields. The decode of `society_state` is cached by
//  SocietyService, so building one of these per render is cheap.
//
//  Timing. The society step runs at the end of turn T, before the turn
//  number advances, so every reading is dated T and first seen on T+1:
//  `latestStepTurn` is `turn − 1`, ages count from it, and a survey is
//  current while the Instruments lane's `isSurveyValid` says so (the turn
//  after the step that drew it). The inherited Year 103 survey (turn 0) is
//  never current.
//
//  Nothing here seeds `society_state` from a view body: with no saved state
//  every service call (`estimate`) is skipped and the Grid shows an empty
//  Society section until the turn step seeds it.
//

import Foundation

// MARK: - Source chips (§7.1.2)

/// The source of a number on the Grid: one per spine instrument plus the
/// regime's own records.
enum SourceChipKind: String, CaseIterable {
    case reported
    case engine
    case portal
    case dataAdmin
    case survey
    case ownLists

    init(instrument: SocietyInstrument) {
        switch instrument {
        case .regionalReport: self = .reported
        case .sentimentEngine: self = .engine
        case .portal: self = .portal
        case .dataAdministration: self = .dataAdmin
        case .survey: self = .survey
        }
    }

    var label: String {
        switch self {
        case .reported: return "REPORTED"
        case .engine: return "ENGINE"
        case .portal: return "PORTAL"
        case .dataAdmin: return "DATA ADMIN"
        case .survey: return "SURVEY"
        case .ownLists: return "OWN LISTS"
        }
    }

    var icon: String {
        switch self {
        case .reported: return "doc.text"
        case .engine: return "waveform"
        case .portal: return "envelope.open"
        case .dataAdmin: return "server.rack"
        case .survey: return "list.clipboard"
        case .ownLists: return "list.bullet.rectangle"
        }
    }
}

// MARK: - Bands

/// A reading as the Grid draws it: value, 90% half-width, source and turn.
struct GridBand: Identifiable, Equatable {
    var value: Double
    var halfWidth: Double
    var source: SourceChipKind
    var turn: Int
    var biasNote: String

    var id: String { "\(source.rawValue)@\(turn)" }

    var low: Double { max(0, value - halfWidth) }
    var high: Double { min(100, value + halfWidth) }

    /// Two bands disagree when they do not overlap (§7.1.2 SOURCES DISAGREE).
    func overlaps(_ other: GridBand) -> Bool {
        abs(value - other.value) <= halfWidth + other.halfWidth
    }

    /// "51 ±11"
    var text: String {
        "\(Int(value.rounded())) ±\(Int(halfWidth.rounded()))"
    }

    init(value: Double, halfWidth: Double, source: SourceChipKind, turn: Int, biasNote: String) {
        self.value = value
        self.halfWidth = halfWidth
        self.source = source
        self.turn = turn
        self.biasNote = biasNote
    }

    init(_ reading: SocietyReading) {
        self.init(value: reading.value, halfWidth: reading.halfWidth,
                  source: SourceChipKind(instrument: reading.instrument),
                  turn: reading.turn, biasNote: reading.biasNote)
    }

    init(_ estimate: SocietyEstimate) {
        self.init(value: estimate.value, halfWidth: estimate.halfWidth,
                  source: SourceChipKind(instrument: estimate.source),
                  turn: estimate.turn, biasNote: estimate.biasNote)
    }
}

/// One point of a band's history.
struct BandPoint: Equatable {
    var turn: Int
    var value: Double
    var halfWidth: Double
}

// MARK: - Band words (§7.1.2)

enum GridBandWord {
    /// FIRM ≤ 4, FAIR 5–9, POOR 10–15, BLIND above, classified on the
    /// half-width as printed ("±9" is FAIR, whatever the decimals).
    static func word(forHalfWidth h: Double) -> String {
        let shown = h.rounded()
        if shown <= BalanceConfig.gridBandFirmMax { return "FIRM" }
        if shown <= BalanceConfig.gridBandFairMax { return "FAIR" }
        if shown <= BalanceConfig.gridBandPoorMax { return "POOR" }
        return "BLIND"
    }

    /// X* as text: "~13%", or "20%+" when the risk estimate is at its floor
    /// (§2.7 clamps the risk at 0, so X* = reference means "this or more").
    static func tippingPercentText(_ percent: Double) -> String {
        if percent >= BalanceConfig.societyTippingReference { return "\(Int(BalanceConfig.societyTippingReference.rounded()))%+" }
        return "~\(Int(percent.rounded()))%"
    }

    /// The TIPPING POINT chip's word from the risk estimate's midpoint.
    static func tippingWord(forRisk risk: Double) -> String {
        if risk >= BalanceConfig.gridTippingSevere { return "SEVERE" }
        if risk >= BalanceConfig.gridTippingHigh { return "HIGH" }
        if risk >= BalanceConfig.gridTippingElevated { return "ELEVATED" }
        return "LOW"
    }
}

// MARK: - Readings

/// The Grid's view of the society model's evidence for one render.
@MainActor
struct GridReadings {
    let game: Game
    let state: SocietyState
    let turn: Int
    /// Whether `society_state` is saved. When it is not, no service call is
    /// made, because the service seeds a missing state.
    let hasState: Bool

    init(game: Game) {
        self.game = game
        // Read, never seed, from a view body: a game without a society state
        // (one the bootstrap never reached) shows an empty Grid until the
        // turn step seeds it, rather than writing the model mid-render.
        if let saved = SocietyService.shared.peekState(in: game) {
            self.state = saved
            self.hasState = true
        } else {
            self.state = SocietyState()
            self.hasState = false
        }
        self.turn = game.turnNumber
    }

    private var service: SocietyService { SocietyService.shared }

    /// The service's estimate from the state this render already holds, or
    /// nil without a saved state. Passing the state keeps the call from
    /// loading (and, for a missing state, seeding) its own.
    private func serviceEstimate(_ field: SocietyField, segment: SegmentId?, regionId: String?) -> SocietyEstimate? {
        guard hasState else { return nil }
        return service.estimate(field, segment: segment, regionId: regionId, state: state, turn: turn)
    }

    /// The step whose readings are the newest the player can see: the one
    /// that ran at the end of last turn.
    var latestStepTurn: Int { turn - 1 }

    /// What the society step reads from §3–§6 (coverage, grid reach, the
    /// lists), through the service's `buildInputs` so the rows follow it
    /// once later phases make it live. The frozen opening without a saved
    /// state. Compute once per card; it is not free in later phases.
    func inputs() -> SocietyInputs {
        hasState ? service.buildInputs(game: game) : SocietyInputs.opening
    }

    // MARK: Instrument readings

    /// The latest reading of a field for a segment (nil = national) by one instrument.
    func latest(_ field: SocietyField, segment: SegmentId?, instrument: SocietyInstrument, regionId: String? = nil) -> SocietyReading? {
        var best: SocietyReading?
        for reading in state.readings
        where reading.field == field && reading.instrument == instrument
            && reading.segment == segment?.rawValue && reading.regionId == regionId {
            if best == nil || reading.turn > best!.turn { best = reading }
        }
        return best
    }

    /// Every instrument's latest reading of a field for a segment, in
    /// `SocietyInstrument.allCases` order.
    func latestByInstrument(_ field: SocietyField, segment: SegmentId?, regionId: String? = nil) -> [SocietyReading] {
        SocietyInstrument.allCases.compactMap { latest(field, segment: segment, instrument: $0, regionId: regionId) }
    }

    /// A survey reading is valid only for the turn it reports (§2.8): the
    /// one rule is the Instruments lane's `isSurveyValid`. Other instruments
    /// never go stale; they are dated instead.
    func isStale(_ reading: SocietyReading) -> Bool {
        reading.instrument == .survey && !service.isSurveyValid(reading, turn: turn)
    }

    /// The same rule for a band (a survey band is stale once the turn it
    /// reports has passed).
    func isStale(_ band: GridBand) -> Bool {
        guard band.source == .survey else { return false }
        let probe = SocietyReading(turn: band.turn, instrument: .survey, field: .realSupport, segment: nil,
                                   regionId: nil, value: band.value, halfWidth: band.halfWidth, biasNote: "")
        return !service.isSurveyValid(probe, turn: turn)
    }

    /// Turns since the step that drew the band; 0 for last turn's step and
    /// for the regime's own current figures.
    func age(of band: GridBand) -> Int { max(0, latestStepTurn - band.turn) }

    /// "T6", "T6 · 4 turns old"; the inherited Year 103 survey (turn 0)
    /// reads "INHERITED".
    func ageText(_ band: GridBand) -> String {
        let old = age(of: band)
        let stamp = band.turn <= 0 ? "INHERITED" : "T\(band.turn)"
        if old == 0 { return stamp }
        return "\(stamp) · \(old) turn\(old == 1 ? "" : "s") old"
    }

    // MARK: Best estimate

    /// The best current estimate of a field: the service's `estimate` first;
    /// when it has none, the latest reading (a current survey, else the most
    /// recent instrument, ties in declaration order).
    func best(_ field: SocietyField, segment: SegmentId?, regionId: String? = nil) -> GridBand? {
        if let estimate = serviceEstimate(field, segment: segment, regionId: regionId) {
            var band = GridBand(estimate)
            // Coverage and the restricted share are the regime's own records
            // (the service returns them exact): the chip says OWN LISTS, not
            // the instrument the estimate type falls back to.
            if field == .coverage || field == .restricted {
                band.source = .ownLists
            }
            return band
        }
        let candidates = latestByInstrument(field, segment: segment, regionId: regionId)
        if let valid = candidates.first(where: { $0.instrument == .survey && !isStale($0) }) {
            return GridBand(valid)
        }
        var pick: SocietyReading?
        for reading in candidates where pick == nil || reading.turn > pick!.turn {
            pick = reading
        }
        return pick.map(GridBand.init)
    }

    /// SOURCES DISAGREE: two instruments' bands for the same field and segment
    /// do not overlap.
    func sourcesDisagree(_ field: SocietyField, segment: SegmentId?) -> Bool {
        let bands = latestByInstrument(field, segment: segment).map(GridBand.init)
        guard bands.count >= 2 else { return false }
        for i in 0..<bands.count {
            for j in (i + 1)..<bands.count where !bands[i].overlaps(bands[j]) {
                return true
            }
        }
        return false
    }

    /// A segment's row disagrees when any of its shown fields do.
    func segmentDisagrees(_ segment: SegmentId) -> Bool {
        sourcesDisagree(.realSupport, segment: segment)
            || sourcesDisagree(.expressedSupport, segment: segment)
            || sourcesDisagree(.grievance, segment: segment)
    }

    // MARK: National aggregates of readings

    /// Share-weighted aggregate of an instrument's latest per-segment
    /// readings of a field, dated by the oldest segment reading it used.
    func national(_ field: SocietyField, instrument: SocietyInstrument) -> GridBand? {
        var total = 0.0, width = 0.0, weight = 0.0
        var oldest = Int.max
        var note = instrument.biasNote
        for segment in SegmentId.allCases {
            guard let reading = latest(field, segment: segment, instrument: instrument) else { continue }
            let share = Double(segment.openingShare)
            total += share * reading.value
            width += share * reading.halfWidth
            weight += share
            oldest = min(oldest, reading.turn)
            note = reading.biasNote
        }
        if weight > 0 {
            return GridBand(value: total / weight, halfWidth: width / weight,
                            source: SourceChipKind(instrument: instrument), turn: oldest, biasNote: note)
        }
        // A national reading stored without a segment.
        if let reading = latest(field, segment: nil, instrument: instrument) {
            return GridBand(reading)
        }
        // Region-keyed readings (the regional reports), population-weighted
        // over the zones in sorted order.
        var regionalTotal = 0.0, regionalWidth = 0.0, regionalWeight = 0.0
        var regionalOldest = Int.max
        var regionalNote = instrument.biasNote
        for regionId in SocietyGeography.zones(in: game) {
            guard let reading = latestRegional(field, instrument: instrument, regionId: regionId) else { continue }
            let population = SocietyGeography.populations[regionId] ?? 1
            regionalTotal += population * reading.value
            regionalWidth += population * reading.halfWidth
            regionalWeight += population
            regionalOldest = min(regionalOldest, reading.turn)
            regionalNote = reading.biasNote
        }
        guard regionalWeight > 0 else { return nil }
        return GridBand(value: regionalTotal / regionalWeight, halfWidth: regionalWidth / regionalWeight,
                        source: SourceChipKind(instrument: instrument), turn: regionalOldest, biasNote: regionalNote)
    }

    /// The latest reading of a field about one region as a whole (no segment).
    func latestRegional(_ field: SocietyField, instrument: SocietyInstrument, regionId: String) -> SocietyReading? {
        var best: SocietyReading?
        for reading in state.readings
        where reading.field == field && reading.instrument == instrument
            && reading.segment == nil && reading.regionId == regionId {
            if best == nil || reading.turn > best!.turn { best = reading }
        }
        return best
    }

    /// A region's own report of its mood (§2.8 regional reports): the
    /// `regionalMood` field, else regional expressed support. AS REPORTED.
    func regionalReport(regionId: String) -> GridBand? {
        let reading = latestRegional(.regionalMood, instrument: .regionalReport, regionId: regionId)
            ?? latestRegional(.expressedSupport, instrument: .regionalReport, regionId: regionId)
        return reading.map(GridBand.init)
    }

    /// The best national estimate of a field: the service's, else the
    /// share-weighted aggregate of each segment's best estimate.
    func bestNational(_ field: SocietyField) -> GridBand? {
        if let estimate = serviceEstimate(field, segment: nil, regionId: nil) {
            return GridBand(estimate)
        }
        var total = 0.0, width = 0.0, weight = 0.0
        var oldest = Int.max
        var source: SourceChipKind = .dataAdmin
        var note = ""
        for segment in SegmentId.allCases {
            guard let band = best(field, segment: segment) else { continue }
            let share = Double(segment.openingShare)
            total += share * band.value
            width += share * band.halfWidth
            weight += share
            oldest = min(oldest, band.turn)
            source = band.source
            note = band.biasNote
        }
        guard weight > 0 else { return nil }
        return GridBand(value: total / weight, halfWidth: width / weight, source: source, turn: oldest, biasNote: note)
    }

    // MARK: History (§7.1.2 BandSparkline)

    /// One point a step over the last `gridSparklineTurns` steps, ending at
    /// `latestStepTurn` (the sparkline's right edge): a segment's readings by
    /// one instrument, or their share-weighted national aggregate when
    /// `segment` is nil.
    func history(_ field: SocietyField, instrument: SocietyInstrument, segment: SegmentId?) -> [BandPoint] {
        let oldest = latestStepTurn - BalanceConfig.gridSparklineTurns + 1
        var byTurn: [Int: (total: Double, width: Double, weight: Double)] = [:]
        for reading in state.readings
        where reading.field == field && reading.instrument == instrument && reading.turn >= oldest {
            if let segment {
                guard reading.regionId == nil, reading.segment == segment.rawValue else { continue }
                byTurn[reading.turn] = (reading.value, reading.halfWidth, 1)
            } else {
                // National: segment readings by share; a region's own report
                // (no segment) by the zone's population.
                let share: Double
                if let regionId = reading.regionId {
                    guard instrument == .regionalReport, reading.segment == nil else { continue }
                    share = SocietyGeography.populations[regionId] ?? 1
                } else if let raw = reading.segment, let id = SegmentId(rawValue: raw) {
                    share = Double(id.openingShare)
                } else {
                    share = 100
                }
                var cell = byTurn[reading.turn] ?? (0, 0, 0)
                cell.total += share * reading.value
                cell.width += share * reading.halfWidth
                cell.weight += share
                byTurn[reading.turn] = cell
            }
        }
        return byTurn.keys.sorted().compactMap { t in
            guard let cell = byTurn[t], cell.weight > 0 else { return nil }
            return BandPoint(turn: t, value: cell.total / cell.weight, halfWidth: cell.width / cell.weight)
        }
    }

    // MARK: The chips (§7.1.1)

    /// SIGHT: §2.8's band factor applied to a reference half-width; the
    /// word, never the number.
    var sightWord: String {
        let factor = service.readingBandFactor(state)
        return GridBandWord.word(forHalfWidth: BalanceConfig.gridSightReferenceHalfWidth * factor)
    }

    /// The displayed cascade risk: the service's estimate, else the stored
    /// estimate and its band; nil until either exists. Never the true
    /// `cascadeRisk`.
    var riskEstimate: GridBand? {
        if let estimate = serviceEstimate(.cascadeRisk, segment: nil, regionId: nil) {
            return GridBand(estimate)
        }
        guard state.cascadeRiskEstimate > 0 || state.cascadeRiskBand > 0 else { return nil }
        return GridBand(value: state.cascadeRiskEstimate, halfWidth: state.cascadeRiskBand,
                        source: .dataAdmin, turn: turn, biasNote: "From the best current estimate of private support.")
    }

    /// X* as the regime estimates it, in % of the street: the service's
    /// tipping-point estimate, else the one the risk estimate implies,
    /// risk = 100·(1 − X*/20) (§2.7).
    var tippingPointEstimate: Double? {
        if let estimate = serviceEstimate(.tippingPoint, segment: nil, regionId: nil) {
            return estimate.value
        }
        guard let risk = riskEstimate else { return nil }
        return max(0, BalanceConfig.societyTippingReference * (1 - risk.value / 100))
    }

    /// The word from the risk estimate's midpoint; nil with no estimate.
    var tippingWord: String? {
        riskEstimate.map { GridBandWord.tippingWord(forRisk: $0.value) }
    }

    /// The risk if fear is not renewed for eight turns, as estimated (§2.7).
    var outlookEstimate: Double? {
        guard riskEstimate != nil, state.cascadeOutlookEstimate > 0 else { return nil }
        return state.cascadeOutlookEstimate
    }

    /// The tipping-point estimate counts as one critical stat for the status
    /// banner at HIGH or SEVERE (§7.1.1). The estimate, never the truth.
    var tippingIsCritical: Bool {
        guard let risk = riskEstimate else { return false }
        return risk.value >= BalanceConfig.gridTippingHigh
    }

    // MARK: Incidents (§7.1.3 S5)

    /// Incidents the regime knows of: visible ones, and suppressed ones it
    /// learned of. Preempted ones never happened.
    func knownIncidents(sinceTurn: Int, regionId: String? = nil) -> [SocietyIncident] {
        state.incidents.filter { incident in
            incident.turn >= sinceTurn
                && (regionId == nil || incident.regionId == regionId)
                && (incident.outcome == .visible || (incident.outcome == .suppressed && incident.regimeKnows))
        }
    }

    // MARK: Drivers (§7.1.6)

    /// KNOWN DRIVERS for a segment over the last three turns, words only.
    func drivers(for segment: SegmentId, turns: Int = 3) -> [SocietyDriver] {
        state.drivers.filter { $0.segment == segment.rawValue && $0.turn > turn - turns - 1 }
    }
}
