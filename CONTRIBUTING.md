# Contributing to cadenza 💎

Thank you for considering contributing to `cadenza`! Our goal is to make the BEAM the best platform for building reliable, multi-agent AI systems.

## 🛠 Development Setup

1.  **Clone the repo:**
    ```sh
    git clone https://github.com/your-username/cadenza.git
    cd cadenza
    ```
2.  **Install dependencies:**
    ```sh
    gleam deps download
    ```
3.  **Run tests:**
    ```sh
    gleam test
    ```

## 🚀 Adding a New LLM Provider

The architecture of `cadenza` is designed to be modular. To add a new provider (e.g., "DeepSeek"), follow these steps:

### 1. Update the Union Type
Add the new provider to the `ChatModel` type in `src/cadenza/types.gleam`:

```gleam
pub type ChatModel {
  // ... existing models
  DeepSeek(model: String, api_key: Option(String), params: Dict(String, ParamValue))
}
```

### 2. Implement the Adapter
Create a new file in `src/cadenza/providers/deepseek.gleam`. You will need to implement three core functions:
* `get_url`: The API endpoint.
* `get_headers`: Authentication logic.
* `encode_body`: How to map `List(Message)` and `params` to their specific JSON schema.

### 3. Handle the Response
Update the internal decoder in `src/cadenza/internal/decode.gleam` to handle the specific JSON path for the new provider's completion and token usage.

### 4. Add a Factory Constructor
Add a helper function in `src/cadenza/factory.gleam` to make it easy for users to initialize the new model:

```gleam
pub fn deepseek(model: String, api_key: String) -> ChatModel {
  DeepSeek(model, Some(api_key), dict.new())
}
```

## 🧪 Testing Requirements

We strive for 100% coverage on JSON encoding/decoding logic. If you add a provider:
1.  Add a unit test in `test/providers/` that mocks a raw JSON response.
2.  Ensure your encoder handles optional parameters (temperature, top_p, etc.) correctly.

## 📝 Commit Messages

We follow the [Conventional Commits](https://www.conventionalcommits.org/) specification:
* `feat: add DeepSeek provider`
* `fix: resolve SSE parsing issue for Anthropic`
* `docs: update README with usage examples`
