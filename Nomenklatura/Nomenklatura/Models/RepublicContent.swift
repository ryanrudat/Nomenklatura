//
//  RepublicContent.swift
//  Nomenklatura
//
//  The content edition of the game: the Year 104 setting (§1.6). Every game
//  the bootstrap creates records `variables["content_version"]`, and the app
//  resumes only games of the current edition; an archived dossier from an
//  earlier edition is shown on the campaign screen with a delete button and
//  is never migrated.
//

import Foundation

enum RepublicContent {
    /// The content edition. "1" was the first edition's setting; "2" is the
    /// People's Socialist Republic in Year 104.
    static let version = "2"

    /// The campaign id of the current edition.
    static let campaignId = "psr104"

    /// The `Game.variables` key that records a game's content edition.
    static let versionKey = "content_version"

    /// Whether a game belongs to the current edition and can be resumed.
    static func isCurrent(_ game: Game) -> Bool {
        game.variables[versionKey] == version
    }
}
