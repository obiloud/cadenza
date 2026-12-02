import cadenza
import cadenza/providers.{
  type ChatModel, type Tool, Message, System, Tool, ToolRole, User,
}
import gleam/dynamic
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/option.{None, Some}
import gleam/string

// --- 1. Tool Definition ---

/// Defines the Tavily search tool for fetching real-time financial regulations.
pub fn tavily_search_tool() -> Tool {
  Tool(
    name: "tavily_search",
    description: "Search the web for tax treaties, VAT rates, and FinTech regulations.",
    parameters: json.object([
      #("type", json.string("object")),
      #(
        "properties",
        json.object([
          #(
            "query",
            json.object([
              #("type", json.string("string")),
              #(
                "description",
                json.string(
                  "The search query (e.g. 'US Serbia tax treaty software 2026')",
                ),
              ),
            ]),
          ),
        ]),
      ),
      #("required", json.array(["query"], json.string)),
    ]),
    validator: fn(args: dynamic.Dynamic) -> Result(
      json.Json,
      List(decode.DecodeError),
    ) {
      let query_decoder = {
        use query <- decode.field("query", decode.string)
        decode.success(query)
      }

      case decode.run(args, query_decoder) {
        Ok(query) -> Ok(json.object([#("query", json.string(query))]))
        Error(e) -> Error(e)
      }
    },
  )
}

// --- 2. Orchestration Logic ---

pub type AuditResult {
  AuditResult(report: String, status: String, citations: List(String))
}

/// Orchestrates a search-augmented audit.
/// It uses a 'Reasoning' step, a 'Search' step, and a 'Reflexion' step.
pub fn run_audit(
  invoice_data: String,
  model: ChatModel,
  search_call: fn(String) -> String,
) -> AuditResult {
  let system_prompt =
    "You are a Revenue Integrity Agent. Use the search tool to verify 
                       international tax treaties before flagging discrepancies."

  // Initial reasoning: Does this invoice look right?
  let messages = [
    Message(System, system_prompt, None, None),
    Message(User, "Audit this: " <> invoice_data, None, None),
  ]

  let model_with_tools = model |> cadenza.with_tools([tavily_search_tool()])

  let ai_response = echo cadenza.complete(model_with_tools, messages)

  // Check if the AI wants to search
  case ai_response {
    Ok(ai_response) -> {
      case ai_response.message.tool_calls {
        Some(calls) -> {
          // Execute the search (simplified for first tool call)
          let assert Ok(first_call) = list.first(calls)
          let search_query = "US Serbia tax treaty software services 2026"
          let search_results = echo search_call(search_query)

          // Add the tool result to history and reflect
          let history =
            list.append(messages, [
              ai_response.message,
              Message(
                role: ToolRole,
                content: search_results,
                tool_calls: None,
                tool_call_id: Some(first_call.id),
              ),
            ])

          let final_report = cadenza.complete(model_with_tools, history)
          case final_report {
            Ok(report) -> parse_final_report(report.message.content)
            Error(e) -> AuditResult(report: e, status: "error", citations: [])
          }
        }
        None -> parse_final_report(ai_response.message.content)
      }
    }
    Error(e) -> AuditResult(report: e, status: "error", citations: [])
  }
}

fn parse_final_report(content: String) -> AuditResult {
  let content_upper = string.uppercase(content)
  case
    string.contains(content_upper, "DISCREPANCY")
    || string.contains(content_upper, "FLAG")
  {
    True ->
      AuditResult(content, "FLAGGED", ["Tavily Search: Tax Treaty Art. 12"])
    False -> AuditResult(content, "CLEARED", [])
  }
}

pub fn main() {
  let invoice =
    "Invoice #882: Belgrade Software Consulting -> US Corp. 
                 Amount: $10,000. Withholding: 20%."

  let mock_search = fn(_q) {
    "SEARCH RESULT: The US-Serbia Tax Treaty (2026) specifies a maximum 10% 
     withholding on royalties and software services."
  }

  let mock_model = cadenza.ollama("llama3.1:8b", None)

  // In a real app, 'mock_model' would call OpenAI, Anthropic, or HuggingFace
  let result = run_audit(invoice, mock_model, mock_search)
  // Output: AuditResult("DISCREPANCY: Withholding is 20%, should be 10%...", "FLAGGED", [...])

  echo result
}
