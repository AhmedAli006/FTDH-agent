/*
FTDH Agent Demo Schema
This script resets the ftdh schema objects in FTDH_Demo.
*/

USE FTDH_Demo;
GO

SET NOCOUNT ON;
GO

IF SCHEMA_ID(N'ftdh') IS NULL
BEGIN
    EXEC(N'CREATE SCHEMA ftdh AUTHORIZATION dbo;');
END;
GO

DROP TABLE IF EXISTS ftdh.AuditLog;
DROP TABLE IF EXISTS ftdh.EftValidationResults;
DROP TABLE IF EXISTS ftdh.SlaEvents;
DROP TABLE IF EXISTS ftdh.ComplianceEscalations;
DROP TABLE IF EXISTS ftdh.RecoveryRefunds;
DROP TABLE IF EXISTS ftdh.LienRequests;
DROP TABLE IF EXISTS ftdh.FundTrailEvents;
DROP TABLE IF EXISTS ftdh.FTDHApiCalls;
DROP TABLE IF EXISTS ftdh.MakerCheckerApprovals;
DROP TABLE IF EXISTS ftdh.EvidenceItems;
DROP TABLE IF EXISTS ftdh.EvidenceBundles;
DROP TABLE IF EXISTS ftdh.FTDHCases;
DROP TABLE IF EXISTS ftdh.Complaints;
DROP TABLE IF EXISTS ftdh.FraudAlertReasons;
DROP TABLE IF EXISTS ftdh.FraudAlerts;
DROP TABLE IF EXISTS ftdh.OtpEvents;
DROP TABLE IF EXISTS ftdh.Transactions;
DROP TABLE IF EXISTS ftdh.CustomerSecurityEvents;
DROP TABLE IF EXISTS ftdh.UserDeviceSessions;
DROP TABLE IF EXISTS ftdh.Beneficiaries;
DROP TABLE IF EXISTS ftdh.Accounts;
DROP TABLE IF EXISTS ftdh.Customers;
DROP TABLE IF EXISTS ftdh.Devices;
DROP TABLE IF EXISTS ftdh.FraudRules;
DROP TABLE IF EXISTS ftdh.Branches;
DROP TABLE IF EXISTS ftdh.Banks;
GO

CREATE TABLE ftdh.Banks
(
    BankId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Banks PRIMARY KEY,
    BankCode NVARCHAR(20) NOT NULL CONSTRAINT UQ_Banks_BankCode UNIQUE,
    BankName NVARCHAR(120) NOT NULL,
    IsOneLinkMember BIT NOT NULL CONSTRAINT DF_Banks_IsOneLinkMember DEFAULT (1),
    IsActive BIT NOT NULL CONSTRAINT DF_Banks_IsActive DEFAULT (1),
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Banks_CreatedAt DEFAULT (SYSUTCDATETIME())
);

CREATE TABLE ftdh.Branches
(
    BranchId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Branches PRIMARY KEY,
    BankId INT NOT NULL,
    BranchCode NVARCHAR(30) NOT NULL CONSTRAINT UQ_Branches_BranchCode UNIQUE,
    BranchName NVARCHAR(160) NOT NULL,
    City NVARCHAR(80) NOT NULL,
    Province NVARCHAR(80) NOT NULL,
    RoutingCode NVARCHAR(30) NOT NULL,
    IsActive BIT NOT NULL CONSTRAINT DF_Branches_IsActive DEFAULT (1),
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Branches_CreatedAt DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_Branches_Banks FOREIGN KEY (BankId) REFERENCES ftdh.Banks(BankId)
);

CREATE TABLE ftdh.FraudRules
(
    RuleId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FraudRules PRIMARY KEY,
    RuleCode NVARCHAR(40) NOT NULL CONSTRAINT UQ_FraudRules_RuleCode UNIQUE,
    RuleName NVARCHAR(120) NOT NULL,
    RuleDescription NVARCHAR(500) NOT NULL,
    Severity VARCHAR(20) NOT NULL,
    DefaultScore INT NOT NULL,
    IsActive BIT NOT NULL CONSTRAINT DF_FraudRules_IsActive DEFAULT (1),
    CONSTRAINT CK_FraudRules_Severity CHECK (Severity IN ('Low', 'Medium', 'High', 'Critical'))
);

CREATE TABLE ftdh.Customers
(
    CustomerId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Customers PRIMARY KEY,
    CustomerNo NVARCHAR(30) NOT NULL CONSTRAINT UQ_Customers_CustomerNo UNIQUE,
    FullName NVARCHAR(160) NOT NULL,
    CnicHash NVARCHAR(128) NOT NULL,
    PhoneMasked NVARCHAR(40) NULL,
    EmailMasked NVARCHAR(160) NULL,
    KycRiskLevel VARCHAR(20) NOT NULL CONSTRAINT DF_Customers_KycRiskLevel DEFAULT ('Low'),
    HomeCity NVARCHAR(80) NOT NULL,
    HomeCountry NVARCHAR(80) NOT NULL CONSTRAINT DF_Customers_HomeCountry DEFAULT (N'Pakistan'),
    CustomerStatus VARCHAR(20) NOT NULL CONSTRAINT DF_Customers_CustomerStatus DEFAULT ('Active'),
    DormantSince DATETIME2(0) NULL,
    LastLoginAt DATETIME2(0) NULL,
    NormalLoginStartHour TINYINT NOT NULL CONSTRAINT DF_Customers_NormalLoginStartHour DEFAULT (8),
    NormalLoginEndHour TINYINT NOT NULL CONSTRAINT DF_Customers_NormalLoginEndHour DEFAULT (23),
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Customers_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Customers_UpdatedAt DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT CK_Customers_KycRiskLevel CHECK (KycRiskLevel IN ('Low', 'Medium', 'High')),
    CONSTRAINT CK_Customers_CustomerStatus CHECK (CustomerStatus IN ('Active', 'Dormant', 'Frozen', 'Closed'))
);

CREATE TABLE ftdh.Devices
(
    DeviceId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Devices PRIMARY KEY,
    DeviceFingerprint NVARCHAR(128) NOT NULL CONSTRAINT UQ_Devices_DeviceFingerprint UNIQUE,
    DeviceType NVARCHAR(60) NOT NULL,
    OperatingSystem NVARCHAR(80) NOT NULL,
    AppVersion NVARCHAR(30) NULL,
    IsEmulator BIT NOT NULL CONSTRAINT DF_Devices_IsEmulator DEFAULT (0),
    TrustLevel VARCHAR(20) NOT NULL CONSTRAINT DF_Devices_TrustLevel DEFAULT ('Known'),
    FirstSeenAt DATETIME2(0) NOT NULL,
    CONSTRAINT CK_Devices_TrustLevel CHECK (TrustLevel IN ('Known', 'New', 'Suspicious', 'Blocked'))
);

CREATE TABLE ftdh.Accounts
(
    AccountId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Accounts PRIMARY KEY,
    CustomerId INT NOT NULL,
    BankId INT NOT NULL,
    BranchId INT NULL,
    AccountNoMasked NVARCHAR(40) NOT NULL,
    Iban NVARCHAR(34) NOT NULL CONSTRAINT UQ_Accounts_Iban UNIQUE,
    AccountType VARCHAR(30) NOT NULL CONSTRAINT DF_Accounts_AccountType DEFAULT ('Current'),
    AccountStatus VARCHAR(20) NOT NULL CONSTRAINT DF_Accounts_AccountStatus DEFAULT ('Active'),
    OpenedAt DATETIME2(0) NOT NULL,
    Balance DECIMAL(18,2) NOT NULL CONSTRAINT DF_Accounts_Balance DEFAULT (0),
    AvailableBalance DECIMAL(18,2) NOT NULL CONSTRAINT DF_Accounts_AvailableBalance DEFAULT (0),
    LastActivityAt DATETIME2(0) NULL,
    IsDormant BIT NOT NULL CONSTRAINT DF_Accounts_IsDormant DEFAULT (0),
    CONSTRAINT FK_Accounts_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_Accounts_Banks FOREIGN KEY (BankId) REFERENCES ftdh.Banks(BankId),
    CONSTRAINT FK_Accounts_Branches FOREIGN KEY (BranchId) REFERENCES ftdh.Branches(BranchId),
    CONSTRAINT CK_Accounts_AccountType CHECK (AccountType IN ('Current', 'Savings', 'Wallet')),
    CONSTRAINT CK_Accounts_AccountStatus CHECK (AccountStatus IN ('Active', 'Dormant', 'Frozen', 'Closed'))
);

CREATE TABLE ftdh.Beneficiaries
(
    BeneficiaryId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Beneficiaries PRIMARY KEY,
    CustomerId INT NOT NULL,
    BeneficiaryName NVARCHAR(160) NOT NULL,
    BeneficiaryBankId INT NOT NULL,
    BeneficiaryBranchId INT NULL,
    BeneficiaryAccountNoMasked NVARCHAR(40) NOT NULL,
    BeneficiaryIban NVARCHAR(34) NOT NULL,
    AddedAt DATETIME2(0) NOT NULL,
    IsNewForCustomer BIT NOT NULL CONSTRAINT DF_Beneficiaries_IsNewForCustomer DEFAULT (0),
    BeneficiaryStatus VARCHAR(20) NOT NULL CONSTRAINT DF_Beneficiaries_BeneficiaryStatus DEFAULT ('Active'),
    RelationshipLabel NVARCHAR(80) NULL,
    CONSTRAINT FK_Beneficiaries_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_Beneficiaries_Banks FOREIGN KEY (BeneficiaryBankId) REFERENCES ftdh.Banks(BankId),
    CONSTRAINT FK_Beneficiaries_Branches FOREIGN KEY (BeneficiaryBranchId) REFERENCES ftdh.Branches(BranchId),
    CONSTRAINT CK_Beneficiaries_BeneficiaryStatus CHECK (BeneficiaryStatus IN ('Active', 'Frozen', 'Closed'))
);

CREATE TABLE ftdh.UserDeviceSessions
(
    SessionId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_UserDeviceSessions PRIMARY KEY,
    CustomerId INT NOT NULL,
    DeviceId INT NOT NULL,
    LoginAt DATETIME2(0) NOT NULL,
    IpAddress VARCHAR(45) NOT NULL,
    GeoCity NVARCHAR(80) NOT NULL,
    GeoCountry NVARCHAR(80) NOT NULL,
    IsVpn BIT NOT NULL CONSTRAINT DF_UserDeviceSessions_IsVpn DEFAULT (0),
    LoginResult VARCHAR(20) NOT NULL,
    LoginRiskScore INT NOT NULL CONSTRAINT DF_UserDeviceSessions_LoginRiskScore DEFAULT (0),
    FailureReason NVARCHAR(160) NULL,
    CONSTRAINT FK_UserDeviceSessions_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_UserDeviceSessions_Devices FOREIGN KEY (DeviceId) REFERENCES ftdh.Devices(DeviceId),
    CONSTRAINT CK_UserDeviceSessions_LoginResult CHECK (LoginResult IN ('Success', 'Failed', 'Blocked'))
);

CREATE TABLE ftdh.CustomerSecurityEvents
(
    SecurityEventId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_CustomerSecurityEvents PRIMARY KEY,
    CustomerId INT NOT NULL,
    EventType VARCHAR(40) NOT NULL,
    EventAt DATETIME2(0) NOT NULL,
    Channel VARCHAR(40) NOT NULL,
    Details NVARCHAR(500) NOT NULL,
    RiskImpactScore INT NOT NULL CONSTRAINT DF_CustomerSecurityEvents_RiskImpactScore DEFAULT (0),
    CONSTRAINT FK_CustomerSecurityEvents_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT CK_CustomerSecurityEvents_EventType CHECK (EventType IN ('PasswordReset', 'SIMChange', 'BeneficiaryAdded', 'DeviceChange', 'ComplaintReceived', 'ProfileUpdate'))
);

CREATE TABLE ftdh.Transactions
(
    TransactionId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Transactions PRIMARY KEY,
    TransactionRef NVARCHAR(50) NOT NULL CONSTRAINT UQ_Transactions_TransactionRef UNIQUE,
    TransactionType VARCHAR(20) NOT NULL CONSTRAINT DF_Transactions_TransactionType DEFAULT ('IBFT'),
    Direction VARCHAR(10) NOT NULL,
    Channel VARCHAR(40) NOT NULL,
    OriginatorCustomerId INT NOT NULL,
    OriginatorAccountId INT NOT NULL,
    OriginatorBankId INT NOT NULL,
    OriginatorBranchId INT NULL,
    BeneficiaryId INT NULL,
    BeneficiaryName NVARCHAR(160) NOT NULL,
    BeneficiaryAccountNoMasked NVARCHAR(40) NOT NULL,
    BeneficiaryIban NVARCHAR(34) NOT NULL,
    BeneficiaryBankId INT NOT NULL,
    BeneficiaryBranchId INT NULL,
    Amount DECIMAL(18,2) NOT NULL,
    Currency CHAR(3) NOT NULL CONSTRAINT DF_Transactions_Currency DEFAULT ('PKR'),
    TransactionAt DATETIME2(0) NOT NULL,
    Status VARCHAR(20) NOT NULL,
    ResponseCode VARCHAR(12) NULL,
    Narration NVARCHAR(300) NULL,
    TransactionMedium NVARCHAR(120) NULL,
    InstrumentType NVARCHAR(80) NULL,
    EntryMode NVARCHAR(120) NULL,
    TerminalId NVARCHAR(60) NULL,
    Stan NVARCHAR(20) NULL,
    Rrn NVARCHAR(30) NULL,
    SwitchName NVARCHAR(60) NULL,
    DeviceId INT NULL,
    SessionId BIGINT NULL,
    IsNewBeneficiary BIT NOT NULL CONSTRAINT DF_Transactions_IsNewBeneficiary DEFAULT (0),
    IsLateNight BIT NOT NULL CONSTRAINT DF_Transactions_IsLateNight DEFAULT (0),
    IsHighValue BIT NOT NULL CONSTRAINT DF_Transactions_IsHighValue DEFAULT (0),
    IsAfterOtpFailures BIT NOT NULL CONSTRAINT DF_Transactions_IsAfterOtpFailures DEFAULT (0),
    IsDormantAccountActivity BIT NOT NULL CONSTRAINT DF_Transactions_IsDormantAccountActivity DEFAULT (0),
    IsUnusualGeo BIT NOT NULL CONSTRAINT DF_Transactions_IsUnusualGeo DEFAULT (0),
    IsStructuredTransfer BIT NOT NULL CONSTRAINT DF_Transactions_IsStructuredTransfer DEFAULT (0),
    IsSameDeviceNetwork BIT NOT NULL CONSTRAINT DF_Transactions_IsSameDeviceNetwork DEFAULT (0),
    ScenarioCode NVARCHAR(40) NULL,
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Transactions_CreatedAt DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_Transactions_OriginatorCustomers FOREIGN KEY (OriginatorCustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_Transactions_OriginatorAccounts FOREIGN KEY (OriginatorAccountId) REFERENCES ftdh.Accounts(AccountId),
    CONSTRAINT FK_Transactions_OriginatorBanks FOREIGN KEY (OriginatorBankId) REFERENCES ftdh.Banks(BankId),
    CONSTRAINT FK_Transactions_OriginatorBranches FOREIGN KEY (OriginatorBranchId) REFERENCES ftdh.Branches(BranchId),
    CONSTRAINT FK_Transactions_Beneficiaries FOREIGN KEY (BeneficiaryId) REFERENCES ftdh.Beneficiaries(BeneficiaryId),
    CONSTRAINT FK_Transactions_BeneficiaryBanks FOREIGN KEY (BeneficiaryBankId) REFERENCES ftdh.Banks(BankId),
    CONSTRAINT FK_Transactions_BeneficiaryBranches FOREIGN KEY (BeneficiaryBranchId) REFERENCES ftdh.Branches(BranchId),
    CONSTRAINT FK_Transactions_Devices FOREIGN KEY (DeviceId) REFERENCES ftdh.Devices(DeviceId),
    CONSTRAINT FK_Transactions_Sessions FOREIGN KEY (SessionId) REFERENCES ftdh.UserDeviceSessions(SessionId),
    CONSTRAINT CK_Transactions_Direction CHECK (Direction IN ('Incoming', 'Outgoing')),
    CONSTRAINT CK_Transactions_Channel CHECK (Channel IN ('MobileApp', 'InternetBanking', 'Branch', 'ATM', 'API', 'Cheque')),
    CONSTRAINT CK_Transactions_Status CHECK (Status IN ('Success', 'Failed', 'Pending', 'Reversed')),
    CONSTRAINT CK_Transactions_Amount_Positive CHECK (Amount > 0)
);

CREATE TABLE ftdh.OtpEvents
(
    OtpEventId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_OtpEvents PRIMARY KEY,
    CustomerId INT NOT NULL,
    TransactionId BIGINT NULL,
    DeviceId INT NULL,
    OtpChannel VARCHAR(20) NOT NULL,
    EventAt DATETIME2(0) NOT NULL,
    AttemptNo INT NOT NULL,
    Status VARCHAR(20) NOT NULL,
    FailureReason NVARCHAR(160) NULL,
    IpAddress VARCHAR(45) NULL,
    CONSTRAINT FK_OtpEvents_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_OtpEvents_Transactions FOREIGN KEY (TransactionId) REFERENCES ftdh.Transactions(TransactionId),
    CONSTRAINT FK_OtpEvents_Devices FOREIGN KEY (DeviceId) REFERENCES ftdh.Devices(DeviceId),
    CONSTRAINT CK_OtpEvents_OtpChannel CHECK (OtpChannel IN ('SMS', 'Email', 'AppPush')),
    CONSTRAINT CK_OtpEvents_Status CHECK (Status IN ('Sent', 'Failed', 'Verified', 'Expired'))
);

CREATE TABLE ftdh.FraudAlerts
(
    AlertId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FraudAlerts PRIMARY KEY,
    AlertNo NVARCHAR(60) NOT NULL CONSTRAINT UQ_FraudAlerts_AlertNo UNIQUE,
    TransactionId BIGINT NOT NULL,
    CustomerId INT NOT NULL,
    RuleSummary NVARCHAR(500) NOT NULL,
    RiskScore INT NOT NULL,
    Severity VARCHAR(20) NOT NULL,
    AlertStatus VARCHAR(30) NOT NULL CONSTRAINT DF_FraudAlerts_AlertStatus DEFAULT ('New'),
    DetectedAt DATETIME2(0) NOT NULL CONSTRAINT DF_FraudAlerts_DetectedAt DEFAULT (SYSUTCDATETIME()),
    AssignedTo NVARCHAR(120) NULL,
    RecommendedAction NVARCHAR(300) NOT NULL,
    ScenarioCode NVARCHAR(40) NULL,
    CONSTRAINT FK_FraudAlerts_Transactions FOREIGN KEY (TransactionId) REFERENCES ftdh.Transactions(TransactionId),
    CONSTRAINT FK_FraudAlerts_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT CK_FraudAlerts_Severity CHECK (Severity IN ('Low', 'Medium', 'High', 'Critical')),
    CONSTRAINT CK_FraudAlerts_AlertStatus CHECK (AlertStatus IN ('New', 'Triaged', 'CaseCreated', 'FalsePositive', 'Closed'))
);

CREATE TABLE ftdh.FraudAlertReasons
(
    AlertReasonId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FraudAlertReasons PRIMARY KEY,
    AlertId BIGINT NOT NULL,
    RuleId INT NULL,
    ReasonText NVARCHAR(500) NOT NULL,
    ScoreContribution INT NOT NULL,
    CONSTRAINT FK_FraudAlertReasons_Alerts FOREIGN KEY (AlertId) REFERENCES ftdh.FraudAlerts(AlertId),
    CONSTRAINT FK_FraudAlertReasons_Rules FOREIGN KEY (RuleId) REFERENCES ftdh.FraudRules(RuleId)
);

CREATE TABLE ftdh.Complaints
(
    ComplaintId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Complaints PRIMARY KEY,
    ComplaintNo NVARCHAR(60) NOT NULL CONSTRAINT UQ_Complaints_ComplaintNo UNIQUE,
    CustomerId INT NOT NULL,
    TransactionId BIGINT NOT NULL,
    ReceivedAt DATETIME2(0) NOT NULL,
    Channel VARCHAR(40) NOT NULL,
    ComplaintSummary NVARCHAR(500) NOT NULL,
    AcknowledgedAt DATETIME2(0) NULL,
    AcknowledgementDueAt DATETIME2(0) NOT NULL,
    Status VARCHAR(30) NOT NULL,
    CONSTRAINT FK_Complaints_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_Complaints_Transactions FOREIGN KEY (TransactionId) REFERENCES ftdh.Transactions(TransactionId),
    CONSTRAINT CK_Complaints_Channel CHECK (Channel IN ('CallCenter', 'Branch', 'Email', 'MobileApp', 'AgentGenerated')),
    CONSTRAINT CK_Complaints_Status CHECK (Status IN ('Received', 'Acknowledged', 'InReview', 'Closed', 'Escalated'))
);

CREATE TABLE ftdh.FTDHCases
(
    CaseId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FTDHCases PRIMARY KEY,
    CaseNo NVARCHAR(60) NOT NULL CONSTRAINT UQ_FTDHCases_CaseNo UNIQUE,
    TransactionId BIGINT NOT NULL,
    CustomerId INT NOT NULL,
    AlertId BIGINT NULL,
    ComplaintId BIGINT NULL,
    CaseType VARCHAR(40) NOT NULL CONSTRAINT DF_FTDHCases_CaseType DEFAULT ('FraudulentIBFT'),
    CaseStatus VARCHAR(40) NOT NULL CONSTRAINT DF_FTDHCases_CaseStatus DEFAULT ('Draft'),
    Priority VARCHAR(20) NOT NULL CONSTRAINT DF_FTDHCases_Priority DEFAULT ('Medium'),
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_FTDHCases_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_FTDHCases_UpdatedAt DEFAULT (SYSUTCDATETIME()),
    ExternalFtdhDisputeId NVARCHAR(80) NULL,
    FtdhLoggedAt DATETIME2(0) NULL,
    CurrentFtdhStatus NVARCHAR(80) NULL,
    SlaDueAt DATETIME2(0) NOT NULL,
    CONSTRAINT FK_FTDHCases_Transactions FOREIGN KEY (TransactionId) REFERENCES ftdh.Transactions(TransactionId),
    CONSTRAINT FK_FTDHCases_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_FTDHCases_FraudAlerts FOREIGN KEY (AlertId) REFERENCES ftdh.FraudAlerts(AlertId),
    CONSTRAINT FK_FTDHCases_Complaints FOREIGN KEY (ComplaintId) REFERENCES ftdh.Complaints(ComplaintId),
    CONSTRAINT CK_FTDHCases_CaseStatus CHECK (CaseStatus IN ('Draft', 'PendingMaker', 'PendingChecker', 'ApprovedForFTDH', 'LoggedFTDH', 'AwaitingBeneficiaryBank', 'LienInProcess', 'Recovered', 'Closed', 'Escalated', 'FalsePositive')),
    CONSTRAINT CK_FTDHCases_Priority CHECK (Priority IN ('Low', 'Medium', 'High', 'Critical'))
);

CREATE TABLE ftdh.EvidenceBundles
(
    EvidenceBundleId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_EvidenceBundles PRIMARY KEY,
    CaseId BIGINT NOT NULL,
    BundleNo NVARCHAR(60) NOT NULL CONSTRAINT UQ_EvidenceBundles_BundleNo UNIQUE,
    PreparedAt DATETIME2(0) NOT NULL CONSTRAINT DF_EvidenceBundles_PreparedAt DEFAULT (SYSUTCDATETIME()),
    PreparedByAgent NVARCHAR(120) NOT NULL,
    Summary NVARCHAR(1000) NOT NULL,
    HashValue NVARCHAR(128) NOT NULL,
    CONSTRAINT FK_EvidenceBundles_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId)
);

CREATE TABLE ftdh.EvidenceItems
(
    EvidenceItemId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_EvidenceItems PRIMARY KEY,
    EvidenceBundleId BIGINT NOT NULL,
    ItemType VARCHAR(40) NOT NULL,
    SourceTable SYSNAME NOT NULL,
    SourceRecordId BIGINT NOT NULL,
    CapturedAt DATETIME2(0) NOT NULL CONSTRAINT DF_EvidenceItems_CapturedAt DEFAULT (SYSUTCDATETIME()),
    EvidenceJson NVARCHAR(MAX) NOT NULL,
    CONSTRAINT FK_EvidenceItems_Bundles FOREIGN KEY (EvidenceBundleId) REFERENCES ftdh.EvidenceBundles(EvidenceBundleId)
);

CREATE TABLE ftdh.MakerCheckerApprovals
(
    ApprovalId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_MakerCheckerApprovals PRIMARY KEY,
    CaseId BIGINT NOT NULL,
    ApprovalRole VARCHAR(20) NOT NULL,
    ApproverName NVARCHAR(120) NULL,
    Decision VARCHAR(20) NOT NULL CONSTRAINT DF_MakerCheckerApprovals_Decision DEFAULT ('Pending'),
    DecisionAt DATETIME2(0) NULL,
    Comments NVARCHAR(500) NULL,
    CONSTRAINT FK_MakerCheckerApprovals_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId),
    CONSTRAINT UQ_MakerCheckerApprovals_CaseRole UNIQUE (CaseId, ApprovalRole),
    CONSTRAINT CK_MakerCheckerApprovals_Role CHECK (ApprovalRole IN ('Maker', 'Checker')),
    CONSTRAINT CK_MakerCheckerApprovals_Decision CHECK (Decision IN ('Pending', 'Approved', 'Rejected'))
);

CREATE TABLE ftdh.FTDHApiCalls
(
    ApiCallId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FTDHApiCalls PRIMARY KEY,
    CaseId BIGINT NOT NULL,
    Operation VARCHAR(40) NOT NULL,
    RequestPayload NVARCHAR(MAX) NOT NULL,
    ResponsePayload NVARCHAR(MAX) NOT NULL,
    HttpStatus INT NOT NULL,
    ExternalReference NVARCHAR(80) NULL,
    CalledAt DATETIME2(0) NOT NULL CONSTRAINT DF_FTDHApiCalls_CalledAt DEFAULT (SYSUTCDATETIME()),
    IsSuccess BIT NOT NULL,
    CONSTRAINT FK_FTDHApiCalls_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId),
    CONSTRAINT CK_FTDHApiCalls_Operation CHECK (Operation IN ('FTDHLogDispute', 'FTDHDisputeOnToList'))
);

CREATE TABLE ftdh.LienRequests
(
    LienRequestId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_LienRequests PRIMARY KEY,
    CaseId BIGINT NOT NULL,
    TransactionId BIGINT NOT NULL,
    BeneficiaryBankId INT NOT NULL,
    BeneficiaryAccountNoMasked NVARCHAR(40) NOT NULL,
    RequestedAmount DECIMAL(18,2) NOT NULL,
    LienAmount DECIMAL(18,2) NOT NULL CONSTRAINT DF_LienRequests_LienAmount DEFAULT (0),
    LienStatus VARCHAR(40) NOT NULL,
    RequestedAt DATETIME2(0) NOT NULL CONSTRAINT DF_LienRequests_RequestedAt DEFAULT (SYSUTCDATETIME()),
    RespondedAt DATETIME2(0) NULL,
    FailureReason NVARCHAR(300) NULL,
    FtdhExternalReference NVARCHAR(80) NULL,
    IsActive BIT NOT NULL CONSTRAINT DF_LienRequests_IsActive DEFAULT (1),
    CONSTRAINT FK_LienRequests_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId),
    CONSTRAINT FK_LienRequests_Transactions FOREIGN KEY (TransactionId) REFERENCES ftdh.Transactions(TransactionId),
    CONSTRAINT FK_LienRequests_Banks FOREIGN KEY (BeneficiaryBankId) REFERENCES ftdh.Banks(BankId),
    CONSTRAINT CK_LienRequests_Status CHECK (LienStatus IN ('Requested', 'Pending', 'FullLienPlaced', 'PartialLienPlaced', 'FailedFundsWithdrawn', 'RejectedAccountClosedOrFrozen', 'ReleasedFalsePositive'))
);

CREATE TABLE ftdh.FundTrailEvents
(
    TrailEventId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FundTrailEvents PRIMARY KEY,
    SourceTransactionId BIGINT NOT NULL,
    CaseId BIGINT NULL,
    HopNo INT NOT NULL,
    EventAt DATETIME2(0) NOT NULL,
    FromBankId INT NULL,
    FromBranchId INT NULL,
    FromAccountNoMasked NVARCHAR(40) NULL,
    ToBankId INT NULL,
    ToBranchId INT NULL,
    ToAccountNoMasked NVARCHAR(40) NULL,
    ToBeneficiaryName NVARCHAR(160) NULL,
    Amount DECIMAL(18,2) NOT NULL,
    Currency CHAR(3) NOT NULL CONSTRAINT DF_FundTrailEvents_Currency DEFAULT ('PKR'),
    Channel VARCHAR(40) NOT NULL,
    TrailStatus VARCHAR(40) NOT NULL,
    CanLogFtdh BIT NOT NULL CONSTRAINT DF_FundTrailEvents_CanLogFtdh DEFAULT (0),
    ExternalFtdhDisputeId NVARCHAR(80) NULL,
    FtdhLoggedAt DATETIME2(0) NULL,
    Notes NVARCHAR(500) NULL,
    CONSTRAINT FK_FundTrailEvents_SourceTransactions FOREIGN KEY (SourceTransactionId) REFERENCES ftdh.Transactions(TransactionId),
    CONSTRAINT FK_FundTrailEvents_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId),
    CONSTRAINT FK_FundTrailEvents_FromBanks FOREIGN KEY (FromBankId) REFERENCES ftdh.Banks(BankId),
    CONSTRAINT FK_FundTrailEvents_ToBanks FOREIGN KEY (ToBankId) REFERENCES ftdh.Banks(BankId),
    CONSTRAINT FK_FundTrailEvents_FromBranches FOREIGN KEY (FromBranchId) REFERENCES ftdh.Branches(BranchId),
    CONSTRAINT FK_FundTrailEvents_ToBranches FOREIGN KEY (ToBranchId) REFERENCES ftdh.Branches(BranchId),
    CONSTRAINT UQ_FundTrailEvents_Source_Hop UNIQUE (SourceTransactionId, HopNo),
    CONSTRAINT CK_FundTrailEvents_Status CHECK (TrailStatus IN ('InitialCredit', 'HeldByBeneficiaryBank', 'OnwardTransfer', 'WalletMove', 'CashWithdrawn', 'LienPlaced', 'FrozenOrClosed', 'Recovered', 'Unknown'))
);

CREATE TABLE ftdh.RecoveryRefunds
(
    RecoveryId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_RecoveryRefunds PRIMARY KEY,
    CaseId BIGINT NOT NULL,
    LienRequestId BIGINT NULL,
    RecoveryStatus VARCHAR(30) NOT NULL,
    RecoveredAmount DECIMAL(18,2) NOT NULL CONSTRAINT DF_RecoveryRefunds_RecoveredAmount DEFAULT (0),
    RefundedAmount DECIMAL(18,2) NOT NULL CONSTRAINT DF_RecoveryRefunds_RefundedAmount DEFAULT (0),
    RefundTransactionRef NVARCHAR(50) NULL,
    RecoveredAt DATETIME2(0) NULL,
    RefundedAt DATETIME2(0) NULL,
    Notes NVARCHAR(500) NULL,
    CONSTRAINT FK_RecoveryRefunds_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId),
    CONSTRAINT FK_RecoveryRefunds_LienRequests FOREIGN KEY (LienRequestId) REFERENCES ftdh.LienRequests(LienRequestId),
    CONSTRAINT CK_RecoveryRefunds_Status CHECK (RecoveryStatus IN ('Pending', 'Recovered', 'Refunded', 'Failed', 'Escalated'))
);

CREATE TABLE ftdh.ComplianceEscalations
(
    EscalationId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ComplianceEscalations PRIMARY KEY,
    CaseId BIGINT NULL,
    CustomerId INT NOT NULL,
    TransactionId BIGINT NULL,
    EscalationType VARCHAR(30) NOT NULL,
    EscalationReason NVARCHAR(500) NOT NULL,
    EscalationAt DATETIME2(0) NOT NULL CONSTRAINT DF_ComplianceEscalations_EscalationAt DEFAULT (SYSUTCDATETIME()),
    EscalationStatus VARCHAR(30) NOT NULL CONSTRAINT DF_ComplianceEscalations_Status DEFAULT ('Open'),
    Owner NVARCHAR(120) NULL,
    CONSTRAINT FK_ComplianceEscalations_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId),
    CONSTRAINT FK_ComplianceEscalations_Customers FOREIGN KEY (CustomerId) REFERENCES ftdh.Customers(CustomerId),
    CONSTRAINT FK_ComplianceEscalations_Transactions FOREIGN KEY (TransactionId) REFERENCES ftdh.Transactions(TransactionId),
    CONSTRAINT CK_ComplianceEscalations_Type CHECK (EscalationType IN ('Supervisor', 'Compliance', 'Legal', 'SLA')),
    CONSTRAINT CK_ComplianceEscalations_Status CHECK (EscalationStatus IN ('Open', 'Acknowledged', 'Closed'))
);

CREATE TABLE ftdh.SlaEvents
(
    SlaEventId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_SlaEvents PRIMARY KEY,
    CaseId BIGINT NULL,
    ComplaintId BIGINT NULL,
    SlaType VARCHAR(50) NOT NULL,
    DueAt DATETIME2(0) NOT NULL,
    CompletedAt DATETIME2(0) NULL,
    Status VARCHAR(20) NOT NULL,
    EscalatedAt DATETIME2(0) NULL,
    CONSTRAINT FK_SlaEvents_Cases FOREIGN KEY (CaseId) REFERENCES ftdh.FTDHCases(CaseId),
    CONSTRAINT FK_SlaEvents_Complaints FOREIGN KEY (ComplaintId) REFERENCES ftdh.Complaints(ComplaintId),
    CONSTRAINT CK_SlaEvents_Type CHECK (SlaType IN ('ComplaintAcknowledgement48h', 'BeneficiaryBankFollowup', 'ComplianceReview')),
    CONSTRAINT CK_SlaEvents_Status CHECK (Status IN ('OnTrack', 'DueSoon', 'Breached', 'Completed'))
);

CREATE TABLE ftdh.EftValidationResults
(
    ValidationId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_EftValidationResults PRIMARY KEY,
    TransactionId BIGINT NOT NULL,
    ValidatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_EftValidationResults_ValidatedAt DEFAULT (SYSUTCDATETIME()),
    FieldName SYSNAME NOT NULL,
    IsValid BIT NOT NULL,
    ValidationMessage NVARCHAR(300) NOT NULL,
    CONSTRAINT FK_EftValidationResults_Transactions FOREIGN KEY (TransactionId) REFERENCES ftdh.Transactions(TransactionId)
);

CREATE TABLE ftdh.AuditLog
(
    AuditId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AuditLog PRIMARY KEY,
    EntityType VARCHAR(40) NOT NULL,
    EntityId BIGINT NOT NULL,
    ActionName VARCHAR(80) NOT NULL,
    ActorType VARCHAR(30) NOT NULL,
    ActorName NVARCHAR(120) NOT NULL,
    ActionAt DATETIME2(0) NOT NULL CONSTRAINT DF_AuditLog_ActionAt DEFAULT (SYSUTCDATETIME()),
    Details NVARCHAR(1000) NULL,
    CONSTRAINT CK_AuditLog_ActorType CHECK (ActorType IN ('Agent', 'System', 'Maker', 'Checker', 'Analyst'))
);

CREATE INDEX IX_Accounts_CustomerId ON ftdh.Accounts(CustomerId);
CREATE INDEX IX_Branches_Bank_City ON ftdh.Branches(BankId, City);
CREATE INDEX IX_Beneficiaries_CustomerId ON ftdh.Beneficiaries(CustomerId);
CREATE INDEX IX_UserDeviceSessions_Customer_LoginAt ON ftdh.UserDeviceSessions(CustomerId, LoginAt DESC);
CREATE INDEX IX_UserDeviceSessions_Device_LoginAt ON ftdh.UserDeviceSessions(DeviceId, LoginAt DESC);
CREATE INDEX IX_Transactions_OriginatorCustomer_At ON ftdh.Transactions(OriginatorCustomerId, TransactionAt DESC);
CREATE INDEX IX_Transactions_Account_At ON ftdh.Transactions(OriginatorAccountId, TransactionAt DESC);
CREATE INDEX IX_Transactions_DeviceId ON ftdh.Transactions(DeviceId);
CREATE INDEX IX_Transactions_ScenarioCode ON ftdh.Transactions(ScenarioCode);
CREATE INDEX IX_Transactions_Medium ON ftdh.Transactions(Channel, TransactionMedium);
CREATE INDEX IX_OtpEvents_Customer_At ON ftdh.OtpEvents(CustomerId, EventAt DESC);
CREATE INDEX IX_FraudAlerts_Customer_Status ON ftdh.FraudAlerts(CustomerId, AlertStatus);
CREATE INDEX IX_FTDHCases_Customer_Status ON ftdh.FTDHCases(CustomerId, CaseStatus);
CREATE INDEX IX_LienRequests_CaseId ON ftdh.LienRequests(CaseId);
CREATE INDEX IX_FundTrailEvents_Source_Hop ON ftdh.FundTrailEvents(SourceTransactionId, HopNo);
CREATE INDEX IX_Complaints_Customer_Status ON ftdh.Complaints(CustomerId, Status);
CREATE INDEX IX_AuditLog_Entity ON ftdh.AuditLog(EntityType, EntityId, ActionAt DESC);
GO
