#  🎼 cadenza

**The Polymorphic LLM Bridge for Gleam.**

`cadenza` provides a unified, type-safe interface for interacting with major Large Language Models (LLMs) including **OpenAI**, **Anthropic**, **Gemini**, **HuggingFace**, **Ollama**, and **WatsonX**. Built specifically for the BEAM, it emphasizes fault tolerance, easy testing, and zero-boilerplate configuration.



## ✨ Features

* **Polymorphic Model Types**: Switch between local (Ollama) and cloud (Anthropic/OpenAI) models by changing a single constructor.
* **Type-Safe Parameters**: Use a structured `Dict` to pass arbitrary parameters like `temperature`, `top_p`, or provider-specific features like `thinking`.
* **Streaming Support**: Built-in Server-Sent Events (SSE) parsing to handle real-time response fragments.
* **Zero-Dependency Core**: Designed to work with any Gleam-compatible HTTP client (`hackney`, `mint`, or `fetch`).
* **Production Observability**: Easily wrap calls to log token usage and raw JSON responses for auditing.

---

## 🚀 Quick Start

### 1. Installation

Add `cadenza` to your Gleam project:

```sh
gleam add cadenza
```

### 2. Basic Usage

```gleam
import cadenza
import cadenza/types.{User}
import gleam/option.{Some}

pub fn main() {
  // 1. Define your model (Swap to Anthropic or Ollama easily!)
  let model = cadenza.openai(
    model: "gpt-4o",
    api_key: Some("sk-..."),
  )

  // 2. Send a message
  let messages = [cadenza.message(User, "Explain the BEAM in three sentences.")]
  
  case cadenza.complete(model, messages) {
    Ok(response) -> io.println("AI: " <> response.content)
    Error(err) -> io.println("Error: " <> err)
  }
}
```

---

## 🛠 Advanced Patterns

### Deterministic Auditing
Use pre-configured factory patterns for specific agentic tasks:

```gleam
import cadenza/factory

let auditor = factory.deterministic_auditor(api_key: "...")
// Returns a high-intelligence model with temperature 0.0
```

### Real-time Streaming
Perfect for chat interfaces or "Canvas" style applications:

```gleam
cadenza.stream_complete(model, messages, on_chunk: fn(chunk) {
  io.print(chunk) // Fragments appear as they are generated
})
```

---

## 🏗 Why `cadenza`?

The AI landscape is moving toward **Multi-Agent Orchestration**. In these systems, reliability is the biggest bottleneck. While Python is great for scripts, the BEAM (Erlang VM) was built for highly concurrent, self-healing systems. 

`cadenza` brings the best of both worlds: the power of modern LLMs and the industrial-grade stability of Gleam.

---

## 🗺 Roadmap

- [X] **Tool Calling**: Standardized function definition across all providers.
- [ ] **Middleware**: Built-in support for exponential backoff and retries.
- [ ] **Context Management**: Helpers for managing sliding-window conversation history.
- [ ] **Wasm Support**: Optimized builds for Gleam's JavaScript target.

## 🤝 Contributing

Contributions are welcome! Please see the `CONTRIBUTING.md` for guidelines on adding new providers or fixing bugs.