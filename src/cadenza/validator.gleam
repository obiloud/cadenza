import gleam/dict.{type Dict}
import gleam/dynamic
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/result

/// Represents the primitive and recursive types expected in a tool's 
/// argument schema.
pub type ExpectedType {
  /// A boolean value (true/false).
  EBool
  /// A floating-point number.
  EFloat
  /// An integer number.
  EInt
  /// A UTF-8 string.
  EString
  /// A list of items, where every item must match the nested `ExpectedType`.
  EList(ExpectedType)
  /// A nested object (dictionary) where keys are strings and values match 
  /// the specified `ExpectedType` mapping.
  EObject(Dict(String, ExpectedType))
}

/// Constructs a validation function for a set of required fields.
/// 
/// This is the entry point for sanitizing LLM tool calls. It ensures the 
/// top-level arguments match your defined FinTech schema.
pub fn make_simple_validator(
  required_fields: Dict(String, ExpectedType),
) -> fn(dynamic.Dynamic) -> Result(json.Json, List(decode.DecodeError)) {
  fn(input) { validate_object_logic(input, required_fields) }
}

/// The core recursive logic for validating an object's fields.
/// 
/// It iterates through the expected schema, runs a decoder for each field, 
/// and collects any errors. Extra fields not in the schema are silently ignored.
fn validate_object_logic(
  input: dynamic.Dynamic,
  required_fields: Dict(String, ExpectedType),
) -> Result(json.Json, List(decode.DecodeError)) {
  required_fields
  |> dict.to_list()
  |> list.map(fn(pair) {
    let #(key, expected) = pair
    let field_decoder = {
      use out <- decode.field(key, get_decoder(expected))
      decode.success(out)
    }

    decode.run(input, field_decoder)
    |> result.map(fn(json_val) { #(key, json_val) })
  })
  |> result.all()
  |> result.map(json.object)
}

/// Recursively generates a `decode.Decoder` based on the `ExpectedType`.
fn get_decoder(expected: ExpectedType) -> decode.Decoder(json.Json) {
  case expected {
    EBool -> decode.bool |> decode.map(json.bool)
    EFloat -> decode.float |> decode.map(json.float)
    EInt -> decode.int |> decode.map(json.int)
    EString -> decode.string |> decode.map(json.string)

    EList(inner) -> {
      decode.list(get_decoder(inner))
      |> decode.map(json.preprocessed_array)
    }

    // For nested objects, we use decode.then to jump back into 
    // the object validation logic.
    EObject(inner_fields) -> {
      decode.then(decode.dynamic, fn(dynamic_val) {
        let result = validate_object_logic(dynamic_val, inner_fields)
        case result {
          Ok(obj) -> decode.success(obj)
          Error(_) -> decode.failure(json.null(), "Expected object")
        }
      })
    }
  }
}
