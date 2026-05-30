# Tools Code Walkthrough

Generated: 2026-05-26  
Primary source file: `tools/registry.mjs`  
Supporting files:

- `tools/db.mjs`
- `tools/cli.mjs`
- `tools/mcp-server.mjs`
- `database/02_stored_procedures.sql`

This file explains the actual code structure behind each tool. The earlier `TOOLS_DEEP_DIVE.md` explains what each tool means from a product and banking point of view. This file explains how the JavaScript code is written and how each handler works internally.

---

## 1. Mental Model Of `tools/registry.mjs`

`tools/registry.mjs` is the central tool registry.

It does four jobs:

1. Imports database/config helpers.
2. Defines private helper functions.
3. Defines tool handler functions.
4. Exports `toolDefinitions`, `listTools()`, and `callTool()`.

The structure is roughly:

```text
imports
helper functions
read-only tool handlers
write/action tool handlers
report builder helpers
report/action tool handlers
config/audit tool handlers
toolDefinitions array
toolsByName map
readonlyToolNames set
listTools()
callTool()
```

The dashboard, agent, CLI, and MCP server do not import individual handler functions. They call:

```js
callTool("tool_name", input)
```

That keeps the entrypoint consistent.

---

## 2. Imports At The Top

`tools/registry.mjs` starts with:

```js
import path from "node:path";
```

This is used for file path creation, especially report/export output paths.

It imports database helpers from `tools/db.mjs`:

```js
executeSql
queryJson
queryOne
sqlLiteral
sqlNumber
writeJsonFile
getConfig
```

What each one does:

| Import | Used for |
| --- | --- |
| `executeSql` | Run SQL/procedure statements that may write. |
| `queryJson` | Run SQL queries that return JSON arrays. |
| `queryOne` | Run SQL query and return first object. |
| `sqlLiteral` | Convert JS value into safe SQL literal. |
| `sqlNumber` | Validate and format numeric SQL values. |
| `writeJsonFile` | Save report/export files. |
| `getConfig` | Return masked DB runtime config. |

It imports config helpers:

```js
getConfigPath
getPublicConfig
```

These are used by `get_app_config`.

It imports:

```js
getLlmConfigStatus
```

This powers the `get_llm_config_status` tool.

---

## 3. Database Execution Code In `tools/db.mjs`

Before understanding tools, understand the DB wrapper.

### 3.1 `runProcess(command, args, options)`

This is the low-level shell runner.

It uses:

```js
spawnSync(...)
```

It:

1. Runs a process.
2. Captures stdout/stderr.
3. Throws if the process fails.
4. Returns stdout if successful.

### 3.2 `runSqlcmd(args)`

This wraps `sqlcmd` inside PowerShell.

Why PowerShell?

The project had LocalDB/ODBC issues when spawning `sqlcmd` directly from Node. The wrapper builds an encoded PowerShell command and calls `sqlcmd` from there.

The rough flow:

```text
build PowerShell script
encode as UTF-16LE base64
run powershell.exe -EncodedCommand
inside PowerShell, run sqlcmd with args
return stdout
```

### 3.3 `runSqlcmdWithSql(args, sql)`

This writes SQL text to a temporary `.sql` file, then runs:

```text
sqlcmd -i temp-file.sql
```

Why use a file?

It avoids quoting problems for large SQL strings and multi-line stored procedure blocks.

### 3.4 `executeSql(sql)`

Used for writes/procedure calls.

It prepends:

```sql
SET NOCOUNT ON;
```

Then runs SQL through `sqlcmd`.

### 3.5 `queryJson(sql)`

Used for reads.

The registry queries usually end with:

```sql
FOR JSON PATH, INCLUDE_NULL_VALUES;
```

`queryJson`:

1. Runs SQL.
2. Removes BOM if present.
3. Removes blank lines and row-count messages.
4. Joins output into one JSON string.
5. Parses with `JSON.parse`.
6. Returns an array.

### 3.6 `queryOne(sql)`

Runs `queryJson(sql)` and returns:

```js
rows[0] || null
```

Use this when the query should return one object.

---

## 4. Registry Helper Functions

These helpers are not directly exposed as tools, but many tools depend on them.

---

## 4.1 `intValue(value, fallback = 100)`

### Purpose

Validates integer-like inputs such as `limit` and `minimumRiskScore`.

### Code Logic

1. If value is missing, return fallback.
2. Parse value as integer.
3. If not finite or less than 1, throw.
4. Return parsed integer.

### Used By

- `getUsers`
- `detectSuspiciousTransactions`

### Why It Matters

SQL `TOP (${limit})` needs a safe positive integer. This helper prevents weird values such as:

```text
abc
-10
0
```

---

## 4.2 `customerDeclare(input)`

### Purpose

Builds a reusable SQL block that resolves a customer into `@CustomerId`.

### Inputs It Reads

- `input.customerId`
- `input.customerNo`
- `input.searchText`

### Code Logic

It returns SQL text that:

1. Declares `@CustomerId`, `@CustomerNo`, and `@SearchText`.
2. If `customerId` is missing but `customerNo` exists, it looks up customer by `CustomerNo`.
3. If still missing and `searchText` exists, it searches by customer number, name, or masked phone.
4. If still missing, throws `Customer not found.`

### Used By

- `getUserIbftTransactions`
- `getUserLienHistory`
- `getUserInvestigationSummary`

### Important Detail

It returns SQL text, not data. Other functions embed it inside their SQL template:

```js
queryJson(`
${customerDeclare(input)}

SELECT ...
`);
```

---

## 4.3 `resolveTransactionId(input)`

### Purpose

Converts either `transactionId` or `transactionRef` into internal numeric `TransactionId`.

### Code Logic

1. Declare `@TransactionId`.
2. Declare `@TransactionRef`.
3. If ID is missing and ref exists, select ID from `ftdh.Transactions`.
4. If still missing, throw `Transaction not found.`
5. Return `{ transactionId }` as JSON.
6. `queryOne` parses it and JS returns `row.transactionId`.

### Used By

- `validateEftTransaction`
- `generateFtdhReport`
- `resolveReportTransactionId`

### Why It Exists

Humans and UI usually use `TXN-*` references. Database procedures often need numeric IDs. This helper bridges that gap.

---

## 4.4 `resolveCaseId(input)`

### Purpose

Converts either `caseId` or `caseNo` into internal numeric `CaseId`.

### Code Logic

Same pattern as `resolveTransactionId`:

1. Use `caseId` if supplied.
2. Else look up by `caseNo`.
3. Throw if missing.
4. Return numeric `caseId`.

### Used By

- `prepareEvidenceBundle`
- `recordMakerCheckerDecision`
- `submitMockFtdhLogDispute`
- `requestLien`
- `trackFtdhDisputeStatus`

---

## 4.5 `getCasePackageByCaseId(caseId)`

### Purpose

Returns a compact case package after case-level write actions.

### Code Logic

It builds:

```js
caseSql
childSql(tableName, orderColumn)
```

Then returns:

```js
{
  case: queryOne(caseSql),
  approvals: queryJson(childSql("MakerCheckerApprovals", "ApprovalId")),
  apiCalls: queryJson(childSql("FTDHApiCalls", "ApiCallId")),
  evidenceBundles: queryJson(childSql("EvidenceBundles", "EvidenceBundleId")),
  lienRequests: queryJson(childSql("LienRequests", "LienRequestId")),
  recoveryRefunds: queryJson(childSql("RecoveryRefunds", "RecoveryId"))
}
```

### Used By

Most case workflow tools after they mutate state.

### Why It Matters

After a write, caller usually wants updated case state immediately. This helper avoids duplicating the same joins in many functions.

---

# Read-Only Tool Handler Code

---

## 5. `getShowcaseCases()`

Tool name:

```text
get_showcase_cases
```

### Code Shape

```js
function getShowcaseCases() {
  return queryJson(`SELECT ... FOR JSON PATH`);
}
```

### How The Code Works

This function directly returns the output of one SQL query.

The query:

1. Starts from `ftdh.Transactions t`.
2. Joins `ftdh.Customers c`.
3. Left joins origin and beneficiary branches.
4. Left joins fraud alerts.
5. Left joins FTDH cases.
6. Left joins lien requests.
7. Left joins recovery/refunds.
8. Filters out normal scenarios.
9. Orders by scenario and transaction time.
10. Returns JSON.

### Key Filter

```sql
WHERE t.ScenarioCode IS NOT NULL
  AND t.ScenarioCode NOT IN (N'NORMAL', N'NORMAL_HISTORY')
```

### Return Shape

Array of showcase transaction rows.

### Important Code Point

There is no input validation because the tool accepts no inputs.

---

## 6. `getUsers(input = {})`

Tool name:

```text
get_users
```

### Code Shape

```js
function getUsers(input = {}) {
  const limit = intValue(input.limit, 250);
  const searchFilter = input.searchText ? `AND (...)` : "";
  const fraudOnlyFilter = input.fraudOnly === false || input.fraudOnly === "false"
    ? ""
    : "AND (...)";

  return queryJson(`WITH ... SELECT TOP (${limit}) ...`);
}
```

### Step-By-Step Code Logic

1. Validate `limit` using `intValue`.
2. Build `searchFilter` only if `searchText` exists.
3. Build `fraudOnlyFilter`.
4. Run a SQL query with several CTEs:
   - `accountAgg`
   - `txAgg`
   - `alertAgg`
   - `caseAgg`
5. Select customer plus summary metrics.
6. Sort by fraud count, risk, FTDH count, last IBFT, customer ID.

### Dynamic SQL Pieces

The code safely interpolates:

- `limit` after integer validation.
- `searchText` through `sqlLiteral`.

### Interesting Implementation Detail

`fraudOnly` accepts boolean `false` and string `"false"`.

Why?

Query params from HTTP often arrive as strings.

### Return Shape

Array of customer summary objects.

---

## 7. `getUserIbftTransactions(input = {})`

Tool name:

```text
get_user_ibft_transactions
```

### Code Shape

```js
function getUserIbftTransactions(input = {}) {
  const directionFilter = ...
  const fromFilter = ...
  const toFilter = ...
  const accountFilter = ...
  const transactionTypeFilter = ...

  return queryJson(`
    ${customerDeclare(input)}
    SELECT ...
  `);
}
```

### Step-By-Step Code Logic

1. Create optional SQL filter for `direction`.
2. Create optional SQL filter for `fromDate`.
3. Create optional SQL filter for `toDate`.
4. Create optional SQL filter for `accountId`.
5. Decide whether to include only IBFT transactions.
6. Embed `customerDeclare(input)` to resolve `@CustomerId`.
7. Select transaction rows and enriched context.

### Customer Role Logic

The query computes:

```sql
CASE
  WHEN t.OriginatorCustomerId = @CustomerId THEN 'Originator'
  WHEN EXISTS (...) THEN 'Beneficiary'
  ELSE 'Related'
END AS UserRoleInTransaction
```

This tells the UI/agent whether the customer sent or received the transaction.

### Important Joins

- Originator bank and beneficiary bank.
- Originator branch and beneficiary branch.
- Device/session.
- Fraud alert.
- FTDH case.
- Lien.
- Refund.

### Return Shape

Array of enriched transaction rows.

---

## 8. `getUserLienHistory(input = {})`

Tool name:

```text
get_user_lien_history
```

### Code Shape

```js
function getUserLienHistory(input = {}) {
  return queryJson(`
    ${customerDeclare(input)}
    SELECT ...
  `);
}
```

### Step-By-Step Code Logic

1. Resolve `@CustomerId` through `customerDeclare`.
2. Start from `ftdh.FTDHCases`.
3. Join customer and transaction.
4. Left join lien requests.
5. Left join recovery/refunds.
6. Filter by `fc.CustomerId = @CustomerId`.
7. Order newest case/lien first.

### Return Shape

Array of lien/recovery/refund history objects.

---

## 9. `getTransactionsByDeviceFingerprint(input = {})`

Tool name:

```text
get_transactions_by_device_fingerprint
```

### Code Shape

```js
function getTransactionsByDeviceFingerprint(input = {}) {
  if (!input.deviceFingerprint) throw new Error(...);

  return queryJson(`SELECT ... WHERE d.DeviceFingerprint = ...`);
}
```

### Step-By-Step Code Logic

1. Validate `deviceFingerprint` exists.
2. Query device sessions.
3. Join customer.
4. Join transactions from that session.
5. Join fraud alerts and FTDH cases.
6. Use a subquery `dc` to count distinct customers per device.

### Important Subquery

The subquery:

```sql
SELECT DeviceId, COUNT(DISTINCT CustomerId) AS DistinctCustomersOnDevice
FROM UserDeviceSessions
GROUP BY DeviceId
```

This shows shared-device risk.

### Return Shape

Array of customer/session/transaction rows for one device fingerprint.

---

## 10. `getUserInvestigationSummary(input = {})`

Tool name:

```text
get_user_investigation_summary
```

### Code Shape

This is one of the larger read-only handlers.

```js
function getUserInvestigationSummary(input = {}) {
  const customer = queryOne(...);
  if (!customer) throw new Error(...);
  const byCustomerId = { customerId: customer.CustomerId };

  const accounts = queryJson(...);
  const ibftSummary = queryOne(...);
  const fraudAlerts = queryJson(...);
  const cases = queryJson(...);
  const deviceSessions = queryJson(...);
  const otpEvents = queryJson(...);
  const securityEvents = queryJson(...);
  const escalations = queryJson(...);
  const auditTrail = queryJson(...);

  return {
    customer,
    accounts,
    ibftSummary,
    ibftTransactions: getUserIbftTransactions(...),
    fraudAlerts,
    cases,
    lienHistory: getUserLienHistory(...),
    deviceSessions,
    otpEvents,
    securityEvents,
    escalations,
    auditTrail
  };
}
```

### Step-By-Step Code Logic

1. Resolve and fetch the customer.
2. Throw if not found.
3. Store `byCustomerId` so later calls use numeric ID instead of re-search text.
4. Query accounts.
5. Query IBFT summary totals.
6. Query fraud alerts.
7. Query FTDH cases and complaint/lien/recovery context.
8. Query device sessions.
9. Query OTP events.
10. Query security events.
11. Query escalations.
12. Query audit trail for the user’s FTDH/fraud/lien entities.
13. Also call `getUserIbftTransactions`.
14. Also call `getUserLienHistory`.
15. Return one large object.

### Important Design Choice

The function does many smaller SQL queries instead of one huge query.

That makes the returned JSON easier to structure:

```js
{
  customer: {},
  accounts: [],
  ibftSummary: {},
  ibftTransactions: [],
  fraudAlerts: [],
  ...
}
```

### Return Shape

One object with nested arrays/objects.

---

# Write Tool Handler Code

---

## 11. `validateEftTransaction(input = {})`

Tool name:

```text
validate_eft_transaction
```

### Code Shape

```js
function validateEftTransaction(input = {}) {
  const transactionId = resolveTransactionId(input);

  executeSql(`
    EXEC ftdh.usp_ValidateEFTTransactionFields ...
  `);

  return {
    transactionId,
    results: queryJson(`SELECT ... FROM EftValidationResults ...`)
  };
}
```

### Step-By-Step Code Logic

1. Resolve internal transaction ID.
2. Execute the validation stored procedure.
3. Pass `@PersistResults = 1`.
4. Query `ftdh.EftValidationResults` for that transaction.
5. Return transaction ID and validation result rows.

### Stored Procedure

```text
ftdh.usp_ValidateEFTTransactionFields
```

### Why It Writes

Even though validation sounds like a read, it persists validation rows. Therefore the tool is `readonly: false`.

---

## 12. `detectSuspiciousTransactions(input = {})`

Tool name:

```text
detect_suspicious_transactions
```

### Code Shape

```js
function detectSuspiciousTransactions(input = {}) {
  const minimumRiskScore = intValue(input.minimumRiskScore, 60);
  const limit = intValue(input.limit, 50);
  const agentName = input.agentName || "FraudTriageAgent";

  executeSql(`EXEC ftdh.usp_DetectSuspiciousTransactions ...`);

  return queryJson(`SELECT TOP (${limit}) ... FROM FraudAlerts ...`);
}
```

### Step-By-Step Code Logic

1. Validate/normalize minimum risk score.
2. Validate/normalize return limit.
3. Default `agentName`.
4. Execute fraud detection procedure.
5. Query recent fraud alerts.
6. Return alert rows enriched with customer and transaction details.

### Stored Procedure

```text
ftdh.usp_DetectSuspiciousTransactions
```

### Why It Writes

The detection procedure may create/update fraud alert records, so the tool is not readonly.

---

## 13. `createFtdhCase(input = {})`

Tool name:

```text
create_ftdh_case
```

### Code Shape

```js
function createFtdhCase(input = {}) {
  executeSql(`EXEC ftdh.usp_CreateFTDHCaseFromTransaction ...`);

  const caseRow = queryOne(`SELECT fc.CaseId ...`);

  return getCasePackageByCaseId(caseRow.CaseId);
}
```

### Step-By-Step Code Logic

1. Calls stored procedure using either `transactionId` or `transactionRef`.
2. Procedure creates or reuses case.
3. Query finds `CaseId` for the transaction.
4. Return case package through `getCasePackageByCaseId`.

### Stored Procedure

```text
ftdh.usp_CreateFTDHCaseFromTransaction
```

### Important Detail

This handler does not call `resolveTransactionId` first. It passes both possible inputs to the stored procedure:

```sql
@TransactionId = ...
@TransactionRef = ...
```

The procedure handles resolution.

---

## 14. `prepareEvidenceBundle(input = {})`

Tool name:

```text
prepare_evidence_bundle
```

### Code Shape

```js
function prepareEvidenceBundle(input = {}) {
  const caseId = resolveCaseId(input);
  executeSql(`EXEC ftdh.usp_PrepareEvidenceBundle ...`);
  return getCasePackageByCaseId(caseId);
}
```

### Step-By-Step Code Logic

1. Resolve `caseId`.
2. Execute evidence procedure.
3. Return refreshed case package.

### Stored Procedure

```text
ftdh.usp_PrepareEvidenceBundle
```

---

## 15. `recordMakerCheckerDecision(input = {})`

Tool name:

```text
record_maker_checker_decision
```

### Code Shape

```js
function recordMakerCheckerDecision(input = {}) {
  executeSql(`EXEC ftdh.usp_RecordMakerCheckerDecision ...`);
  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}
```

### Step-By-Step Code Logic

1. Pass case number, role, approver, decision, and comments to stored procedure.
2. Resolve case ID from case number after the update.
3. Return updated case package.

### Stored Procedure

```text
ftdh.usp_RecordMakerCheckerDecision
```

### Important Code Detail

The tool schema restricts:

```text
approvalRole = Maker | Checker
decision = Approved | Rejected
```

That helps the LLM and CLI pass valid values.

---

## 16. `submitMockFtdhLogDispute(input = {})`

Tool name:

```text
submit_mock_ftdh_log_dispute
```

### Code Shape

```js
function submitMockFtdhLogDispute(input = {}) {
  executeSql(`EXEC ftdh.usp_SubmitMockFTDHLogDispute ...`);
  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}
```

### Step-By-Step Code Logic

1. Execute submission procedure.
2. Pass default agent name if none provided.
3. Resolve case ID.
4. Return case package.

### Stored Procedure

```text
ftdh.usp_SubmitMockFTDHLogDispute
```

### Important Behavior

The stored procedure enforces checker approval before submission.

---

## 17. `requestLien(input = {})`

Tool name:

```text
request_lien
```

### Code Shape

```js
function requestLien(input = {}) {
  const amountSql = input.requestedAmount === undefined ? "NULL" : sqlNumber(input.requestedAmount);

  executeSql(`EXEC ftdh.usp_RequestLien ...`);

  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}
```

### Step-By-Step Code Logic

1. If requested amount is missing, pass SQL `NULL`.
2. If requested amount exists, validate with `sqlNumber`.
3. Execute lien procedure.
4. Return updated case package.

### Stored Procedure

```text
ftdh.usp_RequestLien
```

### Important Code Detail

Passing `NULL` lets SQL procedure default to transaction amount.

---

## 18. `updateLienStatus(input = {})`

Tool name:

```text
update_lien_status
```

### Code Shape

```js
function updateLienStatus(input = {}) {
  executeSql(`EXEC ftdh.usp_UpdateLienStatus ...`);

  const row = queryOne(`
    SELECT CaseId
    FROM LienRequests
    WHERE LienRequestId = ...
  `);

  return getCasePackageByCaseId(row.CaseId);
}
```

### Step-By-Step Code Logic

1. Execute lien status procedure.
2. Pass lien request ID.
3. Pass status string.
4. Pass optional lien amount.
5. Pass optional failure reason.
6. Look up parent `CaseId` for the lien.
7. Return updated case package.

### Stored Procedure

```text
ftdh.usp_UpdateLienStatus
```

### Important Code Detail

Like `requestLien`, it passes `NULL` for amount when `input.lienAmount` is undefined.

---

## 19. `trackFtdhDisputeStatus(input = {})`

Tool name:

```text
track_ftdh_dispute_status
```

### Code Shape

```js
function trackFtdhDisputeStatus(input = {}) {
  executeSql(`EXEC ftdh.usp_TrackMockFTDHDisputeOnToList ...`);
  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}
```

### Step-By-Step Code Logic

1. Execute tracking procedure.
2. Use default `FTDHStatusAgent` if no agent name is provided.
3. Return updated case package.

### Stored Procedure

```text
ftdh.usp_TrackMockFTDHDisputeOnToList
```

---

# Report Builder Code

The report builder is the densest part of `tools/registry.mjs`. It powers:

- `get_ftdh_report`
- `generate_ftdh_report`
- `log_ftdh_for_beneficiary_bank`
- `log_ftdh_for_trail_bank`

---

## 20. `resolveReportTransactionId(input = {})`

### Purpose

Finds the transaction ID for report generation.

### Code Logic

1. If `transactionId` or `transactionRef` exists, use `resolveTransactionId`.
2. Else require `caseNo`.
3. Look up `TransactionId` from `ftdh.FTDHCases`.
4. Throw if case not found.

### Why It Exists

Reports can be opened by transaction or by case.

---

## 21. `transactionReportRow(transactionId)`

### Purpose

Returns a single rich transaction object.

### Code Logic

The SQL:

1. Starts from `ftdh.Transactions`.
2. Joins customer.
3. Joins originator account.
4. Joins originator and beneficiary banks.
5. Joins originator and beneficiary branches.
6. Joins device/session.
7. Joins fraud alert.
8. Joins FTDH case.
9. Filters by transaction ID.

If no row is found, it throws:

```text
Transaction not found.
```

### Used By

- `buildFtdhReport`
- `logFtdhForBeneficiaryBank`
- `logFtdhForTrailBank`

---

## 22. `caseReportRow(transactionId)`

### Purpose

Returns the FTDH case row for a transaction, enriched with transaction and bank/branch fields.

### Code Logic

The query starts from `ftdh.FTDHCases`, joins the original transaction and bank/branch fields, then filters by `TransactionId`.

It can return `null` if the transaction has no FTDH case yet.

---

## 23. `reportChildRows(tableName, orderColumn, caseId)`

### Purpose

Generic helper for child tables of a case.

### Code Logic

If no case ID:

```js
return [];
```

Otherwise:

```sql
SELECT *
FROM FTDH_Demo.ftdh.${tableName}
WHERE CaseId = ...
ORDER BY ${orderColumn}
FOR JSON PATH
```

### Used For

- `MakerCheckerApprovals`
- `FTDHApiCalls`
- `EvidenceBundles`
- `LienRequests`
- `RecoveryRefunds`

### Safety Note

`tableName` and `orderColumn` are not user inputs. They are hardcoded by the report builder.

---

## 24. `getFundTrail(transactionId)`

### Purpose

Returns fund-trail hop rows for one source transaction.

### Code Logic

It queries `ftdh.FundTrailEvents`, left joins from/to bank and branch tables, computes `IsCrossBankHop`, and orders by `HopNo`.

### Used By

- `buildFtdhReport`
- report UI fund trail
- downstream bank handoff logic

---

## 25. `reportTimeline(transaction, caseRow, details)`

### Purpose

Builds the human-readable transaction timeline shown in reports.

### Input Pieces

- `transaction`
- `caseRow`
- `details.alert`
- `details.securityEvents`
- `details.otpEvents`
- `details.approvals`
- `details.apiCalls`
- `details.lienRequests`
- `details.fundTrail`
- `details.recoveryRefunds`

### Code Logic

It creates an array called `timeline`.

It pushes events for:

1. Original transaction.
2. Security events.
3. OTP events.
4. Fraud alert.
5. FTDH case.
6. Maker/checker approvals.
7. FTDH API calls.
8. Lien requests.
9. Fund trail hops.
10. Recovery/refunds.

Then it:

```js
return timeline
  .filter((item) => item.at)
  .sort((a, b) => new Date(a.at).getTime() - new Date(b.at).getTime());
```

### Why This Is Useful

The database stores events in many tables. The UI needs one ordered timeline.

---

## 26. `buildFtdhReport(input = {}, options = {})`

### Purpose

Builds the full report object.

### Code Shape

```js
function buildFtdhReport(input = {}, options = {}) {
  const transactionId = resolveReportTransactionId(input);
  const transaction = transactionReportRow(transactionId);
  const caseRow = caseReportRow(transactionId);
  ...
  const report = { ... };
  const reportFile = options.writeReport ? writeJsonFile(...) : null;
  return { summary fields, reportFile, report };
}
```

### Step-By-Step Code Logic

1. Resolve transaction ID.
2. Load transaction report row.
3. Load case row if present.
4. Determine `caseId`.
5. Determine `customerId`.
6. Determine whether transaction is cross-bank.
7. Load customer profile.
8. Load account profile.
9. Load fraud alert.
10. Load EFT validation rows.
11. Load approvals.
12. Load API calls.
13. Load evidence bundles.
14. Load lien requests.
15. Load recovery/refunds.
16. Load audit trail for case/lien entities.
17. Load raw fund trail.
18. Adjust fund trail if first hop is already covered by primary FTDH.
19. Load OTP events.
20. Load nearby security events.
21. Load related fraudulent transactions for the user.
22. Load lien history.
23. Build `details`.
24. Build `transactionTrail`.
25. Compute beneficiary-bank handoff eligibility.
26. Compute flagged amount trail totals.
27. Compute loggable downstream hops.
28. Build `bankFtdh`.
29. Build `recommendedAction`.
30. Build `mockedOperations`.
31. If `options.writeReport` is true, write report JSON.
32. Return summary plus full report.

### Fund Trail Adjustment Logic

If:

- Hop number is 1.
- Hop destination bank is the original beneficiary bank.
- Primary case already has `ExternalFtdhDisputeId`.

Then the code marks that hop as already covered:

```js
CanLogFtdh: false
ExternalFtdhDisputeId: existing case external reference
```

This prevents showing an unnecessary downstream handoff for the first beneficiary bank when primary FTDH is already logged.

### Report File Naming

If writing to disk:

```js
`${caseNo.replaceAll(/[^a-z0-9-]/gi, "_")}_report.json`
```

This sanitizes the case number for safe file names.

### Return Shape

```js
{
  caseNo,
  transactionRef,
  externalFtdhDisputeId,
  currentFtdhStatus,
  caseStatus,
  lienStatus,
  lienAmount,
  recoveredAmount,
  refundedAmount,
  reportFile,
  report
}
```

---

# Report and Handoff Tool Handler Code

---

## 27. `getFtdhReport(input = {})`

Tool name:

```text
get_ftdh_report
```

### Code Shape

```js
function getFtdhReport(input = {}) {
  return buildFtdhReport(input, { writeReport: false });
}
```

### Meaning

This is a thin wrapper around `buildFtdhReport`.

It does not write a JSON file.

---

## 28. `generateFtdhReport(input = {})`

Tool name:

```text
generate_ftdh_report
```

### Code Shape

```js
function generateFtdhReport(input = {}) {
  if (!input.transactionRef && !input.transactionId) throw ...

  const transactionId = resolveTransactionId(input);
  const autoApprove = input.autoApprove !== false && input.autoApprove !== "false";
  const agentName = input.agentName || "DashboardFTDHAgent";

  executeSql(`large SQL workflow block`);

  return buildFtdhReport({ ...input, transactionId }, { writeReport: true });
}
```

### Step-By-Step Code Logic

1. Require transaction reference or ID.
2. Resolve transaction ID.
3. Interpret `autoApprove`.
4. Set default agent name.
5. Execute one large SQL block.
6. In that SQL block:
   - Validate EFT fields.
   - Create FTDH case.
   - Read `@CaseId`, `@CaseNo`, `@ExternalFtdhDisputeId`.
   - Prepare evidence bundle.
   - If auto approval is enabled:
     - Approve maker.
     - Approve checker.
     - Submit mocked FTDH if not already submitted.
   - If FTDH exists and no lien exists:
     - Request lien.
   - If FTDH exists:
     - Track mocked FTDH dispute status.
7. Build full report.
8. Save report JSON because `writeReport: true`.

### Important Code Detail

`autoApprove` treats missing value as true unless explicitly false:

```js
input.autoApprove !== false && input.autoApprove !== "false"
```

So direct dashboard report generation auto-approves by default. The LLM agent still has separate governance in `agent/llm-agent.mjs`.

---

## 29. `logFtdhForBeneficiaryBank(input = {})`

Tool name:

```text
log_ftdh_for_beneficiary_bank
```

### Code Shape

```js
function logFtdhForBeneficiaryBank(input = {}) {
  const transactionId = resolveReportTransactionId(input);
  const transaction = transactionReportRow(transactionId);

  if (transaction.OriginatingBankId === transaction.BeneficiaryBankId) {
    throw new Error(...);
  }

  return generateFtdhReport({ ...input, transactionId, autoApprove: ..., agentName: ... });
}
```

### Step-By-Step Code Logic

1. Resolve transaction ID from transaction/case input.
2. Load rich transaction row.
3. Compare origin bank ID and beneficiary bank ID.
4. If same bank, reject because beneficiary-bank handoff is not needed.
5. Otherwise call `generateFtdhReport`.
6. Override agent names for beneficiary-bank workflow.

### Important Code Detail

This tool does not implement a separate workflow. It reuses `generateFtdhReport` with different agent naming.

---

## 30. `trailEventRow(transactionId, input = {})`

This helper supports `logFtdhForTrailBank`.

### Purpose

Finds one fund-trail event/hop.

### Code Logic

It builds `eventFilter`:

1. If `trailEventId` exists, filter by exact event ID.
2. Else if `hopNo` exists, filter by hop number.
3. Else default to first eligible unlogged hop:

```sql
AND fte.CanLogFtdh = 1
AND fte.ExternalFtdhDisputeId IS NULL
```

Then it queries `ftdh.FundTrailEvents` with destination bank/branch details.

---

## 31. `logFtdhForTrailBank(input = {})`

Tool name:

```text
log_ftdh_for_trail_bank
```

### Code Shape

```js
function logFtdhForTrailBank(input = {}) {
  const transactionId = resolveReportTransactionId(input);
  const event = trailEventRow(transactionId, input);

  if (!event) throw ...
  if (!event.CanLogFtdh) throw ...
  if (!event.ToBankId) throw ...

  if (!event.ExternalFtdhDisputeId) {
    const transaction = transactionReportRow(transactionId);
    if (!transaction.CaseId || !transaction.ExternalFtdhDisputeId) {
      generateFtdhReport(...);
    }
    const externalReference = ...
    executeSql(`UPDATE FundTrailEvents; INSERT FTDHApiCalls; INSERT AuditLog;`);
  }

  return buildFtdhReport(..., { writeReport: true });
}
```

### Step-By-Step Code Logic

1. Resolve source transaction ID.
2. Find requested or eligible fund-trail hop.
3. Validate that a hop exists.
4. Validate that `CanLogFtdh` is true.
5. Validate that destination bank exists.
6. If hop does not already have external FTDH reference:
   - Load transaction.
   - If primary transaction lacks case/FTDH reference, call `generateFtdhReport`.
   - Generate downstream reference:

```text
MOCK-TRAIL-FTDH-{TransactionRef}-{HopNo}
```

   - Update `ftdh.FundTrailEvents`.
   - Insert `ftdh.FTDHApiCalls` row if one does not already exist.
   - Insert `ftdh.AuditLog` row.
7. Return updated report and save it to disk.

### Important Code Detail

This is one of the few handlers that writes SQL directly instead of only calling stored procedures. It does so for the fund-trail handoff logic.

---

## 32. `checkSlaEscalations(input = {})`

Tool name:

```text
check_sla_escalations
```

### Code Shape

```js
function checkSlaEscalations(input = {}) {
  executeSql(`EXEC ftdh.usp_CheckSlaEscalations ...`);
  return queryJson(`SELECT ... FROM SlaEvents ...`);
}
```

### Step-By-Step Code Logic

1. Execute SLA procedure with optional `asOf`.
2. Pass default agent name if missing.
3. Query SLA events joined to complaints, customers, cases, and escalations.
4. Return rows ordered by due date.

### Stored Procedure

```text
ftdh.usp_CheckSlaEscalations
```

---

## 33. `exportDemoViews(input = {})`

Tool name:

```text
export_demo_views
```

### Code Shape

```js
function exportDemoViews(input = {}) {
  const outputDir = input.outputDir || "tool_outputs";
  const resolvedDir = path.resolve(outputDir);

  const files = [
    { name: "showcase_cases.json", data: getShowcaseCases() },
    ...
  ];

  return files.map((file) => ({
    file: writeJsonFile(path.join(resolvedDir, file.name), file.data),
    records: Array.isArray(file.data) ? file.data.length : 1
  }));
}
```

### Step-By-Step Code Logic

1. Determine output directory.
2. Resolve absolute path.
3. Build array of file definitions.
4. For each file:
   - Generate data using existing functions.
   - Write JSON.
   - Return file path and record count.

### Important Code Detail

This handler composes other handlers rather than writing SQL itself.

---

# Config and Audit Handler Code

---

## 34. `logDashboardAgentAction(input = {})`

Tool name:

```text
log_dashboard_agent_action
```

### Code Shape

```js
function logDashboardAgentAction(input = {}) {
  const details = [ ... ].filter(Boolean).join("; ");

  executeSql(`INSERT INTO ftdh.AuditLog ...`);

  return { logged: true, actionName, details };
}
```

### Step-By-Step Code Logic

1. Build a semicolon-separated `details` string.
2. Include mode/customer/transaction/risk/runFile when present.
3. Trim details to 1000 chars.
4. Insert into `ftdh.AuditLog`.
5. Return confirmation object.

### Important Code Detail

It always uses:

```text
EntityType = AgentRun
EntityId = 0
ActorType = Agent
ActorName = DashboardLLMAgent unless overridden
```

---

## 35. `logDashboardAction(input = {})`

Tool name:

```text
log_dashboard_action
```

### Code Shape

```js
function logDashboardAction(input = {}) {
  executeSql(`INSERT INTO ftdh.AuditLog ...`);
  return { logged: true, actionName, entityType, entityId };
}
```

### Step-By-Step Code Logic

1. Use default entity type if missing.
2. Use default entity ID `0` if missing.
3. Use default action name if missing.
4. Use default actor type `Analyst`.
5. Use default actor name `ComplianceOfficer`.
6. Trim details to 1000 chars.
7. Insert audit row.
8. Return confirmation.

### Used By

Dashboard lien endpoints in `web-app/server.mjs`.

---

## 36. `get_tool_runtime_config`

Handler:

```js
handler: getConfig
```

### Code Meaning

This tool does not have a custom wrapper function in `registry.mjs`.

It directly exposes `getConfig()` from `tools/db.mjs`.

That function returns:

```js
{ ...defaultConfig, password: defaultConfig.password ? "***" : "" }
```

So the password is masked.

---

## 37. `get_app_config`

Handler:

```js
handler: () => ({
  configPath: getConfigPath(),
  config: getPublicConfig(),
})
```

### Code Meaning

This inline handler:

1. Gets the active config path.
2. Gets public config with secrets masked.
3. Returns both in an object.

---

## 38. `get_llm_config_status`

Handler:

```js
handler: getLlmConfigStatus
```

### Code Meaning

This directly exposes `getLlmConfigStatus()` from `agent/llm-client.mjs`.

It returns provider/model/key-availability status.

---

# Tool Definition Code

---

## 39. `stringSchema` and `numberSchema`

The code defines:

```js
const stringSchema = { type: "string" };
const numberSchema = { type: "number" };
```

These are reused in `inputSchema` definitions to reduce repetition.

---

## 40. `toolDefinitions`

`toolDefinitions` is an exported array.

Each entry looks like:

```js
{
  name: "get_users",
  readonly: true,
  description: "...",
  inputSchema: { ... },
  handler: getUsers,
}
```

### Fields

| Field | Meaning |
| --- | --- |
| `name` | Public tool name used by LLM/CLI/API. |
| `readonly` | Whether investigation mode may call it. |
| `description` | Human/LLM-facing explanation. |
| `inputSchema` | JSON schema describing accepted input. |
| `handler` | JavaScript function to execute. |

### Why `description` Matters

The LLM sees this description. A vague description makes the agent choose tools badly.

---

## 41. `toolsByName`

The code builds:

```js
const toolsByName = new Map(toolDefinitions.map((tool) => [tool.name, tool]));
```

This creates fast lookup by name.

Instead of scanning the array every call, `callTool` can do:

```js
toolsByName.get(name)
```

---

## 42. `readonlyToolNames`

The code also has:

```js
const readonlyToolNames = new Set([...]);
```

This is a fallback/readability layer for readonly reporting.

`listTools()` uses:

```js
readonly: readonly ?? readonlyToolNames.has(name)
```

Meaning:

- If the tool explicitly has `readonly`, use it.
- Otherwise, check fallback set.

---

## 43. `listTools()`

### Code Shape

```js
export function listTools() {
  return toolDefinitions.map(({ name, description, inputSchema, readonly }) => ({
    name,
    description,
    inputSchema,
    readonly: readonly ?? readonlyToolNames.has(name),
  }));
}
```

### What It Does

Returns a safe catalog for:

- LLM agent.
- MCP server.
- CLI list command.

### Important Detail

It does not expose handler functions.

It exposes only metadata.

---

## 44. `callTool(name, input = {})`

### Code Shape

```js
export function callTool(name, input = {}) {
  const tool = toolsByName.get(name);
  if (!tool) {
    throw new Error(`Unknown tool: ${name}`);
  }

  return tool.handler(input || {});
}
```

### Step-By-Step Code Logic

1. Look up tool by name.
2. If missing, throw `Unknown tool`.
3. Call handler with input object.
4. If input is null/undefined, pass `{}`.
5. Return handler result.

### Important Detail

`callTool` itself does not validate JSON schema. It trusts callers and handlers. The schemas are mostly for LLM/MCP/UI guidance.

---

# CLI Code Walkthrough

---

## 45. `tools/cli.mjs`

This file exposes the registry through terminal commands.

### Imports

```js
import { callTool, listTools } from "./registry.mjs";
```

### `printHelp()`

Prints usage examples.

### `parseValue(value)`

Converts CLI string values:

| Input string | Parsed value |
| --- | --- |
| `"true"` | `true` |
| `"false"` | `false` |
| `"null"` | `null` |
| `"123"` | `123` |
| `"12.5"` | `12.5` |
| other | original string |

### `parseArgs(parts)`

Supports two argument styles.

JSON style:

```powershell
node tools\cli.mjs call get_users '{"limit":20}'
```

Key/value style:

```powershell
node tools\cli.mjs call get_users limit=20 fraudOnly=true
```

### Command Handling

The CLI reads:

```js
const [command, toolName, ...rawArgs] = process.argv.slice(2);
```

Then:

- `list` prints `listTools()`.
- `call` parses args and calls `callTool(toolName, args)`.
- unknown command throws.

---

# Practical Code Reading Guide

---

## 46. How To Trace A Dashboard Action

Example: `Approve Lien`

1. UI button in `web-app/src/main.jsx`.
2. Calls frontend function `decideLien(...)`.
3. Sends `POST /api/lien/decision`.
4. `web-app/server.mjs` validates request.
5. API calls:

```js
callTool("update_lien_status", ...)
```

6. `updateLienStatus` executes:

```text
ftdh.usp_UpdateLienStatus
```

7. API calls:

```js
callTool("get_ftdh_report", ...)
callTool("log_dashboard_action", ...)
```

8. UI receives updated report and rerenders.

---

## 47. How To Trace An LLM Tool Call

Example: LLM chooses `get_ftdh_report`.

1. `agent/llm-agent.mjs` sends tool catalog to LLM.
2. LLM returns JSON with tool call.
3. Agent normalizes tool input.
4. Agent checks readonly rules.
5. Agent calls:

```js
callTool("get_ftdh_report", input)
```

6. Registry calls `getFtdhReport`.
7. `getFtdhReport` calls `buildFtdhReport`.
8. Result goes back to agent.
9. Agent adds observation to trace.
10. LLM uses observation to decide next step or final brief.

---

## 48. How To Add A New Tool Correctly

1. Write the handler function in `tools/registry.mjs`.
2. Keep input as a simple object.
3. Use `sqlLiteral` and `sqlNumber` for SQL values.
4. Use `queryJson`/`queryOne` for reads.
5. Use `executeSql` for writes.
6. If writing state, insert audit log.
7. Add entry to `toolDefinitions`.
8. Set `readonly: true` or `readonly: false`.
9. Write a clear LLM-facing description.
10. Add JSON schema.
11. Run:

```powershell
node --check tools\registry.mjs
node tools\cli.mjs list
```

---

## 49. Common Code Patterns In This File

### Pattern 1: Read Tool

```js
function readTool(input = {}) {
  return queryJson(`
    SELECT ...
    FOR JSON PATH, INCLUDE_NULL_VALUES;
  `);
}
```

### Pattern 2: Write Procedure Then Return Package

```js
function writeTool(input = {}) {
  executeSql(`EXEC ftdh.usp_Something ...`);
  return getCasePackageByCaseId(resolveCaseId(...));
}
```

### Pattern 3: Validate Input Then Query

```js
if (!input.deviceFingerprint) {
  throw new Error("deviceFingerprint is required.");
}
```

### Pattern 4: Optional SQL Filter

```js
const directionFilter = input.direction
  ? `AND t.Direction = ${sqlLiteral(input.direction)}`
  : "";
```

### Pattern 5: Tool Composition

```js
return buildFtdhReport({ ...input, transactionId }, { writeReport: true });
```

or:

```js
data: getUserInvestigationSummary({ customerNo: "USR-1001" })
```

---

## 50. Code-Level Summary

`tools/registry.mjs` is not just a list of functions. It is the controlled business layer.

The code follows this pattern:

```text
Resolve IDs
Validate inputs
Run SQL or stored procedure
Read updated state
Return JSON-serializable object
Register handler with metadata
Expose through callTool()
```

That is why the same tool can be safely used by:

- React dashboard.
- Node API routes.
- LLM agent.
- CLI.
- MCP server.

