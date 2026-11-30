import cadenza/internal/body
import cadenza/types.{Message, OpenAI, PFloat, PInt, User}
import gleam/dict
import gleam/option.{None, Some}
import gleam/string
import gleeunit/should

pub fn openai_body_encoding_test() {
  let params =
    dict.new()
    |> dict.insert("temperature", PFloat(0.7))
    |> dict.insert("max_tokens", PInt(100))

  let model = OpenAI("gpt-4o", Some("key"), params, [], None)
  let messages = [Message(User, "Hello", None, None)]

  let json_output = body.encode(model, messages)

  // Verify key fields exist in the resulting string
  string.contains(does: json_output, contain: "\"model\":\"gpt-4o\"")
  |> should.be_true()
  string.contains(does: json_output, contain: "\"temperature\":0.7")
  |> should.be_true()
  string.contains(does: json_output, contain: "\"max_tokens\":100")
  |> should.be_true()
  string.contains(does: json_output, contain: "\"role\":\"user\"")
  |> should.be_true()
}
