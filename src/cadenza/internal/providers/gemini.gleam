import cadenza/internal/shared/decoders.{tool_call_arguments_decoder}
import cadenza/internal/shared/encoders.{encode_message, params_to_fields}
import cadenza/types.{
  type Message, type ParamValue, type ResponseFormat, type Tool, type ToolCall,
  Assistant, JsonObject, JsonSchema, Message, Text, ToolCall,
}

import gleam/dict.{type Dict}
import gleam/dynamic/decode.{type Decoder}
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}

pub const default_url = "https://generativelanguage.googleapis.com/v1beta/openai"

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
        args_as_object: False,
        encoder: encode_tool_call_result,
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

fn encode_tool_call_result(message: Message) -> json.Json {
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
