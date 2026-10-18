//
//  ReserveCadreNames.swift
//  Nomenklatura
//
//  Names for generated cadres of the nomenklatura reserve. A thin wrapper
//  over NameCulture's Republic pools, kept for its callers' API.
//

import Foundation

enum ReserveCadreNames {
    /// Republic given names, for callers that compose their own.
    static let givenNames: [String] = NameCulture.republic.masculineGiven + NameCulture.republic.feminineGiven

    /// Republic surnames: a stem and a home suffix.
    static let surnames: [String] = NameCulture.republicStems.enumerated().map { index, stem in
        stem + NameCulture.allRepublicSuffixes[index % NameCulture.allRepublicSuffixes.count]
    }

    /// A seeded Republic name not already in use; NameCulture falls back to
    /// a numbered name once the pools are exhausted.
    static func draw(avoiding used: Set<String>, using rng: inout SeededRNG) -> String {
        let gender: NameGender = Bool.random(using: &rng) ? .masculine : .feminine
        return NameCulture.draw(.republic, gender: gender, avoiding: used, using: &rng)
    }
}
