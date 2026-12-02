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

// ANTHROPIC

pub const anthropic_default_url = "https://api.anthropic.com/v1/messages"

/// Generates the mandatory headers for Anthropic's Messages API.
/// Includes the API key and the required 'anthropic-version'.
pub fn anthropic_get_headers(api_key: Option(String)) -> List(#(String, String)) {
  let base = [
    #("content-type", "application/json"),
    #("anthropic-version", "2023-06-01"),
  ]

  case api_key {
    Some(key) -> [#("x-api-key", key), ..base]
    None -> base
  }
}

/// Encodes the Anthropic-specific request body.
/// Unlike OpenAI, Anthropic separates the system prompt from the message history.
pub fn anthropic_encode_body(
  model_name: String,
  messages: List(Message),
  params: Dict(String, ParamValue),
  tools: List(Tool),
  format: Option(ResponseFormat),
) -> json.Json {
  // Extract the system prompt if it exists
  let #(system_content, chat_history) =
    anthropic_extract_system_prompt(messages)

  // Build the base fields
  let base_fields = [
    #("model", json.string(model_name)),
    #(
      "messages",
      json.array(chat_history, encode_message(
        _,
        tools: tools,
        args_as_object: False,
        encoder: anthropic_encode_tool_call_result,
      )),
    ),
  ]

  // Conditionally add the system field
  let fields_with_system = case system_content {
    Some(content) -> [#("system", json.string(content)), ..base_fields]
    None -> base_fields
  }

  // Attach tools if provided
  let tools_fields = {
    let encoded_tools = list.map(tools, anthropic_encode_tool)
    [#("tools", json.preprocessed_array(encoded_tools))]
  }

  // Conditionally attach structured output format
  let response_format_fields = case format {
    Some(fmt) -> [
      #("response_format", anthropic_encode_response_format(fmt)),
    ]
    None -> []
  }
  // Merge parameters (max_tokens is mandatory for Anthropic)
  params_to_fields(params)
  |> list.append(fields_with_system)
  |> list.append(tools_fields)
  |> list.append(response_format_fields)
  |> json.object()
}

pub fn anthropic_encode_tool(tool: Tool) -> json.Json {
  json.object([
    #("name", json.string(tool.name)),
    #("description", json.string(tool.description)),
    #("input_schema", tool.parameters),
    // Anthropic uses 'input_schema'
  ])
}

pub fn anthropic_encode_response_format(format: ResponseFormat) -> json.Json {
  case format {
    // Anthropic handles plain text by default
    Text -> json.null()

    // Anthropic doesn't have a "JSON Mode" flag.
    // For JsonObject, we rely on the System Prompt "Always return JSON".
    JsonObject -> json.null()

    // This is the power move for Revenue Integrity.
    // It maps to Anthropic's 'tool_choice' to force a schema-valid response.
    JsonSchema(name, _) -> {
      json.object([#("type", json.string("tool")), #("name", json.string(name))])
    }
  }
}

pub fn anthropic_encode_tool_call_result(message: Message) -> json.Json {
  json.object([
    #("role", json.string("user")),
    #(
      "content",
      json.preprocessed_array([
        json.object([
          #("type", json.string("tool_result")),
          #("tool_use_id", json.string(option.unwrap(message.tool_call_id, ""))),
          #("content", json.string(message.content)),
          // Anthropic allows you to explicitly flag errors
          #("is_error", json.bool(False)),
        ]),
      ]),
    ),
  ])
}

/// The decoder now requires the list of tools to enforce schema validation.
pub fn anthropic_tool_call_decoder(
  available_tools: List(Tool),
) -> Decoder(ToolCall) {
  use id <- decode.field("id", decode.string)
  use name <- decode.field("name", decode.string)

  // Anthropic returns the arguments as an object in the "input" field.
  // We extract it as a raw Dynamic first so we can validate it.
  use raw_input <- decode.field("input", decode.dynamic)

  use arguments <- decode.then(tool_call_arguments_decoder(
    name,
    raw_input,
    available_tools,
  ))

  decode.success(ToolCall(id:, name:, arguments:))
}

pub fn anthropic_message_decoder(
  available_tools: List(Tool),
) -> Decoder(Message) {
  use blocks <- decode.field(
    "content",
    decode.list(
      of: decode.one_of(
        {
          use txt <- decode.field(
            "text",
            decode.string |> decode.map(fn(s) { #(s, option.None) }),
          )
          decode.success(txt)
        },
        [
          anthropic_tool_call_decoder(available_tools)
          |> decode.map(fn(tc) { #("", option.Some(tc)) }),
        ],
      ),
    ),
  )

  decode.success(
    list.fold(
      blocks,
      Message(Assistant, "", option.None, option.None),
      fn(acc, block) {
        case block {
          #(txt, option.None) -> Message(..acc, content: acc.content <> txt)
          #(_, option.Some(tc)) -> {
            let existing = option.unwrap(acc.tool_calls, [])
            Message(..acc, tool_calls: option.Some(list.append(existing, [tc])))
          }
        }
      },
    ),
  )
}

pub fn finish_reason_decoder() -> Decoder(option.Option(String)) {
  decode.optionally_at(
    ["message", "stop_reason"],
    option.None,
    decode.optional(decode.string),
  )
}

pub fn usage_decoder() -> Decoder(Usage) {
  use prompt_tokens <- decode.subfield(["usage", "input_tokens"], decode.int)
  use completion_tokens <- decode.subfield(
    ["usage", "output_tokens"],
    decode.int,
  )
  use total_tokens <- decode.subfield(
    ["usage", "total_tokens"],
    decode.optional(decode.int) |> decode.map(option.unwrap(_, 0)),
  )
  decode.success(Usage(prompt_tokens:, completion_tokens:, total_tokens:))
}

// --- Internal Helpers ---

fn anthropic_extract_system_prompt(
  messages: List(Message),
) -> #(Option(String), List(Message)) {
  let system_msg = list.find(messages, fn(m) { m.role == System })
  let other_msgs = list.filter(messages, fn(m) { m.role != System })

  case system_msg {
    Ok(msg) -> #(Some(msg.content), other_msgs)
    Error(_) -> #(None, other_msgs)
  }
}

// GEMINI

pub const gemini_default_url = "https://generativelanguage.googleapis.com/v1beta/openai"

/// Native Gemini headers. Google uses 'x-goog-api-key' for its 
/// generative language API endpoints.
pub fn gemini_get_headers(api_key: Option(String)) -> List(#(String, String)) {
  let base = [#("content-type", "application/json")]

  case api_key {
    Some(key) -> [#("x-goog-api-key", key), ..base]
    None -> base
  }
}

/// Encodes the Gemini-specific request body.
/// Gemini 1.5 Pro and Flash introduced a native way to enforce JSON without "forcing" a tool call. 
/// You simply set the response_mime_type and provide a response_schema. 
/// This is much cleaner than the Anthropic "forced tool" workaround.
pub fn gemini_encode_body(
  model_name: String,
  messages: List(Message),
  params: Dict(String, ParamValue),
  tools: List(Tool),
  format: option.Option(ResponseFormat),
) -> json.Json {
  let base_fields = [
    #("model", json.string(model_name)),
    #(
      "messages",
      json.array(messages, encode_message(
        _,
        tools: tools,
        args_as_object: False,
        encoder: gemini_encode_tool_call_result,
      )),
    ),
    #("stream", json.bool(False)),
    #("options", json.object(params_to_fields(params))),
  ]

  // Conditionally attach tools if provided
  let tools_fields = {
    let encoded_tools = list.map(tools, gemini_encode_tool)
    [#("tools", json.preprocessed_array(encoded_tools))]
  }

  // Conditionally attach structured output format
  let response_format_fields = case format {
    Some(fmt) -> gemini_encode_response_format(fmt)
    None -> []
  }

  base_fields
  |> list.append(tools_fields)
  |> list.append(response_format_fields)
  |> json.object
}

pub fn gemini_encode_tool(tool: Tool) -> json.Json {
  json.object([
    #("name", json.string(tool.name)),
    #("description", json.string(tool.description)),
    #("parameters", tool.parameters),
  ])
}

pub fn gemini_encode_response_format(
  format: ResponseFormat,
) -> List(#(String, json.Json)) {
  case format {
    Text -> [#("response_mime_type", json.string("text/plain"))]

    JsonObject -> [#("response_mime_type", json.string("application/json"))]

    JsonSchema(_name, schema) -> [
      #("response_mime_type", json.string("application/json")),
      #("response_schema", schema),
    ]
  }
}

pub fn gemini_encode_tool_call_result(message: Message) -> json.Json {
  json.object([
    #("role", json.string("function")),
    #(
      "parts",
      json.preprocessed_array([
        json.object([
          #(
            "functionResponse",
            json.object([
              #("name", json.string("get_billing_data")),
              // Gemini often requires the name again
              #(
                "response",
                // We assume the content was decoded into a dynamic form 
                // or we use the raw string as a fallback
                json.object([#("result", json.string(message.content))]),
              ),
            ]),
          ),
        ]),
      ]),
    ),
  ])
}

pub fn gemini_tool_call_decoder(
  available_tools: List(Tool),
) -> Decoder(ToolCall) {
  use id <- decode.field(
    "id",
    decode.one_of(decode.string, [decode.success("gemini_call")]),
  )
  use name <- decode.field("name", decode.string)
  use raw_input <- decode.field("args", decode.dynamic)
  use arguments <- decode.then(tool_call_arguments_decoder(
    name,
    raw_input,
    available_tools,
  ))

  decode.success(ToolCall(id:, name:, arguments:))
}

pub fn message_decoder(available_tools: List(Tool)) -> Decoder(Message) {
  use parts <- decode.field(
    "parts",
    decode.list(
      of: decode.one_of(
        {
          use txt <- decode.field(
            "text",
            decode.string |> decode.map(fn(s) { #(s, None) }),
          )
          decode.success(txt)
        },
        [
          {
            use tc <- decode.field(
              "functionCall",
              gemini_tool_call_decoder(available_tools)
                |> decode.map(fn(tc) { #("", Some(tc)) }),
            )
            decode.success(tc)
          },
        ],
      ),
    ),
  )

  decode.success(
    list.fold(parts, Message(Assistant, "", None, None), fn(acc, part) {
      case part {
        #(text, None) -> Message(..acc, content: acc.content <> text)
        #(_, Some(tc)) -> {
          let existing = option.unwrap(acc.tool_calls, [])
          Message(..acc, tool_calls: Some(list.append(existing, [tc])))
        }
      }
    }),
  )
}

// HUGGINGFACE

pub const hf_default_url = "https://router.huggingface.co/v1/chat/completions"

/// Hugging Face Inference API headers. Uses the Bearer token for 
/// both Pro and Serverless endpoints.
pub fn hf_get_headers(api_key: Option(String)) -> List(#(String, String)) {
  let base = [#("content-type", "application/json")]

  case api_key {
    Some(key) -> [#("authorization", "Bearer " <> key), ..base]
    None -> base
  }
}

/// Encodes the full request body for Hugging Face Inference API.
/// 
/// It maps standard parameters like `temperature` into a `parameters` object 
/// and extracts HF-specific flags (like `wait_for_model`) into an `options` object.
pub fn hf_encode_body(
  model_name: String,
  messages: List(Message),
  params: Dict(String, ParamValue),
  tools: List(Tool),
  format: Option(ResponseFormat),
) -> json.Json {
  // Extract HF-specific options first
  let #(options, remaining_params) = extract_hf_options(params)

  let base_fields = [
    #("model", json.string(model_name)),
    #(
      "messages",
      json.array(messages, encode_message(
        _,
        tools: tools,
        args_as_object: False,
        encoder: hf_encode_tool_call_result,
      )),
    ),
  ]

  let tool_fields = case tools {
    [] -> []
    _ -> [#("tools", json.array(tools, hf_encode_tool))]
  }

  let format_fields = case format {
    Some(f) -> [#("response_format", hf_encode_response_format(f))]
    None -> []
  }

  // Hugging Face prefers generation params (temp, top_p) in a 'parameters' block
  let param_fields = [
    #("parameters", json.object(params_to_fields(remaining_params))),
  ]

  // The 'options' block is crucial for serverless models (e.g., wait_for_model)
  let option_fields = case options {
    [] -> []
    _ -> [#("options", json.object(options))]
  }

  base_fields
  |> list.append(tool_fields)
  |> list.append(format_fields)
  |> list.append(param_fields)
  |> list.append(option_fields)
  |> json.object
}

/// Specifically filters for Hugging Face "options" like `wait_for_model` or `use_cache`.
fn extract_hf_options(
  params: Dict(String, ParamValue),
) -> #(List(#(String, json.Json)), Dict(String, ParamValue)) {
  let hf_keys = ["wait_for_model", "use_cache"]

  let options =
    list.filter_map(hf_keys, fn(key) {
      case dict.get(params, key) {
        Ok(PBool(b)) -> Ok(#(key, json.bool(b)))
        _ -> Error(Nil)
      }
    })

  let remaining = dict.drop(params, hf_keys)
  #(options, remaining)
}

/// Encodes a tool result (role: tool) for Hugging Face.
pub fn hf_encode_tool_call_result(message: Message) -> json.Json {
  json.object([
    #("role", json.string("tool")),
    #("tool_call_id", json.string(option.unwrap(message.tool_call_id, ""))),
    #("content", json.string(message.content)),
  ])
}

/// Maps a tool definition to the JSON schema Hugging Face uses for tool discovery.
pub fn hf_encode_tool(tool: Tool) -> json.Json {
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

/// Encodes the expected response format (JSON Schema or Object).
pub fn hf_encode_response_format(format: ResponseFormat) -> json.Json {
  case format {
    Text -> json.object([#("type", json.string("text"))])
    JsonObject -> json.object([#("type", json.string("json_object"))])
    JsonSchema(name, schema) ->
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

// OLLAMA

/// The default local endpoint for Ollama.
pub const ollama_default_url = "http://127.0.0.1:11434/api/chat"

/// Standard OpenAI headers using the Bearer token authentication pattern.
pub fn ollama_get_headers(api_key: Option(String)) -> List(#(String, String)) {
  let base = [#("content-type", "application/json")]

  case api_key {
    Some(key) -> [#("authorization", "Bearer " <> key), ..base]
    None -> base
  }
}

/// Encodes the Ollama-specific request body.
/// Ollama expects parameters inside an "options" object and 
/// uses a "messages" array for chat history.
pub fn ollama_encode_body(
  model_name: String,
  messages: List(Message),
  params: Dict(String, ParamValue),
  tools: List(Tool),
  format: option.Option(ResponseFormat),
) -> json.Json {
  let base_fields = [
    #("model", json.string(model_name)),
    #(
      "messages",
      json.array(messages, encode_message(
        _,
        tools: tools,
        args_as_object: True,
        encoder: encode_tool_call_result,
      )),
    ),
    #("stream", json.bool(False)),
    #("options", json.object(params_to_fields(params))),
  ]

  // Conditionally attach tools if provided
  let tools_fields = {
    let encoded_tools = list.map(tools, encode_tool)
    [#("tools", json.preprocessed_array(encoded_tools))]
  }

  // Conditionally attach structured output format
  let response_format_fields = case format {
    Some(fmt) -> [
      #("response_format", encode_response_format(fmt)),
    ]
    None -> []
  }

  base_fields
  |> list.append(tools_fields)
  |> list.append(response_format_fields)
  |> json.object
}

// Helper to decode the full message response, looking for tool_calls
pub fn ollama_message_decoder(available_tools: List(Tool)) -> Decoder(Message) {
  use content <- decode.subfield(
    ["message", "content"],
    decode.optional(decode.string) |> decode.map(fn(o) { option.unwrap(o, "") }),
  )

  use tool_calls <- decode.then(decode.optionally_at(
    ["message", "tool_calls"],
    option.None,
    decode.optional(decode.list(tool_call_decoder(available_tools))),
  ))

  decode.success(Message(
    role: Assistant,
    content:,
    tool_calls:,
    tool_call_id: None,
  ))
}

pub fn ollama_finish_reason_decoder() -> Decoder(option.Option(String)) {
  decode.optionally_at(
    ["message", "done_reason"],
    option.None,
    decode.optional(decode.string),
  )
}

pub fn ollama_usage_decoder() -> Decoder(Usage) {
  use prompt <- decode.subfield(["prompt_eval_count"], decode.int)
  use completion <- decode.subfield(["eval_count"], decode.int)

  // Ollama doesn't provide a total, so we calculate it here
  decode.success(Usage(
    prompt_tokens: prompt,
    completion_tokens: completion,
    total_tokens: prompt + completion,
  ))
}

// OPENAI

/// The default OpenAI endpoint.
pub const openai_default_url = "https://api.openai.com/v1/chat/completions"

/// Standard OpenAI headers using the Bearer token authentication pattern.
pub fn openai_get_headers(api_key: Option(String)) -> List(#(String, String)) {
  let base = [#("content-type", "application/json")]

  case api_key {
    Some(key) -> [#("authorization", "Bearer " <> key), ..base]
    None -> base
  }
}

/// Encodes the standard OpenAI-style request body.
/// This works for OpenAI, DeepSeek, Together AI, Groq, and xAI.
pub fn openai_encode_body(
  model_name: String,
  messages: List(Message),
  params: Dict(String, ParamValue),
  tools: List(Tool),
  format: Option(ResponseFormat),
) -> json.Json {
  let base_fields = [
    #("model", json.string(model_name)),
    #(
      "messages",
      json.array(messages, encode_message(
        _,
        tools: tools,
        args_as_object: False,
        encoder: encode_tool_call_result,
      )),
    ),
  ]

  // Attach tools if provided
  let tools_fields = {
    let encoded_tools = list.map(tools, encode_tool)
    [#("tools", json.preprocessed_array(encoded_tools))]
  }

  // Conditionally attach structured output format
  let response_format_fields = case format {
    Some(fmt) -> [
      #("response_format", encode_response_format(fmt)),
    ]
    None -> []
  }

  params_to_fields(params)
  |> list.append(base_fields)
  |> list.append(tools_fields)
  |> list.append(response_format_fields)
  |> json.object
}

// Helper to decode the full message response, looking for tool_calls
pub fn openai_message_decoder(available_tools: List(Tool)) -> Decoder(Message) {
  use choices <- decode.subfield(
    ["choices"],
    decode.list(of: {
      use message <- decode.subfield(["message", "content"], decode.string)
      decode.success(message)
    }),
  )

  use tool_calls <- decode.optional_field(
    "tool_calls",
    option.None,
    decode.optional(decode.list(tool_call_decoder(available_tools))),
  )

  decode.success(
    list.fold(
      choices,
      Message(role: Assistant, content: "", tool_calls:, tool_call_id: None),
      fn(acc, choice) { Message(..acc, content: acc.content <> choice) },
    ),
  )
}

pub fn openai_finish_reason_decoder() -> Decoder(option.Option(String)) {
  decode.optionally_at(
    ["message", "finish_reason"],
    option.None,
    decode.optional(decode.string),
  )
}

pub fn openai_usage_decoder() -> Decoder(Usage) {
  use prompt_tokens <- decode.subfield(["usage", "prompt_tokens"], decode.int)
  use completion_tokens <- decode.subfield(
    ["usage", "completion_tokens"],
    decode.int,
  )
  use total_tokens <- decode.subfield(["usage", "total_tokens"], decode.int)
  decode.success(Usage(prompt_tokens:, completion_tokens:, total_tokens:))
}

// WATSONX

pub const watsonx_default_url = "https://iam.cloud.ibm.com/identity/token"

/// WatsonX headers for IBM Cloud. These typically expect an 
/// IAM Bearer token.
pub fn watsonx_get_headers(api_key: Option(String)) -> List(#(String, String)) {
  let base = [#("content-type", "application/json")]

  case api_key {
    Some(key) -> [#("authorization", "Bearer " <> key), ..base]
    None -> base
  }
}

/// Encodes the WatsonX-specific request body.
/// WatsonX often requires a `project_id` and nests parameters 
/// under a `parameters` field.
pub fn watsonx_encode_body(
  model_name: String,
  messages: List(Message),
  params: Dict(String, ParamValue),
  tools: List(Tool),
  format: Option(ResponseFormat),
) -> json.Json {
  // We start with the core fields required by the WatsonX Chat API
  let base_fields = [
    #("model_id", json.string(model_name)),
    #("messages", json.array(messages, watsonx_encode_message(_, tools))),
  ]

  // Extract mandatory IBM context from params (project_id or space_id)
  let context_fields = case dict.get(params, "project_id") {
    Ok(PString(id)) -> [#("project_id", json.string(id))]
    _ ->
      case dict.get(params, "space_id") {
        Ok(PString(id)) -> [#("space_id", json.string(id))]
        _ -> [#("project_id", json.string("DEFAULT_PROJECT"))]
      }
  }

  // Add tools only if the list is not empty
  let tools_fields = {
    let encoded_tools = list.map(tools, watsonx_encode_tool)
    [#("tools", json.preprocessed_array(encoded_tools))]
  }

  // Encode the response format if requested (e.g., for strict JSON reports)
  let format_fields = case format {
    Some(f) -> {
      let encoded = watsonx_encode_response_format(f)
      [#("response_format", encoded)]
    }

    None -> []
  }

  // Combine all fields into the final request body
  params_to_fields(params)
  |> list.append(base_fields)
  |> list.append(context_fields)
  |> list.append(tools_fields)
  |> list.append(format_fields)
  |> json.object
}

pub fn watsonx_encode_response_format(format: ResponseFormat) -> json.Json {
  case format {
    Text -> json.null()

    JsonObject -> json.object([#("type", json.string("json_object"))])

    JsonSchema(name, schema) -> {
      json.object([
        #("type", json.string("json_schema")),
        #(
          "json_schema",
          json.object([
            #("name", json.string(name)),
            #("schema", schema),
            #("strict", json.bool(True)),
          ]),
        ),
      ])
    }
  }
}

pub fn watsonx_encode_tool(tool: Tool) -> json.Json {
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

pub fn watsonx_encode_message(
  message: Message,
  available_tools: List(Tool),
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
      case message.tool_calls {
        Some(calls) -> {
          let encoded_calls =
            json.array(calls, encode_tool_call(
              _,
              args_as_object: False,
              tools: available_tools,
            ))
          json.object(list.append(fields, [#("tool_calls", encoded_calls)]))
        }
        None -> json.object(fields)
      }
    }

    ToolRole -> {
      // This is the result of a tool execution
      json.object([
        #("role", json.string("tool")),
        #("tool_call_id", json.string(option.unwrap(message.tool_call_id, ""))),
        #("content", json.string(message.content)),
      ])
    }
  }
}

pub fn watsonx_message_decoder(
  available_tools: List(Tool),
) -> decode.Decoder(Message) {
  use content <- decode.field("content", decode.string)
  use tool_calls <- decode.optional_field(
    "tool_calls",
    None,
    decode.optional(decode.list(tool_call_decoder(available_tools))),
  )
  decode.success(Message(Assistant, content:, tool_calls:, tool_call_id: None))
}

// router

/// Dispatches the message encoding to the correct provider module.
pub fn encode_payload(model: ChatModel, messages: List(Message)) -> String {
  let json_obj = case model {
    Anthropic(name, _, params, tools, format) ->
      anthropic_encode_body(name, messages, params, tools, format)

    Gemini(name, _, params, tools, format) ->
      gemini_encode_body(name, messages, params, tools, format)

    HuggingFace(name, _, params, tools, format) ->
      hf_encode_body(name, messages, params, tools, format)

    Ollama(name, _, params, tools, format) ->
      ollama_encode_body(name, messages, params, tools, format)

    OpenAI(name, _, params, tools, format) ->
      openai_encode_body(name, messages, params, tools, format)

    WatsonX(name, _, params, tools, format) -> {
      watsonx_encode_body(name, messages, params, tools, format)
    }
  }

  json.to_string(json_obj)
}

// --- Helpers ---

pub fn get_model_name(model: ChatModel) -> String {
  case model {
    OpenAI(m, _, _, _, _)
    | Anthropic(m, _, _, _, _)
    | Ollama(m, _, _, _, _)
    | WatsonX(m, _, _, _, _)
    | Gemini(m, _, _, _, _)
    | HuggingFace(m, _, _, _, _) -> m
  }
}

pub fn get_params(model: ChatModel) -> Dict(String, ParamValue) {
  case model {
    OpenAI(_, _, p, _, _)
    | Anthropic(_, _, p, _, _)
    | Ollama(_, _, p, _, _)
    | WatsonX(_, _, p, _, _)
    | Gemini(_, _, p, _, _)
    | HuggingFace(_, _, p, _, _) -> p
  }
}

pub fn get_tools(model: ChatModel) -> List(Tool) {
  case model {
    OpenAI(_, _, _, t, _)
    | Anthropic(_, _, _, t, _)
    | Ollama(_, _, _, t, _)
    | WatsonX(_, _, _, t, _)
    | Gemini(_, _, _, t, _)
    | HuggingFace(_, _, _, t, _) -> t
  }
}

pub fn get_response_format(model: ChatModel) -> option.Option(ResponseFormat) {
  case model {
    OpenAI(_, _, _, _, f)
    | Anthropic(_, _, _, _, f)
    | Ollama(_, _, _, _, f)
    | WatsonX(_, _, _, _, f)
    | Gemini(_, _, _, _, f)
    | HuggingFace(_, _, _, _, f) -> f
  }
}
