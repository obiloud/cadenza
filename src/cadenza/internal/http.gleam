import cadenza/internal/body
import cadenza/internal/providers/anthropic
import cadenza/internal/providers/gemini
import cadenza/internal/providers/huggingface
import cadenza/internal/providers/ollama
import cadenza/internal/providers/openai
import cadenza/internal/providers/watsonx
import cadenza/types.{
  type ChatModel, type Message, Anthropic, Gemini, HuggingFace, Ollama, OpenAI,
  WatsonX,
}
import gleam/http
import gleam/http/request
import gleam/http/response
import gleam/httpc
import gleam/int
import gleam/list

/// Executes the network call for a given model and message list.
/// Returns the raw JSON string from the provider.
pub fn call(model: ChatModel, messages: List(Message)) -> Result(String, String) {
  let url = get_url(model)
  let headers = get_headers(model)
  let json_payload = body.encode(model, messages)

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
    Anthropic(..) -> anthropic.default_url
    Gemini(..) -> gemini.default_url
    HuggingFace(..) -> huggingface.default_url
    Ollama(..) -> ollama.default_url
    OpenAI(..) -> openai.default_url
    WatsonX(..) -> watsonx.default_url
    // Base endpoint
  }
}

fn get_headers(model: ChatModel) -> List(#(String, String)) {
  case model {
    Anthropic(_, key, ..) -> anthropic.anthropic_get_headers(key)
    Ollama(_, key, ..) -> ollama.ollama_get_headers(key)
    OpenAI(_, key, ..) -> openai.openai_get_headers(key)
    HuggingFace(_, key, ..) -> huggingface.hf_get_headers(key)
    Gemini(_, key, ..) -> gemini.gemini_get_headers(key)
    WatsonX(_, key, ..) -> watsonx.watsonx_get_headers(key)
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
