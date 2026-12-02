import cadenza/internal/shared/decoders.{tool_call_decoder}
import cadenza/internal/shared/encoders.{
  encode_message, encode_response_format, encode_tool, encode_tool_call_result,
  params_to_fields,
}
import cadenza/types.{
  type Message, type ParamValue, type Tool, Assistant, Message,
}

import gleam/dict.{type Dict}
import gleam/dynamic/decode.{type Decoder}
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}

/// The default local endpoint for Ollama.
pub const default_url = "http://127.0.0.1:11434/api/chat"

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
  tools: List(types.Tool),
  format: option.Option(types.ResponseFormat),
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

pub fn ollama_usage_decoder() -> Decoder(types.Usage) {
  use prompt <- decode.subfield(["prompt_eval_count"], decode.int)
  use completion <- decode.subfield(["eval_count"], decode.int)

  // Ollama doesn't provide a total, so we calculate it here
  decode.success(types.Usage(
    prompt_tokens: prompt,
    completion_tokens: completion,
    total_tokens: prompt + completion,
  ))
}
