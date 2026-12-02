import gleam/dict.{type Dict}
import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode.{
  type DecodeError as DynamicDecodeError, type Decoder,
}
import gleam/json.{type DecodeError, type Json}
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string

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
    validator: fn(Dynamic) -> Result(Json, List(DynamicDecodeError)),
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

/// Converts a dictionary of project-specific parameters into a list of JSON fields.
/// This is primarily used to map configuration values (like `temperature` or 
/// `max_tokens`) into the final request body sent to the provider.
pub fn params_to_fields(
  params: Dict(String, ParamValue),
) -> List(#(String, json.Json)) {
  params
  |> dict.to_list
  |> list.map(fn(pair) {
    let #(key, value) = pair
    let json_val = case value {
      PFloat(f) -> json.float(f)
      PInt(i) -> json.int(i)
      PBool(b) -> json.bool(b)
      PString(s) -> json.string(s)
      PList(l) -> json.array(l, json.string)
    }
    #(key, json_val)
  })
}

/// Transforms a high-level `Message` record into the JSON structure expected by 
/// OpenAI-compatible APIs. 
/// 
/// It accepts a specialized `encode_tool_call_result` function to handle 
/// provider-specific differences in how tool execution data is returned to 
/// the model (e.g., Anthropic vs. OpenAI).
pub fn encode_message(
  message: Message,
  tools tools: List(Tool),
  args_as_object as_object: Bool,
  encoder encode_tool_call_result: fn(Message) -> json.Json,
) -> json.Json {
  case message.role {
    System ->
      json.object([
        #("role", json.string("system")),
        #("content", json.string(message.content)),
      ])

    User ->
      json.object([
        #("role", json.string("user")),
        #("content", json.string(message.content)),
      ])

    Assistant -> {
      let fields = [
        #("role", json.string("assistant")),
        #("content", json.string(message.content)),
      ]

      // If the assistant made tool calls, we must include them in the history
      // so the model maintains context of its previous actions.
      case message.tool_calls {
        Some(calls) -> {
          let encoded_calls =
            json.array(calls, encode_tool_call(_, tools, as_object))
          json.object(list.append(fields, [#("tool_calls", encoded_calls)]))
        }
        None -> json.object(fields)
      }
    }

    ToolRole -> encode_tool_call_result(message)
  }
}

/// Encodes the result of a tool execution. This creates a message with the 
/// `tool` role and links it to a specific `tool_call_id`. 
/// 
/// This is the "return" leg of the tool loop, providing the data requested 
/// by the model (e.g., database records or API responses).
pub fn encode_tool_call_result(message: Message) -> json.Json {
  json.object([
    #("role", json.string("tool")),
    #("tool_call_id", json.string(option.unwrap(message.tool_call_id, ""))),
    #("content", json.string(message.content)),
  ])
}

/// Maps a `cadenza.Tool` definition to the "function" format required for 
/// tool registration. This allows the model to understand the tool's 
/// purpose and the schema of its required arguments.
pub fn encode_tool(tool: Tool) -> json.Json {
  json.object([
    #("type", json.string("function")),
    #(
      "function",
      json.object([
        #("name", json.string(tool.name)),
        #("description", json.string(tool.description)),
        #("parameters", tool.parameters),
      ]),
    ),
  ])
}

/// Encodes an outgoing tool call generated by the model. 
pub fn encode_tool_call(
  call: ToolCall,
  tools available_tools: List(Tool),
  args_as_object as_object: Bool,
  // Set True for Ollama, False for OpenAI
) -> json.Json {
  let tool_def = list.find(available_tools, fn(t) { t.name == call.name })

  // Validation Logic
  let validated_args = case tool_def {
    Ok(_tool) -> {
      // In a real implementation, you'd use a JSON Schema validator here.
      // For now, we ensure we are sending the structured Json we have.
      call.arguments
    }
    Error(_) -> {
      // If tool doesn't exist, we send empty or handle error
      json.object([])
    }
  }

  // Encoding Logic
  let args_field = case as_object {
    True -> validated_args
    False -> json.string(json.to_string(validated_args))
  }

  json.object([
    #("id", json.string(call.id)),
    #("type", json.string("function")),
    #(
      "function",
      json.object([
        #("name", json.string(call.name)),
        #("arguments", args_field),
      ]),
    ),
  ])
}

/// Maps the generic `ResponseFormat` to OpenAI's strict schema format. 
/// 
/// For `JsonSchema`, it enables `strict: true` to provide the structural 
/// guarantees necessary for financial auditing and machine-readable logs 
/// in the Revenue Integrity Guard.
pub fn encode_response_format(format: ResponseFormat) -> json.Json {
  case format {
    Text -> json.object([#("type", json.string("text"))])
    JsonObject -> json.object([#("type", json.string("json_object"))])
    JsonSchema(name, schema) -> {
      json.object([
        #("type", json.string("json_schema")),
        #(
          "json_schema",
          json.object([
            #("name", json.string(name)),
            #("strict", json.bool(True)),
            #("schema", schema),
          ]),
        ),
      ])
    }
  }
}

pub fn tool_call_decoder(available_tools: List(Tool)) -> Decoder(ToolCall) {
  use id <- decode.field("id", decode.string)
  use name <- decode.subfield(["function", "name"], decode.string)
  use raw_input <- decode.subfield(["function", "arguments"], decode.dynamic)
  use arguments <- decode.then(tool_call_arguments_decoder(
    name,
    raw_input,
    available_tools,
  ))

  decode.success(ToolCall(id:, name:, arguments:))
}

// Decodes a tool call arguments object
pub fn tool_call_arguments_decoder(
  name name: String,
  raw input_dyn: Dynamic,
  tools available_tools: List(Tool),
) -> Decoder(json.Json) {
  // We use decode.then to perform custom validation logic that can fail the decoder
  decode.then(decode.success(input_dyn), fn(input_dyn) {
    // Verify the tool actually exists (catches hallucinated tool names)
    case list.find(available_tools, fn(t) { t.name == name }) {
      Ok(tool) -> {
        // Validate the dynamic input against the tool's schema
        case tool.validator(input_dyn) {
          Ok(validated_args) -> {
            decode.success(validated_args)
          }
          Error(_) -> {
            // Fail the decoder if the schema is wrong (e.g., nested objects instead of strings)
            decode.failure(json.null(), "Malformed arguments for " <> tool.name)
          }
        }
      }
      Error(_) -> {
        // The model hallucinated a tool we didn't give it!
        decode.failure(json.null(), "Unknown tool: " <> name)
      }
    }
  })
}

pub fn decode_error_to_string(error: DecodeError) -> String {
  case error {
    json.UnexpectedEndOfInput -> "Unexpected end of input"
    json.UnexpectedByte(b) -> "Unexpected byte `" <> b
    json.UnexpectedSequence(b) -> "Unexpected sequence `" <> b
    json.UnableToDecode(errors) ->
      "Unexpected format: "
      <> string.join(list.map(errors, dynamic_error_to_string), ", ")
  }
}

pub fn dynamic_error_to_string(error: DynamicDecodeError) -> String {
  "Expected "
  <> error.expected
  <> ", found "
  <> error.found
  <> " at "
  <> string.join(error.path, ".")
}
