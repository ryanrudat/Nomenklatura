//
//  ReserveCadreNames.swift
//  Nomenklatura
//
//  Name pools for generated cadres of the nomenklatura reserve, in the
//  cast's mixed naming convention (the PlayerFamily pools). Invented
//  names only — no real leader's surname.
//

import Foundation

enum ReserveCadreNames {
    static let givenNames = [
        "Pavel", "Anya", "Viktor", "Mira", "Stefan", "Lena", "Tomas", "Vera",
        "Karel", "Dana", "Margaret", "Konstantin", "Irene", "Helena", "Gregor",
        "Camilla", "Anna", "Elena", "Marta", "Sonia", "Edmund", "Walter", "Ruth", "Oskar",
    ]

    static let surnames = [
        "Halloran", "Dvorak", "Lindqvist", "Maddox", "Petrak", "Ostrowski", "Calder",
        "Hollis", "Marek", "Szabo", "Thorne", "Weller", "Janssen", "Pryor", "Harwood",
        "Varga", "Holub", "Sedlak", "Brennan", "Kowal", "Draper", "Fennick", "Grabowski",
        "Pell", "Tomasek", "Wexler", "Aldous", "Rydell",
    ]

    /// A seeded name not already in use; falls back to a numbered name once
    /// the pools are exhausted.
    static func draw(avoiding used: Set<String>, using rng: inout SeededRNG) -> String {
        for _ in 0..<24 {
            let given = givenNames.randomElement(using: &rng) ?? "Pavel"
            let surname = surnames.randomElement(using: &rng) ?? "Marek"
            let name = "\(given) \(surname)"
            if !used.contains(name) { return name }
        }
        var serial = 2
        while used.contains("Pavel Marek \(serial)") { serial += 1 }
        return "Pavel Marek \(serial)"
    }
}
