import cadenza
import cadenza/internal/shared/env
import cadenza/types.{type ChatModel, System, User}
import gleam/io
import gleam/string

pub fn main() {
  let api_key = env.get("GEMINI_API_KEY")
  let auditor = cadenza.gemini("gemini-1.5-flash", api_key)
  let lead = cadenza.gemini("gemini-1.5-pro", api_key)

  let data =
    "Usage: 1200 units. Invoice: 1000 units. Contract: Tier 2 ($0.50/unit)."

  io.println("🚀 Starting Automated Revenue Audit...")
  let final_report = run_clearance_loop(auditor, lead, data, "", 0)

  io.println("\n✅ FINAL VERIFIED AUDIT:")
  io.println(final_report)
}

fn run_clearance_loop(
  auditor: ChatModel,
  lead: ChatModel,
  data: String,
  previous_draft: String,
  depth: Int,
) -> String {
  // 1. Auditor generates or revises the draft
  let prompt = case previous_draft {
    "" -> "Analyze this billing data: " <> data
    _ -> "Revise your previous audit based on the feedback. Data: " <> data
  }

  let assert Ok(draft) =
    cadenza.complete(auditor, [
      cadenza.message(System, "You are a precise Billing Auditor."),
      cadenza.message(User, prompt),
    ])

  io.println("\n--- Round " <> string.inspect(depth + 1) <> " Draft ---")

  // 2. Senior Lead reviews the draft
  let assert Ok(feedback) =
    cadenza.complete(lead, [
      cadenza.message(
        System,
        "Review the audit. If it is 100% accurate, respond ONLY with the word 'CLEARED'. Otherwise, list errors.",
      ),
      cadenza.message(User, draft.message.content),
    ])

  // 3. Check for Clearance or Recursion
  case string.contains(string.uppercase(feedback.message.content), "CLEARED") {
    True -> draft.message.content
    False -> {
      case depth > 3 {
        True -> "ERROR: Maximum verification depth reached without clearance."
        False ->
          run_clearance_loop(
            auditor,
            lead,
            data,
            feedback.message.content,
            depth + 1,
          )
      }
    }
  }
}
