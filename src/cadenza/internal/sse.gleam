import cadenza/types.{type ChatModel, Anthropic, Ollama, OpenAI}
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/result
import gleam/string

/// Parses a single raw chunk from an SSE stream into a clean string fragment.
/// Handles the "data: " prefix and provider-specific JSON nesting.
pub fn parse_chunk(model: ChatModel, raw: String) -> Result(String, String) {
  let trimmed = string.trim(raw)

  case model {
    // OpenAI and Anthropic use standard SSE (data: {json})
    OpenAI(..) | Anthropic(..) -> {
      case trimmed {
        "" -> Error("Empty chunk")
        "data: [DONE]" -> Error("Stream finished")
        "data: " <> json_data -> decode_chunk(model, json_data)
        _ -> Error("Invalid SSE format")
      }
    }

    // Ollama usually streams raw JSON objects separated by newlines
    Ollama(..) -> decode_chunk(model, trimmed)

    _ -> Error("Streaming not yet supported for this provider")
  }
}

fn decode_chunk(model: ChatModel, json_string: String) -> Result(String, String) {
  let decoder = case model {
    Anthropic(..) -> {
      // Anthropic structure: {"type": "content_block_delta", "delta": {"text": "..."}}
      use chunk <- decode.subfield(["delta", "text"], decode.string)
      decode.success(chunk)
    }

    OpenAI(..) -> {
      // OpenAI structure: {"choices": [{"delta": {"content": "..."}}]}
      use choices <- decode.field(
        "choices",
        decode.list(of: {
          use content <- decode.subfield(["delta", "content"], decode.string)
          decode.success(content)
        }),
      )

      case list.first(choices) {
        Ok(chunk) -> decode.success(chunk)
        Error(_) -> decode.failure("", "choices list to be non-empty")
      }
    }

    Ollama(..) -> {
      // Ollama structure: {"message": {"content": "..."}, "done": false}
      use chunk <- decode.subfield(["message", "content"], decode.string)
      decode.success(chunk)
    }

    _ -> decode.string
  }

  json.parse(from: json_string, using: decoder)
  |> result.map_error(fn(_) { "Failed to parse JSON chunk" })
}
