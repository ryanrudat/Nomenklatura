//
//  ScenarioOutputSchema.swift
//  Nomenklatura
//
//  The JSON schema sent with each scenario request as
//  `output_config.format`, so Claude's reply always parses as the shape
//  ScenarioValidator decodes (structured outputs). It mirrors the prompt's
//  OUTPUT FORMAT (ScenarioPromptBuilder.buildOutputFormat).
//
//  Within the API's limits (24 optional properties, 16 union-typed ones,
//  every object `additionalProperties: false`):
//  - statEffects and personalEffects list every valid stat as a required
//    integer; 0 means unchanged, and the validator drops zeros;
//  - a field that may be absent is optional rather than nullable, so the
//    schema has no union types.
//
//  Built once; encoded with sorted keys so the bytes never change between
//  requests (a changed schema recompiles and invalidates the prompt cache).
//

import Foundation

/// A JSON value for request bodies whose shape Swift types can't express
/// (a JSON schema).
indirect enum JSONValue: Encodable, Sendable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case int(Int)
    case bool(Bool)

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        }
    }
}

enum ScenarioOutputSchema {
    static let schema: JSONValue = object(
        [
            "templateId": string,
            "category": string,
            "format": string,
            "briefing": string,
            "presenterName": string,
            "presenterTitle": string,
            "narrativeConclusion": string,
            "options": .object(["type": .string("array"), "items": option]),
            "narrativeSummary": string,
            "charactersInvolved": .object(["type": .string("array"), "items": string]),
            "characterDetails": .object(["type": .string("array"), "items": characterDetail]),
            "plotThreads": plotThreads,
            "suggestedCallbackTurn": .object(["type": .string("integer")]),
        ],
        required: ["templateId", "category", "briefing", "presenterName", "options",
                   "narrativeSummary", "charactersInvolved", "characterDetails"]
    )

    private static let option: JSONValue = object(
        [
            "id": string,
            "archetype": enumeration(OptionArchetype.allCases.map(\.rawValue)),
            "shortDescription": string,
            "immediateOutcome": string,
            "statEffects": effects(ScenarioValidator.nationalStatKeys),
            "personalEffects": effects(ScenarioValidator.personalStatKeys),
            "followUpHook": string,
        ],
        required: ["id", "archetype", "shortDescription", "immediateOutcome", "statEffects", "personalEffects"]
    )

    private static let characterDetail: JSONValue = object(
        [
            "name": string,
            "title": string,
            "role": enumeration(["ally", "neutral", "antagonist", "authority", "subordinate"]),
            "dispositionHint": enumeration(["friendly", "hostile", "neutral", "wary"]),
        ],
        required: ["name"]
    )

    private static let plotThreads: JSONValue = object(
        [
            "continuesThreads": .object(["type": .string("array"), "items": string]),
            "introducesThread": object(["id": string, "title": string, "summary": string],
                                       required: ["id", "title", "summary"]),
        ],
        required: []
    )

    /// Every stat as a required integer (0 = unchanged).
    private static func effects(_ keys: [String]) -> JSONValue {
        object(Dictionary(uniqueKeysWithValues: keys.map { ($0, JSONValue.object(["type": .string("integer")])) }),
               required: keys)
    }

    private static let string: JSONValue = .object(["type": .string("string")])

    private static func enumeration(_ values: [String]) -> JSONValue {
        .object(["type": .string("string"), "enum": .array(values.map { .string($0) })])
    }

    private static func object(_ properties: [String: JSONValue], required: [String]) -> JSONValue {
        .object([
            "type": .string("object"),
            "properties": .object(properties),
            "required": .array(required.map { .string($0) }),
            "additionalProperties": .bool(false),
        ])
    }
}
