import cadenza/internal/providers/anthropic
import cadenza/internal/shared/encoders
import cadenza/types.{JsonSchema, Message, Tool, ToolRole}
import cadenza/validator
import gleam/dict

import gleam/json
import gleam/list
import gleam/option
import gleam/string
import gleeunit/should

pub fn anthropic_headers_test() {
  let headers = anthropic.anthropic_get_headers(option.Some("secret_key"))

  // Assert the custom key is present
  let assert Ok(key) = list.key_find(headers, "x-api-key")
  key |> should.equal("secret_key")

  // Assert the required version string is present
  let assert Ok(version) = list.key_find(headers, "anthropic-version")
  version |> should.equal("2023-06-01")
}

pub fn encode_anthropic_tool_test() {
  // Arrange: Define the same FinTech tool used in OpenAI tests
  let schema =
    json.object([
      #("type", json.string("object")),
      #(
        "properties",
        json.object([
          #(
            "customer_id",
            json.object([
              #("type", json.string("string")),
              #("description", json.string("Stripe Customer ID")),
            ]),
          ),
        ]),
      ),
      #("required", json.array(["customer_id"], json.string)),
    ])

  let tool =
    Tool(
      name: "fetch_salesforce_contract",
      description: "Retrieves the billing tier.",
      parameters: schema,
      validator: validator.make_simple_validator(
        dict.from_list([#("customer_id", validator.EString)]),
      ),
    )

  // Act: Encode for Anthropic
  let encoded = anthropic.anthropic_encode_tool(tool)

  // Assert: Verify 'input_schema' is used instead of 'parameters'
  let expected_json =
    "{\"name\":\"fetch_salesforce_contract\",\"description\":\"Retrieves the billing tier.\",\"input_schema\":{\"type\":\"object\",\"properties\":{\"customer_id\":{\"type\":\"string\",\"description\":\"Stripe Customer ID\"}},\"required\":[\"customer_id\"]}}"

  json.to_string(encoded)
  |> should.equal(expected_json)
}

pub fn encode_anthropic_forced_tool_choice_test() {
  // Arrange: Define a response format for a MismatchReport
  let report_schema =
    json.object([
      #("type", json.string("object")),
      #(
        "properties",
        json.object([
          #(
            "discrepancy_found",
            json.object([#("type", json.string("boolean"))]),
          ),
        ]),
      ),
      #("required", json.array(["discrepancy_found"], json.string)),
    ])

  let format = JsonSchema("MismatchReport", report_schema)

  // Act: Encode the response format (which maps to tool_choice)
  let encoded = anthropic.anthropic_encode_response_format(format)

  // Assert: Verify the forced tool choice structure
  let expected_json = "{\"type\":\"tool\",\"name\":\"MismatchReport\"}"

  json.to_string(encoded)
  |> should.equal(expected_json)
}

pub fn decode_mixed_content_test() {
  let tool =
    Tool(
      name: "fetch_stripe_invoice",
      description: "Lookup Stripe invoice",
      parameters: json.object([
        #("type", json.string("object")),
        #(
          "properties",
          json.object([
            #("invoice_id", json.object([#("type", json.string("string"))])),
          ]),
        ),
      ]),
      validator: validator.make_simple_validator(
        dict.from_list([#("invoice_id", validator.EString)]),
      ),
    )

  // Simulate the JSON response from Claude 3.7
  let raw_json =
    "
    {
      \"content\": [
        {
          \"type\": \"text\",
          \"text\": \"I need to verify the Stripe invoice for this user.\"
        },
        {
          \"id\": \"toolu_01\",
          \"type\": \"tool_use\",
          \"name\": \"fetch_stripe_invoice\",
          \"input\": { \"invoice_id\": \"inv_123\" }
        }
      ]
    }
  "

  let decoder = anthropic.anthropic_message_decoder([tool])
  let result = json.parse(raw_json, decoder)

  // Verify the reasoning and tool call are merged into one Message
  let assert Ok(msg) = result

  msg.role |> should.equal(types.Assistant)
  msg.content
  |> should.equal("I need to verify the Stripe invoice for this user.")

  case msg.tool_calls {
    option.Some([tool_call]) -> {
      tool_call.id |> should.equal("toolu_01")
      tool_call.name |> should.equal("fetch_stripe_invoice")
    }
    _ -> should.fail()
  }
}

pub fn encode_anthropic_tool_result_test() {
  let result_msg =
    Message(
      role: ToolRole,
      content: "Invoice found: paid",
      tool_calls: option.None,
      tool_call_id: option.Some("toolu_123"),
    )

  let encoded =
    encoders.encode_message(
      result_msg,
      tools: [],
      args_as_object: True,
      encoder: anthropic.anthropic_encode_tool_call_result,
    )
  let output = json.to_string(encoded)

  string.contains(output, "\"role\":\"user\"") |> should.be_true()
  string.contains(output, "\"type\":\"tool_result\"") |> should.be_true()
  string.contains(output, "\"tool_use_id\":\"toolu_123\"") |> should.be_true()
}
