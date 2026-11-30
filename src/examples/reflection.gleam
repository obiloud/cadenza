import cadenza
import cadenza/internal/shared/env
import cadenza/types.{PFloat, PInt, System, User}
import gleam/io

pub fn main() {
  // Securely load keys from the environment
  let hf_token = env.get("HF_TOKEN")

  // The Worker: Fast, efficient data processing
  let auditor =
    cadenza.huggingface("deepseek-ai/DeepSeek-V3.2-Exp", hf_token)
    |> cadenza.with_param("temperature", PFloat(0.3))
    |> cadenza.with_param("wait_for_model", types.PBool(True))

  // The Critic: High-reasoning "Integrity Guard"
  let critic =
    cadenza.huggingface("Qwen/Qwen3-Next-80B-A3B-Thinking", hf_token)
    |> cadenza.with_param("temperature", PFloat(0.0))
    |> cadenza.with_param("max_tokens", PInt(4096))
    |> cadenza.with_param("wait_for_model", types.PBool(True))

  let report_request =
    "Reconcile Stripe Invoice #882 ($500) against Postgres Usage (450 mins at $1/min)."

  // Initial Draft
  let assert Ok(draft) =
    cadenza.complete(auditor, [
      cadenza.message(System, "You are a FinTech Auditor. Find discrepancies."),
      cadenza.message(User, report_request),
    ])

  io.println("--- INITIAL DRAFT ---")
  io.println(draft.message.content)

  // Reflection Step (The Critic reviews the draft)
  let reflection_prompt =
    "Review this audit for mathematical errors or missed logic: "
    <> draft.message.content

  let assert Ok(feedback) =
    cadenza.complete(critic, [
      cadenza.message(
        System,
        "You are a Senior Revenue Integrity Lead. Be hyper-critical.",
      ),
      cadenza.message(User, reflection_prompt),
    ])

  io.println("\n--- CRITIC FEEDBACK ---")
  io.println(feedback.message.content)

  // Final Polish (Auditor corrects based on feedback)
  let assert Ok(final_report) =
    cadenza.complete(auditor, [
      cadenza.message(System, "Original Draft: " <> draft.message.content),
      cadenza.message(User, report_request),
      cadenza.message(
        User,
        "Critic says: "
          <> feedback.message.content
          <> ". Please provide the final verified report.",
      ),
    ])

  io.println("\n--- FINAL VERIFIED REPORT ---")
  io.println(final_report.message.content)
}
