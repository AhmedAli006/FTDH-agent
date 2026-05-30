# FTDH Tool Registry Deep Dive

Generated: 2026-05-26  
Main file: `tools/registry.mjs`  
Database helper: `tools/db.mjs`  
CLI wrapper: `tools/cli.mjs`  
MCP wrapper: `tools/mcp-server.mjs`

This document explains every tool in the project: what it does, how it works, what inputs it accepts, what it returns, what tables/procedures it touches, and where it fits in the banking/FTDH workflow.

The short version:

> The tools are the controlled hands of the system. The dashboard, CLI, MCP server, and LLM agent all use the same tools so every investigation or action has one consistent path.

---

## 1. What Is A Tool In This Project?

A tool is a JavaScript function registered in:

```text
tools/registry.mjs
```

Each tool has:

- `name`
- `readonly`
- `description`
- `inputSchema`
- `handler`

The LLM agent sees the tool catalog and chooses which tools to call.

The dashboard API also calls tools directly for fast screens and controlled button actions.

The CLI calls the same tools.

The MCP server exposes the same tools to MCP clients.

This gives one important safety property:

> There is one source of truth for actions. The UI, LLM, CLI, and MCP server do not each implement their own business logic.

---

## 2. How Tools Are Used By Each Layer

### 2.1 Dashboard

Dashboard file:

```text
web-app/src/main.jsx
```

API file:

```text
web-app/server.mjs
```

The dashboard does not call SQL directly. It calls the API. The API calls tools.

Example:

```text
Report button
  -> GET /api/ftdh/report
    -> callTool("get_ftdh_report", ...)
```

Example:

```text
Request Lien button
  -> POST /api/lien/request
    -> callTool("request_lien", ...)
    -> callTool("get_ftdh_report", ...)
    -> callTool("log_dashboard_action", ...)
```

### 2.2 LLM Agent

Agent file:

```text
agent/llm-agent.mjs
```

Prompt:

```text
agent/prompts/ftdh-system.md
```

The LLM is given the tool list from `listTools()`.

It returns JSON like:

```json
{
  "reason": "Need transaction report and lien state.",
  "toolCalls": [
    {
      "tool": "get_ftdh_report",
      "input": {
        "transactionRef": "TXN-SHOW-TRAIL-001"
      }
    }
  ],
  "final": null
}
```

The agent executes the tool through:

```js
callTool(toolName, input)
```

Then it feeds the tool result back to the LLM.

### 2.3 CLI

CLI file:

```text
tools/cli.mjs
```

Examples:

```powershell
node tools\cli.mjs list
node tools\cli.mjs call get_users limit=20 fraudOnly=true
node tools\cli.mjs call get_ftdh_report transactionRef=TXN-SHOW-TRAIL-001
```

### 2.4 MCP Server

MCP file:

```text
tools/mcp-server.mjs
```

The MCP server exposes:

- `tools/list`
- `tools/call`

This allows external MCP-capable clients to use the same registry.

---

## 3. Read-Only vs Write Tools

Every tool has a `readonly` flag.

### Read-only tools

Read-only tools inspect data. They should not change database state.

Examples:

- `get_users`
- `get_user_investigation_summary`
- `get_ftdh_report`

These are safe for investigation mode.

### Write/action tools

Write tools change state.

Examples:

- `create_ftdh_case`
- `request_lien`
- `update_lien_status`
- `generate_ftdh_report`

The LLM agent blocks non-readonly tools in review modes:

- `user-review`
- `transaction-review`

Workflow mode can use write tools when the user explicitly triggers the controlled workflow.

---

## 4. Database Helper Functions

Database helper file:

```text
tools/db.mjs
```

Important helper functions:

| Helper | Purpose |
| --- | --- |
| `executeSql(sql)` | Runs SQL that changes state or executes procedures. |
| `queryJson(sql)` | Runs SQL and parses `FOR JSON PATH` output. |
| `queryOne(sql)` | Returns first row from `queryJson`. |
| `sqlLiteral(value)` | Safely quotes SQL strings/nulls/booleans. |
| `sqlNumber(value)` | Validates numeric SQL inputs. |
| `writeJsonFile(path, data)` | Writes report/export JSON. |
| `getConfig()` | Returns masked DB runtime config. |

### Why `FOR JSON PATH` Is Used

SQL Server can return JSON directly:

```sql
SELECT ...
FOR JSON PATH, INCLUDE_NULL_VALUES;
```

The tool layer uses that so JavaScript receives structured JSON without manually parsing tabular CLI output.

### Why SQL Values Are Quoted Through Helpers

The tools use helpers such as:

```js
sqlLiteral(input.caseNo)
sqlNumber(input.transactionId)
```

This keeps parameter handling consistent and reduces string-format mistakes.

---

## 5. Shared Resolver Functions

Several tools need to resolve IDs.

### `customerDeclare(input)`

Used by user tools.

It accepts:

- `customerId`
- `customerNo`
- `searchText`

It resolves a SQL variable:

```sql
@CustomerId
```

If the customer is not found, it throws:

```text
Customer not found.
```

### `resolveTransactionId(input)`

Used by transaction tools.

It accepts:

- `transactionId`
- `transactionRef`

It resolves the internal numeric `TransactionId`.

### `resolveCaseId(input)`

Used by case tools.

It accepts:

- `caseId`
- `caseNo`

It resolves the internal numeric `CaseId`.

### `getCasePackageByCaseId(caseId)`

Builds a compact case package:

- FTDH case.
- Maker/checker approvals.
- FTDH API calls.
- Evidence bundles.
- Lien requests.
- Recovery/refunds.

Many write tools return this after making changes.

---

## 6. Tool Index

| Tool | Readonly | Main Purpose |
| --- | --- | --- |
| `get_users` | Yes | Dashboard customer list. |
| `get_showcase_cases` | Yes | Curated fraud/lien demo cases. |
| `get_user_investigation_summary` | Yes | Full 360-degree user view. |
| `get_user_ibft_transactions` | Yes | User transaction history. |
| `get_user_lien_history` | Yes | User lien/recovery/refund history. |
| `get_transactions_by_device_fingerprint` | Yes | Device-network investigation. |
| `validate_eft_transaction` | No | Persist EFT validation results. |
| `detect_suspicious_transactions` | No | Run fraud triage procedure. |
| `create_ftdh_case` | No | Create/reuse FTDH case. |
| `prepare_evidence_bundle` | No | Prepare evidence bundle. |
| `record_maker_checker_decision` | No | Maker/checker approval or rejection. |
| `submit_mock_ftdh_log_dispute` | No | Submit mocked FTDHLogDispute. |
| `request_lien` | No | Request lien from beneficiary bank. |
| `update_lien_status` | No | Record lien outcome. |
| `track_ftdh_dispute_status` | No | Track mocked FTDH status. |
| `generate_ftdh_report` | No | Run full workflow and save report. |
| `get_ftdh_report` | Yes | Build report view. |
| `log_ftdh_for_beneficiary_bank` | No | FTDH handoff to original beneficiary bank. |
| `log_ftdh_for_trail_bank` | No | FTDH handoff to downstream fund-trail bank. |
| `check_sla_escalations` | No | Run SLA escalation procedure. |
| `export_demo_views` | No | Export curated JSON files. |
| `get_tool_runtime_config` | Yes | Return masked DB config. |
| `get_app_config` | Yes | Return masked app/LLM config. |
| `get_llm_config_status` | Yes | Return LLM status. |
| `log_dashboard_agent_action` | No | Audit LLM dashboard run. |
| `log_dashboard_action` | No | Audit officer dashboard action. |

---

# Read-Only Investigation Tools

---

## 7. `get_users`

### What It Does

Returns a list of customers for the dashboard user list.

It includes summary information:

- Customer number.
- Name.
- Phone.
- City.
- KYC risk.
- Customer status.
- Account count.
- IBFT count.
- Fraud alert count.
- FTDH case count.
- Highest risk score.
- Highest severity.
- Total lien amount.
- Total refunded amount.
- Remaining exposure.
- Last IBFT time.

### Why It Exists

The compliance officer needs a fast searchable queue.

Without this tool, the dashboard would need to load all customer details at once, which is unnecessary.

### Inputs

```json
{
  "limit": 250,
  "searchText": "USR-2001",
  "fraudOnly": true
}
```

| Input | Meaning |
| --- | --- |
| `limit` | Max rows to return. Defaults to 250. |
| `searchText` | Customer number, name fragment, or masked phone. |
| `fraudOnly` | If true, show only users with fraud alerts or FTDH cases. |

### How It Works

It builds SQL aggregations:

- `accountAgg`: accounts per customer.
- `txAgg`: IBFT count and last IBFT time.
- `alertAgg`: fraud alert count and highest risk.
- `caseAgg`: FTDH/lien/refund/exposure totals.

Then it joins those summaries to `ftdh.Customers`.

### Tables Touched

Read:

- `ftdh.Customers`
- `ftdh.Accounts`
- `ftdh.Transactions`
- `ftdh.FraudAlerts`
- `ftdh.FTDHCases`
- `ftdh.LienRequests`
- `ftdh.RecoveryRefunds`

Write:

- None.

### Used By

- Dashboard user list.
- Dashboard overview.
- LLM user investigation planning.

### Banking Context

This is like a compliance queue. It helps officers prioritize customers with open fraud exposure rather than scrolling through raw account records.

---

## 8. `get_showcase_cases`

### What It Does

Returns curated suspicious demo transactions with their FTDH, lien, recovery, and escalation context.

### Why It Exists

The project needs presentation-ready cases that demonstrate different scenarios:

- Full lien.
- Partial lien.
- Funds withdrawn.
- Frozen beneficiary.
- False positive.
- Downstream fund movement.

### Inputs

No inputs.

```json
{}
```

### How It Works

It selects transactions where:

```sql
ScenarioCode IS NOT NULL
AND ScenarioCode NOT IN ('NORMAL', 'NORMAL_HISTORY')
```

Then it joins:

- Customer.
- Branches.
- Fraud alert.
- FTDH case.
- Lien request.
- Recovery/refund.

### Tables Touched

Read:

- `ftdh.Transactions`
- `ftdh.Customers`
- `ftdh.Branches`
- `ftdh.FraudAlerts`
- `ftdh.FTDHCases`
- `ftdh.LienRequests`
- `ftdh.RecoveryRefunds`

Write:

- None.

### Used By

- Dashboard overview charts.
- Showcase/demo queues.
- Exported demo JSON files.

### Extra Knowledge

This is not a production queue. It is a demo curation tool. It deliberately returns handcrafted scenario cases so the presentation can show every important workflow without waiting for random data.

---

## 9. `get_user_investigation_summary`

### What It Does

Returns a complete investigation package for one customer.

It includes:

- Customer profile.
- Accounts.
- IBFT summary.
- IBFT transactions.
- Fraud alerts.
- FTDH cases.
- Lien history.
- Device sessions.
- OTP events.
- Security events.
- Escalations.
- Audit trail.

### Why It Exists

When an officer clicks a user, they need the full picture:

> Who is this customer, what accounts do they have, what transactions happened, what fraud alerts exist, what FTDH cases exist, what lien/recovery happened, and what device/OTP/security context supports the decision?

### Inputs

```json
{
  "customerNo": "USR-2001"
}
```

Alternative:

```json
{
  "customerId": 12
}
```

Alternative:

```json
{
  "searchText": "Ahmed"
}
```

### How It Works

It first resolves the customer using `customerDeclare`.

Then it runs separate queries for:

- Customer.
- Accounts.
- Summary metrics.
- Fraud alerts.
- Cases.
- Device sessions.
- OTP/security context.
- Escalation.
- Audit trail.

It also calls:

```js
getUserIbftTransactions({ includeAllTypes: true })
getUserLienHistory(...)
```

### Tables Touched

Read:

- `ftdh.Customers`
- `ftdh.Accounts`
- `ftdh.Banks`
- `ftdh.Branches`
- `ftdh.Transactions`
- `ftdh.FraudAlerts`
- `ftdh.FTDHCases`
- `ftdh.LienRequests`
- `ftdh.RecoveryRefunds`
- `ftdh.Complaints`
- `ftdh.Devices`
- `ftdh.UserDeviceSessions`
- `ftdh.OtpEvents`
- `ftdh.CustomerSecurityEvents`
- `ftdh.ComplianceEscalations`
- `ftdh.AuditLog`

Write:

- None.

### Used By

- User detail page.
- `AI Investigate`.
- LLM user-review mode.

### Banking Context

Fraud investigation is not just about one payment. It is about context:

- Is the customer high risk?
- Is the account dormant?
- Was OTP suspicious?
- Was device/IP new?
- Was the beneficiary new?
- Has the customer already filed a complaint?
- Is lien/recovery still open?

This tool brings those threads into one package.

---

## 10. `get_user_ibft_transactions`

### What It Does

Returns transactions linked to a user, with fraud/FTDH/lien context.

By default it focuses on IBFT. It can include all transaction types if `includeAllTypes` is true.

### Inputs

```json
{
  "customerNo": "USR-2001",
  "includeAllTypes": true
}
```

Optional filters:

```json
{
  "customerNo": "USR-2001",
  "accountId": 10,
  "fromDate": "2026-05-01",
  "toDate": "2026-05-26",
  "direction": "Outgoing"
}
```

### How It Works

It resolves the customer, then returns transactions where the customer is:

- The originator, or
- The beneficiary through one of their accounts.

It joins bank, branch, device/session, fraud alert, FTDH case, lien, and refund context.

### Tables Touched

Read:

- `ftdh.Transactions`
- `ftdh.Customers`
- `ftdh.Accounts`
- `ftdh.Banks`
- `ftdh.Branches`
- `ftdh.Devices`
- `ftdh.UserDeviceSessions`
- `ftdh.FraudAlerts`
- `ftdh.FTDHCases`
- `ftdh.LienRequests`
- `ftdh.RecoveryRefunds`

Write:

- None.

### Used By

- User transaction table.
- Report related flagged transactions.
- LLM investigations.

### Extra Knowledge

This tool is important because fraud may involve a user as sender or receiver. A mule account may appear as beneficiary in one transaction and originator in another.

---

## 11. `get_user_lien_history`

### What It Does

Returns lien, recovery, refund, and exposure history for a user.

### Inputs

```json
{
  "customerNo": "USR-1001"
}
```

### How It Works

It resolves the customer and joins:

- FTDH cases.
- Transactions.
- Lien requests.
- Recovery refunds.

### Tables Touched

Read:

- `ftdh.FTDHCases`
- `ftdh.Customers`
- `ftdh.Transactions`
- `ftdh.LienRequests`
- `ftdh.RecoveryRefunds`

Write:

- None.

### Used By

- User investigation summary.
- LLM user-review.
- Officer understanding of exposure.

### Banking Context

Lien history tells the officer whether money was successfully held, partially held, lost, refunded, or still exposed.

---

## 12. `get_transactions_by_device_fingerprint`

### What It Does

Finds all customer sessions and transactions linked to one device fingerprint.

### Inputs

```json
{
  "deviceFingerprint": "DEV-SHARED-MULE-01"
}
```

### How It Works

It joins:

- Device.
- User sessions.
- Customers.
- Transactions.
- Fraud alerts.
- FTDH cases.

It also calculates how many distinct customers used the same device.

### Tables Touched

Read:

- `ftdh.Devices`
- `ftdh.UserDeviceSessions`
- `ftdh.Customers`
- `ftdh.Transactions`
- `ftdh.FraudAlerts`
- `ftdh.FTDHCases`

Write:

- None.

### Used By

- Same-device fraud case.
- LLM device network investigation.
- Demo export `same_device_network.json`.

### Banking Context

If many unrelated customers use the same device, that can indicate:

- Mule network.
- Organized fraud.
- Device farm.
- Compromised credentials.

---

# Write and Workflow Tools

---

## 13. `validate_eft_transaction`

### What It Does

Validates required EFT fields for a transaction and stores validation results.

### Inputs

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH"
}
```

or:

```json
{
  "transactionId": 123
}
```

### How It Works

1. Resolves internal transaction ID.
2. Executes stored procedure:

```text
ftdh.usp_ValidateEFTTransactionFields
```

3. Persists validation results.
4. Reads validation rows back from `ftdh.EftValidationResults`.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_ValidateEFTTransactionFields`

Read/write:

- `ftdh.EftValidationResults`
- `ftdh.Transactions`

### Output

Returns rows like:

- Field name.
- Valid/invalid.
- Validation message.
- Validated timestamp.

### Used By

- FTDH workflow.
- Report generation.
- LLM transaction investigation.

### Banking Context

Before filing a dispute, the transaction needs enough data to be traceable:

- Amount.
- Date/time.
- Sender/receiver details.
- Bank routing.
- RRN/STAN.
- Channel/medium.

If required fields are missing, an officer should fix evidence before filing.

---

## 14. `detect_suspicious_transactions`

### What It Does

Runs the fraud triage stored procedure and returns recent alerts.

### Inputs

```json
{
  "minimumRiskScore": 75,
  "limit": 50,
  "agentName": "FraudTriageAgent"
}
```

### How It Works

1. Executes:

```text
ftdh.usp_DetectSuspiciousTransactions
```

2. Reads recent fraud alerts above the requested threshold.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_DetectSuspiciousTransactions`

Read/write:

- `ftdh.FraudAlerts`
- `ftdh.FraudAlertReasons`
- `ftdh.Transactions`
- possibly `ftdh.AuditLog` depending on procedure logic.

### Used By

- Agent workflow if it needs to scan for suspicious transactions.
- Demo triage.

### Banking Context

This approximates fraud monitoring. It is not a production ML fraud engine. It is a rules/demo procedure that marks risky transactions for the POC.

---

## 15. `create_ftdh_case`

### What It Does

Creates or returns an FTDH case for a transaction.

It also ensures the case has evidence and maker/checker placeholders.

### Inputs

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "agentName": "FTDHFilingAgent"
}
```

### How It Works

1. Resolves transaction ID.
2. Executes:

```text
ftdh.usp_CreateFTDHCaseFromTransaction
```

3. Finds the created/reused case.
4. Returns a case package.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_CreateFTDHCaseFromTransaction`

Read/write:

- `ftdh.FTDHCases`
- `ftdh.EvidenceBundles`
- `ftdh.EvidenceItems`
- `ftdh.MakerCheckerApprovals`
- `ftdh.AuditLog`

### Used By

- FTDH workflow.
- LLM workflow mode.
- Direct report generation.

### Banking Context

An FTDH case is the formal dispute case around a suspicious transaction. Without a case, the system cannot route approval, submit mocked FTDH, or request lien.

---

## 16. `prepare_evidence_bundle`

### What It Does

Prepares or refreshes evidence for an FTDH case.

### Inputs

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "agentName": "EvidenceAgent"
}
```

or:

```json
{
  "caseId": 10
}
```

### How It Works

1. Resolves case ID.
2. Executes:

```text
ftdh.usp_PrepareEvidenceBundle
```

3. Returns the case package.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_PrepareEvidenceBundle`

Read/write:

- `ftdh.EvidenceBundles`
- `ftdh.EvidenceItems`
- `ftdh.AuditLog`

### Used By

- FTDH case creation.
- FTDH workflow.
- LLM workflow mode.

### Banking Context

Evidence is what supports the dispute. In real banking operations this might include transaction logs, customer complaint, OTP history, device/IP records, and beneficiary information.

---

## 17. `record_maker_checker_decision`

### What It Does

Records maker or checker approval/rejection for an FTDH case.

### Inputs

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "approvalRole": "Maker",
  "approverName": "Demo Maker",
  "decision": "Approved",
  "comments": "Evidence reviewed."
}
```

Checker example:

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "approvalRole": "Checker",
  "approverName": "Demo Checker",
  "decision": "Approved",
  "comments": "Approved for mocked FTDH submission."
}
```

### How It Works

Executes:

```text
ftdh.usp_RecordMakerCheckerDecision
```

Then returns the case package.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_RecordMakerCheckerDecision`

Read/write:

- `ftdh.MakerCheckerApprovals`
- `ftdh.FTDHCases`
- `ftdh.AuditLog`

### Used By

- `generate_ftdh_report` when `autoApprove` is enabled.
- LLM workflow mode when demo auto approval is explicitly enabled.

### Banking Context

Maker/checker is dual control. It helps prevent one person or one process from pushing a risky financial action without review.

---

## 18. `submit_mock_ftdh_log_dispute`

### What It Does

Submits a checker-approved case to the mocked `FTDHLogDispute` operation.

### Inputs

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "agentName": "FTDHFilingAgent"
}
```

### How It Works

Executes:

```text
ftdh.usp_SubmitMockFTDHLogDispute
```

Then returns the case package.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_SubmitMockFTDHLogDispute`

Read/write:

- `ftdh.FTDHCases`
- `ftdh.FTDHApiCalls`
- `ftdh.AuditLog`

### Output

Case package including:

- Updated case status.
- Mock external FTDH dispute ID.
- API call row.

### Used By

- Direct report generation.
- LLM workflow mode.
- Beneficiary bank handoff flow.

### Banking Context

This is the step that represents formally logging the dispute. In this POC it is mocked and stored locally.

---

## 19. `request_lien`

### What It Does

Creates a lien request for a case.

### Inputs

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "requestedAmount": 250000,
  "agentName": "LienCoordinationAgent"
}
```

### How It Works

Executes:

```text
ftdh.usp_RequestLien
```

The procedure:

1. Finds the FTDH case.
2. Checks if a lien already exists.
3. Inserts into `ftdh.LienRequests` if no lien exists.
4. Updates the case status to beneficiary bank follow-up.
5. Inserts audit log.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_RequestLien`

Read/write:

- `ftdh.LienRequests`
- `ftdh.FTDHCases`
- `ftdh.Transactions`
- `ftdh.AuditLog`

### Used By

- `generate_ftdh_report`.
- Lien Desk `Request Lien`.
- LLM workflow mode.

### Banking Context

When money has moved to the beneficiary, the originator bank may ask the beneficiary bank to hold those funds. This hold is the lien.

---

## 20. `update_lien_status`

### What It Does

Updates the outcome of a lien request.

### Inputs

Full lien:

```json
{
  "lienRequestId": 12,
  "lienStatus": "FullLienPlaced",
  "lienAmount": 250000,
  "agentName": "LienCoordinationAgent"
}
```

Rejected:

```json
{
  "lienRequestId": 12,
  "lienStatus": "RejectedAccountClosedOrFrozen",
  "failureReason": "Beneficiary account frozen or closed."
}
```

### Supported Statuses

| Status | Meaning |
| --- | --- |
| `Requested` | Lien was requested. |
| `Pending` | Waiting for response. |
| `FullLienPlaced` | Full amount held. |
| `PartialLienPlaced` | Partial amount held. |
| `FailedFundsWithdrawn` | Funds already gone. |
| `RejectedAccountClosedOrFrozen` | Beneficiary account state prevents lien. |
| `ReleasedFalsePositive` | Lien released after false-positive review. |

### How It Works

Executes:

```text
ftdh.usp_UpdateLienStatus
```

The procedure:

1. Finds lien request.
2. Updates lien status.
3. Sets lien amount if applicable.
4. Sets response time.
5. Updates FTDH case status/current status.
6. Inserts audit log.
7. Returns lien and case status.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_UpdateLienStatus`

Read/write:

- `ftdh.LienRequests`
- `ftdh.FTDHCases`
- `ftdh.AuditLog`

### Used By

- Lien Desk `Approve Lien`.
- Lien Desk `Reject Lien`.
- Agent workflow.
- Demo scenarios.

### Banking Context

Lien response is critical because it tells the bank whether funds are recoverable.

Full lien means the money is probably recoverable.  
Partial lien means there is remaining exposure.  
Failed/rejected lien usually means escalation is needed.

---

## 21. `track_ftdh_dispute_status`

### What It Does

Tracks the mocked FTDH dispute through `FTDHDisputeOnToList`.

### Inputs

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "agentName": "FTDHStatusAgent"
}
```

### How It Works

Executes:

```text
ftdh.usp_TrackMockFTDHDisputeOnToList
```

Then returns the case package.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_TrackMockFTDHDisputeOnToList`

Read/write:

- `ftdh.FTDHApiCalls`
- `ftdh.FTDHCases`
- `ftdh.AuditLog`

### Used By

- `generate_ftdh_report`.
- LLM workflow mode.
- Status tracking.

### Banking Context

After filing a dispute, operations teams need to know whether the case is logged, pending, accepted, escalated, or closed.

---

## 22. `generate_ftdh_report`

### What It Does

Runs the main direct FTDH workflow and saves a JSON report.

This is the biggest workflow tool.

### Inputs

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "autoApprove": true,
  "makerName": "Demo Maker",
  "checkerName": "Demo Checker",
  "agentName": "DashboardFTDHAgent",
  "outputDir": "tool_outputs"
}
```

### How It Works

The function:

1. Validates transaction fields.
2. Creates or reuses FTDH case.
3. Prepares evidence bundle.
4. If `autoApprove` is enabled:
   - Approves maker.
   - Approves checker.
   - Submits mocked FTDHLogDispute.
5. Requests lien if eligible.
6. Tracks mocked dispute status if FTDH is logged.
7. Builds a full FTDH report.
8. Writes report JSON to `tool_outputs/ftdh_reports/`.

### Tables/Procedures Touched

Procedures:

- `ftdh.usp_ValidateEFTTransactionFields`
- `ftdh.usp_CreateFTDHCaseFromTransaction`
- `ftdh.usp_PrepareEvidenceBundle`
- `ftdh.usp_RecordMakerCheckerDecision`
- `ftdh.usp_SubmitMockFTDHLogDispute`
- `ftdh.usp_RequestLien`
- `ftdh.usp_TrackMockFTDHDisputeOnToList`

Read/write:

- `ftdh.EftValidationResults`
- `ftdh.FTDHCases`
- `ftdh.EvidenceBundles`
- `ftdh.EvidenceItems`
- `ftdh.MakerCheckerApprovals`
- `ftdh.FTDHApiCalls`
- `ftdh.LienRequests`
- `ftdh.AuditLog`
- Report read tables from `buildFtdhReport`.

### Output

Returns:

- Case number.
- Transaction ref.
- External mocked FTDH dispute ID.
- Current FTDH status.
- Case status.
- Lien status.
- Lien amount.
- Recovered/refunded amounts.
- Report file path.
- Full report object.

### Used By

- `Log FTDH` button.
- `AI Log FTDH` workflow via LLM if the LLM chooses it.
- Beneficiary bank/trail bank handoff flows.

### Banking Context

This models the end-to-end work an officer might otherwise do manually across multiple systems:

- Check transaction data.
- File dispute.
- Prepare evidence.
- Get approval.
- Request lien.
- Track status.
- Produce a report.

---

## 23. `get_ftdh_report`

### What It Does

Builds a read-only report view for a transaction or case.

### Inputs

```json
{
  "transactionRef": "TXN-SHOW-TRAIL-001"
}
```

or:

```json
{
  "caseNo": "FTDH-TXN-SHOW-TRAIL-001"
}
```

### How It Works

Calls internal function:

```js
buildFtdhReport(input, { writeReport: false })
```

It reads:

- Transaction.
- Customer.
- Account.
- Alert.
- EFT validation.
- Case.
- Approvals.
- Evidence.
- API calls.
- Lien.
- Recovery.
- Audit.
- Fund trail.
- OTP events.
- Security events.
- Related fraudulent transactions.
- Lien history.

It also computes:

- `bankFtdh`
- `flaggedAmountTrail`
- `transactionTrail`
- `mockedOperations`
- `recommendedAction`

### Tables Touched

Read:

- `ftdh.Transactions`
- `ftdh.Customers`
- `ftdh.Accounts`
- `ftdh.Banks`
- `ftdh.Branches`
- `ftdh.FraudAlerts`
- `ftdh.EftValidationResults`
- `ftdh.FTDHCases`
- `ftdh.MakerCheckerApprovals`
- `ftdh.EvidenceBundles`
- `ftdh.FTDHApiCalls`
- `ftdh.LienRequests`
- `ftdh.RecoveryRefunds`
- `ftdh.FundTrailEvents`
- `ftdh.OtpEvents`
- `ftdh.CustomerSecurityEvents`
- `ftdh.AuditLog`

Write:

- None.

### Used By

- Report page.
- LLM transaction-review.
- Post-action refresh after lien/FTDH actions.

### Banking Context

The report is the officer’s main case file. It combines payment facts, risk facts, workflow facts, and recovery facts into one readable package.

---

## 24. `log_ftdh_for_beneficiary_bank`

### What It Does

Logs a mocked FTDH dispute for the beneficiary bank side of a cross-bank IBFT.

### Inputs

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "autoApprove": true,
  "outputDir": "tool_outputs"
}
```

### How It Works

1. Resolves transaction.
2. Checks if origin bank and beneficiary bank are different.
3. If same bank, throws an error because no interbank handoff is needed.
4. Runs `generateFtdhReport` with beneficiary-bank agent names.

### Tables/Procedures Touched

Same broad workflow as `generate_ftdh_report`.

### Used By

- Beneficiary Bank FTDH report section.
- Dashboard `Log FTDH For {Bank}` button.
- LLM workflow if needed.

### Banking Context

If funds moved from one bank to another, the originator bank may need to coordinate with the beneficiary bank. This tool represents that handoff in mocked form.

---

## 25. `log_ftdh_for_trail_bank`

### What It Does

Logs a mocked FTDH handoff for a downstream fund-trail hop.

### Inputs

```json
{
  "transactionRef": "TXN-SHOW-TRAIL-001",
  "trailEventId": 22,
  "autoApprove": true,
  "outputDir": "tool_outputs"
}
```

or:

```json
{
  "transactionRef": "TXN-SHOW-TRAIL-001",
  "hopNo": 2
}
```

### How It Works

1. Resolves source transaction.
2. Finds eligible fund-trail hop:
   - `CanLogFtdh = 1`
   - no existing external FTDH reference.
3. If no FTDH case exists for the source transaction, it creates/logs one.
4. Updates the fund-trail event with a mocked downstream external reference.
5. Inserts an `FTDHApiCalls` row.
6. Inserts audit log.
7. Returns updated report.

### Tables/Procedures Touched

Read/write:

- `ftdh.FundTrailEvents`
- `ftdh.FTDHApiCalls`
- `ftdh.AuditLog`
- plus workflow tables if it needs to create the primary case first.

### Used By

- Fund trail hop button.
- LLM workflow if funds moved onward.

### Banking Context

Fraud funds often do not stay in the first beneficiary account. They may move to another bank, wallet, merchant, or cash-out path. This tool demonstrates following the money and logging a downstream handoff.

---

## 26. `check_sla_escalations`

### What It Does

Runs SLA monitoring and returns acknowledgement/escalation status.

### Inputs

```json
{
  "asOf": "2026-05-26T12:00:00",
  "agentName": "SLAComplianceAgent"
}
```

### How It Works

Executes:

```text
ftdh.usp_CheckSlaEscalations
```

Then reads SLA, complaint, case, customer, and escalation rows.

### Tables/Procedures Touched

Procedure:

- `ftdh.usp_CheckSlaEscalations`

Read/write:

- `ftdh.SlaEvents`
- `ftdh.Complaints`
- `ftdh.FTDHCases`
- `ftdh.Customers`
- `ftdh.ComplianceEscalations`
- `ftdh.AuditLog`

### Used By

- SLA demo.
- CLI `agent:sla`.
- Exported demo views.
- LLM SLA monitoring if requested.

### Banking Context

Complaint/dispute operations often have strict timelines. Missing acknowledgement or escalation windows creates regulatory and customer-service risk.

---

## 27. `export_demo_views`

### What It Does

Exports curated JSON files for demo/review.

### Inputs

```json
{
  "outputDir": "tool_outputs",
  "asOf": "2026-05-26T12:00:00"
}
```

### How It Works

It writes files such as:

- `showcase_cases.json`
- `user_USR-1001_investigation_summary.json`
- `same_device_network.json`
- `sla_escalations.json`

It uses:

- `getShowcaseCases`
- `getUserInvestigationSummary`
- `getTransactionsByDeviceFingerprint`
- `checkSlaEscalations`

### Tables Touched

Read/write depends on child tools.

It writes JSON files to disk.

### Used By

- Demo prep.
- Offline review.
- Sharing sample outputs.

### Extra Knowledge

This is useful when presenting because you can show actual JSON artifacts without running the whole UI live.

---

# Configuration and Status Tools

---

## 28. `get_tool_runtime_config`

### What It Does

Returns masked database runtime config.

### Inputs

```json
{}
```

### Output

Example:

```json
{
  "server": "(localdb)\\FTDHDemoDB",
  "database": "FTDH_Demo",
  "user": "",
  "password": ""
}
```

If password exists, it is masked.

### How It Works

Calls:

```js
getConfig()
```

from:

```text
tools/db.mjs
```

### Used By

- CLI diagnostics.
- LLM/tool config checks.

### Safety

Never return raw passwords.

---

## 29. `get_app_config`

### What It Does

Returns masked application config.

### Inputs

```json
{}
```

### How It Works

Calls:

```js
getConfigPath()
getPublicConfig()
```

from:

```text
config/index.mjs
```

### Output Includes

- Config path.
- Database config with secrets masked.
- LLM provider config with secrets masked.
- Service endpoints.
- Links/settings.

### Used By

- CLI diagnostics.
- Dashboard/system debugging.
- LLM config inspection.

### Safety

This must never expose real API keys.

---

## 30. `get_llm_config_status`

### What It Does

Returns selected LLM provider/model and whether an API key is configured.

### Inputs

```json
{}
```

### Output Example

```json
{
  "provider": "openrouter",
  "model": "openrouter/free",
  "hasApiKey": true
}
```

### How It Works

Calls:

```js
getLlmConfigStatus()
```

from:

```text
agent/llm-client.mjs
```

### Used By

- Dashboard header.
- API health endpoint.
- Agent trace metadata.
- Debugging LLM setup.

### Extra Knowledge

This does not test whether the LLM provider actually responds. It only reports local config status.

---

# Audit Tools

---

## 31. `log_dashboard_agent_action`

### What It Does

Appends an audit log entry for a dashboard-triggered LLM agent run.

### Inputs

```json
{
  "mode": "workflow",
  "customerNo": "USR-2001",
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "riskLevel": "High",
  "runFile": "agent_runs/..."
}
```

### How It Works

Inserts into:

```text
ftdh.AuditLog
```

With:

- `EntityType = AgentRun`
- `ActionName = DashboardAgentRun`
- `ActorType = Agent`
- `ActorName = DashboardLLMAgent`

### Used By

`POST /api/agent/run` after a successful LLM run.

### Banking Context

If AI is part of compliance operations, you need to know when the AI ran, what it ran on, and where the trace file is.

---

## 32. `log_dashboard_action`

### What It Does

Appends an audit log entry for officer/dashboard actions.

### Inputs

```json
{
  "entityType": "LienRequest",
  "entityId": 12,
  "actionName": "DashboardApproveLien",
  "actorType": "Analyst",
  "actorName": "ComplianceOfficer",
  "details": "approve lien request 12"
}
```

### How It Works

Inserts into:

```text
ftdh.AuditLog
```

### Used By

- `POST /api/lien/request`
- `POST /api/lien/decision`

### Why It Exists

Some stored procedures already log domain actions. This tool logs the dashboard action itself, making it clear that an officer/UI action triggered the change.

### Safety

`ftdh.AuditLog` is append-only. This tool inserts; it does not update or delete.

---

# Tool Workflows

---

## 33. User Investigation Workflow

Typical tools:

```text
get_user_investigation_summary
get_user_ibft_transactions
get_user_lien_history
get_transactions_by_device_fingerprint
get_ftdh_report
```

Use when:

- Officer clicks `AI Investigate`.
- Officer asks about a user.
- Agent needs full profile/context.

Output:

- Risk finding.
- Relevant suspicious transactions.
- FTDH/lien state.
- Device/OTP concerns.
- Next action.

---

## 34. Transaction Review Workflow

Typical tools:

```text
get_ftdh_report
validate_eft_transaction
get_user_ibft_transactions
get_user_lien_history
```

Use when:

- Officer opens a report.
- Agent reviews a transaction.
- Need to understand why transaction is suspicious.

Output:

- EFT validity.
- FTDH status.
- Lien status.
- Fund trail.
- Recommended next action.

---

## 35. Full FTDH Filing Workflow

Typical tools:

```text
validate_eft_transaction
create_ftdh_case
prepare_evidence_bundle
record_maker_checker_decision
submit_mock_ftdh_log_dispute
request_lien
track_ftdh_dispute_status
get_ftdh_report
```

Shortcut:

```text
generate_ftdh_report
```

Use when:

- Officer clicks `Log FTDH`.
- Officer clicks `AI Log FTDH`.
- Agent workflow mode is triggered.

Output:

- Case.
- Evidence.
- Approvals.
- Mocked FTDH dispute ID.
- Lien request.
- Status tracking.
- Saved report.

---

## 36. Lien Workflow

Typical tools:

```text
request_lien
update_lien_status
get_ftdh_report
log_dashboard_action
```

UI:

```text
Lien Desk
```

Buttons:

- `Request Lien`
- `Approve Lien`
- `Reject Lien`

Use when:

- FTDH case exists.
- Funds may still be in beneficiary account.
- Officer needs to record beneficiary bank response.

---

## 37. Fund-Trail Handoff Workflow

Typical tools:

```text
get_ftdh_report
log_ftdh_for_trail_bank
```

Use when:

- Disputed amount moved from first beneficiary to another bank/wallet.
- The hop has `CanLogFtdh = true`.
- No downstream FTDH was logged yet.

Output:

- Updated fund-trail event.
- Mocked downstream external FTDH reference.
- API call record.
- Audit entry.
- Updated report.

---

## 38. SLA Monitoring Workflow

Typical tools:

```text
check_sla_escalations
```

Use when:

- Need to show complaint acknowledgement within 48 hours.
- Need to show supervisor/compliance escalation.
- Need to demo SLA breach.

Output:

- SLA events.
- Complaint numbers.
- Customer/case context.
- Escalation owner/reason/status.

---

# Practical Examples

---

## 39. CLI Examples

List all tools:

```powershell
node tools\cli.mjs list
```

Get all users:

```powershell
node tools\cli.mjs call get_users limit=20 fraudOnly=true
```

Get user summary:

```powershell
node tools\cli.mjs call get_user_investigation_summary customerNo=USR-2001
```

Get transaction report:

```powershell
node tools\cli.mjs call get_ftdh_report transactionRef=TXN-SHOW-TRAIL-001
```

Generate FTDH report:

```powershell
node tools\cli.mjs call generate_ftdh_report transactionRef=TXN-SHOW-OPEN-FTDH autoApprove=true
```

Request lien:

```powershell
node tools\cli.mjs call request_lien caseNo=FTDH-TXN-SHOW-OPEN-FTDH requestedAmount=250000
```

Approve lien:

```powershell
node tools\cli.mjs call update_lien_status lienRequestId=12 lienStatus=FullLienPlaced lienAmount=250000
```

Reject lien:

```powershell
node tools\cli.mjs call update_lien_status lienRequestId=12 lienStatus=RejectedAccountClosedOrFrozen failureReason="Beneficiary account closed or frozen"
```

Device investigation:

```powershell
node tools\cli.mjs call get_transactions_by_device_fingerprint deviceFingerprint=DEV-SHARED-MULE-01
```

Export demo views:

```powershell
node tools\cli.mjs call export_demo_views outputDir=tool_outputs
```

---

## 40. Which Tool Should The Agent Use?

If user asks:

> Show everything about user USR-2001.

Use:

```text
get_user_investigation_summary
```

If user asks:

> What happened to transaction TXN-SHOW-TRAIL-001?

Use:

```text
get_ftdh_report
```

If user asks:

> File FTDH for this transaction.

Use:

```text
generate_ftdh_report
```

If user asks:

> Request lien for this case.

Use:

```text
request_lien
```

If user asks:

> Approve the lien.

Use:

```text
update_lien_status
```

If user asks:

> Funds moved to another bank. Send FTDH there.

Use:

```text
log_ftdh_for_trail_bank
```

If user asks:

> Check whether acknowledgement SLA is breached.

Use:

```text
check_sla_escalations
```

---

## 41. Extra Banking Knowledge

### Why Risk Score Matters

Risk score helps officers prioritize.

Example:

- 0-40: likely normal.
- 40-70: needs context.
- 70-85: suspicious.
- 85-100: urgent/high-risk.

This is demo logic, not production scoring.

### Why Time Since Transaction Matters

Lien windows close quickly. If the fraud happened recently, funds may still be recoverable. If many hours/days passed, funds may have moved onward or been withdrawn.

### Why Fund Trail Matters

Fraud recovery depends on where the money is now, not just where it first went.

Example:

```text
Customer account -> Beneficiary account -> Wallet -> ATM cash-out
```

If money is already cashed out, lien may fail.

### Why Maker/Checker Matters

Financial institutions use dual control so one person or process cannot perform high-risk actions alone.

### Why AuditLog Matters

In compliance, it is not enough to do the right action. You must prove:

- Who did it.
- When it happened.
- What entity it affected.
- What the result was.

That is why `ftdh.AuditLog` exists.

### Why Mocked APIs Are Still Useful

Even without live FTDH integration, mocked API rows prove the workflow shape:

- Request payload.
- Response payload.
- Status.
- External reference.
- Operation name.
- Timestamp.

This is enough for a POC demo.

---

## 42. Safe Operating Rules

- Do not use real customer data.
- Do not expose API keys.
- Do not call this live 1LINK integration.
- Do not call mocked FTDH records real FTDH submissions.
- Review mode should stay read-only.
- Workflow mode should be explicit.
- Keep `ftdh.AuditLog` append-only.
- Add new dashboard writes through tools, not raw route SQL.

---

## 43. One-Sentence Tool Layer Summary

The tool registry is the operational control layer that lets the dashboard, LLM agent, CLI, and MCP server investigate transactions, file mocked FTDH disputes, manage liens, trace funds, monitor SLA, and save auditable reports through one consistent interface.

