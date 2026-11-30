import cadenza/internal/decode
import cadenza/types.{OpenAI}
import gleam/dict
import gleam/option.{None}
import gleeunit/should

pub fn openai_response_decoding_test() {
  let mock_json =
    "{
    \"choices\": [{\"message\": {\"content\": \"Gleam is great!\"}}],
    \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 5, \"total_tokens\": 15}
  }"

  let model = OpenAI("gpt-4o", None, dict.new(), [], None)
  let result = decode.response(model, mock_json)

  let assert Ok(chat_data) = result
  chat_data.message.content |> should.equal("Gleam is great!")
  chat_data.usage.total_tokens |> should.equal(15)
}

pub fn malformed_json_test() {
  let model = OpenAI("gpt-4o", None, dict.new(), [], None)
  let result = decode.response(model, "{ \"invalid\": \"json\" }")

  result |> should.be_error()
}
