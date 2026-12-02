import cadenza
import cadenza/factory
import cadenza/internal/shared/env
import cadenza/types.{System, User}
import gleam/int
import gleam/io

pub fn main() {
  // 1. Securely load keys from the environment
  let openai_key = env.get("OPENAI_API_KEY")
  let anthropic_key = env.get("ANTHROPIC_API_KEY")

  // 2. Initialize our specialized models from the factory
  let classifier = factory.create_classifier(openai_key)
  let specialist = factory.create_auditor(anthropic_key)

  let user_input =
    "Can you audit this smart contract for reentrancy vulnerabilities?"

  io.println("🤖 [Router] Classifying request...")

  // 3. First Pass: Classification (OpenAI mini)
  let routing_messages = [
    cadenza.message(System, "Classify the request as 'TECHNICAL' or 'GENERAL'."),
    cadenza.message(User, user_input),
  ]

  case cadenza.complete(classifier, routing_messages) {
    Ok(resp) if resp.message.content == "TECHNICAL" -> {
      io.println(
        "✅ [Router] Technical request detected. Handing off to Specialist...",
      )

      // 4. Second Pass: Deep Analysis (Anthropic Claude)
      let audit_messages = [
        cadenza.message(
          System,
          "You are a Senior Security Auditor. Perform a deep trace.",
        ),
        cadenza.message(User, user_input),
      ]

      case cadenza.complete(specialist, audit_messages) {
        Ok(audit_resp) -> {
          io.println("\n💎 [Specialist] Analysis Complete:\n")
          io.println(audit_resp.message.content)
          io.println("\n--- Metadata ---")
          io.println(
            "Tokens used: " <> int.to_string(audit_resp.usage.total_tokens),
          )
        }
        Error(e) -> io.println("❌ Specialist Error: " <> e)
      }
    }
    Ok(_) ->
      io.println("ℹ️ [Router] General request. Handling with standard logic.")
    Error(e) -> io.println("❌ Router Error: " <> e)
  }
}
