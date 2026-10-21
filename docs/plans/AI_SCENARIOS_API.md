# AI scenarios: the Claude API

How the game writes AI scenarios, after the move to Claude Sonnet 5.5 (2026-10-21).

## The path

- The app calls `ClaudeClient` (`Nomenklatura/Services/AI/ClaudeClient.swift`).
- `ClaudeClient` sends a POST to the proxy (`proxy/index.js`, Express on Railway) at `/api/messages`.
- The proxy forwards it to Anthropic's Messages API (`/v1/messages`) with the server's API key.
- With `Secrets.useDirectAPI`, the app calls the API itself.
- The proxy also serves five Gemini routes (grammar, educate, news, pearl, party-explanation). The game calls none of them.

## The request

| Setting | Value | Why |
|---|---|---|
| Model | `claude-sonnet-5-5` | $2 / $10 per million tokens; Sonnet 4.6 was $3 / $15 |
| `max_tokens` | 16000 | Thinking is on and counts toward the cap. The tokenizer counts about 30% more tokens than Sonnet 4.6's. |
| Thinking | adaptive (the default; not sent) | `disabled` returns a 400 on this model |
| `output_config.effort` | `low` | The starting point for content generation. Raise it if scenarios read thin or miscount the balance limits. |
| `output_config.format` | the JSON schema in `ScenarioOutputSchema.swift` | The reply always parses as the scenario shape (structured outputs) |
| `temperature` | not sent | Non-default sampling returns a 400. Variety comes from the prompt. |
| Prompt caching | `cache_control: ephemeral` on the system block | Unchanged. The body is encoded with sorted keys so its bytes are stable. |
| Timeout | 120 s | Thinking, plus the schema's one-time compile |

## The schema

`ScenarioOutputSchema` mirrors the prompt's OUTPUT FORMAT. It stays within the structured-outputs limits, which a test checks (`SettingScrubTests.testTheScenarioSchemaFitsStructuredOutputLimits`):
- at most 24 optional properties;
- at most 16 union-typed properties;
- every object `additionalProperties: false`.

`statEffects` and `personalEffects` list every stat as a required integer, with 0 for unchanged. The validator drops the zeros. The prompt tells the model the same thing.

## Declines and fallback

- **Declines.** Sonnet 5.5 can decline (HTTP 200, `stop_reason: "refusal"`, with a `stop_details.category`). `AIScenarioGenerator` checks for this before reading content and falls back to a canned scenario. A decline is a content outcome, not an outage, so it does not count toward the circuit breaker.
- **Server-side fallback.** The proxy adds `fallbacks: "default"` and the `server-side-fallback-2026-07-01` beta header to Sonnet 5.5 requests. The direct path adds them in the app. The fallback retries only `cyber` and `frontier_llm` declines (on Claude Sonnet 5); a `general_harms` decline is not retried.
- **Deploy.** The proxy change takes effect only once the proxy is redeployed. Until then, requests run without the fallback, and the game still works.

## Balance repair

Each option must stay within the trade-off limits in BalanceConfig:
- total good at most 25;
- total bad at most 25;
- net at most ±10.

The prompt states these limits, but the model sometimes miscounts. The first live Sonnet 5.5 call returned an option at net +16. `ScenarioValidator.rebalanced` now scales down whichever side is over, rounding toward zero; signs never flip and no value grows. An unknown stat key, or a single change over the per-stat cap, still rejects the scenario.

## Verified

- One live call through the deployed proxy on 2026-10-21: HTTP 200 in 22 s, schema-valid JSON, 5,880 tokens written to the cache. The balance check (since repaired) rejected that scenario.
- The repair and the schema limits are covered by tests.
- No live call has been made since the repair.
