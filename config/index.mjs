import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const localConfigPath = path.join(here, "config.local.json");

const defaultConfig = {
  environment: "local-demo",
  database: {
    sqlServer: {
      server: "(localdb)\\FTDHDemoDB",
      database: "FTDH_Demo",
      user: "",
      password: "",
    },
  },
  llm: {
    provider: "openai",
    temperature: 0.2,
    maxOutputTokens: 1200,
    maxToolRounds: 6,
    providers: {
      openai: {
        apiKey: "",
        apiKeyEnv: "OPENAI_API_KEY",
        baseUrl: "https://api.openai.com/v1",
        model: "your-openai-model",
      },
      openrouter: {
        apiKey: "",
        apiKeyEnv: "OPENROUTER_API_KEY",
        baseUrl: "https://openrouter.ai/api/v1",
        model: "openrouter/free",
        appName: "FTDH Compliance Monitor",
        siteUrl: "http://127.0.0.1:5173",
      },
      azureOpenAI: {
        apiKey: "",
        apiKeyEnv: "AZURE_OPENAI_API_KEY",
        endpoint: "https://your-resource.openai.azure.com",
        deployment: "your-deployment-name",
        apiVersion: "2024-12-01-preview",
      },
      anthropic: {
        apiKey: "",
        apiKeyEnv: "ANTHROPIC_API_KEY",
        baseUrl: "https://api.anthropic.com",
        model: "your-anthropic-model",
      },
      local: {
        baseUrl: "http://localhost:11434",
        model: "your-local-model",
      },
    },
  },
  agent: {
    name: "FTDHAutomationAgent",
    runDir: "agent_runs",
    autoApproveDefault: false,
    defaultSlaAsOf: "2026-05-18T12:00:00",
  },
  services: {
    mockFtdh: {
      enabled: true,
      baseUrl: "mock://ftdh",
      logDisputeOperation: "FTDHLogDispute",
      disputeOnToListOperation: "FTDHDisputeOnToList",
    },
    lienService: {
      enabled: true,
      baseUrl: "mock://lien-service",
    },
  },
  links: {
    oneLinkFtdh: "https://1link.net.pk/products-services/fraudulent-transaction-dispute-handling-ftdh/",
    sbpComplaints: "https://www.sbp.org.pk/cpd/cpd-com.asp",
    sbpEftRegulations: "https://www.sbp.org.pk/psd/2018/C3.htm",
  },
};

function isPlainObject(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function mergeDeep(base, override) {
  const output = { ...base };

  for (const [key, value] of Object.entries(override || {})) {
    if (isPlainObject(value) && isPlainObject(output[key])) {
      output[key] = mergeDeep(output[key], value);
    } else {
      output[key] = value;
    }
  }

  return output;
}

function readJsonIfExists(filePath) {
  if (!fs.existsSync(filePath)) {
    return {};
  }

  const raw = fs.readFileSync(filePath, "utf8").trim();
  return raw ? JSON.parse(raw) : {};
}

function env(name, fallback) {
  return process.env[name] ?? fallback;
}

function applyEnvironmentOverrides(config) {
  const next = structuredClone(config);

  next.database.sqlServer.server = env("FTDH_SQL_SERVER", next.database.sqlServer.server);
  next.database.sqlServer.database = env("FTDH_SQL_DATABASE", next.database.sqlServer.database);
  next.database.sqlServer.user = env("FTDH_SQL_USER", next.database.sqlServer.user);
  next.database.sqlServer.password = env("FTDH_SQL_PASSWORD", next.database.sqlServer.password);

  next.llm.provider = env("FTDH_LLM_PROVIDER", next.llm.provider);
  next.agent.runDir = env("FTDH_AGENT_RUN_DIR", next.agent.runDir);

  for (const [providerName, provider] of Object.entries(next.llm.providers)) {
    if (typeof provider.apiKeyEnv === "string" && /^sk-[a-z0-9-]/i.test(provider.apiKeyEnv)) {
      provider.apiKey = provider.apiKey || provider.apiKeyEnv;
      provider.apiKeyEnv = providerName === "openrouter" ? "OPENROUTER_API_KEY" : "OPENAI_API_KEY";
    }

    if (provider.apiKeyEnv && process.env[provider.apiKeyEnv]) {
      provider.apiKey = process.env[provider.apiKeyEnv];
    }
  }

  return next;
}

function maskSecrets(value) {
  if (Array.isArray(value)) {
    return value.map(maskSecrets);
  }

  if (!isPlainObject(value)) {
    return value;
  }

  return Object.fromEntries(
    Object.entries(value).map(([key, child]) => {
      const secretKeys = new Set([
        "apikey",
        "password",
        "secret",
        "token",
        "accesstoken",
        "refreshtoken",
        "bearertoken",
      ]);

      if (secretKeys.has(key.toLowerCase())) {
        return [key, child ? "***" : ""];
      }

      return [key, maskSecrets(child)];
    }),
  );
}

export function loadConfig() {
  const localConfig = readJsonIfExists(localConfigPath);
  return applyEnvironmentOverrides(mergeDeep(defaultConfig, localConfig));
}

export function getPublicConfig() {
  return maskSecrets(loadConfig());
}

export function getConfigPath() {
  return localConfigPath;
}
