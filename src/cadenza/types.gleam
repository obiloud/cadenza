import gleam/dict.{type Dict}
import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode.{type DecodeError}
import gleam/json.{type Json}
import gleam/option.{type Option}

/// Response 
pub type ResponseFormat {
  Text
  JsonObject
  JsonSchema(name: String, schema: json.Json)
}

/// Represents a function the LLM can call
pub type Tool {
  Tool(
    name: String,
    description: String,
    // We represent the JSON Schema of the parameters as a Gleam JSON object
    parameters: Json,
    validator: fn(Dynamic) -> Result(Json, List(DecodeError)),
  )
}

/// Represents the model's request to execute a tool
pub type ToolCall {
  ToolCall(
    id: String,
    name: String,
    // Store as Json to preserve objects/nested structures
    arguments: Json,
  )
}

/// The role of the message author.
/// - `System`: High-level instructions for the model.
/// - `User`: The person or process asking the question.
/// - `Assistant`: The AI's previous responses.
/// - `ToolRole`: Used when sending the tool's result back to the LLM.
pub type Role {
  User
  System
  Assistant
  ToolRole
}

/// A single interaction in a conversation.
pub type Message {
  Message(
    role: Role,
    content: String,
    tool_calls: Option(List(ToolCall)),
    tool_call_id: Option(String),
    // Used only when role == ToolRole
  )
}

/// A type-safe container for LLM parameters.
/// Since Gleam Dicts require a single value type, we wrap 
/// different data types in this union.
pub type ParamValue {
  PFloat(Float)
  PInt(Int)
  PBool(Bool)
  PString(String)
  PList(List(String))
}

/// The core Union Type representing supported LLM providers.
/// Each constructor contains the model name, an optional API key, 
/// and a dictionary of parameters.
pub type ChatModel {
  OpenAI(
    model: String,
    api_key: Option(String),
    parameters: Dict(String, ParamValue),
    tools: List(Tool),
    format: Option(ResponseFormat),
  )
  Anthropic(
    model: String,
    api_key: Option(String),
    parameters: Dict(String, ParamValue),
    tools: List(Tool),
    format: Option(ResponseFormat),
  )
  Ollama(
    model: String,
    api_key: Option(String),
    parameters: Dict(String, ParamValue),
    tools: List(Tool),
    format: Option(ResponseFormat),
  )
  Gemini(
    model: String,
    api_key: Option(String),
    parameters: Dict(String, ParamValue),
    tools: List(Tool),
    format: Option(ResponseFormat),
  )
  HuggingFace(
    model: String,
    api_key: Option(String),
    parameters: Dict(String, ParamValue),
    tools: List(Tool),
    format: Option(ResponseFormat),
  )
  WatsonX(
    model: String,
    api_key: Option(String),
    parameters: Dict(String, ParamValue),
    tools: List(Tool),
    format: Option(ResponseFormat),
  )
}

/// Normalized usage metadata to track costs and performance.
pub type Usage {
  Usage(prompt_tokens: Int, completion_tokens: Int, total_tokens: Int)
}

/// The final result returned to the user, including metadata.
pub type ChatResponse {
  ChatResponse(
    message: Message,
    finish_reason: Option(String),
    usage: Usage,
    raw: String,
  )
}
