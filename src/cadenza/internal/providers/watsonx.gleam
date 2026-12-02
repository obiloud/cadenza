import cadenza/internal/shared/decoders.{tool_call_decoder}
import cadenza/internal/shared/encoders.{encode_tool_call, params_to_fields}
import cadenza/types.{
  type Message, type ParamValue, type ResponseFormat, type Tool, Assistant,
  JsonObject, JsonSchema, Message, System, Text, ToolRole, User,
}

import gleam/dict.{type Dict}
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}

pub const default_url = "https://iam.cloud.ibm.com/identity/token"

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
    Ok(types.PString(id)) -> [#("project_id", json.string(id))]
    _ ->
      case dict.get(params, "space_id") {
        Ok(types.PString(id)) -> [#("space_id", json.string(id))]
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
