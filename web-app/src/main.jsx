import React, { useEffect, useMemo, useState } from "react";
import { createRoot } from "react-dom/client";
import {
  AlertTriangle,
  ArrowLeft,
  BadgeCheck,
  Banknote,
  Building2,
  CheckCircle2,
  ChevronRight,
  CircleDollarSign,
  Database,
  FileCheck2,
  FileSearch,
  FileText,
  Fingerprint,
  Loader2,
  RefreshCcw,
  Route,
  Search,
  ShieldAlert,
  ShieldCheck,
  UserRound,
  Users,
  Workflow,
  X,
} from "lucide-react";
import "./styles.css";

const API_BASE = import.meta.env.VITE_FTDH_API_BASE || "http://127.0.0.1:8791";

function formatMoney(value) {
  return `PKR ${Number(value || 0).toLocaleString("en-US")}`;
}

function formatDate(value) {
  if (!value) return "-";
  return new Date(value).toLocaleString();
}

function compactDate(value) {
  if (!value) return "-";
  return new Date(value).toLocaleDateString();
}

function hoursSince(value) {
  if (!value) return null;
  const hours = (Date.now() - new Date(value).getTime()) / 36e5;
  return Number.isFinite(hours) ? Math.max(0, hours) : null;
}

function timePressure(value) {
  const hours = hoursSince(value);
  if (hours === null) return { label: "-", tone: "neutral", detail: "No timestamp" };
  if (hours < 2) return { label: `${Math.round(hours * 60)}m`, tone: "critical", detail: "Lien window active" };
  if (hours < 24) return { label: `${Math.round(hours)}h`, tone: "high", detail: "Same-day action" };
  if (hours < 72) return { label: `${Math.round(hours / 24)}d`, tone: "medium", detail: "Follow-up due" };
  return { label: `${Math.round(hours / 24)}d`, tone: "neutral", detail: "Historical" };
}

function riskScoreValue(value) {
  const score = Number(value || 0);
  return Math.max(0, Math.min(100, score));
}

async function fetchJson(path, options) {
  const response = await fetch(`${API_BASE}${path}`, options);
  const data = await response.json();
  if (!response.ok) {
    throw new Error(data.error || "Request failed");
  }
  return data;
}

function riskTone(value) {
  const normalized = String(value || "").toLowerCase();
  if (normalized === "critical") return "critical";
  if (normalized === "high") return "high";
  if (normalized === "medium") return "medium";
  if (normalized === "low") return "low";
  return "neutral";
}

function lienTone(value) {
  const status = String(value || "").toLowerCase();
  if (status === "fulllienplaced") return "low";
  if (status === "partiallienplaced" || status === "requested" || status === "pending") return "medium";
  if (status === "failedfundswithdrawn" || status === "rejectedaccountclosedorfrozen") return "critical";
  if (status === "releasedfalsepositive") return "low";
  return "neutral";
}

function StatusPill({ children, tone = "neutral" }) {
  return <span className={`pill pill-${tone}`}>{children || "None"}</span>;
}

function Metric({ icon: Icon, label, value, tone = "neutral" }) {
  return (
    <section className={`metric metric-${tone}`}>
      <span className="metric-icon">
        <Icon size={18} />
      </span>
      <div>
        <span>{label}</span>
        <strong>{value}</strong>
      </div>
    </section>
  );
}

function AgentBriefList({ title, items, emptyText }) {
  const rows = Array.isArray(items) ? items.filter(Boolean) : [];

  return (
    <div className="agent-section">
      <h3>{title}</h3>
      {rows.length ? (
        <ul>
          {rows.map((item, index) => (
            <li key={`${title}-${index}`}>{item}</li>
          ))}
        </ul>
      ) : (
        <p>{emptyText}</p>
      )}
    </div>
  );
}

function AgentRunPanel({ result, loading, error }) {
  if (!result && !loading && !error) return null;

  const finding = result?.finding || result?.summary || "No finding returned by the agent.";
  const actionsTaken = Array.isArray(result?.actionsTaken) ? result.actionsTaken : [];
  const nextSteps = Array.isArray(result?.nextSteps) && result.nextSteps.length
    ? result.nextSteps
    : result?.recommendedNextAction
      ? [result.recommendedNextAction]
      : [];
  const riskFlags = Array.isArray(result?.riskFlags) ? result.riskFlags : [];

  return (
    <section className="panel agent-panel">
      <div className="panel-heading">
        <div>
          <span className="kicker">LLM Agent</span>
          <h2>{loading ? "Agent Running" : "Agent Decision"}</h2>
        </div>
        {loading ? <Loader2 className="spin" size={20} /> : <Workflow size={20} />}
      </div>

      {error ? <div className="agent-error">{error}</div> : null}

      {loading ? (
        <div className="agent-loading">
          <p>The LLM is choosing tools, executing them, and preparing an officer brief.</p>
        </div>
      ) : null}

      {result ? (
        <div className="agent-result">
          <div className="agent-result-head">
            <StatusPill tone={riskTone(result.riskLevel)}>{result.riskLevel || "Unknown"}</StatusPill>
            <span>{result.mode || "agent run"}</span>
          </div>
          <div className="agent-brief-grid">
            <div className="agent-section agent-section-wide">
              <h3>FINDING</h3>
              <p>{finding}</p>
              {Array.isArray(result.keyFindings) && result.keyFindings.length ? (
                <div className="agent-findings">
                  {result.keyFindings.map((item, index) => (
                    <span key={`${item}-${index}`}>{item}</span>
                  ))}
                </div>
              ) : null}
            </div>
            <AgentBriefList
              title="ACTIONS TAKEN"
              items={actionsTaken}
              emptyText="No tool action was reported. Open the trace before treating this as complete."
            />
            <AgentBriefList
              title="NEXT STEPS"
              items={nextSteps}
              emptyText="No next step returned."
            />
            <AgentBriefList
              title="RISK FLAGS"
              items={riskFlags}
              emptyText="No risk flag returned."
            />
          </div>
          <div className="agent-meta">
            {Array.isArray(result.references) && result.references.length ? (
              <small>References: {result.references.join(", ")}</small>
            ) : null}
            {result.runFile ? <small>Trace: {result.runFile}</small> : null}
          </div>
        </div>
      ) : null}
    </section>
  );
}

function ChartCard({ title, data }) {
  const entries = Object.entries(data || {})
    .filter(([, value]) => Number(value || 0) > 0)
    .sort((a, b) => Number(b[1] || 0) - Number(a[1] || 0))
    .slice(0, 6);
  const max = Math.max(...entries.map(([, value]) => Number(value || 0)), 1);

  return (
    <section className="chart-card">
      <div className="chart-heading">
        <h2>{title}</h2>
        <span>{entries.reduce((total, [, value]) => total + Number(value || 0), 0)}</span>
      </div>
      <div className="bar-list">
        {entries.length ? entries.map(([label, value]) => (
          <div className="bar-row" key={`${title}-${label}`}>
            <span>{label}</span>
            <div className="bar-track">
              <div className="bar-fill" style={{ width: `${Math.max(8, (Number(value) / max) * 100)}%` }} />
            </div>
            <strong>{value}</strong>
          </div>
        )) : <div className="empty-state">No chart data.</div>}
      </div>
    </section>
  );
}

function DashboardCharts({ overview }) {
  const distributions = overview?.distributions || {};
  return (
    <section className="chart-grid">
      <ChartCard title="Risk Severity" data={distributions.severity} />
      <ChartCard title="Lien Status" data={distributions.lienStatus} />
      <ChartCard title="Scenario Mix" data={distributions.scenario} />
    </section>
  );
}

function Header({ overview, loading, onRefresh }) {
  return (
    <header className="topbar">
      <div className="brand">
        <div className="brand-mark">
          <ShieldCheck size={23} />
        </div>
        <div>
          <h1>FTDH Compliance Workstation</h1>
          <p>Fast user investigation, mocked FTDH filing, lien lookup, and report generation</p>
        </div>
      </div>
      <div className="top-actions">
        <div className="system-chip">
          <Database size={15} />
          {overview ? "Tools connected" : "Connecting"}
        </div>
        <div className={`system-chip ${overview?.llm?.hasApiKey ? "ready" : "muted"}`}>
          <Workflow size={15} />
          {overview?.llm?.hasApiKey ? "LLM agent active" : "LLM missing"}
        </div>
        <button className="icon-button" onClick={onRefresh} disabled={loading} title="Refresh data">
          {loading ? <Loader2 className="spin" size={18} /> : <RefreshCcw size={18} />}
        </button>
      </div>
    </header>
  );
}

function UserList({ users, selectedCustomerNo, search, setSearch, fraudOnly, setFraudOnly, onSelect, loading }) {
  return (
    <aside className="user-list panel">
      <div className="panel-heading">
        <div>
          <span className="kicker">Users</span>
          <h2>IBFT Customers</h2>
        </div>
        {loading ? <Loader2 className="spin" size={18} /> : <Users size={20} />}
      </div>

      <label className="search-box">
        <Search size={17} />
        <input
          value={search}
          onChange={(event) => setSearch(event.target.value)}
          placeholder="Search user, name, phone"
        />
      </label>

      <label className="toggle-row">
        <input
          type="checkbox"
          checked={fraudOnly}
          onChange={(event) => setFraudOnly(event.target.checked)}
        />
        Show fraud/FTDH users only
      </label>

      <div className="user-rows">
        {users.map((user) => {
          const active = user.CustomerNo === selectedCustomerNo;
          const hasExposure = Number(user.RemainingExposure || 0) > 0;
          return (
            <button
              className={`user-row ${active ? "active" : ""}`}
              key={user.CustomerNo}
              onClick={() => onSelect(user.CustomerNo)}
            >
              <span className="avatar">
                <UserRound size={18} />
              </span>
              <span className="user-copy">
                <strong>{user.CustomerNo}</strong>
                <small>{user.FullName}</small>
                <small>{user.HomeCity} | {user.KycRiskLevel}</small>
              </span>
              <span className="user-tags">
                {user.FraudAlertCount ? <StatusPill tone={riskTone(user.HighestSeverity)}>{user.HighestSeverity}</StatusPill> : null}
                {user.FTDHCaseCount ? <StatusPill tone="medium">{user.FTDHCaseCount} FTDH</StatusPill> : null}
                {hasExposure ? <StatusPill tone="critical">Exposure</StatusPill> : null}
              </span>
              <ChevronRight size={17} />
            </button>
          );
        })}
      </div>
    </aside>
  );
}

function AccountPanel({ data }) {
  const accounts = data?.accounts || [];

  return (
    <section className="panel">
      <div className="panel-heading tight">
        <h2>Accounts</h2>
        <Banknote size={20} />
      </div>
      <div className="account-grid">
        {accounts.map((account) => (
          <div className="account-card" key={account.AccountId}>
            <div>
              <strong>{account.BankName}</strong>
              <span>{account.AccountNoMasked} | {account.AccountType}</span>
              <span>{account.BranchName || "Branch not captured"}{account.BranchCity ? `, ${account.BranchCity}` : ""}</span>
            </div>
            <StatusPill tone={account.AccountStatus === "Active" ? "low" : "high"}>{account.AccountStatus}</StatusPill>
            <div className="account-money">
              <span>Balance</span>
              <strong>{formatMoney(account.Balance)}</strong>
            </div>
            <small>{account.Iban}</small>
          </div>
        ))}
      </div>
    </section>
  );
}

function FtdhContext({ data }) {
  const cases = data?.cases || [];
  const liens = data?.lienHistory || [];

  return (
    <section className="panel">
      <div className="panel-heading tight">
        <h2>FTDH And Lien Context</h2>
        <FileSearch size={20} />
      </div>
      <div className="context-list">
        {cases.length ? cases.map((item) => (
          <div className="context-row" key={item.CaseNo}>
            <div>
              <strong>{item.CaseNo}</strong>
              <span>{item.CaseStatus} | {item.CurrentFtdhStatus}</span>
            </div>
            <StatusPill tone={riskTone(item.Priority)}>{item.Priority}</StatusPill>
          </div>
        )) : <div className="empty-state">No FTDH case logged for this user.</div>}
      </div>

      <div className="context-list">
        {liens.length ? liens.map((item) => (
          <div className="context-row" key={`${item.CaseNo}-${item.TransactionRef}`}>
            <div>
              <strong>{item.LienStatus}</strong>
              <span>{item.TransactionRef} | lien {formatMoney(item.LienAmount)} | refunded {formatMoney(item.RefundedAmount)}</span>
            </div>
            <StatusPill tone={item.LienStatus === "FullLienPlaced" ? "low" : "high"}>{item.RecoveryStatus || "Pending"}</StatusPill>
          </div>
        )) : <div className="empty-state">No lien history found.</div>}
      </div>
    </section>
  );
}

function transactionRouteLabel(item) {
  const origin = [item.OriginatingBank, item.OriginatorBranchName].filter(Boolean).join(" / ");
  const destination = [item.BeneficiaryBank, item.BeneficiaryBranchName].filter(Boolean).join(" / ");
  return `${origin || "Origin not captured"} -> ${destination || "Destination not captured"}`;
}

function UserTransactionTrail({ transactions, runningRef, onGenerateReport, onViewReport }) {
  const ordered = [...transactions]
    .sort((a, b) => new Date(a.TransactionAt).getTime() - new Date(b.TransactionAt).getTime())
    .slice(-14);

  return (
    <section className="panel user-trail-panel">
      <div className="panel-heading">
        <div>
          <span className="kicker">User Transaction Trail</span>
          <h2>Timeline Before And After Suspicion</h2>
        </div>
        <Route size={21} />
      </div>
      <div className="user-trail">
        {ordered.length ? ordered.map((item) => {
          const suspicious = Boolean(item.AlertNo || item.FTDHCaseNo);
          const running = runningRef === item.TransactionRef;
          return (
            <div className={`trail-card ${suspicious ? "trail-card-alert" : ""}`} key={`trail-${item.TransactionRef}`}>
              <div className="trail-time">
                <strong>{compactDate(item.TransactionAt)}</strong>
                <span>{item.TransactionMedium || item.Channel}</span>
              </div>
              <div className="trail-main">
                <div className="trail-title-row">
                  <strong>{item.TransactionRef}</strong>
                  <StatusPill tone={suspicious ? riskTone(item.AlertSeverity) : "neutral"}>
                    {suspicious ? item.AlertSeverity || "FTDH" : item.Status}
                  </StatusPill>
                </div>
                <p>{transactionRouteLabel(item)}</p>
                <span>{item.BeneficiaryName} | {formatMoney(item.Amount)} | {item.EntryMode || item.InstrumentType}</span>
                <span>{item.Rrn ? `RRN ${item.Rrn}` : "RRN -"}{item.Stan ? ` | STAN ${item.Stan}` : ""}</span>
                {item.FraudReasonSummary ? <small>{item.FraudReasonSummary}</small> : null}
              </div>
              <div className="trail-actions">
                <button
                  className="secondary-button"
                  onClick={() => onViewReport(item.TransactionRef)}
                  disabled={!suspicious || running}
                >
                  <FileText size={15} />
                  View Report
                </button>
                <button
                  className="primary-button"
                  onClick={() => onGenerateReport(item.TransactionRef)}
                  disabled={!suspicious || running}
                >
                  {running ? <Loader2 className="spin" size={15} /> : <FileCheck2 size={15} />}
                  {item.FTDHCaseNo ? "Update FTDH" : "Log FTDH"}
                </button>
              </div>
            </div>
          );
        }) : <div className="empty-state">No transactions found for this user.</div>}
      </div>
    </section>
  );
}

function TransactionTable({ transactions, runningRef, onGenerateReport, onViewReport }) {
  return (
    <section className="panel transaction-panel">
      <div className="panel-heading">
        <div>
          <span className="kicker">Fraudulent IBFT</span>
          <h2>Transactions And Filing Action</h2>
        </div>
        <ShieldAlert size={21} />
      </div>
      <div className="table-wrap">
        <table>
          <thead>
            <tr>
              <th>Transaction</th>
              <th>Amount</th>
              <th>Beneficiary</th>
              <th>Risk</th>
              <th>FTDH</th>
              <th>Lien</th>
              <th>Action</th>
            </tr>
          </thead>
          <tbody>
            {transactions.map((item) => {
              const fraudulent = Boolean(item.AlertNo || item.FTDHCaseNo);
              const running = runningRef === item.TransactionRef;
              return (
                <tr className={fraudulent ? "fraud-row" : ""} key={item.TransactionRef}>
                  <td>
                    <strong>{item.TransactionRef}</strong>
                    <small>{formatDate(item.TransactionAt)}</small>
                    <small>{item.TransactionMedium || item.Channel} | {item.Direction}</small>
                    <small>{item.EntryMode || item.InstrumentType}</small>
                  </td>
                  <td>{formatMoney(item.Amount)}</td>
                  <td>
                    <strong>{item.BeneficiaryName}</strong>
                    <small>{item.BeneficiaryBank} | {item.BeneficiaryBranchName || "Branch not captured"}</small>
                    <small>{item.BeneficiaryAccountNoMasked}</small>
                    <small>{item.Rrn ? `RRN ${item.Rrn}` : ""}{item.Stan ? ` | STAN ${item.Stan}` : ""}</small>
                  </td>
                  <td>
                    {fraudulent ? (
                      <>
                        <StatusPill tone={riskTone(item.AlertSeverity)}>{item.AlertSeverity}</StatusPill>
                        <small>{item.FraudReasonSummary}</small>
                      </>
                    ) : (
                      <StatusPill tone="neutral">Normal</StatusPill>
                    )}
                  </td>
                  <td>
                    <strong>{item.FTDHCaseNo || "Not logged"}</strong>
                    <small>{item.FTDHCaseStatus || "Ready if suspicious"}</small>
                  </td>
                  <td>
                    <strong>{item.LienStatus || "No lien"}</strong>
                    <small>{formatMoney(item.LienAmount)}</small>
                  </td>
                  <td>
                    <div className="button-stack">
                      <button
                        className="secondary-button"
                        onClick={() => onViewReport(item.TransactionRef)}
                        disabled={!fraudulent || running}
                      >
                        <FileText size={16} />
                        View Report
                      </button>
                      <button
                        className="primary-button"
                        onClick={() => onGenerateReport(item.TransactionRef)}
                        disabled={!fraudulent || running}
                      >
                        {running ? <Loader2 className="spin" size={16} /> : <FileCheck2 size={16} />}
                        {item.FTDHCaseNo ? "Update Report" : "Log FTDH"}
                      </button>
                    </div>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </section>
  );
}

function AllTransactions({ transactions, runningRef, onGenerateReport, onViewReport }) {
  return (
    <section className="panel">
      <div className="panel-heading tight">
        <h2>All User Transactions</h2>
        <Database size={20} />
      </div>
      <div className="mini-table">
        {transactions.slice(0, 20).map((item) => {
          const suspicious = Boolean(item.AlertNo || item.FTDHCaseNo);
          const running = runningRef === item.TransactionRef;
          return (
            <div className="mini-row transaction-mini-row" key={`all-${item.TransactionRef}`}>
              <span>
                <strong>{item.TransactionRef}</strong>
                <small>{compactDate(item.TransactionAt)} | {item.TransactionMedium || item.Channel}</small>
                <small>{item.BeneficiaryBank} | {item.BeneficiaryBranchName || "Destination branch missing"}</small>
              </span>
              <span>{formatMoney(item.Amount)}</span>
              <StatusPill tone={suspicious ? riskTone(item.AlertSeverity) : "neutral"}>
                {suspicious ? item.AlertSeverity || "FTDH" : item.Status}
              </StatusPill>
              <div className="mini-actions">
                <button
                  className="secondary-button"
                  onClick={() => onViewReport(item.TransactionRef)}
                  disabled={!suspicious || running}
                >
                  <FileText size={15} />
                  Report
                </button>
                <button
                  className="primary-button"
                  onClick={() => onGenerateReport(item.TransactionRef)}
                  disabled={!suspicious || running}
                >
                  {running ? <Loader2 className="spin" size={15} /> : <FileCheck2 size={15} />}
                  FTDH
                </button>
              </div>
            </div>
          );
        })}
      </div>
    </section>
  );
}

function UserTransactionsTable({ transactions, runningRef, agentRunningRef, onGenerateReport, onViewReport, onRunAgentWorkflow }) {
  const rows = [...transactions].sort((a, b) => new Date(b.TransactionAt).getTime() - new Date(a.TransactionAt).getTime());

  return (
    <section className="panel transaction-panel">
      <div className="panel-heading">
        <div>
          <span className="kicker">Selected User</span>
          <h2>All Transactions</h2>
        </div>
        <Database size={20} />
      </div>
      <div className="table-wrap">
        <table className="simple-table">
          <thead>
            <tr>
              <th>Transaction</th>
              <th>Route</th>
              <th>Amount</th>
              <th>Risk Score</th>
              <th>Time Since</th>
              <th>FTDH / Lien</th>
              <th>Action</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((item) => {
              const suspicious = Boolean(item.AlertNo || item.FTDHCaseNo);
              const running = runningRef === item.TransactionRef;
              const agentRunning = agentRunningRef === item.TransactionRef;
              const score = riskScoreValue(item.RiskScore);
              const scoreTone = score >= 85 ? "critical" : score >= 70 ? "high" : score >= 50 ? "medium" : score > 0 ? "low" : "neutral";
              const pressure = timePressure(item.TransactionAt);
              return (
                <tr className={suspicious ? "fraud-row" : ""} key={`selected-${item.TransactionRef}`}>
                  <td>
                    <strong>{item.TransactionRef}</strong>
                    <small>{formatDate(item.TransactionAt)}</small>
                    <small>{item.TransactionMedium || item.Channel} | {item.EntryMode || item.InstrumentType}</small>
                  </td>
                  <td>
                    <strong>{item.BeneficiaryName}</strong>
                    <small>{transactionRouteLabel(item)}</small>
                    <small>{item.Rrn ? `RRN ${item.Rrn}` : "RRN -"}{item.Stan ? ` | STAN ${item.Stan}` : ""}</small>
                  </td>
                  <td>{formatMoney(item.Amount)}</td>
                  <td>
                    <div className={`risk-score risk-score-${scoreTone}`}>
                      <strong>{score}<small>/100</small></strong>
                      <div className="risk-track">
                        <span style={{ width: `${score}%` }} />
                      </div>
                      <small>{suspicious ? item.AlertSeverity || "Flagged" : "Normal"}</small>
                    </div>
                  </td>
                  <td>
                    <div className={`time-pressure time-pressure-${pressure.tone}`}>
                      <strong>{pressure.label}</strong>
                      <span>{pressure.detail}</span>
                    </div>
                  </td>
                  <td>
                    <StatusPill tone={suspicious ? riskTone(item.AlertSeverity) : "neutral"}>
                      {suspicious ? item.AlertSeverity || "Flagged" : item.Status}
                    </StatusPill>
                    <small>{item.FTDHCaseNo || (suspicious ? "Ready to log FTDH" : "No FTDH action")}</small>
                    <small>{item.LienStatus || "No lien"} | {formatMoney(item.LienAmount)}</small>
                  </td>
                  <td>
                    <div className="button-stack">
                      <button
                        className="secondary-button"
                        onClick={() => onViewReport(item.TransactionRef)}
                        disabled={!suspicious || running}
                      >
                        <FileText size={15} />
                        Report
                      </button>
                      <button
                        className="primary-button"
                        onClick={() => onGenerateReport(item.TransactionRef)}
                        disabled={!suspicious || running || agentRunning}
                      >
                        {running ? <Loader2 className="spin" size={15} /> : <FileCheck2 size={15} />}
                        {item.FTDHCaseNo ? "Update" : "Log FTDH"}
                      </button>
                      <button
                        className="agent-button"
                        onClick={() => onRunAgentWorkflow(item.TransactionRef)}
                        disabled={!suspicious || running || agentRunning}
                        title="Run the LLM agent to validate, prepare evidence, submit mocked FTDH, request lien, track status, and update the report."
                      >
                        {agentRunning ? <Loader2 className="spin" size={15} /> : <Workflow size={15} />}
                        AI Log FTDH
                      </button>
                    </div>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
        {!rows.length ? <div className="empty-state">No transactions found for this user.</div> : null}
      </div>
    </section>
  );
}

function ReportPanel({ report, onClose }) {
  if (!report) return null;

  const validationFailures = report.report?.validation?.results?.filter((item) => !item.IsValid) || [];

  return (
    <section className="panel report-panel">
      <div className="panel-heading">
        <div>
          <span className="kicker">Generated Report</span>
          <h2>{report.caseNo}</h2>
        </div>
        <button className="icon-button" onClick={onClose} title="Close report">
          <X size={18} />
        </button>
      </div>
      <div className="report-grid">
        <Metric icon={FileCheck2} label="Mock FTDH ID" value={report.externalFtdhDisputeId || "Draft"} tone="good" />
        <Metric icon={CircleDollarSign} label="Lien Amount" value={formatMoney(report.lienAmount)} tone="good" />
        <Metric icon={BadgeCheck} label="Refunded" value={formatMoney(report.refundedAmount)} tone="good" />
      </div>
      <div className="report-summary">
        <p><strong>Status:</strong> {report.caseStatus} | {report.currentFtdhStatus}</p>
        <p><strong>Lien:</strong> {report.lienStatus}</p>
        <p><strong>EFT validation:</strong> {validationFailures.length ? `${validationFailures.length} issue(s)` : "All required fields valid"}</p>
        <p><strong>Saved:</strong> {report.reportFile}</p>
      </div>
    </section>
  );
}

function FundTrailPanel({ summary, fundTrail, transactionRef, runningId, onLogTrailBank }) {
  return (
    <section className="panel fund-trail-panel">
      <div className="panel-heading">
        <div>
          <span className="kicker">Flagged Amount Trail</span>
          <h2>Where The Money Went</h2>
        </div>
        <Route size={21} />
      </div>
      <div className="trail-summary">
        <Metric icon={CircleDollarSign} label="Flagged" value={formatMoney(summary?.flaggedAmount)} />
        <Metric icon={BadgeCheck} label="Located" value={formatMoney(summary?.amountInitiallyLocated)} tone="good" />
        <Metric icon={Route} label="Moved Onward" value={formatMoney(summary?.downstreamMovedAmount)} tone={summary?.downstreamMovedAmount ? "warning" : "good"} />
      </div>
      <div className="fund-hop-list">
        {fundTrail.length ? fundTrail.map((hop) => {
          const canLog = Boolean(hop.CanLogFtdh && !hop.ExternalFtdhDisputeId && hop.ToBank);
          const running = runningId === hop.TrailEventId;
          return (
            <div className={`fund-hop ${canLog ? "fund-hop-action" : ""}`} key={hop.TrailEventId}>
              <div className="hop-number">{hop.HopNo}</div>
              <div className="hop-copy">
                <div className="hop-title">
                  <strong>{formatMoney(hop.Amount)} | {hop.TrailStatus}</strong>
                  <StatusPill tone={canLog ? "high" : hop.ExternalFtdhDisputeId ? "low" : "neutral"}>
                    {canLog ? "Bank FTDH needed" : hop.ExternalFtdhDisputeId ? "FTDH logged" : "No handoff"}
                  </StatusPill>
                </div>
                <span>{hop.FromBank || "Cash/source"} {hop.FromBranch ? `/ ${hop.FromBranch}` : ""} {"to"} {hop.ToBank || hop.ToBeneficiaryName || "Cash withdrawal"} {hop.ToBranch ? `/ ${hop.ToBranch}` : ""}</span>
                <small>{formatDate(hop.EventAt)} | {hop.Channel} | {hop.Notes}</small>
                {hop.ExternalFtdhDisputeId ? <small>FTDH sent: {hop.ExternalFtdhDisputeId}</small> : null}
              </div>
              <button
                className="primary-button"
                onClick={() => onLogTrailBank(transactionRef, hop.TrailEventId)}
                disabled={!canLog || running}
              >
                {running ? <Loader2 className="spin" size={15} /> : <Building2 size={15} />}
                {hop.ExternalFtdhDisputeId ? "Logged" : hop.ToBank ? `Log ${hop.ToBank}` : "No Bank"}
              </button>
            </div>
          );
        }) : <div className="empty-state">No downstream fund trail captured for this transaction.</div>}
      </div>
    </section>
  );
}

function ReportPage({
  report,
  loading,
  error,
  bankRunning,
  trailBankRunningId,
  lienRunningId,
  agentRunningRef,
  agentRun,
  agentError,
  onBack,
  onLogBank,
  onViewReport,
  onLogTrailBank,
  onRequestLien,
  onDecideLien,
  onRunAgentWorkflow,
}) {
  const payload = report?.report;
  const user = payload?.customer || {};
  const transaction = payload?.transaction || {};
  const bank = payload?.bankFtdh || {};
  const trail = payload?.transactionTrail || [];
  const fundTrail = payload?.fundTrail || [];
  const flaggedTrail = payload?.flaggedAmountTrail || {};
  const validationFailures = payload?.validation?.results?.filter((item) => !item.IsValid) || [];
  const liens = payload?.lienRequests || [];
  const apiCalls = payload?.apiCalls || [];
  const approvals = payload?.approvals || [];
  const evidence = payload?.evidenceBundles?.[0] || {};
  const caseInfo = payload?.case || {};
  const auditTrail = payload?.auditTrail || [];
  const ftdhSubmitAudit = auditTrail.find((item) => item.ActionName === "FTDHLogDispute")
    || auditTrail.find((item) => item.ActionName === "TrailBankFTDHLogDispute")
    || auditTrail.find((item) => item.ActionName === "BeneficiaryBankFTDHLogDispute");
  const ftdhSubmitCall = apiCalls.find((item) => item.Operation === "FTDHLogDispute");
  const activeCaseNo = report?.caseNo || caseInfo.CaseNo || payload?.caseNo;
  const requestLienKey = `request-${activeCaseNo || transaction.TransactionRef}`;
  const canRequestLien = Boolean(activeCaseNo && !liens.length);
  const lienRequestRunning = lienRunningId === requestLienKey;

  return (
    <main className="report-page">
      <section className="summary-band report-hero">
        <div>
          <button className="text-button" onClick={onBack}>
            <ArrowLeft size={17} />
            Back to users
          </button>
          <span className="kicker">FTDH Report View</span>
          <h2>{report?.caseNo || transaction.TransactionRef || "Loading report"}</h2>
          <p>{payload?.recommendedAction || "Loading report context from the demo FTDH tools."}</p>
        </div>
        <div className="summary-actions">
          {loading ? <Loader2 className="spin" size={18} /> : null}
          <StatusPill tone={report?.externalFtdhDisputeId ? "low" : "high"}>
            {report?.externalFtdhDisputeId ? "FTDH logged" : "Not logged"}
          </StatusPill>
          <button
            className="agent-button"
            onClick={() => onRunAgentWorkflow(transaction.TransactionRef)}
            disabled={!transaction.TransactionRef || agentRunningRef === transaction.TransactionRef}
            title="Run the LLM agent to complete the mocked FTDH workflow and refresh this report."
          >
            {agentRunningRef === transaction.TransactionRef ? <Loader2 className="spin" size={15} /> : <Workflow size={15} />}
            AI Log FTDH
          </button>
        </div>
      </section>

      {error ? <div className="global-error">{error}</div> : null}
      <AgentRunPanel
        result={agentRun}
        loading={Boolean(agentRunningRef)}
        error={agentError}
      />
      {!payload && !error ? (
        <section className="detail-empty panel">
          <Loader2 className="spin" size={28} />
          <h2>Loading report</h2>
        </section>
      ) : null}

      {payload ? (
        <div className="report-layout">
          <section className="metric-grid">
            <Metric icon={UserRound} label="User" value={user.CustomerNo || "-"} />
            <Metric icon={CircleDollarSign} label="Amount" value={formatMoney(transaction.Amount)} />
            <Metric icon={Route} label="Medium" value={transaction.TransactionMedium || transaction.Channel || "-"} />
            <Metric icon={Building2} label="Beneficiary Bank" value={bank.beneficiaryBank || "-"} />
            <Metric icon={Building2} label="Origin Branch" value={bank.originatorBranch || "-"} />
            <Metric icon={Building2} label="Destination Branch" value={bank.beneficiaryBranch || "-"} />
            <Metric icon={FileCheck2} label="Mock FTDH ID" value={report.externalFtdhDisputeId || "Draft"} tone={report.externalFtdhDisputeId ? "good" : "warning"} />
            <Metric icon={BadgeCheck} label="EFT Validation" value={validationFailures.length ? `${validationFailures.length} issues` : "Valid"} tone={validationFailures.length ? "danger" : "good"} />
            <Metric icon={ShieldAlert} label="Lien" value={report.lienStatus || "No lien"} tone={report.lienAmount ? "good" : "warning"} />
            <Metric icon={Route} label="Fund Trail" value={`${flaggedTrail.hopCount || 0} hop(s)`} tone={flaggedTrail.loggableBankHopCount ? "warning" : "good"} />
          </section>

          <section className="report-grid-2">
            <div className="panel">
              <div className="panel-heading tight">
                <h2>User And Account</h2>
                <UserRound size={20} />
              </div>
              <div className="fact-list">
                <p><strong>{user.FullName}</strong> | {user.CustomerNo}</p>
                <p>{user.PhoneMasked} | {user.EmailMasked}</p>
                <p>{user.HomeCity}, {user.HomeCountry} | {user.KycRiskLevel} KYC | {user.CustomerStatus}</p>
                <p>{payload.account?.BankName} | {payload.account?.AccountNoMasked} | {payload.account?.Iban}</p>
                <p>{payload.account?.BranchName || "Origin branch not captured"}{payload.account?.BranchCity ? `, ${payload.account.BranchCity}` : ""} | routing {payload.account?.RoutingCode || "-"}</p>
                <p>Available balance {formatMoney(payload.account?.AvailableBalance)} | dormant {payload.account?.IsDormant ? "yes" : "no"}</p>
              </div>
            </div>

            <div className="panel">
              <div className="panel-heading tight">
                <h2>Transaction Medium</h2>
                <Route size={20} />
              </div>
              <div className="fact-list">
                <p><strong>{transaction.TransactionMedium || transaction.Channel}</strong> | {transaction.InstrumentType || transaction.TransactionType}</p>
                <p>{transaction.EntryMode || "Entry mode not captured"}</p>
                <p>Terminal {transaction.TerminalId || "-"} | switch {transaction.SwitchName || "-"}</p>
                <p>RRN {transaction.Rrn || "-"} | STAN {transaction.Stan || "-"}</p>
                <p>{transaction.OriginatingBank} / {transaction.OriginatorBranchName || "-"} to {transaction.BeneficiaryBank} / {transaction.BeneficiaryBranchName || "-"}</p>
              </div>
            </div>

            <div className="panel bank-action-card">
              <div className="panel-heading tight">
                <h2>Beneficiary Bank FTDH</h2>
                <Building2 size={20} />
              </div>
              <div className="fact-list">
                <p><strong>{bank.originatingBank}</strong> ({bank.originatorBranch || "-"}) to <strong>{bank.beneficiaryBank}</strong> ({bank.beneficiaryBranch || "-"})</p>
                <p>{bank.status}</p>
                <p>Beneficiary: {bank.beneficiaryName} | {bank.beneficiaryAccountNoMasked}</p>
                <p>Destination routing {bank.beneficiaryRoutingCode || "-"} | branch code {bank.beneficiaryBranchCode || "-"}</p>
              </div>
              <div className="button-stack">
                <button
                  className="secondary-button"
                  onClick={() => onViewReport(transaction.TransactionRef)}
                  disabled={!transaction.TransactionRef || bankRunning}
                >
                  <FileText size={16} />
                  View Report
                </button>
                <button
                  className="primary-button"
                  onClick={() => onLogBank(transaction.TransactionRef)}
                  disabled={!bank.canLogForBeneficiaryBank || bankRunning}
                >
                  {bankRunning ? <Loader2 className="spin" size={16} /> : <Building2 size={16} />}
                  Log FTDH For {bank.beneficiaryBank || "Bank"}
                </button>
              </div>
            </div>

            <div className="panel bank-action-card">
              <div className="panel-heading tight">
                <h2>Maker / Checker / SLA</h2>
                <Workflow size={20} />
              </div>
              <div className="approval-grid">
                {["Maker", "Checker"].map((role) => {
                  const approval = approvals.find((item) => item.ApprovalRole === role) || {};
                  const decision = approval.Decision || "Pending";
                  const tone = decision === "Approved" ? "low" : decision === "Rejected" ? "critical" : "high";
                  return (
                    <div className="approval-step" key={role}>
                      <span>{role}</span>
                      <strong>{approval.ApproverName || "Awaiting officer"}</strong>
                      <small>{approval.DecisionAt ? formatDate(approval.DecisionAt) : "Decision pending"}</small>
                      <StatusPill tone={tone}>{decision}</StatusPill>
                    </div>
                  );
                })}
                <div className="approval-step">
                  <span>Submitted By</span>
                  <strong>{ftdhSubmitAudit?.ActorName || "Not submitted"}</strong>
                  <small>{ftdhSubmitCall?.CalledAt ? formatDate(ftdhSubmitCall.CalledAt) : "Mocked FTDHLogDispute pending"}</small>
                  <StatusPill tone={ftdhSubmitCall ? "low" : "high"}>
                    {ftdhSubmitCall ? "Submitted" : "Pending"}
                  </StatusPill>
                </div>
                <div className="approval-step">
                  <span>SLA Deadline</span>
                  <strong>{formatDate(caseInfo.SlaDueAt)}</strong>
                  <small>{caseInfo.CurrentFtdhStatus || report.currentFtdhStatus || "Not logged"}</small>
                  <StatusPill tone={caseInfo.SlaDueAt && new Date(caseInfo.SlaDueAt) < new Date() ? "critical" : caseInfo.SlaDueAt ? "medium" : "neutral"}>
                    {caseInfo.SlaDueAt ? (new Date(caseInfo.SlaDueAt) < new Date() ? "Breached" : "Open") : "Not set"}
                  </StatusPill>
                </div>
                <div className="approval-step">
                  <span>Evidence</span>
                  <strong>{evidence.BundleNo || "Not prepared"}</strong>
                  <small>{evidence.PreparedByAgent || "Agent evidence pending"}</small>
                  <StatusPill tone={evidence.BundleNo ? "low" : "high"}>
                    {evidence.BundleNo ? "Prepared" : "Missing"}
                  </StatusPill>
                </div>
              </div>
            </div>
          </section>

          <FundTrailPanel
            summary={flaggedTrail}
            fundTrail={fundTrail}
            transactionRef={transaction.TransactionRef}
            runningId={trailBankRunningId}
            onLogTrailBank={onLogTrailBank}
          />

          <section className="panel">
            <div className="panel-heading">
              <div>
                <span className="kicker">Transaction Trail</span>
                <h2>{transaction.TransactionRef}</h2>
              </div>
              <Route size={21} />
            </div>
            <div className="timeline">
              {trail.map((item, index) => (
                <div className="timeline-item" key={`${item.stage}-${item.at}-${index}`}>
                  <time>{formatDate(item.at)}</time>
                  <div>
                    <strong>{item.stage}</strong>
                    <span>{item.status} | {item.actor || "System"}</span>
                    <p>{item.detail}</p>
                  </div>
                </div>
              ))}
            </div>
          </section>

          <section className="report-grid-2">
            <div className="panel">
              <div className="panel-heading tight">
                <h2>FTDH Operations</h2>
                <Workflow size={20} />
              </div>
              <div className="context-list">
                {apiCalls.length ? apiCalls.map((item) => (
                  <div className="context-row" key={`${item.ApiCallId}-${item.Operation}`}>
                    <div>
                      <strong>{item.Operation}</strong>
                      <span>{item.ExternalReference || "No external ref"} | {formatDate(item.CalledAt)}</span>
                    </div>
                    <StatusPill tone={item.IsSuccess ? "low" : "critical"}>{item.IsSuccess ? "Success" : "Failed"}</StatusPill>
                  </div>
                )) : <div className="empty-state">No mocked FTDH API call has been logged yet.</div>}
              </div>
            </div>

            <div className="panel">
              <div className="panel-heading tight">
                <h2>Lien Desk</h2>
                <CircleDollarSign size={20} />
              </div>
              <div className="lien-desk-head">
                <div>
                  <strong>{liens.length ? `${liens.length} lien request(s)` : "No lien requested"}</strong>
                  <small>{activeCaseNo ? `Case ${activeCaseNo}` : "Log FTDH before requesting lien"}</small>
                </div>
                <button
                  className="primary-button"
                  onClick={() => onRequestLien(transaction.TransactionRef, activeCaseNo, transaction.Amount)}
                  disabled={!canRequestLien || lienRequestRunning}
                  title={!activeCaseNo ? "Log FTDH first" : liens.length ? "A lien request already exists for this case" : "Request lien from beneficiary bank"}
                >
                  {lienRequestRunning ? <Loader2 className="spin" size={16} /> : <CircleDollarSign size={16} />}
                  Request Lien
                </button>
              </div>
              <div className="lien-list">
                {liens.length ? liens.map((item) => {
                  const openLien = ["Requested", "Pending"].includes(item.LienStatus);
                  const approveRunning = lienRunningId === `approve-${item.LienRequestId}`;
                  const rejectRunning = lienRunningId === `reject-${item.LienRequestId}`;
                  return (
                    <div className="lien-row" key={item.LienRequestId}>
                      <div className="lien-main">
                        <div className="lien-title-row">
                          <strong>Request #{item.LienRequestId}</strong>
                          <StatusPill tone={lienTone(item.LienStatus)}>{item.LienStatus}</StatusPill>
                        </div>
                        <span>Requested {formatMoney(item.RequestedAmount)} | lien {formatMoney(item.LienAmount)}</span>
                        <span>Requested {formatDate(item.RequestedAt)} | responded {formatDate(item.RespondedAt)}</span>
                        {item.FailureReason ? <small>{item.FailureReason}</small> : null}
                      </div>
                      <div className="lien-actions">
                        <button
                          className="primary-button"
                          onClick={() => onDecideLien(item.LienRequestId, "approve", item.RequestedAmount)}
                          disabled={!openLien || approveRunning || rejectRunning}
                        >
                          {approveRunning ? <Loader2 className="spin" size={15} /> : <CheckCircle2 size={15} />}
                          Approve Lien
                        </button>
                        <button
                          className="secondary-button danger-button"
                          onClick={() => onDecideLien(item.LienRequestId, "reject", 0)}
                          disabled={!openLien || approveRunning || rejectRunning}
                        >
                          {rejectRunning ? <Loader2 className="spin" size={15} /> : <X size={15} />}
                          Reject Lien
                        </button>
                      </div>
                    </div>
                  );
                }) : (
                  <div className="empty-state">
                    No lien request found. Use Request Lien after the FTDH case is created.
                  </div>
                )}
              </div>
            </div>
          </section>

          <section className="panel">
            <div className="panel-heading tight">
              <h2>Related Fraudulent User Transactions</h2>
              <FileSearch size={20} />
            </div>
            <div className="mini-table">
              {(payload.fraudulentTransactions || []).map((item) => {
                const score = riskScoreValue(item.RiskScore);
                const pressure = timePressure(item.TransactionAt);
                return (
                  <div className="mini-row report-fraud-row" key={`report-${item.TransactionRef}`}>
                    <span>
                      <strong>{item.TransactionRef}</strong>
                      <small>{item.TransactionMedium || item.Channel} | {compactDate(item.TransactionAt)}</small>
                      <small>{item.BeneficiaryBank} | {item.BeneficiaryBranchName || "Destination branch missing"}</small>
                    </span>
                    <span>{formatMoney(item.Amount)}</span>
                    <span className="mini-risk">{score}/100</span>
                    <span className={`mini-time time-pressure-${pressure.tone}`}>{pressure.label}</span>
                    <StatusPill tone={riskTone(item.AlertSeverity)}>{item.AlertSeverity || item.Status}</StatusPill>
                  </div>
                );
              })}
              {!(payload.fraudulentTransactions || []).length ? (
                <div className="empty-state">No related fraudulent transaction found for this user.</div>
              ) : null}
            </div>
          </section>
        </div>
      ) : null}
    </main>
  );
}

function UserDetail({
  customerNo,
  data,
  loading,
  error,
  report,
  reportRunningRef,
  agentRunningRef,
  agentRun,
  agentError,
  onGenerateReport,
  onViewReport,
  onCloseReport,
  onRunAgentUser,
  onRunAgentWorkflow,
}) {
  const transactions = data?.ibftTransactions || [];
  const summary = data?.ibftSummary || {};

  if (!customerNo) {
    return (
      <section className="detail-empty panel">
        <Users size={28} />
        <h2>Select a user</h2>
        <p>Choose a customer from the list to view accounts, IBFT transactions, FTDH history, liens, and report actions.</p>
      </section>
    );
  }

  if (loading) {
    return (
      <section className="detail-empty panel">
        <Loader2 className="spin" size={28} />
        <h2>Loading user investigation</h2>
      </section>
    );
  }

  if (error) {
    return <section className="global-error">{error}</section>;
  }

  if (!data) return null;

  return (
    <div className="detail-stack">
      <section className="profile-band">
        <div>
          <span className="kicker">Selected User</span>
          <h2>{data.customer.FullName}</h2>
          <p>{data.customer.CustomerNo} | {data.customer.HomeCity}, {data.customer.HomeCountry} | {data.customer.KycRiskLevel} KYC risk</p>
        </div>
        <div className="profile-status">
          <StatusPill tone={data.customer.CustomerStatus === "Active" ? "low" : "high"}>{data.customer.CustomerStatus}</StatusPill>
          <span>Last login {formatDate(data.customer.LastLoginAt)}</span>
          <button
            className="agent-button"
            onClick={() => onRunAgentUser(data.customer.CustomerNo)}
            disabled={agentRunningRef === data.customer.CustomerNo}
          >
            {agentRunningRef === data.customer.CustomerNo ? <Loader2 className="spin" size={15} /> : <Workflow size={15} />}
            AI Investigate
          </button>
        </div>
      </section>

      <AgentRunPanel
        result={agentRun}
        loading={Boolean(agentRunningRef && agentRunningRef !== reportRunningRef)}
        error={agentError}
      />

      <section className="metric-grid">
        <Metric icon={Database} label="Transactions" value={transactions.length || summary.TotalIBFT || 0} />
        <Metric icon={ShieldAlert} label="Flagged" value={summary.SuspiciousIBFT || 0} tone={summary.SuspiciousIBFT ? "warning" : "good"} />
        <Metric icon={Workflow} label="Disputed" value={formatMoney(summary.TotalDisputedAmount)} />
        <Metric icon={BadgeCheck} label="Recovered" value={formatMoney(summary.TotalRecoveredAmount)} tone="good" />
        <Metric icon={AlertTriangle} label="Exposure" value={formatMoney(summary.RemainingExposure)} tone={summary.RemainingExposure ? "danger" : "good"} />
      </section>

      <section className="account-strip">
        {(data.accounts || []).map((account) => (
          <div className="account-chip" key={account.AccountId}>
            <Banknote size={17} />
            <span>
              <strong>{account.BankName}</strong>
              <small>{account.AccountNoMasked} | {account.BranchName || "Branch not captured"} | {formatMoney(account.AvailableBalance)}</small>
            </span>
          </div>
        ))}
      </section>

      <UserTransactionsTable
        transactions={transactions}
        runningRef={reportRunningRef}
        agentRunningRef={agentRunningRef}
        onGenerateReport={onGenerateReport}
        onViewReport={onViewReport}
        onRunAgentWorkflow={onRunAgentWorkflow}
      />
    </div>
  );
}

function App() {
  const [overview, setOverview] = useState(null);
  const [users, setUsers] = useState([]);
  const [selectedCustomerNo, setSelectedCustomerNo] = useState("");
  const [userData, setUserData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [usersLoading, setUsersLoading] = useState(false);
  const [userLoading, setUserLoading] = useState(false);
  const [error, setError] = useState("");
  const [userError, setUserError] = useState("");
  const [search, setSearch] = useState("");
  const [fraudOnly, setFraudOnly] = useState(true);
  const [report, setReport] = useState(null);
  const [reportRunningRef, setReportRunningRef] = useState("");
  const [reportPage, setReportPage] = useState(null);
  const [reportPageLoading, setReportPageLoading] = useState(false);
  const [reportPageError, setReportPageError] = useState("");
  const [bankLogRunning, setBankLogRunning] = useState(false);
  const [trailBankRunningId, setTrailBankRunningId] = useState(null);
  const [lienRunningId, setLienRunningId] = useState("");
  const [agentRunningRef, setAgentRunningRef] = useState("");
  const [agentRun, setAgentRun] = useState(null);
  const [agentError, setAgentError] = useState("");

  const loadUsers = async (nextSearch = search, nextFraudOnly = fraudOnly) => {
    setUsersLoading(true);
    try {
      const params = new URLSearchParams({
        limit: "500",
        searchText: nextSearch,
        fraudOnly: String(nextFraudOnly),
      });
      const rows = await fetchJson(`/api/users?${params.toString()}`);
      setUsers(rows);
      if (rows[0] && (!selectedCustomerNo || !rows.some((row) => row.CustomerNo === selectedCustomerNo))) {
        setSelectedCustomerNo(rows[0].CustomerNo);
      }
    } finally {
      setUsersLoading(false);
    }
  };

  const refresh = async () => {
    setLoading(true);
    setError("");
    try {
      const [nextOverview] = await Promise.all([
        fetchJson("/api/overview"),
        loadUsers(),
      ]);
      setOverview(nextOverview);
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    refresh();
  }, []);

  useEffect(() => {
    const id = setTimeout(() => {
      loadUsers(search, fraudOnly).catch((err) => setError(err.message));
    }, 250);
    return () => clearTimeout(id);
  }, [search, fraudOnly]);

  useEffect(() => {
    if (!selectedCustomerNo) return;
    setUserLoading(true);
    setUserError("");
    setReport(null);
    fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`)
      .then(setUserData)
      .catch((err) => setUserError(err.message))
      .finally(() => setUserLoading(false));
  }, [selectedCustomerNo]);

  const generateReport = async (transactionRef) => {
    setReportRunningRef(transactionRef);
    setError("");
    try {
      const nextReport = await fetchJson("/api/ftdh/report", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ transactionRef, autoApprove: true }),
      });
      setReport(nextReport);
      setReportPage(nextReport);
      setReportPageError("");
      const nextUser = await fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`);
      setUserData(nextUser);
      await loadUsers();
      setOverview(await fetchJson("/api/overview"));
    } catch (err) {
      setError(err.message);
    } finally {
      setReportRunningRef("");
    }
  };

  const openReportPage = async (transactionRef) => {
    setReportPageLoading(true);
    setReportPageError("");
    setReportPage(null);
    try {
      const params = new URLSearchParams({ transactionRef });
      setReportPage(await fetchJson(`/api/ftdh/report?${params.toString()}`));
    } catch (err) {
      setReportPageError(err.message);
    } finally {
      setReportPageLoading(false);
    }
  };

  const closeReportPage = async () => {
    setReportPage(null);
    setReportPageError("");
    setReportPageLoading(false);
    if (selectedCustomerNo) {
      try {
        setUserData(await fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`));
      } catch (err) {
        setUserError(err.message);
      }
    }
  };

  const logBankFtdh = async (transactionRef) => {
    setBankLogRunning(true);
    setReportPageError("");
    try {
      const nextReport = await fetchJson("/api/ftdh/bank-log", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ transactionRef, autoApprove: true }),
      });
      setReportPage(nextReport);
      setReport(nextReport);
      if (selectedCustomerNo) {
        setUserData(await fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`));
      }
      await loadUsers();
      setOverview(await fetchJson("/api/overview"));
    } catch (err) {
      setReportPageError(err.message);
    } finally {
      setBankLogRunning(false);
    }
  };

  const logTrailBankFtdh = async (transactionRef, trailEventId) => {
    setTrailBankRunningId(trailEventId);
    setReportPageError("");
    try {
      const nextReport = await fetchJson("/api/ftdh/trail-bank-log", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ transactionRef, trailEventId, autoApprove: true }),
      });
      setReportPage(nextReport);
      setReport(nextReport);
      if (selectedCustomerNo) {
        setUserData(await fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`));
      }
      await loadUsers();
      setOverview(await fetchJson("/api/overview"));
    } catch (err) {
      setReportPageError(err.message);
    } finally {
      setTrailBankRunningId(null);
    }
  };

  const requestLien = async (transactionRef, caseNo, requestedAmount) => {
    const runningKey = `request-${caseNo || transactionRef}`;
    setLienRunningId(runningKey);
    setReportPageError("");
    try {
      const nextReport = await fetchJson("/api/lien/request", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ transactionRef, caseNo, requestedAmount }),
      });
      setReportPage(nextReport);
      setReport(nextReport);
      if (selectedCustomerNo) {
        setUserData(await fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`));
      }
      await loadUsers();
      setOverview(await fetchJson("/api/overview"));
    } catch (err) {
      setReportPageError(err.message);
    } finally {
      setLienRunningId("");
    }
  };

  const decideLien = async (lienRequestId, decision, lienAmount) => {
    const runningKey = `${decision}-${lienRequestId}`;
    setLienRunningId(runningKey);
    setReportPageError("");
    try {
      const nextReport = await fetchJson("/api/lien/decision", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ lienRequestId, decision, lienAmount }),
      });
      setReportPage(nextReport);
      setReport(nextReport);
      if (selectedCustomerNo) {
        setUserData(await fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`));
      }
      await loadUsers();
      setOverview(await fetchJson("/api/overview"));
    } catch (err) {
      setReportPageError(err.message);
    } finally {
      setLienRunningId("");
    }
  };

  const refreshCurrentUser = async () => {
    if (!selectedCustomerNo) return;
    setUserData(await fetchJson(`/api/user?customerNo=${encodeURIComponent(selectedCustomerNo)}`));
  };

  const runAgent = async (mode, payload = {}) => {
    const runRef = payload.transactionRef || payload.customerNo || selectedCustomerNo || mode;
    setAgentRunningRef(runRef);
    setAgentError("");
    setError("");
    setReportPageError("");

    try {
      const nextRun = await fetchJson("/api/agent/run", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          mode,
          customerNo: payload.customerNo || selectedCustomerNo,
          transactionRef: payload.transactionRef,
          autoApprove: mode === "workflow",
        }),
      });

      setAgentRun(nextRun);

      if (payload.transactionRef) {
        try {
          const params = new URLSearchParams({ transactionRef: payload.transactionRef });
          setReportPage(await fetchJson(`/api/ftdh/report?${params.toString()}`));
        } catch {
          // The LLM may have only reviewed the transaction; keep the officer brief visible.
        }
      }

      await refreshCurrentUser();
      await loadUsers();
      setOverview(await fetchJson("/api/overview"));
    } catch (err) {
      setAgentError(err.message);
    } finally {
      setAgentRunningRef("");
    }
  };

  const metrics = overview?.metrics || {};
  const totalExposure = Number(metrics.remainingExposure || 0);
  const selectedUser = useMemo(
    () => users.find((user) => user.CustomerNo === selectedCustomerNo),
    [users, selectedCustomerNo],
  );

  return (
    <div className="app-shell">
      <Header overview={overview} loading={loading} onRefresh={refresh} />
      {error && !reportPage && !reportPageLoading ? <div className="global-error">{error}</div> : null}

      {reportPage || reportPageLoading || reportPageError ? (
        <ReportPage
          report={reportPage}
          loading={reportPageLoading}
          error={reportPageError}
          bankRunning={bankLogRunning}
          trailBankRunningId={trailBankRunningId}
          lienRunningId={lienRunningId}
          agentRunningRef={agentRunningRef}
          agentRun={agentRun}
          agentError={agentError}
          onBack={closeReportPage}
          onLogBank={logBankFtdh}
          onViewReport={openReportPage}
          onLogTrailBank={logTrailBankFtdh}
          onRequestLien={requestLien}
          onDecideLien={decideLien}
          onRunAgentWorkflow={(transactionRef) => runAgent("workflow", { transactionRef })}
        />
      ) : (
      <main>
        <section className="summary-band">
          <div>
            <span className="kicker">Agentic AI Mode</span>
            <h2>{selectedUser ? `Investigating ${selectedUser.CustomerNo}` : "Compliance queue"}</h2>
            <p>Compliance officers can search users instantly, then trigger the LLM agent to choose tools, run investigations, file approved mocked FTDH workflows, and produce an auditable officer brief.</p>
          </div>
          <div className="summary-actions">
            <StatusPill tone={totalExposure ? "critical" : "low"}>
              {totalExposure ? "Exposure open" : "No open exposure"}
            </StatusPill>
            <span>{formatDate(overview?.generatedAt)}</span>
          </div>
        </section>

        <section className="overview-grid">
          <Metric icon={Users} label="Users Loaded" value={metrics.users || users.length || 0} />
          <Metric icon={ShieldAlert} label="Users With Fraud" value={metrics.usersWithFraud || 0} tone="warning" />
          <Metric icon={Workflow} label="FTDH Users" value={metrics.usersWithFtdh || 0} />
          <Metric icon={CircleDollarSign} label="Lien Amount" value={formatMoney(metrics.lienAmount)} tone="good" />
          <Metric icon={CheckCircle2} label="Recovered" value={formatMoney(metrics.recoveredAmount)} tone="good" />
          <Metric icon={AlertTriangle} label="Exposure" value={formatMoney(metrics.remainingExposure)} tone={totalExposure ? "danger" : "good"} />
        </section>

        <DashboardCharts overview={overview} />

        <section className="workspace-grid">
          <UserList
            users={users}
            selectedCustomerNo={selectedCustomerNo}
            search={search}
            setSearch={setSearch}
            fraudOnly={fraudOnly}
            setFraudOnly={setFraudOnly}
            onSelect={setSelectedCustomerNo}
            loading={usersLoading}
          />
          <UserDetail
            customerNo={selectedCustomerNo}
            data={userData}
            loading={userLoading}
            error={userError}
            report={report}
            reportRunningRef={reportRunningRef}
            agentRunningRef={agentRunningRef}
            agentRun={agentRun}
            agentError={agentError}
            onGenerateReport={generateReport}
            onViewReport={openReportPage}
            onCloseReport={() => setReport(null)}
            onRunAgentUser={(customerNo) => runAgent("user-review", { customerNo })}
            onRunAgentWorkflow={(transactionRef) => runAgent("workflow", { transactionRef })}
          />
        </section>
      </main>
      )}
    </div>
  );
}

createRoot(document.getElementById("root")).render(<App />);
