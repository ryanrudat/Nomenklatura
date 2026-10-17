//
//  DeskView+Lifecycle.swift
//  Nomenklatura
//
//  View lifecycle handlers: turn changes and onAppear
//

import SwiftUI

extension DeskView {

    // MARK: - View Lifecycle

    func handleTurnChange(_ newValue: Int) {
        showContent = false
        showDynamicEvent = false
        showFullNewspaper = false
        showFullScenario = false
        showDocumentDetail = false
        selectedDocument = nil
        currentScenario = nil
        currentNewspaper = nil
        currentSamizdat = nil
        currentDynamicEvent = nil
        hasDisplayedContentForTurn = false
        duplicateScenarioRetryCount = 0

        TurnCoordinator.shared.startTurn(game: game)

        if newValue != previousTurn && newValue > 1 {
            previousTurn = newValue
            isTransitioning = true
        }

        startBackgroundLoading()
    }

    func handleOnAppear() {
        previousTurn = game.turnNumber

        if hasDisplayedContentForTurn {
            return
        }

        if loadingState.hasCachedContent(for: game.turnNumber) {
            applyCachedContent()
        } else if !loadingState.isLoading {
            if game.turnNumber > 1 {
                isTransitioning = true
            }
            startBackgroundLoading()
        } else if loadingState.isLoading && game.turnNumber > 1 {
            isTransitioning = true
        }
    }
}
