import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode
import gleam/erlang/charlist

// Simple helper to get env vars without external dependencies
@external(erlang, "os", "getenv")
fn get_env_erlang(name: charlist.Charlist) -> Dynamic

// Helper to bridge the type gap if needed
@external(erlang, "unicode", "characters_to_binary")
fn do_to_string(chars: List(Int)) -> String

pub fn get(name: String) -> String {
  let env = get_env_erlang(charlist.from_string(name))
  let chars = decode.run(env, decode.list(decode.int))
  case chars {
    Ok(ints) -> do_to_string(ints)
    Error(_) -> ""
  }
}
