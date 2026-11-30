import cadenza/types.{type Tool, type ToolCall, ToolCall}

import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode.{
  type DecodeError as DynamicDecodeError, type Decoder,
}
import gleam/json.{type DecodeError}
import gleam/list
import gleam/string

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
