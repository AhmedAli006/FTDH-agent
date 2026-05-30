import { loadConfig } from "../config/index.mjs";

function requireValue(value, message) {
  if (!value) {
    throw new Error(message);
  }
  return value;
}

function joinUrl(baseUrl, suffix) {
  return `${String(baseUrl).replace(/\/$/, "")}${suffix}`;
}

function normalizeMessages(messages) {
  return messages.map((message) => ({
    role: message.role,
    content: String(message.content ?? ""),
    ...(message.reasoning_details ? { reasoning_details: message.reasoning_details } : {}),
  }));
}

function contentText(content) {
  if (Array.isArray(content)) {
    return content
      .map((part) => {
        if (typeof part === "string") return part;
        if (part?.type === "text") return part.text || "";
        return part?.text || "";
      })
      .join("");
  }

  return content || "";
}

async function postJson(url, headers, body) {
  const response = await fetch(url, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      ...headers,
    },
    body: JSON.stringify(body),
  });

  const text = await response.text();
  if (!response.ok) {
    throw new Error(`LLM request failed (${response.status}): ${text}`);
  }

  return text ? JSON.parse(text) : {};
}

function selectedProvider(config) {
  const providerName = config.llm.provider;
  const provider = config.llm.providers[providerName];

  if (!provider) {
    throw new Error(`Unknown LLM provider in config: ${providerName}`);
  }

  return { providerName, provider };
}

export function getLlmConfigStatus() {
  const config = loadConfig();
  const { providerName, provider } = selectedProvider(config);

  return {
    provider: providerName,
    model: provider.model || provider.deployment,
    hasApiKey: Boolean(provider.apiKey),
    baseUrl: provider.baseUrl || provider.endpoint,
  };
}

export async function callLlmMessage(messages, options = {}) {
  const config = loadConfig();
  const { providerName, provider } = selectedProvider(config);
  const temperature = options.temperature ?? config.llm.temperature ?? 0.2;
  const maxTokens = options.maxOutputTokens ?? config.llm.maxOutputTokens ?? 1200;

  if (providerName === "openai") {
    const apiKey = requireValue(
      provider.apiKey,
      "Missing OpenAI API key. Set OPENAI_API_KEY or config.llm.providers.openai.apiKey.",
    );

    const response = await postJson(
      joinUrl(provider.baseUrl || "https://api.openai.com/v1", "/chat/completions"),
      { authorization: `Bearer ${apiKey}` },
      {
        model: requireValue(provider.model, "Missing OpenAI model in config."),
        messages: normalizeMessages(messages),
        temperature,
        max_tokens: maxTokens,
      },
    );

    const message = response.choices?.[0]?.message || {};
    return { content: contentText(message.content), usage: response.usage };
  }

  if (providerName === "openrouter") {
    const apiKey = requireValue(
      provider.apiKey,
      "Missing OpenRouter API key. Set OPENROUTER_API_KEY or config.llm.providers.openrouter.apiKey.",
    );

    const response = await postJson(
      joinUrl(provider.baseUrl || "https://openrouter.ai/api/v1", "/chat/completions"),
      {
        authorization: `Bearer ${apiKey}`,
        "HTTP-Referer": provider.siteUrl || "http://127.0.0.1:5173",
        "X-Title": provider.appName || "FTDH Compliance Monitor",
      },
      {
        model: requireValue(provider.model, "Missing OpenRouter model in config."),
        messages: normalizeMessages(messages),
        temperature,
        reasoning: { enabled: true },
      },
    );

    const message = response.choices?.[0]?.message || {};
    return {
      content: contentText(message.content),
      reasoningDetails: message.reasoning_details,
      usage: response.usage,
    };
  }

  if (providerName === "azureOpenAI") {
    const apiKey = requireValue(
      provider.apiKey,
      "Missing Azure OpenAI API key. Set AZURE_OPENAI_API_KEY or config.llm.providers.azureOpenAI.apiKey.",
    );
    const endpoint = requireValue(provider.endpoint, "Missing Azure OpenAI endpoint in config.");
    const deployment = requireValue(provider.deployment, "Missing Azure OpenAI deployment in config.");
    const apiVersion = provider.apiVersion || "2024-12-01-preview";

    const response = await postJson(
      joinUrl(endpoint, `/openai/deployments/${deployment}/chat/completions?api-version=${apiVersion}`),
      { "api-key": apiKey },
      {
        messages: normalizeMessages(messages),
        temperature,
        max_tokens: maxTokens,
      },
    );

    const message = response.choices?.[0]?.message || {};
    return { content: contentText(message.content), usage: response.usage };
  }

  if (providerName === "anthropic") {
    const apiKey = requireValue(
      provider.apiKey,
      "Missing Anthropic API key. Set ANTHROPIC_API_KEY or config.llm.providers.anthropic.apiKey.",
    );
    const [systemMessage, ...chatMessages] = normalizeMessages(messages);

    const response = await postJson(
      joinUrl(provider.baseUrl || "https://api.anthropic.com", "/v1/messages"),
      {
        "x-api-key": apiKey,
        "anthropic-version": "2023-06-01",
      },
      {
        model: requireValue(provider.model, "Missing Anthropic model in config."),
        system: systemMessage?.role === "system" ? systemMessage.content : "",
        messages: chatMessages.map((message) => ({
          role: message.role === "assistant" ? "assistant" : "user",
          content: message.content,
        })),
        temperature,
        max_tokens: maxTokens,
      },
    );

    return { content: response.content?.map((part) => part.text || "").join("") || "" };
  }

  if (providerName === "local") {
    const response = await postJson(
      joinUrl(provider.baseUrl || "http://localhost:11434", "/api/chat"),
      {},
      {
        model: requireValue(provider.model, "Missing local model in config."),
        messages: normalizeMessages(messages),
        stream: false,
        options: { temperature },
      },
    );

    return { content: response.message?.content || "" };
  }

  throw new Error(`LLM provider is configured but not implemented: ${providerName}`);
}

export async function callLlm(messages, options = {}) {
  const message = await callLlmMessage(messages, options);
  return message.content;
}
