# FTDH Demo Tools

These tools wrap the SQL Server stored procedures and tables in a simple Node.js layer.

No npm install is required. The scripts use:

- `node`
- `sqlcmd`
- `bcp`
- the LocalDB database loaded at `(localdb)\FTDHDemoDB`

## Configuration

Primary config file:

```text
config\config.local.json
```

Safe template:

```text
config\config.example.json
```

Defaults:

```text
FTDH_SQL_SERVER=(localdb)\FTDHDemoDB
FTDH_SQL_DATABASE=FTDH_Demo
```

Optional SQL auth:

```text
FTDH_SQL_USER=<username>
FTDH_SQL_PASSWORD=<password>
```

If no SQL user is set, Windows integrated auth is used.

## CLI

List tools:

```powershell
node tools/cli.mjs list
```

Call a tool:

```powershell
node tools/cli.mjs call get_user_investigation_summary '{"customerNo":"USR-1001"}'
```

Windows-friendly form:

```powershell
node tools/cli.mjs call get_user_investigation_summary customerNo=USR-1001
```

Useful examples:

```powershell
node tools/cli.mjs call get_showcase_cases
node tools/cli.mjs call get_user_ibft_transactions customerNo=USR-1001
node tools/cli.mjs call get_user_lien_history customerNo=USR-1002
node tools/cli.mjs call get_transactions_by_device_fingerprint deviceFingerprint=DEV-SHARED-MULE-01
node tools/cli.mjs call validate_eft_transaction transactionRef=TXN-OTP-008
node tools/cli.mjs call check_sla_escalations asOf=2026-05-18T12:00:00
node tools/cli.mjs call export_demo_views outputDir=tool_outputs
```

## MCP Server

Start the lightweight MCP-style stdio server:

```powershell
node tools/mcp-server.mjs
```

It supports:

- `initialize`
- `tools/list`
- `tools/call`

The tool names are the same as the CLI tool names.

## Tool List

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
- `check_sla_escalations`
- `export_demo_views`
- `get_tool_runtime_config`
- `get_app_config`
- `get_llm_config_status`

The LLM-driven agent uses the same tool registry through:

```powershell
node agent/cli.mjs ask show user USR-1001 with lien
```
