//
//  AIScenarioGenerator.swift
//  Nomenklatura
//
//  High-level service for AI-powered scenario generation with fallback
//

import Foundation

// MARK: - AI Scenario Generator

actor AIScenarioGenerator {
    static let shared = AIScenarioGenerator()

    // Cache for generated scenarios
    private var cache: [String: CachedScenario] = [:]
    private let cacheTimeout: TimeInterval = 300 // 5 minutes

    // Track failures for circuit breaker
    private var consecutiveFailures = 0
    private let maxFailures = 3
    private var circuitBreakerResetTime: Date?

    // MARK: - Public API

    /// Generate a scenario using AI, with fallback to local scenarios.
    /// The prompt must be pre-built on MainActor before calling this.
    func generateScenario(prompt: String, cacheKey: String) async -> ScenarioResult {
        await runPipeline(cacheKey: cacheKey) {
            try await self.generateFromAI(prompt: prompt)
        }
    }

    /// Generate a scenario using AI with prompt caching, falling back to local scenarios on failure.
    /// The systemPrompt is sent with cache_control markers; the userPrompt is dynamic per call.
    func generateScenario(systemPrompt: String, userPrompt: String, cacheKey: String) async -> ScenarioResult {
        await runPipeline(cacheKey: cacheKey) {
            try await self.generateFromAICached(systemPrompt: systemPrompt, userPrompt: userPrompt)
        }
    }

    /// Check if AI generation is available
    func isAvailable() async -> Bool {
        let aiEnabled = await MainActor.run { Secrets.isAIEnabled && Secrets.userAIEnabled }
        guard aiEnabled else { return false }
        guard !isCircuitOpen() else { return false }
        return await ClaudeClient.shared.checkConnection()
    }

    /// Clear the scenario cache
    func clearCache() {
        cache.removeAll()
    }

    /// Reset the circuit breaker (for testing/debugging)
    func resetCircuitBreaker() {
        consecutiveFailures = 0
        circuitBreakerResetTime = nil
    }

    // MARK: - Private Methods

    /// Shared pipeline: check AI availability, circuit breaker, cache, then run the provided generator and track the result.
    private func runPipeline(cacheKey: String, generate: () async throws -> (Scenario, ScenarioNarrativeMetadata)) async -> ScenarioResult {
        let aiEnabled = await MainActor.run { Secrets.isAIEnabled && Secrets.userAIEnabled }
        guard aiEnabled else {
            return .fallback(reason: "AI not configured")
        }
        if isCircuitOpen() {
            return .fallback(reason: "AI temporarily unavailable")
        }
        if let cached = getCachedScenario(key: cacheKey) {
            return .success(cached.scenario, cached.metadata)
        }
        do {
            let (scenario, metadata) = try await generate()
            cacheScenario(scenario, metadata: metadata, key: cacheKey)
            consecutiveFailures = 0
            return .success(scenario, metadata)
        } catch AIGeneratorError.refused(let category) {
            // The model declined this scenario: a content outcome, not an
            // outage, so it does not count toward the circuit breaker.
            return .fallback(reason: "AI declined the scenario (\(category ?? "no category"))")
        } catch {
            consecutiveFailures += 1
            if consecutiveFailures >= maxFailures {
                openCircuitBreaker()
            }
            return .fallback(reason: error.localizedDescription)
        }
    }

    private func generateFromAI(prompt: String) async throws -> (Scenario, ScenarioNarrativeMetadata) {
        let startTime = Date()
        let promptTokenEstimate = prompt.count / 4  // Rough estimate: 4 chars per token
        #if DEBUG
        print("[AI] Starting API call with ~\(promptTokenEstimate) input tokens...")
        #endif
        let response = try await ClaudeClient.shared.generateScenario(prompt: prompt)
        return try await parseScenarioResponse(response, startTime: startTime)
    }

    private func generateFromAICached(systemPrompt: String, userPrompt: String) async throws -> (Scenario, ScenarioNarrativeMetadata) {
        let startTime = Date()
        let promptTokenEstimate = (systemPrompt.count + userPrompt.count) / 4
        #if DEBUG
        print("[AI] Starting cached API call with ~\(promptTokenEstimate) total tokens (system+user)...")
        #endif
        let response = try await ClaudeClient.shared.generateScenario(systemPrompt: systemPrompt, userPrompt: userPrompt)
        #if DEBUG
        print("[AI] Cache creation tokens: \(response.usage.cache_creation_input_tokens ?? 0), cache read tokens: \(response.usage.cache_read_input_tokens ?? 0)")
        #endif
        return try await parseScenarioResponse(response, startTime: startTime)
    }

    /// Shared parsing: extract text, validate on MainActor, log metrics, return tuple or throw.
    private func parseScenarioResponse(_ response: ClaudeResponse, startTime: Date) async throws -> (Scenario, ScenarioNarrativeMetadata) {
        let duration = Date().timeIntervalSince(startTime)
        // A decline is an HTTP 200 whose content is empty or partial: check
        // it before reading the content.
        if response.stop_reason == "refusal" {
            logAIMetrics(promptTokens: response.usage.input_tokens, responseTokens: response.usage.output_tokens, duration: duration, success: false, error: "refusal")
            throw AIGeneratorError.refused(response.stop_details?.category)
        }
        logAIMetrics(promptTokens: response.usage.input_tokens, responseTokens: response.usage.output_tokens, duration: duration, success: true)
        guard let text = response.text else {
            throw AIGeneratorError.noContent
        }
        let result = await MainActor.run { ScenarioValidator.validate(response: text) }
        switch result {
        case .valid(let scenario, let metadata):
            return (scenario, metadata)
        case .invalid(let reason):
            logAIMetrics(promptTokens: response.usage.input_tokens, responseTokens: response.usage.output_tokens, duration: duration, success: false, error: reason)
            throw AIGeneratorError.validationFailed(reason)
        }
    }

    // MARK: - Diagnostics

    private func logAIMetrics(promptTokens: Int, responseTokens: Int, duration: TimeInterval, success: Bool, error: String? = nil) {
        #if DEBUG
        let status = success ? "SUCCESS" : "FAILED"
        print("[AI] \(status) | Duration: \(String(format: "%.2f", duration))s | Input: \(promptTokens) tokens | Output: \(responseTokens) tokens")
        if let error = error {
            print("[AI] Error: \(error)")
        }
        #endif
    }

    // MARK: - Caching

    private func getCachedScenario(key: String) -> CachedScenario? {
        guard let cached = cache[key] else { return nil }

        // Check if expired
        if Date().timeIntervalSince(cached.timestamp) > cacheTimeout {
            cache.removeValue(forKey: key)
            return nil
        }

        return cached
    }

    private func cacheScenario(_ scenario: Scenario, metadata: ScenarioNarrativeMetadata, key: String) {
        cache[key] = CachedScenario(scenario: scenario, metadata: metadata, timestamp: Date())

        // Clean old entries
        let now = Date()
        cache = cache.filter { now.timeIntervalSince($0.value.timestamp) < cacheTimeout }
    }

    // MARK: - Circuit Breaker

    private func isCircuitOpen() -> Bool {
        guard let resetTime = circuitBreakerResetTime else { return false }

        // Auto-reset after 60 seconds
        if Date() > resetTime {
            circuitBreakerResetTime = nil
            consecutiveFailures = 0
            return false
        }

        return true
    }

    private func openCircuitBreaker() {
        circuitBreakerResetTime = Date().addingTimeInterval(60)
    }
}

// MARK: - Result Types

enum ScenarioResult: Sendable {
    case success(Scenario, ScenarioNarrativeMetadata)
    case fallback(reason: String)

    var scenario: Scenario? {
        switch self {
        case .success(let scenario, _):
            return scenario
        case .fallback:
            return nil
        }
    }

    var metadata: ScenarioNarrativeMetadata? {
        switch self {
        case .success(_, let metadata):
            return metadata
        case .fallback:
            return nil
        }
    }

    var usedFallback: Bool {
        if case .fallback = self {
            return true
        }
        return false
    }
}

// MARK: - Errors

enum AIGeneratorError: LocalizedError, Sendable {
    case noContent
    case validationFailed(String)
    /// stop_reason "refusal", with its category when the API gives one.
    case refused(String?)

    var errorDescription: String? {
        switch self {
        case .noContent:
            return "AI returned no content"
        case .validationFailed(let reason):
            return "Validation failed: \(reason)"
        case .refused(let category):
            return "The model declined (\(category ?? "no category"))"
        }
    }
}

// MARK: - Cache Entry

private struct CachedScenario: Sendable {
    let scenario: Scenario
    let metadata: ScenarioNarrativeMetadata
    let timestamp: Date
}
