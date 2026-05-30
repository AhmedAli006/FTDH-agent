# FTDH LLM-Driven Automation Agent

This agent is LLM-driven. The LLM receives the project FTDH system prompt, chooses tools from `tools/registry.mjs`, observes tool results, and decides the next action.

There is no rule-based workflow in the agent layer. Convenience CLI commands only translate common demo actions into natural-language requests for the LLM agent.

- investigate a user
- retrieve all IBFT/lien/FTDH context
- validate EFT fields
- prepare or track FTDH cases
- check SLA escalation status
- investigate suspicious device networks
- export demo views
- save every run trace under `agent_runs/`

## Run

```powershell
node agent/cli.mjs ask show user USR-1001 with lien
node agent/cli.mjs ask investigate TXN-OTP-008
node agent/cli.mjs ask investigate device DEV-SHARED-MULE-01
node agent/cli.mjs sla
node agent/cli.mjs showcase
```

FTDH workflow:

```powershell
node agent/cli.mjs workflow TXN-PHISH-001
```

Demo mode with maker/checker auto approval:

```powershell
node agent/cli.mjs workflow TXN-PHISH-001 --auto-approve
```

The `--auto-approve` flag is passed into the LLM prompt as explicit user permission for demo maker/checker approval. Without it, the prompt instructs the LLM not to auto-approve controlled steps.

## LLM Agent

The main LLM-driven path is:

```powershell
node agent/cli.mjs ask show user USR-1001 with lien and recommend action
```

The web dashboard also calls this same agent through:

```text
POST /api/agent/run
```

Dashboard buttons that use the LLM agent:

- `AI Investigate` on the selected user
- `AI Review` on the report page
- `AI Workflow` on a suspicious transaction or report

The project-specific system prompt is stored at:

```text
agent\prompts\ftdh-system.md
```

Configure provider/model/API keys in:

```text
config\config.local.json
```

The LLM agent asks the model for JSON tool plans, executes those tools, feeds observations back, and saves the final trace in `agent_runs\`.

## How It Uses Tools

The agent calls the same tools exposed by the CLI and MCP server:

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
- `track_ftdh_dispute_status`
- `check_sla_escalations`
- `export_demo_views`

## Run Files

Each agent action writes a JSON trace into:

```text
agent_runs\
```

The trace records every tool call, input, duration, status, and result summary.
