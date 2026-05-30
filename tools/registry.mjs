import path from "node:path";
import {
  executeSql,
  queryJson,
  queryOne,
  sqlLiteral,
  sqlNumber,
  writeJsonFile,
  getConfig,
} from "./db.mjs";
import { getConfigPath, getPublicConfig } from "../config/index.mjs";
import { getLlmConfigStatus } from "../agent/llm-client.mjs";

function intValue(value, fallback = 100) {
  if (value === null || value === undefined || value === "") {
    return fallback;
  }

  const parsed = Number.parseInt(value, 10);
  if (!Number.isFinite(parsed) || parsed < 1) {
    throw new Error(`Expected a positive integer, received ${value}.`);
  }

  return parsed;
}

function customerDeclare(input = {}) {
  return `
DECLARE @CustomerId INT = ${sqlNumber(input.customerId)};
DECLARE @CustomerNo NVARCHAR(30) = ${sqlLiteral(input.customerNo)};
DECLARE @SearchText NVARCHAR(160) = ${sqlLiteral(input.searchText)};

IF @CustomerId IS NULL AND @CustomerNo IS NOT NULL
BEGIN
    SELECT @CustomerId = CustomerId
    FROM FTDH_Demo.ftdh.Customers
    WHERE CustomerNo = @CustomerNo;
END;

IF @CustomerId IS NULL AND @SearchText IS NOT NULL
BEGIN
    SELECT TOP (1) @CustomerId = CustomerId
    FROM FTDH_Demo.ftdh.Customers
    WHERE CustomerNo = @SearchText
       OR FullName LIKE CONCAT('%', @SearchText, '%')
       OR PhoneMasked = @SearchText
    ORDER BY CASE WHEN CustomerNo = @SearchText THEN 0 ELSE 1 END, CustomerId;
END;

IF @CustomerId IS NULL
BEGIN
    THROW 51001, 'Customer not found.', 1;
END;
`;
}

function resolveTransactionId(input = {}) {
  const row = queryOne(`
DECLARE @TransactionId BIGINT = ${sqlNumber(input.transactionId)};
DECLARE @TransactionRef NVARCHAR(50) = ${sqlLiteral(input.transactionRef)};

IF @TransactionId IS NULL AND @TransactionRef IS NOT NULL
BEGIN
    SELECT @TransactionId = TransactionId
    FROM FTDH_Demo.ftdh.Transactions
    WHERE TransactionRef = @TransactionRef;
END;

IF @TransactionId IS NULL
BEGIN
    THROW 51002, 'Transaction not found.', 1;
END;

SELECT @TransactionId AS transactionId
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  return row.transactionId;
}

function resolveCaseId(input = {}) {
  const row = queryOne(`
DECLARE @CaseId BIGINT = ${sqlNumber(input.caseId)};
DECLARE @CaseNo NVARCHAR(60) = ${sqlLiteral(input.caseNo)};

IF @CaseId IS NULL AND @CaseNo IS NOT NULL
BEGIN
    SELECT @CaseId = CaseId
    FROM FTDH_Demo.ftdh.FTDHCases
    WHERE CaseNo = @CaseNo;
END;

IF @CaseId IS NULL
BEGIN
    THROW 51003, 'FTDH case not found.', 1;
END;

SELECT @CaseId AS caseId
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  return row.caseId;
}

function getCasePackageByCaseId(caseId) {
  const caseSql = `
DECLARE @CaseId BIGINT = ${sqlNumber(caseId)};
SELECT fc.*, c.CustomerNo, c.FullName, t.TransactionRef, t.Amount, t.TransactionAt
FROM FTDH_Demo.ftdh.FTDHCases fc
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = fc.CustomerId
INNER JOIN FTDH_Demo.ftdh.Transactions t ON t.TransactionId = fc.TransactionId
WHERE fc.CaseId = @CaseId
FOR JSON PATH, INCLUDE_NULL_VALUES;
`;

  const childSql = (tableName, orderColumn) => `
DECLARE @CaseId BIGINT = ${sqlNumber(caseId)};
SELECT *
FROM FTDH_Demo.ftdh.${tableName}
WHERE CaseId = @CaseId
ORDER BY ${orderColumn}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`;

  return {
    case: queryOne(caseSql),
    approvals: queryJson(childSql("MakerCheckerApprovals", "ApprovalId")),
    apiCalls: queryJson(childSql("FTDHApiCalls", "ApiCallId")),
    evidenceBundles: queryJson(childSql("EvidenceBundles", "EvidenceBundleId")),
    lienRequests: queryJson(childSql("LienRequests", "LienRequestId")),
    recoveryRefunds: queryJson(childSql("RecoveryRefunds", "RecoveryId")),
  };
}

function getShowcaseCases() {
  return queryJson(`
SELECT c.CustomerNo,
       c.FullName,
       t.TransactionRef,
       t.ScenarioCode,
       t.Channel,
       t.TransactionMedium,
       t.InstrumentType,
       t.Amount,
       t.TransactionAt,
       obr.BranchName AS OriginatorBranchName,
       obr.City AS OriginatorBranchCity,
       bbr.BranchName AS BeneficiaryBranchName,
       bbr.City AS BeneficiaryBranchCity,
       fa.RiskScore,
       fa.Severity,
       fa.RuleSummary,
       fc.CaseNo,
       fc.CaseStatus,
       fc.CurrentFtdhStatus,
       lr.LienStatus,
       lr.RequestedAmount,
       lr.LienAmount,
       rr.RecoveryStatus,
       rr.RecoveredAmount,
       rr.RefundedAmount
FROM FTDH_Demo.ftdh.Transactions t
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = t.OriginatorCustomerId
LEFT JOIN FTDH_Demo.ftdh.Branches obr ON obr.BranchId = t.OriginatorBranchId
LEFT JOIN FTDH_Demo.ftdh.Branches bbr ON bbr.BranchId = t.BeneficiaryBranchId
LEFT JOIN FTDH_Demo.ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
LEFT JOIN FTDH_Demo.ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
WHERE t.ScenarioCode IS NOT NULL
  AND t.ScenarioCode NOT IN (N'NORMAL', N'NORMAL_HISTORY')
ORDER BY t.ScenarioCode, t.TransactionAt
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function getUsers(input = {}) {
  const limit = intValue(input.limit, 250);
  const searchFilter = input.searchText
    ? `AND (
        c.CustomerNo = ${sqlLiteral(input.searchText)}
        OR c.FullName LIKE CONCAT('%', ${sqlLiteral(input.searchText)}, '%')
        OR c.PhoneMasked = ${sqlLiteral(input.searchText)}
      )`
    : "";
  const fraudOnlyFilter = input.fraudOnly === false || input.fraudOnly === "false"
    ? ""
    : "AND (COALESCE(alertAgg.FraudAlertCount, 0) > 0 OR COALESCE(caseAgg.FTDHCaseCount, 0) > 0)";

  return queryJson(`
WITH accountAgg AS
(
    SELECT CustomerId, COUNT(*) AS AccountCount
    FROM FTDH_Demo.ftdh.Accounts
    GROUP BY CustomerId
),
txAgg AS
(
    SELECT OriginatorCustomerId AS CustomerId,
           COUNT(*) AS IBFTCount,
           MAX(TransactionAt) AS LastIBFTAt
    FROM FTDH_Demo.ftdh.Transactions
    WHERE TransactionType = 'IBFT'
    GROUP BY OriginatorCustomerId
),
alertAgg AS
(
    SELECT fa.CustomerId,
           COUNT(*) AS FraudAlertCount,
           MAX(fa.RiskScore) AS HighestRiskScore,
           MAX(CASE fa.Severity
               WHEN 'Critical' THEN 4
               WHEN 'High' THEN 3
               WHEN 'Medium' THEN 2
               WHEN 'Low' THEN 1
               ELSE 0
           END) AS HighestSeverityRank
    FROM FTDH_Demo.ftdh.FraudAlerts fa
    GROUP BY fa.CustomerId
),
caseAgg AS
(
    SELECT fc.CustomerId,
           COUNT(DISTINCT fc.CaseId) AS FTDHCaseCount,
           SUM(COALESCE(lr.LienAmount, 0)) AS TotalLienAmount,
           SUM(COALESCE(rr.RefundedAmount, 0)) AS TotalRefundedAmount,
           SUM(CASE
               WHEN lr.LienStatus IN ('FailedFundsWithdrawn', 'PartialLienPlaced', 'RejectedAccountClosedOrFrozen')
               THEN t.Amount - COALESCE(lr.LienAmount, 0)
               ELSE 0
           END) AS RemainingExposure
    FROM FTDH_Demo.ftdh.FTDHCases fc
    INNER JOIN FTDH_Demo.ftdh.Transactions t ON t.TransactionId = fc.TransactionId
    LEFT JOIN FTDH_Demo.ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
    LEFT JOIN FTDH_Demo.ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
    GROUP BY fc.CustomerId
)
SELECT TOP (${limit})
       c.CustomerId,
       c.CustomerNo,
       c.FullName,
       c.PhoneMasked,
       c.HomeCity,
       c.KycRiskLevel,
       c.CustomerStatus,
       COALESCE(accountAgg.AccountCount, 0) AS AccountCount,
       COALESCE(txAgg.IBFTCount, 0) AS IBFTCount,
       COALESCE(alertAgg.FraudAlertCount, 0) AS FraudAlertCount,
       COALESCE(caseAgg.FTDHCaseCount, 0) AS FTDHCaseCount,
       COALESCE(alertAgg.HighestRiskScore, 0) AS HighestRiskScore,
       CASE alertAgg.HighestSeverityRank
           WHEN 4 THEN 'Critical'
           WHEN 3 THEN 'High'
           WHEN 2 THEN 'Medium'
           WHEN 1 THEN 'Low'
           ELSE NULL
       END AS HighestSeverity,
       COALESCE(caseAgg.TotalLienAmount, 0) AS TotalLienAmount,
       COALESCE(caseAgg.TotalRefundedAmount, 0) AS TotalRefundedAmount,
       COALESCE(caseAgg.RemainingExposure, 0) AS RemainingExposure,
       txAgg.LastIBFTAt
FROM FTDH_Demo.ftdh.Customers c
LEFT JOIN accountAgg ON accountAgg.CustomerId = c.CustomerId
LEFT JOIN txAgg ON txAgg.CustomerId = c.CustomerId
LEFT JOIN alertAgg ON alertAgg.CustomerId = c.CustomerId
LEFT JOIN caseAgg ON caseAgg.CustomerId = c.CustomerId
WHERE 1 = 1
  ${searchFilter}
  ${fraudOnlyFilter}
ORDER BY COALESCE(alertAgg.FraudAlertCount, 0) DESC,
         COALESCE(alertAgg.HighestRiskScore, 0) DESC,
         COALESCE(caseAgg.FTDHCaseCount, 0) DESC,
         txAgg.LastIBFTAt DESC,
         c.CustomerId
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function getUserIbftTransactions(input = {}) {
  const directionFilter = input.direction
    ? `AND t.Direction = ${sqlLiteral(input.direction)}`
    : "";
  const fromFilter = input.fromDate
    ? `AND t.TransactionAt >= CONVERT(DATETIME2(0), ${sqlLiteral(input.fromDate)})`
    : "";
  const toFilter = input.toDate
    ? `AND t.TransactionAt < DATEADD(DAY, 1, CONVERT(DATETIME2(0), ${sqlLiteral(input.toDate)}))`
    : "";
  const accountFilter = input.accountId
    ? `AND (
        t.OriginatorAccountId = ${sqlNumber(input.accountId)}
        OR EXISTS (
            SELECT 1
            FROM FTDH_Demo.ftdh.Accounts accountFilter
            WHERE accountFilter.AccountId = ${sqlNumber(input.accountId)}
              AND accountFilter.Iban = t.BeneficiaryIban
        )
    )`
    : "";
  const transactionTypeFilter =
    input.includeAllTypes === true || input.includeAllTypes === "true"
      ? ""
      : "AND t.TransactionType = 'IBFT'";

  return queryJson(`
${customerDeclare(input)}

SELECT t.TransactionId,
       t.TransactionRef,
       t.TransactionType,
       t.Direction,
       CASE
           WHEN t.OriginatorCustomerId = @CustomerId THEN 'Originator'
           WHEN EXISTS (
                SELECT 1
                FROM FTDH_Demo.ftdh.Accounts userAccount
                WHERE userAccount.CustomerId = @CustomerId
                  AND userAccount.Iban = t.BeneficiaryIban
           ) THEN 'Beneficiary'
           ELSE 'Related'
       END AS UserRoleInTransaction,
       t.Channel,
       t.TransactionMedium,
       t.InstrumentType,
       t.EntryMode,
       t.TerminalId,
       t.Stan,
       t.Rrn,
       t.SwitchName,
       t.Amount,
       t.Currency,
       t.TransactionAt,
       t.Status,
       c.CustomerNo,
       c.FullName AS OriginatorName,
       a.Iban AS OriginatorIban,
       ob.BankName AS OriginatingBank,
       obr.BranchCode AS OriginatorBranchCode,
       obr.BranchName AS OriginatorBranchName,
       obr.City AS OriginatorBranchCity,
       obr.RoutingCode AS OriginatorRoutingCode,
       t.BeneficiaryName,
       t.BeneficiaryAccountNoMasked,
       t.BeneficiaryIban,
       bb.BankName AS BeneficiaryBank,
       bbr.BranchCode AS BeneficiaryBranchCode,
       bbr.BranchName AS BeneficiaryBranchName,
       bbr.City AS BeneficiaryBranchCity,
       bbr.RoutingCode AS BeneficiaryRoutingCode,
       d.DeviceFingerprint,
       s.IpAddress,
       s.GeoCity,
       s.GeoCountry,
       s.IsVpn,
       t.IsNewBeneficiary,
       t.IsLateNight,
       t.IsHighValue,
       t.IsAfterOtpFailures,
       t.IsDormantAccountActivity,
       t.IsUnusualGeo,
       t.IsStructuredTransfer,
       t.IsSameDeviceNetwork,
       fa.AlertNo,
       fa.RiskScore,
       fa.Severity AS AlertSeverity,
       fa.RuleSummary AS FraudReasonSummary,
       fc.CaseNo AS FTDHCaseNo,
       fc.CaseStatus AS FTDHCaseStatus,
       lr.LienStatus,
       lr.LienAmount,
       rr.RecoveryStatus,
       rr.RefundedAmount
FROM FTDH_Demo.ftdh.Transactions t
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = t.OriginatorCustomerId
INNER JOIN FTDH_Demo.ftdh.Accounts a ON a.AccountId = t.OriginatorAccountId
INNER JOIN FTDH_Demo.ftdh.Banks ob ON ob.BankId = t.OriginatorBankId
INNER JOIN FTDH_Demo.ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
LEFT JOIN FTDH_Demo.ftdh.Branches obr ON obr.BranchId = t.OriginatorBranchId
LEFT JOIN FTDH_Demo.ftdh.Branches bbr ON bbr.BranchId = t.BeneficiaryBranchId
LEFT JOIN FTDH_Demo.ftdh.Devices d ON d.DeviceId = t.DeviceId
LEFT JOIN FTDH_Demo.ftdh.UserDeviceSessions s ON s.SessionId = t.SessionId
LEFT JOIN FTDH_Demo.ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
LEFT JOIN FTDH_Demo.ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
WHERE 1 = 1
  ${transactionTypeFilter}
  AND (
      t.OriginatorCustomerId = @CustomerId
      OR EXISTS (
          SELECT 1
          FROM FTDH_Demo.ftdh.Accounts userAccount
          WHERE userAccount.CustomerId = @CustomerId
            AND userAccount.Iban = t.BeneficiaryIban
      )
  )
  ${directionFilter}
  ${fromFilter}
  ${toFilter}
  ${accountFilter}
ORDER BY t.TransactionAt DESC, t.TransactionId DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function getUserLienHistory(input = {}) {
  return queryJson(`
${customerDeclare(input)}

SELECT c.CustomerNo,
       c.FullName,
       fc.CaseNo,
       t.TransactionRef,
       t.Amount AS TransactionAmount,
       lr.RequestedAmount,
       lr.LienAmount,
       lr.LienStatus,
       lr.RequestedAt,
       lr.RespondedAt,
       lr.FailureReason,
       rr.RecoveryStatus,
       rr.RecoveredAmount,
       rr.RefundedAmount,
       rr.RefundTransactionRef,
       rr.RefundedAt
FROM FTDH_Demo.ftdh.FTDHCases fc
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = fc.CustomerId
INNER JOIN FTDH_Demo.ftdh.Transactions t ON t.TransactionId = fc.TransactionId
LEFT JOIN FTDH_Demo.ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
LEFT JOIN FTDH_Demo.ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
WHERE fc.CustomerId = @CustomerId
ORDER BY fc.CreatedAt DESC, lr.LienRequestId DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function getTransactionsByDeviceFingerprint(input = {}) {
  if (!input.deviceFingerprint) {
    throw new Error("deviceFingerprint is required.");
  }

  return queryJson(`
SELECT d.DeviceFingerprint,
       dc.DistinctCustomersOnDevice,
       c.CustomerNo,
       c.FullName,
       s.LoginAt,
       s.IpAddress,
       s.GeoCity,
       s.GeoCountry,
       t.TransactionRef,
       t.Amount,
       t.TransactionAt,
       t.BeneficiaryName,
       fa.AlertNo,
       fa.RiskScore,
       fc.CaseNo,
       fc.CaseStatus
FROM FTDH_Demo.ftdh.Devices d
INNER JOIN FTDH_Demo.ftdh.UserDeviceSessions s ON s.DeviceId = d.DeviceId
INNER JOIN (
    SELECT DeviceId, COUNT(DISTINCT CustomerId) AS DistinctCustomersOnDevice
    FROM FTDH_Demo.ftdh.UserDeviceSessions
    GROUP BY DeviceId
) dc ON dc.DeviceId = d.DeviceId
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = s.CustomerId
LEFT JOIN FTDH_Demo.ftdh.Transactions t ON t.SessionId = s.SessionId
LEFT JOIN FTDH_Demo.ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
WHERE d.DeviceFingerprint = ${sqlLiteral(input.deviceFingerprint)}
ORDER BY s.LoginAt DESC, t.TransactionAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function getUserInvestigationSummary(input = {}) {
  const customer = queryOne(`
${customerDeclare(input)}

SELECT c.CustomerId, c.CustomerNo, c.FullName, c.CnicHash, c.PhoneMasked, c.EmailMasked,
       c.KycRiskLevel, c.HomeCity, c.HomeCountry, c.CustomerStatus, c.DormantSince,
       c.LastLoginAt, c.NormalLoginStartHour, c.NormalLoginEndHour
FROM FTDH_Demo.ftdh.Customers c
WHERE c.CustomerId = @CustomerId
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  if (!customer) {
    throw new Error("Customer not found.");
  }

  const byCustomerId = { customerId: customer.CustomerId };

  const accounts = queryJson(`
${customerDeclare(byCustomerId)}

SELECT a.AccountId, b.BankName, b.BankCode, br.BranchCode, br.BranchName,
       br.City AS BranchCity, br.RoutingCode, a.AccountNoMasked, a.Iban, a.AccountType,
       a.AccountStatus, a.Balance, a.AvailableBalance, a.IsDormant, a.LastActivityAt
FROM FTDH_Demo.ftdh.Accounts a
INNER JOIN FTDH_Demo.ftdh.Banks b ON b.BankId = a.BankId
LEFT JOIN FTDH_Demo.ftdh.Branches br ON br.BranchId = a.BranchId
WHERE a.CustomerId = @CustomerId
ORDER BY a.AccountId
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const ibftSummary = queryOne(`
${customerDeclare(byCustomerId)}

SELECT COUNT(*) AS TotalIBFT,
       SUM(CASE WHEN t.Direction = 'Outgoing' THEN 1 ELSE 0 END) AS TotalOutgoingIBFT,
       SUM(CASE WHEN fa.AlertId IS NOT NULL THEN 1 ELSE 0 END) AS SuspiciousIBFT,
       SUM(CASE WHEN fc.CaseId IS NOT NULL THEN t.Amount ELSE 0 END) AS TotalDisputedAmount,
       SUM(COALESCE(lr.LienAmount, 0)) AS TotalLienAmount,
       SUM(COALESCE(rr.RecoveredAmount, 0)) AS TotalRecoveredAmount,
       SUM(COALESCE(rr.RefundedAmount, 0)) AS TotalRefundedAmount,
       SUM(CASE
           WHEN lr.LienStatus IN ('FailedFundsWithdrawn', 'PartialLienPlaced', 'RejectedAccountClosedOrFrozen')
           THEN t.Amount - COALESCE(lr.LienAmount, 0)
           ELSE 0
       END) AS RemainingExposure
FROM FTDH_Demo.ftdh.Transactions t
LEFT JOIN FTDH_Demo.ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
LEFT JOIN FTDH_Demo.ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
WHERE t.TransactionType = 'IBFT'
  AND (
      t.OriginatorCustomerId = @CustomerId
      OR EXISTS (
          SELECT 1
          FROM FTDH_Demo.ftdh.Accounts userAccount
          WHERE userAccount.CustomerId = @CustomerId
            AND userAccount.Iban = t.BeneficiaryIban
      )
  )
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const fraudAlerts = queryJson(`
${customerDeclare(byCustomerId)}

SELECT fa.AlertNo, fa.RiskScore, fa.Severity, fa.AlertStatus, fa.RuleSummary,
       fa.RecommendedAction, fa.DetectedAt, t.TransactionRef, t.Amount, t.TransactionAt
FROM FTDH_Demo.ftdh.FraudAlerts fa
INNER JOIN FTDH_Demo.ftdh.Transactions t ON t.TransactionId = fa.TransactionId
WHERE fa.CustomerId = @CustomerId
ORDER BY fa.RiskScore DESC, fa.DetectedAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const cases = queryJson(`
${customerDeclare(byCustomerId)}

SELECT fc.CaseNo, fc.CaseStatus, fc.Priority, fc.ExternalFtdhDisputeId,
       fc.FtdhLoggedAt, fc.CurrentFtdhStatus, fc.SlaDueAt,
       cmp.ComplaintNo, cmp.ReceivedAt, cmp.AcknowledgedAt, cmp.AcknowledgementDueAt,
       CASE
           WHEN cmp.AcknowledgedAt IS NOT NULL AND cmp.AcknowledgedAt <= cmp.AcknowledgementDueAt
           THEN CONVERT(BIT, 1)
           ELSE CONVERT(BIT, 0)
       END AS AcknowledgedWithin48Hours,
       lr.LienStatus, lr.RequestedAmount, lr.LienAmount, lr.FailureReason,
       rr.RecoveryStatus, rr.RecoveredAmount, rr.RefundedAmount
FROM FTDH_Demo.ftdh.FTDHCases fc
LEFT JOIN FTDH_Demo.ftdh.Complaints cmp ON cmp.ComplaintId = fc.ComplaintId
LEFT JOIN FTDH_Demo.ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
LEFT JOIN FTDH_Demo.ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
WHERE fc.CustomerId = @CustomerId
ORDER BY fc.CreatedAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const deviceSessions = queryJson(`
${customerDeclare(byCustomerId)}

SELECT d.DeviceFingerprint, d.DeviceType, d.OperatingSystem, d.AppVersion, d.TrustLevel,
       s.LoginAt, s.IpAddress, s.GeoCity, s.GeoCountry, s.IsVpn, s.LoginResult,
       s.LoginRiskScore, s.FailureReason
FROM FTDH_Demo.ftdh.UserDeviceSessions s
INNER JOIN FTDH_Demo.ftdh.Devices d ON d.DeviceId = s.DeviceId
WHERE s.CustomerId = @CustomerId
ORDER BY s.LoginAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const otpEvents = queryJson(`
${customerDeclare(byCustomerId)}

SELECT oe.EventAt, oe.OtpChannel, oe.AttemptNo, oe.Status, oe.FailureReason,
       oe.IpAddress, t.TransactionRef
FROM FTDH_Demo.ftdh.OtpEvents oe
LEFT JOIN FTDH_Demo.ftdh.Transactions t ON t.TransactionId = oe.TransactionId
WHERE oe.CustomerId = @CustomerId
ORDER BY oe.EventAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const securityEvents = queryJson(`
${customerDeclare(byCustomerId)}

SELECT se.EventType, se.EventAt, se.Channel, se.Details, se.RiskImpactScore
FROM FTDH_Demo.ftdh.CustomerSecurityEvents se
WHERE se.CustomerId = @CustomerId
ORDER BY se.EventAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const escalations = queryJson(`
${customerDeclare(byCustomerId)}

SELECT ce.EscalationType, ce.EscalationReason, ce.EscalationAt,
       ce.EscalationStatus, ce.Owner, fc.CaseNo
FROM FTDH_Demo.ftdh.ComplianceEscalations ce
LEFT JOIN FTDH_Demo.ftdh.FTDHCases fc ON fc.CaseId = ce.CaseId
WHERE ce.CustomerId = @CustomerId
ORDER BY ce.EscalationAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  const auditTrail = queryJson(`
${customerDeclare(byCustomerId)}

SELECT TOP (100) al.EntityType, al.EntityId, al.ActionName, al.ActorType, al.ActorName,
       al.ActionAt, al.Details
FROM FTDH_Demo.ftdh.AuditLog al
WHERE EXISTS (
    SELECT 1
    FROM FTDH_Demo.ftdh.FTDHCases fc
    WHERE fc.CustomerId = @CustomerId
      AND al.EntityType IN ('FTDHCase', 'LienRequest', 'FraudAlert')
      AND al.EntityId IN (fc.CaseId, fc.AlertId)
)
ORDER BY al.ActionAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  return {
    customer,
    accounts,
    ibftSummary,
    ibftTransactions: getUserIbftTransactions({ ...byCustomerId, includeAllTypes: true }),
    fraudAlerts,
    cases,
    lienHistory: getUserLienHistory(byCustomerId),
    deviceSessions,
    otpEvents,
    securityEvents,
    escalations,
    auditTrail,
  };
}

function validateEftTransaction(input = {}) {
  const transactionId = resolveTransactionId(input);

  executeSql(`
EXEC ftdh.usp_ValidateEFTTransactionFields
    @TransactionId = ${sqlNumber(transactionId)},
    @PersistResults = 1;
`);

  return {
    transactionId,
    results: queryJson(`
SELECT FieldName, IsValid, ValidationMessage, ValidatedAt
FROM FTDH_Demo.ftdh.EftValidationResults
WHERE TransactionId = ${sqlNumber(transactionId)}
ORDER BY FieldName
FOR JSON PATH, INCLUDE_NULL_VALUES;
`),
  };
}

function detectSuspiciousTransactions(input = {}) {
  const minimumRiskScore = intValue(input.minimumRiskScore, 60);
  const limit = intValue(input.limit, 50);
  const agentName = input.agentName || "FraudTriageAgent";

  executeSql(`
EXEC ftdh.usp_DetectSuspiciousTransactions
    @MinimumRiskScore = ${sqlNumber(minimumRiskScore)},
    @DetectedByAgent = ${sqlLiteral(agentName)};
`);

  return queryJson(`
SELECT TOP (${limit}) fa.AlertNo, fa.RiskScore, fa.Severity, fa.AlertStatus,
       fa.RuleSummary, fa.RecommendedAction, fa.DetectedAt,
       c.CustomerNo, c.FullName, t.TransactionRef, t.Amount, t.TransactionAt, t.ScenarioCode
FROM FTDH_Demo.ftdh.FraudAlerts fa
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = fa.CustomerId
INNER JOIN FTDH_Demo.ftdh.Transactions t ON t.TransactionId = fa.TransactionId
ORDER BY fa.DetectedAt DESC, fa.RiskScore DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function createFtdhCase(input = {}) {
  executeSql(`
EXEC ftdh.usp_CreateFTDHCaseFromTransaction
    @TransactionId = ${sqlNumber(input.transactionId)},
    @TransactionRef = ${sqlLiteral(input.transactionRef)},
    @CreatedByAgent = ${sqlLiteral(input.agentName || "FTDHFilingAgent")};
`);

  const caseRow = queryOne(`
DECLARE @TransactionId BIGINT = ${sqlNumber(input.transactionId)};
DECLARE @TransactionRef NVARCHAR(50) = ${sqlLiteral(input.transactionRef)};

IF @TransactionId IS NULL AND @TransactionRef IS NOT NULL
BEGIN
    SELECT @TransactionId = TransactionId
    FROM FTDH_Demo.ftdh.Transactions
    WHERE TransactionRef = @TransactionRef;
END;

SELECT fc.CaseId
FROM FTDH_Demo.ftdh.FTDHCases fc
WHERE fc.TransactionId = @TransactionId
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  return getCasePackageByCaseId(caseRow.CaseId);
}

function prepareEvidenceBundle(input = {}) {
  const caseId = resolveCaseId(input);

  executeSql(`
EXEC ftdh.usp_PrepareEvidenceBundle
    @CaseId = ${sqlNumber(caseId)},
    @PreparedByAgent = ${sqlLiteral(input.agentName || "EvidenceAgent")};
`);

  return getCasePackageByCaseId(caseId);
}

function recordMakerCheckerDecision(input = {}) {
  executeSql(`
EXEC ftdh.usp_RecordMakerCheckerDecision
    @CaseNo = ${sqlLiteral(input.caseNo)},
    @ApprovalRole = ${sqlLiteral(input.approvalRole)},
    @ApproverName = ${sqlLiteral(input.approverName)},
    @Decision = ${sqlLiteral(input.decision)},
    @Comments = ${sqlLiteral(input.comments)};
`);

  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}

function submitMockFtdhLogDispute(input = {}) {
  executeSql(`
EXEC ftdh.usp_SubmitMockFTDHLogDispute
    @CaseNo = ${sqlLiteral(input.caseNo)},
    @SubmittedByAgent = ${sqlLiteral(input.agentName || "FTDHFilingAgent")};
`);

  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}

function requestLien(input = {}) {
  const amountSql = input.requestedAmount === undefined ? "NULL" : sqlNumber(input.requestedAmount);

  executeSql(`
EXEC ftdh.usp_RequestLien
    @CaseNo = ${sqlLiteral(input.caseNo)},
    @RequestedAmount = ${amountSql},
    @RequestedByAgent = ${sqlLiteral(input.agentName || "LienCoordinationAgent")};
`);

  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}

function updateLienStatus(input = {}) {
  executeSql(`
EXEC ftdh.usp_UpdateLienStatus
    @LienRequestId = ${sqlNumber(input.lienRequestId)},
    @LienStatus = ${sqlLiteral(input.lienStatus)},
    @LienAmount = ${input.lienAmount === undefined ? "NULL" : sqlNumber(input.lienAmount)},
    @FailureReason = ${sqlLiteral(input.failureReason)},
    @UpdatedByAgent = ${sqlLiteral(input.agentName || "LienCoordinationAgent")};
`);

  const row = queryOne(`
SELECT CaseId
FROM FTDH_Demo.ftdh.LienRequests
WHERE LienRequestId = ${sqlNumber(input.lienRequestId)}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  return getCasePackageByCaseId(row.CaseId);
}

function trackFtdhDisputeStatus(input = {}) {
  executeSql(`
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList
    @CaseNo = ${sqlLiteral(input.caseNo)},
    @TrackedByAgent = ${sqlLiteral(input.agentName || "FTDHStatusAgent")};
`);

  return getCasePackageByCaseId(resolveCaseId({ caseNo: input.caseNo }));
}

function resolveReportTransactionId(input = {}) {
  if (input.transactionId || input.transactionRef) {
    return resolveTransactionId(input);
  }

  if (!input.caseNo) {
    throw new Error("transactionRef, transactionId, or caseNo is required.");
  }

  const row = queryOne(`
SELECT TransactionId AS transactionId
FROM FTDH_Demo.ftdh.FTDHCases
WHERE CaseNo = ${sqlLiteral(input.caseNo)}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  if (!row?.transactionId) {
    throw new Error("FTDH case not found.");
  }

  return row.transactionId;
}

function transactionReportRow(transactionId) {
  const row = queryOne(`
SELECT t.TransactionId,
       t.TransactionRef,
       t.TransactionType,
       t.Direction,
       t.Channel,
       t.TransactionMedium,
       t.InstrumentType,
       t.EntryMode,
       t.TerminalId,
       t.Stan,
       t.Rrn,
       t.SwitchName,
       t.Amount,
       t.Currency,
       t.TransactionAt,
       t.Status,
       t.ScenarioCode,
       t.BeneficiaryName,
       t.BeneficiaryAccountNoMasked,
       t.BeneficiaryIban,
       t.IsNewBeneficiary,
       t.IsLateNight,
       t.IsHighValue,
       t.IsAfterOtpFailures,
       t.IsDormantAccountActivity,
       t.IsUnusualGeo,
       t.IsStructuredTransfer,
       t.IsSameDeviceNetwork,
       c.CustomerId,
       c.CustomerNo,
       c.FullName,
       a.AccountId,
       a.AccountNoMasked AS OriginatorAccountNoMasked,
       a.Iban AS OriginatorIban,
       ob.BankId AS OriginatingBankId,
       ob.BankCode AS OriginatingBankCode,
       ob.BankName AS OriginatingBank,
       obr.BranchCode AS OriginatorBranchCode,
       obr.BranchName AS OriginatorBranchName,
       obr.City AS OriginatorBranchCity,
       obr.Province AS OriginatorBranchProvince,
       obr.RoutingCode AS OriginatorRoutingCode,
       bb.BankId AS BeneficiaryBankId,
       bb.BankCode AS BeneficiaryBankCode,
       bb.BankName AS BeneficiaryBank,
       bbr.BranchCode AS BeneficiaryBranchCode,
       bbr.BranchName AS BeneficiaryBranchName,
       bbr.City AS BeneficiaryBranchCity,
       bbr.Province AS BeneficiaryBranchProvince,
       bbr.RoutingCode AS BeneficiaryRoutingCode,
       d.DeviceFingerprint,
       s.IpAddress,
       s.GeoCity,
       s.GeoCountry,
       s.IsVpn,
       fa.AlertNo,
       fa.RiskScore,
       fa.Severity AS AlertSeverity,
       fa.RuleSummary AS FraudReasonSummary,
       fc.CaseId,
       fc.CaseNo,
       fc.CaseStatus,
       fc.ExternalFtdhDisputeId,
       fc.CurrentFtdhStatus
FROM FTDH_Demo.ftdh.Transactions t
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = t.OriginatorCustomerId
INNER JOIN FTDH_Demo.ftdh.Accounts a ON a.AccountId = t.OriginatorAccountId
INNER JOIN FTDH_Demo.ftdh.Banks ob ON ob.BankId = t.OriginatorBankId
INNER JOIN FTDH_Demo.ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
LEFT JOIN FTDH_Demo.ftdh.Branches obr ON obr.BranchId = t.OriginatorBranchId
LEFT JOIN FTDH_Demo.ftdh.Branches bbr ON bbr.BranchId = t.BeneficiaryBranchId
LEFT JOIN FTDH_Demo.ftdh.Devices d ON d.DeviceId = t.DeviceId
LEFT JOIN FTDH_Demo.ftdh.UserDeviceSessions s ON s.SessionId = t.SessionId
LEFT JOIN FTDH_Demo.ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
LEFT JOIN FTDH_Demo.ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
WHERE t.TransactionId = ${sqlNumber(transactionId)}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);

  if (!row) {
    throw new Error("Transaction not found.");
  }

  return row;
}

function caseReportRow(transactionId) {
  return queryOne(`
SELECT fc.*, c.CustomerNo, c.FullName, t.TransactionRef, t.Amount, t.TransactionAt,
       t.Channel, t.TransactionMedium, t.InstrumentType, t.EntryMode, t.TerminalId, t.Stan, t.Rrn, t.SwitchName,
       ob.BankName AS OriginatingBank, ob.BankCode AS OriginatingBankCode,
       obr.BranchName AS OriginatorBranchName, obr.BranchCode AS OriginatorBranchCode,
       obr.City AS OriginatorBranchCity, obr.RoutingCode AS OriginatorRoutingCode,
       bb.BankName AS BeneficiaryBank, bb.BankCode AS BeneficiaryBankCode,
       bbr.BranchName AS BeneficiaryBranchName, bbr.BranchCode AS BeneficiaryBranchCode,
       bbr.City AS BeneficiaryBranchCity, bbr.RoutingCode AS BeneficiaryRoutingCode,
       t.BeneficiaryName, t.BeneficiaryAccountNoMasked, t.BeneficiaryIban
FROM FTDH_Demo.ftdh.FTDHCases fc
INNER JOIN FTDH_Demo.ftdh.Customers c ON c.CustomerId = fc.CustomerId
INNER JOIN FTDH_Demo.ftdh.Transactions t ON t.TransactionId = fc.TransactionId
INNER JOIN FTDH_Demo.ftdh.Banks ob ON ob.BankId = t.OriginatorBankId
INNER JOIN FTDH_Demo.ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
LEFT JOIN FTDH_Demo.ftdh.Branches obr ON obr.BranchId = t.OriginatorBranchId
LEFT JOIN FTDH_Demo.ftdh.Branches bbr ON bbr.BranchId = t.BeneficiaryBranchId
WHERE fc.TransactionId = ${sqlNumber(transactionId)}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function reportChildRows(tableName, orderColumn, caseId) {
  if (!caseId) return [];

  return queryJson(`
SELECT *
FROM FTDH_Demo.ftdh.${tableName}
WHERE CaseId = ${sqlNumber(caseId)}
ORDER BY ${orderColumn}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function getFundTrail(transactionId) {
  return queryJson(`
SELECT fte.TrailEventId,
       fte.SourceTransactionId,
       fte.CaseId,
       fte.HopNo,
       fte.EventAt,
       fte.FromAccountNoMasked,
       fb.BankId AS FromBankId,
       fb.BankCode AS FromBankCode,
       fb.BankName AS FromBank,
       fbr.BranchCode AS FromBranchCode,
       fbr.BranchName AS FromBranch,
       fbr.City AS FromBranchCity,
       fte.ToAccountNoMasked,
       tb.BankId AS ToBankId,
       tb.BankCode AS ToBankCode,
       tb.BankName AS ToBank,
       tbr.BranchCode AS ToBranchCode,
       tbr.BranchName AS ToBranch,
       tbr.City AS ToBranchCity,
       fte.ToBeneficiaryName,
       fte.Amount,
       fte.Currency,
       fte.Channel,
       fte.TrailStatus,
       fte.CanLogFtdh,
       fte.ExternalFtdhDisputeId,
       fte.FtdhLoggedAt,
       fte.Notes,
       CASE
           WHEN fte.FromBankId IS NOT NULL AND fte.ToBankId IS NOT NULL AND fte.FromBankId <> fte.ToBankId
           THEN CONVERT(BIT, 1)
           ELSE CONVERT(BIT, 0)
       END AS IsCrossBankHop
FROM FTDH_Demo.ftdh.FundTrailEvents fte
LEFT JOIN FTDH_Demo.ftdh.Banks fb ON fb.BankId = fte.FromBankId
LEFT JOIN FTDH_Demo.ftdh.Banks tb ON tb.BankId = fte.ToBankId
LEFT JOIN FTDH_Demo.ftdh.Branches fbr ON fbr.BranchId = fte.FromBranchId
LEFT JOIN FTDH_Demo.ftdh.Branches tbr ON tbr.BranchId = fte.ToBranchId
WHERE fte.SourceTransactionId = ${sqlNumber(transactionId)}
ORDER BY fte.HopNo
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function reportTimeline(transaction, caseRow, details) {
  const medium = transaction.TransactionMedium || transaction.Channel || "Unknown channel";
  const originBranch = [transaction.OriginatorBranchName, transaction.OriginatorBranchCity]
    .filter(Boolean)
    .join(", ");
  const beneficiaryBranch = [transaction.BeneficiaryBranchName, transaction.BeneficiaryBranchCity]
    .filter(Boolean)
    .join(", ");
  const instrument = transaction.InstrumentType || transaction.TransactionType || "Funds transfer";
  const trace = [transaction.Rrn ? `RRN ${transaction.Rrn}` : null, transaction.Stan ? `STAN ${transaction.Stan}` : null]
    .filter(Boolean)
    .join("; ");

  const timeline = [
    {
      at: transaction.TransactionAt,
      stage: instrument,
      status: transaction.Status,
      actor: medium,
      detail: `${transaction.OriginatingBank}${originBranch ? ` (${originBranch})` : ""} to ${transaction.BeneficiaryBank}${beneficiaryBranch ? ` (${beneficiaryBranch})` : ""}; beneficiary ${transaction.BeneficiaryName}; amount ${transaction.Amount} ${transaction.Currency}; entry ${transaction.EntryMode || "not captured"}${trace ? `; ${trace}` : ""}.`,
    },
  ];

  for (const event of details.securityEvents) {
    timeline.push({
      at: event.EventAt,
      stage: event.EventType,
      status: "SecurityEvent",
      actor: event.Channel,
      detail: event.Details,
    });
  }

  for (const event of details.otpEvents) {
    timeline.push({
      at: event.EventAt,
      stage: "OTP",
      status: event.Status,
      actor: event.OtpChannel,
      detail: `Attempt ${event.AttemptNo}${event.FailureReason ? `; ${event.FailureReason}` : ""}.`,
    });
  }

  if (transaction.AlertNo) {
    timeline.push({
      at: details.alert?.DetectedAt || transaction.TransactionAt,
      stage: "Fraud alert",
      status: transaction.AlertSeverity,
      actor: "FraudTriageAgent",
      detail: transaction.FraudReasonSummary,
    });
  }

  if (caseRow) {
    timeline.push({
      at: caseRow.CreatedAt,
      stage: "FTDH case",
      status: caseRow.CaseStatus,
      actor: "FTDHFilingAgent",
      detail: `${caseRow.CaseNo}; ${caseRow.CurrentFtdhStatus || "case created"}.`,
    });
  }

  for (const approval of details.approvals) {
    timeline.push({
      at: approval.DecisionAt,
      stage: `${approval.ApprovalRole} approval`,
      status: approval.Decision,
      actor: approval.ApproverName || approval.ApprovalRole,
      detail: approval.Comments,
    });
  }

  for (const apiCall of details.apiCalls) {
    timeline.push({
      at: apiCall.CalledAt,
      stage: apiCall.Operation,
      status: apiCall.IsSuccess ? "Success" : "Failed",
      actor: "Mock FTDH",
      detail: apiCall.ExternalReference || apiCall.ResponsePayload,
    });
  }

  for (const lien of details.lienRequests) {
    timeline.push({
      at: lien.RespondedAt || lien.RequestedAt,
      stage: "Beneficiary bank lien",
      status: lien.LienStatus,
      actor: transaction.BeneficiaryBank,
      detail: `Requested ${lien.RequestedAmount}; lien ${lien.LienAmount}.${lien.FailureReason ? ` ${lien.FailureReason}` : ""}`,
    });
  }

  for (const event of details.fundTrail || []) {
    const from = [event.FromBank, event.FromBranch].filter(Boolean).join(" / ") || "cash/source";
    const to = [event.ToBank, event.ToBranch].filter(Boolean).join(" / ") || event.ToBeneficiaryName || "cash withdrawal";
    timeline.push({
      at: event.EventAt,
      stage: `Fund trail hop ${event.HopNo}`,
      status: event.TrailStatus,
      actor: event.ToBank || event.Channel,
      detail: `${event.Amount} ${event.Currency} moved from ${from} to ${to}; ${event.Notes || "no notes"}`,
    });
  }

  for (const recovery of details.recoveryRefunds) {
    timeline.push({
      at: recovery.RefundedAt || recovery.RecoveredAt,
      stage: "Recovery/refund",
      status: recovery.RecoveryStatus,
      actor: "RecoveryAgent",
      detail: `Recovered ${recovery.RecoveredAmount}; refunded ${recovery.RefundedAmount}.`,
    });
  }

  return timeline
    .filter((item) => item.at)
    .sort((a, b) => new Date(a.at).getTime() - new Date(b.at).getTime());
}

function buildFtdhReport(input = {}, options = {}) {
  const transactionId = resolveReportTransactionId(input);
  const transaction = transactionReportRow(transactionId);
  const caseRow = caseReportRow(transactionId);
  const caseId = caseRow?.CaseId || null;
  const customerId = transaction.CustomerId;
  const isCrossBank = transaction.OriginatingBankId !== transaction.BeneficiaryBankId;

  const customer = queryOne(`
SELECT c.CustomerId, c.CustomerNo, c.FullName, c.CnicHash, c.PhoneMasked, c.EmailMasked,
       c.KycRiskLevel, c.HomeCity, c.HomeCountry, c.CustomerStatus, c.DormantSince,
       c.LastLoginAt, c.NormalLoginStartHour, c.NormalLoginEndHour
FROM FTDH_Demo.ftdh.Customers c
WHERE c.CustomerId = ${sqlNumber(customerId)}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
  const account = queryOne(`
SELECT TOP (1) a.AccountId, b.BankName, b.BankCode, br.BranchCode, br.BranchName,
       br.City AS BranchCity, br.Province AS BranchProvince, br.RoutingCode,
       a.AccountNoMasked, a.Iban, a.AccountType,
       a.AccountStatus, a.Balance, a.AvailableBalance, a.IsDormant, a.LastActivityAt
FROM FTDH_Demo.ftdh.Accounts a
INNER JOIN FTDH_Demo.ftdh.Banks b ON b.BankId = a.BankId
LEFT JOIN FTDH_Demo.ftdh.Branches br ON br.BranchId = a.BranchId
WHERE a.AccountId = ${sqlNumber(transaction.AccountId)}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
  const alert = queryOne(`
SELECT fa.AlertNo, fa.RiskScore, fa.Severity, fa.AlertStatus, fa.RuleSummary,
       fa.RecommendedAction, fa.DetectedAt
FROM FTDH_Demo.ftdh.FraudAlerts fa
WHERE fa.TransactionId = ${sqlNumber(transactionId)}
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
  const validation = {
    transactionId,
    results: queryJson(`
SELECT FieldName, IsValid, ValidationMessage, ValidatedAt
FROM FTDH_Demo.ftdh.EftValidationResults
WHERE TransactionId = ${sqlNumber(transactionId)}
ORDER BY FieldName
FOR JSON PATH, INCLUDE_NULL_VALUES;
`),
  };
  const approvals = reportChildRows("MakerCheckerApprovals", "ApprovalId", caseId);
  const apiCalls = reportChildRows("FTDHApiCalls", "ApiCallId", caseId);
  const evidenceBundles = reportChildRows("EvidenceBundles", "EvidenceBundleId", caseId);
  const lienRequests = reportChildRows("LienRequests", "LienRequestId", caseId);
  const recoveryRefunds = reportChildRows("RecoveryRefunds", "RecoveryId", caseId);
  const auditTrail = caseId
    ? queryJson(`
SELECT TOP (60) al.AuditId, al.EntityType, al.EntityId, al.ActionName, al.ActorType,
       al.ActorName, al.ActionAt, al.Details
FROM FTDH_Demo.ftdh.AuditLog al
WHERE (al.EntityType = 'FTDHCase' AND al.EntityId = ${sqlNumber(caseId)})
   OR EXISTS (
       SELECT 1
       FROM FTDH_Demo.ftdh.LienRequests lr
       WHERE lr.CaseId = ${sqlNumber(caseId)}
         AND al.EntityType = 'LienRequest'
         AND al.EntityId = lr.LienRequestId
   )
ORDER BY al.ActionAt DESC
FOR JSON PATH, INCLUDE_NULL_VALUES;
`)
    : [];
  const rawFundTrail = getFundTrail(transactionId);
  const fundTrail = rawFundTrail.map((item) => {
    const coveredByPrimaryFtdh =
      Number(item.HopNo || 0) === 1 &&
      Number(item.ToBankId || 0) === Number(transaction.BeneficiaryBankId || 0) &&
      Boolean(caseRow?.ExternalFtdhDisputeId);

    if (!coveredByPrimaryFtdh) return item;

    return {
      ...item,
      CanLogFtdh: false,
      ExternalFtdhDisputeId: item.ExternalFtdhDisputeId || caseRow.ExternalFtdhDisputeId,
      Notes: `${item.Notes || "Initial beneficiary credit."} Primary beneficiary-bank FTDH is already logged.`,
    };
  });
  const otpEvents = queryJson(`
SELECT EventAt, OtpChannel, AttemptNo, Status, FailureReason, IpAddress
FROM FTDH_Demo.ftdh.OtpEvents
WHERE TransactionId = ${sqlNumber(transactionId)}
ORDER BY EventAt
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
  const securityEvents = queryJson(`
SELECT TOP (12) EventType, EventAt, Channel, Details, RiskImpactScore
FROM FTDH_Demo.ftdh.CustomerSecurityEvents
WHERE CustomerId = ${sqlNumber(customerId)}
  AND EventAt <= DATEADD(HOUR, 2, CONVERT(DATETIME2(0), ${sqlLiteral(transaction.TransactionAt)}))
ORDER BY EventAt
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
  const fraudulentTransactions = getUserIbftTransactions({ customerId })
    .filter((item) => item.AlertNo || item.FTDHCaseNo);
  const lienHistory = getUserLienHistory({ customerId });

  const details = {
    alert,
    approvals,
    apiCalls,
    lienRequests,
    recoveryRefunds,
    auditTrail,
    fundTrail,
    otpEvents,
    securityEvents,
  };
  const transactionTrail = reportTimeline(transaction, caseRow, details);
  const canLogForBeneficiaryBank = isCrossBank && !caseRow?.ExternalFtdhDisputeId;
  const amountInitiallyLocated = Number(fundTrail?.[0]?.Amount || 0);
  const downstreamMovedAmount = fundTrail
    .filter((item) => Number(item.HopNo || 0) > 1)
    .reduce((total, item) => total + Number(item.Amount || 0), 0);
  const loggableTrailHops = fundTrail.filter((item) => item.CanLogFtdh && !item.ExternalFtdhDisputeId);
  const caseNo = caseRow?.CaseNo || `UNFILED-${transaction.TransactionRef}`;

  const report = {
    reportType: "MockFTDHReport",
    generatedAt: new Date().toISOString(),
    transactionRef: transaction.TransactionRef,
    caseNo: caseRow?.CaseNo || null,
    customer,
    account,
    transaction,
    validation,
    case: caseRow,
    approvals,
    evidenceBundles,
    apiCalls,
    lienRequests,
    recoveryRefunds,
    auditTrail,
    fraudulentTransactions,
    lienHistory,
    fundTrail,
    flaggedAmountTrail: {
      flaggedAmount: transaction.Amount,
      amountInitiallyLocated,
      downstreamMovedAmount,
      hopCount: fundTrail.length,
      loggableBankHopCount: loggableTrailHops.length,
      status: fundTrail.length
        ? `${fundTrail.length} trail hop(s) found for the flagged amount.`
        : "No downstream fund trail has been captured for this transaction.",
    },
    transactionTrail,
    bankFtdh: {
      isCrossBank,
      originatingBank: transaction.OriginatingBank,
      originatingBankCode: transaction.OriginatingBankCode,
      originatorBranch: transaction.OriginatorBranchName,
      originatorBranchCode: transaction.OriginatorBranchCode,
      originatorBranchCity: transaction.OriginatorBranchCity,
      originatorRoutingCode: transaction.OriginatorRoutingCode,
      beneficiaryBank: transaction.BeneficiaryBank,
      beneficiaryBankCode: transaction.BeneficiaryBankCode,
      beneficiaryBranch: transaction.BeneficiaryBranchName,
      beneficiaryBranchCode: transaction.BeneficiaryBranchCode,
      beneficiaryBranchCity: transaction.BeneficiaryBranchCity,
      beneficiaryRoutingCode: transaction.BeneficiaryRoutingCode,
      beneficiaryName: transaction.BeneficiaryName,
      beneficiaryAccountNoMasked: transaction.BeneficiaryAccountNoMasked,
      canLogForBeneficiaryBank,
      status: !isCrossBank
        ? "Same-bank transfer; no beneficiary-bank FTDH handoff needed."
        : caseRow?.ExternalFtdhDisputeId
          ? `Mocked FTDH already logged for beneficiary bank ${transaction.BeneficiaryBank}.`
          : `Ready to log mocked FTDH for beneficiary bank ${transaction.BeneficiaryBank}.`,
    },
    recommendedAction:
      caseRow?.CurrentFtdhStatus ||
      (loggableTrailHops.length
        ? `Review ${loggableTrailHops.length} downstream bank hop(s) and log FTDH where required.`
        : null) ||
      (canLogForBeneficiaryBank
        ? `Log mocked FTDH to ${transaction.BeneficiaryBank} and request lien.`
        : "Review transaction trail and fraud context."),
    mockedOperations: {
      ftdhLogDispute: Boolean(caseRow?.ExternalFtdhDisputeId),
      ftdhDisputeOnToList: apiCalls.some((item) => item.Operation === "FTDHDisputeOnToList"),
      lienRequestedOrFound: Boolean(lienRequests.length),
    },
  };

  const reportFile = options.writeReport
    ? writeJsonFile(
        path.join(
          path.resolve(input.outputDir || "tool_outputs", "ftdh_reports"),
          `${caseNo.replaceAll(/[^a-z0-9-]/gi, "_")}_report.json`,
        ),
        report,
      )
    : null;

  return {
    caseNo: report.caseNo,
    transactionRef: transaction.TransactionRef,
    externalFtdhDisputeId: caseRow?.ExternalFtdhDisputeId || null,
    currentFtdhStatus: caseRow?.CurrentFtdhStatus || "Not logged",
    caseStatus: caseRow?.CaseStatus || "Not logged",
    lienStatus: lienRequests?.[0]?.LienStatus || "No lien found",
    lienAmount: lienRequests?.[0]?.LienAmount || 0,
    recoveredAmount: recoveryRefunds?.[0]?.RecoveredAmount || 0,
    refundedAmount: recoveryRefunds?.[0]?.RefundedAmount || 0,
    reportFile,
    report,
  };
}

function getFtdhReport(input = {}) {
  return buildFtdhReport(input, { writeReport: false });
}

function generateFtdhReport(input = {}) {
  if (!input.transactionRef && !input.transactionId) {
    throw new Error("transactionRef or transactionId is required.");
  }

  const transactionId = resolveTransactionId(input);
  const autoApprove = input.autoApprove !== false && input.autoApprove !== "false";
  const agentName = input.agentName || "DashboardFTDHAgent";

  executeSql(`
DECLARE @TransactionId BIGINT = ${sqlNumber(transactionId)};
DECLARE @AutoApprove BIT = ${autoApprove ? "1" : "0"};
DECLARE @CaseNo NVARCHAR(60);
DECLARE @CaseId BIGINT;
DECLARE @ExternalFtdhDisputeId NVARCHAR(80);

EXEC ftdh.usp_ValidateEFTTransactionFields
    @TransactionId = @TransactionId,
    @PersistResults = 1;

EXEC ftdh.usp_CreateFTDHCaseFromTransaction
    @TransactionId = @TransactionId,
    @CreatedByAgent = ${sqlLiteral(agentName)};

SELECT @CaseId = fc.CaseId,
       @CaseNo = fc.CaseNo,
       @ExternalFtdhDisputeId = fc.ExternalFtdhDisputeId
FROM ftdh.FTDHCases fc
WHERE fc.TransactionId = @TransactionId;

EXEC ftdh.usp_PrepareEvidenceBundle
    @CaseId = @CaseId,
    @PreparedByAgent = ${sqlLiteral(input.evidenceAgentName || "DashboardEvidenceAgent")};

IF @AutoApprove = 1
BEGIN
    EXEC ftdh.usp_RecordMakerCheckerDecision
        @CaseNo = @CaseNo,
        @ApprovalRole = 'Maker',
        @ApproverName = ${sqlLiteral(input.makerName || "Dashboard Maker")},
        @Decision = 'Approved',
        @Comments = 'Dashboard demo approval for mocked FTDH report generation.';

    EXEC ftdh.usp_RecordMakerCheckerDecision
        @CaseNo = @CaseNo,
        @ApprovalRole = 'Checker',
        @ApproverName = ${sqlLiteral(input.checkerName || "Dashboard Checker")},
        @Decision = 'Approved',
        @Comments = 'Dashboard demo approval for mocked FTDHLogDispute.';

    SELECT @ExternalFtdhDisputeId = ExternalFtdhDisputeId
    FROM ftdh.FTDHCases
    WHERE CaseId = @CaseId;

    IF @ExternalFtdhDisputeId IS NULL
    BEGIN
        EXEC ftdh.usp_SubmitMockFTDHLogDispute
            @CaseNo = @CaseNo,
            @SubmittedByAgent = ${sqlLiteral(agentName)};
    END;
END;

IF EXISTS (SELECT 1 FROM ftdh.FTDHCases WHERE CaseId = @CaseId AND ExternalFtdhDisputeId IS NOT NULL)
   AND NOT EXISTS (SELECT 1 FROM ftdh.LienRequests WHERE CaseId = @CaseId)
BEGIN
    EXEC ftdh.usp_RequestLien
        @CaseNo = @CaseNo,
        @RequestedAmount = NULL,
        @RequestedByAgent = ${sqlLiteral(input.lienAgentName || "DashboardLienAgent")};
END;

IF EXISTS (SELECT 1 FROM ftdh.FTDHCases WHERE CaseId = @CaseId AND ExternalFtdhDisputeId IS NOT NULL)
BEGIN
    EXEC ftdh.usp_TrackMockFTDHDisputeOnToList
        @CaseNo = @CaseNo,
        @TrackedByAgent = ${sqlLiteral(input.statusAgentName || "DashboardStatusAgent")};
END;
`);

  return buildFtdhReport({ ...input, transactionId }, { writeReport: true });
}

function logFtdhForBeneficiaryBank(input = {}) {
  const transactionId = resolveReportTransactionId(input);
  const transaction = transactionReportRow(transactionId);

  if (transaction.OriginatingBankId === transaction.BeneficiaryBankId) {
    throw new Error("This transaction is same-bank; beneficiary-bank FTDH handoff is not required.");
  }

  return generateFtdhReport({
    ...input,
    transactionId,
    autoApprove: input.autoApprove !== false,
    agentName: input.agentName || "BeneficiaryBankFTDHAgent",
    lienAgentName: input.lienAgentName || "BeneficiaryBankLienAgent",
  });
}

function trailEventRow(transactionId, input = {}) {
  const eventFilter = input.trailEventId
    ? `AND fte.TrailEventId = ${sqlNumber(input.trailEventId)}`
    : input.hopNo
      ? `AND fte.HopNo = ${sqlNumber(input.hopNo)}`
      : "AND fte.CanLogFtdh = 1 AND fte.ExternalFtdhDisputeId IS NULL";

  return queryOne(`
SELECT TOP (1)
       fte.TrailEventId,
       fte.SourceTransactionId,
       fte.CaseId,
       fte.HopNo,
       fte.EventAt,
       fte.Amount,
       fte.Currency,
       fte.Channel,
       fte.TrailStatus,
       fte.CanLogFtdh,
       fte.ExternalFtdhDisputeId,
       fte.FtdhLoggedAt,
       fte.ToBeneficiaryName,
       fte.ToAccountNoMasked,
       fte.Notes,
       tb.BankId AS ToBankId,
       tb.BankCode AS ToBankCode,
       tb.BankName AS ToBank,
       tbr.BranchCode AS ToBranchCode,
       tbr.BranchName AS ToBranch,
       tbr.City AS ToBranchCity
FROM FTDH_Demo.ftdh.FundTrailEvents fte
LEFT JOIN FTDH_Demo.ftdh.Banks tb ON tb.BankId = fte.ToBankId
LEFT JOIN FTDH_Demo.ftdh.Branches tbr ON tbr.BranchId = fte.ToBranchId
WHERE fte.SourceTransactionId = ${sqlNumber(transactionId)}
  ${eventFilter}
ORDER BY fte.HopNo
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function logFtdhForTrailBank(input = {}) {
  const transactionId = resolveReportTransactionId(input);
  const event = trailEventRow(transactionId, input);

  if (!event) {
    throw new Error("No matching flagged fund-trail hop found for this transaction.");
  }

  if (!event.CanLogFtdh) {
    throw new Error("This fund-trail hop is not eligible for a bank FTDH handoff.");
  }

  if (!event.ToBankId) {
    throw new Error("This fund-trail hop has no destination bank for FTDH handoff.");
  }

  if (!event.ExternalFtdhDisputeId) {
    const transaction = transactionReportRow(transactionId);

    if (!transaction.CaseId || !transaction.ExternalFtdhDisputeId) {
      generateFtdhReport({
        ...input,
        transactionId,
        autoApprove: input.autoApprove !== false,
        agentName: input.agentName || "TrailBankFTDHAgent",
        lienAgentName: input.lienAgentName || "TrailBankLienAgent",
      });
    }

    const externalReference = `MOCK-TRAIL-FTDH-${transaction.TransactionRef}-${String(event.HopNo).padStart(2, "0")}`;

    executeSql(`
DECLARE @CaseId BIGINT;
DECLARE @CaseNo NVARCHAR(60);
DECLARE @TrailEventId BIGINT = ${sqlNumber(event.TrailEventId)};
DECLARE @ExternalReference NVARCHAR(80) = ${sqlLiteral(externalReference)};

SELECT @CaseId = CaseId,
       @CaseNo = CaseNo
FROM ftdh.FTDHCases
WHERE TransactionId = ${sqlNumber(transactionId)};

IF @CaseId IS NULL
BEGIN
    THROW 50050, 'FTDH case could not be created for trail-bank handoff.', 1;
END;

UPDATE ftdh.FundTrailEvents
SET CaseId = @CaseId,
    ExternalFtdhDisputeId = COALESCE(ExternalFtdhDisputeId, @ExternalReference),
    FtdhLoggedAt = COALESCE(FtdhLoggedAt, SYSUTCDATETIME())
WHERE TrailEventId = @TrailEventId;

IF NOT EXISTS
(
    SELECT 1
    FROM ftdh.FTDHApiCalls
    WHERE CaseId = @CaseId
      AND Operation = 'FTDHLogDispute'
      AND ExternalReference = @ExternalReference
)
BEGIN
    INSERT INTO ftdh.FTDHApiCalls
    (
        CaseId,
        Operation,
        RequestPayload,
        ResponsePayload,
        HttpStatus,
        ExternalReference,
        CalledAt,
        IsSuccess
    )
    VALUES
    (
        @CaseId,
        'FTDHLogDispute',
        N'TrailBankFTDHLogDispute for flagged amount trail',
        N'Success: mocked FTDH sent to downstream bank for flagged amount trail',
        200,
        @ExternalReference,
        SYSUTCDATETIME(),
        1
    );

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES
    (
        'FTDHCase',
        @CaseId,
        'TrailBankFTDHLogDispute',
        'Agent',
        ${sqlLiteral(input.agentName || "TrailBankFTDHAgent")},
        CONCAT('Mock FTDH sent for fund-trail hop ', ${sqlNumber(event.HopNo)}, ': ', @ExternalReference)
    );
END;
`);
  }

  return buildFtdhReport({ ...input, transactionId }, { writeReport: true });
}

function checkSlaEscalations(input = {}) {
  executeSql(`
EXEC ftdh.usp_CheckSlaEscalations
    @AsOf = ${sqlLiteral(input.asOf)},
    @SlaAgentName = ${sqlLiteral(input.agentName || "SLAComplianceAgent")};
`);

  return queryJson(`
SELECT s.SlaEventId, s.SlaType, s.DueAt, s.CompletedAt, s.Status, s.EscalatedAt,
       c.ComplaintNo, cust.CustomerNo, cust.FullName, fc.CaseNo,
       ce.EscalationType, ce.EscalationReason, ce.Owner
FROM FTDH_Demo.ftdh.SlaEvents s
LEFT JOIN FTDH_Demo.ftdh.Complaints c ON c.ComplaintId = s.ComplaintId
LEFT JOIN FTDH_Demo.ftdh.Customers cust ON cust.CustomerId = c.CustomerId
LEFT JOIN FTDH_Demo.ftdh.FTDHCases fc ON fc.CaseId = s.CaseId
LEFT JOIN FTDH_Demo.ftdh.ComplianceEscalations ce ON ce.CaseId = fc.CaseId
ORDER BY s.DueAt
FOR JSON PATH, INCLUDE_NULL_VALUES;
`);
}

function exportDemoViews(input = {}) {
  const outputDir = input.outputDir || "tool_outputs";
  const resolvedDir = path.resolve(outputDir);

  const files = [
    {
      name: "showcase_cases.json",
      data: getShowcaseCases(),
    },
    {
      name: "user_USR-1001_investigation_summary.json",
      data: getUserInvestigationSummary({ customerNo: "USR-1001" }),
    },
    {
      name: "same_device_network.json",
      data: getTransactionsByDeviceFingerprint({ deviceFingerprint: "DEV-SHARED-MULE-01" }),
    },
    {
      name: "sla_escalations.json",
      data: checkSlaEscalations({ asOf: input.asOf || "2026-05-18T12:00:00" }),
    },
  ];

  return files.map((file) => ({
    file: writeJsonFile(path.join(resolvedDir, file.name), file.data),
    records: Array.isArray(file.data) ? file.data.length : 1,
  }));
}

function logDashboardAgentAction(input = {}) {
  const details = [
    `mode=${input.mode || "unknown"}`,
    input.customerNo ? `customer=${input.customerNo}` : null,
    input.transactionRef ? `transaction=${input.transactionRef}` : null,
    input.riskLevel ? `risk=${input.riskLevel}` : null,
    input.runFile ? `trace=${input.runFile}` : null,
  ].filter(Boolean).join("; ");

  executeSql(`
INSERT INTO ftdh.AuditLog
(
    EntityType,
    EntityId,
    ActionName,
    ActorType,
    ActorName,
    Details
)
VALUES
(
    'AgentRun',
    0,
    ${sqlLiteral(input.actionName || "DashboardAgentRun")},
    'Agent',
    ${sqlLiteral(input.actorName || "DashboardLLMAgent")},
    ${sqlLiteral(details.slice(0, 1000))}
);
`);

  return {
    logged: true,
    actionName: input.actionName || "DashboardAgentRun",
    details,
  };
}

function logDashboardAction(input = {}) {
  executeSql(`
INSERT INTO ftdh.AuditLog
(
    EntityType,
    EntityId,
    ActionName,
    ActorType,
    ActorName,
    Details
)
VALUES
(
    ${sqlLiteral(input.entityType || "DashboardAction")},
    ${sqlNumber(input.entityId, 0)},
    ${sqlLiteral(input.actionName || "DashboardAction")},
    ${sqlLiteral(input.actorType || "Analyst")},
    ${sqlLiteral(input.actorName || "ComplianceOfficer")},
    ${sqlLiteral(String(input.details || "").slice(0, 1000))}
);
`);

  return {
    logged: true,
    actionName: input.actionName || "DashboardAction",
    entityType: input.entityType || "DashboardAction",
    entityId: Number(input.entityId || 0),
  };
}

const stringSchema = { type: "string" };
const numberSchema = { type: "number" };

export const toolDefinitions = [
  {
    name: "get_users",
    readonly: true,
    description: "List users with IBFT, fraud alert, FTDH, lien, refund, and exposure summary for dashboard selection.",
    inputSchema: {
      type: "object",
      properties: {
        limit: numberSchema,
        searchText: stringSchema,
        fraudOnly: { type: "boolean" },
      },
      additionalProperties: false,
    },
    handler: getUsers,
  },
  {
    name: "get_showcase_cases",
    readonly: true,
    description: "Return all handcrafted fraud showcase transactions with FTDH, lien, recovery, and escalation context.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: getShowcaseCases,
  },
  {
    name: "get_user_investigation_summary",
    readonly: true,
    description: "Return a 360-degree user view: profile, accounts, transactions, alerts, FTDH cases, lien, OTP, devices, escalation, and audit trail.",
    inputSchema: {
      type: "object",
      properties: {
        customerId: numberSchema,
        customerNo: stringSchema,
        searchText: stringSchema,
      },
      additionalProperties: false,
    },
    handler: getUserInvestigationSummary,
  },
  {
    name: "get_user_ibft_transactions",
    description: "Return user transactions with fraud, FTDH, lien, recovery, and refund context. Defaults to IBFT only unless includeAllTypes is true.",
    inputSchema: {
      type: "object",
      properties: {
        customerId: numberSchema,
        customerNo: stringSchema,
        searchText: stringSchema,
        accountId: numberSchema,
        fromDate: stringSchema,
        toDate: stringSchema,
        direction: stringSchema,
        includeAllTypes: { type: "boolean" },
      },
      additionalProperties: false,
    },
    handler: getUserIbftTransactions,
  },
  {
    name: "get_user_lien_history",
    description: "Return lien, recovery, refund, and exposure history for a user.",
    inputSchema: {
      type: "object",
      properties: {
        customerId: numberSchema,
        customerNo: stringSchema,
        searchText: stringSchema,
      },
      additionalProperties: false,
    },
    handler: getUserLienHistory,
  },
  {
    name: "get_transactions_by_device_fingerprint",
    description: "Investigate all customer accounts and IBFT transactions linked to a device fingerprint.",
    inputSchema: {
      type: "object",
      properties: {
        deviceFingerprint: stringSchema,
      },
      required: ["deviceFingerprint"],
      additionalProperties: false,
    },
    handler: getTransactionsByDeviceFingerprint,
  },
  {
    name: "validate_eft_transaction",
    description: "Validate required EFT fields for a transaction and persist validation results.",
    inputSchema: {
      type: "object",
      properties: {
        transactionId: numberSchema,
        transactionRef: stringSchema,
      },
      additionalProperties: false,
    },
    handler: validateEftTransaction,
  },
  {
    name: "detect_suspicious_transactions",
    description: "Run the fraud triage stored procedure and return recent alerts.",
    inputSchema: {
      type: "object",
      properties: {
        minimumRiskScore: numberSchema,
        limit: numberSchema,
        agentName: stringSchema,
      },
      additionalProperties: false,
    },
    handler: detectSuspiciousTransactions,
  },
  {
    name: "create_ftdh_case",
    description: "Create or return an FTDH case for a transaction, including evidence bundle and approval placeholders.",
    inputSchema: {
      type: "object",
      properties: {
        transactionId: numberSchema,
        transactionRef: stringSchema,
        agentName: stringSchema,
      },
      additionalProperties: false,
    },
    handler: createFtdhCase,
  },
  {
    name: "prepare_evidence_bundle",
    description: "Prepare or refresh the evidence bundle for an FTDH case.",
    inputSchema: {
      type: "object",
      properties: {
        caseId: numberSchema,
        caseNo: stringSchema,
        agentName: stringSchema,
      },
      additionalProperties: false,
    },
    handler: prepareEvidenceBundle,
  },
  {
    name: "record_maker_checker_decision",
    description: "Record maker or checker approval/rejection for a case.",
    inputSchema: {
      type: "object",
      properties: {
        caseNo: stringSchema,
        approvalRole: { type: "string", enum: ["Maker", "Checker"] },
        approverName: stringSchema,
        decision: { type: "string", enum: ["Approved", "Rejected"] },
        comments: stringSchema,
      },
      required: ["caseNo", "approvalRole", "approverName", "decision"],
      additionalProperties: false,
    },
    handler: recordMakerCheckerDecision,
  },
  {
    name: "submit_mock_ftdh_log_dispute",
    description: "Submit a checker-approved case to the mocked FTDHLogDispute operation.",
    inputSchema: {
      type: "object",
      properties: {
        caseNo: stringSchema,
        agentName: stringSchema,
      },
      required: ["caseNo"],
      additionalProperties: false,
    },
    handler: submitMockFtdhLogDispute,
  },
  {
    name: "request_lien",
    description: "Create a lien request for a case and move it to beneficiary-bank follow-up.",
    inputSchema: {
      type: "object",
      properties: {
        caseNo: stringSchema,
        requestedAmount: numberSchema,
        agentName: stringSchema,
      },
      required: ["caseNo"],
      additionalProperties: false,
    },
    handler: requestLien,
  },
  {
    name: "update_lien_status",
    description: "Update a lien result such as full lien, partial lien, failed withdrawal, rejected account, or released false positive.",
    inputSchema: {
      type: "object",
      properties: {
        lienRequestId: numberSchema,
        lienStatus: {
          type: "string",
          enum: [
            "Requested",
            "Pending",
            "FullLienPlaced",
            "PartialLienPlaced",
            "FailedFundsWithdrawn",
            "RejectedAccountClosedOrFrozen",
            "ReleasedFalsePositive",
          ],
        },
        lienAmount: numberSchema,
        failureReason: stringSchema,
        agentName: stringSchema,
      },
      required: ["lienRequestId", "lienStatus"],
      additionalProperties: false,
    },
    handler: updateLienStatus,
  },
  {
    name: "track_ftdh_dispute_status",
    description: "Call the mocked FTDHDisputeOnToList tracker and return the latest case package.",
    inputSchema: {
      type: "object",
      properties: {
        caseNo: stringSchema,
        agentName: stringSchema,
      },
      required: ["caseNo"],
      additionalProperties: false,
    },
    handler: trackFtdhDisputeStatus,
  },
  {
    name: "generate_ftdh_report",
    description: "Validate EFT fields, create or reuse the FTDH case, prepare evidence, optionally maker/checker approve, submit mocked FTDHLogDispute, request/find lien, track status, and save a JSON report.",
    inputSchema: {
      type: "object",
      properties: {
        transactionId: numberSchema,
        transactionRef: stringSchema,
        autoApprove: { type: "boolean" },
        makerName: stringSchema,
        checkerName: stringSchema,
        agentName: stringSchema,
        outputDir: stringSchema,
      },
      additionalProperties: false,
    },
    handler: generateFtdhReport,
  },
  {
    name: "get_ftdh_report",
    description: "Build a read-only report view for a transaction or case, including user, transaction trail, FTDH, lien, bank handoff, and evidence context.",
    inputSchema: {
      type: "object",
      properties: {
        transactionId: numberSchema,
        transactionRef: stringSchema,
        caseNo: stringSchema,
      },
      additionalProperties: false,
    },
    handler: getFtdhReport,
  },
  {
    name: "log_ftdh_for_beneficiary_bank",
    description: "For a cross-bank IBFT, log the mocked FTDH dispute to the beneficiary bank workflow and generate a saved report.",
    inputSchema: {
      type: "object",
      properties: {
        transactionId: numberSchema,
        transactionRef: stringSchema,
        caseNo: stringSchema,
        autoApprove: { type: "boolean" },
        outputDir: stringSchema,
      },
      additionalProperties: false,
    },
    handler: logFtdhForBeneficiaryBank,
  },
  {
    name: "log_ftdh_for_trail_bank",
    description: "Send a mocked FTDH handoff for a downstream flagged-amount trail hop and return the updated report.",
    inputSchema: {
      type: "object",
      properties: {
        transactionId: numberSchema,
        transactionRef: stringSchema,
        caseNo: stringSchema,
        trailEventId: numberSchema,
        hopNo: numberSchema,
        autoApprove: { type: "boolean" },
        outputDir: stringSchema,
      },
      additionalProperties: false,
    },
    handler: logFtdhForTrailBank,
  },
  {
    name: "check_sla_escalations",
    description: "Run SLA monitoring and return acknowledgement SLA status with supervisor/compliance escalations.",
    inputSchema: {
      type: "object",
      properties: {
        asOf: stringSchema,
        agentName: stringSchema,
      },
      additionalProperties: false,
    },
    handler: checkSlaEscalations,
  },
  {
    name: "export_demo_views",
    description: "Export curated demo JSON files for showcase cases, user investigation, device network, and SLA escalations.",
    inputSchema: {
      type: "object",
      properties: {
        outputDir: stringSchema,
        asOf: stringSchema,
      },
      additionalProperties: false,
    },
    handler: exportDemoViews,
  },
  {
    name: "get_tool_runtime_config",
    description: "Return the SQL Server/database configuration used by these tools, with password masked.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: getConfig,
  },
  {
    name: "get_app_config",
    description: "Return application config with secrets masked, including LLM provider, endpoints, links, agent, and database settings.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: () => ({
      configPath: getConfigPath(),
      config: getPublicConfig(),
    }),
  },
  {
    name: "get_llm_config_status",
    readonly: true,
    description: "Return the selected LLM provider/model and whether the required API key is configured.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: getLlmConfigStatus,
  },
  {
    name: "log_dashboard_agent_action",
    readonly: false,
    description: "Append an audit log entry for a dashboard-triggered LLM agent action.",
    inputSchema: {
      type: "object",
      properties: {
        mode: stringSchema,
        customerNo: stringSchema,
        transactionRef: stringSchema,
        riskLevel: stringSchema,
        runFile: stringSchema,
        actionName: stringSchema,
        actorName: stringSchema,
      },
      additionalProperties: false,
    },
    handler: logDashboardAgentAction,
  },
  {
    name: "log_dashboard_action",
    readonly: false,
    description: "Append an audit log entry for a dashboard officer action such as requesting or approving a lien.",
    inputSchema: {
      type: "object",
      properties: {
        entityType: stringSchema,
        entityId: numberSchema,
        actionName: stringSchema,
        actorType: stringSchema,
        actorName: stringSchema,
        details: stringSchema,
      },
      additionalProperties: false,
    },
    handler: logDashboardAction,
  },
];

const toolsByName = new Map(toolDefinitions.map((tool) => [tool.name, tool]));
const readonlyToolNames = new Set([
  "get_users",
  "get_showcase_cases",
  "get_user_investigation_summary",
  "get_user_ibft_transactions",
  "get_user_lien_history",
  "get_transactions_by_device_fingerprint",
  "get_ftdh_report",
  "get_tool_runtime_config",
  "get_app_config",
  "get_llm_config_status",
]);

export function listTools() {
  return toolDefinitions.map(({ name, description, inputSchema, readonly }) => ({
    name,
    description,
    inputSchema,
    readonly: readonly ?? readonlyToolNames.has(name),
  }));
}

export function callTool(name, input = {}) {
  const tool = toolsByName.get(name);
  if (!tool) {
    throw new Error(`Unknown tool: ${name}`);
  }

  return tool.handler(input || {});
}
