//
//  BalanceConfig+Ministry.swift
//  Nomenklatura
//
//  State Ministry (Year 104) tunables (design §10.7). Each later phase adds
//  its rows here: P1 the Dashboard Session and Remaking retunes, P2 the
//  Flagship, Recall, Swap and Drive, P4a the Ministry Audit and the
//  Statistics Order. `ministryAuditCorruptThreshold` and
//  `ministryAuditEvidenceBase` stay in BalanceConfig's Tier D block until
//  P4a deletes the latter.
//

import Foundation

extension BalanceConfig {
    // MARK: - State Ministry (Year 104) (StateMinistryActionService)

    /// Active projects the bureau can run at once: the Flagship and the
    /// Redress Drive share this cap (§10.7.2, §10.7.9).
    static var ministryProjectCap: Int = 2
}
