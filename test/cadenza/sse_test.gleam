import cadenza/internal/sse
import cadenza/types.{Anthropic, OpenAI}
import gleam/dict
import gleam/option.{None}
import gleeunit/should

pub fn anthropic_sse_chunk_test() {
  let model = Anthropic("claude-3", None, dict.new(), [], None)
  let raw_chunk = "data: {\"delta\": {\"text\": \"Hello\"}}"

  let result = sse.parse_chunk(model, raw_chunk)

  result |> should.equal(Ok("Hello"))
}

pub fn openai_sse_chunk_test() {
  let model = OpenAI("gpt-4o", None, dict.new(), [], None)
  let raw_chunk = "data: {\"choices\": [{\"delta\": {\"content\": \"Hello\"}}]}"

  let result = sse.parse_chunk(model, raw_chunk)

  result |> should.equal(Ok("Hello"))
}
