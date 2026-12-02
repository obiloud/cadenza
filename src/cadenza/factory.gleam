import cadenza/providers.{
  type ChatModel, Anthropic, Ollama, OpenAI, PFloat, PInt,
}
import gleam/dict
import gleam/option.{None, Some}

/// A high-intelligence model configured for zero randomness.
/// Ideal for code generation, auditing, or legal analysis.
pub fn create_auditor(api_key: String) -> ChatModel {
  let params =
    dict.new()
    |> dict.insert("temperature", PFloat(0.0))
    |> dict.insert("max_tokens", PInt(4096))

  Anthropic("claude-3-7-sonnet-latest", Some(api_key), params, [], None)
}

/// A fast, low-cost model for routing or simple classification.
pub fn create_classifier(api_key: String) -> ChatModel {
  let params =
    dict.new()
    |> dict.insert("temperature", PFloat(0.3))

  OpenAI("gpt-4o-mini", Some(api_key), params, [], None)
}

/// A creative model with high 'top_p' for brainstorming and prose.
pub fn create_writer(api_key: String) -> ChatModel {
  let params =
    dict.new()
    |> dict.insert("temperature", PFloat(0.9))
    |> dict.insert("top_p", PFloat(0.95))

  OpenAI("gpt-4o", Some(api_key), params, [], None)
}

/// A local development fallback using Llama 3 via Ollama.
pub fn local_dev() -> ChatModel {
  let params = dict.new()
  Ollama("llama3.2", None, params, [], None)
}
