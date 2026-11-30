import cadenza/internal/decode
import cadenza/internal/http
import cadenza/types.{
  type ChatModel, type ChatResponse, type Message, type ResponseFormat,
  Anthropic, Assistant, Gemini, HuggingFace, Message, Ollama, OpenAI, System,
  User, WatsonX,
}
import gleam/dict
import gleam/option.{None, Some}
import gleam/result

// --- Re-exports for User Convenience ---

pub const user = User

pub const system = System

pub const assistant = Assistant

pub fn message(role: types.Role, content: String) -> Message {
  Message(role, content, tool_call_id: None, tool_calls: None)
}

// --- Provider Factories ---

/// Initialize an Anthropic model.
pub fn anthropic(model name: String, api_key key: String) -> ChatModel {
  Anthropic(name, Some(key), dict.new(), [], None)
}

/// Initialize a Gemini model.
pub fn gemini(model name: String, api_key key: String) -> ChatModel {
  Gemini(name, Some(key), dict.new(), [], None)
}

/// Initialize a HuggingFace model.
pub fn huggingface(model name: String, api_key key: String) -> ChatModel {
  HuggingFace(name, Some(key), dict.new(), [], None)
}

/// Initialize a local Ollama model (no API key required).
pub fn ollama(
  model name: String,
  api_key key: option.Option(String),
) -> ChatModel {
  Ollama(name, key, dict.new(), [], None)
}

/// Initialize an OpenAI model.
pub fn openai(model name: String, api_key key: String) -> ChatModel {
  OpenAI(name, Some(key), dict.new(), [], None)
}

/// Initialize a WatsonX model.
pub fn watsonx(model name: String, api_key key: String) -> ChatModel {
  WatsonX(name, Some(key), dict.new(), [], None)
}

// --- The Core Action ---

/// Sends a list of messages to the specified model and returns a decoded response.
pub fn complete(
  model: ChatModel,
  messages: List(Message),
) -> Result(ChatResponse, String) {
  use raw_json <- result.try(http.call(model, messages))
  decode.response(model, raw_json)
}

/// A helper to add or override parameters on an existing model.
pub fn with_param(
  model: ChatModel,
  key: String,
  value: types.ParamValue,
) -> ChatModel {
  case model {
    OpenAI(m, k, p, t, f) -> OpenAI(m, k, dict.insert(p, key, value), t, f)
    Anthropic(m, k, p, t, f) ->
      Anthropic(m, k, dict.insert(p, key, value), t, f)
    Ollama(m, k, p, t, f) -> Ollama(m, k, dict.insert(p, key, value), t, f)
    Gemini(m, k, p, t, f) -> Gemini(m, k, dict.insert(p, key, value), t, f)
    HuggingFace(m, k, p, t, f) ->
      HuggingFace(m, k, dict.insert(p, key, value), t, f)
    WatsonX(m, k, p, t, f) -> WatsonX(m, k, dict.insert(p, key, value), t, f)
  }
}

/// A helper to enforce a response format
pub fn with_tools(model: ChatModel, tools: List(types.Tool)) -> ChatModel {
  case model {
    OpenAI(m, k, p, _, f) -> OpenAI(m, k, p, tools, f)
    Anthropic(m, k, p, _, f) -> Anthropic(m, k, p, tools, f)
    Ollama(m, k, p, _, f) -> Ollama(m, k, p, tools, f)
    Gemini(m, k, p, _, f) -> Gemini(m, k, p, tools, f)
    HuggingFace(m, k, p, _, f) -> HuggingFace(m, k, p, tools, f)
    WatsonX(m, k, p, _, f) -> WatsonX(m, k, p, tools, f)
  }
}

/// A helper to enforce a response format
pub fn with_response_format(
  model: ChatModel,
  format: ResponseFormat,
) -> ChatModel {
  case model {
    OpenAI(m, k, p, t, _) -> OpenAI(m, k, p, t, Some(format))
    Anthropic(m, k, p, t, _) -> Anthropic(m, k, p, t, Some(format))
    Ollama(m, k, p, t, _) -> Ollama(m, k, p, t, Some(format))
    Gemini(m, k, p, t, _) -> Gemini(m, k, p, t, Some(format))
    HuggingFace(m, k, p, t, _) -> HuggingFace(m, k, p, t, Some(format))
    WatsonX(m, k, p, t, _) -> WatsonX(m, k, p, t, Some(format))
  }
}
