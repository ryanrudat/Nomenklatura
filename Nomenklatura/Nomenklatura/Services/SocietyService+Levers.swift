//
//  SocietyService+Levers.swift
//  Nomenklatura
//
//  P1 lane: Levers (design §2.9). Owns the society levers the Grid's
//  Society screen and the harness's `nextSocietyMove` play through
//  `apply(_:game:)`: the welfare level, targeted benefits, the survey and
//  the assessment request, Portal responsiveness and the equal-hearing
//  order (ruling R2); the law effects of `assembly_rights` and
//  `religious_tolerance` and the Year 99 reassessment, resolved at the
//  Standing Committee through `resolveAgendaItem`; and
//  `upkeepBreakdown`, the "Society" share of the Stability Maintenance
//  line that processEconomy charges a turn later (the Engine, benefits,
//  enforcement, dispersal, the Portal, compensation). One-off costs (the
//  survey, the Square's answers) are charged when signed or answered.
//
//  Every function is a stub until the lane lands: no move is accepted, the
//  upkeep is nothing, agenda items resolve to nothing.
//

import Foundation

extension SocietyService {

    /// Execute a lever (the UI's and the harness's path, after
    /// GridOrderService.sign has taken the directive point). Returns false
    /// when the move is not available or affordable.
    @discardableResult
    func apply(_ move: SocietyMove, game: Game) -> Bool {
        false
    }

    /// The "Society" lines of the Stability Maintenance bill, a pure function
    /// of the saved state (§2.10): the Engine 0.5, each targeted benefit,
    /// religious-law enforcement, assembly-law dispersal, the Portal's
    /// responsiveness and equal hearing, the Year 99 compensation.
    func upkeepBreakdown(game: Game) -> [(label: String, amount: Double)] {
        []
    }

    /// A society agenda item put to the vote (`.socialBudget` for welfare
    /// levels 0 and 4, `.historicalVerdict` for the reassessment) has been
    /// decided at `completeMeeting`.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
    }
}
