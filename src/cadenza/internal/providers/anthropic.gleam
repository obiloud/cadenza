import cadenza/internal/shared/decoders.{tool_call_arguments_decoder}
import cadenza/internal/shared/encoders.{encode_message, params_to_fields}
import cadenza/types.{
  type Message, type ParamValue, type ResponseFormat, type Tool, type ToolCall,
  Assistant, JsonObject, JsonSchema, Message, System, Text, ToolCall,
}
import gleam/dict.{type Dict}
import gleam/dynamic/decode.{type Decoder}
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}

pub const default_url = "https://api.anthropic.com/v1/messages"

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

pub fn usage_decoder() -> Decoder(types.Usage) {
  use prompt_tokens <- decode.subfield(["usage", "input_tokens"], decode.int)
  use completion_tokens <- decode.subfield(
    ["usage", "output_tokens"],
    decode.int,
  )
  use total_tokens <- decode.subfield(
    ["usage", "total_tokens"],
    decode.optional(decode.int) |> decode.map(option.unwrap(_, 0)),
  )
  decode.success(types.Usage(prompt_tokens:, completion_tokens:, total_tokens:))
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
