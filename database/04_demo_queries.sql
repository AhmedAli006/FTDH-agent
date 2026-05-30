/*
FTDH Agent Demo Queries
Run after:
1. 00_create_database.sql
2. 01_schema.sql
3. 02_stored_procedures.sql
4. 03_seed_large_demo_data.sql
5. 05_enhance_realistic_poc_data.sql
*/

USE FTDH_Demo;
GO

-- 360-degree user investigation view: profile, accounts, IBFTs, fraud, FTDH, lien, SLA, OTP, device, escalation, audit.
EXEC ftdh.usp_GetUserInvestigationSummary
    @CustomerNo = N'USR-1001';

-- All IBFT transactions for a user, with fraud/case/lien/recovery context.
EXEC ftdh.usp_GetUserIBFTTransactions
    @CustomerNo = N'USR-1001',
    @FromDate = '2026-05-01',
    @ToDate = '2026-05-18',
    @Direction = 'Outgoing',
    @IncludeFraudContext = 1,
    @IncludeAllTransactionTypes = 1;

-- Direct lien history for a user.
EXEC ftdh.usp_GetUserLienHistory
    @CustomerNo = N'USR-1002';

-- Device-network investigation: same suspicious device across many customer accounts.
EXEC ftdh.usp_GetTransactionsByDeviceFingerprint
    @DeviceFingerprint = N'DEV-SHARED-MULE-01';

-- EFT regulatory field validation for a transaction before FTDH submission.
DECLARE @TxnId BIGINT;
SELECT @TxnId = TransactionId
FROM ftdh.Transactions
WHERE TransactionRef = N'TXN-OTP-008';

EXEC ftdh.usp_ValidateEFTTransactionFields
    @TransactionId = @TxnId,
    @PersistResults = 1;

-- SLA monitoring and escalation.
EXEC ftdh.usp_CheckSlaEscalations
    @AsOf = '2026-05-18T12:00:00';

-- Show all handcrafted showcase cases.
SELECT c.CustomerNo,
       c.FullName,
       t.TransactionRef,
       t.ScenarioCode,
       t.TransactionMedium,
       t.InstrumentType,
       obr.BranchName AS OriginatorBranch,
       bbr.BranchName AS DestinationBranch,
       t.Amount,
       fa.RiskScore,
       fa.Severity,
       fc.CaseNo,
       fc.CaseStatus,
       fc.CurrentFtdhStatus,
       lr.LienStatus,
       lr.LienAmount,
       rr.RecoveryStatus,
       rr.RefundedAmount
FROM ftdh.Transactions t
INNER JOIN ftdh.Customers c ON c.CustomerId = t.OriginatorCustomerId
LEFT JOIN ftdh.Branches obr ON obr.BranchId = t.OriginatorBranchId
LEFT JOIN ftdh.Branches bbr ON bbr.BranchId = t.BeneficiaryBranchId
LEFT JOIN ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
LEFT JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
LEFT JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
LEFT JOIN ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
WHERE t.ScenarioCode IS NOT NULL
  AND t.ScenarioCode NOT IN (N'NORMAL', N'NORMAL_HISTORY')
ORDER BY t.ScenarioCode, t.TransactionAt;

-- Dataset counts.
SELECT 'Customers' AS EntityName, COUNT(*) AS RecordCount FROM ftdh.Customers
UNION ALL SELECT 'Accounts', COUNT(*) FROM ftdh.Accounts
UNION ALL SELECT 'Branches', COUNT(*) FROM ftdh.Branches
UNION ALL SELECT 'Transactions', COUNT(*) FROM ftdh.Transactions
UNION ALL SELECT 'FraudAlerts', COUNT(*) FROM ftdh.FraudAlerts
UNION ALL SELECT 'FTDHCases', COUNT(*) FROM ftdh.FTDHCases
UNION ALL SELECT 'LienRequests', COUNT(*) FROM ftdh.LienRequests
UNION ALL SELECT 'ComplianceEscalations', COUNT(*) FROM ftdh.ComplianceEscalations;
GO
