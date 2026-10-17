//
//  TechEra.swift
//  Nomenklatura
//
//  Five control-technology eras. Each era raises the ceilings on the
//  surveillance stack's layer levels and unlocks tools for the agencies that
//  run them. The type name and the Int raw values are logic keys
//  (`currentTechEraRaw`, `SectorRecipe.requiredTechEra`). Progress today
//  still follows completed Five-Year Plans; the control-tech progress step
//  (§1.5, `processControlTech`) replaces it when the engine lands.
//

import Foundation

enum TechEra: Int, Codable, Comparable, CaseIterable {
    case networked    = 0   // Game start: the half-built Grid
    case platform     = 1   // Bulk and rules: pass codes, payment feeds, liaison cells
    case smartCity    = 2   // Fusion across silos: the National Loom
    case predictive   = 3   // Forewarning lists, AI censors, the programmable vel
    case autonomous   = 4   // Flag-to-task with thin review

    var displayName: String {
        switch self {
        case .networked:  return "Networked"
        case .platform:   return "Platform"
        case .smartCity:  return "Smart City"
        case .predictive: return "Predictive"
        case .autonomous: return "Autonomous"
        }
    }

    var description: String {
        switch self {
        case .networked:
            return "Real-name accounts, super-apps, digital payments and a firewall. Lookups by name, silo by silo; the Grid half-built and short of staff."
        case .platform:
            return "Bulk and rules: the Passage Code colors travel passes by rule, payment feeds run in real time, liaison cells sit inside the firms, village gates sniff phones."
        case .smartCity:
            return "Fusion across silos. The National Loom joins the files, and a city's cameras follow one person from gate to gate."
        case .predictive:
            return "Forewarning lists for people already listed, censors that read irony and a second script, the programmable vel, and a contested unified score."
        case .autonomous:
            return "Flag-to-task with thin review, persona flooding at scale, reach abroad at full strength. The machine runs itself, and nobody knows what it knows."
        }
    }

    nonisolated static func < (lhs: TechEra, rhs: TechEra) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Compute the era a player should be in given their plan history.
    /// Platform requires 1 completed plan (any rating ≥ partial).
    /// Smart City requires 1 Pacesetter (4/4) plan.
    /// Predictive requires 2 Pacesetter plans.
    /// Autonomous requires 3 Pacesetter plans.
    static func era(forCompletedPlans completedPlans: Int, pacesetterPlans: Int) -> TechEra {
        if pacesetterPlans >= 3 { return .autonomous }
        if pacesetterPlans >= 2 { return .predictive }
        if pacesetterPlans >= 1 { return .smartCity }
        if completedPlans >= 1 { return .platform }
        return .networked
    }

    /// Player-facing announcement when an era is adopted (notifications and Codex events).
    var unlockHeadline: String {
        switch self {
        case .networked:  return "The Networked State"
        case .platform:   return "The Platform State"
        case .smartCity:  return "The Smart City"
        case .predictive: return "The Predictive State"
        case .autonomous: return "The Autonomous State"
        }
    }
}
