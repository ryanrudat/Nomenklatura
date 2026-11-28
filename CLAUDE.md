# Nomenklatura design handoff

The approved Unreal room designs and the Swift title and leader chooser define the new app presentation. Replace the previous app design as part of this migration. Move each active route to its new screen, then remove the superseded screen, navigation, and unused art once its callers have moved. Keep one player-facing route for each feature.

## Where to start

- The title is in [TitleScreenView.swift](Nomenklatura/Nomenklatura/Views/Start/TitleScreenView.swift). It opens the saved term or takes the player to the new term chooser.
- The active chooser is [LeaderSelectView.swift](Nomenklatura/Nomenklatura/Views/Start/LeaderSelectView.swift). [ContentView.swift](Nomenklatura/Nomenklatura/ContentView.swift) wires both screens to the Swift campaign and save flow.
- The room references and captures are in the local Unreal project at `/Users/ryanrudat/Desktop/Apps/NomenklaturaUnreal`. The `LawDesk_Organization` preview includes the title, chooser, Chairman’s Office, and State Board navigation.
- Follow the established flat 2D cutouts, retro-futuristic state rooms, typography, single-star flag, and official portrait treatment. Official portraits use the same simplified faces, flat shapes, and restrained shading as the in-room cutouts. The uniform, flag, and portrait framing give them their official character. Give each migrated route a usable iPhone layout based on the approved design.

## Keep the game state and faction identities

The Swift campaign owns rules, saves, identities, offices, and factions. Reuse these systems as each view is replaced. Keep the Board, promotions and vacancies, law and meeting flows, and persistent room rosters connected to the same game state.

Read the active campaign’s `playerFactions` and fall back to [PlayerFactionConfig.allFactions](Nomenklatura/Nomenklatura/Models/PlayerFaction.swift). Retain the faction IDs, names, abilities, vulnerabilities, and starting relationships already defined in Swift.

| Playable faction | Swift ID |
| --- | --- |
| The League | `youth_league` |
| The Red Families | `princelings` |
| The Reform Circle | `reformists` |
| The Old Guard | `old_guard` |
| The Provincials | `regional` |

Use the single official-portrait chooser for all five named starts. Morvesk begins in the League, Ozvane in the Red Families, Kovarn in the Reform Circle, Valesk in the Old Guard, and Bodeth in the Provincials. Keep their fixed affiliations and the vacancy each leaves behind. Another Comrade offers all five affiliations and leaves the opening officeholders in place. Verify starting and resuming a term and reaching the feature from its normal route as each redesign lands.

