# AGENTS.md — FTDH Agentic Compliance Automation

This file steers all AI coding agents (Codex, Claude Code, etc.) working on this project.
Read it fully before writing, editing, or deleting any code.

---

## What this project is

A synthetic proof-of-concept compliance workstation for Pakistani banking fraud operations.
It demonstrates a 1LINK-style FTDH (Fraud and Transaction Dispute Handling) workflow,
driven by an LLM agent that calls tools to investigate transactions, log disputes, manage
liens, trace funds, and generate audit reports. All data is synthetic — never real.

---

## Architecture — understand this before touching anything

```
React/Vite dashboard (port 5173)
  └── direct tool calls         → fast UI loading (user list, transaction detail, reports)
  └── POST /api/agent/run       → LLM investigation and workflow buttons

Node.js API: web-app/server.mjs (port 8791)
  └── agent/llm-agent.mjs       → LLM agent loop (plan → tool calls → brief)
  └── tools/registry.mjs        → single source of truth for all tool definitions
  └── SQL Server LocalDB        → FTDH_Demo on (localdb)\FTDHDemoDB

MCP clients
  └── tools/mcp-server.mjs      → exposes same registry via tools/list and tools/call
```

**Rule:** Every action — whether triggered from the dashboard, agent, CLI, or MCP — must
go through `tools/registry.mjs`. Never add direct DB calls in route handlers or components.

---

## Folder responsibilities

| Path | What goes here |
|---|---|
| `agent/` | LLM loop, CLI, prompts, LLM provider client only |
| `agent/prompts/` | System prompts for the LLM brain |
| `agent_runs/` | Auto-generated trace JSON — never edit manually |
| `config/` | App, DB, LLM config only. No logic. |
| `database/` | SQL scripts only. Schema, procedures, seed data. |
| `tools/` | Tool registry, DB access, MCP server, CLI |
| `tool_outputs/` | Auto-generated reports — never edit manually |
| `web-app/` | React components and Node API server only |

---

## Database rules

- Schema prefix is always `ftdh.` — never omit it in SQL
- Never UPDATE or DELETE from `ftdh.AuditLog` — it is append-only
- All writes must insert a corresponding row into `ftdh.AuditLog`
- Stored procedures live in `database/02_stored_procedures.sql`
- Seed data changes go in a new numbered file (e.g. `07_your_change.sql`), never edit existing seeds
- LocalDB instance: `(localdb)\FTDHDemoDB`, database: `FTDH_Demo`

Core tables to know:
`ftdh.Customers`, `ftdh.Accounts`, `ftdh.Transactions`, `ftdh.FraudAlerts`,
`ftdh.FTDHCases`, `ftdh.EvidenceBundles`, `ftdh.EvidenceItems`,
`ftdh.LienRequests`, `ftdh.FundTrailEvents`, `ftdh.MakerCheckerApprovals`,
`ftdh.FTDHApiCalls`, `ftdh.AuditLog`, `ftdh.SlaEvents`, `ftdh.EftValidationResults`

---

## Tool registry rules

File: `tools/registry.mjs`

- Every tool must have: `name`, `description`, `parameters` (JSON Schema), `execute(args)` function
- Tag each tool as `readonly: true` or `readonly: false` — investigation mode must only call readonly tools
- Tool descriptions must be written for an LLM — clear, specific, state what the tool returns
- Never throw unhandled exceptions in `execute()` — return `{ error: '...' }` instead
- Tool output must be serialisable JSON — no class instances, no circular refs

---

## Agent rules

File: `agent/llm-agent.mjs`

- The LLM decides which tools to call — never hardcode a tool call sequence
- Maker/checker approval and FTDH submission require explicit `autoApprove: true` in the request — never auto-approve silently
- Every agent run must write a trace to `agent_runs/` as `{mode}-{ref}-{timestamp}.json`
- The trace must include: request, LLM plan, each tool call with inputs/outputs/duration, final brief
- Max tool call iterations per run: 15 — exit gracefully with a partial brief if exceeded
- Final brief format must be: `FINDING → ACTIONS TAKEN → NEXT STEPS → RISK FLAGS`

---

## LLM provider rules

File: `agent/llm-client.mjs`, config: `config/config.local.json`

Supported providers: `openai`, `openrouter`, `azureOpenAI`, `anthropic`, `local`

- Never hardcode an API key anywhere in source — use `apiKeyEnv` pointing to an env var
- `get_app_config` must mask all secrets before returning config to tools or the dashboard
- OpenRouter requests must include `reasoning: { "enabled": true }`
- OpenRouter must NOT send a `max_tokens` parameter (current intentional behaviour — do not change)

---

## Web API rules

File: `web-app/server.mjs`

Existing endpoints — do not rename or remove:
```
GET  /api/health
GET  /api/overview
GET  /api/users
GET  /api/user
GET  /api/device-network
GET  /api/ftdh/report
POST /api/agent/run
POST /api/ftdh/report
POST /api/ftdh/bank-log
POST /api/ftdh/trail-bank-log
```

When adding new endpoints:
- GET for reads, POST for writes — no exceptions
- Always validate required params and return `{ error: '...' }` with HTTP 400 on missing params
- Log every POST action to `ftdh.AuditLog`

---

## React dashboard rules

Directory: `web-app/src/`

- This is a compliance workstation, not a chatbot — no conversational UI
- Keep AI output in structured cards, not raw text blocks
- Every LLM agent action must show a loading state and a post-action summary of what changed
- The three AI buttons (`AI Investigate`, `AI Review`, `AI Workflow`) call `POST /api/agent/run` — do not convert them to direct tool calls
- Risk and urgency must be visually obvious — use red/amber/green status indicators consistently
- Never expose raw JSON from agent traces directly in the UI — parse and render structured fields

---

## UX priorities (apply when building any UI feature)

1. Compliance officers are time-pressured — every screen must answer "what do I do next?" immediately
2. Lien windows close — always show time-since-transaction on flagged transaction cards
3. Fund trails must be scannable in under 5 seconds — use a node/hop layout, not a data table
4. Maker/checker flow must show clearly: who submitted, who needs to approve, SLA deadline
5. Risk score (0–100) should be visible on every transaction row without clicking into it

---

## What good output looks like

When the agent returns an investigation brief, it must follow this structure:

```
FINDING
  One sentence verdict: SUSPICIOUS / CLEAN / NEEDS REVIEW
  Key evidence: amounts, timestamps, device, account, flags

ACTIONS TAKEN
  Bulleted list of tool calls made and what each changed

NEXT STEPS
  Ranked list — most urgent first
  Each step names the tool or UI action the officer should take

RISK FLAGS
  SLA deadlines at risk
  Lien window status
  Missing evidence or incomplete fields
```

---

## Demo integrity rules

- All data is synthetic — never import or reference real customer, bank, or SBP data
- Never claim the system is connected to live 1LINK, SBP, or production bank APIs
- FTDH API calls are mocked — `ftdh.FTDHApiCalls` stores simulated request/response pairs
- The recommended demo path starts with `USR-2001` — keep this user's data clean and consistent
- Do not modify showcase transactions: `TXN-SHOW-OPEN-FTDH`, `TXN-SHOW-TRAIL-001`, `TXN-SHOW-ATM-CASHOUT`, `TXN-SHOW-CLOSED-BENEF`

---

## Showcase users — do not break these

| User | Scenario |
|---|---|
| USR-1001 | 1IBFT phishing, full lien, recovery, refund |
| USR-1002 | Account takeover, partial lien, supervisor escalation |
| USR-1003 | Smurfing, lien failed — funds withdrawn |
| USR-1004 | Unusual device/IP/location, lien rejected — frozen beneficiary |
| USR-1005 | Shared mule device across many accounts, legal escalation |
| USR-1006 | Dormant account activation, lien released — false positive |
| USR-1007 | Late-night high-value transfer, breached SLA |
| USR-1008 | Failed OTP then successful transfer |
| USR-2001 | Presentation-ready — primary demo user, keep data intact |

---

## Before submitting any change, verify

- [ ] `node --check agent/llm-agent.mjs` passes
- [ ] `node --check web-app/server.mjs` passes
- [ ] `npm run web:build` from project root succeeds
- [ ] Any new tool is registered in `tools/registry.mjs` with `readonly` tag
- [ ] Any DB change has a corresponding `ftdh.AuditLog` insert
- [ ] No API keys or secrets appear anywhere in the diff
- [ ] Showcase user `USR-2001` data is untouched
- [ ] Demo transactions `TXN-SHOW-*` are untouched
