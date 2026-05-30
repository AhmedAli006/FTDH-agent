# FTDH Agentic AI Compliance Workstation Deep Dive

Generated: 2026-05-21  
Project path: `C:\Users\ahmed\Desktop\FTDH agent`

This document explains the project from zero. It covers what the system is, why each feature exists, how the banking concepts fit together, how the LLM agent works, what the dashboard buttons do, what the database contains, and how to demo the system.

Important: this is a synthetic proof of concept. It does not connect to live 1LINK, SBP, or production bank systems. All customers, transactions, disputes, liens, reports, API calls, and trails in this project are demo data.

---

## 1. What This Application Is

This project is a local demo of an agentic AI compliance automation system for a 1LINK Pakistan-style FTDH workflow.

In plain English:

> A compliance officer opens a dashboard, searches a customer, reviews suspicious IBFT transactions, lets an LLM agent investigate or file a mocked FTDH dispute, views lien/recovery state, traces where the disputed money moved, and generates an auditable report.

The project is meant to show how a bank could reduce manual work for fraud/compliance officers by combining:

- A compliance dashboard.
- A synthetic banking database.
- A tool registry.
- A mocked FTDH dispute workflow.
- Maker/checker approval simulation.
- Lien request and lien response handling.
- Fund-trail tracking.
- An LLM agent that chooses tools and produces an officer brief.
- MCP server support for external agent clients.

The design goal is not to build a chatbot. The design goal is a compliance workstation where AI appears as task buttons and structured investigation cards.

---

## 2. The Main User Story

A typical compliance officer flow looks like this:

1. Open the dashboard.
2. Search for a customer.
3. Click the customer.
4. See all accounts and transactions for that customer.
5. Identify suspicious or FTDH-related transactions.
6. Open a report for a suspicious transaction.
7. Review the transaction medium, banks, branches, devices, OTP events, risk score, and fraud reason.
8. If needed, click `Log FTDH` or `AI Log FTDH`.
9. The system validates EFT fields, creates or reuses a case, prepares evidence, handles maker/checker demo approval, logs a mocked FTDH dispute, requests lien, tracks status, and generates a report.
10. The officer reviews lien status.
11. If no lien exists, the officer can request lien from the `Lien Desk`.
12. If a lien request is open, the officer can approve or reject the lien response.
13. The officer reviews where the flagged money moved after the original transaction.
14. If funds moved to another bank or wallet, the officer can log a downstream FTDH handoff for that bank.
15. The system saves report JSON files and LLM trace files for audit/demo evidence.

---

## 3. Why This Is Agentic AI

This project is agentic because the LLM is not just generating text.

The LLM agent can:

- Read the system prompt.
- See the available tool catalog.
- Decide which tool to call next.
- Call tools through `tools/registry.mjs`.
- Observe results.
- Continue with more tools when needed.
- Stop with a structured final brief.
- Save a trace containing plans, tool calls, inputs, outputs, timings, and final answer.

The agent loop lives in:

```text
agent/llm-agent.mjs
```

The LLM provider client lives in:

```text
agent/llm-client.mjs
```

The system prompt lives in:

```text
agent/prompts/ftdh-system.md
```

The agent always uses the same tool layer as the dashboard and MCP server:

```text
tools/registry.mjs
```

That is important because actions do not happen magically inside the LLM. The LLM only decides what should be done. The tool layer performs the controlled action.

---

## 4. High-Level Architecture

```text
React/Vite dashboard
  -> web-app/server.mjs
    -> tools/registry.mjs
      -> tools/db.mjs
        -> SQL Server LocalDB FTDH_Demo

React/Vite dashboard
  -> POST /api/agent/run
    -> agent/llm-agent.mjs
      -> agent/llm-client.mjs
        -> configured LLM provider
      -> tools/registry.mjs
      -> SQL Server LocalDB
      -> agent_runs/*.json

MCP clients
  -> tools/mcp-server.mjs
    -> tools/registry.mjs
      -> SQL Server LocalDB
```

The rule from `AGENTS.md` is:

> Every action must go through `tools/registry.mjs`.

So the dashboard API server does not directly write SQL for business actions. It calls tools.

---

## 5. Folder-by-Folder Explanation

| Folder/File | Purpose |
| --- | --- |
| `AGENTS.md` | Rules for AI coding agents working on this project. |
| `PROJECT_CONTEXT.md` | Earlier project context summary. |
| `PROJECT_DEEP_DIVE.md` | This learning guide. |
| `package.json` | Root scripts for tools, agent, API, frontend, and build. |
| `agent/` | LLM agent loop, LLM provider client, CLI, and prompts. |
| `agent/prompts/ftdh-system.md` | Main instruction prompt used by the LLM agent. |
| `agent_runs/` | Auto-generated LLM traces. Do not edit manually. |
| `config/` | Database, LLM, and app configuration. |
| `database/` | SQL database creation, schema, procedures, seed data, demo queries. |
| `demo_data_exports/` | Logs/exports from database setup. |
| `tools/` | Tool registry, database wrapper, CLI, and MCP server. |
| `tool_outputs/` | Generated tool outputs and FTDH report JSON files. |
| `web-app/` | React dashboard and Node API server. |

---

## 6. How To Run It

From the root directory:

```powershell
cd "C:\Users\ahmed\Desktop\FTDH agent"
```

Start the API:

```powershell
npm.cmd run web:api
```

Start the frontend in another terminal:

```powershell
npm.cmd run web:dev
```

Open:

```text
http://127.0.0.1:5173
```

API runs at:

```text
http://127.0.0.1:8791
```

Build the frontend:

```powershell
npm.cmd run web:build
```

List tools:

```powershell
npm.cmd run tools:list
```

Run the MCP server:

```powershell
npm.cmd run tools:mcp
```

Run agent CLI:

```powershell
npm.cmd run agent -- ask "Investigate user USR-2001"
```

---

## 7. Configuration

Config files live in:

```text
config/
```

Important files:

| File | Meaning |
| --- | --- |
| `config/index.mjs` | Loads config, applies env overrides, masks secrets. |
| `config/config.example.json` | Safe example config. |
| `config/config.local.json` | Your local real settings. This should not be committed. |
| `config/README.md` | Config notes. |

Supported LLM providers:

- `openai`
- `openrouter`
- `azureOpenAI`
- `anthropic`
- `local`

OpenRouter example shape:

```json
{
  "llm": {
    "provider": "openrouter",
    "providers": {
      "openrouter": {
        "apiKey": "",
        "apiKeyEnv": "OPENROUTER_API_KEY",
        "baseUrl": "https://openrouter.ai/api/v1",
        "model": "openrouter/free",
        "appName": "FTDH Compliance Monitor",
        "siteUrl": "http://127.0.0.1:5173"
      }
    }
  }
}
```

Important API key rule:

- `apiKeyEnv` must be an environment variable name such as `OPENROUTER_API_KEY`.
- It must not be the actual API key value.
- If you want to put the key directly in local config for a quick demo, use `apiKey`.

Good:

```json
{
  "apiKey": "",
  "apiKeyEnv": "OPENROUTER_API_KEY"
}
```

Also accepted for local-only demos:

```json
{
  "apiKey": "your-local-demo-key",
  "apiKeyEnv": "OPENROUTER_API_KEY"
}
```

Bad:

```json
{
  "apiKey": "",
  "apiKeyEnv": "<actual-api-key-value-do-not-put-it-here>"
}
```

The config loader masks secrets before returning config to dashboard/tools.

---

## 8. Banking Concepts You Need To Know

### 8.1 Bank Customer

A customer is the person or business that owns an account.

In this project, customers are stored in:

```text
ftdh.Customers
```

Example fields:

- Customer number.
- Full name.
- Masked phone.
- Masked email.
- KYC risk level.
- Home city/country.
- Customer status.
- Last login.
- Normal login hours.

### 8.2 Account

An account is a bank account owned by a customer.

Stored in:

```text
ftdh.Accounts
```

Important concepts:

- Account number is masked for safety.
- IBAN identifies the account in banking format.
- Balance is total amount.
- Available balance is what can currently be used or liened.
- Dormant account means the account has had no activity for a long time.

### 8.3 Originator

The originator is the sender of the money.

Example:

> Ahmed sends PKR 100,000 from Bank A to Bilal in Bank B.

Ahmed is the originator.

### 8.4 Beneficiary

The beneficiary is the receiver of the money.

In the example above, Bilal is the beneficiary.

The beneficiary bank is important because lien and recovery actions usually require coordination with the bank holding the destination account.

### 8.5 IBFT

IBFT means Inter Bank Funds Transfer.

In this project, IBFT is the core transaction type being monitored.

The user asked for 1IBFT phishing and suspicious transfer scenarios. The system stores those transactions in:

```text
ftdh.Transactions
```

Important transaction fields:

- `TransactionRef`
- `TransactionType`
- `Direction`
- `Channel`
- `TransactionMedium`
- `InstrumentType`
- `EntryMode`
- `TerminalId`
- `Stan`
- `Rrn`
- `SwitchName`
- `Amount`
- `TransactionAt`
- `Status`
- Originator bank/branch.
- Beneficiary bank/branch.
- Device/session.
- Fraud flags.

### 8.6 1LINK

1LINK is the payment switch context this demo is inspired by. In this project, 1LINK is not live. It is represented synthetically through fields such as:

- `SwitchName`
- `RRN`
- `STAN`
- IBFT transaction records.
- Mocked dispute logging.

Do not say the project is connected to live 1LINK.

### 8.7 EFT

EFT means Electronic Funds Transfer.

The project validates important EFT fields before filing a dispute. This is shown through:

```text
validate_eft_transaction
ftdh.EftValidationResults
```

Examples of fields that matter in a payment/dispute record:

- Transaction reference.
- Amount.
- Currency.
- Date/time.
- Originator account.
- Beneficiary account.
- Bank and branch routing details.
- RRN.
- STAN.
- Channel/medium.

### 8.8 RRN

RRN means Retrieval Reference Number.

It is a reference used in payment/switching contexts to identify or trace a transaction.

In the dashboard, RRN is shown in transaction rows and report details.

### 8.9 STAN

STAN means System Trace Audit Number.

It is another transaction trace identifier, often used with card/switch/payment systems.

The combination of transaction ref, RRN, STAN, time, bank, branch, amount, and channel helps build evidence.

### 8.10 OTP

OTP means One-Time Password.

Fraud signals can include:

- Multiple failed OTP attempts.
- A successful transfer immediately after OTP failures.
- OTP from an unusual IP/device/session.

Stored in:

```text
ftdh.OtpEvents
```

### 8.11 Device Fingerprint

A device fingerprint identifies a phone/browser/device used for login or transaction activity.

Fraud signal:

> The same device is used across many unrelated customers.

This may indicate mule-account operations, stolen credentials, or organized fraud.

Stored in:

```text
ftdh.Devices
ftdh.UserDeviceSessions
```

Tool:

```text
get_transactions_by_device_fingerprint
```

### 8.12 IP and Location Risk

The system stores synthetic IP/location fields in sessions.

Fraud signals include:

- Login from unusual city/country.
- VPN/proxy usage.
- New device.
- New beneficiary.
- Late-night activity.

### 8.13 Phishing

Phishing is when a fraudster tricks a customer into giving credentials, OTP, or account access.

In the demo:

- Customer may have OTP failures.
- New beneficiary is added.
- Funds move quickly.
- Transaction is flagged.
- FTDH case is created.
- Lien and recovery are attempted.

### 8.14 Account Takeover

Account takeover means the fraudster gains access to the customer’s account.

Signals:

- Login from unusual device/IP.
- Password/security changes.
- Transfers to new beneficiary.
- High value or rapid transfers.

### 8.15 Smurfing or Structuring

Smurfing means splitting one large amount into many smaller transfers to avoid thresholds or limits.

In the demo:

- Multiple small transfers are made.
- Each may appear under a limit.
- Together they form suspicious behavior.

### 8.16 Dormant Account Suddenly Active

A dormant account suddenly becoming active can be suspicious, especially if it sends money to a new beneficiary.

This is represented by fields such as:

- `IsDormantAccountActivity`
- customer dormant date.
- account last activity.

### 8.17 Mule Account

A mule account is an account used to receive and move fraudulent funds.

Signals:

- Same device across multiple customers.
- Many incoming transfers.
- Rapid outgoing transfers.
- Cash-out or onward wallet/bank movement.

### 8.18 FTDH

In this project, FTDH means Fraud and Transaction Dispute Handling.

The demo workflow:

1. Detect suspicious transaction.
2. Create FTDH case.
3. Prepare evidence.
4. Maker approves.
5. Checker approves.
6. Submit mocked `FTDHLogDispute`.
7. Request lien.
8. Track mocked `FTDHDisputeOnToList`.
9. Record lien/recovery/refund outcome.

Stored in:

```text
ftdh.FTDHCases
ftdh.FTDHApiCalls
```

### 8.19 Mocked FTDHLogDispute

`FTDHLogDispute` is represented as a mocked API operation.

It does not call a real network service. It inserts a simulated API record into:

```text
ftdh.FTDHApiCalls
```

### 8.20 Mocked FTDHDisputeOnToList

`FTDHDisputeOnToList` is represented as a mocked status tracking operation.

It simulates checking dispute status after logging.

### 8.21 Lien

A lien is a hold placed on funds.

In fraud operations:

> If stolen money has reached the beneficiary account, the bank may try to freeze or hold those funds so they cannot be withdrawn.

Stored in:

```text
ftdh.LienRequests
```

Lien statuses in this project:

| Status | Meaning |
| --- | --- |
| `Requested` | Lien has been requested from beneficiary bank. |
| `Pending` | Waiting for bank response. |
| `FullLienPlaced` | Full disputed amount was held. |
| `PartialLienPlaced` | Only part of the disputed amount was available/held. |
| `FailedFundsWithdrawn` | Funds were already withdrawn, so lien failed. |
| `RejectedAccountClosedOrFrozen` | Beneficiary account state prevents lien. |
| `ReleasedFalsePositive` | Lien was released after false-positive review. |

### 8.22 Lien Desk

The dashboard now has a report-page section called:

```text
Lien Desk
```

It lets the officer:

- View lien requests.
- Request lien if none exists.
- Approve lien.
- Reject lien.

Button behavior:

| Button | What it does |
| --- | --- |
| `Request Lien` | Calls `POST /api/lien/request`, which uses `request_lien`. |
| `Approve Lien` | Calls `POST /api/lien/decision` with `approve`, mapped to `FullLienPlaced`. |
| `Reject Lien` | Calls `POST /api/lien/decision` with `reject`, mapped to `RejectedAccountClosedOrFrozen`. |

### 8.23 Maker/Checker

Maker/checker is a dual-control process.

Concept:

- Maker prepares or approves an action first.
- Checker independently verifies and approves/rejects.

This is common in banking because risky actions should not depend on one person.

Stored in:

```text
ftdh.MakerCheckerApprovals
```

The report page shows:

- Maker.
- Checker.
- Submitted by.
- SLA deadline.
- Evidence bundle.

### 8.24 SLA

SLA means Service Level Agreement.

In this demo, SLA covers time-sensitive obligations such as complaint acknowledgement and escalation.

Stored in:

```text
ftdh.SlaEvents
```

Tool:

```text
check_sla_escalations
```

### 8.25 Evidence Bundle

Evidence bundle means a collection of transaction/customer/context records prepared for dispute review.

Stored in:

```text
ftdh.EvidenceBundles
ftdh.EvidenceItems
```

The evidence bundle is part of the FTDH filing story.

### 8.26 Fund Trail

Fund trail means:

> Where the disputed money went after the original transaction.

This is different from the user’s full transaction history.

Stored in:

```text
ftdh.FundTrailEvents
```

The report shows this as a hop/node layout, not a table.

Example:

```text
Originator -> Beneficiary Account -> Wallet -> ATM Cash-out
```

If a hop moved funds to another bank or wallet, the system can log a downstream FTDH handoff.

---

## 9. Dashboard Screens and Features

Main frontend file:

```text
web-app/src/main.jsx
```

Main styling file:

```text
web-app/src/styles.css
```

API server:

```text
web-app/server.mjs
```

### 9.1 Header

Shows:

- App name.
- Tool connection status.
- LLM agent status.
- Refresh button.

### 9.2 Overview Metrics

Shows high-level numbers:

- Users loaded.
- Users with fraud.
- FTDH users.
- Lien amount.
- Recovered amount.
- Remaining exposure.

### 9.3 Charts

Charts show:

- Risk severity distribution.
- Lien status distribution.
- Scenario mix.

### 9.4 User List

The left side shows customers.

Features:

- Search by user/name/phone.
- Fraud-only filter.
- Status/risk pills.
- FTDH count.
- Exposure marker.

### 9.5 Selected User View

After clicking a user, the dashboard shows:

- Name.
- Customer number.
- City/country.
- KYC risk.
- Customer status.
- Last login.
- Account cards.
- Transaction table.

### 9.6 AI Investigate

Button:

```text
AI Investigate
```

Purpose:

> Run the LLM agent in user-review mode for the selected user.

It should not file a dispute. It investigates and returns a structured brief.

It calls:

```text
POST /api/agent/run
```

Mode:

```text
user-review
```

### 9.7 Transaction Table

Each row shows:

- Transaction reference.
- Date/time.
- Medium/channel.
- Entry mode.
- Beneficiary.
- Route from origin bank/branch to beneficiary bank/branch.
- RRN/STAN.
- Amount.
- Risk score out of 100.
- Time since transaction.
- FTDH/lien status.
- Actions.

Actions:

| Button | Meaning |
| --- | --- |
| `Report` | Opens report page for this transaction. |
| `Log FTDH` | Runs direct non-LLM report generation workflow. |
| `AI Log FTDH` | Runs the LLM agent workflow for this transaction. |

### 9.8 AI Log FTDH

Button:

```text
AI Log FTDH
```

Purpose:

> Let the LLM agent run the autonomous mocked FTDH filing workflow for the selected suspicious transaction.

It calls:

```text
POST /api/agent/run
```

Mode:

```text
workflow
```

The API passes:

```json
{
  "autoApprove": true
}
```

That allows the demo workflow to perform maker/checker actions in controlled demo mode.

### 9.9 Agent Result Panel

After an LLM run, the UI displays:

- Risk level.
- Mode.
- `FINDING`
- `ACTIONS TAKEN`
- `NEXT STEPS`
- `RISK FLAGS`
- References.
- Trace file path.

This mirrors the required format in `AGENTS.md`.

### 9.10 Report Page

The report page is the main investigation workspace for one transaction.

It shows:

- User/account.
- Transaction medium.
- Originating bank and branch.
- Beneficiary bank and branch.
- Beneficiary bank FTDH section.
- Maker/checker/SLA.
- Fund trail.
- Transaction trail.
- FTDH operations.
- Lien Desk.
- Other flagged transactions for the same user.

### 9.11 Beneficiary Bank FTDH

This section answers:

> Does this transaction need a mocked FTDH handoff to the beneficiary bank?

Buttons:

| Button | Meaning |
| --- | --- |
| `View Report` | Reloads report for the transaction. |
| `Log FTDH For {Bank}` | Logs mocked FTDH handoff for the beneficiary bank if eligible. |

### 9.12 Maker / Checker / SLA

This section shows:

- Maker decision.
- Checker decision.
- Who submitted mocked FTDH.
- SLA deadline.
- Evidence bundle status.

### 9.13 Flagged Amount Trail

This section shows where the money went.

It shows:

- Flagged amount.
- Amount initially located.
- Amount moved onward.
- Trail hops.

Each hop shows:

- Hop number.
- Amount.
- Status.
- From bank/branch.
- To bank/branch or cash-out destination.
- Event date/time.
- Channel.
- Notes.
- Whether another bank FTDH can be logged.

### 9.14 Lien Desk

This is the lien management panel.

It shows:

- Number of lien requests.
- Case number.
- `Request Lien` button when no lien exists.
- Each lien request.
- Requested amount.
- Lien amount.
- Requested/responded timestamps.
- Failure reason.
- `Approve Lien`
- `Reject Lien`

Backend endpoints:

```text
POST /api/lien/request
POST /api/lien/decision
```

Tool calls:

```text
request_lien
update_lien_status
log_dashboard_action
```

### 9.15 Other Flagged Transactions

The report page also shows other flagged or FTDH-related transactions for the same user.

This is useful because fraud rarely happens as a single isolated event.

Important difference:

- Other flagged transactions = the customer’s other suspicious transactions.
- Fund trail = where this transaction’s money moved after it landed.

---

## 10. Backend API

API file:

```text
web-app/server.mjs
```

Current endpoints:

| Method | Endpoint | Purpose |
| --- | --- | --- |
| `GET` | `/api/health` | Health check and LLM status. |
| `GET` | `/api/overview` | Dashboard metrics/charts/queues. |
| `GET` | `/api/users` | Search/list users. |
| `GET` | `/api/user` | Full user investigation summary. |
| `GET` | `/api/device-network` | Device fingerprint network. |
| `POST` | `/api/agent/run` | Run LLM agent. |
| `GET` | `/api/ftdh/report` | Read report for transaction/case. |
| `POST` | `/api/ftdh/report` | Generate mocked FTDH report/workflow directly. |
| `POST` | `/api/ftdh/bank-log` | Log mocked FTDH for beneficiary bank. |
| `POST` | `/api/ftdh/trail-bank-log` | Log mocked FTDH for downstream fund-trail bank. |
| `POST` | `/api/lien/request` | Request lien from report page. |
| `POST` | `/api/lien/decision` | Approve/reject lien from report page. |

### 10.1 `/api/agent/run`

This is the LLM entrypoint.

Request examples:

```json
{
  "mode": "user-review",
  "customerNo": "USR-2001"
}
```

```json
{
  "mode": "workflow",
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "autoApprove": true
}
```

Allowed modes:

| Mode | Meaning |
| --- | --- |
| `user-review` | Read-only user investigation. |
| `transaction-review` | Read-only transaction investigation. |
| `workflow` | Controlled write workflow for FTDH filing. |

The dashboard currently exposes `user-review` via `AI Investigate` and `workflow` via `AI Log FTDH`.

### 10.2 `/api/lien/request`

Request:

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "requestedAmount": 250000
}
```

It:

1. Gets current report context.
2. Checks that an FTDH case exists.
3. Calls `request_lien`.
4. Reloads report.
5. Logs dashboard action to `ftdh.AuditLog`.

### 10.3 `/api/lien/decision`

Approve:

```json
{
  "lienRequestId": 12,
  "decision": "approve",
  "lienAmount": 250000
}
```

Reject:

```json
{
  "lienRequestId": 12,
  "decision": "reject"
}
```

Mappings:

| UI Decision | Stored Lien Status |
| --- | --- |
| `approve` | `FullLienPlaced` |
| `reject` | `RejectedAccountClosedOrFrozen` |

It logs an audit row through `log_dashboard_action`.

---

## 11. Tool Registry

Tool file:

```text
tools/registry.mjs
```

Tools are the controlled actions the dashboard, agent, CLI, and MCP server can call.

### 11.1 Read-Only Tools

Read-only tools fetch context and should not change the database.

| Tool | Purpose |
| --- | --- |
| `get_users` | List users with fraud/FTDH/lien summaries. |
| `get_showcase_cases` | Return curated demo transactions. |
| `get_user_investigation_summary` | 360-degree user view. |
| `get_user_ibft_transactions` | User transaction history. |
| `get_user_lien_history` | User lien/recovery/refund history. |
| `get_transactions_by_device_fingerprint` | Device-network investigation. |
| `get_ftdh_report` | Read-only report view. |
| `get_tool_runtime_config` | Masked DB runtime config. |
| `get_app_config` | Masked app config. |
| `get_llm_config_status` | LLM provider/model/key status. |

### 11.2 Write/Action Tools

Write/action tools change state and should insert audit records where needed.

| Tool | Purpose |
| --- | --- |
| `validate_eft_transaction` | Persist EFT field validation results. |
| `detect_suspicious_transactions` | Run fraud triage procedure. |
| `create_ftdh_case` | Create/reuse FTDH case. |
| `prepare_evidence_bundle` | Prepare evidence bundle. |
| `record_maker_checker_decision` | Record maker/checker approval or rejection. |
| `submit_mock_ftdh_log_dispute` | Submit mocked FTDHLogDispute. |
| `request_lien` | Request lien from beneficiary bank. |
| `update_lien_status` | Update lien outcome. |
| `track_ftdh_dispute_status` | Track mocked FTDHDisputeOnToList. |
| `generate_ftdh_report` | Run full direct FTDH workflow and save report. |
| `log_ftdh_for_beneficiary_bank` | Log mocked FTDH for beneficiary bank. |
| `log_ftdh_for_trail_bank` | Log mocked FTDH for downstream fund-trail hop. |
| `check_sla_escalations` | Run SLA checks/escalations. |
| `export_demo_views` | Export curated demo JSON. |
| `log_dashboard_agent_action` | Audit dashboard LLM agent run. |
| `log_dashboard_action` | Audit dashboard officer action. |

---

## 12. LLM Agent Mechanics

### 12.1 Prompt Contract

The system prompt requires the LLM to return JSON, not markdown.

For tool calls:

```json
{
  "reason": "Brief operational reason.",
  "toolCalls": [
    {
      "tool": "get_user_investigation_summary",
      "input": { "customerNo": "USR-2001" }
    }
  ],
  "final": null
}
```

For final answer:

```json
{
  "reason": "Brief reason the investigation is complete.",
  "toolCalls": [],
  "final": {
    "finding": "SUSPICIOUS because ...",
    "answer": "Concise officer-facing answer.",
    "riskLevel": "High",
    "keyFindings": [],
    "actionsTaken": [],
    "nextSteps": [],
    "riskFlags": [],
    "recommendedNextAction": "Review lien exposure.",
    "references": []
  }
}
```

### 12.2 Final Brief Format

The dashboard renders agent output as:

```text
FINDING
ACTIONS TAKEN
NEXT STEPS
RISK FLAGS
```

This format is required by `AGENTS.md`.

### 12.3 Review Mode vs Workflow Mode

Review modes are read-only:

- `user-review`
- `transaction-review`

Workflow mode can write when explicit auto-approval is enabled:

- `workflow`

This prevents the LLM from silently filing disputes in investigation mode.

### 12.4 Agent Trace Files

Saved in:

```text
agent_runs/
```

Each trace contains:

- Request.
- LLM config status.
- Plans.
- Tool calls.
- Tool inputs.
- Tool output previews.
- Duration.
- Errors.
- Final brief.

Trace files prove that the agent did tool-based work rather than just answering from imagination.

---

## 13. Database

Database:

```text
FTDH_Demo
```

LocalDB instance:

```text
(localdb)\FTDHDemoDB
```

Schema prefix:

```text
ftdh.
```

### 13.1 SQL Files

| File | Purpose |
| --- | --- |
| `database/00_create_database.sql` | Creates/freshens the database. |
| `database/01_schema.sql` | Tables, constraints, indexes. |
| `database/02_stored_procedures.sql` | Stored procedures for fraud, FTDH, lien, SLA, reporting. |
| `database/03_seed_large_demo_data.sql` | Large synthetic base data. |
| `database/04_demo_queries.sql` | Useful manual demo queries. |
| `database/05_enhance_realistic_poc_data.sql` | Realism upgrade for names, banks, branches, channels, trails. |
| `database/06_poc_showcase_data.sql` | Presentation-ready showcase data. |

### 13.2 Tables

| Table | Meaning |
| --- | --- |
| `ftdh.Banks` | Synthetic bank master data. |
| `ftdh.Branches` | Synthetic branch/routing data. |
| `ftdh.FraudRules` | Fraud detection rules. |
| `ftdh.Customers` | Customer profile data. |
| `ftdh.Devices` | Devices used by customers. |
| `ftdh.Accounts` | Bank accounts. |
| `ftdh.Beneficiaries` | Saved/known beneficiaries. |
| `ftdh.UserDeviceSessions` | Login/session/device/IP/geo records. |
| `ftdh.CustomerSecurityEvents` | Password/device/security events. |
| `ftdh.Transactions` | IBFT and related transactions. |
| `ftdh.OtpEvents` | OTP attempts and outcomes. |
| `ftdh.FraudAlerts` | Fraud alerts and risk score. |
| `ftdh.FraudAlertReasons` | Reasons attached to alerts. |
| `ftdh.Complaints` | Complaint records and acknowledgement timing. |
| `ftdh.FTDHCases` | Main FTDH dispute case. |
| `ftdh.EvidenceBundles` | Evidence bundle summary. |
| `ftdh.EvidenceItems` | Individual evidence records. |
| `ftdh.MakerCheckerApprovals` | Maker/checker decisions. |
| `ftdh.FTDHApiCalls` | Mocked FTDH API calls and responses. |
| `ftdh.LienRequests` | Lien requests and outcomes. |
| `ftdh.FundTrailEvents` | Movement of flagged funds after transaction. |
| `ftdh.RecoveryRefunds` | Recovery/refund records. |
| `ftdh.ComplianceEscalations` | Supervisor/compliance/legal escalation. |
| `ftdh.SlaEvents` | SLA due/completed/escalated records. |
| `ftdh.EftValidationResults` | EFT validation results. |
| `ftdh.AuditLog` | Append-only audit trail. |

### 13.3 Important Database Rule

Never update or delete audit log rows.

```text
ftdh.AuditLog is append-only.
```

New write actions should insert audit rows.

---

## 14. FTDH Workflow Step by Step

### Step 1: Suspicious Transaction Exists

A transaction may be flagged because of:

- New beneficiary.
- Large amount.
- Late night.
- Failed OTP then success.
- Unusual device/IP/location.
- Dormant account sudden activity.
- Same device across accounts.
- Structured transfers.

Stored in:

```text
ftdh.Transactions
ftdh.FraudAlerts
```

### Step 2: EFT Validation

Tool:

```text
validate_eft_transaction
```

It checks if required transaction fields exist and persists results in:

```text
ftdh.EftValidationResults
```

### Step 3: Create FTDH Case

Tool:

```text
create_ftdh_case
```

Stored in:

```text
ftdh.FTDHCases
```

### Step 4: Prepare Evidence Bundle

Tool:

```text
prepare_evidence_bundle
```

Stored in:

```text
ftdh.EvidenceBundles
ftdh.EvidenceItems
```

### Step 5: Maker/Checker

Tool:

```text
record_maker_checker_decision
```

Stored in:

```text
ftdh.MakerCheckerApprovals
```

### Step 6: Submit Mocked FTDHLogDispute

Tool:

```text
submit_mock_ftdh_log_dispute
```

Stored in:

```text
ftdh.FTDHApiCalls
```

### Step 7: Request Lien

Tool:

```text
request_lien
```

Stored in:

```text
ftdh.LienRequests
```

### Step 8: Update Lien Outcome

Tool:

```text
update_lien_status
```

Possible outcomes:

- Full lien.
- Partial lien.
- Failed due withdrawal.
- Rejected due closed/frozen beneficiary account.
- Released false positive.

### Step 9: Track Mocked FTDH Status

Tool:

```text
track_ftdh_dispute_status
```

Mocked operation:

```text
FTDHDisputeOnToList
```

### Step 10: Generate Report

Tool:

```text
generate_ftdh_report
```

Reports are saved in:

```text
tool_outputs/ftdh_reports/
```

### Step 11: Trace Flagged Amount

Tool/report function reads:

```text
ftdh.FundTrailEvents
```

This tells the officer where the disputed funds went.

### Step 12: Downstream Bank Handoff

If funds moved onward to another bank or wallet:

```text
log_ftdh_for_trail_bank
```

This creates a mocked FTDH handoff for the downstream bank.

---

## 15. Demo Scenarios

The demo data covers:

- 1IBFT phishing.
- Account takeover.
- Multiple small transfers to avoid limits.
- Unusual device/IP/location.
- Same device used across many accounts.
- Dormant account suddenly active.
- Late-night high-value transaction.
- Failed OTP attempts followed by successful transfer.
- Full lien placed.
- Partial lien.
- Lien failed because funds withdrawn.
- Lien rejected because beneficiary account closed/frozen.
- Lien released after false positive.
- Recovered funds refunded to originator.
- Compliance/legal escalation.
- Complaint acknowledgement within 48 hours.
- Escalation to supervisor/compliance.
- EFT regulatory field validation.
- Fund-trail downstream bank handoff.

---

## 16. Showcase Users

| User | Scenario |
| --- | --- |
| `USR-1001` | 1IBFT phishing, full lien, recovery, refund. |
| `USR-1002` | Account takeover, partial lien, supervisor escalation. |
| `USR-1003` | Multiple small transfers, lien failed because funds withdrawn. |
| `USR-1004` | Unusual device/IP/location, lien rejected due frozen/closed beneficiary. |
| `USR-1005` | Shared suspicious device across many accounts, legal escalation. |
| `USR-1006` | Dormant account activation, lien released false positive. |
| `USR-1007` | Late-night high-value transfer, breached SLA. |
| `USR-1008` | Failed OTP attempts followed by successful transfer. |
| `USR-2001` | Presentation-ready demo user. |

Recommended demo user:

```text
USR-2001
```

Important showcase transactions:

| Transaction | Demo Use |
| --- | --- |
| `TXN-SHOW-OPEN-FTDH` | Suspicious transaction not fully handled yet. Good for `AI Log FTDH`. |
| `TXN-SHOW-TRAIL-001` | Shows downstream fund trail. |
| `TXN-SHOW-ATM-CASHOUT` | Shows lien failed because funds withdrawn. |
| `TXN-SHOW-CLOSED-BENEF` | Shows lien rejected because beneficiary account is frozen/closed. |

---

## 17. Recommended Presentation Script

Use this if you need to explain the project to someone.

### Opening

> This is a synthetic agentic AI compliance workstation for FTDH-style dispute handling. The officer does not chat with the AI. Instead, they work in a dashboard and invoke AI for investigation and controlled workflow actions.

### Show User Search

Search:

```text
USR-2001
```

Explain:

> The system loads the customer, account, and all IBFT transaction context. Risk score and lien urgency are visible directly on transaction rows.

### Show AI Investigate

Click:

```text
AI Investigate
```

Explain:

> This calls the LLM agent in read-only mode. The agent chooses tools, reviews user IBFT/lien/FTDH/device/OTP context, and returns a structured compliance brief.

### Show Suspicious Transaction

Open:

```text
TXN-SHOW-OPEN-FTDH
```

Explain:

> This report shows the user, transaction medium, branch routing, beneficiary bank, EFT validation, FTDH state, maker/checker state, lien state, and fund trail.

### Show AI Log FTDH

Click:

```text
AI Log FTDH
```

Explain:

> This is the agentic workflow. The LLM decides tool calls. The tools validate EFT fields, create/reuse a case, prepare evidence, handle demo maker/checker, submit mocked FTDHLogDispute, request lien, track status, and refresh the report.

### Show Lien Desk

Explain:

> The Lien Desk shows whether a lien was requested and what the beneficiary bank response was. Officers can request lien, approve lien when funds are held, or reject lien when the beneficiary bank cannot place it.

### Show Fund Trail

Explain:

> The fund trail shows what happened to the disputed amount after it reached the beneficiary. If it moved to another bank or wallet, the system can log a downstream FTDH handoff.

### Show Auditability

Open:

```text
agent_runs/
tool_outputs/ftdh_reports/
```

Explain:

> Every agent run and generated report is saved. The trace shows LLM plans, tool calls, inputs, observations, and the final brief.

---

## 18. What Each Important Button Does

| Button | Location | What it does |
| --- | --- | --- |
| `Refresh` | Header | Reloads dashboard data. |
| `AI Investigate` | Selected user profile | Runs LLM user investigation in read-only mode. |
| `Report` | Transaction row | Opens report page for that transaction. |
| `Log FTDH` | Transaction row | Runs direct mocked FTDH report/workflow without asking the LLM to decide tools. |
| `AI Log FTDH` | Transaction row/report page | Runs LLM-controlled workflow mode for FTDH filing. |
| `Log FTDH For {Bank}` | Beneficiary Bank FTDH section | Logs mocked FTDH for beneficiary bank if eligible. |
| `Log {Bank}` | Fund trail hop | Logs mocked FTDH for downstream bank/wallet hop. |
| `Request Lien` | Lien Desk | Creates lien request for the case. |
| `Approve Lien` | Lien Desk | Marks lien as fully placed. |
| `Reject Lien` | Lien Desk | Marks lien rejected due beneficiary account closed/frozen. |

---

## 19. Difference Between Similar Concepts

### Report vs Agent Trace

Report:

- Officer-facing transaction/case package.
- Saved in `tool_outputs/ftdh_reports/`.
- Contains user, transaction, FTDH, lien, trail, and evidence context.

Agent trace:

- Technical proof of LLM agent behavior.
- Saved in `agent_runs/`.
- Contains plans, tool calls, observations, and final brief.

### User Transactions vs Fund Trail

User transactions:

- All transactions linked to the user.
- Used to understand behavior/history.

Fund trail:

- Where one disputed amount moved after the suspicious transaction.
- Used for recovery and downstream handoff.

### Beneficiary Bank FTDH vs Trail Bank FTDH

Beneficiary Bank FTDH:

- FTDH to the first receiving bank in the original transaction.

Trail Bank FTDH:

- FTDH to another bank/wallet where funds moved after the original beneficiary received them.

### Lien Request vs Lien Outcome

Lien request:

- The bank asks beneficiary bank to hold funds.

Lien outcome:

- Beneficiary bank responds with full lien, partial lien, failed lien, rejection, or release.

---

## 20. Reports

Generated reports include:

- Customer profile.
- Account profile.
- Transaction profile.
- Transaction medium/channel.
- RRN/STAN.
- Origin bank/branch.
- Beneficiary bank/branch.
- EFT validation.
- FTDH case.
- Evidence bundles.
- Maker/checker approvals.
- Mocked FTDH API calls.
- Lien requests.
- Recovery/refunds.
- Fund trail.
- Related flagged transactions.
- Recommended action.

Report directory:

```text
tool_outputs/ftdh_reports/
```

Example report names:

```text
FTDH-TXN-PHISH-001_report.json
FTDH-TXN-SHOW-TRAIL-001_report.json
UNFILED-TXN-SHOW-OPEN-FTDH_report.json
```

---

## 21. CLI Usage

### Tool CLI

List tools:

```powershell
node tools\cli.mjs list
```

Get a user summary:

```powershell
node tools\cli.mjs call get_user_investigation_summary customerNo=USR-2001
```

Get a report:

```powershell
node tools\cli.mjs call get_ftdh_report transactionRef=TXN-SHOW-TRAIL-001
```

Generate an FTDH report:

```powershell
node tools\cli.mjs call generate_ftdh_report transactionRef=TXN-SHOW-OPEN-FTDH autoApprove=true
```

Request lien:

```powershell
node tools\cli.mjs call request_lien caseNo=FTDH-TXN-SHOW-OPEN-FTDH requestedAmount=250000
```

Approve lien:

```powershell
node tools\cli.mjs call update_lien_status lienRequestId=12 lienStatus=FullLienPlaced
```

Reject lien:

```powershell
node tools\cli.mjs call update_lien_status lienRequestId=12 lienStatus=RejectedAccountClosedOrFrozen failureReason="Beneficiary account closed or frozen"
```

### Agent CLI

Ask the agent:

```powershell
node agent\cli.mjs ask "Investigate user USR-2001 and summarize lien exposure"
```

Run workflow:

```powershell
node agent\cli.mjs ask "Run the autonomous FTDH workflow for transaction TXN-SHOW-OPEN-FTDH with demo auto-approval"
```

---

## 22. MCP Server

MCP server file:

```text
tools/mcp-server.mjs
```

Run:

```powershell
npm.cmd run tools:mcp
```

The MCP server exposes the same registry through:

- `tools/list`
- `tools/call`

This means any MCP-capable agent can use the same tools as the dashboard and CLI.

---

## 23. Security and Safety Notes

- Do not use real customer data.
- Do not commit real API keys.
- Do not say this is connected to live 1LINK.
- Do not say this is connected to live SBP systems.
- Do not say mocked FTDH calls are real API calls.
- Treat all output as synthetic demo output.
- Audit log is append-only.
- Review mode should not write.
- Workflow mode should only write with explicit demo approval.

---

## 24. Known Limitations

This is a proof of concept, so some things are intentionally simplified:

- FTDH APIs are mocked, not real.
- Lien approval/rejection is simulated.
- Maker/checker can be auto-approved for demo flow.
- The LLM provider may be slow depending on selected model.
- OpenRouter free models can be unreliable or slow.
- The fraud logic is demo logic, not a production fraud engine.
- The regulatory validation is demo validation, not legal advice.
- The system is local-first and uses SQL Server LocalDB.

---

## 25. Where To Look In Code

| Question | File |
| --- | --- |
| How does the dashboard render? | `web-app/src/main.jsx` |
| How is the dashboard styled? | `web-app/src/styles.css` |
| Where are API endpoints? | `web-app/server.mjs` |
| Where are tools registered? | `tools/registry.mjs` |
| How does SQL run? | `tools/db.mjs` |
| How does the LLM loop work? | `agent/llm-agent.mjs` |
| How is OpenRouter/OpenAI called? | `agent/llm-client.mjs` |
| What does the LLM know? | `agent/prompts/ftdh-system.md` |
| What tables exist? | `database/01_schema.sql` |
| What stored procedures exist? | `database/02_stored_procedures.sql` |
| Where is synthetic data? | `database/03_seed_large_demo_data.sql`, `05_enhance_realistic_poc_data.sql`, `06_poc_showcase_data.sql` |
| Where are reports saved? | `tool_outputs/ftdh_reports/` |
| Where are LLM traces saved? | `agent_runs/` |

---

## 26. Mental Model

Think of the project as four layers:

```text
UI layer
  Lets officer search, click, approve, reject, and read reports.

API layer
  Validates HTTP requests and calls tools.

Tool layer
  Executes controlled banking/demo actions.

Database layer
  Stores synthetic banking records, FTDH cases, lien outcomes, audit trail.
```

The LLM agent sits beside the API layer:

```text
LLM agent
  Chooses tools -> calls tool layer -> observes results -> produces brief.
```

The important idea:

> The LLM does not directly edit the database. Tools do.

That is what makes the system controllable and auditable.

---

## 27. Best Demo Path Right Now

1. Start API and frontend.
2. Open `http://127.0.0.1:5173`.
3. Search `USR-2001`.
4. Click `AI Investigate`.
5. Open `TXN-SHOW-OPEN-FTDH`.
6. Click `AI Log FTDH`.
7. Review agent brief.
8. Review Maker/Checker/SLA.
9. Review Lien Desk.
10. If no lien exists, click `Request Lien`.
11. Click `Approve Lien` or `Reject Lien`.
12. Open `TXN-SHOW-TRAIL-001`.
13. Show Flagged Amount Trail.
14. If a downstream bank hop is eligible, click the bank handoff button.
15. Show `tool_outputs/ftdh_reports/`.
16. Show `agent_runs/`.

---

## 28. One-Sentence Explanation

This is a synthetic banking compliance workstation where an LLM agent uses audited tools to investigate suspicious IBFT transactions, log mocked FTDH disputes, manage lien/recovery workflows, trace funds, and produce officer-ready reports.
