# FTDH Compliance Monitor

This is a separate React dashboard for compliance officers. It is not a chatbot.

The dashboard acts as a fast compliance workstation over the FTDH demo system:

- searchable user list
- simple user detail view with account strip and all transactions
- charts for risk severity, lien status, and fraud scenario mix
- transaction drilldown with channel, medium, branch, RRN/STAN, and cheque-clearing context
- full-page report view with transaction trail and flagged amount trail
- mocked FTDH report filing action
- beneficiary-bank FTDH logging for cross-bank IBFT
- downstream-bank FTDH logging when traced funds move onward
- maker/checker demo approval
- mocked FTDHLogDispute and FTDHDisputeOnToList tracking
- lien, recovery, refund, and exposure context
- saved JSON evidence reports

## Architecture

```text
React/Vite dashboard -> web-app/server.mjs -> tools/registry.mjs -> SQL Server demo DB
```

The dashboard uses direct tools for its primary workflow so it does not wait on the LLM for list/detail/report screens.
The `AI Investigate`, `AI Review`, and `AI Workflow` buttons call the real LLM-driven agent in `agent/llm-agent.mjs`. The model chooses tools from `tools/registry.mjs`, executes them through the agent loop, and saves the trace in `agent_runs/`.

## Run

From `web-app`:

```powershell
npm.cmd install
npm.cmd run api
npm.cmd run dev
```

Local URLs with the command above:

```text
Dashboard: http://127.0.0.1:5173
API:       http://127.0.0.1:8791
```

## Suggested Demo

Search for `USR-2001`.

- `TXN-SHOW-OPEN-FTDH` is flagged but not filed yet, so the transaction row has a live `Log FTDH` action.
- `TXN-SHOW-TRAIL-001` already has primary FTDH logged and shows a downstream JazzCash fund-trail handoff action in the report.
- `TXN-SHOW-ATM-CASHOUT` shows failed lien because funds were withdrawn.
- `TXN-SHOW-CLOSED-BENEF` shows beneficiary-bank rejection because the account is frozen/closed.

## Useful Checks

```powershell
npm.cmd run build
node server.mjs
```

API endpoints:

```text
GET  /api/health
GET  /api/overview
GET  /api/users?limit=250&fraudOnly=true
GET  /api/user?customerNo=USR-1001
GET  /api/device-network?deviceFingerprint=DEV-SHARED-MULE-01
GET  /api/ftdh/report?transactionRef=TXN-PHISH-001
POST /api/ftdh/report
POST /api/ftdh/bank-log
POST /api/ftdh/trail-bank-log
POST /api/agent/run
```
