/*
FTDH POC showcase data.

Run after 05_enhance_realistic_poc_data.sql. This script is idempotent and
creates one presentation-friendly customer with readable normal history,
multiple fraud states, downstream fund trails, and live dashboard actions.
*/

USE FTDH_Demo;
GO

SET NOCOUNT ON;
GO

DECLARE @CustomerNo NVARCHAR(30) = N'USR-2001';
DECLARE @CustomerId INT;
DECLARE @AccountId INT;

DECLARE @HblBankId INT = (SELECT BankId FROM ftdh.Banks WHERE BankCode = N'MBALPHA');
DECLARE @UblBankId INT = (SELECT BankId FROM ftdh.Banks WHERE BankCode = N'MBBETA');
DECLARE @MeezanBankId INT = (SELECT BankId FROM ftdh.Banks WHERE BankCode = N'MCGAMMA');
DECLARE @AlfalahBankId INT = (SELECT BankId FROM ftdh.Banks WHERE BankCode = N'MDDELTA');
DECLARE @EasyPaisaBankId INT = (SELECT BankId FROM ftdh.Banks WHERE BankCode = N'MEEPSLN');
DECLARE @JazzCashBankId INT = (SELECT BankId FROM ftdh.Banks WHERE BankCode = N'MWALLET');
DECLARE @FrozenBankId INT = (SELECT BankId FROM ftdh.Banks WHERE BankCode = N'BENFROZ');

DECLARE @HblLhrBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'HBL-LHR-001');
DECLARE @HblPewBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'HBL-PEW-022');
DECLARE @UblKhiBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'UBL-KHI-010');
DECLARE @UblLhrBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'UBL-LHR-035');
DECLARE @MeezanIsbBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'MEE-ISB-007');
DECLARE @AlfalahKhiBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'BAF-KHI-021');
DECLARE @AlfalahIsbBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'BAF-ISB-004');
DECLARE @EasyPaisaKhiBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'EPM-KHI-003');
DECLARE @JazzCashKhiBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'JAZ-KHI-001');
DECLARE @JazzCashQtaBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'JAZ-QTA-002');
DECLARE @FrozenBranchId INT = (SELECT BranchId FROM ftdh.Branches WHERE BranchCode = N'FRZ-KHI-099');

IF @HblBankId IS NULL OR @HblLhrBranchId IS NULL OR @AlfalahKhiBranchId IS NULL OR @JazzCashQtaBranchId IS NULL
BEGIN
    THROW 51000, 'Run 05_enhance_realistic_poc_data.sql before 06_poc_showcase_data.sql.', 1;
END;

SELECT @CustomerId = CustomerId
FROM ftdh.Customers
WHERE CustomerNo = @CustomerNo;

IF @CustomerId IS NULL
BEGIN
    INSERT INTO ftdh.Customers
    (
        CustomerNo,
        FullName,
        CnicHash,
        PhoneMasked,
        EmailMasked,
        KycRiskLevel,
        HomeCity,
        HomeCountry,
        CustomerStatus,
        DormantSince,
        LastLoginAt,
        NormalLoginStartHour,
        NormalLoginEndHour
    )
    VALUES
    (
        @CustomerNo,
        N'Hamza Kamran Siddiqui',
        N'DEMO-HASH-USR-2001',
        N'+92-300-***2001',
        N'hamza.kamran@demo.local',
        'High',
        N'Lahore',
        N'Pakistan',
        'Active',
        NULL,
        '2026-05-18T22:45:00',
        8,
        22
    );

    SET @CustomerId = SCOPE_IDENTITY();
END
ELSE
BEGIN
    UPDATE ftdh.Customers
    SET FullName = N'Hamza Kamran Siddiqui',
        PhoneMasked = N'+92-300-***2001',
        EmailMasked = N'hamza.kamran@demo.local',
        KycRiskLevel = 'High',
        HomeCity = N'Lahore',
        CustomerStatus = 'Active',
        DormantSince = NULL,
        LastLoginAt = '2026-05-18T22:45:00',
        NormalLoginStartHour = 8,
        NormalLoginEndHour = 22,
        UpdatedAt = SYSUTCDATETIME()
    WHERE CustomerId = @CustomerId;
END;

SELECT @AccountId = AccountId
FROM ftdh.Accounts
WHERE Iban = N'PK36SHOW00000000002001';

IF @AccountId IS NULL
BEGIN
    INSERT INTO ftdh.Accounts
    (
        CustomerId,
        BankId,
        BranchId,
        AccountNoMasked,
        Iban,
        AccountType,
        AccountStatus,
        OpenedAt,
        Balance,
        AvailableBalance,
        LastActivityAt,
        IsDormant
    )
    VALUES
    (
        @CustomerId,
        @HblBankId,
        @HblLhrBranchId,
        N'****2001',
        N'PK36SHOW00000000002001',
        'Current',
        'Active',
        '2021-02-12T09:00:00',
        820000,
        815500,
        '2026-05-18T22:45:00',
        0
    );

    SET @AccountId = SCOPE_IDENTITY();
END
ELSE
BEGIN
    UPDATE ftdh.Accounts
    SET CustomerId = @CustomerId,
        BankId = @HblBankId,
        BranchId = @HblLhrBranchId,
        AccountNoMasked = N'****2001',
        AccountType = 'Current',
        AccountStatus = 'Active',
        Balance = 820000,
        AvailableBalance = 815500,
        LastActivityAt = '2026-05-18T22:45:00',
        IsDormant = 0
    WHERE AccountId = @AccountId;
END;

DECLARE @OldTx TABLE
(
    TransactionId BIGINT PRIMARY KEY,
    AlertId BIGINT NULL,
    CaseId BIGINT NULL,
    ComplaintId BIGINT NULL
);

INSERT INTO @OldTx (TransactionId, AlertId, CaseId, ComplaintId)
SELECT t.TransactionId,
       fa.AlertId,
       fc.CaseId,
       fc.ComplaintId
FROM ftdh.Transactions t
LEFT JOIN ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
LEFT JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
WHERE t.TransactionRef LIKE N'TXN-SHOW-%';

DELETE al
FROM ftdh.AuditLog al
WHERE al.Details LIKE N'%TXN-SHOW-%'
   OR EXISTS (SELECT 1 FROM @OldTx old WHERE al.EntityType = 'FTDHCase' AND al.EntityId = old.CaseId)
   OR EXISTS (SELECT 1 FROM @OldTx old WHERE al.EntityType = 'FraudAlert' AND al.EntityId = old.AlertId);

DELETE se
FROM ftdh.SlaEvents se
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = se.CaseId OR old.ComplaintId = se.ComplaintId);

DELETE ce
FROM ftdh.ComplianceEscalations ce
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = ce.CaseId OR old.TransactionId = ce.TransactionId)
   OR ce.CustomerId = @CustomerId;

DELETE rr
FROM ftdh.RecoveryRefunds rr
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = rr.CaseId);

DELETE fte
FROM ftdh.FundTrailEvents fte
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.TransactionId = fte.SourceTransactionId);

DELETE lr
FROM ftdh.LienRequests lr
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = lr.CaseId);

DELETE api
FROM ftdh.FTDHApiCalls api
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = api.CaseId);

DELETE mc
FROM ftdh.MakerCheckerApprovals mc
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = mc.CaseId);

DELETE ei
FROM ftdh.EvidenceItems ei
INNER JOIN ftdh.EvidenceBundles eb ON eb.EvidenceBundleId = ei.EvidenceBundleId
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = eb.CaseId);

DELETE eb
FROM ftdh.EvidenceBundles eb
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = eb.CaseId);

DELETE fc
FROM ftdh.FTDHCases fc
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.CaseId = fc.CaseId);

DELETE cmp
FROM ftdh.Complaints cmp
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.ComplaintId = cmp.ComplaintId);

DELETE ev
FROM ftdh.EftValidationResults ev
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.TransactionId = ev.TransactionId);

DELETE far
FROM ftdh.FraudAlertReasons far
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.AlertId = far.AlertId);

DELETE fa
FROM ftdh.FraudAlerts fa
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.AlertId = fa.AlertId);

DELETE oe
FROM ftdh.OtpEvents oe
WHERE oe.CustomerId = @CustomerId
  AND (oe.TransactionId IN (SELECT TransactionId FROM @OldTx) OR oe.EventAt >= '2026-05-18T20:00:00');

DELETE t
FROM ftdh.Transactions t
WHERE EXISTS (SELECT 1 FROM @OldTx old WHERE old.TransactionId = t.TransactionId);

DELETE s
FROM ftdh.UserDeviceSessions s
WHERE s.CustomerId = @CustomerId
  AND s.LoginAt >= '2026-05-18T00:00:00';

DELETE sec
FROM ftdh.CustomerSecurityEvents sec
WHERE sec.CustomerId = @CustomerId
  AND sec.EventAt >= '2026-05-18T00:00:00';

DELETE b
FROM ftdh.Beneficiaries b
WHERE b.CustomerId = @CustomerId
  AND b.BeneficiaryIban LIKE N'PK36SHOWBEN%';

DECLARE @KnownDeviceId INT;
DECLARE @RiskDeviceId INT;
DECLARE @KnownSessionId BIGINT;
DECLARE @RiskSessionId BIGINT;

IF NOT EXISTS (SELECT 1 FROM ftdh.Devices WHERE DeviceFingerprint = N'DEV-HAMZA-KNOWN-01')
BEGIN
    INSERT INTO ftdh.Devices (DeviceFingerprint, DeviceType, OperatingSystem, AppVersion, IsEmulator, TrustLevel, FirstSeenAt)
    VALUES (N'DEV-HAMZA-KNOWN-01', N'iPhone 14', N'iOS 17.5', N'8.9.1', 0, 'Known', '2025-11-11T10:10:00');
END;

IF NOT EXISTS (SELECT 1 FROM ftdh.Devices WHERE DeviceFingerprint = N'DEV-SHOWCASE-REMOTE-01')
BEGIN
    INSERT INTO ftdh.Devices (DeviceFingerprint, DeviceType, OperatingSystem, AppVersion, IsEmulator, TrustLevel, FirstSeenAt)
    VALUES (N'DEV-SHOWCASE-REMOTE-01', N'Android emulator', N'Android 14', N'9.0.0', 1, 'Suspicious', '2026-05-18T21:48:00');
END;

SELECT @KnownDeviceId = DeviceId FROM ftdh.Devices WHERE DeviceFingerprint = N'DEV-HAMZA-KNOWN-01';
SELECT @RiskDeviceId = DeviceId FROM ftdh.Devices WHERE DeviceFingerprint = N'DEV-SHOWCASE-REMOTE-01';

INSERT INTO ftdh.UserDeviceSessions (CustomerId, DeviceId, LoginAt, IpAddress, GeoCity, GeoCountry, IsVpn, LoginResult, LoginRiskScore, FailureReason)
VALUES
(@CustomerId, @KnownDeviceId, '2026-05-18T09:05:00', '39.50.44.11', N'Lahore', N'Pakistan', 0, 'Success', 8, NULL),
(@CustomerId, @RiskDeviceId, '2026-05-18T21:54:00', '185.220.101.47', N'Dubai', N'United Arab Emirates', 1, 'Success', 94, NULL);

SELECT @KnownSessionId = SessionId
FROM ftdh.UserDeviceSessions
WHERE CustomerId = @CustomerId AND DeviceId = @KnownDeviceId AND LoginAt = '2026-05-18T09:05:00';

SELECT @RiskSessionId = SessionId
FROM ftdh.UserDeviceSessions
WHERE CustomerId = @CustomerId AND DeviceId = @RiskDeviceId AND LoginAt = '2026-05-18T21:54:00';

INSERT INTO ftdh.CustomerSecurityEvents (CustomerId, EventType, EventAt, Channel, Details, RiskImpactScore)
VALUES
(@CustomerId, 'PasswordReset', '2026-05-18T21:43:00', 'MobileApp', N'Password reset completed from a new Android emulator before the fraud window.', 35),
(@CustomerId, 'DeviceChange', '2026-05-18T21:51:00', 'MobileApp', N'New suspicious device DEV-SHOWCASE-REMOTE-01 bound to the customer profile.', 45),
(@CustomerId, 'BeneficiaryAdded', '2026-05-18T22:04:00', 'MobileApp', N'Four new beneficiaries added within 10 minutes, including wallet cashout and restricted-bank accounts.', 55),
(@CustomerId, 'ProfileUpdate', '2026-05-18T22:08:00', 'InternetBanking', N'Email notification preference changed immediately before high-value IBFT attempts.', 25);

INSERT INTO ftdh.Beneficiaries
(
    CustomerId,
    BeneficiaryName,
    BeneficiaryBankId,
    BeneficiaryBranchId,
    BeneficiaryAccountNoMasked,
    BeneficiaryIban,
    AddedAt,
    IsNewForCustomer,
    BeneficiaryStatus,
    RelationshipLabel
)
VALUES
(@CustomerId, N'Ali Grocery Store', @AlfalahBankId, @AlfalahIsbBranchId, N'****6101', N'PK36SHOWBEN00000000006101', '2025-12-12T12:00:00', 0, 'Active', N'Grocery'),
(@CustomerId, N'Karachi Rent Services', @UblBankId, @UblKhiBranchId, N'****6102', N'PK36SHOWBEN00000000006102', '2025-10-01T10:00:00', 0, 'Active', N'Rent'),
(@CustomerId, N'Family Support Account', @MeezanBankId, @MeezanIsbBranchId, N'****6103', N'PK36SHOWBEN00000000006103', '2024-04-08T10:00:00', 0, 'Active', N'Family'),
(@CustomerId, N'Beacon School Fee', @UblBankId, @UblLhrBranchId, N'****6104', N'PK36SHOWBEN00000000006104', '2023-09-01T10:00:00', 0, 'Active', N'Education'),
(@CustomerId, N'RideShare Merchant Settlement', @EasyPaisaBankId, @EasyPaisaKhiBranchId, N'****6105', N'PK36SHOWBEN00000000006105', '2026-01-10T10:00:00', 0, 'Active', N'Merchant'),
(@CustomerId, N'Muneeb Electronics Clearing', @AlfalahBankId, @AlfalahKhiBranchId, N'****7201', N'PK36SHOWBEN00000000007201', '2026-05-18T22:04:00', 1, 'Active', N'New beneficiary'),
(@CustomerId, N'Kashif Mule Pool', @AlfalahBankId, @AlfalahKhiBranchId, N'****7202', N'PK36SHOWBEN00000000007202', '2026-05-18T22:05:00', 1, 'Active', N'New beneficiary'),
(@CustomerId, N'Adeel Wallet Cashout', @JazzCashBankId, @JazzCashQtaBranchId, N'****7203', N'PK36SHOWBEN00000000007203', '2026-05-18T22:06:00', 1, 'Active', N'Wallet cashout'),
(@CustomerId, N'Restricted Beneficiary Account', @FrozenBankId, @FrozenBranchId, N'****7204', N'PK36SHOWBEN00000000007204', '2026-05-18T22:07:00', 1, 'Frozen', N'Frozen/closed');

DECLARE @BenGrocery INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000006101');
DECLARE @BenRent INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000006102');
DECLARE @BenFamily INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000006103');
DECLARE @BenSchool INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000006104');
DECLARE @BenMerchant INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000006105');
DECLARE @BenOpen INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000007201');
DECLARE @BenTrail INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000007202');
DECLARE @BenWallet INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000007203');
DECLARE @BenFrozen INT = (SELECT BeneficiaryId FROM ftdh.Beneficiaries WHERE CustomerId = @CustomerId AND BeneficiaryIban = N'PK36SHOWBEN00000000007204');

INSERT INTO ftdh.Transactions
(
    TransactionRef,
    TransactionType,
    Direction,
    Channel,
    OriginatorCustomerId,
    OriginatorAccountId,
    OriginatorBankId,
    OriginatorBranchId,
    BeneficiaryId,
    BeneficiaryName,
    BeneficiaryAccountNoMasked,
    BeneficiaryIban,
    BeneficiaryBankId,
    BeneficiaryBranchId,
    Amount,
    Currency,
    TransactionAt,
    Status,
    ResponseCode,
    Narration,
    TransactionMedium,
    InstrumentType,
    EntryMode,
    TerminalId,
    Stan,
    Rrn,
    SwitchName,
    DeviceId,
    SessionId,
    IsNewBeneficiary,
    IsLateNight,
    IsHighValue,
    IsAfterOtpFailures,
    IsDormantAccountActivity,
    IsUnusualGeo,
    IsStructuredTransfer,
    IsSameDeviceNetwork,
    ScenarioCode
)
VALUES
(N'TXN-SHOW-HIST-MOB-01', 'IBFT', 'Outgoing', 'MobileApp', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenGrocery, N'Ali Grocery Store', N'****6101', N'PK36SHOWBEN00000000006101', @AlfalahBankId, @AlfalahIsbBranchId, 8250, 'PKR', '2026-05-18T09:12:00', 'Success', '00', N'Routine grocery payment', N'Mobile Banking App', N'1LINK IBFT', N'Customer app login + OTP', N'MOB-HAMZA-KNOWN', N'910001', N'260518910001', N'1LINK', @KnownDeviceId, @KnownSessionId, 0, 0, 0, 0, 0, 0, 0, 0, N'NORMAL_HISTORY'),
(N'TXN-SHOW-HIST-WEB-01', 'IBFT', 'Outgoing', 'InternetBanking', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenRent, N'Karachi Rent Services', N'****6102', N'PK36SHOWBEN00000000006102', @UblBankId, @UblKhiBranchId, 34000, 'PKR', '2026-05-18T10:08:00', 'Success', '00', N'Monthly rent transfer', N'Internet Banking Portal', N'1LINK IBFT', N'Web login + OTP', N'WEB-HBL-LHR-01', N'910002', N'260518910002', N'1LINK', @KnownDeviceId, @KnownSessionId, 0, 0, 0, 0, 0, 0, 0, 0, N'NORMAL_HISTORY'),
(N'TXN-SHOW-HIST-ATM-01', 'IBFT', 'Outgoing', 'ATM', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenFamily, N'Family Support Account', N'****6103', N'PK36SHOWBEN00000000006103', @MeezanBankId, @MeezanIsbBranchId, 16000, 'PKR', '2026-05-18T12:18:00', 'Success', '00', N'Family support transfer', N'ATM self-service transfer', N'1LINK ATM transfer', N'Card + PIN', N'ATM-HBL-LHR-114', N'910003', N'260518910003', N'1LINK', @KnownDeviceId, @KnownSessionId, 0, 0, 0, 0, 0, 0, 0, 0, N'NORMAL_HISTORY'),
(N'TXN-SHOW-HIST-CHQ-01', 'Cheque', 'Outgoing', 'Cheque', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenSchool, N'Beacon School Fee', N'****6104', N'PK36SHOWBEN00000000006104', @UblBankId, @UblLhrBranchId, 78000, 'PKR', '2026-05-18T14:10:00', 'Success', '00', N'School fee cheque clearing', N'Paper cheque clearing', N'Cheque clearing', N'Teller-entered cheque MICR', N'CHQ-HBL-LHR-221', N'910004', N'260518910004', N'NIFT/1LINK', NULL, NULL, 0, 0, 1, 0, 0, 0, 0, 0, N'NORMAL_HISTORY'),
(N'TXN-SHOW-HIST-API-01', 'IBFT', 'Outgoing', 'API', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenMerchant, N'RideShare Merchant Settlement', N'****6105', N'PK36SHOWBEN00000000006105', @EasyPaisaBankId, @EasyPaisaKhiBranchId, 11500, 'PKR', '2026-05-18T16:25:00', 'Success', '00', N'Merchant API payment', N'Merchant API channel', N'1LINK IBFT API', N'OAuth merchant token + OTP', N'API-HBL-MERCH-07', N'910005', N'260518910005', N'1LINK', @KnownDeviceId, @KnownSessionId, 0, 0, 0, 0, 0, 0, 0, 0, N'NORMAL_HISTORY'),
(N'TXN-SHOW-HIST-BRN-01', 'IBFT', 'Outgoing', 'Branch', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenFamily, N'Family Support Account', N'****6103', N'PK36SHOWBEN00000000006103', @MeezanBankId, @MeezanIsbBranchId, 42000, 'PKR', '2026-05-18T17:05:00', 'Success', '00', N'Teller-assisted family transfer', N'Branch counter / teller-assisted', N'1LINK IBFT', N'Teller KYC + signed form', N'BRN-HBL-LHR-001', N'910006', N'260518910006', N'1LINK', NULL, NULL, 0, 0, 0, 0, 0, 0, 0, 0, N'NORMAL_HISTORY'),
(N'TXN-SHOW-OPEN-FTDH', 'IBFT', 'Outgoing', 'MobileApp', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenOpen, N'Muneeb Electronics Clearing', N'****7201', N'PK36SHOWBEN00000000007201', @AlfalahBankId, @AlfalahKhiBranchId, 185000, 'PKR', '2026-05-18T22:17:00', 'Success', '00', N'New beneficiary high-value IBFT after profile change', N'Mobile Banking App', N'1LINK IBFT', N'New device app login + OTP', N'MOB-REMOTE-01', N'910101', N'260518910101', N'1LINK', @RiskDeviceId, @RiskSessionId, 1, 1, 1, 0, 0, 1, 0, 0, N'SHOW_OPEN_FTDH'),
(N'TXN-SHOW-TRAIL-001', 'IBFT', 'Outgoing', 'InternetBanking', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenTrail, N'Kashif Mule Pool', N'****7202', N'PK36SHOWBEN00000000007202', @AlfalahBankId, @AlfalahKhiBranchId, 240000, 'PKR', '2026-05-18T22:26:00', 'Success', '00', N'Flagged transfer with downstream wallet movement', N'Internet Banking Portal', N'1LINK IBFT', N'Web login + OTP from VPN IP', N'WEB-REMOTE-01', N'910102', N'260518910102', N'1LINK', @RiskDeviceId, @RiskSessionId, 1, 1, 1, 0, 0, 1, 0, 0, N'SHOW_FUND_TRAIL'),
(N'TXN-SHOW-ATM-CASHOUT', 'IBFT', 'Outgoing', 'ATM', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenWallet, N'Adeel Wallet Cashout', N'****7203', N'PK36SHOWBEN00000000007203', @JazzCashBankId, @JazzCashQtaBranchId, 95000, 'PKR', '2026-05-18T23:08:00', 'Success', '00', N'Late-night ATM-initiated transfer followed by cash withdrawal', N'ATM self-service transfer', N'1LINK ATM transfer', N'Card + PIN at unfamiliar ATM', N'ATM-HBL-LHR-909', N'910103', N'260518910103', N'1LINK', @RiskDeviceId, @RiskSessionId, 1, 1, 1, 0, 0, 1, 0, 0, N'SHOW_ATM_CASHOUT'),
(N'TXN-SHOW-CLOSED-BENEF', 'IBFT', 'Outgoing', 'MobileApp', @CustomerId, @AccountId, @HblBankId, @HblLhrBranchId, @BenFrozen, N'Restricted Beneficiary Account', N'****7204', N'PK36SHOWBEN00000000007204', @FrozenBankId, @FrozenBranchId, 72000, 'PKR', '2026-05-18T23:21:00', 'Success', '00', N'IBFT to restricted beneficiary account later rejected by beneficiary bank', N'Mobile Banking App', N'1LINK IBFT', N'New device app login + OTP', N'MOB-REMOTE-01', N'910104', N'260518910104', N'1LINK', @RiskDeviceId, @RiskSessionId, 1, 1, 0, 0, 0, 1, 0, 0, N'SHOW_CLOSED_BENEFICIARY');

DECLARE @ShowAlerts TABLE
(
    TransactionRef NVARCHAR(50) NOT NULL,
    RiskScore INT NOT NULL,
    Severity VARCHAR(20) NOT NULL,
    RuleSummary NVARCHAR(500) NOT NULL,
    AlertStatus VARCHAR(30) NOT NULL,
    RecommendedAction NVARCHAR(300) NOT NULL,
    DetectedAt DATETIME2(0) NOT NULL,
    ScenarioCode NVARCHAR(40) NOT NULL
);

INSERT INTO @ShowAlerts
VALUES
(N'TXN-SHOW-OPEN-FTDH', 132, 'Critical', N'new device; VPN IP outside customer profile; new beneficiary; high-value IBFT after profile change; FTDH not yet filed', 'New', N'Generate FTDH dispute, request lien, and prepare evidence bundle.', '2026-05-18T22:18:00', N'SHOW_OPEN_FTDH'),
(N'TXN-SHOW-TRAIL-001', 128, 'Critical', N'new beneficiary; high-value IBFT; money moved onward to wallet after initial credit; downstream bank handoff pending', 'CaseCreated', N'Review flagged amount trail and log FTDH to downstream wallet bank.', '2026-05-18T22:27:00', N'SHOW_FUND_TRAIL'),
(N'TXN-SHOW-ATM-CASHOUT', 104, 'High', N'late-night ATM transfer; unfamiliar device/IP; full amount withdrawn before lien could be placed', 'CaseCreated', N'Escalate for legal review because funds were withdrawn.', '2026-05-18T23:10:00', N'SHOW_ATM_CASHOUT'),
(N'TXN-SHOW-CLOSED-BENEF', 92, 'High', N'new beneficiary; beneficiary bank account frozen/closed; lien rejected by destination bank', 'CaseCreated', N'Escalate to compliance and document beneficiary-bank rejection.', '2026-05-18T23:23:00', N'SHOW_CLOSED_BENEFICIARY');

INSERT INTO ftdh.FraudAlerts
(
    AlertNo,
    TransactionId,
    CustomerId,
    RuleSummary,
    RiskScore,
    Severity,
    AlertStatus,
    DetectedAt,
    AssignedTo,
    RecommendedAction,
    ScenarioCode
)
SELECT CONCAT(N'ALRT-', sa.TransactionRef),
       t.TransactionId,
       @CustomerId,
       sa.RuleSummary,
       sa.RiskScore,
       sa.Severity,
       sa.AlertStatus,
       sa.DetectedAt,
       N'Showcase Fraud Queue',
       sa.RecommendedAction,
       sa.ScenarioCode
FROM @ShowAlerts sa
INNER JOIN ftdh.Transactions t ON t.TransactionRef = sa.TransactionRef;

DECLARE @ValidationFields TABLE (FieldName NVARCHAR(80), Message NVARCHAR(300));

INSERT INTO @ValidationFields
VALUES
(N'Amount', N'Transaction amount valid.'),
(N'BeneficiaryAccountOrIBAN', N'Beneficiary account or IBAN present.'),
(N'BeneficiaryBank', N'Beneficiary bank present.'),
(N'BeneficiaryName', N'Beneficiary name present.'),
(N'Channel', N'Channel present.'),
(N'Currency', N'Currency is PKR.'),
(N'OriginatingBank', N'Originating bank present.'),
(N'OriginatorAccountOrIBAN', N'Originator account or IBAN present.'),
(N'OriginatorName', N'Originator customer name present.'),
(N'Status', N'Transaction status present.'),
(N'TransactionDateTime', N'Transaction date/time present.'),
(N'TransactionReference', N'Transaction reference present.');

INSERT INTO ftdh.EftValidationResults (TransactionId, FieldName, IsValid, ValidationMessage, ValidatedAt)
SELECT t.TransactionId,
       vf.FieldName,
       CONVERT(BIT, 1),
       vf.Message,
       DATEADD(MINUTE, 1, t.TransactionAt)
FROM ftdh.Transactions t
CROSS JOIN @ValidationFields vf
WHERE t.TransactionRef IN (SELECT TransactionRef FROM @ShowAlerts);

INSERT INTO ftdh.EftValidationResults (TransactionId, FieldName, IsValid, ValidationMessage, ValidatedAt)
SELECT t.TransactionId,
       N'BeneficiaryAccountStatus',
       CONVERT(BIT, 0),
       N'Beneficiary account is reported frozen/closed by destination bank; lien action requires compliance escalation.',
       '2026-05-18T23:24:00'
FROM ftdh.Transactions t
WHERE t.TransactionRef = N'TXN-SHOW-CLOSED-BENEF';

INSERT INTO ftdh.Complaints
(
    ComplaintNo,
    CustomerId,
    TransactionId,
    ReceivedAt,
    Channel,
    ComplaintSummary,
    AcknowledgedAt,
    AcknowledgementDueAt,
    Status
)
SELECT CONCAT(N'CMP-', t.TransactionRef),
       @CustomerId,
       t.TransactionId,
       DATEADD(MINUTE, 12, t.TransactionAt),
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN 'CallCenter'
           WHEN N'TXN-SHOW-CLOSED-BENEF' THEN 'AgentGenerated'
           ELSE 'MobileApp'
       END,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN N'Customer reported account takeover; funds moved onward after initial beneficiary credit.'
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN N'Customer denies late-night ATM transfer and reports SIM/device compromise.'
           ELSE N'Agent generated complaint after beneficiary bank reported account frozen/closed.'
       END,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN NULL
           ELSE DATEADD(MINUTE, 30, t.TransactionAt)
       END,
       DATEADD(HOUR, 48, DATEADD(MINUTE, 12, t.TransactionAt)),
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN 'Escalated'
           ELSE 'Acknowledged'
       END
FROM ftdh.Transactions t
WHERE t.TransactionRef IN (N'TXN-SHOW-TRAIL-001', N'TXN-SHOW-ATM-CASHOUT', N'TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.FTDHCases
(
    CaseNo,
    TransactionId,
    CustomerId,
    AlertId,
    ComplaintId,
    CaseType,
    CaseStatus,
    Priority,
    CreatedAt,
    UpdatedAt,
    ExternalFtdhDisputeId,
    FtdhLoggedAt,
    CurrentFtdhStatus,
    SlaDueAt
)
SELECT CONCAT(N'FTDH-', t.TransactionRef),
       t.TransactionId,
       @CustomerId,
       fa.AlertId,
       cmp.ComplaintId,
       'FraudulentIBFT',
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN 'AwaitingBeneficiaryBank'
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN 'Escalated'
           ELSE 'Escalated'
       END,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN 'Critical'
           ELSE 'High'
       END,
       DATEADD(MINUTE, 24, t.TransactionAt),
       DATEADD(MINUTE, 36, t.TransactionAt),
       CONCAT(N'MOCK-FTDH-', t.TransactionRef),
       DATEADD(MINUTE, 28, t.TransactionAt),
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN N'Primary FTDH logged; downstream wallet-bank FTDH pending.'
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN N'Funds withdrawn before lien; escalated for legal review.'
           ELSE N'Beneficiary account closed/frozen; compliance escalation required.'
       END,
       DATEADD(HOUR, 48, DATEADD(MINUTE, 24, t.TransactionAt))
FROM ftdh.Transactions t
INNER JOIN ftdh.FraudAlerts fa ON fa.TransactionId = t.TransactionId
INNER JOIN ftdh.Complaints cmp ON cmp.TransactionId = t.TransactionId
WHERE t.TransactionRef IN (N'TXN-SHOW-TRAIL-001', N'TXN-SHOW-ATM-CASHOUT', N'TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.MakerCheckerApprovals (CaseId, ApprovalRole, ApproverName, Decision, DecisionAt, Comments)
SELECT fc.CaseId,
       role.ApprovalRole,
       role.ApproverName,
       'Approved',
       DATEADD(MINUTE, role.OffsetMinutes, fc.CreatedAt),
       role.Comments
FROM ftdh.FTDHCases fc
CROSS APPLY
(
    VALUES
    ('Maker', N'Showcase Maker Officer', 4, N'Demo maker approval after evidence bundle review.'),
    ('Checker', N'Showcase Checker Officer', 9, N'Demo checker approval for mocked FTDH filing.')
) role(ApprovalRole, ApproverName, OffsetMinutes, Comments)
WHERE fc.CaseNo IN (N'FTDH-TXN-SHOW-TRAIL-001', N'FTDH-TXN-SHOW-ATM-CASHOUT', N'FTDH-TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.EvidenceBundles (CaseId, BundleNo, PreparedAt, PreparedByAgent, Summary, HashValue)
SELECT fc.CaseId,
       CONCAT(N'EVB-', fc.CaseNo),
       DATEADD(MINUTE, 3, fc.CreatedAt),
       N'ShowcaseEvidenceAgent',
       CONCAT(N'Evidence bundle for ', fc.CaseNo, N': transaction, device, OTP, beneficiary, branch, lien, and fund-trail context.'),
       CONVERT(NVARCHAR(128), HASHBYTES('SHA2_256', CONCAT(fc.CaseNo, N'-showcase-evidence')), 2)
FROM ftdh.FTDHCases fc
WHERE fc.CaseNo IN (N'FTDH-TXN-SHOW-TRAIL-001', N'FTDH-TXN-SHOW-ATM-CASHOUT', N'FTDH-TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.FTDHApiCalls (CaseId, Operation, RequestPayload, ResponsePayload, HttpStatus, ExternalReference, CalledAt, IsSuccess)
SELECT fc.CaseId,
       op.Operation,
       CONCAT(N'Showcase ', op.Operation, N' request for ', fc.CaseNo),
       CONCAT(N'Success: ', op.Operation, N' mocked response for ', fc.CaseNo),
       200,
       fc.ExternalFtdhDisputeId,
       DATEADD(MINUTE, op.OffsetMinutes, fc.CreatedAt),
       1
FROM ftdh.FTDHCases fc
CROSS APPLY
(
    VALUES
    ('FTDHLogDispute', 12),
    ('FTDHDisputeOnToList', 16)
) op(Operation, OffsetMinutes)
WHERE fc.CaseNo IN (N'FTDH-TXN-SHOW-TRAIL-001', N'FTDH-TXN-SHOW-ATM-CASHOUT', N'FTDH-TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.LienRequests
(
    CaseId,
    TransactionId,
    BeneficiaryBankId,
    BeneficiaryAccountNoMasked,
    RequestedAmount,
    LienAmount,
    LienStatus,
    RequestedAt,
    RespondedAt,
    FailureReason,
    FtdhExternalReference,
    IsActive
)
SELECT fc.CaseId,
       t.TransactionId,
       t.BeneficiaryBankId,
       t.BeneficiaryAccountNoMasked,
       t.Amount,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN 0
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN 0
           ELSE 0
       END,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN 'Pending'
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN 'FailedFundsWithdrawn'
           ELSE 'RejectedAccountClosedOrFrozen'
       END,
       DATEADD(MINUTE, 18, fc.CreatedAt),
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN NULL
           ELSE DATEADD(MINUTE, 55, fc.CreatedAt)
       END,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN N'Beneficiary bank reported funds were withdrawn through wallet cashout before lien.'
           WHEN N'TXN-SHOW-CLOSED-BENEF' THEN N'Beneficiary bank rejected lien because account is frozen/closed.'
           ELSE NULL
       END,
       fc.ExternalFtdhDisputeId,
       CASE t.TransactionRef WHEN N'TXN-SHOW-TRAIL-001' THEN 1 ELSE 0 END
FROM ftdh.FTDHCases fc
INNER JOIN ftdh.Transactions t ON t.TransactionId = fc.TransactionId
WHERE t.TransactionRef IN (N'TXN-SHOW-TRAIL-001', N'TXN-SHOW-ATM-CASHOUT', N'TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.RecoveryRefunds (CaseId, LienRequestId, RecoveryStatus, RecoveredAmount, RefundedAmount, RefundTransactionRef, RecoveredAt, RefundedAt, Notes)
SELECT fc.CaseId,
       lr.LienRequestId,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN 'Pending'
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN 'Failed'
           ELSE 'Escalated'
       END,
       0,
       0,
       NULL,
       NULL,
       NULL,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-TRAIL-001' THEN N'Awaiting beneficiary and downstream wallet bank responses.'
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN N'No funds recovered because the amount was cashed out before lien.'
           ELSE N'Compliance review needed due frozen/closed beneficiary account.'
       END
FROM ftdh.FTDHCases fc
INNER JOIN ftdh.Transactions t ON t.TransactionId = fc.TransactionId
INNER JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId
WHERE t.TransactionRef IN (N'TXN-SHOW-TRAIL-001', N'TXN-SHOW-ATM-CASHOUT', N'TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.ComplianceEscalations (CaseId, CustomerId, TransactionId, EscalationType, EscalationReason, EscalationAt, EscalationStatus, Owner)
SELECT fc.CaseId,
       @CustomerId,
       t.TransactionId,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN 'Legal'
           ELSE 'Compliance'
       END,
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN N'Funds withdrawn before lien; prepare legal preservation notice and wallet cashout evidence.'
           ELSE N'Beneficiary account rejected as frozen/closed; validate account status and regulatory reporting notes.'
       END,
       DATEADD(MINUTE, 75, fc.CreatedAt),
       'Open',
       CASE t.TransactionRef
           WHEN N'TXN-SHOW-ATM-CASHOUT' THEN N'Legal Review Desk'
           ELSE N'Compliance Supervisor'
       END
FROM ftdh.FTDHCases fc
INNER JOIN ftdh.Transactions t ON t.TransactionId = fc.TransactionId
WHERE t.TransactionRef IN (N'TXN-SHOW-ATM-CASHOUT', N'TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.SlaEvents (CaseId, ComplaintId, SlaType, DueAt, CompletedAt, Status, EscalatedAt)
SELECT fc.CaseId,
       fc.ComplaintId,
       'ComplaintAcknowledgement48h',
       cmp.AcknowledgementDueAt,
       cmp.AcknowledgedAt,
       CASE WHEN cmp.AcknowledgedAt IS NULL THEN 'Breached' ELSE 'Completed' END,
       CASE WHEN cmp.AcknowledgedAt IS NULL THEN DATEADD(HOUR, 49, cmp.ReceivedAt) ELSE NULL END
FROM ftdh.FTDHCases fc
INNER JOIN ftdh.Complaints cmp ON cmp.ComplaintId = fc.ComplaintId
WHERE fc.CaseNo IN (N'FTDH-TXN-SHOW-TRAIL-001', N'FTDH-TXN-SHOW-ATM-CASHOUT', N'FTDH-TXN-SHOW-CLOSED-BENEF');

DECLARE @TrailCaseId BIGINT = (SELECT fc.CaseId FROM ftdh.FTDHCases fc WHERE fc.CaseNo = N'FTDH-TXN-SHOW-TRAIL-001');
DECLARE @AtmCaseId BIGINT = (SELECT fc.CaseId FROM ftdh.FTDHCases fc WHERE fc.CaseNo = N'FTDH-TXN-SHOW-ATM-CASHOUT');
DECLARE @ClosedCaseId BIGINT = (SELECT fc.CaseId FROM ftdh.FTDHCases fc WHERE fc.CaseNo = N'FTDH-TXN-SHOW-CLOSED-BENEF');

INSERT INTO ftdh.FundTrailEvents
(
    SourceTransactionId,
    CaseId,
    HopNo,
    EventAt,
    FromBankId,
    FromBranchId,
    FromAccountNoMasked,
    ToBankId,
    ToBranchId,
    ToAccountNoMasked,
    ToBeneficiaryName,
    Amount,
    Currency,
    Channel,
    TrailStatus,
    CanLogFtdh,
    ExternalFtdhDisputeId,
    FtdhLoggedAt,
    Notes
)
SELECT t.TransactionId, NULL, 1, '2026-05-18T22:17:08', @HblBankId, @HblLhrBranchId, N'****2001', @AlfalahBankId, @AlfalahKhiBranchId, N'****7201', N'Muneeb Electronics Clearing', 185000, 'PKR', 'MobileApp', 'InitialCredit', 1, NULL, NULL, N'Primary beneficiary bank has not been filed yet; officer can press Log FTDH from the transaction list.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-OPEN-FTDH'
UNION ALL
SELECT t.TransactionId, NULL, 2, '2026-05-18T22:31:00', @AlfalahBankId, @AlfalahKhiBranchId, N'****7201', @EasyPaisaBankId, @EasyPaisaKhiBranchId, N'****8301', N'Merchant wallet split account', 75000, 'PKR', 'API', 'WalletMove', 1, NULL, NULL, N'Part of the open fraud amount moved to a wallet provider; available for downstream handoff after primary case filing.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-OPEN-FTDH'
UNION ALL
SELECT t.TransactionId, @TrailCaseId, 1, '2026-05-18T22:26:08', @HblBankId, @HblLhrBranchId, N'****2001', @AlfalahBankId, @AlfalahKhiBranchId, N'****7202', N'Kashif Mule Pool', 240000, 'PKR', 'InternetBanking', 'InitialCredit', 1, NULL, NULL, N'Primary beneficiary bank FTDH is already logged; this hop should show as covered in the report.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-TRAIL-001'
UNION ALL
SELECT t.TransactionId, @TrailCaseId, 2, '2026-05-18T22:39:00', @AlfalahBankId, @AlfalahKhiBranchId, N'****7202', @JazzCashBankId, @JazzCashQtaBranchId, N'****7203', N'Adeel Wallet Cashout', 140000, 'PKR', 'API', 'WalletMove', 1, NULL, NULL, N'Downstream movement to wallet bank; this is the main live handoff button for the demo.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-TRAIL-001'
UNION ALL
SELECT t.TransactionId, @TrailCaseId, 3, '2026-05-18T22:55:00', @AlfalahBankId, @AlfalahKhiBranchId, N'****7202', NULL, NULL, N'CASH', N'ATM cash withdrawal', 100000, 'PKR', 'ATM', 'CashWithdrawn', 0, NULL, NULL, N'Remaining amount withdrawn in cash before lien response.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-TRAIL-001'
UNION ALL
SELECT t.TransactionId, @AtmCaseId, 1, '2026-05-18T23:08:12', @HblBankId, @HblLhrBranchId, N'****2001', @JazzCashBankId, @JazzCashQtaBranchId, N'****7203', N'Adeel Wallet Cashout', 95000, 'PKR', 'ATM', 'InitialCredit', 1, NULL, NULL, N'ATM transfer lands in wallet account.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-ATM-CASHOUT'
UNION ALL
SELECT t.TransactionId, @AtmCaseId, 2, '2026-05-18T23:17:00', @JazzCashBankId, @JazzCashQtaBranchId, N'****7203', NULL, NULL, N'CASH', N'Agent-assisted cashout', 95000, 'PKR', 'ATM', 'CashWithdrawn', 0, NULL, NULL, N'Full amount withdrawn before lien; no downstream bank remains to hold funds.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-ATM-CASHOUT'
UNION ALL
SELECT t.TransactionId, @ClosedCaseId, 1, '2026-05-18T23:21:08', @HblBankId, @HblLhrBranchId, N'****2001', @FrozenBankId, @FrozenBranchId, N'****7204', N'Restricted Beneficiary Account', 72000, 'PKR', 'MobileApp', 'FrozenOrClosed', 0, NULL, NULL, N'Beneficiary bank reports the destination account is frozen/closed and rejects lien.'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-CLOSED-BENEF';

INSERT INTO ftdh.OtpEvents (CustomerId, TransactionId, DeviceId, OtpChannel, EventAt, AttemptNo, Status, FailureReason, IpAddress)
SELECT @CustomerId, t.TransactionId, @RiskDeviceId, 'SMS', '2026-05-18T22:11:00', 1, 'Failed', N'Incorrect OTP entered from VPN IP.', '185.220.101.47'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-OPEN-FTDH'
UNION ALL
SELECT @CustomerId, t.TransactionId, @RiskDeviceId, 'SMS', '2026-05-18T22:13:00', 2, 'Failed', N'Incorrect OTP entered from VPN IP.', '185.220.101.47'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-OPEN-FTDH'
UNION ALL
SELECT @CustomerId, t.TransactionId, @RiskDeviceId, 'SMS', '2026-05-18T22:16:00', 3, 'Verified', NULL, '185.220.101.47'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-OPEN-FTDH'
UNION ALL
SELECT @CustomerId, t.TransactionId, @RiskDeviceId, 'AppPush', '2026-05-18T22:25:00', 1, 'Verified', NULL, '185.220.101.47'
FROM ftdh.Transactions t WHERE t.TransactionRef = N'TXN-SHOW-TRAIL-001';

INSERT INTO ftdh.AuditLog (EntityType, EntityId, ActionName, ActorType, ActorName, Details, ActionAt)
SELECT 'FTDHCase',
       fc.CaseId,
       'ShowcaseCaseSeeded',
       'Agent',
       'ShowcaseDataAgent',
       CONCAT('Presentation-ready case seeded for ', fc.CaseNo, ' / ', t.TransactionRef),
       DATEADD(MINUTE, 2, fc.CreatedAt)
FROM ftdh.FTDHCases fc
INNER JOIN ftdh.Transactions t ON t.TransactionId = fc.TransactionId
WHERE t.TransactionRef IN (N'TXN-SHOW-TRAIL-001', N'TXN-SHOW-ATM-CASHOUT', N'TXN-SHOW-CLOSED-BENEF');

DECLARE @TrailRef NVARCHAR(80) = N'MOCK-TRAIL-FTDH-TXN-SMURF-003-12-02';

UPDATE fte
SET ExternalFtdhDisputeId = NULL,
    FtdhLoggedAt = NULL
FROM ftdh.FundTrailEvents fte
INNER JOIN ftdh.Transactions t ON t.TransactionId = fte.SourceTransactionId
WHERE t.TransactionRef = N'TXN-SMURF-003-12'
  AND fte.HopNo = 2
  AND fte.ExternalFtdhDisputeId = @TrailRef;

DELETE api
FROM ftdh.FTDHApiCalls api
WHERE api.ExternalReference = @TrailRef;

DELETE al
FROM ftdh.AuditLog al
WHERE al.ActionName = N'TrailBankFTDHLogDispute'
  AND al.Details LIKE N'%' + @TrailRef + N'%';

SELECT
    @CustomerNo AS ShowcaseCustomerNo,
    (SELECT COUNT(*) FROM ftdh.Transactions WHERE OriginatorCustomerId = @CustomerId AND TransactionRef LIKE N'TXN-SHOW-%') AS ShowcaseTransactions,
    (SELECT COUNT(*) FROM ftdh.FraudAlerts WHERE CustomerId = @CustomerId) AS ShowcaseAlerts,
    (SELECT COUNT(*) FROM ftdh.FTDHCases WHERE CustomerId = @CustomerId) AS ShowcaseCases,
    (SELECT COUNT(*) FROM ftdh.FundTrailEvents fte INNER JOIN ftdh.Transactions t ON t.TransactionId = fte.SourceTransactionId WHERE t.OriginatorCustomerId = @CustomerId AND t.TransactionRef LIKE N'TXN-SHOW-%') AS ShowcaseFundTrailHops;
GO
