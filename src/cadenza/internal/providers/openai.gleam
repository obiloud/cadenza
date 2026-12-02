import cadenza/internal/shared/decoders.{tool_call_decoder}
import cadenza/internal/shared/encoders.{
  encode_message, encode_response_format, encode_tool, encode_tool_call_result,
  params_to_fields,
}
import cadenza/types.{
  type Message, type ParamValue, type ResponseFormat, type Tool, Assistant,
  Message,
}
import gleam/dict.{type Dict}
import gleam/dynamic/decode.{type Decoder}
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}

/// The default OpenAI endpoint.
pub const default_url = "https://api.openai.com/v1/chat/completions"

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

pub fn openai_usage_decoder() -> Decoder(types.Usage) {
  use prompt_tokens <- decode.subfield(["usage", "prompt_tokens"], decode.int)
  use completion_tokens <- decode.subfield(
    ["usage", "completion_tokens"],
    decode.int,
  )
  use total_tokens <- decode.subfield(["usage", "total_tokens"], decode.int)
  decode.success(types.Usage(prompt_tokens:, completion_tokens:, total_tokens:))
}
