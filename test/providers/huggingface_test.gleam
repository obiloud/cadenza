import cadenza/internal/providers/huggingface
import cadenza/types.{PBool, PFloat}
import gleam/dict
import gleam/json
import gleam/option.{None}
import gleam/string
import gleeunit/should

pub fn encode_hf_with_options_test() {
  let params =
    dict.from_list([
      #("wait_for_model", PBool(True)),
      #("temperature", PFloat(0.7)),
    ])

  let body =
    huggingface.hf_encode_body(
      "meta-llama/Llama-3.3-70B-Instruct",
      [],
      params,
      [],
      None,
    )
  let body_string = json.to_string(body)

  // wait_for_model should be inside "options"
  //   body_string |> should.match("\"options\":{\"wait_for_model\":true}")
  string.contains(body_string, "\"options\":{\"wait_for_model\":true}")
  |> should.be_true()
  // temperature should be inside "parameters"
  //   body_string |> should.match("\"parameters\":{\"temperature\":0.7}")
  string.contains(body_string, "\"parameters\":{\"temperature\":0.7}")
  |> should.be_true()
}
