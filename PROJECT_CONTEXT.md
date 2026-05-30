# FTDH Agentic AI Compliance Automation Project Context

## Project Purpose

This project is a synthetic proof of concept for an FTDH logging agentic AI automation system for a 1LINK Pakistan-style fraud operations workflow.

It demonstrates how a compliance officer can:

- Search a customer.
- Review accounts and all transactions.
- Detect suspicious IBFT activity.
- Trigger an LLM-driven investigation.
- Trigger an LLM-driven FTDH workflow.
- Generate a dispute report.
- Validate EFT regulatory fields.
- Create or reuse an FTDH case.
- Prepare an evidence bundle.
- Route maker/checker approval in demo mode.
- Submit mocked `FTDHLogDispute`.
- Track mocked `FTDHDisputeOnToList`.
- Request or inspect liens.
- Trace where flagged funds moved after the suspicious transaction.
- Log mocked FTDH handoff to a downstream beneficiary/wallet bank.
- Save reports and agent traces for audit/demo review.

All data is synthetic. The system must never claim it is using real customer, bank, SBP, 1LINK, or FTDH production data.

## Current High-Level Architecture

```text
React dashboard
  -> web-app/server.mjs API
    -> tools/registry.mjs direct tool layer
      -> SQL Server LocalDB FTDH_Demo

React dashboard
  -> POST /api/agent/run
    -> agent/llm-agent.mjs
      -> configured LLM provider
      -> tools/registry.mjs
      -> SQL Server LocalDB FTDH_Demo
      -> agent_runs/*.json trace

MCP clients
  -> tools/mcp-server.mjs
    -> tools/registry.mjs
    -> SQL Server LocalDB FTDH_Demo
```

The dashboard still uses direct tools for fast list/detail/report loading, but the project is now visibly agentic through:

- `AI Investigate`
- `AI Review`
- `AI Workflow`

These buttons invoke the real LLM agent through `POST /api/agent/run`.

## Main Folders

| Path | Purpose |
| --- | --- |
| `agent/` | LLM-driven agent loop, CLI, prompts, and LLM provider client. |
| `agent/prompts/ftdh-system.md` | Main system prompt for the LLM investigation brain. |
| `agent_runs/` | Saved LLM agent traces with plans, tool calls, observations, and final brief. |
| `config/` | App, DB, LLM, service, and link configuration. |
| `database/` | SQL Server schema, stored procedures, seed data, realism upgrades, showcase data, demo queries. |
| `demo_data_exports/` | Logs/exports created when running database scripts. |
| `tools/` | Tool registry, CLI, DB access, and MCP server. |
| `tool_outputs/` | Generated JSON outputs and FTDH reports. |
| `web-app/` | React/Vite dashboard and Node API server. |

## Runtime URLs

```text
Dashboard: http://127.0.0.1:5173
API:       http://127.0.0.1:8791
```

## Run Commands

From the project root:

```powershell
npm.cmd run tools:list
npm.cmd run tools:showcase
npm.cmd run agent:showcase
npm.cmd run agent:sla
npm.cmd run web:build
```

From `web-app/`:

```powershell
npm.cmd install
npm.cmd run api
npm.cmd run dev
```

If port `8791` is already in use:

```powershell
Get-NetTCPConnection -LocalPort 8791 -State Listen |
  Select-Object -ExpandProperty OwningProcess -Unique |
  ForEach-Object { Stop-Process -Id $_ -Force }
```

## Configuration

Main config loader:

```text
config/index.mjs
```

Local config file:

```text
config/config.local.json
```

Example config:

```text
config/config.example.json
```

Supported LLM providers:

- `openai`
- `openrouter`
- `azureOpenAI`
- `anthropic`
- `local`

Important config rules:

- Do not commit real API keys.
- `apiKeyEnv` should be an environment variable name, such as `OPENROUTER_API_KEY`, not a key value.
- If an API key is placed directly in `config.local.json`, use the provider's `apiKey` field.
- `get_app_config` masks secrets before returning config to tools.

Example OpenRouter shape:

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

## Database

Database name:

```text
FTDH_Demo
```

LocalDB instance used in this workspace:

```text
(localdb)\FTDHDemoDB
```

Run order:

```powershell
sqlcmd -S "(localdb)\FTDHDemoDB" -b -i database\00_create_database.sql
sqlcmd -S "(localdb)\FTDHDemoDB" -b -i database\01_schema.sql
sqlcmd -S "(localdb)\FTDHDemoDB" -b -i database\02_stored_procedures.sql
sqlcmd -S "(localdb)\FTDHDemoDB" -b -i database\03_seed_large_demo_data.sql
sqlcmd -S "(localdb)\FTDHDemoDB" -b -d FTDH_Demo -i database\05_enhance_realistic_poc_data.sql
sqlcmd -S "(localdb)\FTDHDemoDB" -b -d FTDH_Demo -i database\06_poc_showcase_data.sql
sqlcmd -S "(localdb)\FTDHDemoDB" -b -i database\04_demo_queries.sql
```

Database scripts:

| File | Purpose |
| --- | --- |
| `00_create_database.sql` | Creates/freshens the database. |
| `01_schema.sql` | Tables, constraints, indexes. |
| `02_stored_procedures.sql` | Stored procedures for investigation and mocked FTDH workflow. |
| `03_seed_large_demo_data.sql` | Large synthetic base dataset. |
| `04_demo_queries.sql` | Useful demo queries. |
| `05_enhance_realistic_poc_data.sql` | Realistic names, banks, branches, channels, RRN/STAN, fund-trail table support. |
| `06_poc_showcase_data.sql` | Presentation-ready `USR-2001` data and clean demo cases. |

Core tables:

- `ftdh.Banks`
- `ftdh.Branches`
- `ftdh.Customers`
- `ftdh.Accounts`
- `ftdh.Beneficiaries`
- `ftdh.Devices`
- `ftdh.UserDeviceSessions`
- `ftdh.CustomerSecurityEvents`
- `ftdh.Transactions`
- `ftdh.OtpEvents`
- `ftdh.FraudAlerts`
- `ftdh.Complaints`
- `ftdh.FTDHCases`
- `ftdh.MakerCheckerApprovals`
- `ftdh.EvidenceBundles`
- `ftdh.EvidenceItems`
- `ftdh.FTDHApiCalls`
- `ftdh.LienRequests`
- `ftdh.FundTrailEvents`
- `ftdh.RecoveryRefunds`
- `ftdh.ComplianceEscalations`
- `ftdh.SlaEvents`
- `ftdh.EftValidationResults`
- `ftdh.AuditLog`

## Demo Scenarios Covered

- 1IBFT phishing case.
- Account takeover.
- Multiple small transfers to avoid limits.
- Unusual device, IP, and location.
- Same device used across many accounts.
- Dormant account suddenly active.
- Late-night high-value transaction.
- Failed OTP attempts followed by successful transfer.
- Full lien placed on beneficiary account.
- Partial lien due to insufficient balance.
- Lien failed because funds already withdrawn.
- Lien rejected because beneficiary account is closed/frozen.
- Lien released after false-positive investigation.
- Recovered funds refunded to originator.
- Escalation to supervisor/compliance/legal.
- Complaint acknowledgement within 48 hours.
- Breached complaint acknowledgement SLA.
- EFT regulatory field validation.
- Flagged amount trail and downstream bank handoff.

## Showcase Users

| User | Scenario |
| --- | --- |
| `USR-1001` | 1IBFT phishing with full lien, recovery, and refund. |
| `USR-1002` | Account takeover with partial lien and supervisor escalation. |
| `USR-1003` | Multiple small transfers, lien failed because funds withdrawn. |
| `USR-1004` | Unusual device/IP/location, lien rejected due closed/frozen beneficiary. |
| `USR-1005` | Same suspicious device across many users, compliance/legal escalation. |
| `USR-1006` | Dormant account activity, lien released after false positive. |
| `USR-1007` | Late-night high-value transfer with breached acknowledgement SLA. |
| `USR-1008` | Failed OTP attempts followed by successful transfer. |
| `USR-2001` | Presentation-ready customer with normal history, unfiled FTDH, downstream fund trail, failed lien, frozen-beneficiary case. |

## Recommended Demo Path

Search for:

```text
USR-2001
```

Use these transactions:

| Transaction | Demo Point |
| --- | --- |
| `TXN-SHOW-OPEN-FTDH` | Flagged but not filed yet. Use `AI Workflow` or `Log FTDH`. |
| `TXN-SHOW-TRAIL-001` | Primary FTDH already logged; downstream JazzCash handoff is still open in fund trail. |
| `TXN-SHOW-ATM-CASHOUT` | Lien failed because funds were withdrawn. |
| `TXN-SHOW-CLOSED-BENEF` | Lien rejected because destination account is frozen/closed. |

The cleanest agentic story:

1. Open dashboard.
2. Search `USR-2001`.
3. Click `AI Investigate`.
4. Open `TXN-SHOW-OPEN-FTDH`.
5. Click `AI Workflow`.
6. Open `TXN-SHOW-TRAIL-001`.
7. Click `AI Review`.
8. In the report, show the flagged amount trail.
9. Use `AI Workflow` or the fund-trail handoff button for the eligible downstream JazzCash hop.
10. Show the saved report JSON and `agent_runs` trace.

## Dashboard

Path:

```text
web-app/
```

Core files:

- `web-app/src/main.jsx`
- `web-app/src/styles.css`
- `web-app/server.mjs`

Dashboard features:

- Searchable customer list.
- Fraud/FTDH-only filter.
- Overview metrics.
- Charts for severity, lien status, and scenario mix.
- Account strip.
- All user transactions table.
- Report button for suspicious rows.
- Direct `Log FTDH` fallback.
- `AI Workflow` button per suspicious transaction.
- Full report page.
- Transaction trail.
- Flagged amount trail.
- Beneficiary-bank FTDH section.
- Downstream bank handoff action.
- FTDH operations timeline.
- Lien and recovery panel.
- Related flagged transactions for the selected user.
- LLM agent result panel with risk, findings, next action, references, and trace file.

## Agentic AI Layer

Core files:

- `agent/llm-agent.mjs`
- `agent/llm-client.mjs`
- `agent/cli.mjs`
- `agent/prompts/ftdh-system.md`

The LLM agent loop:

1. Receives a natural-language officer request.
2. Extracts references such as `USR-*`, `TXN-*`, `FTDH-*`, `DEV-*`.
3. Sends system prompt, user request, detected references, and tool catalog to the LLM.
4. Requires the LLM to return JSON with tool calls or a final answer.
5. Executes selected tools through `tools/registry.mjs`.
6. Feeds tool observations back to the LLM.
7. Continues until final answer or max tool rounds.
8. Saves full run trace into `agent_runs/`.

Dashboard LLM endpoint:

```text
POST /api/agent/run
```

Request examples:

```json
{
  "mode": "user-review",
  "customerNo": "USR-2001"
}
```

```json
{
  "mode": "transaction-review",
  "transactionRef": "TXN-SHOW-TRAIL-001"
}
```

```json
{
  "mode": "workflow",
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "autoApprove": true
}
```

Agent modes:

| Mode | Behavior |
| --- | --- |
| `user-review` | Investigates full user context without filing. |
| `transaction-review` | Investigates transaction/report/lien/fund trail without filing. |
| `workflow` | Runs controlled FTDH workflow with explicit demo auto-approval. |

Important governance:

- The LLM decides what tools to call.
- Tools execute the actual database/mocked FTDH actions.
- Maker/checker approval is controlled and only allowed when explicit demo auto-approval is supplied.
- Reports and traces are saved for auditability.

## Agent CLI

```powershell
node agent/cli.mjs ask show user USR-2001 with lien
node agent/cli.mjs investigate-user USR-2001
node agent/cli.mjs investigate-transaction TXN-SHOW-TRAIL-001
node agent/cli.mjs workflow TXN-SHOW-OPEN-FTDH --auto-approve
node agent/cli.mjs investigate-device DEV-SHARED-MULE-01
node agent/cli.mjs sla
node agent/cli.mjs showcase
node agent/cli.mjs export tool_outputs
node agent/cli.mjs tools
```

## Tool Layer

Core files:

- `tools/registry.mjs`
- `tools/db.mjs`
- `tools/cli.mjs`
- `tools/mcp-server.mjs`

Tool CLI:

```powershell
node tools/cli.mjs list
node tools/cli.mjs call get_user_investigation_summary customerNo=USR-2001
node tools/cli.mjs call get_ftdh_report transactionRef=TXN-SHOW-TRAIL-001
node tools/cli.mjs call generate_ftdh_report transactionRef=TXN-SHOW-OPEN-FTDH autoApprove=true
node tools/cli.mjs call log_ftdh_for_trail_bank transactionRef=TXN-SHOW-TRAIL-001 hopNo=2
```

Key tools:

- `get_users`
- `get_showcase_cases`
- `get_user_investigation_summary`
- `get_user_ibft_transactions`
- `get_user_lien_history`
- `get_transactions_by_device_fingerprint`
- `validate_eft_transaction`
- `detect_suspicious_transactions`
- `create_ftdh_case`
- `prepare_evidence_bundle`
- `record_maker_checker_decision`
- `submit_mock_ftdh_log_dispute`
- `request_lien`
- `update_lien_status`
- `track_ftdh_dispute_status`
- `generate_ftdh_report`
- `get_ftdh_report`
- `log_ftdh_for_beneficiary_bank`
- `log_ftdh_for_trail_bank`
- `check_sla_escalations`
- `export_demo_views`
- `get_tool_runtime_config`
- `get_app_config`
- `get_llm_config_status`

## MCP Server

Run:

```powershell
npm.cmd run tools:mcp
```

MCP file:

```text
tools/mcp-server.mjs
```

The MCP server exposes the same tool registry through:

- `tools/list`
- `tools/call`

This is useful when connecting the project to MCP-capable agent clients.

## Web API Endpoints

```text
GET  /api/health
GET  /api/overview
GET  /api/users?limit=250&fraudOnly=true
GET  /api/user?customerNo=USR-2001
GET  /api/device-network?deviceFingerprint=DEV-SHARED-MULE-01
GET  /api/ftdh/report?transactionRef=TXN-SHOW-TRAIL-001

POST /api/agent/run
POST /api/ftdh/report
POST /api/ftdh/bank-log
POST /api/ftdh/trail-bank-log
```

## FTDH Workflow

The workflow demonstrated by tools and agent:

1. Detect suspicious transaction.
2. Validate EFT regulatory fields.
3. Create or reuse FTDH case.
4. Prepare evidence bundle.
5. Route maker/checker approvals.
6. Submit mocked `FTDHLogDispute`.
7. Request lien from beneficiary bank.
8. Track mocked `FTDHDisputeOnToList`.
9. Inspect lien result.
10. Trace flagged amount movement.
11. Log downstream-bank FTDH handoff if funds moved onward to another bank/wallet.
12. Save JSON report and agent trace.

## Report Contents

Generated reports include:

- Customer profile.
- Account profile.
- Selected transaction.
- Transaction medium/channel/entry mode.
- Terminal ID, STAN, RRN, switch.
- Originating bank and branch.
- Beneficiary bank and branch.
- Fraud alert and risk reason.
- EFT validation results.
- FTDH case status.
- Evidence bundles.
- Maker/checker approvals.
- Mocked FTDH API calls.
- Lien requests and outcomes.
- Recovery/refund records.
- Related flagged user transactions.
- Flagged amount fund trail.
- Recommended next action.

Report output directory:

```text
tool_outputs/ftdh_reports/
```

Example reports:

- `FTDH-TXN-SHOW-TRAIL-001_report.json`
- `UNFILED-TXN-SHOW-OPEN-FTDH_report.json`
- `FTDH-TXN-SHOW-ATM-CASHOUT_report.json`
- `FTDH-TXN-SHOW-CLOSED-BENEF_report.json`
- `FTDH-TXN-SMURF-003-12_report.json`

## Related Fraudulent Transactions

The report section named "Related Fraudulent User Transactions" means:

```text
All suspicious or FTDH-related transactions for the same customer.
```

It is not the money movement trail.

Distinctions:

- `Transaction Trail`: timeline for the selected transaction and workflow events.
- `Flagged Amount Trail`: where the disputed money moved after the selected transaction.
- `Related Fraudulent User Transactions`: other flagged transactions for the same customer.

A clearer future label would be:

```text
Other Flagged Transactions For This User
```

## Agent Run Traces

LLM agent traces are written to:

```text
agent_runs/
```

Each trace includes:

- Request.
- LLM provider/model status.
- LLM plan JSON.
- Tool calls.
- Tool inputs.
- Tool result previews.
- Tool durations.
- Errors if any.
- Final officer-facing brief.

This is important for demonstrating that the workflow is agentic and auditable.

## Generated Output Folders

| Path | Meaning |
| --- | --- |
| `agent_runs/` | LLM agent traces. |
| `tool_outputs/` | General tool exports. |
| `tool_outputs/ftdh_reports/` | Generated report JSON files. |
| `demo_data_exports/` | Database execution logs and exports. |

## Current Important Implementation Notes

- The dashboard is not a chatbot; it is a compliance workstation.
- The dashboard has direct tools for fast data loading and fallback actions.
- The dashboard now also uses the real LLM agent for investigation and workflow buttons.
- LLM agent actions are not hardcoded orchestration. The LLM receives available tools and decides what to call.
- Controlled actions such as maker/checker approval and FTDH submission require explicit demo workflow context.
- Downstream-bank FTDH can be logged through `log_ftdh_for_trail_bank`.
- OpenRouter is supported through direct fetch in `agent/llm-client.mjs`.
- OpenRouter requests include `reasoning: { "enabled": true }`.
- OpenRouter max token parameter is intentionally not sent in the current code path.
- Dashboard API runs on `8791`; Vite runs on `5173`.

## Verification Commands

```powershell
node --check agent\llm-agent.mjs
node --check web-app\server.mjs
npm.cmd run web:build
```

From `web-app/`:

```powershell
npm.cmd run build
```

API smoke checks:

```powershell
Invoke-RestMethod http://127.0.0.1:8791/api/health
Invoke-RestMethod http://127.0.0.1:8791/api/user?customerNo=USR-2001
Invoke-RestMethod http://127.0.0.1:8791/api/ftdh/report?transactionRef=TXN-SHOW-TRAIL-001
```

Agent endpoint smoke check:

```powershell
$body = @{
  mode = "transaction-review"
  transactionRef = "TXN-SHOW-TRAIL-001"
  autoApprove = $false
} | ConvertTo-Json

Invoke-RestMethod http://127.0.0.1:8791/api/agent/run `
  -Method Post `
  -ContentType "application/json" `
  -Body $body
```

## Presentation Talking Points

- "This is synthetic data, but shaped like banking operations records."
- "The officer does not need to chat with a bot; they work in a dashboard."
- "The LLM agent is invoked through task buttons and produces an auditable trace."
- "Tools execute regulated actions; the LLM decides which tools to use."
- "The workflow covers complaint, dispute, lien, evidence, maker/checker, FTDH, and downstream bank handoff."
- "The fund trail shows where a flagged amount went after the first IBFT."
- "If funds move to another bank or wallet, the system can log a downstream FTDH handoff."
- "Every report and agent run is saved as JSON for audit and demo evidence."

## Safety Notes

- Never use real customer data in this POC.
- Never expose API keys in generated docs or UI.
- Treat FTDH APIs as mocked.
- Treat SBP/1LINK links as reference links, not proof of live integration.
- Do not claim this is connected to production 1LINK, SBP, or bank systems.
- This is a local demo system for agentic automation design and presentation.
