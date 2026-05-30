import { FtdhLlmAgent } from "./llm-agent.mjs";

function printHelp() {
  console.log(`FTDH LLM-driven automation agent

Usage:
  node agent/cli.mjs ask <natural language request>
  node agent/cli.mjs investigate-user <customerNo>
  node agent/cli.mjs investigate-transaction <transactionRef>
  node agent/cli.mjs workflow <transactionRef> [--auto-approve]
  node agent/cli.mjs investigate-device <deviceFingerprint>
  node agent/cli.mjs sla
  node agent/cli.mjs showcase
  node agent/cli.mjs export [outputDir]
  node agent/cli.mjs tools

Examples:
  node agent/cli.mjs ask show user USR-1001 with lien
  node agent/cli.mjs ask investigate TXN-OTP-008
  node agent/cli.mjs ask investigate device DEV-SHARED-MULE-01
  node agent/cli.mjs workflow TXN-PHISH-001 --auto-approve
`);
}

function hasFlag(name) {
  return process.argv.includes(name);
}

function printResult(result) {
  console.log(result.summary || JSON.stringify(result, null, 2));
  if (result.riskLevel) {
    console.log(`\nRisk level: ${result.riskLevel}`);
  }
  if (Array.isArray(result.keyFindings) && result.keyFindings.length) {
    console.log("\nKey findings:");
    for (const finding of result.keyFindings) {
      console.log(`- ${finding}`);
    }
  }
  if (result.recommendedNextAction) {
    console.log(`\nRecommended next action: ${result.recommendedNextAction}`);
  }
  if (Array.isArray(result.references) && result.references.length) {
    console.log(`\nReferences: ${result.references.join(", ")}`);
  }
  if (result.runFile) {
    console.log(`\nRun saved: ${result.runFile}`);
  }
}

const [command, ...args] = process.argv.slice(2);
const llmAgent = new FtdhLlmAgent();

async function askLlm(text) {
  return llmAgent.ask(text, {
    autoApprove: hasFlag("--auto-approve"),
  });
}

try {
  if (!command || command === "help" || command === "--help" || command === "-h") {
    printHelp();
    process.exit(0);
  }

  if (command === "tools") {
    printResult(await askLlm("List your available FTDH tools and explain when you would use each one."));
    process.exit(0);
  }

  if (command === "ask") {
    printResult(await askLlm(args.filter((arg) => !arg.startsWith("--")).join(" ")));
    process.exit(0);
  }

  if (command === "investigate-user") {
    printResult(await askLlm(`Investigate user ${args[0]} with full IBFT, lien, FTDH, OTP, device, SLA, escalation, and audit context.`));
    process.exit(0);
  }

  if (command === "investigate-transaction") {
    printResult(await askLlm(`Investigate transaction ${args[0]}, validate EFT fields, check FTDH/lien status, and recommend next action.`));
    process.exit(0);
  }

  if (command === "workflow") {
    const approvalText = hasFlag("--auto-approve")
      ? "Demo auto-approval is explicitly enabled for maker/checker steps."
      : "Do not auto-approve maker/checker steps.";
    printResult(await askLlm(`Run the FTDH workflow for transaction ${args[0]}. ${approvalText}`));
    process.exit(0);
  }

  if (command === "investigate-device") {
    printResult(await askLlm(`Investigate suspicious device fingerprint ${args[0]} and identify linked users, alerts, cases, and escalation recommendation.`));
    process.exit(0);
  }

  if (command === "sla") {
    printResult(await askLlm("Run SLA monitoring for complaint acknowledgement and summarize due-soon or breached escalations."));
    process.exit(0);
  }

  if (command === "showcase") {
    printResult(await askLlm("Show all handcrafted FTDH fraud showcase cases with scenario, risk, lien, recovery, and recommended demo talking points."));
    process.exit(0);
  }

  if (command === "export") {
    printResult(await askLlm(`Export curated demo views to ${args[0] || "tool_outputs"} and summarize the files created.`));
    process.exit(0);
  }

  throw new Error(`Unknown command: ${command}`);
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
