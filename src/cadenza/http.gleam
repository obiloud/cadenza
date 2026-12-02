import cadenza/providers.{
  type ChatModel, type ChatResponse, type Message, type Usage, Anthropic,
  ChatResponse, Gemini, HuggingFace, Ollama, OpenAI, WatsonX,
  decode_error_to_string,
}
import gleam/http
import gleam/http/request
import gleam/http/response
import gleam/httpc
import gleam/int
import gleam/list

import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode
import gleam/erlang/charlist
import gleam/json
import gleam/option
import gleam/result
import gleam/string

// Simple helper to get env vars without external dependencies
@external(erlang, "os", "getenv")
fn get_env_erlang(name: charlist.Charlist) -> Dynamic

// Helper to bridge the type gap if needed
@external(erlang, "unicode", "characters_to_binary")
fn do_to_string(chars: List(Int)) -> String

pub fn get_env(name: String) -> String {
  let env = get_env_erlang(charlist.from_string(name))
  let chars = decode.run(env, decode.list(decode.int))
  case chars {
    Ok(ints) -> do_to_string(ints)
    Error(_) -> ""
  }
}

/// Executes the network call for a given model and message list.
/// Returns the raw JSON string from the provider.
pub fn call(model: ChatModel, messages: List(Message)) -> Result(String, String) {
  let url = get_url(model)
  let headers = get_headers(model)
  let json_payload = encode(model, messages)

  case request.to(url) {
    Ok(req) -> {
      let final_req =
        req
        |> request.set_method(http.Post)
        |> request.set_body(json_payload)
        |> fn(r) {
          list.fold(headers, r, fn(acc, h) {
            request.prepend_header(acc, h.0, h.1)
          })
        }

      case httpc.send(final_req) {
        Ok(resp) -> handle_response(resp)
        Error(_) -> Error("Network failure: Could not connect to " <> url)
      }
    }
    Error(_) -> Error("Invalid URL: " <> url)
  }
}

// --- Internal Mapping Logic ---

fn get_url(model: ChatModel) -> String {
  case model {
    Anthropic(..) -> providers.anthropic_default_url
    Gemini(..) -> providers.gemini_default_url
    HuggingFace(..) -> providers.hf_default_url
    Ollama(..) -> providers.ollama_default_url
    OpenAI(..) -> providers.openai_default_url
    WatsonX(..) -> providers.watsonx_default_url
  }
}

fn get_headers(model: ChatModel) -> List(#(String, String)) {
  case model {
    Anthropic(_, key, ..) -> providers.anthropic_get_headers(key)
    Ollama(_, key, ..) -> providers.ollama_get_headers(key)
    OpenAI(_, key, ..) -> providers.openai_get_headers(key)
    HuggingFace(_, key, ..) -> providers.hf_get_headers(key)
    Gemini(_, key, ..) -> providers.gemini_get_headers(key)
    WatsonX(_, key, ..) -> providers.watsonx_get_headers(key)
  }
}

fn handle_response(resp: response.Response(String)) -> Result(String, String) {
  case resp.status {
    200 -> Ok(resp.body)
    401 -> Error("Unauthorized: Check your API key.")
    429 -> Error("Rate limit exceeded.")
    500 -> Error("Provider internal server error.")
    s -> Error("API returned unexpected status: " <> int.to_string(s))
  }
}

/// The main entry point for encoding. 
/// It decides the top-level structure based on the provider.
pub fn encode(model: ChatModel, messages: List(Message)) -> String {
  case model {
    Anthropic(name, _, params, tools, format) ->
      providers.anthropic_encode_body(name, messages, params, tools, format)
    Gemini(name, _, params, tools, format) ->
      providers.gemini_encode_body(name, messages, params, tools, format)
    HuggingFace(name, _, params, tools, format) ->
      providers.hf_encode_body(name, messages, params, tools, format)
    Ollama(name, _, params, tools, format) ->
      providers.ollama_encode_body(name, messages, params, tools, format)
    OpenAI(name, _, params, tools, format) ->
      providers.openai_encode_body(name, messages, params, tools, format)
    WatsonX(name, _, params, tools, format) ->
      providers.watsonx_encode_body(name, messages, params, tools, format)
  }
  |> json.to_string
}

// The main entry point for decode

pub fn response(model: ChatModel, raw: String) -> Result(ChatResponse, String) {
  let message_decoder = get_message_decoder(model)

  let finish_reason_decoder = get_finish_reason_decoder(model)

  let usage_decoder = get_usage_decoder(model)

  use message <- result.try(
    json.parse(from: raw, using: message_decoder)
    |> result.map_error(decode_error_to_string),
  )

  use finish_reason <- result.try(
    json.parse(from: raw, using: finish_reason_decoder)
    |> result.map_error(decode_error_to_string),
  )
  use usage <- result.try(
    json.parse(from: raw, using: usage_decoder)
    |> result.map_error(decode_error_to_string),
  )

  Ok(ChatResponse(message:, finish_reason:, usage:, raw:))
}

fn get_message_decoder(model: ChatModel) -> decode.Decoder(Message) {
  case model {
    Anthropic(_, _, _, tools, ..) -> providers.anthropic_message_decoder(tools)
    Gemini(_, _, _, tools, ..) -> providers.message_decoder(tools)
    HuggingFace(_, _, _, tools, ..) -> providers.openai_message_decoder(tools)
    OpenAI(_, _, _, tools, ..) -> providers.openai_message_decoder(tools)
    Ollama(_, _, _, tools, ..) -> providers.ollama_message_decoder(tools)
    WatsonX(_, _, _, tools, ..) -> providers.watsonx_message_decoder(tools)
  }
}

fn get_finish_reason_decoder(
  model: ChatModel,
) -> decode.Decoder(option.Option(String)) {
  case model {
    Anthropic(..) -> providers.finish_reason_decoder()
    Ollama(..) -> providers.ollama_finish_reason_decoder()
    _ -> providers.openai_finish_reason_decoder()
  }
}

fn get_usage_decoder(model: ChatModel) -> decode.Decoder(Usage) {
  case model {
    Anthropic(..) -> providers.usage_decoder()
    Ollama(..) -> providers.ollama_usage_decoder()
    _ -> providers.openai_usage_decoder()
  }
}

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
