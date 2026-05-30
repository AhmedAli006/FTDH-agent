/*
FTDH POC realism enhancement.

Run after 03_seed_large_demo_data.sql. This script is idempotent and upgrades
the demo data with realistic banking metadata for branch, channel, terminal,
RRN/STAN, and readable customer/beneficiary names.
*/

USE FTDH_Demo;
GO

SET NOCOUNT ON;
GO

IF OBJECT_ID(N'ftdh.Branches', N'U') IS NULL
BEGIN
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
END;
GO

IF COL_LENGTH(N'ftdh.Accounts', N'BranchId') IS NULL
BEGIN
    ALTER TABLE ftdh.Accounts ADD BranchId INT NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Beneficiaries', N'BeneficiaryBranchId') IS NULL
BEGIN
    ALTER TABLE ftdh.Beneficiaries ADD BeneficiaryBranchId INT NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'OriginatorBranchId') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD OriginatorBranchId INT NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'BeneficiaryBranchId') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD BeneficiaryBranchId INT NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'TransactionMedium') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD TransactionMedium NVARCHAR(120) NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'InstrumentType') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD InstrumentType NVARCHAR(80) NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'EntryMode') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD EntryMode NVARCHAR(120) NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'TerminalId') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD TerminalId NVARCHAR(60) NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'Stan') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD Stan NVARCHAR(20) NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'Rrn') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD Rrn NVARCHAR(30) NULL;
END;
GO

IF COL_LENGTH(N'ftdh.Transactions', N'SwitchName') IS NULL
BEGIN
    ALTER TABLE ftdh.Transactions ADD SwitchName NVARCHAR(60) NULL;
END;
GO

IF EXISTS
(
    SELECT 1
    FROM sys.check_constraints
    WHERE name = N'CK_Transactions_Channel'
      AND parent_object_id = OBJECT_ID(N'ftdh.Transactions')
)
BEGIN
    ALTER TABLE ftdh.Transactions DROP CONSTRAINT CK_Transactions_Channel;
END;
GO

ALTER TABLE ftdh.Transactions WITH CHECK ADD CONSTRAINT CK_Transactions_Channel
CHECK (Channel IN ('MobileApp', 'InternetBanking', 'Branch', 'ATM', 'API', 'Cheque'));
GO

UPDATE ftdh.Banks
SET BankName = CASE BankCode
    WHEN N'MBALPHA' THEN N'HBL Demo Bank'
    WHEN N'MBBETA' THEN N'UBL Demo Bank'
    WHEN N'MCGAMMA' THEN N'Meezan Demo Bank'
    WHEN N'MDDELTA' THEN N'Bank Alfalah Demo'
    WHEN N'MEEPSLN' THEN N'Easypaisa Demo Microfinance Bank'
    WHEN N'MWALLET' THEN N'JazzCash Demo Wallet'
    WHEN N'BENFROZ' THEN N'Faysal Demo Restricted Bank'
    ELSE BankName
END;
GO

DECLARE @Branches TABLE
(
    BankCode NVARCHAR(20),
    BranchCode NVARCHAR(30),
    BranchName NVARCHAR(160),
    City NVARCHAR(80),
    Province NVARCHAR(80),
    RoutingCode NVARCHAR(30)
);

INSERT INTO @Branches (BankCode, BranchCode, BranchName, City, Province, RoutingCode)
VALUES
    (N'MBALPHA', N'HBL-LHR-001', N'Main Boulevard Gulberg Branch', N'Lahore', N'Punjab', N'HBL0001'),
    (N'MBALPHA', N'HBL-RWP-014', N'Saddar Rawalpindi Branch', N'Rawalpindi', N'Punjab', N'HBL0014'),
    (N'MBALPHA', N'HBL-PEW-022', N'University Road Peshawar Branch', N'Peshawar', N'Khyber Pakhtunkhwa', N'HBL0022'),
    (N'MBBETA', N'UBL-KHI-010', N'I. I. Chundrigar Road Branch', N'Karachi', N'Sindh', N'UBL0010'),
    (N'MBBETA', N'UBL-LHR-035', N'DHA Phase V Branch', N'Lahore', N'Punjab', N'UBL0035'),
    (N'MBBETA', N'UBL-HYD-006', N'Latifabad Branch', N'Hyderabad', N'Sindh', N'UBL0006'),
    (N'MCGAMMA', N'MEE-ISB-007', N'Blue Area Branch', N'Islamabad', N'Islamabad Capital Territory', N'MEE0007'),
    (N'MCGAMMA', N'MEE-KHI-017', N'Gulshan-e-Iqbal Branch', N'Karachi', N'Sindh', N'MEE0017'),
    (N'MCGAMMA', N'MEE-MUL-003', N'Cantt Multan Branch', N'Multan', N'Punjab', N'MEE0003'),
    (N'MDDELTA', N'BAF-KHI-021', N'Shahrah-e-Faisal Branch', N'Karachi', N'Sindh', N'BAF0021'),
    (N'MDDELTA', N'BAF-ISB-004', N'F-7 Markaz Branch', N'Islamabad', N'Islamabad Capital Territory', N'BAF0004'),
    (N'MDDELTA', N'BAF-FSD-009', N'D Ground Faisalabad Branch', N'Faisalabad', N'Punjab', N'BAF0009'),
    (N'MEEPSLN', N'EPM-LHR-001', N'Model Town Digital Service Center', N'Lahore', N'Punjab', N'EPM0001'),
    (N'MEEPSLN', N'EPM-KHI-003', N'Clifton Digital Service Center', N'Karachi', N'Sindh', N'EPM0003'),
    (N'MWALLET', N'JAZ-KHI-001', N'Karachi Wallet Operations Hub', N'Karachi', N'Sindh', N'JAZ0001'),
    (N'MWALLET', N'JAZ-QTA-002', N'Quetta Wallet Operations Hub', N'Quetta', N'Balochistan', N'JAZ0002'),
    (N'BENFROZ', N'FRZ-KHI-099', N'Restricted Accounts Operations', N'Karachi', N'Sindh', N'FRZ0099');

INSERT INTO ftdh.Branches (BankId, BranchCode, BranchName, City, Province, RoutingCode)
SELECT b.BankId, src.BranchCode, src.BranchName, src.City, src.Province, src.RoutingCode
FROM @Branches src
INNER JOIN ftdh.Banks b ON b.BankCode = src.BankCode
WHERE NOT EXISTS
(
    SELECT 1
    FROM ftdh.Branches existing
    WHERE existing.BranchCode = src.BranchCode
);
GO

;WITH firstNames AS
(
    SELECT *
    FROM (VALUES
        (0, N'Ali'), (1, N'Sara'), (2, N'Usman'), (3, N'Maham'), (4, N'Zeeshan'),
        (5, N'Rabia'), (6, N'Fahad'), (7, N'Hina'), (8, N'Danish'), (9, N'Laiba'),
        (10, N'Kamran'), (11, N'Mehreen'), (12, N'Adnan'), (13, N'Sadia'), (14, N'Talha'),
        (15, N'Zara'), (16, N'Waqas'), (17, N'Areeba'), (18, N'Hamza'), (19, N'Momina')
    ) v(Id, Name)
),
lastNames AS
(
    SELECT *
    FROM (VALUES
        (0, N'Khan'), (1, N'Ahmed'), (2, N'Malik'), (3, N'Raza'), (4, N'Siddiqui'),
        (5, N'Qureshi'), (6, N'Sheikh'), (7, N'Butt'), (8, N'Noor'), (9, N'Iqbal'),
        (10, N'Javed'), (11, N'Farooq'), (12, N'Hussain'), (13, N'Akhtar'), (14, N'Shah'),
        (15, N'Chaudhry'), (16, N'Mirza'), (17, N'Khalid'), (18, N'Ansari'), (19, N'Nadeem')
    ) v(Id, Name)
)
UPDATE c
SET FullName = CONCAT(fn.Name, N' ', ln.Name),
    EmailMasked = LOWER(CONCAT(REPLACE(fn.Name, N' ', N''), N'.', REPLACE(ln.Name, N' ', N''), RIGHT(c.CustomerNo, 3), N'@demo.local'))
FROM ftdh.Customers c
INNER JOIN firstNames fn ON fn.Id = CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 20
INNER JOIN lastNames ln ON ln.Id = (CONVERT(INT, RIGHT(c.CustomerNo, 6)) / 20) % 20
WHERE c.CustomerNo LIKE N'USR-N-%';
GO

UPDATE c
SET FullName = v.FullName,
    EmailMasked = v.EmailMasked
FROM ftdh.Customers c
INNER JOIN
(
    VALUES
    (N'USR-1001', N'Ahmed Raza Khan', N'ahmed.raza@demo.local'),
    (N'USR-1002', N'Sana Tariq Malik', N'sana.tariq@demo.local'),
    (N'USR-1003', N'Bilal Haris Ahmed', N'bilal.haris@demo.local'),
    (N'USR-1004', N'Ayesha Noor Sheikh', N'ayesha.noor@demo.local'),
    (N'USR-1005', N'Nida Shahid Shah', N'nida.shahid@demo.local'),
    (N'USR-1006', N'Imran Yousaf Qureshi', N'imran.yousaf@demo.local'),
    (N'USR-1007', N'Farah Iqbal Malik', N'farah.iqbal@demo.local'),
    (N'USR-1008', N'Omar Asim Siddiqui', N'omar.asim@demo.local')
) v(CustomerNo, FullName, EmailMasked) ON v.CustomerNo = c.CustomerNo;
GO

UPDATE a
SET BranchId = COALESCE(cityBranch.BranchId, firstBranch.BranchId)
FROM ftdh.Accounts a
INNER JOIN ftdh.Customers c ON c.CustomerId = a.CustomerId
OUTER APPLY
(
    SELECT TOP (1) br.BranchId
    FROM ftdh.Branches br
    WHERE br.BankId = a.BankId
      AND br.City = c.HomeCity
    ORDER BY br.BranchId
) cityBranch
OUTER APPLY
(
    SELECT TOP (1) br.BranchId
    FROM ftdh.Branches br
    WHERE br.BankId = a.BankId
    ORDER BY br.BranchId
) firstBranch;
GO

UPDATE b
SET BeneficiaryName = CASE
        WHEN b.BeneficiaryName = N'Zain Ali' THEN N'Zain Traders and Mobile Accessories'
        WHEN b.BeneficiaryName = N'Arsalan Javed' THEN N'Arsalan Javed'
        WHEN b.BeneficiaryName = N'Micro Vendor 1' THEN N'Rehan Electronics'
        WHEN b.BeneficiaryName = N'Micro Vendor 2' THEN N'Sameer Digital Store'
        WHEN b.BeneficiaryName = N'Micro Vendor 3' THEN N'Kashif Online Mart'
        WHEN b.BeneficiaryName = N'Closed Beneficiary Account' THEN N'Frozen Beneficiary Account'
        WHEN b.BeneficiaryName = N'Mule Account Cluster A' THEN N'Adeel Wallet Cashout'
        WHEN b.BeneficiaryName = N'Family Support Account' THEN N'Muhammad Yousaf'
        WHEN b.BeneficiaryName = N'New High Value Payee' THEN N'Rauf Builders'
        WHEN b.BeneficiaryName = N'OTP Case Beneficiary' THEN N'Hassan Computer Store'
        WHEN b.BeneficiaryName LIKE N'Demo Beneficiary %' THEN CONCAT(N'Household Payee ', RIGHT(b.BeneficiaryIban, 4))
        ELSE b.BeneficiaryName
    END,
    RelationshipLabel = CASE
        WHEN b.RelationshipLabel = N'Unknown' AND b.BeneficiaryName LIKE N'%Mule%' THEN N'Unknown wallet cashout'
        WHEN b.RelationshipLabel = N'Unknown' THEN N'New payee'
        ELSE b.RelationshipLabel
    END
FROM ftdh.Beneficiaries b;
GO

UPDATE b
SET BeneficiaryBranchId = COALESCE(cityBranch.BranchId, firstBranch.BranchId)
FROM ftdh.Beneficiaries b
OUTER APPLY
(
    SELECT TOP (1) br.BranchId
    FROM ftdh.Branches br
    WHERE br.BankId = b.BeneficiaryBankId
      AND br.City IN (N'Karachi', N'Lahore', N'Islamabad', N'Hyderabad')
    ORDER BY ABS(CHECKSUM(b.BeneficiaryIban, br.BranchCode))
) cityBranch
OUTER APPLY
(
    SELECT TOP (1) br.BranchId
    FROM ftdh.Branches br
    WHERE br.BankId = b.BeneficiaryBankId
    ORDER BY br.BranchId
) firstBranch;
GO

UPDATE t
SET BeneficiaryName = b.BeneficiaryName,
    BeneficiaryBranchId = b.BeneficiaryBranchId
FROM ftdh.Transactions t
INNER JOIN ftdh.Beneficiaries b ON b.BeneficiaryId = t.BeneficiaryId;
GO

UPDATE t
SET OriginatorBranchId = a.BranchId
FROM ftdh.Transactions t
INNER JOIN ftdh.Accounts a ON a.AccountId = t.OriginatorAccountId;
GO

UPDATE t
SET Channel = CASE
        WHEN t.TransactionRef = N'TXN-DORMANT-006' THEN 'Branch'
        WHEN t.TransactionRef = N'TXN-NIGHT-007' THEN 'ATM'
        WHEN t.TransactionRef = N'TXN-GEO-004' THEN 'InternetBanking'
        WHEN t.ScenarioCode = N'NORMAL' AND t.TransactionId % 31 = 0 THEN 'Cheque'
        WHEN t.ScenarioCode = N'NORMAL' AND t.TransactionId % 17 = 0 THEN 'ATM'
        WHEN t.ScenarioCode = N'NORMAL' AND t.TransactionId % 11 = 0 THEN 'Branch'
        WHEN t.ScenarioCode = N'NORMAL' AND t.TransactionId % 7 = 0 THEN 'InternetBanking'
        WHEN t.ScenarioCode = N'NORMAL' AND t.TransactionId % 5 = 0 THEN 'API'
        ELSE t.Channel
    END
FROM ftdh.Transactions t;
GO

UPDATE t
SET TransactionType = CASE WHEN t.Channel = 'Cheque' THEN 'ChequeClearing' ELSE t.TransactionType END,
    SwitchName = CASE WHEN t.Channel = 'Cheque' THEN N'NIFT Clearing Demo' ELSE N'1LINK' END,
    InstrumentType = CASE t.Channel
        WHEN 'MobileApp' THEN N'1LINK IBFT'
        WHEN 'InternetBanking' THEN N'1LINK IBFT'
        WHEN 'ATM' THEN N'ATM Funds Transfer'
        WHEN 'Branch' THEN N'Branch Assisted IBFT'
        WHEN 'API' THEN N'Open API Payment'
        WHEN 'Cheque' THEN N'Cheque Clearing'
        ELSE N'Funds Transfer'
    END,
    TransactionMedium = CASE t.Channel
        WHEN 'MobileApp' THEN N'Mobile Banking App'
        WHEN 'InternetBanking' THEN N'Internet Banking Portal'
        WHEN 'ATM' THEN N'ATM self-service transfer'
        WHEN 'Branch' THEN N'Branch counter / teller-assisted'
        WHEN 'API' THEN N'Merchant API channel'
        WHEN 'Cheque' THEN N'Paper cheque clearing'
        ELSE t.Channel
    END,
    EntryMode = CASE t.Channel
        WHEN 'MobileApp' THEN N'Customer app login + OTP'
        WHEN 'InternetBanking' THEN N'Browser login + OTP'
        WHEN 'ATM' THEN N'Debit card + PIN at ATM'
        WHEN 'Branch' THEN N'Teller captured customer instruction'
        WHEN 'API' THEN N'Merchant API tokenized request'
        WHEN 'Cheque' THEN N'Cheque instrument captured at branch'
        ELSE N'Customer initiated'
    END,
    TerminalId = CASE t.Channel
        WHEN 'MobileApp' THEN CONCAT(N'MOB-', RIGHT(COALESCE(d.DeviceFingerprint, N'UNKNOWN'), 10))
        WHEN 'InternetBanking' THEN CONCAT(N'WEB-', COALESCE(ob.BranchCode, N'000'))
        WHEN 'ATM' THEN CONCAT(N'ATM-', COALESCE(ob.RoutingCode, N'000'), N'-', RIGHT('0000' + CONVERT(VARCHAR(4), t.TransactionId % 10000), 4))
        WHEN 'Branch' THEN CONCAT(N'TLR-', COALESCE(ob.BranchCode, N'000'), N'-', RIGHT('000' + CONVERT(VARCHAR(3), t.TransactionId % 1000), 3))
        WHEN 'API' THEN CONCAT(N'API-', COALESCE(ob.RoutingCode, N'000'))
        WHEN 'Cheque' THEN CONCAT(N'CHQ-', COALESCE(ob.RoutingCode, N'000'))
        ELSE CONCAT(N'TRM-', RIGHT('000000' + CONVERT(VARCHAR(6), t.TransactionId), 6))
    END,
    Stan = RIGHT('000000' + CONVERT(VARCHAR(6), ABS(CHECKSUM(t.TransactionRef)) % 1000000), 6),
    Rrn = CONCAT(CONVERT(CHAR(6), t.TransactionAt, 12), RIGHT('000000' + CONVERT(VARCHAR(6), t.TransactionId % 1000000), 6))
FROM ftdh.Transactions t
LEFT JOIN ftdh.Devices d ON d.DeviceId = t.DeviceId
LEFT JOIN ftdh.Branches ob ON ob.BranchId = t.OriginatorBranchId;
GO

UPDATE t
SET Narration = CASE
        WHEN t.TransactionRef = N'TXN-PHISH-001' THEN N'Customer reports phishing link; mobile-app IBFT to newly added payee at UBL Demo Bank.'
        WHEN t.TransactionRef = N'TXN-ATO-002' THEN N'Account takeover indicators after password reset, SIM change, and high-value mobile-app IBFT.'
        WHEN t.TransactionRef LIKE N'TXN-SMURF-003-%' THEN N'Structured transfers to multiple payees at Bank Alfalah Demo, each below monitoring threshold.'
        WHEN t.TransactionRef = N'TXN-GEO-004' THEN N'Internet-banking session from foreign VPN; beneficiary account is closed/frozen.'
        WHEN t.TransactionRef LIKE N'TXN-DEVICE-005%' THEN N'Same suspicious Android device used across multiple customer accounts.'
        WHEN t.TransactionRef = N'TXN-DORMANT-006' THEN N'Dormant customer profile reactivated and branch-assisted IBFT created for family support.'
        WHEN t.TransactionRef = N'TXN-NIGHT-007' THEN N'Late-night ATM transfer to newly added high-value payee.'
        WHEN t.TransactionRef = N'TXN-OTP-008' THEN N'Failed OTP attempts followed by verified OTP and mobile-app IBFT.'
        ELSE t.Narration
    END
FROM ftdh.Transactions t
WHERE t.ScenarioCode <> N'NORMAL';
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.foreign_keys
    WHERE name = N'FK_Accounts_Branches'
      AND parent_object_id = OBJECT_ID(N'ftdh.Accounts')
)
BEGIN
    ALTER TABLE ftdh.Accounts WITH CHECK ADD CONSTRAINT FK_Accounts_Branches
    FOREIGN KEY (BranchId) REFERENCES ftdh.Branches(BranchId);
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.foreign_keys
    WHERE name = N'FK_Beneficiaries_Branches'
      AND parent_object_id = OBJECT_ID(N'ftdh.Beneficiaries')
)
BEGIN
    ALTER TABLE ftdh.Beneficiaries WITH CHECK ADD CONSTRAINT FK_Beneficiaries_Branches
    FOREIGN KEY (BeneficiaryBranchId) REFERENCES ftdh.Branches(BranchId);
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.foreign_keys
    WHERE name = N'FK_Transactions_OriginatorBranches'
      AND parent_object_id = OBJECT_ID(N'ftdh.Transactions')
)
BEGIN
    ALTER TABLE ftdh.Transactions WITH CHECK ADD CONSTRAINT FK_Transactions_OriginatorBranches
    FOREIGN KEY (OriginatorBranchId) REFERENCES ftdh.Branches(BranchId);
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.foreign_keys
    WHERE name = N'FK_Transactions_BeneficiaryBranches'
      AND parent_object_id = OBJECT_ID(N'ftdh.Transactions')
)
BEGIN
    ALTER TABLE ftdh.Transactions WITH CHECK ADD CONSTRAINT FK_Transactions_BeneficiaryBranches
    FOREIGN KEY (BeneficiaryBranchId) REFERENCES ftdh.Branches(BranchId);
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE name = N'IX_Branches_Bank_City'
      AND object_id = OBJECT_ID(N'ftdh.Branches')
)
BEGIN
    CREATE INDEX IX_Branches_Bank_City ON ftdh.Branches(BankId, City);
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE name = N'IX_Transactions_Medium'
      AND object_id = OBJECT_ID(N'ftdh.Transactions')
)
BEGIN
    CREATE INDEX IX_Transactions_Medium ON ftdh.Transactions(Channel, TransactionMedium);
END;
GO

IF OBJECT_ID(N'ftdh.FundTrailEvents', N'U') IS NULL
BEGIN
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
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE name = N'IX_FundTrailEvents_Source_Hop'
      AND object_id = OBJECT_ID(N'ftdh.FundTrailEvents')
)
BEGIN
    CREATE INDEX IX_FundTrailEvents_Source_Hop ON ftdh.FundTrailEvents(SourceTransactionId, HopNo);
END;
GO

DECLARE @History TABLE
(
    CustomerNo NVARCHAR(30),
    TransactionRef NVARCHAR(50),
    TransactionAt DATETIME2(0),
    Channel VARCHAR(40),
    Amount DECIMAL(18,2),
    BeneficiaryName NVARCHAR(160),
    BeneficiaryBankCode NVARCHAR(20),
    BeneficiaryBranchCode NVARCHAR(30),
    BeneficiaryAccountNoMasked NVARCHAR(40),
    BeneficiaryIban NVARCHAR(34),
    RelationshipLabel NVARCHAR(80),
    Narration NVARCHAR(300)
);

INSERT INTO @History
(
    CustomerNo, TransactionRef, TransactionAt, Channel, Amount, BeneficiaryName,
    BeneficiaryBankCode, BeneficiaryBranchCode, BeneficiaryAccountNoMasked, BeneficiaryIban,
    RelationshipLabel, Narration
)
VALUES
    (N'USR-1001', N'TXN-HIST-USR-1001-ATM-01', '2026-05-10T12:20:00', 'ATM', 18500, N'Fatima Household Account', N'MCGAMMA', N'MEE-KHI-017', N'****4411', N'PK36MCGAMMA000000004411', N'Family', N'ATM self-service transfer for household expenses.'),
    (N'USR-1001', N'TXN-HIST-USR-1001-CHQ-01', '2026-05-12T10:05:00', 'Cheque', 42000, N'Al Noor School Fee', N'MBBETA', N'UBL-LHR-035', N'****1190', N'PK36MBBETA000000001190', N'Education', N'Cheque clearing for monthly school fee.'),
    (N'USR-1001', N'TXN-HIST-USR-1001-WEB-01', '2026-05-14T19:30:00', 'InternetBanking', 27500, N'Utility Bill Aggregator', N'MDDELTA', N'BAF-KHI-021', N'****5510', N'PK36MDDELTA000000005510', N'Utility', N'Internet banking bill payment before reported fraud.'),
    (N'USR-1002', N'TXN-HIST-USR-1002-MOB-01', '2026-05-08T16:15:00', 'MobileApp', 9500, N'Zainab Grocers', N'MBALPHA', N'HBL-LHR-001', N'****2202', N'PK36MBALPHA000000002202', N'Merchant', N'Mobile app transfer to regular grocery vendor.'),
    (N'USR-1002', N'TXN-HIST-USR-1002-BRN-01', '2026-05-11T11:45:00', 'Branch', 61000, N'Karachi Rent Services', N'MBBETA', N'UBL-KHI-010', N'****2203', N'PK36MBBETA000000002203', N'Rent', N'Teller-assisted branch IBFT for rent.'),
    (N'USR-1002', N'TXN-HIST-USR-1002-CHQ-01', '2026-05-13T09:30:00', 'Cheque', 38000, N'Raza Medical Center', N'MCGAMMA', N'MEE-ISB-007', N'****2204', N'PK36MCGAMMA000000002204', N'Medical', N'Cheque clearing for clinic invoice.'),
    (N'USR-1003', N'TXN-HIST-USR-1003-MOB-01', '2026-05-06T18:25:00', 'MobileApp', 7400, N'Ali Mobile Load Shop', N'MEEPSLN', N'EPM-LHR-001', N'****3301', N'PK36MEEPSLN000000003301', N'Merchant', N'Mobile banking transfer to wallet merchant.'),
    (N'USR-1003', N'TXN-HIST-USR-1003-API-01', '2026-05-09T15:05:00', 'API', 12900, N'RideShare Merchant Settlement', N'MWALLET', N'JAZ-KHI-001', N'****3302', N'PK36MWALLET000000003302', N'Merchant', N'Open API merchant payment token.'),
    (N'USR-1003', N'TXN-HIST-USR-1003-ATM-01', '2026-05-15T13:10:00', 'ATM', 22000, N'Hina Savings Account', N'MBALPHA', N'HBL-RWP-014', N'****3303', N'PK36MBALPHA000000003303', N'Family', N'ATM transfer to family savings account.'),
    (N'USR-1004', N'TXN-HIST-USR-1004-WEB-01', '2026-05-04T20:10:00', 'InternetBanking', 31500, N'Student Hostel Services', N'MCGAMMA', N'MEE-MUL-003', N'****4401', N'PK36MCGAMMA000000004401', N'Education', N'Internet banking transfer for hostel fee.'),
    (N'USR-1004', N'TXN-HIST-USR-1004-ATM-01', '2026-05-15T11:55:00', 'ATM', 14500, N'Samia Household Support', N'MBBETA', N'UBL-HYD-006', N'****4402', N'PK36MBBETA000000004402', N'Family', N'ATM self-service transfer to known beneficiary.'),
    (N'USR-1005', N'TXN-HIST-USR-1005-MOB-01', '2026-05-07T17:45:00', 'MobileApp', 5000, N'Danish Book Depot', N'MDDELTA', N'BAF-FSD-009', N'****5501', N'PK36MDDELTA000000005501', N'Merchant', N'Mobile app payment to book depot.'),
    (N'USR-1005', N'TXN-HIST-USR-1005-BRN-01', '2026-05-12T14:00:00', 'Branch', 84000, N'Noor Property Services', N'MBBETA', N'UBL-KHI-010', N'****5502', N'PK36MBBETA000000005502', N'Rent', N'Branch-assisted IBFT to property services.'),
    (N'USR-1006', N'TXN-HIST-USR-1006-CHQ-01', '2026-04-28T10:35:00', 'Cheque', 18000, N'Community Clinic', N'MCGAMMA', N'MEE-ISB-007', N'****6601', N'PK36MCGAMMA000000006601', N'Medical', N'Cheque clearing from dormant customer profile before reactivation.'),
    (N'USR-1006', N'TXN-HIST-USR-1006-BRN-01', '2026-05-13T12:25:00', 'Branch', 25500, N'Yousaf Family Support', N'MBALPHA', N'HBL-PEW-022', N'****6602', N'PK36MBALPHA000000006602', N'Family', N'Branch counter transfer after customer verification.'),
    (N'USR-1007', N'TXN-HIST-USR-1007-ATM-01', '2026-05-03T21:10:00', 'ATM', 16500, N'Mahnoor Household Account', N'MCGAMMA', N'MEE-KHI-017', N'****7701', N'PK36MCGAMMA000000007701', N'Family', N'ATM transfer within normal evening pattern.'),
    (N'USR-1007', N'TXN-HIST-USR-1007-WEB-01', '2026-05-14T18:40:00', 'InternetBanking', 47000, N'Raza Traders Supplies', N'MDDELTA', N'BAF-ISB-004', N'****7702', N'PK36MDDELTA000000007702', N'Supplier', N'Internet banking payment to existing supplier.'),
    (N'USR-1008', N'TXN-HIST-USR-1008-MOB-01', '2026-05-09T09:55:00', 'MobileApp', 11200, N'Saira Boutique', N'MBBETA', N'UBL-LHR-035', N'****8801', N'PK36MBBETA000000008801', N'Merchant', N'Mobile banking transfer to saved boutique beneficiary.'),
    (N'USR-1008', N'TXN-HIST-USR-1008-API-01', '2026-05-16T16:35:00', 'API', 23200, N'Online Marketplace Settlement', N'MWALLET', N'JAZ-KHI-001', N'****8802', N'PK36MWALLET000000008802', N'Merchant', N'API initiated marketplace settlement.');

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
SELECT c.CustomerId,
       h.BeneficiaryName,
       bb.BankId,
       bbr.BranchId,
       h.BeneficiaryAccountNoMasked,
       h.BeneficiaryIban,
       DATEADD(DAY, -5, h.TransactionAt),
       0,
       'Active',
       h.RelationshipLabel
FROM @History h
INNER JOIN ftdh.Customers c ON c.CustomerNo = h.CustomerNo
INNER JOIN ftdh.Banks bb ON bb.BankCode = h.BeneficiaryBankCode
LEFT JOIN ftdh.Branches bbr ON bbr.BranchCode = h.BeneficiaryBranchCode
WHERE NOT EXISTS
(
    SELECT 1
    FROM ftdh.Beneficiaries existing
    WHERE existing.CustomerId = c.CustomerId
      AND existing.BeneficiaryIban = h.BeneficiaryIban
);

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
SELECT h.TransactionRef,
       CASE WHEN h.Channel = 'Cheque' THEN 'ChequeClearing' ELSE 'IBFT' END,
       'Outgoing',
       h.Channel,
       c.CustomerId,
       a.AccountId,
       a.BankId,
       a.BranchId,
       ben.BeneficiaryId,
       h.BeneficiaryName,
       h.BeneficiaryAccountNoMasked,
       h.BeneficiaryIban,
       bb.BankId,
       bbr.BranchId,
       h.Amount,
       'PKR',
       h.TransactionAt,
       'Success',
       '000',
       h.Narration,
       CASE h.Channel
           WHEN 'MobileApp' THEN N'Mobile Banking App'
           WHEN 'InternetBanking' THEN N'Internet Banking Portal'
           WHEN 'ATM' THEN N'ATM self-service transfer'
           WHEN 'Branch' THEN N'Branch counter / teller-assisted'
           WHEN 'API' THEN N'Merchant API channel'
           WHEN 'Cheque' THEN N'Paper cheque clearing'
       END,
       CASE h.Channel
           WHEN 'MobileApp' THEN N'1LINK IBFT'
           WHEN 'InternetBanking' THEN N'1LINK IBFT'
           WHEN 'ATM' THEN N'ATM Funds Transfer'
           WHEN 'Branch' THEN N'Branch Assisted IBFT'
           WHEN 'API' THEN N'Open API Payment'
           WHEN 'Cheque' THEN N'Cheque Clearing'
       END,
       CASE h.Channel
           WHEN 'MobileApp' THEN N'Customer app login + OTP'
           WHEN 'InternetBanking' THEN N'Browser login + OTP'
           WHEN 'ATM' THEN N'Debit card + PIN at ATM'
           WHEN 'Branch' THEN N'Teller captured customer instruction'
           WHEN 'API' THEN N'Merchant API tokenized request'
           WHEN 'Cheque' THEN N'Cheque instrument captured at branch'
       END,
       CASE h.Channel
           WHEN 'MobileApp' THEN CONCAT(N'MOB-HIST-', RIGHT(c.CustomerNo, 4))
           WHEN 'InternetBanking' THEN CONCAT(N'WEB-', COALESCE(obr.BranchCode, N'000'))
           WHEN 'ATM' THEN CONCAT(N'ATM-', COALESCE(obr.RoutingCode, N'000'), N'-', RIGHT(h.TransactionRef, 2))
           WHEN 'Branch' THEN CONCAT(N'TLR-', COALESCE(obr.BranchCode, N'000'), N'-', RIGHT(h.TransactionRef, 2))
           WHEN 'API' THEN CONCAT(N'API-MERCH-', RIGHT(c.CustomerNo, 4))
           WHEN 'Cheque' THEN CONCAT(N'CHQ-', COALESCE(obr.RoutingCode, N'000'))
       END,
       RIGHT('000000' + CONVERT(VARCHAR(6), ABS(CHECKSUM(h.TransactionRef)) % 1000000), 6),
       CONCAT(CONVERT(CHAR(6), h.TransactionAt, 12), RIGHT('000000' + CONVERT(VARCHAR(6), ABS(CHECKSUM(h.TransactionRef)) % 1000000), 6)),
       CASE WHEN h.Channel = 'Cheque' THEN N'NIFT Clearing Demo' ELSE N'1LINK' END,
       CASE WHEN h.Channel IN ('MobileApp', 'InternetBanking', 'API') THEN userSession.DeviceId ELSE NULL END,
       CASE WHEN h.Channel IN ('MobileApp', 'InternetBanking', 'API') THEN userSession.SessionId ELSE NULL END,
       0, 0, 0, 0, 0, 0, 0, 0,
       'NORMAL_HISTORY'
FROM @History h
INNER JOIN ftdh.Customers c ON c.CustomerNo = h.CustomerNo
OUTER APPLY
(
    SELECT TOP (1) account.AccountId, account.BankId, account.BranchId
    FROM ftdh.Accounts account
    WHERE account.CustomerId = c.CustomerId
    ORDER BY account.AccountId
) a
INNER JOIN ftdh.Banks bb ON bb.BankCode = h.BeneficiaryBankCode
LEFT JOIN ftdh.Branches bbr ON bbr.BranchCode = h.BeneficiaryBranchCode
LEFT JOIN ftdh.Branches obr ON obr.BranchId = a.BranchId
LEFT JOIN ftdh.Beneficiaries ben ON ben.CustomerId = c.CustomerId AND ben.BeneficiaryIban = h.BeneficiaryIban
OUTER APPLY
(
    SELECT TOP (1) s.SessionId, s.DeviceId
    FROM ftdh.UserDeviceSessions s
    WHERE s.CustomerId = c.CustomerId
      AND s.LoginResult = 'Success'
    ORDER BY ABS(DATEDIFF(MINUTE, s.LoginAt, h.TransactionAt))
) userSession
WHERE NOT EXISTS
(
    SELECT 1
    FROM ftdh.Transactions existing
    WHERE existing.TransactionRef = h.TransactionRef
);
GO

DECLARE @FundTrail TABLE
(
    TransactionRef NVARCHAR(50),
    HopNo INT,
    EventAt DATETIME2(0),
    FromBankCode NVARCHAR(20),
    FromBranchCode NVARCHAR(30),
    FromAccountNoMasked NVARCHAR(40),
    ToBankCode NVARCHAR(20),
    ToBranchCode NVARCHAR(30),
    ToAccountNoMasked NVARCHAR(40),
    ToBeneficiaryName NVARCHAR(160),
    Amount DECIMAL(18,2),
    Channel VARCHAR(40),
    TrailStatus VARCHAR(40),
    CanLogFtdh BIT,
    Notes NVARCHAR(500)
);

INSERT INTO @FundTrail
(
    TransactionRef, HopNo, EventAt, FromBankCode, FromBranchCode, FromAccountNoMasked,
    ToBankCode, ToBranchCode, ToAccountNoMasked, ToBeneficiaryName, Amount,
    Channel, TrailStatus, CanLogFtdh, Notes
)
VALUES
    (N'TXN-PHISH-001', 1, '2026-05-16T22:44:05', N'MBALPHA', N'HBL-LHR-001', N'****1001', N'MBBETA', N'UBL-HYD-006', N'****7788', N'Zain Traders and Mobile Accessories', 125000, 'MobileApp', 'LienPlaced', 0, N'Full amount located at beneficiary bank and lien placed before outward movement.'),
    (N'TXN-ATO-002', 1, '2026-05-14T12:05:05', N'MBBETA', N'UBL-KHI-010', N'****1002', N'MCGAMMA', N'MEE-KHI-017', N'****8899', N'Rehan Electronics', 220000, 'MobileApp', 'InitialCredit', 1, N'Flagged amount landed in new beneficiary account.'),
    (N'TXN-ATO-002', 2, '2026-05-14T12:23:00', N'MCGAMMA', N'MEE-KHI-017', N'****8899', N'MWALLET', N'JAZ-KHI-001', N'****3300', N'Wallet Cashout Agent 17', 100000, 'API', 'WalletMove', 1, N'Part of disputed amount moved to wallet network before lien response.'),
    (N'TXN-ATO-002', 3, '2026-05-14T12:31:00', N'MCGAMMA', N'MEE-KHI-017', N'****8899', N'MDDELTA', N'BAF-KHI-021', N'****9033', N'Rauf Builders Collection', 40000, 'InternetBanking', 'OnwardTransfer', 1, N'Onward IBFT to another bank; remaining 80000 available for partial lien.'),
    (N'TXN-ATO-002', 4, '2026-05-14T12:40:00', N'MWALLET', N'JAZ-KHI-001', N'****3300', NULL, NULL, N'CASH', N'Agent Cash Withdrawal', 100000, 'Branch', 'CashWithdrawn', 0, N'Wallet balance cashed out through over-the-counter agent.'),
    (N'TXN-SMURF-003-01', 1, '2026-05-15T18:36:30', N'MCGAMMA', N'MEE-ISB-007', N'****1003', N'MDDELTA', N'BAF-KHI-021', N'****2211', N'Structured Mule Pool', 294000, 'MobileApp', 'InitialCredit', 1, N'Agent linked twelve small transfers as one flagged amount.'),
    (N'TXN-SMURF-003-01', 2, '2026-05-15T18:49:00', N'MDDELTA', N'BAF-KHI-021', N'****2211', N'MWALLET', N'JAZ-QTA-002', N'****4433', N'Adeel Wallet Cashout', 180000, 'API', 'WalletMove', 1, N'Bulk of structured amount moved to wallet cashout hub.'),
    (N'TXN-SMURF-003-01', 3, '2026-05-15T19:04:00', N'MDDELTA', N'BAF-KHI-021', N'****2211', NULL, NULL, N'CASH', N'ATM Cash Withdrawal', 114000, 'ATM', 'CashWithdrawn', 0, N'Funds withdrawn before lien could be placed.'),
    (N'TXN-SMURF-003-12', 1, '2026-05-15T18:36:10', N'MCGAMMA', N'MEE-ISB-007', N'****1003', N'MDDELTA', N'BAF-KHI-021', N'****2211', N'Structured Mule Pool', 24500, 'MobileApp', 'InitialCredit', 1, N'This transfer is one hop in the structured pattern and lands in the same mule pool.'),
    (N'TXN-SMURF-003-12', 2, '2026-05-15T18:51:00', N'MDDELTA', N'BAF-KHI-021', N'****2211', N'MWALLET', N'JAZ-QTA-002', N'****4433', N'Adeel Wallet Cashout', 14500, 'API', 'WalletMove', 1, N'Part of this flagged transfer moved onward to wallet cashout.'),
    (N'TXN-SMURF-003-12', 3, '2026-05-15T19:08:00', N'MDDELTA', N'BAF-KHI-021', N'****2211', NULL, NULL, N'CASH', N'ATM Cash Withdrawal', 10000, 'ATM', 'CashWithdrawn', 0, N'Remaining amount withdrawn before lien response.'),
    (N'TXN-GEO-004', 1, '2026-05-13T02:15:08', N'MBALPHA', N'HBL-RWP-014', N'****1004', N'BENFROZ', N'FRZ-KHI-099', N'****4455', N'Frozen Beneficiary Account', 150000, 'InternetBanking', 'FrozenOrClosed', 0, N'Beneficiary bank rejected lien because destination account is closed or frozen.'),
    (N'TXN-DEVICE-005', 1, '2026-05-12T14:16:10', N'MBBETA', N'UBL-KHI-010', N'****1005', N'MWALLET', N'JAZ-KHI-001', N'****5511', N'Adeel Wallet Cashout', 41000, 'MobileApp', 'InitialCredit', 1, N'Same suspicious device paid into wallet beneficiary.'),
    (N'TXN-DEVICE-005', 2, '2026-05-12T14:29:00', N'MWALLET', N'JAZ-KHI-001', N'****5511', NULL, NULL, N'CASH', N'Agent Cash Withdrawal', 15000, 'Branch', 'CashWithdrawn', 0, N'Partial cash-out; remaining funds held by wallet provider.'),
    (N'TXN-DORMANT-006', 1, '2026-05-11T10:26:10', N'MDDELTA', N'BAF-FSD-009', N'****1006', N'MBALPHA', N'HBL-LHR-001', N'****6677', N'Muhammad Yousaf', 75000, 'Branch', 'Recovered', 0, N'Customer verified family-support transfer; lien released as false positive.'),
    (N'TXN-NIGHT-007', 1, '2026-05-17T03:17:10', N'MBALPHA', N'HBL-PEW-022', N'****1007', N'MBBETA', N'UBL-LHR-035', N'****3322', N'Rauf Builders', 450000, 'ATM', 'InitialCredit', 1, N'Late-night high-value amount credited to new payee.'),
    (N'TXN-NIGHT-007', 2, '2026-05-17T03:42:00', N'MBBETA', N'UBL-LHR-035', N'****3322', N'MDDELTA', N'BAF-ISB-004', N'****7766', N'Property Advance Collection', 300000, 'InternetBanking', 'OnwardTransfer', 1, N'Major portion moved onward to another bank before follow-up.'),
    (N'TXN-NIGHT-007', 3, '2026-05-17T04:05:00', N'MBBETA', N'UBL-LHR-035', N'****3322', N'MBBETA', N'UBL-LHR-035', N'****3322', N'Rauf Builders', 150000, 'Branch', 'HeldByBeneficiaryBank', 1, N'Remaining balance pending beneficiary-bank lien response.'),
    (N'TXN-OTP-008', 1, '2026-05-16T21:37:08', N'MBBETA', N'UBL-HYD-006', N'****1008', N'MCGAMMA', N'MEE-KHI-017', N'****5544', N'Hassan Computer Store', 98000, 'MobileApp', 'InitialCredit', 1, N'Failed OTP attempts followed by successful transfer to new beneficiary.'),
    (N'TXN-OTP-008', 2, '2026-05-16T21:53:00', N'MCGAMMA', N'MEE-KHI-017', N'****5544', N'BENFROZ', N'FRZ-KHI-099', N'****6655', N'Restricted Escrow Account', 48000, 'InternetBanking', 'OnwardTransfer', 1, N'Portion moved to restricted bank account; 50000 remained for partial lien.');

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
    Notes
)
SELECT t.TransactionId,
       fc.CaseId,
       ft.HopNo,
       ft.EventAt,
       fromBank.BankId,
       fromBranch.BranchId,
       ft.FromAccountNoMasked,
       toBank.BankId,
       toBranch.BranchId,
       ft.ToAccountNoMasked,
       ft.ToBeneficiaryName,
       ft.Amount,
       'PKR',
       ft.Channel,
       ft.TrailStatus,
       ft.CanLogFtdh,
       ft.Notes
FROM @FundTrail ft
INNER JOIN ftdh.Transactions t ON t.TransactionRef = ft.TransactionRef
LEFT JOIN ftdh.FTDHCases fc ON fc.TransactionId = t.TransactionId
LEFT JOIN ftdh.Banks fromBank ON fromBank.BankCode = ft.FromBankCode
LEFT JOIN ftdh.Banks toBank ON toBank.BankCode = ft.ToBankCode
LEFT JOIN ftdh.Branches fromBranch ON fromBranch.BranchCode = ft.FromBranchCode
LEFT JOIN ftdh.Branches toBranch ON toBranch.BranchCode = ft.ToBranchCode
WHERE NOT EXISTS
(
    SELECT 1
    FROM ftdh.FundTrailEvents existing
    WHERE existing.SourceTransactionId = t.TransactionId
      AND existing.HopNo = ft.HopNo
);
GO

SELECT
    (SELECT COUNT(*) FROM ftdh.Branches) AS BranchCount,
    (SELECT COUNT(*) FROM ftdh.Transactions WHERE TransactionMedium IS NOT NULL) AS TransactionsWithMedium,
    (SELECT COUNT(*) FROM ftdh.Transactions WHERE OriginatorBranchId IS NOT NULL AND BeneficiaryBranchId IS NOT NULL) AS TransactionsWithBranches,
    (SELECT COUNT(*) FROM ftdh.Transactions WHERE ScenarioCode = N'NORMAL_HISTORY') AS ShowcaseHistoryTransactions,
    (SELECT COUNT(*) FROM ftdh.FundTrailEvents) AS FundTrailEvents;
GO
