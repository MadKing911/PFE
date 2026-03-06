const fs = require('fs');
const path = require('path');
const { PrismaClient } = require('@prisma/client');

function parseAndApplyEnvFile(envPath) {
  if (!fs.existsSync(envPath)) return false;

  const lines = fs.readFileSync(envPath, 'utf8').split(/\r?\n/);
  let applied = false;
  for (const rawLine of lines) {
    const line = String(rawLine || '').trim();
    if (!line || line.startsWith('#')) continue;

    const separatorIndex = line.indexOf('=');
    if (separatorIndex <= 0) continue;

    const key = line.slice(0, separatorIndex).trim();
    let value = line.slice(separatorIndex + 1).trim();
    if (!key || process.env[key]) continue;

    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }

    process.env[key] = value;
    applied = true;
  }

  return applied;
}

function loadEnvFileIfNeeded() {
  if (process.env.DATABASE_URL) return;

  const candidatePaths = [
    path.join(__dirname, '..', '.env'),
    path.join(__dirname, '..', '..', '.env'),
    path.join(__dirname, '..', '..', '..', '.env'),
    path.join(process.cwd(), '.env')
  ];

  for (const envPath of candidatePaths) {
    const applied = parseAndApplyEnvFile(envPath);
    if (applied && process.env.DATABASE_URL) {
      return;
    }
  }
}

loadEnvFileIfNeeded();

const prisma = new PrismaClient();

module.exports = prisma;
