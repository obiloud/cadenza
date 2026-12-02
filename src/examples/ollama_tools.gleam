import cadenza
import cadenza/providers.{type Tool, ChatResponse, Message, System, Tool, User}
import cadenza/validator
import gleam/dict

import gleam/io
import gleam/json
import gleam/option

// 1. Define the Tool using JSON Schema
pub fn weather_tool() -> Tool {
  let schema =
    json.object([
      #("type", json.string("object")),
      #(
        "properties",
        json.object([
          #(
            "location",
            json.object([
              #("type", json.string("string")),
              #(
                "description",
                json.string("The city name, e.g. San Francisco, Tokyo"),
              ),
            ]),
          ),
        ]),
      ),
      #("required", json.array(["location"], json.string)),
    ])

  Tool(
    name: "get_current_weather",
    description: "Get the current weather forecast for a given location",
    parameters: schema,
    validator: validator.make_simple_validator(
      dict.from_list([#("location", validator.EString)]),
    ),
  )
}

pub fn main() {
  // 2. Initialize the local Ollama model 
  // (Note: llama3.1 is highly optimized for tool calling)
  let model =
    cadenza.ollama("llama3.1:8b", option.None)
    |> cadenza.with_tools([weather_tool()])

  // 3. Set up the conversation
  let messages = [
    cadenza.message(
      System,
      "You are a helpful assistant. Use tools if necessary.",
    ),
    cadenza.message(User, "Do I need an umbrella in Belgrade today?"),
  ]

  io.println("🤖 Asking local Ollama...")

  // 4. Send the request with the tools list
  let result = cadenza.complete(model, messages)

  // 5. Pattern match the response to handle the ToolCall
  case result {
    Ok(ChatResponse(
      message: Message(tool_calls: option.Some([tool, ..]), ..),
      ..,
    )) -> {
      io.println("\n🛠️  Ollama decided to use a tool!")
      io.println("Function: " <> tool.name)
      io.println("Payload:  " <> json.to_string(tool.arguments))
      // In a real app, you would parse the arguments JSON, 
      // call your actual weather API, and send the result back.
    }
    Ok(msg) -> {
      io.println("\n💬 Ollama responded with text:")
      io.println(msg.message.content)
    }
    Error(err) -> {
      io.println("\n❌ Request failed!")
      echo err
      Nil
    }
  }
}
