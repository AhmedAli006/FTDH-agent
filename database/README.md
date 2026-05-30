# FTDH Agent Demo Database

This folder contains a SQL Server demo database for an FTDH logging agentic AI automation system.

## Run Order

```powershell
sqlcmd -S "<server>" -b -i database\00_create_database.sql
sqlcmd -S "<server>" -b -i database\01_schema.sql
sqlcmd -S "<server>" -b -i database\02_stored_procedures.sql
sqlcmd -S "<server>" -b -i database\03_seed_large_demo_data.sql
sqlcmd -S "<server>" -b -d FTDH_Demo -i database\05_enhance_realistic_poc_data.sql
sqlcmd -S "<server>" -b -d FTDH_Demo -i database\06_poc_showcase_data.sql
sqlcmd -S "<server>" -b -i database\04_demo_queries.sql
```

For LocalDB, the server name is usually:

```text
(localdb)\MSSQLLocalDB
```

This workspace was loaded into a dedicated LocalDB instance named:

```text
(localdb)\FTDHDemoDB
```

The exported demo data is saved under:

```text
demo_data_exports\
```

## What Is Included

- Synthetic banks, branches, customers, accounts, devices, sessions, beneficiaries, OTP events, and IBFT transactions.
- Readable transaction trail fields: channel, transaction medium, entry mode, terminal, STAN/RRN, origin branch, and destination branch.
- Showcase-user normal history for mobile app, internet banking, ATM, branch counter, API, and cheque-clearing transactions.
- 18,000 normal synthetic IBFT transactions.
- Handcrafted fraud cases for:
  - 1IBFT phishing
  - account takeover
  - multiple small transfers to avoid limits
  - unusual device/IP/location
  - same device used across many accounts
  - dormant account suddenly active
  - late-night high-value transfer
  - failed OTP attempts followed by successful transfer
- FTDH workflow tables:
  - fraud alerts
  - complaints
  - FTDH cases
  - evidence bundles
  - maker/checker approvals
  - mocked `FTDHLogDispute`
  - mocked `FTDHDisputeOnToList`
  - lien requests
  - flagged amount fund-trail events
  - recovery/refunds
  - SLA events
  - compliance/legal escalations
  - audit log

## Main Agent Tool Procedures

These stored procedures are intended to map directly into MCP tools later:

```sql
EXEC ftdh.usp_GetUserInvestigationSummary @CustomerNo = N'USR-1001';
EXEC ftdh.usp_GetUserIBFTTransactions @CustomerNo = N'USR-1001', @IncludeFraudContext = 1;
EXEC ftdh.usp_GetUserLienHistory @CustomerNo = N'USR-1002';
EXEC ftdh.usp_GetTransactionsByDeviceFingerprint @DeviceFingerprint = N'DEV-SHARED-MULE-01';
EXEC ftdh.usp_ValidateEFTTransactionFields @TransactionId = 1;
EXEC ftdh.usp_DetectSuspiciousTransactions @MinimumRiskScore = 60;
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-PHISH-001';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-PHISH-001', 'Maker', N'Maker Officer 1', 'Approved';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-PHISH-001';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-PHISH-001';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-PHISH-001';
EXEC ftdh.usp_CheckSlaEscalations;
```

## Showcase Users

| User | Scenario |
| --- | --- |
| `USR-1001` | 1IBFT phishing with full lien, recovery, and refund |
| `USR-1002` | Account takeover with partial lien and supervisor escalation |
| `USR-1003` | Multiple small transfers, lien failed because funds withdrawn |
| `USR-1004` | Unusual device/IP/location, lien rejected due closed/frozen beneficiary |
| `USR-1005` | Same suspicious device across many users, compliance/legal escalation |
| `USR-1006` | Dormant account activity, lien released after false positive |
| `USR-1007` | Late-night high-value transfer with breached acknowledgement SLA |
| `USR-1008` | Failed OTP attempts followed by successful transfer |
| `USR-2001` | Presentation-ready customer with normal history, unfiled FTDH, downstream fund trail, failed lien, and frozen-beneficiary cases |

## Notes

All data is synthetic and intentionally fake. CNIC values are represented as demo hashes, account identifiers are masked or fake IBAN-like strings, and FTDH API calls are mocked inside `ftdh.FTDHApiCalls`.
