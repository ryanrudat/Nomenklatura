//
//  DeskView+ScenarioHandling.swift
//  Nomenklatura
//
//  Scenario loaded, confirmDecision, continue from narrative/newspaper
//

import SwiftUI

extension DeskView {

    // MARK: - Scenario Handling

    func handleScenarioLoaded(_ scenario: Scenario) {
        if scenario.format == .newspaper {
            let newspaper = NewspaperGenerator.shared.generateNewspaper(for: game)
            currentNewspaper = newspaper

            if SamizdatGenerator.shared.isSamizdatAvailable(for: game) {
                currentSamizdat = SamizdatGenerator.shared.generateSamizdat(for: game)
            } else {
                currentSamizdat = nil
            }

            currentScenario = nil
        } else {
            currentScenario = scenario
            currentNewspaper = nil
            currentSamizdat = nil
        }
        isAIGenerated = loadingState.isAIGenerated
        isTransitioning = false

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation {
                showContent = true
            }
        }
    }

    func confirmDecision() {
        guard let optionId = selectedOptionId,
              let scenario = currentScenario,
              let option = scenario.options.first(where: { $0.id == optionId }) else {
            return
        }

        let outcomeData = TurnCoordinator.shared.applyScenarioDecision(
            scenario: scenario,
            option: option,
            game: game,
            wasAIGenerated: isAIGenerated
        )

        selectedOptionId = nil

        onDecisionMade(outcomeData)
    }

    func continueFromNarrativeEvent() {
        guard let scenario = currentScenario else { return }

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: "Experienced: \(scenario.category.rawValue.capitalized)"
        )
        event.game = game
        game.events.append(event)

        currentScenario = nil
        selectedOptionId = nil

        continueInformationalTurnIfDeskIsClear()
    }

    func continueFromNewspaper() {
        guard let newspaper = currentNewspaper else { return }

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .newspaper,
            summary: "Read \(newspaper.publicationName): \(newspaper.headline.headline)"
        )
        event.game = game
        game.events.append(event)

        currentNewspaper = nil
        currentSamizdat = nil
        currentScenario = nil
        selectedOptionId = nil

        continueInformationalTurnIfDeskIsClear()
    }

    private func continueInformationalTurnIfDeskIsClear() {
        guard documentQueue.getActiveDocuments(for: game).isEmpty else { return }
        processEndTurnWithConsequences()
    }
}
