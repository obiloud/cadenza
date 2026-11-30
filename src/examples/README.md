# 🚀 cadenza Examples

This directory contains executable recipes for common AI patterns using `cadenza`.

## How to Run

You can run any of these examples in two ways:

### Using Taskfile.yml (Recommended)

The `Taskfile.yml` provides a clean, organized way to run examples with pre-configured environments and dependencies.

```bash
# Run the local Ollama demo
task ollama:run

# Run the multi-agent router/specialist demo
task demo:handoff

# Run the reflection-based agent demo
task demo:reflection
```

### Using CLI Directly

You can also run examples directly using the `gleam run` command with the `-m` flag:

```bash
# Run the local Ollama demo
gleam run -m examples/ollama_chat

# Run the multi-agent orchestration demo
gleam run -m examples/handoff

# Run the reflection-based agent demo
gleam run -m examples/reflection
```

## Environment Variables

To use external APIs (like OpenAI, Anthropic, or Hugging Face), you need to set environment variables in a `.env` file in the project root.

Create a `.env` file with your API keys:

```env
OPENAI_API_KEY="your_openai_api_key"
ANTHROPIC_API_KEY="your_anthropic_api_key"
HF_TOKEN="your_hf_token"
```

> ⚠️ **Security Note**: Never commit your API keys to version control. Store them securely in your `.env` file and ensure it's added to `.gitignore`.

## Available Examples

- `ollama_chat.gleam`: A local Ollama-based chat demo showing how to integrate with a local LLM
- `handoff.gleam`: A multi-agent router that routes queries to specialized agents based on content
- `reflection.gleam`: A reflection-based agent that iteratively refines its responses through self-critique

> 💡 Tip: Use the `task` command to run examples with consistent environment setup, avoiding manual configuration.