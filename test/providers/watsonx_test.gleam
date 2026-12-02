import cadenza/internal/providers/watsonx
import cadenza/types.{Message, Tool, ToolRole}
import cadenza/validator
import gleam/dict
import gleam/json
import gleam/option.{None, Some}
import gleam/string
import gleeunit/should

pub fn encode_watsonx_tool_test() {
  let schema =
    json.object([
      #("type", json.string("object")),
      #(
        "properties",
        json.object([
          #("invoice_id", json.object([#("type", json.string("string"))])),
        ]),
      ),
    ])

  let tool =
    Tool(
      name: "get_billing_details",
      description: "Lookup Stripe invoice",
      parameters: schema,
      validator: validator.make_simple_validator(
        dict.from_list([#("invoice_id", validator.EString)]),
      ),
    )

  let encoded = watsonx.watsonx_encode_tool(tool)
  let expected =
    "{\"type\":\"function\",\"function\":{\"name\":\"get_billing_details\",\"description\":\"Lookup Stripe invoice\",\"parameters\":{\"type\":\"object\",\"properties\":{\"invoice_id\":{\"type\":\"string\"}}}}}"

  json.to_string(encoded)
  |> should.equal(expected)
}

pub fn encode_tool_result_test() {
  // Arrange: A message representing the result of a database lookup
  let result_msg =
    Message(
      role: ToolRole,
      content: "{\"status\": \"active\", \"plan\": \"pro\"}",
      tool_calls: None,
      tool_call_id: Some("call_abc123"),
    )

  // Act: Encode for WatsonX
  let encoded = watsonx.watsonx_encode_message(result_msg, [])
  let output = json.to_string(encoded)

  // Assert: Verify role and ID link
  string.contains(does: output, contain: "\"role\":\"tool\"")
  |> should.be_true()

  string.contains(does: output, contain: "\"tool_call_id\":\"call_abc123\"")
  |> should.be_true()

  string.contains(
    does: output,
    contain: "\"content\":\"{\\\"status\\\": \\\"active\\\", \\\"plan\\\": \\\"pro\\\"}\"",
  )
  |> should.be_true()
}
