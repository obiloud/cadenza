import cadenza/internal/shared/encoders.{encode_message, params_to_fields}
import cadenza/types.{
  type Message, type ParamValue, type ResponseFormat, type Tool, JsonObject,
  JsonSchema, Text,
}
import gleam/dict.{type Dict}
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}

pub const default_url = "https://router.huggingface.co/v1/chat/completions"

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
        Ok(types.PBool(b)) -> Ok(#(key, json.bool(b)))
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
