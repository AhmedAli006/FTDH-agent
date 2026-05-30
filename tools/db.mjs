import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { loadConfig } from "../config/index.mjs";

const appConfig = loadConfig();
const sqlConfig = appConfig.database.sqlServer;
const defaultConfig = {
  server: sqlConfig.server,
  database: sqlConfig.database,
  user: sqlConfig.user,
  password: sqlConfig.password,
};

function authArgs(forBcp = false, config = defaultConfig) {
  if (config.user) {
    return ["-U", config.user, "-P", config.password || ""];
  }

  return forBcp ? ["-T"] : ["-E"];
}

function runProcess(command, args, options = {}) {
  const result = spawnSync(command, args, {
    encoding: "utf8",
    windowsHide: true,
    ...options,
  });

  if (result.error) {
    throw result.error;
  }

  if (result.status !== 0) {
    const output = [result.stdout, result.stderr].filter(Boolean).join("\n").trim();
    throw new Error(`${command} failed with exit code ${result.status}${output ? `:\n${output}` : ""}`);
  }

  return result.stdout || "";
}

function psLiteral(value) {
  return `'${String(value).replaceAll("'", "''")}'`;
}

function runSqlcmd(args) {
  const script = [
    "$ErrorActionPreference = 'Stop'",
    `$sqlcmdArgs = @(${args.map(psLiteral).join(", ")})`,
    "& sqlcmd @sqlcmdArgs",
    "exit $LASTEXITCODE",
  ].join("\n");
  const encoded = Buffer.from(script, "utf16le").toString("base64");

  return runProcess("powershell.exe", ["-NoProfile", "-NonInteractive", "-EncodedCommand", encoded]);
}

function runSqlcmdWithSql(args, sql) {
  const tempFile = path.join(
    os.tmpdir(),
    `ftdh-sql-${process.pid}-${Date.now()}-${Math.random().toString(16).slice(2)}.sql`,
  );

  fs.writeFileSync(tempFile, sql, "utf8");

  try {
    return runSqlcmd([...args, "-i", tempFile]);
  } finally {
    if (fs.existsSync(tempFile)) {
      fs.unlinkSync(tempFile);
    }
  }
}

export function sqlLiteral(value) {
  if (value === null || value === undefined || value === "") {
    return "NULL";
  }

  if (typeof value === "number") {
    if (!Number.isFinite(value)) {
      throw new Error("Numeric SQL parameter must be finite.");
    }
    return String(value);
  }

  if (typeof value === "boolean") {
    return value ? "1" : "0";
  }

  return `N'${String(value).replaceAll("'", "''")}'`;
}

export function sqlNumber(value, fallback = null) {
  if (value === null || value === undefined || value === "") {
    return fallback === null ? "NULL" : String(fallback);
  }

  const numberValue = Number(value);
  if (!Number.isFinite(numberValue)) {
    throw new Error(`Expected a number, received ${value}.`);
  }

  return String(numberValue);
}

export function executeSql(sql, config = defaultConfig) {
  const args = [
    "-S",
    config.server,
    "-d",
    config.database,
    "-b",
    ...authArgs(false, config),
  ];

  return runSqlcmdWithSql(args, `SET NOCOUNT ON;\n${sql}`);
}

export function queryJson(sql, config = defaultConfig) {
  const args = [
    "-S",
    config.server,
    "-d",
    config.database,
    "-b",
    ...authArgs(false, config),
    "-y",
    "0",
    "-Y",
    "0",
    "-w",
    "65535",
  ];

  const raw = runSqlcmdWithSql(args, `SET NOCOUNT ON;\n${sql}`)
    .replace(/^\uFEFF/, "")
    .split(/\r?\n/)
    .map((line) => line.trimEnd())
    .filter((line) => {
      const trimmed = line.trim();
      return trimmed && !/^\(\d+ rows affected\)$/.test(trimmed);
    })
    .join("")
    .trim();

  if (!raw) {
    return [];
  }

  return JSON.parse(raw);
}

export function queryOne(sql, config = defaultConfig) {
  const rows = queryJson(sql, config);
  return rows[0] || null;
}

export function writeJsonFile(filePath, data) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, `${JSON.stringify(data, null, 2)}\n`, "utf8");
  return filePath;
}

export function getConfig() {
  return { ...defaultConfig, password: defaultConfig.password ? "***" : "" };
}
