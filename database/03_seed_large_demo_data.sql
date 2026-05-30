/*
Large synthetic FTDH demo seed.

Creates:
- 1,214 synthetic customers
- 1,214 accounts
- 18,000 normal IBFT transactions
- Handcrafted fraud journeys for phishing, ATO, structuring, geo anomaly,
  shared device network, dormant activity, late-night high-value transfer,
  and OTP failure followed by success.
*/

USE FTDH_Demo;
GO

SET NOCOUNT ON;

IF EXISTS (SELECT 1 FROM ftdh.Transactions WHERE TransactionRef = N'TXN-PHISH-001')
BEGIN
    PRINT 'FTDH demo data already exists. Run 01_schema.sql first if you want a reset.';
    RETURN;
END;

DECLARE @Now DATETIME2(0) = '2026-05-18T12:00:00';
DECLARE @BankAlpha INT;
DECLARE @BankBeta INT;
DECLARE @BankGamma INT;
DECLARE @BankDelta INT;
DECLARE @BankEpsilon INT;
DECLARE @BankWallet INT;
DECLARE @i INT;
DECLARE @Link INT;
DECLARE @LienId BIGINT;
DECLARE @SharedCustomerNo NVARCHAR(30);

INSERT INTO ftdh.Banks (BankCode, BankName, IsOneLinkMember, IsActive)
VALUES
    (N'MBALPHA', N'Mock Bank Alpha', 1, 1),
    (N'MBBETA', N'Mock Bank Beta', 1, 1),
    (N'MCGAMMA', N'Mock Commercial Gamma', 1, 1),
    (N'MDDELTA', N'Mock Digital Delta', 1, 1),
    (N'MEEPSLN', N'Mock E-Payments Limited', 1, 1),
    (N'MWALLET', N'Mock Wallet Institution', 1, 1),
    (N'BENFROZ', N'Mock Frozen Beneficiary Bank', 1, 1);

SELECT @BankAlpha = BankId FROM ftdh.Banks WHERE BankCode = N'MBALPHA';
SELECT @BankBeta = BankId FROM ftdh.Banks WHERE BankCode = N'MBBETA';
SELECT @BankGamma = BankId FROM ftdh.Banks WHERE BankCode = N'MCGAMMA';
SELECT @BankDelta = BankId FROM ftdh.Banks WHERE BankCode = N'MDDELTA';
SELECT @BankEpsilon = BankId FROM ftdh.Banks WHERE BankCode = N'MEEPSLN';
SELECT @BankWallet = BankId FROM ftdh.Banks WHERE BankCode = N'MWALLET';

INSERT INTO ftdh.FraudRules (RuleCode, RuleName, RuleDescription, Severity, DefaultScore)
VALUES
    (N'NEW_BENEFICIARY', N'New beneficiary transfer', N'IBFT sent to a beneficiary added shortly before the transaction.', 'Medium', 20),
    (N'UNUSUAL_GEO', N'Unusual device, IP, or location', N'Login/session differs from customer normal device, city, country, or VPN pattern.', 'High', 30),
    (N'STRUCTURED_TRANSFERS', N'Multiple small transfers', N'Repeated transfers just below a limit-like threshold.', 'High', 40),
    (N'SHARED_DEVICE', N'Same device across accounts', N'One device fingerprint appears across unrelated customer accounts.', 'High', 45),
    (N'DORMANT_ACTIVITY', N'Dormant account suddenly active', N'Dormant or low-activity account initiates IBFT activity.', 'High', 30),
    (N'LATE_NIGHT_HIGH_VALUE', N'Late-night high-value IBFT', N'High-value IBFT outside the customer normal activity window.', 'High', 40),
    (N'OTP_FAIL_THEN_SUCCESS', N'Failed OTP then success', N'Multiple failed OTP attempts are followed by a verified OTP and successful IBFT.', 'High', 35),
    (N'RECENT_SECURITY_EVENT', N'Recent security event', N'Password reset, SIM change, device change, or beneficiary add happened shortly before IBFT.', 'High', 35);

INSERT INTO ftdh.Customers
(
    CustomerNo, FullName, CnicHash, PhoneMasked, EmailMasked, KycRiskLevel,
    HomeCity, HomeCountry, CustomerStatus, DormantSince, LastLoginAt
)
VALUES
    (N'USR-1001', N'Ahmed Khan', N'DEMO-HASH-USR-1001', N'+92-300-***1001', N'ahmed.****@demo.local', 'Medium', N'Lahore', N'Pakistan', 'Active', NULL, '2026-05-16T22:30:00'),
    (N'USR-1002', N'Sana Malik', N'DEMO-HASH-USR-1002', N'+92-300-***1002', N'sana.****@demo.local', 'High', N'Karachi', N'Pakistan', 'Active', NULL, '2026-05-14T11:55:00'),
    (N'USR-1003', N'Bilal Ahmed', N'DEMO-HASH-USR-1003', N'+92-300-***1003', N'bilal.****@demo.local', 'Medium', N'Islamabad', N'Pakistan', 'Active', NULL, '2026-05-15T18:00:00'),
    (N'USR-1004', N'Ayesha Noor', N'DEMO-HASH-USR-1004', N'+92-300-***1004', N'ayesha.****@demo.local', 'Medium', N'Rawalpindi', N'Pakistan', 'Active', NULL, '2026-05-13T02:05:00'),
    (N'USR-1005', N'Nida Shah', N'DEMO-HASH-USR-1005', N'+92-300-***1005', N'nida.****@demo.local', 'High', N'Multan', N'Pakistan', 'Active', NULL, '2026-05-12T14:10:00'),
    (N'USR-1006', N'Imran Qureshi', N'DEMO-HASH-USR-1006', N'+92-300-***1006', N'imran.****@demo.local', 'Low', N'Faisalabad', N'Pakistan', 'Dormant', '2025-06-01T00:00:00', '2025-06-01T10:00:00'),
    (N'USR-1007', N'Farah Iqbal', N'DEMO-HASH-USR-1007', N'+92-300-***1007', N'farah.****@demo.local', 'Medium', N'Peshawar', N'Pakistan', 'Active', NULL, '2026-05-17T03:00:00'),
    (N'USR-1008', N'Omar Siddiqui', N'DEMO-HASH-USR-1008', N'+92-300-***1008', N'omar.****@demo.local', 'Medium', N'Hyderabad', N'Pakistan', 'Active', NULL, '2026-05-16T21:20:00'),
    (N'USR-1011', N'Kashif Raza', N'DEMO-HASH-USR-1011', N'+92-300-***1011', N'kashif.****@demo.local', 'High', N'Quetta', N'Pakistan', 'Active', NULL, '2026-05-12T14:12:00'),
    (N'USR-1012', N'Maryam Noor', N'DEMO-HASH-USR-1012', N'+92-300-***1012', N'maryam.****@demo.local', 'High', N'Lahore', N'Pakistan', 'Active', NULL, '2026-05-12T14:18:00'),
    (N'USR-1013', N'Hassan Ali', N'DEMO-HASH-USR-1013', N'+92-300-***1013', N'hassan.****@demo.local', 'High', N'Karachi', N'Pakistan', 'Active', NULL, '2026-05-12T14:25:00'),
    (N'USR-1014', N'Saad Khan', N'DEMO-HASH-USR-1014', N'+92-300-***1014', N'saad.****@demo.local', 'High', N'Sialkot', N'Pakistan', 'Active', NULL, '2026-05-12T14:31:00'),
    (N'USR-1015', N'Hira Butt', N'DEMO-HASH-USR-1015', N'+92-300-***1015', N'hira.****@demo.local', 'High', N'Gujranwala', N'Pakistan', 'Active', NULL, '2026-05-12T14:38:00'),
    (N'USR-1016', N'Zubair Shah', N'DEMO-HASH-USR-1016', N'+92-300-***1016', N'zubair.****@demo.local', 'High', N'Bahawalpur', N'Pakistan', 'Active', NULL, '2026-05-12T14:44:00');

INSERT INTO ftdh.Accounts
(
    CustomerId, BankId, AccountNoMasked, Iban, AccountType, AccountStatus,
    OpenedAt, Balance, AvailableBalance, LastActivityAt, IsDormant
)
SELECT c.CustomerId,
       CASE
           WHEN c.CustomerNo IN (N'USR-1001', N'USR-1004', N'USR-1007') THEN @BankAlpha
           WHEN c.CustomerNo IN (N'USR-1002', N'USR-1005', N'USR-1008') THEN @BankBeta
           WHEN c.CustomerNo = N'USR-1003' THEN @BankGamma
           ELSE @BankDelta
       END,
       CONCAT(N'****', RIGHT(c.CustomerNo, 4)),
       CONCAT(N'PK36MOCK0000000000', RIGHT(c.CustomerNo, 4)),
       'Current',
       CASE WHEN c.CustomerStatus = 'Dormant' THEN 'Dormant' ELSE 'Active' END,
       DATEADD(DAY, -620, @Now),
       CASE WHEN c.CustomerNo = N'USR-1007' THEN 820000.00 ELSE 350000.00 END,
       CASE WHEN c.CustomerNo = N'USR-1007' THEN 820000.00 ELSE 350000.00 END,
       c.LastLoginAt,
       CASE WHEN c.CustomerStatus = 'Dormant' THEN 1 ELSE 0 END
FROM ftdh.Customers c
WHERE c.CustomerNo LIKE N'USR-10%';

INSERT INTO ftdh.Devices
(
    DeviceFingerprint, DeviceType, OperatingSystem, AppVersion,
    IsEmulator, TrustLevel, FirstSeenAt
)
VALUES
    (N'DEV-AHMED-KNOWN', N'Mobile', N'Android 13', N'5.8.2', 0, 'Known', '2025-11-01T08:00:00'),
    (N'DEV-PHISH-ANDROID-01', N'Mobile', N'Android 12', N'5.8.2', 0, 'New', '2026-05-16T22:26:00'),
    (N'DEV-SANA-KNOWN', N'Mobile', N'iOS 17', N'5.8.2', 0, 'Known', '2025-12-10T10:00:00'),
    (N'DEV-ATO-ANDROID-01', N'Mobile', N'Android 11', N'5.8.2', 1, 'Suspicious', '2026-05-14T11:45:00'),
    (N'DEV-BILAL-KNOWN', N'Mobile', N'Android 14', N'5.8.2', 0, 'Known', '2025-09-15T09:00:00'),
    (N'DEV-AYESHA-VPN-01', N'Browser', N'Windows 11', N'Web', 0, 'Suspicious', '2026-05-13T02:01:00'),
    (N'DEV-SHARED-MULE-01', N'Mobile', N'Android 10', N'5.7.9', 1, 'Suspicious', '2026-05-12T14:00:00'),
    (N'DEV-IMRAN-KNOWN', N'Mobile', N'Android 12', N'5.8.2', 0, 'Known', '2024-07-01T10:00:00'),
    (N'DEV-FARAH-KNOWN', N'Mobile', N'iOS 16', N'5.8.2', 0, 'Known', '2025-10-05T11:00:00'),
    (N'DEV-OMAR-OTP-01', N'Mobile', N'Android 13', N'5.8.2', 0, 'New', '2026-05-16T21:12:00');

INSERT INTO ftdh.UserDeviceSessions
(
    CustomerId, DeviceId, LoginAt, IpAddress, GeoCity, GeoCountry,
    IsVpn, LoginResult, LoginRiskScore, FailureReason
)
SELECT c.CustomerId, d.DeviceId, v.LoginAt, v.IpAddress, v.GeoCity, v.GeoCountry,
       v.IsVpn, v.LoginResult, v.LoginRiskScore, v.FailureReason
FROM
(
    VALUES
    (N'USR-1001', N'DEV-PHISH-ANDROID-01', CONVERT(DATETIME2(0), '2026-05-16T22:31:00'), '185.203.118.42', N'Dubai', N'United Arab Emirates', 1, 'Success', 92, N'New device and VPN.'),
    (N'USR-1002', N'DEV-ATO-ANDROID-01', CONVERT(DATETIME2(0), '2026-05-14T11:56:00'), '102.129.152.88', N'Lagos', N'Nigeria', 1, 'Success', 96, N'Password reset and SIM change within 20 minutes.'),
    (N'USR-1003', N'DEV-BILAL-KNOWN', CONVERT(DATETIME2(0), '2026-05-15T18:01:00'), '39.50.12.33', N'Islamabad', N'Pakistan', 0, 'Success', 41, NULL),
    (N'USR-1004', N'DEV-AYESHA-VPN-01', CONVERT(DATETIME2(0), '2026-05-13T02:06:00'), '91.219.237.21', N'Moscow', N'Russia', 1, 'Success', 94, N'Foreign VPN login.'),
    (N'USR-1005', N'DEV-SHARED-MULE-01', CONVERT(DATETIME2(0), '2026-05-12T14:10:00'), '45.155.205.10', N'Karachi', N'Pakistan', 1, 'Success', 90, N'Shared suspicious device.'),
    (N'USR-1006', N'DEV-IMRAN-KNOWN', CONVERT(DATETIME2(0), '2026-05-11T10:16:00'), '39.40.70.66', N'Faisalabad', N'Pakistan', 0, 'Success', 62, N'First login after long dormancy.'),
    (N'USR-1007', N'DEV-FARAH-KNOWN', CONVERT(DATETIME2(0), '2026-05-17T03:05:00'), '39.45.91.77', N'Peshawar', N'Pakistan', 0, 'Success', 71, N'Outside normal activity window.'),
    (N'USR-1008', N'DEV-OMAR-OTP-01', CONVERT(DATETIME2(0), '2026-05-16T21:21:00'), '103.151.43.25', N'Hyderabad', N'Pakistan', 0, 'Success', 86, N'New device with OTP failures.'),
    (N'USR-1011', N'DEV-SHARED-MULE-01', CONVERT(DATETIME2(0), '2026-05-12T14:12:00'), '45.155.205.10', N'Karachi', N'Pakistan', 1, 'Success', 88, N'Shared suspicious device.'),
    (N'USR-1012', N'DEV-SHARED-MULE-01', CONVERT(DATETIME2(0), '2026-05-12T14:18:00'), '45.155.205.10', N'Karachi', N'Pakistan', 1, 'Success', 88, N'Shared suspicious device.'),
    (N'USR-1013', N'DEV-SHARED-MULE-01', CONVERT(DATETIME2(0), '2026-05-12T14:25:00'), '45.155.205.10', N'Karachi', N'Pakistan', 1, 'Success', 88, N'Shared suspicious device.'),
    (N'USR-1014', N'DEV-SHARED-MULE-01', CONVERT(DATETIME2(0), '2026-05-12T14:31:00'), '45.155.205.10', N'Karachi', N'Pakistan', 1, 'Success', 88, N'Shared suspicious device.'),
    (N'USR-1015', N'DEV-SHARED-MULE-01', CONVERT(DATETIME2(0), '2026-05-12T14:38:00'), '45.155.205.10', N'Karachi', N'Pakistan', 1, 'Success', 88, N'Shared suspicious device.'),
    (N'USR-1016', N'DEV-SHARED-MULE-01', CONVERT(DATETIME2(0), '2026-05-12T14:44:00'), '45.155.205.10', N'Karachi', N'Pakistan', 1, 'Success', 88, N'Shared suspicious device.')
) v(CustomerNo, DeviceFingerprint, LoginAt, IpAddress, GeoCity, GeoCountry, IsVpn, LoginResult, LoginRiskScore, FailureReason)
INNER JOIN ftdh.Customers c ON c.CustomerNo = v.CustomerNo
INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = v.DeviceFingerprint;

INSERT INTO ftdh.Beneficiaries
(
    CustomerId, BeneficiaryName, BeneficiaryBankId, BeneficiaryAccountNoMasked,
    BeneficiaryIban, AddedAt, IsNewForCustomer, BeneficiaryStatus, RelationshipLabel
)
SELECT c.CustomerId, v.BeneficiaryName, b.BankId, v.BeneficiaryAccountNoMasked,
       v.BeneficiaryIban, v.AddedAt, v.IsNewForCustomer, v.BeneficiaryStatus, v.RelationshipLabel
FROM
(
    VALUES
    (N'USR-1001', N'Zain Ali', N'MBBETA', N'****7788', N'PK36MBBETA00000000007788', CONVERT(DATETIME2(0), '2026-05-16T22:35:00'), 1, 'Active', N'New payee'),
    (N'USR-1002', N'Arsalan Javed', N'MCGAMMA', N'****4321', N'PK36MCGAMMA00000000004321', CONVERT(DATETIME2(0), '2026-05-14T11:59:00'), 1, 'Active', N'Unknown'),
    (N'USR-1003', N'Micro Vendor 1', N'MDDELTA', N'****2401', N'PK36MDDELTA00000000002401', CONVERT(DATETIME2(0), '2026-05-15T18:02:00'), 1, 'Active', N'Vendor'),
    (N'USR-1003', N'Micro Vendor 2', N'MDDELTA', N'****2402', N'PK36MDDELTA00000000002402', CONVERT(DATETIME2(0), '2026-05-15T18:03:00'), 1, 'Active', N'Vendor'),
    (N'USR-1003', N'Micro Vendor 3', N'MDDELTA', N'****2403', N'PK36MDDELTA00000000002403', CONVERT(DATETIME2(0), '2026-05-15T18:04:00'), 1, 'Active', N'Vendor'),
    (N'USR-1004', N'Closed Beneficiary Account', N'BENFROZ', N'****9999', N'PK36BENFROZ00000000009999', CONVERT(DATETIME2(0), '2026-05-13T02:08:00'), 1, 'Closed', N'Unknown'),
    (N'USR-1005', N'Mule Account Cluster A', N'MWALLET', N'****5555', N'PK36MWALLET00000000005555', CONVERT(DATETIME2(0), '2026-05-12T14:11:00'), 1, 'Active', N'Unknown'),
    (N'USR-1006', N'Family Support Account', N'MBALPHA', N'****7780', N'PK36MBALPHA00000000007780', CONVERT(DATETIME2(0), '2026-05-11T10:20:00'), 1, 'Active', N'Family'),
    (N'USR-1007', N'New High Value Payee', N'MBBETA', N'****7007', N'PK36MBBETA00000000007007', CONVERT(DATETIME2(0), '2026-05-17T03:07:00'), 1, 'Active', N'Unknown'),
    (N'USR-1008', N'OTP Case Beneficiary', N'MCGAMMA', N'****8008', N'PK36MCGAMMA00000000008008', CONVERT(DATETIME2(0), '2026-05-16T21:29:00'), 1, 'Active', N'Unknown'),
    (N'USR-1011', N'Mule Account Cluster A', N'MWALLET', N'****5555', N'PK36MWALLET00000000005555', CONVERT(DATETIME2(0), '2026-05-12T14:13:00'), 1, 'Active', N'Unknown'),
    (N'USR-1012', N'Mule Account Cluster A', N'MWALLET', N'****5555', N'PK36MWALLET00000000005555', CONVERT(DATETIME2(0), '2026-05-12T14:19:00'), 1, 'Active', N'Unknown'),
    (N'USR-1013', N'Mule Account Cluster A', N'MWALLET', N'****5555', N'PK36MWALLET00000000005555', CONVERT(DATETIME2(0), '2026-05-12T14:26:00'), 1, 'Active', N'Unknown'),
    (N'USR-1014', N'Mule Account Cluster A', N'MWALLET', N'****5555', N'PK36MWALLET00000000005555', CONVERT(DATETIME2(0), '2026-05-12T14:32:00'), 1, 'Active', N'Unknown'),
    (N'USR-1015', N'Mule Account Cluster A', N'MWALLET', N'****5555', N'PK36MWALLET00000000005555', CONVERT(DATETIME2(0), '2026-05-12T14:39:00'), 1, 'Active', N'Unknown'),
    (N'USR-1016', N'Mule Account Cluster A', N'MWALLET', N'****5555', N'PK36MWALLET00000000005555', CONVERT(DATETIME2(0), '2026-05-12T14:45:00'), 1, 'Active', N'Unknown')
) v(CustomerNo, BeneficiaryName, BankCode, BeneficiaryAccountNoMasked, BeneficiaryIban, AddedAt, IsNewForCustomer, BeneficiaryStatus, RelationshipLabel)
INNER JOIN ftdh.Customers c ON c.CustomerNo = v.CustomerNo
INNER JOIN ftdh.Banks b ON b.BankCode = v.BankCode;

INSERT INTO ftdh.CustomerSecurityEvents (CustomerId, EventType, EventAt, Channel, Details, RiskImpactScore)
SELECT c.CustomerId, v.EventType, v.EventAt, v.Channel, v.Details, v.RiskImpactScore
FROM
(
    VALUES
    (N'USR-1001', 'BeneficiaryAdded', CONVERT(DATETIME2(0), '2026-05-16T22:35:00'), 'MobileApp', N'New beneficiary added after customer clicked fake banking link.', 35),
    (N'USR-1002', 'PasswordReset', CONVERT(DATETIME2(0), '2026-05-14T11:41:00'), 'MobileApp', N'Password reset from new device.', 45),
    (N'USR-1002', 'SIMChange', CONVERT(DATETIME2(0), '2026-05-14T11:46:00'), 'CallCenter', N'SIM change requested before IBFT.', 45),
    (N'USR-1002', 'DeviceChange', CONVERT(DATETIME2(0), '2026-05-14T11:54:00'), 'MobileApp', N'New suspicious Android device registered.', 40),
    (N'USR-1008', 'BeneficiaryAdded', CONVERT(DATETIME2(0), '2026-05-16T21:29:00'), 'MobileApp', N'Beneficiary added after repeated OTP failures.', 35),
    (N'USR-1006', 'ProfileUpdate', CONVERT(DATETIME2(0), '2026-05-11T10:15:00'), 'MobileApp', N'Customer updated phone number after long dormancy.', 25)
) v(CustomerNo, EventType, EventAt, Channel, Details, RiskImpactScore)
INNER JOIN ftdh.Customers c ON c.CustomerNo = v.CustomerNo;

;WITH n AS
(
    SELECT TOP (1200) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
    FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
)
INSERT INTO ftdh.Customers
(
    CustomerNo, FullName, CnicHash, PhoneMasked, EmailMasked, KycRiskLevel,
    HomeCity, HomeCountry, CustomerStatus, LastLoginAt
)
SELECT CONCAT(N'USR-N-', RIGHT('000000' + CONVERT(VARCHAR(6), n), 6)),
       CONCAT(N'Demo Customer ', n),
       CONCAT(N'DEMO-HASH-NORMAL-', RIGHT('000000' + CONVERT(VARCHAR(6), n), 6)),
       CONCAT(N'+92-3', RIGHT('00' + CONVERT(VARCHAR(2), 10 + (n % 89)), 2), N'-****', RIGHT('0000' + CONVERT(VARCHAR(4), n % 10000), 4)),
       CONCAT(N'customer', n, N'@demo.local'),
       CASE WHEN n % 17 = 0 THEN 'Medium' ELSE 'Low' END,
       CASE n % 7
           WHEN 0 THEN N'Lahore'
           WHEN 1 THEN N'Karachi'
           WHEN 2 THEN N'Islamabad'
           WHEN 3 THEN N'Rawalpindi'
           WHEN 4 THEN N'Multan'
           WHEN 5 THEN N'Faisalabad'
           ELSE N'Peshawar'
       END,
       N'Pakistan',
       'Active',
       DATEADD(HOUR, (n % 12) + 8, DATEADD(DAY, -(n % 25), CONVERT(DATETIME2(0), '2026-05-18T00:00:00')))
FROM n;

INSERT INTO ftdh.Accounts
(
    CustomerId, BankId, AccountNoMasked, Iban, AccountType, AccountStatus,
    OpenedAt, Balance, AvailableBalance, LastActivityAt, IsDormant
)
SELECT c.CustomerId,
       CASE CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 6
           WHEN 0 THEN @BankAlpha
           WHEN 1 THEN @BankBeta
           WHEN 2 THEN @BankGamma
           WHEN 3 THEN @BankDelta
           WHEN 4 THEN @BankEpsilon
           ELSE @BankWallet
       END,
       CONCAT(N'****', RIGHT(c.CustomerNo, 4)),
       CONCAT(N'PK36NORMAL000000', RIGHT('0000000000' + CONVERT(VARCHAR(10), CONVERT(INT, RIGHT(c.CustomerNo, 6))), 10)),
       CASE WHEN CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 5 = 0 THEN 'Savings' ELSE 'Current' END,
       'Active',
       DATEADD(DAY, -(300 + (CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 1500)), @Now),
       CONVERT(DECIMAL(18,2), 25000 + ((CONVERT(INT, RIGHT(c.CustomerNo, 6)) * 97) % 800000)),
       CONVERT(DECIMAL(18,2), 24000 + ((CONVERT(INT, RIGHT(c.CustomerNo, 6)) * 89) % 780000)),
       DATEADD(DAY, -(CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 25), @Now),
       0
FROM ftdh.Customers c
WHERE c.CustomerNo LIKE N'USR-N-%';

INSERT INTO ftdh.Devices
(
    DeviceFingerprint, DeviceType, OperatingSystem, AppVersion,
    IsEmulator, TrustLevel, FirstSeenAt
)
SELECT CONCAT(N'DEV-NORMAL-', RIGHT(c.CustomerNo, 6)),
       'Mobile',
       CASE CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 3
           WHEN 0 THEN N'Android 14'
           WHEN 1 THEN N'iOS 17'
           ELSE N'Android 13'
       END,
       N'5.8.2',
       0,
       'Known',
       DATEADD(DAY, -(100 + (CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 500)), @Now)
FROM ftdh.Customers c
WHERE c.CustomerNo LIKE N'USR-N-%';

INSERT INTO ftdh.UserDeviceSessions
(
    CustomerId, DeviceId, LoginAt, IpAddress, GeoCity, GeoCountry,
    IsVpn, LoginResult, LoginRiskScore, FailureReason
)
SELECT c.CustomerId,
       d.DeviceId,
       DATEADD(HOUR, (CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 12) + 8, DATEADD(DAY, -(CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 20), CONVERT(DATETIME2(0), '2026-05-18T00:00:00'))),
       CONCAT('10.', CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 200, '.', (CONVERT(INT, RIGHT(c.CustomerNo, 6)) * 7) % 250, '.', (CONVERT(INT, RIGHT(c.CustomerNo, 6)) * 13) % 250),
       c.HomeCity,
       c.HomeCountry,
       0,
       'Success',
       CONVERT(INT, RIGHT(c.CustomerNo, 6)) % 25,
       NULL
FROM ftdh.Customers c
INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = CONCAT(N'DEV-NORMAL-', RIGHT(c.CustomerNo, 6))
WHERE c.CustomerNo LIKE N'USR-N-%';

;WITH bnum AS
(
    SELECT 1 AS n
    UNION ALL
    SELECT 2
)
INSERT INTO ftdh.Beneficiaries
(
    CustomerId, BeneficiaryName, BeneficiaryBankId, BeneficiaryAccountNoMasked,
    BeneficiaryIban, AddedAt, IsNewForCustomer, BeneficiaryStatus, RelationshipLabel
)
SELECT c.CustomerId,
       CONCAT(N'Demo Beneficiary ', RIGHT(c.CustomerNo, 6), N'-', bnum.n),
       CASE (CONVERT(INT, RIGHT(c.CustomerNo, 6)) + bnum.n) % 6
           WHEN 0 THEN @BankAlpha
           WHEN 1 THEN @BankBeta
           WHEN 2 THEN @BankGamma
           WHEN 3 THEN @BankDelta
           WHEN 4 THEN @BankEpsilon
           ELSE @BankWallet
       END,
       CONCAT(N'****', RIGHT('0000' + CONVERT(VARCHAR(4), (CONVERT(INT, RIGHT(c.CustomerNo, 6)) * 10 + bnum.n) % 10000), 4)),
       CONCAT(N'PK36BENNORMAL0000', RIGHT('0000000000' + CONVERT(VARCHAR(10), CONVERT(INT, RIGHT(c.CustomerNo, 6)) * 10 + bnum.n), 10)),
       DATEADD(DAY, -(30 + ((CONVERT(INT, RIGHT(c.CustomerNo, 6)) + bnum.n) % 320)), @Now),
       0,
       'Active',
       CASE WHEN bnum.n = 1 THEN N'Utility' ELSE N'Personal' END
FROM ftdh.Customers c
CROSS JOIN bnum
WHERE c.CustomerNo LIKE N'USR-N-%';

;WITH txnNums AS
(
    SELECT *
    FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15)) v(n)
)
INSERT INTO ftdh.Transactions
(
    TransactionRef, TransactionType, Direction, Channel, OriginatorCustomerId,
    OriginatorAccountId, OriginatorBankId, BeneficiaryId, BeneficiaryName,
    BeneficiaryAccountNoMasked, BeneficiaryIban, BeneficiaryBankId, Amount,
    Currency, TransactionAt, Status, ResponseCode, Narration, DeviceId, SessionId,
    IsNewBeneficiary, IsLateNight, IsHighValue, IsAfterOtpFailures,
    IsDormantAccountActivity, IsUnusualGeo, IsStructuredTransfer,
    IsSameDeviceNetwork, ScenarioCode
)
SELECT CONCAT(N'TXN-N-', RIGHT(c.CustomerNo, 6), N'-', RIGHT('00' + CONVERT(VARCHAR(2), txnNums.n), 2)),
       'IBFT',
       'Outgoing',
       CASE WHEN txnNums.n % 4 = 0 THEN 'InternetBanking' ELSE 'MobileApp' END,
       c.CustomerId,
       a.AccountId,
       a.BankId,
       b.BeneficiaryId,
       b.BeneficiaryName,
       b.BeneficiaryAccountNoMasked,
       b.BeneficiaryIban,
       b.BeneficiaryBankId,
       CONVERT(DECIMAL(18,2), 500 + (ABS(CHECKSUM(CONCAT('amt-', c.CustomerId, '-', txnNums.n))) % 95000)),
       'PKR',
       DATEADD(MINUTE, -((CONVERT(INT, RIGHT(c.CustomerNo, 6)) * txnNums.n * 37) % 120000), @Now),
       'Success',
       '00',
       N'Normal synthetic IBFT.',
       d.DeviceId,
       s.SessionId,
       0, 0, 0, 0, 0, 0, 0, 0,
       N'NORMAL'
FROM ftdh.Customers c
INNER JOIN ftdh.Accounts a ON a.CustomerId = c.CustomerId
INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = CONCAT(N'DEV-NORMAL-', RIGHT(c.CustomerNo, 6))
CROSS JOIN txnNums
CROSS APPLY
(
    SELECT TOP (1) s1.SessionId
    FROM ftdh.UserDeviceSessions s1
    WHERE s1.CustomerId = c.CustomerId
      AND s1.DeviceId = d.DeviceId
    ORDER BY s1.LoginAt DESC
) s
CROSS APPLY
(
    SELECT TOP (1) b1.*
    FROM ftdh.Beneficiaries b1
    WHERE b1.CustomerId = c.CustomerId
    ORDER BY ABS(CHECKSUM(CONCAT(c.CustomerId, '-', txnNums.n, '-', b1.BeneficiaryId)))
) b
WHERE c.CustomerNo LIKE N'USR-N-%';

INSERT INTO ftdh.Transactions
(
    TransactionRef, TransactionType, Direction, Channel, OriginatorCustomerId,
    OriginatorAccountId, OriginatorBankId, BeneficiaryId, BeneficiaryName,
    BeneficiaryAccountNoMasked, BeneficiaryIban, BeneficiaryBankId, Amount,
    Currency, TransactionAt, Status, ResponseCode, Narration, DeviceId, SessionId,
    IsNewBeneficiary, IsLateNight, IsHighValue, IsAfterOtpFailures,
    IsDormantAccountActivity, IsUnusualGeo, IsStructuredTransfer,
    IsSameDeviceNetwork, ScenarioCode
)
SELECT v.TransactionRef, 'IBFT', 'Outgoing', v.Channel, c.CustomerId,
       a.AccountId, a.BankId, b.BeneficiaryId, b.BeneficiaryName,
       b.BeneficiaryAccountNoMasked, b.BeneficiaryIban, b.BeneficiaryBankId,
       v.Amount, 'PKR', v.TransactionAt, 'Success', '00', v.Narration,
       d.DeviceId, s.SessionId, v.IsNewBeneficiary, v.IsLateNight,
       v.IsHighValue, v.IsAfterOtpFailures, v.IsDormantAccountActivity,
       v.IsUnusualGeo, v.IsStructuredTransfer, v.IsSameDeviceNetwork,
       v.ScenarioCode
FROM
(
    VALUES
    (N'TXN-PHISH-001', N'USR-1001', N'DEV-PHISH-ANDROID-01', CONVERT(DATETIME2(0), '2026-05-16T22:44:00'), 'MobileApp', CONVERT(DECIMAL(18,2), 125000.00), N'Phishing link reported; new beneficiary and VPN session.', 1, 1, 1, 0, 0, 1, 0, 0, N'PHISHING_1IBFT'),
    (N'TXN-ATO-002', N'USR-1002', N'DEV-ATO-ANDROID-01', CONVERT(DATETIME2(0), '2026-05-14T12:05:00'), 'MobileApp', CONVERT(DECIMAL(18,2), 220000.00), N'Account takeover indicators after password reset and SIM change.', 1, 0, 1, 0, 0, 1, 0, 0, N'ACCOUNT_TAKEOVER'),
    (N'TXN-GEO-004', N'USR-1004', N'DEV-AYESHA-VPN-01', CONVERT(DATETIME2(0), '2026-05-13T02:15:00'), 'InternetBanking', CONVERT(DECIMAL(18,2), 150000.00), N'Foreign VPN login from unusual country.', 1, 1, 1, 0, 0, 1, 0, 0, N'UNUSUAL_DEVICE_IP_LOCATION'),
    (N'TXN-DORMANT-006', N'USR-1006', N'DEV-IMRAN-KNOWN', CONVERT(DATETIME2(0), '2026-05-11T10:26:00'), 'MobileApp', CONVERT(DECIMAL(18,2), 75000.00), N'Dormant account suddenly active after long inactivity.', 1, 0, 1, 0, 1, 0, 0, 0, N'DORMANT_ACCOUNT_ACTIVE'),
    (N'TXN-NIGHT-007', N'USR-1007', N'DEV-FARAH-KNOWN', CONVERT(DATETIME2(0), '2026-05-17T03:17:00'), 'MobileApp', CONVERT(DECIMAL(18,2), 450000.00), N'Late-night high-value transfer to newly added beneficiary.', 1, 1, 1, 0, 0, 0, 0, 0, N'LATE_NIGHT_HIGH_VALUE'),
    (N'TXN-OTP-008', N'USR-1008', N'DEV-OMAR-OTP-01', CONVERT(DATETIME2(0), '2026-05-16T21:37:00'), 'MobileApp', CONVERT(DECIMAL(18,2), 98000.00), N'Five failed OTP attempts followed by verified OTP and IBFT.', 1, 0, 1, 1, 0, 0, 0, 0, N'OTP_FAIL_THEN_SUCCESS')
) v(TransactionRef, CustomerNo, DeviceFingerprint, TransactionAt, Channel, Amount, Narration,
    IsNewBeneficiary, IsLateNight, IsHighValue, IsAfterOtpFailures,
    IsDormantAccountActivity, IsUnusualGeo, IsStructuredTransfer,
    IsSameDeviceNetwork, ScenarioCode)
INNER JOIN ftdh.Customers c ON c.CustomerNo = v.CustomerNo
INNER JOIN ftdh.Accounts a ON a.CustomerId = c.CustomerId
INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = v.DeviceFingerprint
CROSS APPLY
(
    SELECT TOP (1) s1.SessionId
    FROM ftdh.UserDeviceSessions s1
    WHERE s1.CustomerId = c.CustomerId
      AND s1.DeviceId = d.DeviceId
    ORDER BY ABS(DATEDIFF(SECOND, s1.LoginAt, v.TransactionAt))
) s
CROSS APPLY
(
    SELECT TOP (1) b1.*
    FROM ftdh.Beneficiaries b1
    WHERE b1.CustomerId = c.CustomerId
    ORDER BY b1.AddedAt DESC
) b;

SET @i = 1;
WHILE @i <= 12
BEGIN
    INSERT INTO ftdh.Transactions
    (
        TransactionRef, TransactionType, Direction, Channel, OriginatorCustomerId,
        OriginatorAccountId, OriginatorBankId, BeneficiaryId, BeneficiaryName,
        BeneficiaryAccountNoMasked, BeneficiaryIban, BeneficiaryBankId, Amount,
        Currency, TransactionAt, Status, ResponseCode, Narration, DeviceId, SessionId,
        IsNewBeneficiary, IsLateNight, IsHighValue, IsAfterOtpFailures,
        IsDormantAccountActivity, IsUnusualGeo, IsStructuredTransfer,
        IsSameDeviceNetwork, ScenarioCode
    )
    SELECT CONCAT(N'TXN-SMURF-003-', RIGHT('00' + CONVERT(VARCHAR(2), @i), 2)),
           'IBFT', 'Outgoing', 'MobileApp', c.CustomerId, a.AccountId, a.BankId,
           b.BeneficiaryId, b.BeneficiaryName, b.BeneficiaryAccountNoMasked,
           b.BeneficiaryIban, b.BeneficiaryBankId, 24500.00, 'PKR',
           DATEADD(MINUTE, @i * 3, CONVERT(DATETIME2(0), '2026-05-15T18:00:00')),
           'Success', '00', N'Multiple small transfer pattern below threshold.',
           d.DeviceId, s.SessionId, 1, 0, 0, 0, 0, 0, 1, 0,
           N'MULTIPLE_SMALL_TRANSFERS'
    FROM ftdh.Customers c
    INNER JOIN ftdh.Accounts a ON a.CustomerId = c.CustomerId
    INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = N'DEV-BILAL-KNOWN'
    CROSS APPLY
    (
        SELECT TOP (1) s1.SessionId
        FROM ftdh.UserDeviceSessions s1
        WHERE s1.CustomerId = c.CustomerId AND s1.DeviceId = d.DeviceId
        ORDER BY s1.LoginAt DESC
    ) s
    CROSS APPLY
    (
        SELECT b1.*
        FROM
        (
            SELECT b2.*, ROW_NUMBER() OVER (ORDER BY b2.BeneficiaryId) AS rn
            FROM ftdh.Beneficiaries b2
            WHERE b2.CustomerId = c.CustomerId
        ) b1
        WHERE b1.rn = ((@i - 1) % 3) + 1
    ) b
    WHERE c.CustomerNo = N'USR-1003';

    SET @i += 1;
END;

SET @Link = 0;
WHILE @Link <= 6
BEGIN
    SET @SharedCustomerNo =
        CASE @Link
            WHEN 0 THEN N'USR-1005'
            WHEN 1 THEN N'USR-1011'
            WHEN 2 THEN N'USR-1012'
            WHEN 3 THEN N'USR-1013'
            WHEN 4 THEN N'USR-1014'
            WHEN 5 THEN N'USR-1015'
            ELSE N'USR-1016'
        END;

    INSERT INTO ftdh.Transactions
    (
        TransactionRef, TransactionType, Direction, Channel, OriginatorCustomerId,
        OriginatorAccountId, OriginatorBankId, BeneficiaryId, BeneficiaryName,
        BeneficiaryAccountNoMasked, BeneficiaryIban, BeneficiaryBankId, Amount,
        Currency, TransactionAt, Status, ResponseCode, Narration, DeviceId, SessionId,
        IsNewBeneficiary, IsLateNight, IsHighValue, IsAfterOtpFailures,
        IsDormantAccountActivity, IsUnusualGeo, IsStructuredTransfer,
        IsSameDeviceNetwork, ScenarioCode
    )
    SELECT CASE WHEN @Link = 0 THEN N'TXN-DEVICE-005' ELSE CONCAT(N'TXN-DEVICE-005-LINK-', RIGHT('00' + CONVERT(VARCHAR(2), @Link), 2)) END,
           'IBFT', 'Outgoing', 'MobileApp', c.CustomerId, a.AccountId, a.BankId,
           b.BeneficiaryId, b.BeneficiaryName, b.BeneficiaryAccountNoMasked,
           b.BeneficiaryIban, b.BeneficiaryBankId,
           CONVERT(DECIMAL(18,2), 41000 + (@Link * 3500)),
           'PKR',
           DATEADD(MINUTE, @Link * 6, CONVERT(DATETIME2(0), '2026-05-12T14:16:00')),
           'Success', '00', N'Same suspicious device used across multiple accounts.',
           d.DeviceId, s.SessionId, 1, 0, 0, 0, 0, 1, 0, 1,
           N'SAME_DEVICE_MULTI_ACCOUNT'
    FROM ftdh.Customers c
    INNER JOIN ftdh.Accounts a ON a.CustomerId = c.CustomerId
    INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = N'DEV-SHARED-MULE-01'
    CROSS APPLY
    (
        SELECT TOP (1) s1.SessionId
        FROM ftdh.UserDeviceSessions s1
        WHERE s1.CustomerId = c.CustomerId AND s1.DeviceId = d.DeviceId
        ORDER BY s1.LoginAt DESC
    ) s
    CROSS APPLY
    (
        SELECT TOP (1) b1.*
        FROM ftdh.Beneficiaries b1
        WHERE b1.CustomerId = c.CustomerId
        ORDER BY b1.BeneficiaryId DESC
    ) b
    WHERE c.CustomerNo = @SharedCustomerNo;

    SET @Link += 1;
END;

INSERT INTO ftdh.OtpEvents
(
    CustomerId, TransactionId, DeviceId, OtpChannel, EventAt,
    AttemptNo, Status, FailureReason, IpAddress
)
SELECT c.CustomerId, t.TransactionId, d.DeviceId, 'SMS',
       DATEADD(MINUTE, -6 + v.AttemptNo, t.TransactionAt),
       v.AttemptNo,
       CASE WHEN v.AttemptNo <= 5 THEN 'Failed' ELSE 'Verified' END,
       CASE WHEN v.AttemptNo <= 5 THEN N'Incorrect OTP entered.' ELSE NULL END,
       '103.151.43.25'
FROM (VALUES (1),(2),(3),(4),(5),(6)) v(AttemptNo)
INNER JOIN ftdh.Customers c ON c.CustomerNo = N'USR-1008'
INNER JOIN ftdh.Transactions t ON t.TransactionRef = N'TXN-OTP-008'
INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = N'DEV-OMAR-OTP-01';

INSERT INTO ftdh.OtpEvents
(
    CustomerId, TransactionId, DeviceId, OtpChannel, EventAt,
    AttemptNo, Status, FailureReason, IpAddress
)
SELECT c.CustomerId, t.TransactionId, d.DeviceId, 'SMS',
       DATEADD(MINUTE, -2, t.TransactionAt),
       1,
       'Verified',
       NULL,
       '185.203.118.42'
FROM ftdh.Customers c
INNER JOIN ftdh.Transactions t ON t.TransactionRef = N'TXN-PHISH-001'
INNER JOIN ftdh.Devices d ON d.DeviceFingerprint = N'DEV-PHISH-ANDROID-01'
WHERE c.CustomerNo = N'USR-1001';

EXEC ftdh.usp_DetectSuspiciousTransactions
    @MinimumRiskScore = 60,
    @DetectedByAgent = N'FraudTriageAgent';

EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-PHISH-001', @CreatedByAgent = N'FTDHFilingAgent';
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-ATO-002', @CreatedByAgent = N'FTDHFilingAgent';
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-SMURF-003-01', @CreatedByAgent = N'FTDHFilingAgent';
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-GEO-004', @CreatedByAgent = N'FTDHFilingAgent';
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-DEVICE-005', @CreatedByAgent = N'FTDHFilingAgent';
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-DORMANT-006', @CreatedByAgent = N'FTDHFilingAgent';
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-NIGHT-007', @CreatedByAgent = N'FTDHFilingAgent';
EXEC ftdh.usp_CreateFTDHCaseFromTransaction @TransactionRef = N'TXN-OTP-008', @CreatedByAgent = N'FTDHFilingAgent';

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-PHISH-001', 'Maker', N'Maker Officer 1', 'Approved', N'Evidence complete; proceed.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-PHISH-001', 'Checker', N'Checker Officer 1', 'Approved', N'Approved for mock FTDH submission.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-PHISH-001';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-PHISH-001';
SELECT @LienId = lr.LienRequestId FROM ftdh.LienRequests lr INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId WHERE fc.CaseNo = N'FTDH-TXN-PHISH-001';
EXEC ftdh.usp_UpdateLienStatus @LienId, 'FullLienPlaced', 125000.00, NULL;
INSERT INTO ftdh.RecoveryRefunds (CaseId, LienRequestId, RecoveryStatus, RecoveredAmount, RefundedAmount, RefundTransactionRef, RecoveredAt, RefundedAt, Notes)
SELECT fc.CaseId, lr.LienRequestId, 'Refunded', 125000.00, 125000.00, N'RFD-PHISH-001', '2026-05-17T09:30:00', '2026-05-17T10:10:00', N'Full lien recovered and refunded to originator.'
FROM ftdh.FTDHCases fc INNER JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId WHERE fc.CaseNo = N'FTDH-TXN-PHISH-001';
UPDATE ftdh.FTDHCases SET CaseStatus = 'Recovered', CurrentFtdhStatus = N'Recovered funds refunded to originator', UpdatedAt = SYSUTCDATETIME() WHERE CaseNo = N'FTDH-TXN-PHISH-001';

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-ATO-002', 'Maker', N'Maker Officer 2', 'Approved', N'ATO indicators are strong.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-ATO-002', 'Checker', N'Checker Officer 2', 'Approved', N'Proceed and request lien.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-ATO-002';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-ATO-002';
SELECT @LienId = lr.LienRequestId FROM ftdh.LienRequests lr INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId WHERE fc.CaseNo = N'FTDH-TXN-ATO-002';
EXEC ftdh.usp_UpdateLienStatus @LienId, 'PartialLienPlaced', 80000.00, N'Only partial balance was available in beneficiary account.';
INSERT INTO ftdh.RecoveryRefunds (CaseId, LienRequestId, RecoveryStatus, RecoveredAmount, RefundedAmount, RecoveredAt, Notes)
SELECT fc.CaseId, lr.LienRequestId, 'Recovered', 80000.00, 0.00, '2026-05-14T16:40:00', N'Partial amount recovered; remaining exposure escalated.'
FROM ftdh.FTDHCases fc INNER JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId WHERE fc.CaseNo = N'FTDH-TXN-ATO-002';
INSERT INTO ftdh.ComplianceEscalations (CaseId, CustomerId, TransactionId, EscalationType, EscalationReason, EscalationAt, EscalationStatus, Owner)
SELECT fc.CaseId, fc.CustomerId, fc.TransactionId, 'Supervisor', N'Partial lien only; supervisor follow-up required for remaining exposure.', '2026-05-14T17:00:00', 'Open', N'SupervisorQueue'
FROM ftdh.FTDHCases fc WHERE fc.CaseNo = N'FTDH-TXN-ATO-002';

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-SMURF-003-01', 'Maker', N'Maker Officer 3', 'Approved', N'Structuring pattern identified across linked transfers.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-SMURF-003-01', 'Checker', N'Checker Officer 3', 'Approved', N'Approved for FTDH logging.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-SMURF-003-01';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-SMURF-003-01', 294000.00;
SELECT @LienId = lr.LienRequestId FROM ftdh.LienRequests lr INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId WHERE fc.CaseNo = N'FTDH-TXN-SMURF-003-01';
EXEC ftdh.usp_UpdateLienStatus @LienId, 'FailedFundsWithdrawn', 0.00, N'Beneficiary bank reported funds were withdrawn before lien.';
INSERT INTO ftdh.RecoveryRefunds (CaseId, LienRequestId, RecoveryStatus, RecoveredAmount, RefundedAmount, Notes)
SELECT fc.CaseId, lr.LienRequestId, 'Failed', 0.00, 0.00, N'No funds available for recovery.'
FROM ftdh.FTDHCases fc INNER JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId WHERE fc.CaseNo = N'FTDH-TXN-SMURF-003-01';
INSERT INTO ftdh.ComplianceEscalations (CaseId, CustomerId, TransactionId, EscalationType, EscalationReason, EscalationAt, EscalationStatus, Owner)
SELECT fc.CaseId, fc.CustomerId, fc.TransactionId, 'Compliance', N'Multiple small IBFTs to avoid limits; review for mule activity.', '2026-05-15T20:10:00', 'Open', N'ComplianceDesk'
FROM ftdh.FTDHCases fc WHERE fc.CaseNo = N'FTDH-TXN-SMURF-003-01';

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-GEO-004', 'Maker', N'Maker Officer 4', 'Approved', N'Foreign VPN and closed beneficiary account risk.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-GEO-004', 'Checker', N'Checker Officer 4', 'Approved', N'Proceed.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-GEO-004';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-GEO-004';
SELECT @LienId = lr.LienRequestId FROM ftdh.LienRequests lr INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId WHERE fc.CaseNo = N'FTDH-TXN-GEO-004';
EXEC ftdh.usp_UpdateLienStatus @LienId, 'RejectedAccountClosedOrFrozen', 0.00, N'Beneficiary account is closed or frozen at responding bank.';
INSERT INTO ftdh.RecoveryRefunds (CaseId, LienRequestId, RecoveryStatus, RecoveredAmount, RefundedAmount, Notes)
SELECT fc.CaseId, lr.LienRequestId, 'Escalated', 0.00, 0.00, N'Lien rejected by beneficiary bank; compliance follow-up required.'
FROM ftdh.FTDHCases fc INNER JOIN ftdh.LienRequests lr ON lr.CaseId = fc.CaseId WHERE fc.CaseNo = N'FTDH-TXN-GEO-004';

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-DEVICE-005', 'Maker', N'Maker Officer 5', 'Approved', N'Same device across multiple customers.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-DEVICE-005', 'Checker', N'Checker Officer 5', 'Approved', N'Escalate network case after filing.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-DEVICE-005';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-DEVICE-005';
SELECT @LienId = lr.LienRequestId FROM ftdh.LienRequests lr INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId WHERE fc.CaseNo = N'FTDH-TXN-DEVICE-005';
EXEC ftdh.usp_UpdateLienStatus @LienId, 'FullLienPlaced', 41000.00, NULL;
INSERT INTO ftdh.ComplianceEscalations (CaseId, CustomerId, TransactionId, EscalationType, EscalationReason, EscalationAt, EscalationStatus, Owner)
SELECT fc.CaseId, fc.CustomerId, fc.TransactionId, 'Compliance', N'Same suspicious device is linked to seven customer accounts.', '2026-05-12T15:30:00', 'Open', N'ComplianceDesk'
FROM ftdh.FTDHCases fc WHERE fc.CaseNo = N'FTDH-TXN-DEVICE-005';
INSERT INTO ftdh.ComplianceEscalations (CaseId, CustomerId, TransactionId, EscalationType, EscalationReason, EscalationAt, EscalationStatus, Owner)
SELECT fc.CaseId, fc.CustomerId, fc.TransactionId, 'Legal', N'Potential mule network; preserve evidence bundle for legal review.', '2026-05-12T16:00:00', 'Open', N'LegalDesk'
FROM ftdh.FTDHCases fc WHERE fc.CaseNo = N'FTDH-TXN-DEVICE-005';

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-DORMANT-006', 'Maker', N'Maker Officer 6', 'Approved', N'Dormant-account alert requires beneficiary response.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-DORMANT-006', 'Checker', N'Checker Officer 6', 'Approved', N'Approved; later marked false positive.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-DORMANT-006';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-DORMANT-006';
SELECT @LienId = lr.LienRequestId FROM ftdh.LienRequests lr INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId WHERE fc.CaseNo = N'FTDH-TXN-DORMANT-006';
EXEC ftdh.usp_UpdateLienStatus @LienId, 'ReleasedFalsePositive', 0.00, N'Customer confirmed legitimate family-support transaction.';
UPDATE ftdh.FraudAlerts SET AlertStatus = 'FalsePositive' WHERE TransactionId = (SELECT TransactionId FROM ftdh.Transactions WHERE TransactionRef = N'TXN-DORMANT-006');

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-NIGHT-007', 'Maker', N'Maker Officer 7', 'Approved', N'Late-night high-value transfer.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-NIGHT-007', 'Checker', N'Checker Officer 7', 'Approved', N'Approved for FTDH.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-NIGHT-007';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-NIGHT-007';
UPDATE cmp
SET ReceivedAt = '2026-05-16T03:30:00',
    AcknowledgedAt = NULL,
    AcknowledgementDueAt = '2026-05-18T03:30:00',
    Status = 'Received'
FROM ftdh.Complaints cmp
INNER JOIN ftdh.FTDHCases fc ON fc.ComplaintId = cmp.ComplaintId
WHERE fc.CaseNo = N'FTDH-TXN-NIGHT-007';
UPDATE s
SET DueAt = '2026-05-18T03:30:00',
    CompletedAt = NULL,
    Status = 'Breached'
FROM ftdh.SlaEvents s
INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = s.CaseId
WHERE fc.CaseNo = N'FTDH-TXN-NIGHT-007';

EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-OTP-008', 'Maker', N'Maker Officer 8', 'Approved', N'OTP failure pattern is clear.';
EXEC ftdh.usp_RecordMakerCheckerDecision N'FTDH-TXN-OTP-008', 'Checker', N'Checker Officer 8', 'Approved', N'Approved.';
EXEC ftdh.usp_SubmitMockFTDHLogDispute N'FTDH-TXN-OTP-008';
EXEC ftdh.usp_RequestLien N'FTDH-TXN-OTP-008';
SELECT @LienId = lr.LienRequestId FROM ftdh.LienRequests lr INNER JOIN ftdh.FTDHCases fc ON fc.CaseId = lr.CaseId WHERE fc.CaseNo = N'FTDH-TXN-OTP-008';
EXEC ftdh.usp_UpdateLienStatus @LienId, 'PartialLienPlaced', 50000.00, N'Partial funds available after beneficiary withdrawals.';

EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-PHISH-001';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-ATO-002';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-SMURF-003-01';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-GEO-004';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-DEVICE-005';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-DORMANT-006';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-NIGHT-007';
EXEC ftdh.usp_TrackMockFTDHDisputeOnToList N'FTDH-TXN-OTP-008';

EXEC ftdh.usp_CheckSlaEscalations @AsOf = '2026-05-18T12:00:00';

SELECT
    (SELECT COUNT(*) FROM ftdh.Customers) AS CustomerCount,
    (SELECT COUNT(*) FROM ftdh.Accounts) AS AccountCount,
    (SELECT COUNT(*) FROM ftdh.Transactions) AS TransactionCount,
    (SELECT COUNT(*) FROM ftdh.FraudAlerts) AS FraudAlertCount,
    (SELECT COUNT(*) FROM ftdh.FTDHCases) AS FTDHCaseCount,
    (SELECT COUNT(*) FROM ftdh.LienRequests) AS LienRequestCount,
    (SELECT COUNT(*) FROM ftdh.ComplianceEscalations) AS EscalationCount;
GO
