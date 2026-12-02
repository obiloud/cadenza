import cadenza
import cadenza/providers.{User}
import gleam/io
import gleam/option.{None}
import gleeunit
import gleeunit/should

pub fn ollama_integration_test() {
  // Setup the model using our factory logic
  let model = cadenza.ollama("llama3.2:1b", None)

  // Define a simple prompt
  let messages = [cadenza.message(User, "Respond with only the word 'GLEAM'.")]

  // Execute the call
  case cadenza.complete(model, messages) {
    Ok(response) -> {
      io.println("Ollama responded: " <> response.message.content)
      response.message.content |> should.equal("GLEAM")
      should.be_true(response.usage.total_tokens >= 1)
    }
    Error(err) -> {
      io.println("Local Error: " <> err)
      panic as "Ollama connection failed. Is the server running?"
    }
  }
}

pub fn main() {
  gleeunit.main()
}
