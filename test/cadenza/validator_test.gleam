import cadenza/validator.{EBool, EFloat, EObject, EString, make_simple_validator}
import gleam/dict
import gleam/dynamic/decode
import gleam/json
import gleeunit/should

pub fn nested_object_validation_test() {
  // Define a schema for a nested Invoice
  let schema =
    dict.from_list([
      #("id", EString),
      #("amount", EFloat),
      #(
        "metadata",
        EObject(
          dict.from_list([
            #("country", EString),
            #("is_taxable", EBool),
          ]),
        ),
      ),
    ])

  let validator = make_simple_validator(schema)

  // Mock input from an LLM (includes extra "junk" fields)
  let input_json =
    json.object([
      #("id", json.string("INV-001")),
      #("amount", json.float(1250.5)),
      #(
        "metadata",
        json.object([
          #("country", json.string("Serbia")),
          #("is_taxable", json.bool(True)),
          #("hallucinated_field", json.string("I just made this up")),
        ]),
      ),
      #("extra_top_level", json.int(42)),
    ])
    |> json.to_string()
    // Convert string back to Dynamic to simulate receiving it from the API
    |> json.parse(decode.dynamic)
    |> should.be_ok()

  // Run validation
  let result = validator(input_json)

  // Assertions
  result |> should.be_ok()

  let validated_json = result |> should.be_ok()
  let json_string = json.to_string(validated_json)

  // Ensure "hallucinated_field" was stripped from metadata
  json_string |> should.not_equal("hallucinated_field")

  // Verify structure is preserved
  json_string
  |> should.equal(
    "{\"amount\":1250.5,\"id\":\"INV-001\",\"metadata\":{\"country\":\"Serbia\",\"is_taxable\":true}}",
  )
}

pub fn validation_failure_test() {
  let schema = dict.from_list([#("rate", EFloat)])
  let validator = make_simple_validator(schema)

  // Input has a string where a float is expected
  let input_json =
    json.object([#("rate", json.string("twenty percent"))])
    |> json.to_string()
    |> json.parse(decode.dynamic)
    |> should.be_ok()

  let result = validator(input_json)

  // Should fail with a Float error
  result |> should.be_error()
}

pub fn missing_nested_field_test() {
  let schema =
    dict.from_list([
      #("user", EObject(dict.from_list([#("name", EString)]))),
    ])
  let validator = make_simple_validator(schema)

  // Nested object is empty, missing "name"
  let input_json =
    json.object([#("user", json.object([]))])
    |> json.to_string()
    |> json.parse(decode.dynamic)
    |> should.be_ok()

  let result = validator(input_json)

  result |> should.be_error()
}
