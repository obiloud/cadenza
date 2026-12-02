import cadenza/internal/providers/anthropic
import cadenza/internal/providers/gemini
import cadenza/internal/providers/ollama
import cadenza/internal/providers/openai
import cadenza/internal/providers/watsonx
import cadenza/internal/shared/decoders.{decode_error_to_string}
import cadenza/types.{
  type ChatModel, type ChatResponse, type Message, Anthropic, ChatResponse,
  Gemini, HuggingFace, Ollama, OpenAI, WatsonX,
}

import gleam/dynamic/decode
import gleam/json

// import gleam/list
import gleam/option
import gleam/result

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
    Anthropic(_, _, _, tools, ..) -> anthropic.anthropic_message_decoder(tools)
    Gemini(_, _, _, tools, ..) -> gemini.message_decoder(tools)
    HuggingFace(_, _, _, tools, ..) -> openai.openai_message_decoder(tools)
    OpenAI(_, _, _, tools, ..) -> openai.openai_message_decoder(tools)
    Ollama(_, _, _, tools, ..) -> ollama.ollama_message_decoder(tools)
    WatsonX(_, _, _, tools, ..) -> watsonx.watsonx_message_decoder(tools)
  }
}

fn get_finish_reason_decoder(
  model: ChatModel,
) -> decode.Decoder(option.Option(String)) {
  case model {
    Anthropic(..) -> anthropic.finish_reason_decoder()
    Ollama(..) -> ollama.ollama_finish_reason_decoder()
    _ -> openai.openai_finish_reason_decoder()
  }
}

fn get_usage_decoder(model: ChatModel) -> decode.Decoder(types.Usage) {
  case model {
    Anthropic(..) -> anthropic.usage_decoder()
    Ollama(..) -> ollama.ollama_usage_decoder()
    _ -> openai.openai_usage_decoder()
  }
}
