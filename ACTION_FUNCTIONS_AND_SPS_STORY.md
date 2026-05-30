# FTDH Action Functions And Stored Procedures - Story Mode

Generated: 2026-05-26

Main code file:

```text
tools/registry.mjs
```

Stored procedure file:

```text
database/02_stored_procedures.sql
```

This document explains the non-`get` parts of the system like a story.

Per your request, this file does not explain dashboard/list/read functions such as:

- `get_users`
- `get_showcase_cases`
- `get_user_investigation_summary`
- `get_user_ibft_transactions`
- `get_user_lien_history`
- `get_transactions_by_device_fingerprint`
- `get_ftdh_report`
- read-only stored procedures like `usp_GetUserIBFTTransactions`

Those functions are useful for viewing data, but this document focuses on the functions that make the system act.

In simple words:

> This is the story of how a suspicious transaction becomes a fraud alert, then an FTDH case, then an evidence bundle, then a maker/checker approval, then a mocked FTDH dispute, then a lien request, then a status-tracked compliance case.

---

## 1. The Main Idea

Imagine the system as a compliance office with several workers.

One worker checks whether a transaction has the required banking fields.

One worker detects suspicious behavior.

One worker opens the FTDH case.

One worker prepares evidence.

One worker sends the case through maker/checker.

One worker files the mocked FTDH dispute.

One worker asks the beneficiary bank to place a lien.

One worker tracks the FTDH status.

One worker watches SLA deadlines.

One worker writes audit logs so every action can be explained later.

In this project, those workers are JavaScript functions in:

```text
tools/registry.mjs
```

Most of the real database work happens inside stored procedures in:

```text
database/02_stored_procedures.sql
```

The JavaScript functions are the hands of the app.

The stored procedures are the banking rule engine.

The database tables are the memory of the case.

---

## 2. The Bridge Between JavaScript And SQL

Before the story begins, the app needs a way to speak to SQL Server.

That bridge lives in:

```text
tools/db.mjs
```

These functions are not banking functions, but every workflow depends on them.

---

## 2.1 `authArgs(forBcp, config)`

### What It Does

This function decides how `sqlcmd` should authenticate.

If a SQL username exists in config, it uses:

```text
-U username -P password
```

If there is no SQL username, it uses Windows authentication:

```text
-E
```

For BCP-style export, it can use:

```text
-T
```

### Why It Matters

The project uses SQL Server LocalDB. On most developer machines, LocalDB works through Windows authentication. This helper keeps that decision in one place.

---

## 2.2 `runProcess(command, args, options)`

### What It Does

This function starts a command line process using Node's `spawnSync`.

In this project, it is mostly used to run:

```text
powershell.exe
```

which then runs:

```text
sqlcmd
```

### What Happens Inside

It runs the process.

If Windows cannot start the process, it throws the process error.

If the process starts but exits with a non-zero status, it collects stdout/stderr and throws a readable error.

If everything works, it returns stdout.

### Why It Matters

This is the low-level safety check. If SQL Server is down, the DB name is wrong, or a stored procedure fails, the error bubbles up from here.

---

## 2.3 `psLiteral(value)`

### What It Does

This function safely quotes a string for PowerShell.

It wraps the value in single quotes and doubles any internal single quote.

### Why It Matters

The code builds a PowerShell script that passes arguments to `sqlcmd`.

PowerShell quoting mistakes can break commands in strange ways. This helper reduces that risk.

---

## 2.4 `runSqlcmd(args)`

### What It Does

This function creates a small PowerShell script that runs:

```text
sqlcmd
```

Then it Base64-encodes that PowerShell script and executes it with:

```text
powershell.exe -EncodedCommand ...
```

### Why It Matters

Windows command quoting can be painful, especially with a LocalDB server name like:

```text
(localdb)\FTDHDemoDB
```

Encoding the command keeps the arguments stable.

---

## 2.5 `runSqlcmdWithSql(args, sql)`

### What It Does

This function writes SQL text to a temporary `.sql` file, runs `sqlcmd -i temp.sql`, and then deletes the temp file.

### Why It Matters

Long SQL scripts are easier and safer to pass through a file than through command-line arguments.

Most action functions eventually pass their SQL through this helper.

---

## 2.6 `sqlLiteral(value)`

### What It Does

This function converts a JavaScript value into a safe SQL literal.

Examples:

```js
sqlLiteral("Ahmed")
```

becomes:

```sql
N'Ahmed'
```

```js
sqlLiteral(null)
```

becomes:

```sql
NULL
```

```js
sqlLiteral(true)
```

becomes:

```sql
1
```

### Why It Matters

Almost every stored procedure call in `tools/registry.mjs` uses this function for string values.

It prevents simple quote-breaking problems.

---

## 2.7 `sqlNumber(value, fallback)`

### What It Does

This function validates that a value is numeric before putting it into SQL.

If the value is missing, it returns:

```sql
NULL
```

or the fallback if a fallback is supplied.

### Why It Matters

When the dashboard sends `lienRequestId`, `transactionId`, `riskScore`, or `amount`, the tool layer should not blindly inject that value into SQL.

This helper makes numeric inputs predictable.

---

## 2.8 `executeSql(sql)`

### What It Does

This function runs SQL that changes state.

Examples:

- execute a stored procedure
- insert an audit log row
- update a fund trail event

It adds:

```sql
SET NOCOUNT ON;
```

before the SQL and then runs it with `sqlcmd`.

### Why It Matters

All write-style tools call this when they want SQL Server to do something.

---

## 2.9 `queryJson(sql)`

### What It Does

This function runs SQL that returns JSON.

The SQL usually ends with:

```sql
FOR JSON PATH, INCLUDE_NULL_VALUES;
```

Then the JavaScript strips noisy SQL output and parses the JSON into real JavaScript objects.

### Why It Matters

The app does not want raw SQL table text.

It wants structured JSON that the dashboard, agent, CLI, and MCP server can all use.

---

## 2.10 `queryOne(sql)`

### What It Does

This function runs `queryJson(sql)` and returns the first row.

If there are no rows, it returns `null`.

### Why It Matters

Many actions need to resolve one thing:

- one transaction
- one case
- one lien request
- one trail event

---

## 2.11 `writeJsonFile(filePath, data)`

### What It Does

This function creates the output folder if needed and writes pretty JSON to disk.

### Why It Matters

Generated reports and demo exports need to become files under folders such as:

```text
tool_outputs/
```

---

## 2.12 Get-Style Helpers Are Skipped

There are a few support helpers whose names start with `get`.

They are intentionally not explained in this document because you asked to exclude get functions.

The important thing to know is this:

> Action functions do the work. Get-style helpers only collect state after the work is done.

---

# Part One - The Fraud Case Story

Now we follow one suspicious transaction through the system.

We will imagine a transaction called:

```text
TXN-SHOW-OPEN-FTDH
```

The story is synthetic. It is not connected to live 1LINK, SBP, or any real bank API.

---

## 3. Scene One - The Transaction Enters The Compliance World

The first question is:

> Is this transaction complete enough to file?

An FTDH case needs basic transaction facts. If those facts are missing, the dispute will be weak.

The JavaScript function for this is:

```js
validateEftTransaction(input)
```

The stored procedure behind it is:

```sql
ftdh.usp_ValidateEFTTransactionFields
```

---

## 3.1 Function: `validateEftTransaction(input)`

### The Function's Job

This function asks SQL Server:

> Please check whether this transaction has the mandatory EFT fields needed for a dispute file.

### Inputs It Accepts

It can accept:

```json
{
  "transactionId": 123
}
```

or:

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH"
}
```

### What The Code Does

First, it calls:

```js
resolveTransactionId(input)
```

That converts `transactionRef` or `transactionId` into the internal numeric `TransactionId`.

Then it runs:

```sql
EXEC ftdh.usp_ValidateEFTTransactionFields
    @TransactionId = ...,
    @PersistResults = 1;
```

After the procedure runs, the function reads rows from:

```text
ftdh.EftValidationResults
```

and returns them as JSON.

### What The Function Returns

It returns:

```json
{
  "transactionId": 123,
  "results": [
    {
      "FieldName": "Amount",
      "IsValid": true,
      "ValidationMessage": "Transaction amount valid.",
      "ValidatedAt": "..."
    }
  ]
}
```

### Story Meaning

This is like the officer checking the file before sending it forward.

The system asks:

- Do we know the originator?
- Do we know the beneficiary?
- Do we know both accounts?
- Do we know both banks?
- Do we have amount, date, channel, status, and currency?

If the answer is yes, the case can move forward.

---

## 3.2 Stored Procedure: `usp_ValidateEFTTransactionFields`

### The Procedure's Job

This stored procedure validates the banking fields of a single transaction.

### Step By Step

First, it checks that the transaction exists:

```sql
IF NOT EXISTS (SELECT 1 FROM ftdh.Transactions WHERE TransactionId = @TransactionId)
```

If the transaction does not exist, it throws:

```text
Transaction not found.
```

Then it creates an in-memory table:

```sql
DECLARE @Checks TABLE
```

This temporary table holds:

- field name
- valid or invalid
- validation message

Then the procedure fills that table with many validation checks.

### Fields It Validates

It checks:

- `OriginatorName`
- `BeneficiaryName`
- `OriginatorAccountOrIBAN`
- `BeneficiaryAccountOrIBAN`
- `OriginatingBank`
- `BeneficiaryBank`
- `TransactionReference`
- `TransactionDateTime`
- `Amount`
- `Channel`
- `Status`
- `Currency`

### How It Decides Valid Or Invalid

For text fields, it checks whether the value is empty after trimming spaces.

For bank fields, it checks whether a bank row exists.

For amount, it checks whether the amount is positive.

For currency, it expects:

```text
PKR
```

### What Happens When `@PersistResults = 1`

The procedure removes old validation rows for the transaction:

```sql
DELETE FROM ftdh.EftValidationResults
WHERE TransactionId = @TransactionId;
```

Then it inserts the fresh validation results:

```sql
INSERT INTO ftdh.EftValidationResults (...)
```

### Final Output

It returns two result sets:

1. Each field check.
2. A summary showing whether all fields passed and how many fields were missing or invalid.

### Banking Meaning

This procedure acts like a document checklist.

Before an FTDH dispute is filed, the system makes sure the transaction can be identified and traced.

---

## 4. Scene Two - The Fraud Radar Fires

Now the system asks:

> Is this transaction suspicious enough to become a fraud alert?

The JavaScript function is:

```js
detectSuspiciousTransactions(input)
```

The stored procedure is:

```sql
ftdh.usp_DetectSuspiciousTransactions
```

---

## 4.1 Function: `detectSuspiciousTransactions(input)`

### The Function's Job

This function runs the fraud triage logic and then returns recent alerts.

### Inputs It Accepts

Example:

```json
{
  "minimumRiskScore": 75,
  "limit": 50,
  "agentName": "FraudTriageAgent"
}
```

### What The Code Does

It reads three values:

- `minimumRiskScore`
- `limit`
- `agentName`

It uses `intValue()` to make sure numeric values are clean.

Then it runs:

```sql
EXEC ftdh.usp_DetectSuspiciousTransactions
    @MinimumRiskScore = ...,
    @DetectedByAgent = ...;
```

After that, it reads recent rows from:

```text
ftdh.FraudAlerts
```

joined with:

```text
ftdh.Customers
ftdh.Transactions
```

### Story Meaning

This is the fraud monitor.

It looks at transaction flags and creates alert records so the rest of the system has something official to act on.

---

## 4.2 Stored Procedure: `usp_DetectSuspiciousTransactions`

### The Procedure's Job

This procedure creates fraud alerts for suspicious successful IBFT transactions.

### The Candidate List

It creates an in-memory table called:

```sql
@Candidates
```

Each candidate stores:

- transaction ID
- customer ID
- risk score
- severity
- rule summary
- recommended action
- scenario code

### The Risk Score

The procedure adds score points for suspicious signals.

Examples:

| Signal | Points |
| --- | ---: |
| New beneficiary | 20 |
| Unusual device/IP/location | 30 |
| Structured/smurfing transfers | 40 |
| Same device across accounts | 45 |
| Dormant account suddenly active | 30 |
| Late-night transaction | 15 |
| High-value transaction | 25 |
| Failed OTP then success | 35 |
| Recent sensitive security event | 35 |

### Severity Mapping

The procedure converts score to severity:

| Score | Severity |
| ---: | --- |
| 115 or higher | Critical |
| 85 or higher | High |
| 60 or higher | Medium |
| Below 60 | Low |

### Which Transactions Are Considered

Only transactions that are:

- `TransactionType = 'IBFT'`
- `Status = 'Success'`
- not already in `ftdh.FraudAlerts`
- score above the minimum risk score

### What It Writes

It inserts into:

```text
ftdh.FraudAlerts
```

Then it inserts detailed reasons into:

```text
ftdh.FraudAlertReasons
```

Each reason connects the alert to a fraud rule.

Examples:

- new beneficiary
- unusual geo
- structured transfers
- shared device
- dormant activity
- late-night high-value
- OTP fail then success

Finally, it inserts into:

```text
ftdh.AuditLog
```

### Banking Meaning

This procedure turns raw transaction behavior into a formal alert.

The alert becomes the basis for:

- investigation
- FTDH case creation
- evidence bundle
- lien request
- audit trail

---

## 5. Scene Three - The FTDH Case Is Opened

Once a transaction is suspicious, the system needs a formal case.

The JavaScript function is:

```js
createFtdhCase(input)
```

The stored procedure is:

```sql
ftdh.usp_CreateFTDHCaseFromTransaction
```

---

## 5.1 Function: `createFtdhCase(input)`

### The Function's Job

This function tells SQL:

> Create an FTDH case for this transaction, or return the existing one if it already exists.

### Inputs It Accepts

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "agentName": "FTDHFilingAgent"
}
```

or:

```json
{
  "transactionId": 123
}
```

### What The Code Does

It runs:

```sql
EXEC ftdh.usp_CreateFTDHCaseFromTransaction
    @TransactionId = ...,
    @TransactionRef = ...,
    @CreatedByAgent = ...;
```

Then it finds the created case by transaction ID.

Finally, it returns the full case package by case ID.

### Story Meaning

This is where the transaction stops being only a transaction and becomes a compliance case.

---

## 5.2 Stored Procedure: `usp_CreateFTDHCaseFromTransaction`

### The Procedure's Job

This procedure creates the formal FTDH case.

### Step 1 - Resolve The Transaction

If the caller passed only `TransactionRef`, the procedure finds `TransactionId`.

If no transaction is found, it throws:

```text
Transaction not found.
```

### Step 2 - Avoid Duplicate Cases

It checks:

```text
ftdh.FTDHCases
```

If a case already exists for the transaction, it refreshes evidence and returns the existing case.

This is important because clicking "Log FTDH" twice should not create two cases for the same transaction.

### Step 3 - Validate EFT Fields

It calls:

```sql
EXEC ftdh.usp_ValidateEFTTransactionFields
```

This ensures the case starts with a fresh validation result.

### Step 4 - Make Sure There Is A Fraud Alert

It looks for an existing alert in:

```text
ftdh.FraudAlerts
```

If no alert exists, it runs:

```sql
EXEC ftdh.usp_DetectSuspiciousTransactions
```

with a very low threshold:

```text
@MinimumRiskScore = 1
```

This means:

> If we are creating a case manually, make sure an alert record exists so the case has risk context.

### Step 5 - Create A Complaint

It inserts into:

```text
ftdh.Complaints
```

The complaint is agent-generated.

It sets:

- complaint number
- customer ID
- transaction ID
- received time
- complaint channel
- summary
- acknowledgement time
- 48-hour acknowledgement deadline
- status

### Step 6 - Create The FTDH Case

It inserts into:

```text
ftdh.FTDHCases
```

Important fields:

- `CaseNo`
- `TransactionId`
- `CustomerId`
- `AlertId`
- `ComplaintId`
- `CaseStatus`
- `Priority`
- `CurrentFtdhStatus`
- `SlaDueAt`

Initial case status is:

```text
PendingMaker
```

Initial FTDH status is:

```text
Drafted
```

### Step 7 - Create Maker And Checker Placeholders

It inserts two pending approval rows into:

```text
ftdh.MakerCheckerApprovals
```

One row is:

```text
Maker - Pending
```

The other is:

```text
Checker - Pending
```

### Step 8 - Create SLA Event

It inserts a complaint acknowledgement SLA into:

```text
ftdh.SlaEvents
```

In the demo data, the acknowledgement is often already completed.

### Step 9 - Update The Alert

It updates:

```text
ftdh.FraudAlerts
```

to:

```text
AlertStatus = CaseCreated
```

### Step 10 - Audit The Action

It inserts into:

```text
ftdh.AuditLog
```

with action:

```text
CreateFTDHCase
```

### Step 11 - Prepare Evidence

At the end, it calls:

```sql
EXEC ftdh.usp_PrepareEvidenceBundle
```

That means case creation automatically prepares evidence.

### Banking Meaning

This is the formal opening of the dispute file.

It connects:

- transaction
- customer
- alert
- complaint
- SLA
- maker/checker
- evidence

After this step, the fraud is no longer just a suspicion. It is an operational case.

---

## 6. Scene Four - The Evidence Bundle Is Packed

An FTDH case needs evidence.

The JavaScript function is:

```js
prepareEvidenceBundle(input)
```

The stored procedure is:

```sql
ftdh.usp_PrepareEvidenceBundle
```

---

## 6.1 Function: `prepareEvidenceBundle(input)`

### The Function's Job

This function tells SQL:

> Prepare or refresh the evidence for this case.

### Inputs It Accepts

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

### What The Code Does

It first calls:

```js
resolveCaseId(input)
```

Then it runs:

```sql
EXEC ftdh.usp_PrepareEvidenceBundle
    @CaseId = ...,
    @PreparedByAgent = ...;
```

Then it returns the updated case package.

### Story Meaning

This is like assembling a case folder before sending it for approval.

---

## 6.2 Stored Procedure: `usp_PrepareEvidenceBundle`

### The Procedure's Job

This procedure creates an evidence bundle and fills it with evidence items.

### Step 1 - Find The Transaction

It looks up the `TransactionId` from:

```text
ftdh.FTDHCases
```

If the case does not exist, it throws:

```text
FTDH case not found.
```

### Step 2 - Find Or Create The Bundle

It checks:

```text
ftdh.EvidenceBundles
```

If a bundle already exists for the case, it reuses it.

If no bundle exists, it inserts one.

The bundle includes:

- case ID
- bundle number
- prepared by agent
- summary
- hash value

### Step 3 - Add Transaction Evidence

If the bundle does not already have a `Transaction` item, it inserts one.

The evidence JSON includes:

- transaction reference
- type
- direction
- channel
- amount
- currency
- time
- status
- beneficiary name/account
- origin and beneficiary bank names
- fraud flags
- scenario code

### Step 4 - Add Device Session Evidence

If missing, it inserts `DeviceSession` evidence.

The evidence JSON includes:

- device fingerprint
- device type
- operating system
- app version
- trust level
- login time
- IP address
- geo city/country
- VPN flag
- login risk score

### Step 5 - Add OTP History Evidence

If missing, it inserts `OtpHistory` evidence.

The evidence JSON includes all OTP events for the transaction:

- event time
- attempt number
- OTP channel
- status
- failure reason
- IP address

### Step 6 - Add Fraud Alert Evidence

If missing, it inserts `FraudAlert` evidence.

The evidence JSON includes:

- alert number
- risk score
- severity
- status
- rule summary
- recommended action
- detailed alert reasons

### Step 7 - Audit The Action

It inserts into:

```text
ftdh.AuditLog
```

with action:

```text
PrepareEvidenceBundle
```

### Banking Meaning

Evidence is what makes the FTDH case explainable.

Without evidence, an approval is just a button press.

With evidence, the case can answer:

- What happened?
- When did it happen?
- Which account and channel were used?
- What device/IP/session was involved?
- Was OTP suspicious?
- Why did the system flag it?

---

## 7. Scene Five - Maker And Checker Decide

Before a dispute is sent, the case needs approval.

The JavaScript function is:

```js
recordMakerCheckerDecision(input)
```

The stored procedure is:

```sql
ftdh.usp_RecordMakerCheckerDecision
```

---

## 7.1 Function: `recordMakerCheckerDecision(input)`

### The Function's Job

This function records a maker or checker decision.

### Inputs It Accepts

Maker approval:

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "approvalRole": "Maker",
  "approverName": "Dashboard Maker",
  "decision": "Approved",
  "comments": "Evidence reviewed."
}
```

Checker approval:

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "approvalRole": "Checker",
  "approverName": "Dashboard Checker",
  "decision": "Approved",
  "comments": "Approved for mocked FTDHLogDispute."
}
```

### What The Code Does

It runs:

```sql
EXEC ftdh.usp_RecordMakerCheckerDecision
```

Then it resolves the case again and returns the case package.

### Story Meaning

The system is enforcing dual control.

One stage prepares or submits.

Another stage checks and authorizes.

---

## 7.2 Stored Procedure: `usp_RecordMakerCheckerDecision`

### The Procedure's Job

This procedure updates the maker/checker approval row and updates the case status.

### Step 1 - Find The Case

It finds `CaseId` from:

```text
ftdh.FTDHCases
```

using `CaseNo`.

If the case does not exist, it throws:

```text
FTDH case not found.
```

### Step 2 - Enforce Maker Before Checker

If the caller tries to approve checker before maker approval exists, it throws:

```text
Checker approval requires maker approval first.
```

This is important.

The checker cannot approve a case that the maker has not approved yet.

### Step 3 - Update Approval Row

It updates:

```text
ftdh.MakerCheckerApprovals
```

Fields updated:

- approver name
- decision
- decision time
- comments

### Step 4 - Update Case Status

If decision is rejected:

```text
CaseStatus = Closed
CurrentFtdhStatus = Maker rejected / Checker rejected
```

If maker approves:

```text
CaseStatus = PendingChecker
```

If checker approves:

```text
CaseStatus = ApprovedForFTDH
CurrentFtdhStatus = Approved for FTDHLogDispute
```

### Step 5 - Audit The Decision

It inserts into:

```text
ftdh.AuditLog
```

with action:

```text
MakerDecision
```

or:

```text
CheckerDecision
```

### Banking Meaning

Maker/checker is a core banking control.

It reduces the risk that one person or one process can push a financial dispute or lien workflow without review.

---

## 8. Scene Six - The Mock FTDH Dispute Is Filed

After checker approval, the system can submit the mocked FTDH dispute.

The JavaScript function is:

```js
submitMockFtdhLogDispute(input)
```

The stored procedure is:

```sql
ftdh.usp_SubmitMockFTDHLogDispute
```

---

## 8.1 Function: `submitMockFtdhLogDispute(input)`

### The Function's Job

This function logs a mocked FTDH dispute.

It represents the `FTDHLogDispute` operation.

### Inputs It Accepts

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "agentName": "FTDHFilingAgent"
}
```

### What The Code Does

It runs:

```sql
EXEC ftdh.usp_SubmitMockFTDHLogDispute
    @CaseNo = ...,
    @SubmittedByAgent = ...;
```

Then it returns the case package.

### Story Meaning

This is the moment the case is "sent" to the mocked FTDH system.

It is not live 1LINK.

It is a local simulated API record.

---

## 8.2 Stored Procedure: `usp_SubmitMockFTDHLogDispute`

### The Procedure's Job

This procedure creates a simulated FTDH API call record and updates the case as logged.

### Step 1 - Find The Case

It finds:

- `CaseId`
- `TransactionId`

from:

```text
ftdh.FTDHCases
```

If missing, it throws:

```text
FTDH case not found.
```

### Step 2 - Require Checker Approval

It checks:

```text
ftdh.MakerCheckerApprovals
```

The case must have:

```text
Checker - Approved
```

If not, it throws:

```text
Case must be checker-approved before mock FTDHLogDispute submission.
```

### Step 3 - Create External Mock Reference

It creates a reference like:

```text
MOCK-FTDH-0000000012
```

This becomes the simulated external dispute ID.

### Step 4 - Build Request Payload

It builds JSON from:

- FTDH case
- transaction
- customer
- account
- originating bank
- beneficiary bank
- fraud alert

The payload contains the kind of information a dispute submission would need.

### Step 5 - Build Mock Response

It creates a response JSON saying the mock dispute was logged successfully.

### Step 6 - Insert API Call Record

It inserts into:

```text
ftdh.FTDHApiCalls
```

with:

- operation: `FTDHLogDispute`
- request payload
- response payload
- HTTP status 200
- external reference
- success flag

### Step 7 - Update Case

It updates:

```text
ftdh.FTDHCases
```

to:

```text
CaseStatus = LoggedFTDH
ExternalFtdhDisputeId = MOCK-...
FtdhLoggedAt = current UTC time
CurrentFtdhStatus = Logged
```

### Step 8 - Audit The Action

It inserts into:

```text
ftdh.AuditLog
```

with action:

```text
FTDHLogDispute
```

### Banking Meaning

This is the formal dispute filing step.

In production this would call a real dispute system.

In this POC, it writes a simulated API request and response so the demo can show the workflow without using real banking networks.

---

## 9. Scene Seven - The Lien Request Goes To Beneficiary Bank

Once the dispute is logged, the system can ask the beneficiary bank to hold funds.

The JavaScript function is:

```js
requestLien(input)
```

The stored procedure is:

```sql
ftdh.usp_RequestLien
```

---

## 9.1 Function: `requestLien(input)`

### The Function's Job

This function creates a lien request for the beneficiary bank.

### Inputs It Accepts

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "requestedAmount": 250000,
  "agentName": "LienCoordinationAgent"
}
```

If `requestedAmount` is missing, the stored procedure uses the transaction amount.

### What The Code Does

It prepares the amount:

```js
const amountSql = input.requestedAmount === undefined ? "NULL" : sqlNumber(input.requestedAmount);
```

Then it runs:

```sql
EXEC ftdh.usp_RequestLien
```

Finally, it returns the updated case package.

### Story Meaning

This is the request:

> Beneficiary bank, please block the disputed funds if they are still available.

---

## 9.2 Stored Procedure: `usp_RequestLien`

### The Procedure's Job

This procedure creates a row in:

```text
ftdh.LienRequests
```

### Step 1 - Find The Case

It resolves:

- `CaseId`
- `TransactionId`

from `CaseNo`.

If missing, it throws:

```text
FTDH case not found.
```

### Step 2 - Avoid Duplicate Lien Requests

If a lien request already exists for the case, it returns the existing request and stops.

This prevents repeated clicks from creating multiple liens for the same case.

### Step 3 - Insert Lien Request

It inserts:

- case ID
- transaction ID
- beneficiary bank ID
- beneficiary account number masked
- requested amount
- lien status
- FTDH external reference

Initial status:

```text
Requested
```

### Step 4 - Update Case Status

The FTDH case becomes:

```text
CaseStatus = AwaitingBeneficiaryBank
CurrentFtdhStatus = Lien requested from beneficiary bank
```

### Step 5 - Audit The Action

It inserts into:

```text
ftdh.AuditLog
```

with action:

```text
RequestLien
```

### Banking Meaning

A lien is a hold on funds.

If the fraudulent funds are still in the beneficiary account, the beneficiary bank may place a lien so the money cannot be withdrawn.

This is one of the most important operational steps because time matters. The longer the bank waits, the more likely the funds are moved or cashed out.

---

## 10. Scene Eight - The Beneficiary Bank Responds

After requesting a lien, the system needs to record what happened.

The JavaScript function is:

```js
updateLienStatus(input)
```

The stored procedure is:

```sql
ftdh.usp_UpdateLienStatus
```

---

## 10.1 Function: `updateLienStatus(input)`

### The Function's Job

This function records the outcome of a lien request.

### Inputs It Accepts

Full lien:

```json
{
  "lienRequestId": 12,
  "lienStatus": "FullLienPlaced",
  "lienAmount": 250000,
  "agentName": "LienCoordinationAgent"
}
```

Partial lien:

```json
{
  "lienRequestId": 12,
  "lienStatus": "PartialLienPlaced",
  "lienAmount": 80000
}
```

Failed lien:

```json
{
  "lienRequestId": 12,
  "lienStatus": "FailedFundsWithdrawn",
  "failureReason": "Funds already withdrawn through ATM."
}
```

Rejected lien:

```json
{
  "lienRequestId": 12,
  "lienStatus": "RejectedAccountClosedOrFrozen",
  "failureReason": "Beneficiary account closed or frozen."
}
```

Released lien:

```json
{
  "lienRequestId": 12,
  "lienStatus": "ReleasedFalsePositive",
  "failureReason": "Investigation found false-positive activity."
}
```

### What The Code Does

It runs:

```sql
EXEC ftdh.usp_UpdateLienStatus
```

Then it reads the lien request to find the related `CaseId`.

Then it returns the updated case package.

### Story Meaning

This is the beneficiary bank saying:

- "We placed the full lien."
- "We placed only a partial lien."
- "The money was already withdrawn."
- "The account is closed or frozen."
- "The lien is released because this was false positive."

---

## 10.2 Stored Procedure: `usp_UpdateLienStatus`

### The Procedure's Job

This procedure updates lien outcome and reflects that outcome on the FTDH case.

### Step 1 - Find The Lien

It looks up:

- `CaseId`
- `RequestedAmount`

from:

```text
ftdh.LienRequests
```

If missing, it throws:

```text
Lien request not found.
```

### Step 2 - Update The Lien Row

It updates:

- lien status
- lien amount
- failure reason
- response timestamp
- active flag

Special behavior:

If the status is `FullLienPlaced` and no amount is passed, it uses the full requested amount.

If the status is `ReleasedFalsePositive`, it sets:

```text
IsActive = 0
```

### Step 3 - Update The Case Status

The case status changes based on lien status:

| Lien Status | CaseStatus |
| --- | --- |
| `FullLienPlaced` | `LienInProcess` |
| `PartialLienPlaced` | `LienInProcess` |
| `FailedFundsWithdrawn` | `Escalated` |
| `RejectedAccountClosedOrFrozen` | `Escalated` |
| `ReleasedFalsePositive` | `FalsePositive` |

### Step 4 - Update Human-Readable FTDH Status

Examples:

```text
Full lien placed by beneficiary bank
```

```text
Lien failed; funds already withdrawn
```

```text
Lien rejected; beneficiary account closed or frozen
```

### Step 5 - Audit The Action

It inserts into:

```text
ftdh.AuditLog
```

with action:

```text
UpdateLienStatus
```

### Banking Meaning

This procedure tells the officer whether the money is recoverable.

Full lien means the disputed amount is probably safe.

Partial lien means some money may still be lost.

Failed lien means the bank must trace the money further or escalate.

Rejected lien means the beneficiary account state prevents a normal lien.

Released false positive means the system intentionally backs out after investigation.

---

## 11. Scene Nine - The System Tracks The FTDH Status

After a dispute is logged, the officer needs status updates.

The JavaScript function is:

```js
trackFtdhDisputeStatus(input)
```

The stored procedure is:

```sql
ftdh.usp_TrackMockFTDHDisputeOnToList
```

---

## 11.1 Function: `trackFtdhDisputeStatus(input)`

### The Function's Job

This function runs a mocked status tracking call.

It represents:

```text
FTDHDisputeOnToList
```

### Inputs It Accepts

```json
{
  "caseNo": "FTDH-TXN-SHOW-OPEN-FTDH",
  "agentName": "FTDHStatusAgent"
}
```

### What The Code Does

It runs:

```sql
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList
```

Then it returns the updated case package.

### Story Meaning

This is the status-checking worker.

It asks:

> What is the current position of this dispute?

---

## 11.2 Stored Procedure: `usp_TrackMockFTDHDisputeOnToList`

### The Procedure's Job

This procedure creates a mocked FTDH status-check API call and updates the case's current status.

### Step 1 - Find The Case

It resolves `CaseId` from `CaseNo`.

If missing, it throws:

```text
FTDH case not found.
```

### Step 2 - Derive Status From Lien

It looks at the latest lien request.

Then it converts lien status into a readable FTDH status.

Examples:

| Lien Status | Status Text |
| --- | --- |
| `FullLienPlaced` | Beneficiary bank response: full lien placed |
| `PartialLienPlaced` | Beneficiary bank response: partial lien placed |
| `FailedFundsWithdrawn` | Beneficiary bank response: funds already withdrawn |
| `RejectedAccountClosedOrFrozen` | Beneficiary bank response: account closed or frozen |
| `ReleasedFalsePositive` | Case marked false positive; lien released |
| `Requested` or `Pending` | Awaiting beneficiary bank lien response |

If there is no lien response:

```text
Logged; no lien response yet
```

### Step 3 - Build Mock Request And Response

The request payload contains:

- case number
- external FTDH dispute ID

The response payload contains:

- operation name
- current status

### Step 4 - Insert API Call Record

It inserts into:

```text
ftdh.FTDHApiCalls
```

with operation:

```text
FTDHDisputeOnToList
```

### Step 5 - Update Case

It updates:

```text
ftdh.FTDHCases.CurrentFtdhStatus
```

### Step 6 - Audit The Action

It inserts into:

```text
ftdh.AuditLog
```

with action:

```text
FTDHDisputeOnToList
```

### Banking Meaning

Filing a dispute is not the end.

The case has to be tracked until it is resolved, escalated, recovered, refunded, or closed.

---

## 12. Scene Ten - The One-Button Workflow

The dashboard needs a simple action:

> Log FTDH for this suspicious transaction.

Instead of making the user click ten things, the system has a workflow function:

```js
generateFtdhReport(input)
```

This function uses many stored procedures in one SQL script.

---

## 12.1 Function: `generateFtdhReport(input)`

### The Function's Job

This function performs the main end-to-end FTDH workflow.

It can:

1. validate EFT fields
2. create case
3. prepare evidence
4. approve maker
5. approve checker
6. submit mocked FTDHLogDispute
7. request lien
8. track dispute status
9. build and save the report

### Inputs It Accepts

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "autoApprove": true,
  "makerName": "Dashboard Maker",
  "checkerName": "Dashboard Checker",
  "agentName": "DashboardFTDHAgent"
}
```

### Important Safety Behavior

The function calculates:

```js
const autoApprove = input.autoApprove !== false && input.autoApprove !== "false";
```

That means auto-approval is on unless explicitly set false.

At the agent layer, workflow requests are still supposed to be explicit. The LLM should not silently approve unless the dashboard/request has enabled that controlled demo workflow.

### What The Code Does

First, it requires:

```text
transactionRef
```

or:

```text
transactionId
```

Then it resolves the transaction ID.

Then it sends one SQL script to SQL Server.

Inside that SQL script, it runs:

```sql
EXEC ftdh.usp_ValidateEFTTransactionFields
EXEC ftdh.usp_CreateFTDHCaseFromTransaction
EXEC ftdh.usp_PrepareEvidenceBundle
```

If auto-approval is on, it also runs:

```sql
EXEC ftdh.usp_RecordMakerCheckerDecision -- Maker
EXEC ftdh.usp_RecordMakerCheckerDecision -- Checker
EXEC ftdh.usp_SubmitMockFTDHLogDispute
```

Then, if FTDH was logged and no lien exists, it runs:

```sql
EXEC ftdh.usp_RequestLien
```

Then, if FTDH was logged, it runs:

```sql
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList
```

Finally, JavaScript calls the report builder with:

```js
writeReport: true
```

### Story Meaning

This is the automation button.

It is designed to let a compliance officer do minimal manual work while the system performs the routine steps.

The officer selects the suspicious transaction and logs FTDH.

The system prepares the paperwork, records approval, files the mocked dispute, asks for lien, tracks status, and saves the report.

---

## 13. Scene Eleven - Cross-Bank Beneficiary Handoff

Sometimes the originator and beneficiary are in different banks.

The system has a function for that:

```js
logFtdhForBeneficiaryBank(input)
```

---

## 13.1 Function: `logFtdhForBeneficiaryBank(input)`

### The Function's Job

This function logs an FTDH workflow from the perspective of the beneficiary bank handoff.

### What The Code Does

It resolves the transaction.

Then it loads the transaction row.

Then it checks:

```js
if (transaction.OriginatingBankId === transaction.BeneficiaryBankId)
```

If both banks are the same, it throws:

```text
This transaction is same-bank; beneficiary-bank FTDH handoff is not required.
```

If the transaction is cross-bank, it calls:

```js
generateFtdhReport(...)
```

but with default agent names like:

```text
BeneficiaryBankFTDHAgent
BeneficiaryBankLienAgent
```

### Stored Procedures Used

It uses the same procedures as `generateFtdhReport`:

- `usp_ValidateEFTTransactionFields`
- `usp_CreateFTDHCaseFromTransaction`
- `usp_PrepareEvidenceBundle`
- `usp_RecordMakerCheckerDecision`
- `usp_SubmitMockFTDHLogDispute`
- `usp_RequestLien`
- `usp_TrackMockFTDHDisputeOnToList`

### Story Meaning

This function is a wrapper.

It does not create a completely different process.

It first asks:

> Is there actually another bank involved?

If yes, it uses the same filing machinery but labels the action as a beneficiary-bank FTDH handoff.

---

## 14. Scene Twelve - The Money Moves Again

Fraud money often does not stay in the first beneficiary account.

It may move:

```text
Originator account -> Beneficiary account -> Another bank -> Wallet -> ATM cash-out
```

The project models that with:

```text
ftdh.FundTrailEvents
```

The JavaScript functions are:

```js
trailEventRow(transactionId, input)
logFtdhForTrailBank(input)
```

---

## 14.1 Function: `trailEventRow(transactionId, input)`

### The Function's Job

This helper finds one fund-trail hop.

It is not a public read screen function. It exists to support the trail-bank action.

### Inputs It Accepts

It can find a hop by:

```json
{
  "trailEventId": 22
}
```

or:

```json
{
  "hopNo": 2
}
```

If neither is passed, it finds the first eligible hop:

```text
CanLogFtdh = 1
ExternalFtdhDisputeId IS NULL
```

### What It Reads

It reads from:

```text
ftdh.FundTrailEvents
```

and joins destination bank and branch details from:

```text
ftdh.Banks
ftdh.Branches
```

### Story Meaning

This helper asks:

> Which downstream hop should we send FTDH to?

---

## 14.2 Function: `logFtdhForTrailBank(input)`

### The Function's Job

This function logs a mocked FTDH handoff for a downstream bank in the fund trail.

### Inputs It Accepts

```json
{
  "transactionRef": "TXN-SHOW-TRAIL-001",
  "hopNo": 2,
  "autoApprove": true
}
```

or:

```json
{
  "transactionRef": "TXN-SHOW-TRAIL-001",
  "trailEventId": 22
}
```

### What The Code Does

First, it resolves the source transaction.

Then it calls `trailEventRow(...)`.

Then it validates the hop.

It throws if:

- no matching hop exists
- the hop is not eligible for FTDH
- the hop has no destination bank

Then it checks whether the source transaction already has:

- an FTDH case
- an external FTDH dispute ID

If not, it calls:

```js
generateFtdhReport(...)
```

This ensures the primary case exists before sending a downstream handoff.

Then it creates an external reference like:

```text
MOCK-TRAIL-FTDH-TXN-SHOW-TRAIL-001-02
```

Then it runs SQL that:

1. finds the case
2. updates `ftdh.FundTrailEvents`
3. inserts `ftdh.FTDHApiCalls`
4. inserts `ftdh.AuditLog`

Finally, it builds and writes the updated report.

### Tables It Writes

```text
ftdh.FundTrailEvents
ftdh.FTDHApiCalls
ftdh.AuditLog
```

### Story Meaning

This is the "follow the money" action.

If the disputed funds moved to another bank, this function marks that hop as having its own mocked FTDH handoff.

This is important because in real fraud operations, the first beneficiary may only be the first stop.

---

## 15. Scene Thirteen - SLA Deadlines Are Watched

Compliance does not only care about money.

It also cares about deadlines.

The JavaScript function is:

```js
checkSlaEscalations(input)
```

The stored procedure is:

```sql
ftdh.usp_CheckSlaEscalations
```

---

## 15.1 Function: `checkSlaEscalations(input)`

### The Function's Job

This function runs SLA monitoring.

### Inputs It Accepts

```json
{
  "asOf": "2026-05-26T12:00:00",
  "agentName": "SLAComplianceAgent"
}
```

### What The Code Does

It runs:

```sql
EXEC ftdh.usp_CheckSlaEscalations
```

Then it reads SLA rows with complaint, customer, case, and escalation context.

### Story Meaning

This is the deadline watcher.

It asks:

> Are complaint acknowledgements completed, due soon, or breached?

---

## 15.2 Stored Procedure: `usp_CheckSlaEscalations`

### The Procedure's Job

This procedure checks complaint acknowledgement SLA state and creates escalations where needed.

### Step 1 - Set The Clock

If no `@AsOf` is provided, it uses:

```sql
SYSUTCDATETIME()
```

This lets demos run at a fixed time.

### Step 2 - Insert Missing SLA Events

For complaints without an SLA event, it inserts into:

```text
ftdh.SlaEvents
```

The SLA type is:

```text
ComplaintAcknowledgement48h
```

### Step 3 - Update SLA Status

It updates each SLA event to one of:

```text
Completed
Breached
DueSoon
OnTrack
```

Rules:

- if complaint is acknowledged, status is `Completed`
- if due time is before `@AsOf`, status is `Breached`
- if due within 6 hours, status is `DueSoon`
- otherwise `OnTrack`

### Step 4 - Create Compliance Escalations

For `DueSoon` or `Breached` SLA events, it inserts into:

```text
ftdh.ComplianceEscalations
```

If breached:

```text
EscalationType = SLA
Owner = ComplianceDesk
```

If due soon:

```text
EscalationType = Supervisor
Owner = SupervisorQueue
```

It avoids duplicates.

### Step 5 - Audit The SLA Check

It inserts into:

```text
ftdh.AuditLog
```

for due-soon or breached SLA events.

### Banking Meaning

This models regulatory discipline.

A fraud case is not only judged by the final outcome.

It is also judged by whether the bank acknowledged, escalated, and acted within required timelines.

---

## 16. Scene Fourteen - Demo Files Are Exported

The JavaScript function is:

```js
exportDemoViews(input)
```

### The Function's Job

This function writes curated JSON files to disk.

### Inputs It Accepts

```json
{
  "outputDir": "tool_outputs",
  "asOf": "2026-05-26T12:00:00"
}
```

### What The Code Does

It chooses an output folder.

Then it creates files like:

```text
showcase_cases.json
user_USR-1001_investigation_summary.json
same_device_network.json
sla_escalations.json
```

This function uses read functions internally, but this document is not explaining those read functions.

The only important action here is:

```js
writeJsonFile(...)
```

### Story Meaning

This is a demo preparation worker.

It lets you generate shareable JSON files for presentation or offline review.

---

## 17. Scene Fifteen - The Dashboard Writes Its Own Audit Notes

Some actions are already audited by stored procedures.

But the dashboard also records the fact that a user or LLM action was triggered from the UI.

The JavaScript functions are:

```js
logDashboardAgentAction(input)
logDashboardAction(input)
```

---

## 17.1 Function: `logDashboardAgentAction(input)`

### The Function's Job

This function logs that the LLM agent ran from the dashboard.

### Inputs It Accepts

```json
{
  "mode": "workflow",
  "customerNo": "USR-2001",
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "riskLevel": "High",
  "runFile": "agent_runs/..."
}
```

### What The Code Does

It builds a short detail string:

```text
mode=workflow; customer=USR-2001; transaction=TXN-SHOW-OPEN-FTDH; risk=High; trace=agent_runs/...
```

Then it inserts into:

```text
ftdh.AuditLog
```

with:

```text
EntityType = AgentRun
ActionName = DashboardAgentRun
ActorType = Agent
ActorName = DashboardLLMAgent
```

### Story Meaning

This proves that the AI was involved.

For compliance, that matters.

You need to know not only what happened, but whether it happened because:

- a human officer clicked something
- the LLM agent ran a workflow
- a backend procedure changed state

---

## 17.2 Function: `logDashboardAction(input)`

### The Function's Job

This function logs ordinary dashboard officer actions.

### Inputs It Accepts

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

### What The Code Does

It inserts directly into:

```text
ftdh.AuditLog
```

### Story Meaning

This separates two layers of audit:

The stored procedure says:

> The lien status changed.

The dashboard audit says:

> The officer clicked the dashboard action that caused the lien status to change.

Both are useful.

---

# Part Two - Helper Functions In The Registry

These functions are not full banking actions, but they keep the action functions simple.

---

## 18. `intValue(value, fallback)`

### What It Does

Converts a value into an integer.

If the value is missing or invalid, it returns the fallback.

### Where It Is Used

It is used in:

```js
detectSuspiciousTransactions(input)
```

for:

- `minimumRiskScore`
- `limit`

### Why It Matters

Dashboard/API inputs are strings sometimes.

This function keeps numeric values clean before they enter SQL.

---

## 19. `resolveTransactionId(input)`

### What It Does

Finds the internal numeric transaction ID.

It can use:

- `transactionId`
- `transactionRef`

### What The Code Does

If `transactionId` exists, it returns that number.

Otherwise, it queries:

```text
ftdh.Transactions
```

by `TransactionRef`.

If not found, it throws:

```text
Transaction not found.
```

### Why It Matters

The UI and user usually know:

```text
TXN-SHOW-OPEN-FTDH
```

But the database relationships usually use:

```text
TransactionId
```

This helper converts human-friendly references into database IDs.

---

## 20. `resolveCaseId(input)`

### What It Does

Finds the internal numeric case ID.

It can use:

- `caseId`
- `caseNo`

### What The Code Does

If `caseId` exists, it returns that number.

Otherwise, it queries:

```text
ftdh.FTDHCases
```

by `CaseNo`.

If not found, it throws:

```text
FTDH case not found.
```

### Why It Matters

Stored procedures often need `CaseId`, but officers and reports usually use `CaseNo`.

---

## 21. Post-Action Receipts

Several action functions return a full case package after changing something.

The helper that collects that package is a get-style helper, so this document does not explain its code.

Conceptually, it works like a receipt:

> The action changes the case. The receipt tells the UI and agent what the case looks like now.

---

## 22. `resolveReportTransactionId(input)`

### What It Does

Finds the transaction ID for report-building.

It can use:

- `transactionId`
- `transactionRef`
- `caseNo`

### Why It Matters

Some actions start from a transaction.

Some actions start from a case.

Reports need the transaction either way.

---

## 23. `transactionReportRow(transactionId)`

### What It Does

Loads the main transaction row plus human-readable context.

It joins:

- customer
- account
- originator bank
- beneficiary bank
- originator branch
- beneficiary branch
- case data
- alert data

### Why It Matters

The report needs readable banking names, not just IDs.

Even though this reads data, it supports action reports, so it is mentioned here briefly.

---

## 24. `caseReportRow(transactionId)`

### What It Does

Loads the FTDH case for a transaction.

### Why It Matters

The report builder needs to know whether a case exists, what its status is, and what its external FTDH ID is.

---

## 25. `reportChildRows(tableName, orderColumn, caseId)`

### What It Does

Loads child rows for a case from tables like:

- `MakerCheckerApprovals`
- `FTDHApiCalls`
- `EvidenceBundles`
- `LienRequests`
- `RecoveryRefunds`

### Why It Matters

Reports are made from many related tables.

This helper avoids writing the same child-row query repeatedly.

---

## 26. `reportTimeline(transaction, caseRow, details)`

### What It Does

Builds a human-readable story timeline for a transaction.

It creates timeline events for:

- transaction initiation
- fraud alert
- FTDH case creation
- FTDH logging
- lien request
- fund trail movement
- recovery/refund

### Why It Matters

Compliance officers should not need to mentally reconstruct the case from raw tables.

This function turns database rows into a readable sequence.

---

## 27. `buildFtdhReport(input, options)`

### What It Does

Builds the full report object.

If `options.writeReport` is true, it also writes the JSON report file.

### Why It Matters For Action Functions

Several action functions call it at the end:

- `generateFtdhReport`
- `logFtdhForBeneficiaryBank`
- `logFtdhForTrailBank`

They do the work first, then build the officer-readable report.

### What It Collects

It collects:

- transaction
- customer
- account
- fraud alert
- EFT validation results
- FTDH case
- approvals
- evidence
- API calls
- lien requests
- recovery/refunds
- audit trail
- fund trail
- OTP events
- security events
- related flagged transactions
- lien history
- recommended action
- bank handoff eligibility
- flagged amount trail

### Story Meaning

This function is the case narrator.

The stored procedures create and update the case.

The report builder explains what happened in a way the officer can read.

---

## 28. `listTools()`

### What It Does

Returns the tool catalog.

Each tool includes:

- name
- description
- input schema
- readonly flag

### Why It Matters

The LLM agent reads this catalog and decides what tool to call.

The MCP server also exposes this catalog.

---

## 29. `callTool(name, input)`

### What It Does

Finds a tool by name and runs its handler.

If the tool name does not exist, it throws:

```text
Unknown tool
```

### Why It Matters

This is the single gate used by:

- dashboard API
- CLI
- MCP server
- LLM agent

All roads go through:

```js
callTool(...)
```

That is why the project has one consistent action layer.

---

# Part Three - The LLM Agent Functions That Drive The Tools

The user asked for functions and SPs. The SPs live in the database. The functions that actually execute those SPs live in the tool registry.

But because this is an agentic AI project, it also helps to understand the LLM driver.

The LLM driver lives in:

```text
agent/llm-agent.mjs
```

This section still excludes public `get_*` read tools.

---

## 30. `nowStamp()`

### What It Does

Creates a file-safe timestamp.

It replaces characters like `:` and `.` so the value can be used in a file name.

### Why It Matters

Every agent run writes a trace JSON file under:

```text
agent_runs/
```

---

## 31. `saveJson(filePath, data)`

### What It Does

Creates the target folder and writes formatted JSON.

### Why It Matters

The LLM agent must save its trace.

The trace proves:

- what the user asked
- what the LLM planned
- what tools it called
- what the tools returned
- what final brief it produced

---

## 32. `compact(value, maxChars)`

### What It Does

Turns a value into JSON text and truncates it if it is too long.

### Why It Matters

Tool results can be large.

The LLM does not need endless JSON every round.

This keeps the feedback loop readable and shorter.

---

## 33. `extractReferences(text)`

### What It Does

Scans the user's request for common identifiers.

It looks for:

- `USR-...`
- `TXN-...`
- `FTDH-...`
- `DEV-...`

### Why It Matters

If the user says:

```text
Log FTDH for TXN-SHOW-OPEN-FTDH
```

the agent can detect the transaction reference and help fill tool inputs.

---

## 34. `firstObjectValue(value)`

### What It Does

Looks inside a messy LLM tool-call object and finds the first nested object that looks like input.

### Why It Matters

Different LLMs may produce slightly different JSON shapes.

This helper makes tool input parsing more tolerant.

---

## 35. `deleteEmptyValues(input)`

### What It Does

Removes fields whose values are:

- `null`
- `undefined`
- empty string

### Why It Matters

It prevents empty values from confusing tool schemas or resolver helpers.

---

## 36. `normalizeToolInput(toolCall, references)`

### What It Does

Fixes tool input before execution.

Examples:

If the LLM puts:

```json
{
  "transactionId": "TXN-SHOW-OPEN-FTDH"
}
```

the function converts it to:

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH"
}
```

If the LLM forgets a transaction reference but the user request had one, it fills it in.

### Why It Matters

The LLM is the brain, but it can be messy.

This function cleans the instruction before it reaches the tool layer.

---

## 37. `normalizeFinal(final)`

### What It Does

Converts the LLM's final answer into the dashboard's expected shape.

It produces:

- `answer`
- `finding`
- `riskLevel`
- `keyFindings`
- `actionsTaken`
- `nextSteps`
- `riskFlags`
- `recommendedNextAction`
- `references`

### Why It Matters

The dashboard needs structured fields, not a random paragraph.

This function makes the final brief predictable.

---

## 38. `summarizeToolAction(observation)`

### What It Does

Turns a tool observation into one sentence.

Example:

```text
generate_ftdh_report on TXN-SHOW-OPEN-FTDH completed in 1200ms.
```

### Why It Matters

If the LLM forgets to list actions taken, the system can still summarize the tools that ran.

---

## 39. `parseJsonObject(text)`

### What It Does

Parses the LLM's response as JSON.

If the LLM returns extra text around the JSON, it tries to extract the first JSON object.

### Why It Matters

The agent requires structured tool-use JSON.

This helper gives the LLM one chance to be imperfect without breaking the run.

---

## 40. `extractToolCalls(plan)`

### What It Does

Finds tool calls from possible field names:

- `toolCalls`
- `tool_calls`
- `tools`
- single `tool`

### Why It Matters

Different models may choose slightly different JSON naming.

This keeps the agent more robust.

---

## 41. `makeRepairPrompt(errorMessage, raw, references)`

### What It Does

Builds a correction prompt when the LLM gives invalid JSON or unusable tool calls.

### Why It Matters

Instead of failing immediately, the agent tells the LLM:

> Your last response could not be executed. Return JSON in this exact shape.

---

## 42. `toolCatalogText()`

### What It Does

Serializes the current tool list into JSON text.

### Why It Matters

The LLM sees the real tool catalog before choosing actions.

---

## 43. `readonlyCatalog()`

### What It Does

Creates a map of tool name to readonly status.

### Why It Matters

Investigation/review modes should not write to the database.

The agent uses this to block write tools in read-only modes.

---

## 44. `FtdhLlmAgent.ask(userRequest, options)`

### What It Does

This is the main agent loop.

### The Story Of One Agent Run

First, it clears the old trace.

Then it extracts references from the user's request.

Then it decides whether the run is read-only.

Then it sends the LLM:

- system prompt
- user request
- detected references
- available tools
- auto-approval state
- read-only/write mode instruction

The LLM must return JSON.

The JSON can contain:

```json
{
  "toolCalls": [
    {
      "tool": "generate_ftdh_report",
      "input": {
        "transactionRef": "TXN-SHOW-OPEN-FTDH"
      }
    }
  ],
  "final": null
}
```

or:

```json
{
  "toolCalls": [],
  "final": {
    "finding": "SUSPICIOUS",
    "answer": "The transaction has high-risk signals.",
    "riskLevel": "High",
    "actionsTaken": [],
    "nextSteps": [],
    "riskFlags": []
  }
}
```

If the LLM asks for tools, the agent:

1. normalizes the input
2. blocks write tools if mode is read-only
3. calls `callTool(...)`
4. records result/error/duration
5. gives observations back to the LLM

This repeats until:

- the LLM returns a final brief
- or max tool rounds are reached

At the end, it saves a trace file under:

```text
agent_runs/
```

### Why It Matters

This is the agentic part of the project.

The LLM is not just writing text.

It is deciding which registered tools to call, seeing the tool results, and continuing until it can produce an officer brief.

---

# Part Four - LLM Client Functions

These functions do not call stored procedures directly.

They let the agent talk to the configured LLM provider.

File:

```text
agent/llm-client.mjs
```

---

## 45. `requireValue(value, message)`

### What It Does

Throws a readable error if a required config value is missing.

### Why It Matters

If the API key or model is missing, the user should see a clear config error.

---

## 46. `joinUrl(baseUrl, suffix)`

### What It Does

Safely joins provider base URL and API path.

### Why It Matters

It avoids double slashes or missing slashes in provider endpoints.

---

## 47. `normalizeMessages(messages)`

### What It Does

Converts internal messages into provider-compatible message objects.

It preserves OpenRouter reasoning details if present.

### Why It Matters

The same agent message list must work across providers.

---

## 48. `contentText(content)`

### What It Does

Extracts plain text from provider message content.

Some providers return content as a string.

Others return content as an array of parts.

### Why It Matters

The agent needs plain JSON text from the LLM response.

---

## 49. `postJson(url, headers, body)`

### What It Does

Sends an HTTP POST request with JSON body.

If the response fails, it throws an error with status and response text.

### Why It Matters

All remote LLM provider calls pass through this function.

---

## 50. `selectedProvider(config)`

### What It Does

Reads the selected provider from config.

Examples:

- `openai`
- `openrouter`
- `azureOpenAI`
- `anthropic`
- `local`

If the provider does not exist, it throws.

### Why It Matters

The project supports multiple LLM providers through one interface.

---

## 51. LLM Config Status Helper Is Skipped

The LLM client has a get-style helper that returns masked config status.

Per your request, this document skips the code explanation for that helper.

---

## 52. `callLlmMessage(messages, options)`

### What It Does

Calls the selected LLM provider and returns the assistant message.

### Provider Behavior

For OpenAI:

- sends `/chat/completions`
- includes `max_tokens`

For OpenRouter:

- sends `/chat/completions`
- includes `reasoning: { enabled: true }`
- intentionally does not send `max_tokens`
- preserves `reasoning_details`

For Azure OpenAI:

- sends to deployment endpoint
- includes API version

For Anthropic:

- converts system/user/assistant format to Anthropic's message format

For local:

- calls a local chat endpoint

### Why It Matters

This is how the LLM brain talks to the outside model provider.

---

## 53. `callLlm(messages, options)`

### What It Does

Calls `callLlmMessage(...)` and returns only the content text.

### Why It Matters

Some places only need the text, not usage or reasoning metadata.

---

# Part Five - MCP And CLI Functions

These are small wrappers around the same tool registry.

They do not have their own banking logic.

---

## 54. CLI Functions In `tools/cli.mjs`

### `printHelp()`

Prints command usage.

### `parseValue(value)`

Converts CLI string values into booleans, numbers, null, JSON, or strings.

Examples:

```text
autoApprove=true
limit=20
```

### `parseArgs(parts)`

Turns command line parts like:

```text
transactionRef=TXN-SHOW-OPEN-FTDH autoApprove=true
```

into:

```json
{
  "transactionRef": "TXN-SHOW-OPEN-FTDH",
  "autoApprove": true
}
```

### Why CLI Matters

The CLI lets you test the same tools without the dashboard.

Example:

```powershell
node tools\cli.mjs call generate_ftdh_report transactionRef=TXN-SHOW-OPEN-FTDH autoApprove=true
```

---

## 55. MCP Functions In `tools/mcp-server.mjs`

### `ok(id, result)`

Builds a JSON-RPC success response.

### `fail(id, error)`

Builds a JSON-RPC error response.

### `write(message)`

Writes one JSON-RPC message to stdout.

### `handle(message)`

Handles incoming MCP-style JSON-RPC messages.

Important methods:

- `initialize`
- `tools/list`
- `tools/call`

For `tools/list`, it calls:

```js
listTools()
```

For `tools/call`, it calls:

```js
callTool(...)
```

### Why MCP Matters

It lets external MCP-capable clients use the same tool registry.

Again, there is no separate business logic here.

MCP is just another door into the same tool layer.

---

# Part Six - Stored Procedure Summary

This section summarizes only the action stored procedures.

It intentionally excludes `usp_Get...` read procedures.

---

## 56. Action Stored Procedures

| Stored Procedure | Main Purpose | Main Writes |
| --- | --- | --- |
| `usp_ValidateEFTTransactionFields` | Checks mandatory EFT fields for one transaction. | `EftValidationResults` |
| `usp_DetectSuspiciousTransactions` | Creates fraud alerts from transaction risk flags. | `FraudAlerts`, `FraudAlertReasons`, `AuditLog` |
| `usp_PrepareEvidenceBundle` | Creates evidence bundle/items for an FTDH case. | `EvidenceBundles`, `EvidenceItems`, `AuditLog` |
| `usp_CreateFTDHCaseFromTransaction` | Creates complaint, FTDH case, maker/checker placeholders, SLA, evidence. | `Complaints`, `FTDHCases`, `MakerCheckerApprovals`, `SlaEvents`, `FraudAlerts`, `AuditLog` |
| `usp_RecordMakerCheckerDecision` | Records maker/checker approval or rejection. | `MakerCheckerApprovals`, `FTDHCases`, `AuditLog` |
| `usp_SubmitMockFTDHLogDispute` | Creates mocked `FTDHLogDispute` API call and marks case logged. | `FTDHApiCalls`, `FTDHCases`, `AuditLog` |
| `usp_RequestLien` | Creates beneficiary bank lien request. | `LienRequests`, `FTDHCases`, `AuditLog` |
| `usp_UpdateLienStatus` | Records lien result and updates case status. | `LienRequests`, `FTDHCases`, `AuditLog` |
| `usp_TrackMockFTDHDisputeOnToList` | Creates mocked status tracking API call and updates case status. | `FTDHApiCalls`, `FTDHCases`, `AuditLog` |
| `usp_CheckSlaEscalations` | Updates SLA states and creates supervisor/compliance escalations. | `SlaEvents`, `ComplianceEscalations`, `AuditLog` |

---

## 57. The Whole Workflow In One Story

A suspicious IBFT happens.

The fraud radar checks risk flags and creates a fraud alert.

The EFT validator checks whether the transaction has enough required banking fields.

The case creator opens an FTDH case, creates a complaint, creates maker/checker approval placeholders, attaches SLA context, and prepares evidence.

The evidence worker packs transaction details, device/session data, OTP history, and fraud alert reasons into an evidence bundle.

The maker approves the case.

The checker approves the case.

The FTDH filing worker submits a mocked `FTDHLogDispute` and stores the simulated request/response.

The lien worker requests the beneficiary bank to hold funds.

The lien updater records whether the beneficiary bank placed full lien, partial lien, failed because funds were withdrawn, rejected because account was closed/frozen, or released because the case was false positive.

The status tracker creates a mocked `FTDHDisputeOnToList` call and updates the case's current status.

The report builder turns all of that into a readable JSON report.

The audit tools write down who or what triggered the action.

The LLM agent can drive this workflow by choosing tools, observing results, and producing a structured officer brief.

That is the heart of the POC.

---

## 58. Simple Mental Model

If you remember nothing else, remember this:

```text
Transaction
  -> Fraud Alert
  -> FTDH Case
  -> Evidence Bundle
  -> Maker Approval
  -> Checker Approval
  -> Mock FTDHLogDispute
  -> Lien Request
  -> Lien Result
  -> Mock FTDHDisputeOnToList
  -> Report
  -> Audit Trail
```

The JavaScript functions start the steps.

The stored procedures perform the database changes.

The LLM agent decides which tools to call.

The dashboard shows the result to the compliance officer.
