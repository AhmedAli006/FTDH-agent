import { callTool, listTools } from "./registry.mjs";

function printHelp() {
  console.log(`FTDH demo tools

Usage:
  node tools/cli.mjs list
  node tools/cli.mjs call <tool_name> '<json_args>'
  node tools/cli.mjs call <tool_name> key=value key=value

Examples:
  node tools/cli.mjs list
  node tools/cli.mjs call get_user_investigation_summary '{"customerNo":"USR-1001"}'
  node tools/cli.mjs call get_user_investigation_summary customerNo=USR-1001
  node tools/cli.mjs call get_user_ibft_transactions '{"customerNo":"USR-1001"}'
  node tools/cli.mjs call get_transactions_by_device_fingerprint '{"deviceFingerprint":"DEV-SHARED-MULE-01"}'
`);
}

function parseValue(value) {
  if (value === "true") return true;
  if (value === "false") return false;
  if (value === "null") return null;
  if (/^-?\d+(\.\d+)?$/.test(value)) return Number(value);
  return value;
}

function parseArgs(parts) {
  if (!parts.length) {
    return {};
  }

  if (parts.length === 1 && parts[0].trim().startsWith("{")) {
    try {
      return JSON.parse(parts[0]);
    } catch (error) {
      throw new Error(`Invalid JSON arguments: ${error.message}`);
    }
  }

  return Object.fromEntries(
    parts.map((part) => {
      const index = part.indexOf("=");
      if (index === -1) {
        throw new Error(`Expected key=value argument, received: ${part}`);
      }

      const key = part.slice(0, index);
      const value = part.slice(index + 1);
      return [key, parseValue(value)];
    }),
  );
}

const [command, toolName, ...rawArgs] = process.argv.slice(2);

try {
  if (!command || command === "help" || command === "--help" || command === "-h") {
    printHelp();
    process.exit(0);
  }

  if (command === "list") {
    console.log(JSON.stringify(listTools(), null, 2));
    process.exit(0);
  }

  if (command === "call") {
    if (!toolName) {
      throw new Error("tool_name is required.");
    }

    const result = callTool(toolName, parseArgs(rawArgs));
    console.log(JSON.stringify(result, null, 2));
    process.exit(0);
  }

  throw new Error(`Unknown command: ${command}`);
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
