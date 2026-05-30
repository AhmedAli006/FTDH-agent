import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { callTool, listTools } from "../tools/registry.mjs";
import { callLlmMessage, getLlmConfigStatus } from "./llm-client.mjs";
import { loadConfig } from "../config/index.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const systemPromptPath = path.join(here, "prompts", "ftdh-system.md");

function nowStamp() {
  return new Date().toISOString().replaceAll(":", "-").replaceAll(".", "-");
}

function saveJson(filePath, data) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, `${JSON.stringify(data, null, 2)}\n`, "utf8");
  return filePath;
}

function compact(value, maxChars = 6000) {
  const text = JSON.stringify(value, null, 2);
  if (text.length <= maxChars) {
    return text;
  }

  return `${text.slice(0, maxChars)}\n...TRUNCATED...`;
}

function extractReferences(text) {
  const source = String(text || "");
  return {
    customerNo: source.match(/USR-[A-Z0-9-]+/i)?.[0]?.toUpperCase(),
    transactionRef: source.match(/TXN-[A-Z0-9-]+/i)?.[0]?.toUpperCase(),
    caseNo: source.match(/FTDH-[A-Z0-9-]+/i)?.[0]?.toUpperCase(),
    deviceFingerprint: source.match(/DEV-[A-Z0-9-]+/i)?.[0]?.toUpperCase(),
  };
}

function firstObjectValue(value) {
  if (!value || typeof value !== "object") return {};
  for (const [key, child] of Object.entries(value)) {
    if (key !== "tool" && child && typeof child === "object" && !Array.isArray(child)) {
      return child;
    }
  }
  return {};
}

function deleteEmptyValues(input) {
  for (const key of Object.keys(input)) {
    if (input[key] === null || input[key] === undefined || input[key] === "") {
      delete input[key];
    }
  }
}

function normalizeToolInput(toolCall, references) {
  const toolName = String(toolCall.tool || "");
  const input = {
    ...(toolCall.input || toolCall.arguments || firstObjectValue(toolCall)),
  };

  if (typeof input.customerId === "string" && /^USR-/i.test(input.customerId)) {
    input.customerNo = input.customerNo || input.customerId.toUpperCase();
    delete input.customerId;
  }

  if (typeof input.transactionId === "string" && /^TXN-/i.test(input.transactionId)) {
    input.transactionRef = input.transactionRef || input.transactionId.toUpperCase();
    delete input.transactionId;
  }

  if (typeof input.caseId === "string" && /^FTDH-/i.test(input.caseId)) {
    input.caseNo = input.caseNo || input.caseId.toUpperCase();
    delete input.caseId;
  }

  deleteEmptyValues(input);

  if (toolName.includes("user") && !input.customerNo && !input.customerId && !input.searchText && references.customerNo) {
    input.customerNo = references.customerNo;
  }

  if ((toolName.includes("transaction") || toolName.includes("ftdh") || toolName.includes("evidence")) && !input.transactionRef && !input.transactionId && references.transactionRef) {
    input.transactionRef = references.transactionRef;
  }

  if ((toolName.includes("case") || toolName.includes("ftdh") || toolName.includes("evidence")) && !input.caseNo && !input.caseId && references.caseNo) {
    input.caseNo = references.caseNo;
  }

  if (toolName === "get_transactions_by_device_fingerprint" && !input.deviceFingerprint && references.deviceFingerprint) {
    input.deviceFingerprint = references.deviceFingerprint;
  }

  deleteEmptyValues(input);

  return input;
}

function normalizeFinal(final) {
  if (!final || typeof final !== "object") {
    return {
      answer: "The LLM did not produce a final officer brief.",
      finding: "NEEDS REVIEW: The LLM did not produce a final officer brief.",
      riskLevel: "Unknown",
      keyFindings: [],
      actionsTaken: [],
      nextSteps: ["Retry the request or use a stronger OpenRouter model."],
      riskFlags: ["Agent final brief missing."],
      recommendedNextAction: "Retry the request or use a stronger OpenRouter model.",
      references: [],
    };
  }

  const riskText = [
    final.riskLevel,
    final.risk,
    final.finding,
    final.answer,
    final.summary,
    ...(Array.isArray(final.keyFindings) ? final.keyFindings : []),
    ...(Array.isArray(final.riskFlags) ? final.riskFlags : []),
  ].join(" ").toLowerCase();
  const inferredRisk = riskText.includes("critical")
    ? "Critical"
    : riskText.includes("high")
      ? "High"
      : riskText.includes("medium")
        ? "Medium"
        : riskText.includes("low")
          ? "Low"
          : "Unknown";

  const explicitRisk = final.riskLevel || final.risk;
  const normalizedRisk = explicitRisk && explicitRisk !== "Unknown" ? explicitRisk : inferredRisk;

  const answer = final.answer || final.summary || final.status || final.finding || "The LLM returned an incomplete officer brief.";
  const finding = final.finding || final.verdict || answer;
  const actionsTaken = Array.isArray(final.actionsTaken)
    ? final.actionsTaken
    : Array.isArray(final.actions_taken)
      ? final.actions_taken
      : [];
  const nextSteps = Array.isArray(final.nextSteps)
    ? final.nextSteps
    : Array.isArray(final.next_steps)
      ? final.next_steps
      : [];
  const riskFlags = Array.isArray(final.riskFlags)
    ? final.riskFlags
    : Array.isArray(final.risk_flags)
      ? final.risk_flags
      : [];

  return {
    answer,
    finding,
    riskLevel: normalizedRisk,
    keyFindings: Array.isArray(final.keyFindings) ? final.keyFindings : [],
    actionsTaken,
    nextSteps,
    riskFlags,
    recommendedNextAction: final.recommendedNextAction || final.next_step || final.nextStep || nextSteps[0] || "Review the saved run trace.",
    references: Array.isArray(final.references) ? final.references : [],
  };
}

function summarizeToolAction(observation) {
  const inputRef =
    observation.input?.transactionRef ||
    observation.input?.customerNo ||
    observation.input?.caseNo ||
    observation.input?.deviceFingerprint ||
    "current context";
  const effect = observation.status === "ok" ? "completed" : `failed: ${observation.error}`;
  return `${observation.tool} on ${inputRef} ${effect} in ${observation.durationMs}ms.`;
}

function parseJsonObject(text) {
  const raw = String(text || "").trim();

  try {
    return JSON.parse(raw);
  } catch {
    const start = raw.indexOf("{");
    const end = raw.lastIndexOf("}");
    if (start >= 0 && end > start) {
      return JSON.parse(raw.slice(start, end + 1));
    }
    throw new Error(`LLM did not return valid JSON: ${raw}`);
  }
}

function extractToolCalls(plan) {
  if (Array.isArray(plan?.toolCalls)) return plan.toolCalls;
  if (Array.isArray(plan?.tool_calls)) return plan.tool_calls;
  if (Array.isArray(plan?.tools)) return plan.tools;
  if (plan?.tool) return [plan];
  return [];
}

function makeRepairPrompt(errorMessage, raw, references) {
  return [
    "Your previous reply could not be executed by the FTDH agent.",
    `Problem: ${errorMessage}`,
    "",
    "Return exactly one JSON object using this schema:",
    '{"reason":"brief operational reason","toolCalls":[{"tool":"tool_name","input":{}}],"final":null}',
    "or:",
    '{"reason":"brief completion reason","toolCalls":[],"final":{"finding":"verdict","answer":"answer","riskLevel":"Low|Medium|High|Critical|Unknown","keyFindings":[],"actionsTaken":[],"nextSteps":[],"riskFlags":[],"recommendedNextAction":"next action","references":[]}}',
    "",
    "Detected references you may use:",
    JSON.stringify(references, null, 2),
    "",
    "Previous raw reply:",
    raw ? compact(raw, 1200) : "[empty]",
  ].join("\n");
}

function toolCatalogText() {
  return JSON.stringify(listTools(), null, 2);
}

function readonlyCatalog() {
  return new Map(listTools().map((tool) => [tool.name, Boolean(tool.readonly)]));
}

export class FtdhLlmAgent {
  constructor(options = {}) {
    this.config = loadConfig();
    this.runDir = path.resolve(options.runDir || this.config.agent.runDir || "agent_runs");
    this.maxSteps = Math.min(Number(options.maxSteps || this.config.llm.maxToolRounds || 15), 15);
    this.systemPrompt = fs.readFileSync(systemPromptPath, "utf8");
    this.trace = [];
  }

  async ask(userRequest, options = {}) {
    this.trace = [];
    const references = extractReferences(userRequest);
    const readonlyOnly = options.readonlyOnly === true || ["user-review", "transaction-review"].includes(options.mode);
    const toolReadonly = readonlyCatalog();

    const messages = [
      {
        role: "system",
        content: this.systemPrompt,
      },
      {
        role: "user",
        content: [
          `User request: ${userRequest}`,
          "",
          "Detected references from the user request:",
          JSON.stringify(references, null, 2),
          "",
          "Available tools:",
          toolCatalogText(),
          "",
          "Remember: respond with exactly one JSON object following the tool-use protocol.",
          options.autoApprove
            ? "The user enabled demo auto-approval for maker/checker steps."
            : "The user has not enabled demo auto-approval.",
          readonlyOnly
            ? "This is investigation/review mode. You may only call tools marked readonly:true."
            : "This run may call write tools only when the user explicitly requested the controlled workflow and auto-approval is available.",
        ].join("\n"),
      },
    ];

    let final = null;

    for (let step = 1; step <= this.maxSteps; step += 1) {
      let llmMessage = null;
      let raw = "";
      let plan = null;
      let toolCalls = [];

      for (let repairAttempt = 0; repairAttempt <= 2; repairAttempt += 1) {
        llmMessage = await callLlmMessage(messages);
        raw = llmMessage.content;

        try {
          plan = parseJsonObject(raw);
          toolCalls = extractToolCalls(plan);

          if (plan.final || toolCalls.length > 0) {
            break;
          }

          throw new Error("JSON had no toolCalls and no final answer.");
        } catch (error) {
          this.trace.push({
            step,
            type: "llm_repair_request",
            repairAttempt: repairAttempt + 1,
            error: error.message,
            raw,
            ...(llmMessage?.reasoningDetails ? { reasoningDetails: llmMessage.reasoningDetails } : {}),
            ...(llmMessage?.usage ? { usage: llmMessage.usage } : {}),
            createdAt: new Date().toISOString(),
          });

          if (repairAttempt === 2) {
            throw error;
          }

          messages.push({
            role: "assistant",
            content: raw || "{}",
            ...(llmMessage.reasoningDetails ? { reasoning_details: llmMessage.reasoningDetails } : {}),
          });
          messages.push({
            role: "user",
            content: makeRepairPrompt(error.message, raw, references),
          });
        }
      }

      this.trace.push({
        step,
        type: "llm_plan",
        plan,
        raw,
        ...(llmMessage.reasoningDetails ? { reasoningDetails: llmMessage.reasoningDetails } : {}),
        ...(llmMessage.usage ? { usage: llmMessage.usage } : {}),
        createdAt: new Date().toISOString(),
      });

      if (plan.final && toolCalls.length === 0) {
        final = normalizeFinal(plan.final);
        break;
      }

      if (!toolCalls.length) {
        throw new Error("LLM returned no tool calls and no final answer.");
      }

      const observations = [];
      for (const toolCall of toolCalls) {
        if (!toolCall.tool) {
          throw new Error("LLM tool call is missing tool name.");
        }

        const input = normalizeToolInput(toolCall, references);
        const startedAt = Date.now();

        if (readonlyOnly && !toolReadonly.get(toolCall.tool)) {
          const observation = {
            tool: toolCall.tool,
            input,
            status: "error",
            durationMs: Date.now() - startedAt,
            error: "Blocked by investigation mode: this tool is not readonly.",
          };
          observations.push(observation);
          this.trace.push({
            step,
            type: "tool_error",
            ...observation,
            createdAt: new Date().toISOString(),
          });
          continue;
        }

        try {
          const result = callTool(toolCall.tool, input);
          const observation = {
            tool: toolCall.tool,
            input,
            status: "ok",
            durationMs: Date.now() - startedAt,
            result,
          };
          observations.push(observation);
          this.trace.push({
            step,
            type: "tool_result",
            ...observation,
            resultPreview: compact(result),
            createdAt: new Date().toISOString(),
          });
        } catch (error) {
          const observation = {
            tool: toolCall.tool,
            input,
            status: "error",
            durationMs: Date.now() - startedAt,
            error: error.message,
          };
          observations.push(observation);
          this.trace.push({
            step,
            type: "tool_error",
            ...observation,
            createdAt: new Date().toISOString(),
          });
        }
      }

      messages.push({
        role: "assistant",
        content: raw,
        ...(llmMessage.reasoningDetails ? { reasoning_details: llmMessage.reasoningDetails } : {}),
      });
      messages.push({
        role: "user",
        content: [
          "Tool observations:",
          compact(observations),
          "",
          "Continue with more tool calls if needed, or return final JSON if you have enough evidence.",
        ].join("\n"),
      });
    }

    if (!final) {
      final = {
        answer: "The LLM agent reached the configured tool-round limit before producing a final answer.",
        finding: "NEEDS REVIEW: The LLM agent reached the configured tool-round limit before producing a final answer.",
        riskLevel: "Unknown",
        keyFindings: [],
        actionsTaken: [],
        nextSteps: ["Increase llm.maxToolRounds or narrow the request."],
        riskFlags: ["Agent reached tool-round limit."],
        recommendedNextAction: "Increase llm.maxToolRounds or narrow the request.",
        references: [],
      };
    }

    const observedActions = this.trace
      .filter((item) => item.type === "tool_result" || item.type === "tool_error")
      .map(summarizeToolAction);

    if (!final.actionsTaken?.length) {
      final.actionsTaken = observedActions;
    }

    if (!final.riskFlags?.length && final.riskLevel !== "Unknown") {
      final.riskFlags = [`Agent assessed overall risk as ${final.riskLevel}.`];
    }

    const run = {
      agent: "FtdhLlmAgent",
      llm: getLlmConfigStatus(),
      request: userRequest,
      createdAt: new Date().toISOString(),
      trace: this.trace,
      final,
    };

    const runFile = saveJson(path.join(this.runDir, `${nowStamp()}-llm_agent.json`), run);

    return {
      summary: final.answer,
      finding: final.finding,
      riskLevel: final.riskLevel,
      keyFindings: final.keyFindings || [],
      actionsTaken: final.actionsTaken || [],
      nextSteps: final.nextSteps || [],
      riskFlags: final.riskFlags || [],
      recommendedNextAction: final.recommendedNextAction,
      references: final.references || [],
      runFile,
    };
  }
}
