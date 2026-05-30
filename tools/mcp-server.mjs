import readline from "node:readline";
import { callTool, listTools } from "./registry.mjs";

const serverInfo = {
  name: "ftdh-demo-tools",
  version: "0.1.0",
};

function ok(id, result) {
  return { jsonrpc: "2.0", id, result };
}

function fail(id, error) {
  return {
    jsonrpc: "2.0",
    id,
    error: {
      code: -32000,
      message: error.message || String(error),
    },
  };
}

function write(message) {
  process.stdout.write(`${JSON.stringify(message)}\n`);
}

async function handle(message) {
  if (!message || typeof message !== "object") {
    return;
  }

  const { id, method, params } = message;

  if (id === undefined && method?.startsWith("notifications/")) {
    return;
  }

  try {
    if (method === "initialize") {
      write(ok(id, {
        protocolVersion: params?.protocolVersion || "2024-11-05",
        capabilities: { tools: {} },
        serverInfo,
      }));
      return;
    }

    if (method === "tools/list") {
      write(ok(id, { tools: listTools() }));
      return;
    }

    if (method === "tools/call") {
      const result = callTool(params?.name, params?.arguments || {});
      write(ok(id, {
        content: [
          {
            type: "text",
            text: JSON.stringify(result, null, 2),
          },
        ],
        isError: false,
      }));
      return;
    }

    write(fail(id, new Error(`Unsupported MCP method: ${method}`)));
  } catch (error) {
    write(fail(id, error));
  }
}

const rl = readline.createInterface({
  input: process.stdin,
  crlfDelay: Infinity,
});

rl.on("line", async (line) => {
  const trimmed = line.trim();
  if (!trimmed) {
    return;
  }

  try {
    await handle(JSON.parse(trimmed));
  } catch (error) {
    write(fail(null, error));
  }
});
