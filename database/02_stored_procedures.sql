/*
FTDH Agent Demo Stored Procedures
These procedures provide the tool surface an agent or MCP server can expose.
*/

USE FTDH_Demo;
GO

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_ValidateEFTTransactionFields
    @TransactionId BIGINT,
    @PersistResults BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM ftdh.Transactions WHERE TransactionId = @TransactionId)
    BEGIN
        THROW 50001, 'Transaction not found.', 1;
    END;

    DECLARE @Checks TABLE
    (
        FieldName SYSNAME NOT NULL,
        IsValid BIT NOT NULL,
        ValidationMessage NVARCHAR(300) NOT NULL
    );

    INSERT INTO @Checks (FieldName, IsValid, ValidationMessage)
    SELECT N'OriginatorName',
           CONVERT(BIT, CASE WHEN NULLIF(LTRIM(RTRIM(c.FullName)), N'') IS NULL THEN 0 ELSE 1 END),
           CASE WHEN NULLIF(LTRIM(RTRIM(c.FullName)), N'') IS NULL THEN N'Missing originator customer name.' ELSE N'Originator customer name present.' END
    FROM ftdh.Transactions t
    INNER JOIN ftdh.Customers c ON c.CustomerId = t.OriginatorCustomerId
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'BeneficiaryName',
           CONVERT(BIT, CASE WHEN NULLIF(LTRIM(RTRIM(t.BeneficiaryName)), N'') IS NULL THEN 0 ELSE 1 END),
           CASE WHEN NULLIF(LTRIM(RTRIM(t.BeneficiaryName)), N'') IS NULL THEN N'Missing beneficiary name.' ELSE N'Beneficiary name present.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'OriginatorAccountOrIBAN',
           CONVERT(BIT, CASE WHEN NULLIF(LTRIM(RTRIM(a.Iban)), N'') IS NULL AND NULLIF(LTRIM(RTRIM(a.AccountNoMasked)), N'') IS NULL THEN 0 ELSE 1 END),
           CASE WHEN NULLIF(LTRIM(RTRIM(a.Iban)), N'') IS NULL AND NULLIF(LTRIM(RTRIM(a.AccountNoMasked)), N'') IS NULL THEN N'Missing originator account or IBAN.' ELSE N'Originator account or IBAN present.' END
    FROM ftdh.Transactions t
    INNER JOIN ftdh.Accounts a ON a.AccountId = t.OriginatorAccountId
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'BeneficiaryAccountOrIBAN',
           CONVERT(BIT, CASE WHEN NULLIF(LTRIM(RTRIM(t.BeneficiaryIban)), N'') IS NULL AND NULLIF(LTRIM(RTRIM(t.BeneficiaryAccountNoMasked)), N'') IS NULL THEN 0 ELSE 1 END),
           CASE WHEN NULLIF(LTRIM(RTRIM(t.BeneficiaryIban)), N'') IS NULL AND NULLIF(LTRIM(RTRIM(t.BeneficiaryAccountNoMasked)), N'') IS NULL THEN N'Missing beneficiary account or IBAN.' ELSE N'Beneficiary account or IBAN present.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'OriginatingBank',
           CONVERT(BIT, CASE WHEN ob.BankId IS NULL THEN 0 ELSE 1 END),
           CASE WHEN ob.BankId IS NULL THEN N'Missing originating bank.' ELSE N'Originating bank present.' END
    FROM ftdh.Transactions t
    LEFT JOIN ftdh.Banks ob ON ob.BankId = t.OriginatorBankId
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'BeneficiaryBank',
           CONVERT(BIT, CASE WHEN bb.BankId IS NULL THEN 0 ELSE 1 END),
           CASE WHEN bb.BankId IS NULL THEN N'Missing beneficiary bank.' ELSE N'Beneficiary bank present.' END
    FROM ftdh.Transactions t
    LEFT JOIN ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'TransactionReference',
           CONVERT(BIT, CASE WHEN NULLIF(LTRIM(RTRIM(t.TransactionRef)), N'') IS NULL THEN 0 ELSE 1 END),
           CASE WHEN NULLIF(LTRIM(RTRIM(t.TransactionRef)), N'') IS NULL THEN N'Missing transaction reference.' ELSE N'Transaction reference present.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'TransactionDateTime',
           CONVERT(BIT, CASE WHEN t.TransactionAt IS NULL THEN 0 ELSE 1 END),
           CASE WHEN t.TransactionAt IS NULL THEN N'Missing transaction date/time.' ELSE N'Transaction date/time present.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'Amount',
           CONVERT(BIT, CASE WHEN t.Amount IS NULL OR t.Amount <= 0 THEN 0 ELSE 1 END),
           CASE WHEN t.Amount IS NULL OR t.Amount <= 0 THEN N'Missing or invalid transaction amount.' ELSE N'Transaction amount valid.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'Channel',
           CONVERT(BIT, CASE WHEN NULLIF(LTRIM(RTRIM(t.Channel)), N'') IS NULL THEN 0 ELSE 1 END),
           CASE WHEN NULLIF(LTRIM(RTRIM(t.Channel)), N'') IS NULL THEN N'Missing channel.' ELSE N'Channel present.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'Status',
           CONVERT(BIT, CASE WHEN NULLIF(LTRIM(RTRIM(t.Status)), N'') IS NULL THEN 0 ELSE 1 END),
           CASE WHEN NULLIF(LTRIM(RTRIM(t.Status)), N'') IS NULL THEN N'Missing transaction status.' ELSE N'Transaction status present.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId
    UNION ALL
    SELECT N'Currency',
           CONVERT(BIT, CASE WHEN t.Currency = 'PKR' THEN 1 ELSE 0 END),
           CASE WHEN t.Currency = 'PKR' THEN N'Currency is PKR.' ELSE N'Unexpected or missing currency.' END
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId;

    IF @PersistResults = 1
    BEGIN
        DELETE FROM ftdh.EftValidationResults
        WHERE TransactionId = @TransactionId;

        INSERT INTO ftdh.EftValidationResults (TransactionId, FieldName, IsValid, ValidationMessage)
        SELECT @TransactionId, FieldName, IsValid, ValidationMessage
        FROM @Checks;
    END;

    SELECT FieldName, IsValid, ValidationMessage
    FROM @Checks
    ORDER BY FieldName;

    SELECT CONVERT(BIT, CASE WHEN MIN(CONVERT(INT, IsValid)) = 1 THEN 1 ELSE 0 END) AS IsEftValid,
           SUM(CASE WHEN IsValid = 0 THEN 1 ELSE 0 END) AS MissingOrInvalidFieldCount
    FROM @Checks;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_DetectSuspiciousTransactions
    @MinimumRiskScore INT = 60,
    @DetectedByAgent NVARCHAR(120) = N'FraudTriageAgent'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Candidates TABLE
    (
        TransactionId BIGINT NOT NULL PRIMARY KEY,
        CustomerId INT NOT NULL,
        RiskScore INT NOT NULL,
        Severity VARCHAR(20) NOT NULL,
        RuleSummary NVARCHAR(500) NOT NULL,
        RecommendedAction NVARCHAR(300) NOT NULL,
        ScenarioCode NVARCHAR(40) NULL
    );

    INSERT INTO @Candidates (TransactionId, CustomerId, RiskScore, Severity, RuleSummary, RecommendedAction, ScenarioCode)
    SELECT t.TransactionId,
           t.OriginatorCustomerId,
           Score.RiskScore,
           CASE
               WHEN Score.RiskScore >= 115 THEN 'Critical'
               WHEN Score.RiskScore >= 85 THEN 'High'
               WHEN Score.RiskScore >= 60 THEN 'Medium'
               ELSE 'Low'
           END AS Severity,
           CONCAT(
               CASE WHEN t.IsNewBeneficiary = 1 THEN 'new beneficiary; ' ELSE '' END,
               CASE WHEN t.IsUnusualGeo = 1 THEN 'unusual device/IP/location; ' ELSE '' END,
               CASE WHEN t.IsStructuredTransfer = 1 THEN 'multiple small transfer pattern; ' ELSE '' END,
               CASE WHEN t.IsSameDeviceNetwork = 1 THEN 'same device used across accounts; ' ELSE '' END,
               CASE WHEN t.IsDormantAccountActivity = 1 THEN 'dormant account suddenly active; ' ELSE '' END,
               CASE WHEN t.IsLateNight = 1 THEN 'late-night transaction; ' ELSE '' END,
               CASE WHEN t.IsHighValue = 1 THEN 'high-value amount; ' ELSE '' END,
               CASE WHEN t.IsAfterOtpFailures = 1 THEN 'failed OTP attempts followed by success; ' ELSE '' END,
               CASE WHEN Sec.SecurityEventCount > 0 THEN 'recent sensitive profile/security event; ' ELSE '' END
           ) AS RuleSummary,
           CASE
               WHEN Score.RiskScore >= 85 THEN N'Generate FTDH case, prepare evidence bundle, route maker/checker, and request lien.'
               ELSE N'Triage alert and validate EFT fields before filing.'
           END AS RecommendedAction,
           t.ScenarioCode
    FROM ftdh.Transactions t
    OUTER APPLY
    (
        SELECT COUNT(*) AS SecurityEventCount
        FROM ftdh.CustomerSecurityEvents se
        WHERE se.CustomerId = t.OriginatorCustomerId
          AND se.EventAt BETWEEN DATEADD(HOUR, -24, t.TransactionAt) AND DATEADD(MINUTE, 5, t.TransactionAt)
          AND se.EventType IN ('PasswordReset', 'SIMChange', 'DeviceChange', 'BeneficiaryAdded')
    ) Sec
    CROSS APPLY
    (
        SELECT
            (CASE WHEN t.IsNewBeneficiary = 1 THEN 20 ELSE 0 END) +
            (CASE WHEN t.IsUnusualGeo = 1 THEN 30 ELSE 0 END) +
            (CASE WHEN t.IsStructuredTransfer = 1 THEN 40 ELSE 0 END) +
            (CASE WHEN t.IsSameDeviceNetwork = 1 THEN 45 ELSE 0 END) +
            (CASE WHEN t.IsDormantAccountActivity = 1 THEN 30 ELSE 0 END) +
            (CASE WHEN t.IsLateNight = 1 THEN 15 ELSE 0 END) +
            (CASE WHEN t.IsHighValue = 1 THEN 25 ELSE 0 END) +
            (CASE WHEN t.IsAfterOtpFailures = 1 THEN 35 ELSE 0 END) +
            (CASE WHEN Sec.SecurityEventCount > 0 THEN 35 ELSE 0 END) AS RiskScore
    ) Score
    WHERE t.TransactionType = 'IBFT'
      AND t.Status = 'Success'
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlerts fa WHERE fa.TransactionId = t.TransactionId)
      AND Score.RiskScore >= @MinimumRiskScore;

    INSERT INTO ftdh.FraudAlerts
    (
        AlertNo, TransactionId, CustomerId, RuleSummary, RiskScore, Severity,
        AlertStatus, DetectedAt, AssignedTo, RecommendedAction, ScenarioCode
    )
    SELECT CONCAT('ALRT-', LEFT(t.TransactionRef, 54)),
           x.TransactionId,
           x.CustomerId,
           x.RuleSummary,
           x.RiskScore,
           x.Severity,
           'New',
           SYSUTCDATETIME(),
           @DetectedByAgent,
           x.RecommendedAction,
           x.ScenarioCode
    FROM @Candidates x
    INNER JOIN ftdh.Transactions t ON t.TransactionId = x.TransactionId;

    INSERT INTO ftdh.FraudAlertReasons (AlertId, RuleId, ReasonText, ScoreContribution)
    SELECT fa.AlertId, r.RuleId, N'Beneficiary was newly added before the IBFT.', 20
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    INNER JOIN ftdh.FraudRules r ON r.RuleCode = 'NEW_BENEFICIARY'
    WHERE t.IsNewBeneficiary = 1
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlertReasons ar WHERE ar.AlertId = fa.AlertId AND ar.RuleId = r.RuleId);

    INSERT INTO ftdh.FraudAlertReasons (AlertId, RuleId, ReasonText, ScoreContribution)
    SELECT fa.AlertId, r.RuleId, N'Login/session originated from unusual IP, city, country, or VPN.', 30
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    INNER JOIN ftdh.FraudRules r ON r.RuleCode = 'UNUSUAL_GEO'
    WHERE t.IsUnusualGeo = 1
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlertReasons ar WHERE ar.AlertId = fa.AlertId AND ar.RuleId = r.RuleId);

    INSERT INTO ftdh.FraudAlertReasons (AlertId, RuleId, ReasonText, ScoreContribution)
    SELECT fa.AlertId, r.RuleId, N'Multiple smaller IBFTs indicate structuring to avoid limits.', 40
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    INNER JOIN ftdh.FraudRules r ON r.RuleCode = 'STRUCTURED_TRANSFERS'
    WHERE t.IsStructuredTransfer = 1
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlertReasons ar WHERE ar.AlertId = fa.AlertId AND ar.RuleId = r.RuleId);

    INSERT INTO ftdh.FraudAlertReasons (AlertId, RuleId, ReasonText, ScoreContribution)
    SELECT fa.AlertId, r.RuleId, N'Same device fingerprint appears across unrelated customer accounts.', 45
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    INNER JOIN ftdh.FraudRules r ON r.RuleCode = 'SHARED_DEVICE'
    WHERE t.IsSameDeviceNetwork = 1
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlertReasons ar WHERE ar.AlertId = fa.AlertId AND ar.RuleId = r.RuleId);

    INSERT INTO ftdh.FraudAlertReasons (AlertId, RuleId, ReasonText, ScoreContribution)
    SELECT fa.AlertId, r.RuleId, N'Dormant or low-activity account suddenly initiated IBFT activity.', 30
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    INNER JOIN ftdh.FraudRules r ON r.RuleCode = 'DORMANT_ACTIVITY'
    WHERE t.IsDormantAccountActivity = 1
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlertReasons ar WHERE ar.AlertId = fa.AlertId AND ar.RuleId = r.RuleId);

    INSERT INTO ftdh.FraudAlertReasons (AlertId, RuleId, ReasonText, ScoreContribution)
    SELECT fa.AlertId, r.RuleId, N'High-value IBFT was sent outside the customer normal activity window.', 40
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    INNER JOIN ftdh.FraudRules r ON r.RuleCode = 'LATE_NIGHT_HIGH_VALUE'
    WHERE t.IsLateNight = 1 AND t.IsHighValue = 1
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlertReasons ar WHERE ar.AlertId = fa.AlertId AND ar.RuleId = r.RuleId);

    INSERT INTO ftdh.FraudAlertReasons (AlertId, RuleId, ReasonText, ScoreContribution)
    SELECT fa.AlertId, r.RuleId, N'Several failed OTP attempts were followed by a successful OTP and IBFT.', 35
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    INNER JOIN ftdh.FraudRules r ON r.RuleCode = 'OTP_FAIL_THEN_SUCCESS'
    WHERE t.IsAfterOtpFailures = 1
      AND NOT EXISTS (SELECT 1 FROM ftdh.FraudAlertReasons ar WHERE ar.AlertId = fa.AlertId AND ar.RuleId = r.RuleId);

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    SELECT 'FraudAlert', fa.AlertId, 'DetectSuspiciousTransaction', 'Agent', @DetectedByAgent,
           CONCAT('Risk score ', fa.RiskScore, '; ', fa.RuleSummary)
    FROM ftdh.FraudAlerts fa
    INNER JOIN @Candidates c ON c.TransactionId = fa.TransactionId;

    SELECT fa.*
    FROM ftdh.FraudAlerts fa
    INNER JOIN @Candidates c ON c.TransactionId = fa.TransactionId
    ORDER BY fa.RiskScore DESC, fa.DetectedAt DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_PrepareEvidenceBundle
    @CaseId BIGINT,
    @PreparedByAgent NVARCHAR(120) = N'EvidenceAgent'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @TransactionId BIGINT;
    DECLARE @BundleId BIGINT;

    SELECT @TransactionId = TransactionId
    FROM ftdh.FTDHCases
    WHERE CaseId = @CaseId;

    IF @TransactionId IS NULL
    BEGIN
        THROW 50002, 'FTDH case not found.', 1;
    END;

    SELECT @BundleId = EvidenceBundleId
    FROM ftdh.EvidenceBundles
    WHERE CaseId = @CaseId;

    IF @BundleId IS NULL
    BEGIN
        INSERT INTO ftdh.EvidenceBundles (CaseId, BundleNo, PreparedByAgent, Summary, HashValue)
        SELECT @CaseId,
               CONCAT('EVB-', fc.CaseNo),
               @PreparedByAgent,
               CONCAT('Evidence bundle for ', fc.CaseNo, ' / ', t.TransactionRef, ': transaction, session, device, OTP, alert, and lien context.'),
               CONVERT(NVARCHAR(128), HASHBYTES('SHA2_256', CONCAT(fc.CaseNo, '|', t.TransactionRef, '|', SYSUTCDATETIME())), 2)
        FROM ftdh.FTDHCases fc
        INNER JOIN ftdh.Transactions t ON t.TransactionId = fc.TransactionId
        WHERE fc.CaseId = @CaseId;

        SET @BundleId = SCOPE_IDENTITY();
    END;

    IF NOT EXISTS (SELECT 1 FROM ftdh.EvidenceItems WHERE EvidenceBundleId = @BundleId AND ItemType = 'Transaction')
    BEGIN
        INSERT INTO ftdh.EvidenceItems (EvidenceBundleId, ItemType, SourceTable, SourceRecordId, EvidenceJson)
        SELECT @BundleId,
               'Transaction',
               'ftdh.Transactions',
               t.TransactionId,
               (
                   SELECT t.TransactionRef, t.TransactionType, t.Direction, t.Channel, t.Amount, t.Currency,
                          t.TransactionAt, t.Status, t.BeneficiaryName, t.BeneficiaryAccountNoMasked,
                          ob.BankName AS OriginatingBank, bb.BankName AS BeneficiaryBank,
                          t.IsNewBeneficiary, t.IsLateNight, t.IsHighValue, t.IsAfterOtpFailures,
                          t.IsDormantAccountActivity, t.IsUnusualGeo, t.IsStructuredTransfer,
                          t.IsSameDeviceNetwork, t.ScenarioCode
                   FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
               )
        FROM ftdh.Transactions t
        INNER JOIN ftdh.Banks ob ON ob.BankId = t.OriginatorBankId
        INNER JOIN ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
        WHERE t.TransactionId = @TransactionId;
    END;

    IF NOT EXISTS (SELECT 1 FROM ftdh.EvidenceItems WHERE EvidenceBundleId = @BundleId AND ItemType = 'DeviceSession')
    BEGIN
        INSERT INTO ftdh.EvidenceItems (EvidenceBundleId, ItemType, SourceTable, SourceRecordId, EvidenceJson)
        SELECT @BundleId,
               'DeviceSession',
               'ftdh.UserDeviceSessions',
               ISNULL(t.SessionId, 0),
               (
                   SELECT d.DeviceFingerprint, d.DeviceType, d.OperatingSystem, d.AppVersion, d.TrustLevel,
                          s.LoginAt, s.IpAddress, s.GeoCity, s.GeoCountry, s.IsVpn, s.LoginRiskScore
                   FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
               )
        FROM ftdh.Transactions t
        LEFT JOIN ftdh.Devices d ON d.DeviceId = t.DeviceId
        LEFT JOIN ftdh.UserDeviceSessions s ON s.SessionId = t.SessionId
        WHERE t.TransactionId = @TransactionId;
    END;

    IF NOT EXISTS (SELECT 1 FROM ftdh.EvidenceItems WHERE EvidenceBundleId = @BundleId AND ItemType = 'OtpHistory')
    BEGIN
        INSERT INTO ftdh.EvidenceItems (EvidenceBundleId, ItemType, SourceTable, SourceRecordId, EvidenceJson)
        SELECT @BundleId,
               'OtpHistory',
               'ftdh.OtpEvents',
               0,
               COALESCE(
                   (
                       SELECT oe.EventAt, oe.AttemptNo, oe.OtpChannel, oe.Status, oe.FailureReason, oe.IpAddress
                       FROM ftdh.OtpEvents oe
                       WHERE oe.TransactionId = @TransactionId
                       ORDER BY oe.EventAt
                       FOR JSON PATH
                   ),
                   N'[]'
               );
    END;

    IF NOT EXISTS (SELECT 1 FROM ftdh.EvidenceItems WHERE EvidenceBundleId = @BundleId AND ItemType = 'FraudAlert')
    BEGIN
        INSERT INTO ftdh.EvidenceItems (EvidenceBundleId, ItemType, SourceTable, SourceRecordId, EvidenceJson)
        SELECT @BundleId,
               'FraudAlert',
               'ftdh.FraudAlerts',
               fa.AlertId,
               (
                   SELECT fa.AlertNo, fa.RiskScore, fa.Severity, fa.AlertStatus, fa.RuleSummary,
                          fa.RecommendedAction,
                          (
                              SELECT ar.ReasonText, ar.ScoreContribution
                              FROM ftdh.FraudAlertReasons ar
                              WHERE ar.AlertId = fa.AlertId
                              FOR JSON PATH
                          ) AS Reasons
                   FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
               )
        FROM ftdh.FraudAlerts fa
        WHERE fa.TransactionId = @TransactionId;
    END;

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES ('FTDHCase', @CaseId, 'PrepareEvidenceBundle', 'Agent', @PreparedByAgent, CONCAT('Evidence bundle ', @BundleId, ' prepared or refreshed.'));

    SELECT eb.*
    FROM ftdh.EvidenceBundles eb
    WHERE eb.EvidenceBundleId = @BundleId;

    SELECT ei.*
    FROM ftdh.EvidenceItems ei
    WHERE ei.EvidenceBundleId = @BundleId
    ORDER BY ei.EvidenceItemId;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_CreateFTDHCaseFromTransaction
    @TransactionId BIGINT = NULL,
    @TransactionRef NVARCHAR(50) = NULL,
    @CreatedByAgent NVARCHAR(120) = N'FTDHFilingAgent'
AS
BEGIN
    SET NOCOUNT ON;

    IF @TransactionId IS NULL
    BEGIN
        SELECT @TransactionId = TransactionId
        FROM ftdh.Transactions
        WHERE TransactionRef = @TransactionRef;
    END;

    IF @TransactionId IS NULL
    BEGIN
        THROW 50003, 'Transaction not found.', 1;
    END;

    DECLARE @ExistingCaseId BIGINT;
    SELECT @ExistingCaseId = CaseId
    FROM ftdh.FTDHCases
    WHERE TransactionId = @TransactionId;

    IF @ExistingCaseId IS NOT NULL
    BEGIN
        EXEC ftdh.usp_PrepareEvidenceBundle @CaseId = @ExistingCaseId, @PreparedByAgent = @CreatedByAgent;
        SELECT * FROM ftdh.FTDHCases WHERE CaseId = @ExistingCaseId;
        RETURN;
    END;

    EXEC ftdh.usp_ValidateEFTTransactionFields @TransactionId = @TransactionId, @PersistResults = 1;

    DECLARE @CustomerId INT;
    DECLARE @AlertId BIGINT;
    DECLARE @ComplaintId BIGINT;
    DECLARE @TxnRef NVARCHAR(50);
    DECLARE @ReceivedAt DATETIME2(0);

    SELECT @CustomerId = t.OriginatorCustomerId,
           @TxnRef = t.TransactionRef,
           @ReceivedAt = DATEADD(MINUTE, 20, t.TransactionAt)
    FROM ftdh.Transactions t
    WHERE t.TransactionId = @TransactionId;

    SELECT @AlertId = fa.AlertId
    FROM ftdh.FraudAlerts fa
    WHERE fa.TransactionId = @TransactionId;

    IF @AlertId IS NULL
    BEGIN
        EXEC ftdh.usp_DetectSuspiciousTransactions @MinimumRiskScore = 1, @DetectedByAgent = N'FraudTriageAgent';

        SELECT @AlertId = fa.AlertId
        FROM ftdh.FraudAlerts fa
        WHERE fa.TransactionId = @TransactionId;
    END;

    INSERT INTO ftdh.Complaints
    (
        ComplaintNo, CustomerId, TransactionId, ReceivedAt, Channel, ComplaintSummary,
        AcknowledgedAt, AcknowledgementDueAt, Status
    )
    VALUES
    (
        CONCAT('CMP-', @TxnRef),
        @CustomerId,
        @TransactionId,
        @ReceivedAt,
        'AgentGenerated',
        CONCAT('Agent-generated complaint for suspicious IBFT ', @TxnRef, '.'),
        DATEADD(HOUR, 1, @ReceivedAt),
        DATEADD(HOUR, 48, @ReceivedAt),
        'Acknowledged'
    );

    SET @ComplaintId = SCOPE_IDENTITY();

    INSERT INTO ftdh.FTDHCases
    (
        CaseNo, TransactionId, CustomerId, AlertId, ComplaintId, CaseStatus,
        Priority, CreatedAt, UpdatedAt, CurrentFtdhStatus, SlaDueAt
    )
    SELECT CONCAT('FTDH-', @TxnRef),
           @TransactionId,
           @CustomerId,
           @AlertId,
           @ComplaintId,
           'PendingMaker',
           CASE WHEN fa.Severity IN ('Critical', 'High') THEN fa.Severity ELSE 'Medium' END,
           SYSUTCDATETIME(),
           SYSUTCDATETIME(),
           'Drafted',
           DATEADD(HOUR, 48, @ReceivedAt)
    FROM ftdh.FraudAlerts fa
    WHERE fa.AlertId = @AlertId;

    DECLARE @CaseId BIGINT = SCOPE_IDENTITY();

    INSERT INTO ftdh.MakerCheckerApprovals (CaseId, ApprovalRole, Decision)
    VALUES (@CaseId, 'Maker', 'Pending'), (@CaseId, 'Checker', 'Pending');

    INSERT INTO ftdh.SlaEvents (CaseId, ComplaintId, SlaType, DueAt, CompletedAt, Status)
    VALUES (@CaseId, @ComplaintId, 'ComplaintAcknowledgement48h', DATEADD(HOUR, 48, @ReceivedAt), DATEADD(HOUR, 1, @ReceivedAt), 'Completed');

    UPDATE ftdh.FraudAlerts
    SET AlertStatus = 'CaseCreated'
    WHERE AlertId = @AlertId;

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES ('FTDHCase', @CaseId, 'CreateFTDHCase', 'Agent', @CreatedByAgent, CONCAT('Created FTDH case for transaction ', @TxnRef, '.'));

    EXEC ftdh.usp_PrepareEvidenceBundle @CaseId = @CaseId, @PreparedByAgent = @CreatedByAgent;

    SELECT * FROM ftdh.FTDHCases WHERE CaseId = @CaseId;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_RecordMakerCheckerDecision
    @CaseNo NVARCHAR(60),
    @ApprovalRole VARCHAR(20),
    @ApproverName NVARCHAR(120),
    @Decision VARCHAR(20),
    @Comments NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CaseId BIGINT;
    SELECT @CaseId = CaseId
    FROM ftdh.FTDHCases
    WHERE CaseNo = @CaseNo;

    IF @CaseId IS NULL
    BEGIN
        THROW 50004, 'FTDH case not found.', 1;
    END;

    IF @ApprovalRole = 'Checker'
       AND @Decision = 'Approved'
       AND NOT EXISTS
       (
           SELECT 1
           FROM ftdh.MakerCheckerApprovals
           WHERE CaseId = @CaseId AND ApprovalRole = 'Maker' AND Decision = 'Approved'
       )
    BEGIN
        THROW 50005, 'Checker approval requires maker approval first.', 1;
    END;

    UPDATE ftdh.MakerCheckerApprovals
    SET ApproverName = @ApproverName,
        Decision = @Decision,
        DecisionAt = SYSUTCDATETIME(),
        Comments = @Comments
    WHERE CaseId = @CaseId
      AND ApprovalRole = @ApprovalRole;

    IF @Decision = 'Rejected'
    BEGIN
        UPDATE ftdh.FTDHCases
        SET CaseStatus = 'Closed',
            UpdatedAt = SYSUTCDATETIME(),
            CurrentFtdhStatus = CONCAT(@ApprovalRole, ' rejected')
        WHERE CaseId = @CaseId;
    END
    ELSE IF @ApprovalRole = 'Maker' AND @Decision = 'Approved'
    BEGIN
        UPDATE ftdh.FTDHCases
        SET CaseStatus = 'PendingChecker',
            UpdatedAt = SYSUTCDATETIME()
        WHERE CaseId = @CaseId;
    END
    ELSE IF @ApprovalRole = 'Checker' AND @Decision = 'Approved'
    BEGIN
        UPDATE ftdh.FTDHCases
        SET CaseStatus = 'ApprovedForFTDH',
            UpdatedAt = SYSUTCDATETIME(),
            CurrentFtdhStatus = 'Approved for FTDHLogDispute'
        WHERE CaseId = @CaseId;
    END;

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES ('FTDHCase', @CaseId, CONCAT(@ApprovalRole, 'Decision'), @ApprovalRole, @ApproverName, CONCAT(@Decision, ': ', COALESCE(@Comments, '')));

    SELECT fc.CaseNo, fc.CaseStatus, m.ApprovalRole, m.Decision, m.ApproverName, m.DecisionAt, m.Comments
    FROM ftdh.FTDHCases fc
    INNER JOIN ftdh.MakerCheckerApprovals m ON m.CaseId = fc.CaseId
    WHERE fc.CaseId = @CaseId
    ORDER BY m.ApprovalRole;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_SubmitMockFTDHLogDispute
    @CaseNo NVARCHAR(60),
    @SubmittedByAgent NVARCHAR(120) = N'FTDHFilingAgent'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CaseId BIGINT;
    DECLARE @TransactionId BIGINT;
    DECLARE @ExternalRef NVARCHAR(80);
    DECLARE @RequestPayload NVARCHAR(MAX);
    DECLARE @ResponsePayload NVARCHAR(MAX);

    SELECT @CaseId = fc.CaseId,
           @TransactionId = fc.TransactionId
    FROM ftdh.FTDHCases fc
    WHERE fc.CaseNo = @CaseNo;

    IF @CaseId IS NULL
    BEGIN
        THROW 50006, 'FTDH case not found.', 1;
    END;

    IF NOT EXISTS
    (
        SELECT 1
        FROM ftdh.MakerCheckerApprovals
        WHERE CaseId = @CaseId AND ApprovalRole = 'Checker' AND Decision = 'Approved'
    )
    BEGIN
        THROW 50007, 'Case must be checker-approved before mock FTDHLogDispute submission.', 1;
    END;

    SET @ExternalRef = CONCAT('MOCK-FTDH-', RIGHT('0000000000' + CONVERT(VARCHAR(10), @CaseId), 10));

    SELECT @RequestPayload =
    (
        SELECT fc.CaseNo, t.TransactionRef, t.Amount, t.Currency, t.TransactionAt, t.Channel,
               c.FullName AS OriginatorName, a.Iban AS OriginatorIban, ob.BankCode AS OriginatorBank,
               t.BeneficiaryName, t.BeneficiaryIban, bb.BankCode AS BeneficiaryBank,
               fa.RiskScore, fa.Severity, fa.RuleSummary
        FROM ftdh.FTDHCases fc
        INNER JOIN ftdh.Transactions t ON t.TransactionId = fc.TransactionId
        INNER JOIN ftdh.Customers c ON c.CustomerId = fc.CustomerId
        INNER JOIN ftdh.Accounts a ON a.AccountId = t.OriginatorAccountId
        INNER JOIN ftdh.Banks ob ON ob.BankId = t.OriginatorBankId
        INNER JOIN ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
        LEFT JOIN ftdh.FraudAlerts fa ON fa.AlertId = fc.AlertId
        WHERE fc.CaseId = @CaseId
        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
    );

    SET @ResponsePayload = CONCAT(
        '{"success":true,"operation":"FTDHLogDispute","externalDisputeId":"',
        @ExternalRef,
        '","status":"Logged","message":"Mock dispute logged successfully."}'
    );

    INSERT INTO ftdh.FTDHApiCalls
    (
        CaseId, Operation, RequestPayload, ResponsePayload, HttpStatus,
        ExternalReference, IsSuccess
    )
    VALUES
    (
        @CaseId, 'FTDHLogDispute', @RequestPayload, @ResponsePayload, 200,
        @ExternalRef, 1
    );

    UPDATE ftdh.FTDHCases
    SET CaseStatus = 'LoggedFTDH',
        UpdatedAt = SYSUTCDATETIME(),
        ExternalFtdhDisputeId = @ExternalRef,
        FtdhLoggedAt = SYSUTCDATETIME(),
        CurrentFtdhStatus = 'Logged'
    WHERE CaseId = @CaseId;

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES ('FTDHCase', @CaseId, 'FTDHLogDispute', 'Agent', @SubmittedByAgent, CONCAT('Mock FTDHLogDispute submitted: ', @ExternalRef));

    SELECT fc.CaseNo, fc.ExternalFtdhDisputeId, fc.CaseStatus, fc.CurrentFtdhStatus, api.ResponsePayload
    FROM ftdh.FTDHCases fc
    INNER JOIN ftdh.FTDHApiCalls api ON api.CaseId = fc.CaseId AND api.Operation = 'FTDHLogDispute'
    WHERE fc.CaseId = @CaseId
    ORDER BY api.ApiCallId DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_RequestLien
    @CaseNo NVARCHAR(60),
    @RequestedAmount DECIMAL(18,2) = NULL,
    @RequestedByAgent NVARCHAR(120) = N'LienCoordinationAgent'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CaseId BIGINT;
    DECLARE @TransactionId BIGINT;

    SELECT @CaseId = fc.CaseId,
           @TransactionId = fc.TransactionId
    FROM ftdh.FTDHCases fc
    WHERE fc.CaseNo = @CaseNo;

    IF @CaseId IS NULL
    BEGIN
        THROW 50008, 'FTDH case not found.', 1;
    END;

    IF EXISTS (SELECT 1 FROM ftdh.LienRequests WHERE CaseId = @CaseId)
    BEGIN
        SELECT * FROM ftdh.LienRequests WHERE CaseId = @CaseId ORDER BY LienRequestId DESC;
        RETURN;
    END;

    INSERT INTO ftdh.LienRequests
    (
        CaseId, TransactionId, BeneficiaryBankId, BeneficiaryAccountNoMasked,
        RequestedAmount, LienStatus, FtdhExternalReference
    )
    SELECT @CaseId,
           t.TransactionId,
           t.BeneficiaryBankId,
           t.BeneficiaryAccountNoMasked,
           COALESCE(@RequestedAmount, t.Amount),
           'Requested',
           fc.ExternalFtdhDisputeId
    FROM ftdh.Transactions t
    INNER JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
    WHERE fc.CaseId = @CaseId;

    UPDATE ftdh.FTDHCases
    SET CaseStatus = 'AwaitingBeneficiaryBank',
        CurrentFtdhStatus = 'Lien requested from beneficiary bank',
        UpdatedAt = SYSUTCDATETIME()
    WHERE CaseId = @CaseId;

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES ('FTDHCase', @CaseId, 'RequestLien', 'Agent', @RequestedByAgent, 'Lien request created for beneficiary bank response.');

    SELECT * FROM ftdh.LienRequests WHERE CaseId = @CaseId ORDER BY LienRequestId DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_UpdateLienStatus
    @LienRequestId BIGINT,
    @LienStatus VARCHAR(40),
    @LienAmount DECIMAL(18,2) = NULL,
    @FailureReason NVARCHAR(300) = NULL,
    @UpdatedByAgent NVARCHAR(120) = N'LienCoordinationAgent'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CaseId BIGINT;
    DECLARE @RequestedAmount DECIMAL(18,2);

    SELECT @CaseId = CaseId,
           @RequestedAmount = RequestedAmount
    FROM ftdh.LienRequests
    WHERE LienRequestId = @LienRequestId;

    IF @CaseId IS NULL
    BEGIN
        THROW 50009, 'Lien request not found.', 1;
    END;

    UPDATE ftdh.LienRequests
    SET LienStatus = @LienStatus,
        LienAmount = COALESCE(@LienAmount,
                              CASE WHEN @LienStatus = 'FullLienPlaced' THEN @RequestedAmount ELSE LienAmount END),
        FailureReason = @FailureReason,
        RespondedAt = SYSUTCDATETIME(),
        IsActive = CASE WHEN @LienStatus = 'ReleasedFalsePositive' THEN 0 ELSE IsActive END
    WHERE LienRequestId = @LienRequestId;

    UPDATE ftdh.FTDHCases
    SET CaseStatus =
        CASE
            WHEN @LienStatus IN ('FullLienPlaced', 'PartialLienPlaced') THEN 'LienInProcess'
            WHEN @LienStatus IN ('FailedFundsWithdrawn', 'RejectedAccountClosedOrFrozen') THEN 'Escalated'
            WHEN @LienStatus = 'ReleasedFalsePositive' THEN 'FalsePositive'
            ELSE CaseStatus
        END,
        CurrentFtdhStatus =
        CASE
            WHEN @LienStatus = 'FullLienPlaced' THEN 'Full lien placed by beneficiary bank'
            WHEN @LienStatus = 'PartialLienPlaced' THEN 'Partial lien placed by beneficiary bank'
            WHEN @LienStatus = 'FailedFundsWithdrawn' THEN 'Lien failed; funds already withdrawn'
            WHEN @LienStatus = 'RejectedAccountClosedOrFrozen' THEN 'Lien rejected; beneficiary account closed or frozen'
            WHEN @LienStatus = 'ReleasedFalsePositive' THEN 'Lien released after false-positive investigation'
            ELSE CurrentFtdhStatus
        END,
        UpdatedAt = SYSUTCDATETIME()
    WHERE CaseId = @CaseId;

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES ('LienRequest', @LienRequestId, 'UpdateLienStatus', 'Agent', @UpdatedByAgent, CONCAT(@LienStatus, ': ', COALESCE(@FailureReason, '')));

    SELECT lr.*, fc.CaseNo, fc.CaseStatus, fc.CurrentFtdhStatus
    FROM ftdh.LienRequests lr
    INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId
    WHERE lr.LienRequestId = @LienRequestId;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_TrackMockFTDHDisputeOnToList
    @CaseNo NVARCHAR(60),
    @TrackedByAgent NVARCHAR(120) = N'FTDHStatusAgent'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CaseId BIGINT;
    DECLARE @Status NVARCHAR(120);
    DECLARE @RequestPayload NVARCHAR(MAX);
    DECLARE @ResponsePayload NVARCHAR(MAX);

    SELECT @CaseId = CaseId
    FROM ftdh.FTDHCases
    WHERE CaseNo = @CaseNo;

    IF @CaseId IS NULL
    BEGIN
        THROW 50010, 'FTDH case not found.', 1;
    END;

    SELECT TOP (1)
           @Status =
           CASE
               WHEN lr.LienStatus = 'FullLienPlaced' THEN 'Beneficiary bank response: full lien placed'
               WHEN lr.LienStatus = 'PartialLienPlaced' THEN 'Beneficiary bank response: partial lien placed'
               WHEN lr.LienStatus = 'FailedFundsWithdrawn' THEN 'Beneficiary bank response: funds already withdrawn'
               WHEN lr.LienStatus = 'RejectedAccountClosedOrFrozen' THEN 'Beneficiary bank response: account closed or frozen'
               WHEN lr.LienStatus = 'ReleasedFalsePositive' THEN 'Case marked false positive; lien released'
               WHEN lr.LienStatus IN ('Requested', 'Pending') THEN 'Awaiting beneficiary bank lien response'
               ELSE 'Logged'
           END
    FROM ftdh.LienRequests lr
    WHERE lr.CaseId = @CaseId
    ORDER BY lr.LienRequestId DESC;

    SET @Status = COALESCE(@Status, 'Logged; no lien response yet');

    SELECT @RequestPayload =
    (
        SELECT CaseNo, ExternalFtdhDisputeId
        FROM ftdh.FTDHCases
        WHERE CaseId = @CaseId
        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
    );

    SET @ResponsePayload = CONCAT(
        '{"success":true,"operation":"FTDHDisputeOnToList","status":"',
        @Status,
        '"}'
    );

    INSERT INTO ftdh.FTDHApiCalls
    (
        CaseId, Operation, RequestPayload, ResponsePayload, HttpStatus,
        ExternalReference, IsSuccess
    )
    SELECT @CaseId,
           'FTDHDisputeOnToList',
           @RequestPayload,
           @ResponsePayload,
           200,
           ExternalFtdhDisputeId,
           1
    FROM ftdh.FTDHCases
    WHERE CaseId = @CaseId;

    UPDATE ftdh.FTDHCases
    SET CurrentFtdhStatus = @Status,
        UpdatedAt = SYSUTCDATETIME()
    WHERE CaseId = @CaseId;

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    VALUES ('FTDHCase', @CaseId, 'FTDHDisputeOnToList', 'Agent', @TrackedByAgent, @Status);

    SELECT fc.CaseNo, fc.ExternalFtdhDisputeId, fc.CaseStatus, fc.CurrentFtdhStatus,
           lr.LienStatus, lr.RequestedAmount, lr.LienAmount, lr.FailureReason
    FROM ftdh.FTDHCases fc
    LEFT JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
    WHERE fc.CaseId = @CaseId
    ORDER BY lr.LienRequestId DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_GetUserIBFTTransactions
    @CustomerId INT = NULL,
    @CustomerNo NVARCHAR(30) = NULL,
    @AccountId INT = NULL,
    @FromDate DATETIME2(0) = NULL,
    @ToDate DATETIME2(0) = NULL,
    @Direction VARCHAR(10) = NULL,
    @IncludeFraudContext BIT = 1,
    @IncludeAllTransactionTypes BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ResolvedCustomerId INT = @CustomerId;

    IF @ResolvedCustomerId IS NULL AND @CustomerNo IS NOT NULL
    BEGIN
        SELECT @ResolvedCustomerId = CustomerId
        FROM ftdh.Customers
        WHERE CustomerNo = @CustomerNo;
    END;

    IF @ResolvedCustomerId IS NULL AND @AccountId IS NOT NULL
    BEGIN
        SELECT @ResolvedCustomerId = CustomerId
        FROM ftdh.Accounts
        WHERE AccountId = @AccountId;
    END;

    IF @ResolvedCustomerId IS NULL
    BEGIN
        THROW 50011, 'Customer could not be resolved. Provide CustomerId, CustomerNo, or AccountId.', 1;
    END;

    SELECT t.TransactionId,
           t.TransactionRef,
           t.TransactionType,
           t.Direction,
           CASE
               WHEN t.OriginatorCustomerId = @ResolvedCustomerId THEN 'Originator'
               WHEN EXISTS
                    (
                        SELECT 1
                        FROM ftdh.Accounts userAccount
                        WHERE userAccount.CustomerId = @ResolvedCustomerId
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
           CASE WHEN @IncludeFraudContext = 1 THEN fa.AlertNo ELSE NULL END AS AlertNo,
           CASE WHEN @IncludeFraudContext = 1 THEN fa.RiskScore ELSE NULL END AS RiskScore,
           CASE WHEN @IncludeFraudContext = 1 THEN fa.Severity ELSE NULL END AS AlertSeverity,
           CASE WHEN @IncludeFraudContext = 1 THEN fa.RuleSummary ELSE NULL END AS FraudReasonSummary,
           CASE WHEN @IncludeFraudContext = 1 THEN fc.CaseNo ELSE NULL END AS FTDHCaseNo,
           CASE WHEN @IncludeFraudContext = 1 THEN fc.CaseStatus ELSE NULL END AS FTDHCaseStatus,
           CASE WHEN @IncludeFraudContext = 1 THEN lr.LienStatus ELSE NULL END AS LienStatus,
           CASE WHEN @IncludeFraudContext = 1 THEN lr.LienAmount ELSE NULL END AS LienAmount,
           CASE WHEN @IncludeFraudContext = 1 THEN rr.RecoveryStatus ELSE NULL END AS RecoveryStatus,
           CASE WHEN @IncludeFraudContext = 1 THEN rr.RefundedAmount ELSE NULL END AS RefundedAmount
    FROM ftdh.Transactions t
    INNER JOIN ftdh.Customers c ON c.CustomerId = t.OriginatorCustomerId
    INNER JOIN ftdh.Accounts a ON a.AccountId = t.OriginatorAccountId
    INNER JOIN ftdh.Banks ob ON ob.BankId = t.OriginatorBankId
    INNER JOIN ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
    LEFT JOIN ftdh.Branches obr ON obr.BranchId = t.OriginatorBranchId
    LEFT JOIN ftdh.Branches bbr ON bbr.BranchId = t.BeneficiaryBranchId
    LEFT JOIN ftdh.Devices d ON d.DeviceId = t.DeviceId
    LEFT JOIN ftdh.UserDeviceSessions s ON s.SessionId = t.SessionId
    LEFT JOIN ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
    LEFT JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
    LEFT JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
    LEFT JOIN ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
    WHERE (@IncludeAllTransactionTypes = 1 OR t.TransactionType = 'IBFT')
      AND
      (
          t.OriginatorCustomerId = @ResolvedCustomerId
          OR EXISTS
          (
              SELECT 1
              FROM ftdh.Accounts userAccount
              WHERE userAccount.CustomerId = @ResolvedCustomerId
                AND userAccount.Iban = t.BeneficiaryIban
          )
      )
      AND
      (
          @AccountId IS NULL
          OR t.OriginatorAccountId = @AccountId
          OR EXISTS
          (
              SELECT 1
              FROM ftdh.Accounts accountFilter
              WHERE accountFilter.AccountId = @AccountId
                AND accountFilter.Iban = t.BeneficiaryIban
          )
      )
      AND (@FromDate IS NULL OR t.TransactionAt >= @FromDate)
      AND (@ToDate IS NULL OR t.TransactionAt < DATEADD(DAY, 1, @ToDate))
      AND (@Direction IS NULL OR t.Direction = @Direction)
    ORDER BY t.TransactionAt DESC, t.TransactionId DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_GetUserLienHistory
    @CustomerId INT = NULL,
    @CustomerNo NVARCHAR(30) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ResolvedCustomerId INT = @CustomerId;

    IF @ResolvedCustomerId IS NULL AND @CustomerNo IS NOT NULL
    BEGIN
        SELECT @ResolvedCustomerId = CustomerId
        FROM ftdh.Customers
        WHERE CustomerNo = @CustomerNo;
    END;

    IF @ResolvedCustomerId IS NULL
    BEGIN
        THROW 50012, 'Customer could not be resolved.', 1;
    END;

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
    FROM ftdh.FTDHCases fc
    INNER JOIN ftdh.Customers c ON c.CustomerId = fc.CustomerId
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fc.TransactionId
    LEFT JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
    LEFT JOIN ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
    WHERE fc.CustomerId = @ResolvedCustomerId
    ORDER BY fc.CreatedAt DESC, lr.LienRequestId DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_GetTransactionsByDeviceFingerprint
    @DeviceFingerprint NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;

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
    FROM ftdh.Devices d
    INNER JOIN ftdh.UserDeviceSessions s ON s.DeviceId = d.DeviceId
    INNER JOIN
    (
        SELECT DeviceId, COUNT(DISTINCT CustomerId) AS DistinctCustomersOnDevice
        FROM ftdh.UserDeviceSessions
        GROUP BY DeviceId
    ) dc ON dc.DeviceId = d.DeviceId
    INNER JOIN ftdh.Customers c ON c.CustomerId = s.CustomerId
    LEFT JOIN ftdh.Transactions t ON t.SessionId = s.SessionId
    LEFT JOIN ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
    LEFT JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
    WHERE d.DeviceFingerprint = @DeviceFingerprint
    ORDER BY s.LoginAt DESC, t.TransactionAt DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_GetUserInvestigationSummary
    @CustomerId INT = NULL,
    @CustomerNo NVARCHAR(30) = NULL,
    @SearchText NVARCHAR(160) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ResolvedCustomerId INT = @CustomerId;

    IF @ResolvedCustomerId IS NULL AND @CustomerNo IS NOT NULL
    BEGIN
        SELECT @ResolvedCustomerId = CustomerId
        FROM ftdh.Customers
        WHERE CustomerNo = @CustomerNo;
    END;

    IF @ResolvedCustomerId IS NULL AND @SearchText IS NOT NULL
    BEGIN
        SELECT TOP (1) @ResolvedCustomerId = CustomerId
        FROM ftdh.Customers
        WHERE CustomerNo = @SearchText
           OR FullName LIKE CONCAT('%', @SearchText, '%')
           OR PhoneMasked = @SearchText
        ORDER BY
            CASE WHEN CustomerNo = @SearchText THEN 0 ELSE 1 END,
            CustomerId;
    END;

    IF @ResolvedCustomerId IS NULL
    BEGIN
        THROW 50013, 'Customer could not be resolved for investigation summary.', 1;
    END;

    SELECT c.CustomerId, c.CustomerNo, c.FullName, c.CnicHash, c.PhoneMasked, c.EmailMasked,
           c.KycRiskLevel, c.HomeCity, c.HomeCountry, c.CustomerStatus, c.DormantSince,
           c.LastLoginAt, c.NormalLoginStartHour, c.NormalLoginEndHour
    FROM ftdh.Customers c
    WHERE c.CustomerId = @ResolvedCustomerId;

    SELECT a.AccountId, b.BankName, b.BankCode, br.BranchCode, br.BranchName,
           br.City AS BranchCity, br.RoutingCode, a.AccountNoMasked, a.Iban, a.AccountType,
           a.AccountStatus, a.Balance, a.AvailableBalance, a.IsDormant, a.LastActivityAt
    FROM ftdh.Accounts a
    INNER JOIN ftdh.Banks b ON b.BankId = a.BankId
    LEFT JOIN ftdh.Branches br ON br.BranchId = a.BranchId
    WHERE a.CustomerId = @ResolvedCustomerId
    ORDER BY a.AccountId;

    SELECT COUNT(*) AS TotalIBFT,
           SUM(CASE WHEN t.Direction = 'Outgoing' THEN 1 ELSE 0 END) AS TotalOutgoingIBFT,
           SUM(CASE WHEN fa.AlertId IS NOT NULL THEN 1 ELSE 0 END) AS SuspiciousIBFT,
           SUM(CASE WHEN fc.CaseId IS NOT NULL THEN t.Amount ELSE 0 END) AS TotalDisputedAmount,
           SUM(COALESCE(lr.LienAmount, 0)) AS TotalLienAmount,
           SUM(COALESCE(rr.RecoveredAmount, 0)) AS TotalRecoveredAmount,
           SUM(COALESCE(rr.RefundedAmount, 0)) AS TotalRefundedAmount,
           SUM(CASE WHEN lr.LienStatus IN ('FailedFundsWithdrawn', 'PartialLienPlaced', 'RejectedAccountClosedOrFrozen') THEN t.Amount - COALESCE(lr.LienAmount, 0) ELSE 0 END) AS RemainingExposure
    FROM ftdh.Transactions t
    LEFT JOIN ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
    LEFT JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
    LEFT JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
    LEFT JOIN ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
    WHERE t.TransactionType = 'IBFT'
      AND
      (
          t.OriginatorCustomerId = @ResolvedCustomerId
          OR EXISTS
          (
              SELECT 1
              FROM ftdh.Accounts userAccount
              WHERE userAccount.CustomerId = @ResolvedCustomerId
                AND userAccount.Iban = t.BeneficiaryIban
          )
      );

    SELECT TOP (100)
           t.TransactionRef, t.TransactionAt, t.Amount, t.Status, t.Channel,
           t.TransactionMedium, t.InstrumentType, t.EntryMode, t.TerminalId, t.Stan, t.Rrn, t.SwitchName,
           obr.BranchName AS OriginatorBranchName, obr.City AS OriginatorBranchCity,
           t.BeneficiaryName, bb.BankName AS BeneficiaryBank,
           bbr.BranchName AS BeneficiaryBranchName, bbr.City AS BeneficiaryBranchCity,
           t.ScenarioCode,
           fa.AlertNo, fa.RiskScore, fa.Severity, fa.RuleSummary,
           fc.CaseNo, fc.CaseStatus, fc.CurrentFtdhStatus,
           lr.LienStatus, lr.LienAmount, rr.RecoveryStatus, rr.RefundedAmount
    FROM ftdh.Transactions t
    INNER JOIN ftdh.Banks bb ON bb.BankId = t.BeneficiaryBankId
    LEFT JOIN ftdh.Branches obr ON obr.BranchId = t.OriginatorBranchId
    LEFT JOIN ftdh.Branches bbr ON bbr.BranchId = t.BeneficiaryBranchId
    LEFT JOIN ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
    LEFT JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
    LEFT JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
    LEFT JOIN ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
    WHERE t.TransactionType = 'IBFT'
      AND
      (
          t.OriginatorCustomerId = @ResolvedCustomerId
          OR EXISTS
          (
              SELECT 1
              FROM ftdh.Accounts userAccount
              WHERE userAccount.CustomerId = @ResolvedCustomerId
                AND userAccount.Iban = t.BeneficiaryIban
          )
      )
    ORDER BY t.TransactionAt DESC;

    SELECT fa.AlertNo, fa.RiskScore, fa.Severity, fa.AlertStatus, fa.RuleSummary,
           fa.RecommendedAction, fa.DetectedAt, t.TransactionRef, t.Amount, t.TransactionAt
    FROM ftdh.FraudAlerts fa
    INNER JOIN ftdh.Transactions t ON t.TransactionId = fa.TransactionId
    WHERE fa.CustomerId = @ResolvedCustomerId
    ORDER BY fa.RiskScore DESC, fa.DetectedAt DESC;

    SELECT fc.CaseNo, fc.CaseStatus, fc.Priority, fc.ExternalFtdhDisputeId,
           fc.FtdhLoggedAt, fc.CurrentFtdhStatus, fc.SlaDueAt,
           cmp.ComplaintNo, cmp.ReceivedAt, cmp.AcknowledgedAt, cmp.AcknowledgementDueAt,
           CASE WHEN cmp.AcknowledgedAt IS NOT NULL AND cmp.AcknowledgedAt <= cmp.AcknowledgementDueAt THEN CONVERT(BIT, 1) ELSE CONVERT(BIT, 0) END AS AcknowledgedWithin48Hours,
           lr.LienStatus, lr.RequestedAmount, lr.LienAmount, lr.FailureReason,
           rr.RecoveryStatus, rr.RecoveredAmount, rr.RefundedAmount
    FROM ftdh.FTDHCases fc
    LEFT JOIN ftdh.Complaints cmp ON cmp.ComplaintId = fc.ComplaintId
    LEFT JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
    LEFT JOIN ftdh.RecoveryRefunds rr ON rr.CaseId = fc.CaseId
    WHERE fc.CustomerId = @ResolvedCustomerId
    ORDER BY fc.CreatedAt DESC;

    SELECT d.DeviceFingerprint, d.DeviceType, d.OperatingSystem, d.AppVersion, d.TrustLevel,
           s.LoginAt, s.IpAddress, s.GeoCity, s.GeoCountry, s.IsVpn, s.LoginResult,
           s.LoginRiskScore, s.FailureReason
    FROM ftdh.UserDeviceSessions s
    INNER JOIN ftdh.Devices d ON d.DeviceId = s.DeviceId
    WHERE s.CustomerId = @ResolvedCustomerId
    ORDER BY s.LoginAt DESC;

    SELECT oe.EventAt, oe.OtpChannel, oe.AttemptNo, oe.Status, oe.FailureReason,
           oe.IpAddress, t.TransactionRef
    FROM ftdh.OtpEvents oe
    LEFT JOIN ftdh.Transactions t ON t.TransactionId = oe.TransactionId
    WHERE oe.CustomerId = @ResolvedCustomerId
    ORDER BY oe.EventAt DESC;

    SELECT se.EventType, se.EventAt, se.Channel, se.Details, se.RiskImpactScore
    FROM ftdh.CustomerSecurityEvents se
    WHERE se.CustomerId = @ResolvedCustomerId
    ORDER BY se.EventAt DESC;

    SELECT ce.EscalationType, ce.EscalationReason, ce.EscalationAt,
           ce.EscalationStatus, ce.Owner, fc.CaseNo
    FROM ftdh.ComplianceEscalations ce
    LEFT JOIN ftdh.FTDHCases fc ON fc.CaseId = ce.CaseId
    WHERE ce.CustomerId = @ResolvedCustomerId
    ORDER BY ce.EscalationAt DESC;

    SELECT al.EntityType, al.EntityId, al.ActionName, al.ActorType, al.ActorName,
           al.ActionAt, al.Details
    FROM ftdh.AuditLog al
    WHERE EXISTS
    (
        SELECT 1
        FROM ftdh.FTDHCases fc
        WHERE fc.CustomerId = @ResolvedCustomerId
          AND al.EntityType IN ('FTDHCase', 'LienRequest', 'FraudAlert')
          AND al.EntityId IN (fc.CaseId, fc.AlertId)
    )
    ORDER BY al.ActionAt DESC;
END;
GO

CREATE OR ALTER PROCEDURE ftdh.usp_CheckSlaEscalations
    @AsOf DATETIME2(0) = NULL,
    @SlaAgentName NVARCHAR(120) = N'SLAComplianceAgent'
AS
BEGIN
    SET NOCOUNT ON;

    SET @AsOf = COALESCE(@AsOf, SYSUTCDATETIME());

    INSERT INTO ftdh.SlaEvents (CaseId, ComplaintId, SlaType, DueAt, CompletedAt, Status)
    SELECT fc.CaseId,
           c.ComplaintId,
           'ComplaintAcknowledgement48h',
           c.AcknowledgementDueAt,
           c.AcknowledgedAt,
           CASE
               WHEN c.AcknowledgedAt IS NOT NULL THEN 'Completed'
               WHEN c.AcknowledgementDueAt < @AsOf THEN 'Breached'
               WHEN DATEADD(HOUR, -6, c.AcknowledgementDueAt) <= @AsOf THEN 'DueSoon'
               ELSE 'OnTrack'
           END
    FROM ftdh.Complaints c
    LEFT JOIN ftdh.FTDHCases fc ON fc.ComplaintId = c.ComplaintId
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM ftdh.SlaEvents s
        WHERE s.ComplaintId = c.ComplaintId
          AND s.SlaType = 'ComplaintAcknowledgement48h'
    );

    UPDATE s
    SET CompletedAt = c.AcknowledgedAt,
        Status =
        CASE
            WHEN c.AcknowledgedAt IS NOT NULL THEN 'Completed'
            WHEN s.DueAt < @AsOf THEN 'Breached'
            WHEN DATEADD(HOUR, -6, s.DueAt) <= @AsOf THEN 'DueSoon'
            ELSE 'OnTrack'
        END,
        EscalatedAt =
        CASE
            WHEN c.AcknowledgedAt IS NULL AND s.DueAt < @AsOf AND s.EscalatedAt IS NULL THEN @AsOf
            ELSE s.EscalatedAt
        END
    FROM ftdh.SlaEvents s
    INNER JOIN ftdh.Complaints c ON c.ComplaintId = s.ComplaintId
    WHERE s.SlaType = 'ComplaintAcknowledgement48h';

    INSERT INTO ftdh.ComplianceEscalations
    (
        CaseId, CustomerId, TransactionId, EscalationType, EscalationReason,
        EscalationAt, EscalationStatus, Owner
    )
    SELECT s.CaseId,
           c.CustomerId,
           c.TransactionId,
           CASE WHEN s.Status = 'Breached' THEN 'SLA' ELSE 'Supervisor' END,
           CASE
               WHEN s.Status = 'Breached' THEN CONCAT('Complaint acknowledgement SLA breached for ', c.ComplaintNo, '.')
               ELSE CONCAT('Complaint acknowledgement due soon for ', c.ComplaintNo, '.')
           END,
           @AsOf,
           'Open',
           CASE WHEN s.Status = 'Breached' THEN 'ComplianceDesk' ELSE 'SupervisorQueue' END
    FROM ftdh.SlaEvents s
    INNER JOIN ftdh.Complaints c ON c.ComplaintId = s.ComplaintId
    WHERE s.SlaType = 'ComplaintAcknowledgement48h'
      AND s.Status IN ('DueSoon', 'Breached')
      AND NOT EXISTS
      (
          SELECT 1
          FROM ftdh.ComplianceEscalations ce
          WHERE ce.CustomerId = c.CustomerId
            AND ce.TransactionId = c.TransactionId
            AND ce.EscalationType = CASE WHEN s.Status = 'Breached' THEN 'SLA' ELSE 'Supervisor' END
      );

    INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details)
    SELECT 'SLAEvent', s.SlaEventId, 'CheckSlaEscalation', 'Agent', @SlaAgentName,
           CONCAT(s.SlaType, ' is ', s.Status, ', due at ', CONVERT(VARCHAR(30), s.DueAt, 126))
    FROM ftdh.SlaEvents s
    WHERE s.Status IN ('DueSoon', 'Breached')
      AND s.DueAt <= DATEADD(HOUR, 6, @AsOf);

    SELECT s.SlaEventId, s.SlaType, s.DueAt, s.CompletedAt, s.Status, s.EscalatedAt,
           c.ComplaintNo, cust.CustomerNo, cust.FullName, fc.CaseNo
    FROM ftdh.SlaEvents s
    LEFT JOIN ftdh.Complaints c ON c.ComplaintId = s.ComplaintId
    LEFT JOIN ftdh.Customers cust ON cust.CustomerId = c.CustomerId
    LEFT JOIN ftdh.FTDHCases fc ON fc.CaseId = s.CaseId
    WHERE s.Status IN ('DueSoon', 'Breached', 'Completed')
    ORDER BY s.Status, s.DueAt;
END;
GO
