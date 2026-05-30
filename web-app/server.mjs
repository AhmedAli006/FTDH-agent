import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { callTool } from "../tools/registry.mjs";
import { getLlmConfigStatus } from "../agent/llm-client.mjs";
import { FtdhLlmAgent } from "../agent/llm-agent.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..");
const port = Number(process.env.FTDH_WEB_API_PORT || 8791);

function json(res, status, payload) {
  const body = JSON.stringify(payload, null, 2);
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "access-control-allow-origin": "*",
    "access-control-allow-methods": "GET,POST,OPTIONS",
    "access-control-allow-headers": "content-type",
  });
  res.end(body);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let raw = "";
    req.on("data", (chunk) => {
      raw += chunk;
    });
    req.on("end", () => {
      if (!raw) {
        resolve({});
        return;
      }
      try {
        resolve(JSON.parse(raw));
      } catch (error) {
        reject(new Error(`Invalid JSON request body: ${error.message}`));
      }
    });
    req.on("error", reject);
  });
}

function groupBy(items, key) {
  return items.reduce((acc, item) => {
    const value = item[key] || "Unknown";
    acc[value] = (acc[value] || 0) + 1;
    return acc;
  }, {});
}

function sum(items, key) {
  return items.reduce((total, item) => total + Number(item[key] || 0), 0);
}

function buildOverview() {
  const showcaseCases = callTool("get_showcase_cases", {});
  const users = callTool("get_users", { limit: 250, fraudOnly: false });
  const llm = getLlmConfigStatus();

  const ftdhCases = showcaseCases.filter((item) => item.CaseNo);
  const highRisk = showcaseCases.filter((item) => Number(item.RiskScore || 0) >= 85);
  const critical = showcaseCases.filter((item) => item.Severity === "Critical");
  const partialOrFailedLien = ftdhCases.filter((item) =>
    ["PartialLienPlaced", "FailedFundsWithdrawn", "RejectedAccountClosedOrFrozen"].includes(item.LienStatus),
  );
  const usersWithFraud = users.filter((item) => Number(item.FraudAlertCount || 0) > 0);
  const usersWithFtdh = users.filter((item) => Number(item.FTDHCaseCount || 0) > 0);

  return {
    generatedAt: new Date().toISOString(),
    llm,
    metrics: {
      users: users.length,
      usersWithFraud: usersWithFraud.length,
      usersWithFtdh: usersWithFtdh.length,
      monitoredTransactions: showcaseCases.length,
      activeFtdhCases: ftdhCases.length,
      highRiskAlerts: highRisk.length,
      criticalAlerts: critical.length,
      disputedAmount: sum(ftdhCases, "Amount"),
      lienAmount: sum(ftdhCases, "LienAmount"),
      recoveredAmount: sum(ftdhCases, "RecoveredAmount"),
      remainingExposure: partialOrFailedLien.reduce(
        (total, item) => total + Math.max(0, Number(item.Amount || 0) - Number(item.LienAmount || 0)),
        0,
      ),
    },
    distributions: {
      severity: groupBy(showcaseCases, "Severity"),
      lienStatus: groupBy(ftdhCases, "LienStatus"),
      scenario: groupBy(showcaseCases, "ScenarioCode"),
    },
    queues: {
      users,
      fraudulentTransactions: showcaseCases
        .filter((item) =>
          item.Severity === "Critical" ||
          ["PartialLienPlaced", "FailedFundsWithdrawn", "RejectedAccountClosedOrFrozen"].includes(item.LienStatus),
        )
        .sort((a, b) => Number(b.RiskScore || 0) - Number(a.RiskScore || 0)),
      showcaseCases,
    },
    autonomousSignals: [
      `${usersWithFraud.length} user(s) have fraud-alerted IBFT activity in the demo dataset.`,
      partialOrFailedLien.length
        ? `${partialOrFailedLien.length} lien/recovery case(s) have remaining exposure.`
        : "No unresolved lien exposure in current showcase queue.",
      `${usersWithFtdh.length} user(s) already have mocked FTDH case history.`,
      llm.hasApiKey
        ? `LLM agent is configured for dashboard investigations and controlled workflows.`
        : "LLM key is missing; dashboard investigation tools still work without it.",
    ],
  };
}

function agentPrompt(body = {}) {
  const mode = body.mode || "user-review";
  const customerNo = body.customerNo || "";
  const transactionRef = body.transactionRef || "";
  const autoApproval = body.autoApprove
    ? "The officer explicitly enabled demo maker/checker auto-approval for this run."
    : "Do not approve maker/checker or submit controlled filing steps unless a tool can do so safely without approval.";

  if (mode === "workflow") {
    return [
      `Run the autonomous FTDH workflow for transaction ${transactionRef}.`,
      autoApproval,
      "Use tools to validate EFT fields, create/reuse the FTDH case, prepare evidence, perform approved maker/checker steps, submit mocked FTDHLogDispute, request/find lien, track mocked FTDHDisputeOnToList, then inspect the report.",
      "If the report shows an eligible downstream flagged-amount trail hop to another bank, use the downstream-bank FTDH handoff tool for the highest-value eligible hop.",
      "Return an officer-facing summary of exactly which actions you performed and what remains open.",
    ].join(" ");
  }

  if (mode === "transaction-review") {
    return [
      `Investigate transaction ${transactionRef} as an autonomous FTDH compliance agent.`,
      "Use tools to validate EFT fields, inspect the report, lien state, FTDH state, fraud reason, customer history, and flagged amount trail.",
      "Do not file or approve anything in this review mode.",
      "Return risk level, findings, next action, and references.",
    ].join(" ");
  }

  if (mode === "user-review") {
    return [
      `Investigate user ${customerNo} as an autonomous FTDH compliance agent.`,
      "Use tools to retrieve full IBFT, lien, FTDH, OTP, device, security-event, escalation, audit, and transaction context.",
      "Identify the highest-risk transaction, whether FTDH is already logged, whether lien/recovery is open, and whether downstream-bank action is needed.",
      "Do not file or approve anything in this review mode.",
      "Return risk level, findings, next action, and references.",
    ].join(" ");
  }

  return body.prompt || `Investigate ${customerNo || transactionRef || "the current FTDH queue"} with the FTDH LLM agent.`;
}

async function handle(req, res) {
  if (req.method === "OPTIONS") {
    json(res, 204, {});
    return;
  }

  const url = new URL(req.url, `http://${req.headers.host}`);

  try {
    if (req.method === "GET" && url.pathname === "/api/health") {
      json(res, 200, { ok: true, generatedAt: new Date().toISOString(), llm: getLlmConfigStatus() });
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/overview") {
      json(res, 200, buildOverview());
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/users") {
      json(res, 200, callTool("get_users", {
        limit: Number(url.searchParams.get("limit") || 250),
        searchText: url.searchParams.get("searchText") || "",
        fraudOnly: url.searchParams.get("fraudOnly") !== "false",
      }));
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/user") {
      const customerNo = url.searchParams.get("customerNo");
      json(res, 200, callTool("get_user_investigation_summary", { customerNo }));
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/device-network") {
      const deviceFingerprint = url.searchParams.get("deviceFingerprint") || "DEV-SHARED-MULE-01";
      json(res, 200, callTool("get_transactions_by_device_fingerprint", { deviceFingerprint }));
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/agent/run") {
      const body = await readBody(req);
      const mode = body.mode || "user-review";
      const allowedModes = new Set(["user-review", "transaction-review", "workflow"]);

      if (!allowedModes.has(mode)) {
        json(res, 400, { error: "mode must be user-review, transaction-review, or workflow" });
        return;
      }

      if (!body.customerNo && !body.transactionRef && !body.prompt) {
        json(res, 400, { error: "customerNo, transactionRef, or prompt is required" });
        return;
      }

      const agent = new FtdhLlmAgent({ runDir: path.join(root, "agent_runs") });
      const prompt = agentPrompt(body);
      const result = await agent.ask(prompt, {
        autoApprove: body.autoApprove === true,
        mode,
      });
      callTool("log_dashboard_agent_action", {
        mode,
        customerNo: body.customerNo || "",
        transactionRef: body.transactionRef || "",
        riskLevel: result.riskLevel || "",
        runFile: result.runFile || "",
      });
      json(res, 200, {
        mode,
        prompt,
        transactionRef: body.transactionRef || null,
        customerNo: body.customerNo || null,
        ...result,
      });
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/ftdh/report") {
      const transactionRef = url.searchParams.get("transactionRef");
      const caseNo = url.searchParams.get("caseNo");
      const transactionId = url.searchParams.get("transactionId");
      json(res, 200, callTool("get_ftdh_report", {
        transactionRef,
        caseNo,
        transactionId: transactionId ? Number(transactionId) : undefined,
      }));
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/ftdh/report") {
      const body = await readBody(req);
      if (!body.transactionRef && !body.transactionId) {
        json(res, 400, { error: "transactionRef or transactionId is required" });
        return;
      }
      json(res, 200, callTool("generate_ftdh_report", {
        transactionRef: body.transactionRef,
        transactionId: body.transactionId,
        autoApprove: body.autoApprove !== false,
        outputDir: body.outputDir || path.join(root, "tool_outputs"),
      }));
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/ftdh/bank-log") {
      const body = await readBody(req);
      if (!body.transactionRef && !body.transactionId && !body.caseNo) {
        json(res, 400, { error: "transactionRef, transactionId, or caseNo is required" });
        return;
      }
      json(res, 200, callTool("log_ftdh_for_beneficiary_bank", {
        transactionRef: body.transactionRef,
        transactionId: body.transactionId,
        caseNo: body.caseNo,
        autoApprove: body.autoApprove !== false,
        outputDir: body.outputDir || path.join(root, "tool_outputs"),
      }));
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/ftdh/trail-bank-log") {
      const body = await readBody(req);
      if (!body.transactionRef && !body.transactionId && !body.caseNo) {
        json(res, 400, { error: "transactionRef, transactionId, or caseNo is required" });
        return;
      }
      json(res, 200, callTool("log_ftdh_for_trail_bank", {
        transactionRef: body.transactionRef,
        transactionId: body.transactionId,
        caseNo: body.caseNo,
        trailEventId: body.trailEventId,
        hopNo: body.hopNo,
        autoApprove: body.autoApprove !== false,
        outputDir: body.outputDir || path.join(root, "tool_outputs"),
      }));
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/lien/request") {
      const body = await readBody(req);
      if (!body.transactionRef && !body.caseNo) {
        json(res, 400, { error: "transactionRef or caseNo is required" });
        return;
      }

      const currentReport = callTool("get_ftdh_report", {
        transactionRef: body.transactionRef,
        caseNo: body.caseNo,
      });
      const caseNo = body.caseNo || currentReport.caseNo;
      if (!caseNo) {
        json(res, 400, { error: "FTDH case is required before a lien can be requested. Log FTDH first." });
        return;
      }

      callTool("request_lien", {
        caseNo,
        requestedAmount: body.requestedAmount !== undefined
          ? Number(body.requestedAmount)
          : Number(currentReport.report?.transaction?.Amount || 0),
        agentName: body.agentName || "DashboardLienOfficer",
      });
      const updatedReport = callTool("get_ftdh_report", { caseNo });
      callTool("log_dashboard_action", {
        entityType: "FTDHCase",
        entityId: updatedReport.report?.case?.CaseId || 0,
        actionName: "DashboardRequestLien",
        actorType: "Analyst",
        actorName: body.actorName || "ComplianceOfficer",
        details: `Dashboard lien request for ${caseNo}`,
      });
      json(res, 200, updatedReport);
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/lien/decision") {
      const body = await readBody(req);
      if (!body.lienRequestId) {
        json(res, 400, { error: "lienRequestId is required" });
        return;
      }

      const decision = String(body.decision || "").toLowerCase();
      if (!["approve", "reject"].includes(decision)) {
        json(res, 400, { error: "decision must be approve or reject" });
        return;
      }

      const lienStatus = decision === "approve" ? "FullLienPlaced" : "RejectedAccountClosedOrFrozen";
      const packageResult = callTool("update_lien_status", {
        lienRequestId: Number(body.lienRequestId),
        lienStatus,
        lienAmount: decision === "approve" && body.lienAmount !== undefined ? Number(body.lienAmount) : undefined,
        failureReason: decision === "reject"
          ? body.failureReason || "Rejected by beneficiary bank from dashboard decision."
          : body.failureReason || "",
        agentName: body.agentName || "DashboardLienOfficer",
      });
      const updatedReport = callTool("get_ftdh_report", { caseNo: packageResult.case?.CaseNo });
      callTool("log_dashboard_action", {
        entityType: "LienRequest",
        entityId: Number(body.lienRequestId),
        actionName: decision === "approve" ? "DashboardApproveLien" : "DashboardRejectLien",
        actorType: "Analyst",
        actorName: body.actorName || "ComplianceOfficer",
        details: `${decision} lien request ${body.lienRequestId}`,
      });
      json(res, 200, updatedReport);
      return;
    }

    json(res, 404, { error: "Not found" });
  } catch (error) {
    json(res, 500, { error: error.message });
  }
}

http.createServer(handle).listen(port, "127.0.0.1", () => {
  console.log(`FTDH compliance monitor API running on http://127.0.0.1:${port}`);
});
