import cadenza/internal/providers/gemini
import cadenza/types.{JsonSchema}
import gleam/json
import gleam/list
import gleeunit/should

pub fn encode_gemini_structured_output_test() {
  let report_schema =
    json.object([
      #("type", json.string("OBJECT")),
      #(
        "properties",
        json.object([
          #("is_fraudulent", json.object([#("type", json.string("BOOLEAN"))])),
        ]),
      ),
    ])

  let format = JsonSchema("FraudReport", report_schema)
  let encoded_fields = gemini.gemini_encode_response_format(format)

  // Verify Gemini-specific field names
  let assert Ok(mime) = list.key_find(encoded_fields, "response_mime_type")
  mime |> should.equal(json.string("application/json"))

  let assert Ok(schema) = list.key_find(encoded_fields, "response_schema")
  json.to_string(schema)
  |> should.equal(
    "{\"type\":\"OBJECT\",\"properties\":{\"is_fraudulent\":{\"type\":\"BOOLEAN\"}}}",
  )
}
