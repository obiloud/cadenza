import cadenza
import cadenza/providers.{User}
import gleam/io
import gleam/option.{None}

pub fn main() {
  io.println("🤖 Connecting to local Ollama (llama3.1:8b)...")

  let model = cadenza.ollama("llama3.1:8b", None)
  let messages = [cadenza.message(User, "Explain Gleam in 3 sentences.")]

  case cadenza.complete(model, messages) {
    Ok(resp) -> {
      io.println("\nResponse from Local LLM:\n")
      io.println(resp.message.content)
    }
    Error(e) -> io.println("❌ Make sure Ollama is running: " <> e)
  }
}
