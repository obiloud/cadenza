import cadenza/http
import cadenza/providers.{
  type ChatModel, type ChatResponse, type Message, type ParamValue,
  type ResponseFormat, type Role, type Tool, Anthropic, Assistant, Gemini,
  HuggingFace, Message, Ollama, OpenAI, System, User, WatsonX,
}
import gleam/dict.{type Dict}
import gleam/dynamic
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/option.{None, Some}
import gleam/result

// --- Re-exports for User Convenience ---

pub const user = User

pub const system = System

pub const assistant = Assistant

pub fn message(role: Role, content: String) -> Message {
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
  http.response(model, raw_json)
}

/// A helper to add or override parameters on an existing model.
pub fn with_param(model: ChatModel, key: String, value: ParamValue) -> ChatModel {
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
pub fn with_tools(model: ChatModel, tools: List(Tool)) -> ChatModel {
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

/// Represents the primitive and recursive types expected in a tool's 
/// argument schema.
pub type ExpectedType {
  /// A boolean value (true/false).
  EBool
  /// A floating-point number.
  EFloat
  /// An integer number.
  EInt
  /// A UTF-8 string.
  EString
  /// A list of items, where every item must match the nested `ExpectedType`.
  EList(ExpectedType)
  /// A nested object (dictionary) where keys are strings and values match 
  /// the specified `ExpectedType` mapping.
  EObject(Dict(String, ExpectedType))
}

/// Constructs a validation function for a set of required fields.
/// 
/// This is the entry point for sanitizing LLM tool calls. It ensures the 
/// top-level arguments match your defined FinTech schema.
pub fn make_simple_validator(
  required_fields: Dict(String, ExpectedType),
) -> fn(dynamic.Dynamic) -> Result(json.Json, List(decode.DecodeError)) {
  fn(input) { validate_object_logic(input, required_fields) }
}

/// The core recursive logic for validating an object's fields.
/// 
/// It iterates through the expected schema, runs a decoder for each field, 
/// and collects any errors. Extra fields not in the schema are silently ignored.
fn validate_object_logic(
  input: dynamic.Dynamic,
  required_fields: Dict(String, ExpectedType),
) -> Result(json.Json, List(decode.DecodeError)) {
  required_fields
  |> dict.to_list()
  |> list.map(fn(pair) {
    let #(key, expected) = pair
    let field_decoder = {
      use out <- decode.field(key, get_decoder(expected))
      decode.success(out)
    }

    decode.run(input, field_decoder)
    |> result.map(fn(json_val) { #(key, json_val) })
  })
  |> result.all()
  |> result.map(json.object)
}

/// Recursively generates a `decode.Decoder` based on the `ExpectedType`.
fn get_decoder(expected: ExpectedType) -> decode.Decoder(json.Json) {
  case expected {
    EBool -> decode.bool |> decode.map(json.bool)
    EFloat -> decode.float |> decode.map(json.float)
    EInt -> decode.int |> decode.map(json.int)
    EString -> decode.string |> decode.map(json.string)

    EList(inner) -> {
      decode.list(get_decoder(inner))
      |> decode.map(json.preprocessed_array)
    }

    // For nested objects, we use decode.then to jump back into 
    // the object validation logic.
    EObject(inner_fields) -> {
      decode.then(decode.dynamic, fn(dynamic_val) {
        let result = validate_object_logic(dynamic_val, inner_fields)
        case result {
          Ok(obj) -> decode.success(obj)
          Error(_) -> decode.failure(json.null(), "Expected object")
        }
      })
    }
  }
}
