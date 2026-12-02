import cadenza/providers.{
  type ChatModel, type Message, type ParamValue, type ResponseFormat, type Tool,
  Anthropic, Gemini, HuggingFace, Ollama, OpenAI, WatsonX,
}
import gleam/dict.{type Dict}
import gleam/json
import gleam/option

/// Dispatches the message encoding to the correct provider module.
pub fn encode_payload(model: ChatModel, messages: List(Message)) -> String {
  let json_obj = case model {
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

    WatsonX(name, _, params, tools, format) -> {
      providers.watsonx_encode_body(name, messages, params, tools, format)
    }
  }

  json.to_string(json_obj)
}

// --- Helpers ---

pub fn get_model_name(model: ChatModel) -> String {
  case model {
    OpenAI(m, _, _, _, _)
    | Anthropic(m, _, _, _, _)
    | Ollama(m, _, _, _, _)
    | WatsonX(m, _, _, _, _)
    | Gemini(m, _, _, _, _)
    | HuggingFace(m, _, _, _, _) -> m
  }
}

pub fn get_params(model: ChatModel) -> Dict(String, ParamValue) {
  case model {
    OpenAI(_, _, p, _, _)
    | Anthropic(_, _, p, _, _)
    | Ollama(_, _, p, _, _)
    | WatsonX(_, _, p, _, _)
    | Gemini(_, _, p, _, _)
    | HuggingFace(_, _, p, _, _) -> p
  }
}

pub fn get_tools(model: ChatModel) -> List(Tool) {
  case model {
    OpenAI(_, _, _, t, _)
    | Anthropic(_, _, _, t, _)
    | Ollama(_, _, _, t, _)
    | WatsonX(_, _, _, t, _)
    | Gemini(_, _, _, t, _)
    | HuggingFace(_, _, _, t, _) -> t
  }
}

pub fn get_response_format(model: ChatModel) -> option.Option(ResponseFormat) {
  case model {
    OpenAI(_, _, _, _, f)
    | Anthropic(_, _, _, _, f)
    | Ollama(_, _, _, _, f)
    | WatsonX(_, _, _, _, f)
    | Gemini(_, _, _, _, f)
    | HuggingFace(_, _, _, _, f) -> f
  }
}
