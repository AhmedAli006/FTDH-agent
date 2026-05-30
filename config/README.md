# Configuration

Use this folder for database, LLM, service endpoint, and reference-link settings.

## Files

- `config.example.json` is the safe template.
- `config.local.json` is for your real local settings and API keys.
- `index.mjs` loads config and masks secrets when displaying public config.

`config.local.json` is ignored by git so API keys do not get committed.

## Recommended API Key Setup

Prefer environment variables for real secrets:

```powershell
$env:OPENAI_API_KEY="your-key"
$env:OPENROUTER_API_KEY="your-key"
$env:AZURE_OPENAI_API_KEY="your-key"
$env:ANTHROPIC_API_KEY="your-key"
```

You can also put a key in `config.local.json` for local demos:

```json
{
  "llm": {
    "provider": "openrouter",
    "providers": {
      "openrouter": {
        "apiKey": "your-key",
        "model": "openrouter/free"
      }
    }
  }
}
```

For OpenRouter, keep `apiKeyEnv` as the environment variable name:

```json
{
  "llm": {
    "provider": "openrouter",
    "providers": {
      "openrouter": {
        "apiKey": "",
        "apiKeyEnv": "OPENROUTER_API_KEY",
        "model": "openrouter/free"
      }
    }
  }
}
```

## Environment Overrides

These environment variables override config file values:

```text
FTDH_SQL_SERVER
FTDH_SQL_DATABASE
FTDH_SQL_USER
FTDH_SQL_PASSWORD
FTDH_LLM_PROVIDER
FTDH_AGENT_RUN_DIR
OPENAI_API_KEY
OPENROUTER_API_KEY
AZURE_OPENAI_API_KEY
ANTHROPIC_API_KEY
```

The LLM agent uses `llm.provider`, `llm.temperature`, and `llm.maxToolRounds`.
`llm.maxOutputTokens` is only used by non-OpenRouter chat providers; the OpenRouter request intentionally does not send `max_tokens`.
