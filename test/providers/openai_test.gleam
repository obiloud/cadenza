import cadenza/internal/shared/encoders
import cadenza/types.{JsonSchema, Tool}
import cadenza/validator
import gleam/dict
import gleam/json
import gleeunit/should

pub fn encode_fintech_tool_test() {
  // Arrange: Define the tool schema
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

  // Act: Encode using the OpenAI provider logic
  let encoded = encoders.encode_tool(tool)

  // Assert: Verify the exact JSON string expected by OpenAI
  let expected_json =
    "{\"type\":\"function\",\"function\":{\"name\":\"fetch_salesforce_contract\",\"description\":\"Retrieves the billing tier.\",\"parameters\":{\"type\":\"object\",\"properties\":{\"customer_id\":{\"type\":\"string\",\"description\":\"Stripe Customer ID\"}},\"required\":[\"customer_id\"]}}}"

  json.to_string(encoded)
  |> should.equal(expected_json)
}

pub fn encode_strict_response_format_test() {
  // Arrange: Define the strict output schema for the Auditor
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

  // Act: Encode the response format
  let encoded = encoders.encode_response_format(format)

  // Assert: Verify that "strict": true is injected correctly
  let expected_json =
    "{\"type\":\"json_schema\",\"json_schema\":{\"name\":\"MismatchReport\",\"strict\":true,\"schema\":{\"type\":\"object\",\"properties\":{\"discrepancy_found\":{\"type\":\"boolean\"}},\"required\":[\"discrepancy_found\"]}}}"

  json.to_string(encoded)
  |> should.equal(expected_json)
}
