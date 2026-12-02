import cadenza/types.{
  type ChatModel, type Message, Anthropic, Gemini, HuggingFace, Ollama, OpenAI,
  WatsonX,
}

import gleam/json

import cadenza/internal/providers/anthropic
import cadenza/internal/providers/gemini
import cadenza/internal/providers/huggingface
import cadenza/internal/providers/ollama
import cadenza/internal/providers/openai
import cadenza/internal/providers/watsonx

/// The main entry point for encoding. 
/// It decides the top-level structure based on the provider.
pub fn encode(model: ChatModel, messages: List(Message)) -> String {
  case model {
    Anthropic(name, _, params, tools, format) ->
      anthropic.anthropic_encode_body(name, messages, params, tools, format)
    Gemini(name, _, params, tools, format) ->
      gemini.gemini_encode_body(name, messages, params, tools, format)
    HuggingFace(name, _, params, tools, format) ->
      huggingface.hf_encode_body(name, messages, params, tools, format)
    Ollama(name, _, params, tools, format) ->
      ollama.ollama_encode_body(name, messages, params, tools, format)
    OpenAI(name, _, params, tools, format) ->
      openai.openai_encode_body(name, messages, params, tools, format)
    WatsonX(name, _, params, tools, format) ->
      watsonx.watsonx_encode_body(name, messages, params, tools, format)
  }
  |> json.to_string
}
