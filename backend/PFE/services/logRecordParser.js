const path = require('path');

const { sanitizeFileName } = require('../utils/filesUtils');
const { extractFamilyFromFileName, parseMeasurementLine } = require('../utils/measurementParser');

function extractLogIndexFromFileName(fileName) {
  const baseName = path.basename(String(fileName || '').trim());
  const match = baseName.match(/^(.*?)_(\d{2}-[A-Za-z]{3}-\d{2})(?:_(\d{6}|\d{2}:\d{2}:\d{2}))?(?:_|[.-]|$)/);
  if (!match) return null;

  const indexToken = String(match[1] || '').trim().replace(/^_+|_+$/g, '');
  return indexToken || null;
}

function extractLogCodeFromText(text) {
  const snFromText = String(text || '').match(/\bSN\s+([^\s]+)/i);
  if (!snFromText) return null;

  const logCode = String(snFromText[1] || '').trim().replace(/[^\w-]/g, '');
  return logCode || null;
}

function parseFrenchDateToken(dateToken, timeToken) {
  const months = {
    JAN: 0,
    FEB: 1,
    MAR: 2,
    APR: 3,
    MAY: 4,
    JUN: 5,
    JUL: 6,
    AUG: 7,
    SEP: 8,
    OCT: 9,
    NOV: 10,
    DEC: 11
  };

  const dateMatch = String(dateToken || '').trim().match(/^(\d{2})-([A-Za-z]{3})-(\d{2})$/);
  const timeMatch = String(timeToken || '').trim().match(/^(\d{2})(?::?)(\d{2})(?::?)(\d{2})$/);
  if (!dateMatch || !timeMatch) return null;

  const day = Number(dateMatch[1]);
  const month = months[dateMatch[2].toUpperCase()];
  const year = Number(dateMatch[3]) + 2000;
  const hour = Number(timeMatch[1]);
  const minute = Number(timeMatch[2]);
  const second = Number(timeMatch[3]);

  if (month == null) return null;

  const date = new Date(year, month, day, hour, minute, second);
  return Number.isNaN(date.getTime()) ? null : date;
}

function parseDateFromFileName(fileName) {
  const baseName = path.basename(String(fileName || '').trim());
  const match = baseName.match(/^(.*?)_(\d{2}-[A-Za-z]{3}-\d{2})(?:_(\d{6}|\d{2}:\d{2}:\d{2}))?(?:_|[.-]|$)/);
  if (!match) return null;
  return parseFrenchDateToken(match[2], match[3] || '00:00:00');
}

function extractRecordMetadata(fileName, text, lines) {
  const logCodeFromText = extractLogCodeFromText(text);
  const logCodeFromFileName = extractLogIndexFromFileName(fileName);
  const logCode = logCodeFromText || logCodeFromFileName;
  const metadata = {
    fileName: sanitizeFileName(fileName),
    logCode: logCode || null,
    family: logCode ? extractFamilyFromFileName(logCode) : extractFamilyFromFileName(fileName),
    tester: null,
    operator: null,
    mode: null,
    programName: null,
    sn: null,
    status: null,
    dateCreation: null
  };

  const firstLine = String(lines[0] || '').trim();
  const firstProgramMatch = firstLine.match(/^([^[]+)\[/);
  if (firstProgramMatch) {
    metadata.programName = firstProgramMatch[1].trim();
  }

  const programLine = lines.find((line) => /^Programme\s+/i.test(String(line).trim()));
  if (programLine && !metadata.programName) {
    metadata.programName = String(programLine).trim();
  }

  const modeLine = lines.find((line) => /^~\s*[^~\s]/.test(String(line).trim()));
  if (modeLine) {
    metadata.mode = String(modeLine).trim().replace(/^~\s*/, '');
  }

  const testerLine = lines.find((line) => /Testeur\s*:/i.test(String(line)));
  if (testerLine) {
    const testerMatch = String(testerLine).match(/Testeur\s*:\s*([^\s]+)\s+Operateur\s*:\s*(\d+)/i);
    if (testerMatch) {
      metadata.tester = testerMatch[1];
      metadata.operator = Number(testerMatch[2]);
    }
  }

  const snFromText = String(text).match(/\bSN\s+(\d{6,})\b/i);
  if (snFromText) metadata.sn = snFromText[1];

  if (!metadata.sn) {
    const snFromFileName = path.basename(fileName).match(/(\d{6,})/);
    if (snFromFileName) metadata.sn = snFromFileName[1];
  }

  const cardResultLine = lines.find((line) => /\bCarte\b/i.test(String(line)) && /\b(PASS|FAIL|ABORT)\b/i.test(String(line)));
  if (cardResultLine) {
    const statusMatch = String(cardResultLine).match(/\b(PASS|FAIL|ABORT)\b/i);
    if (statusMatch) metadata.status = statusMatch[1].toUpperCase();
  } else {
    const statusFromFileName = String(fileName).match(/(?:^|[_-])(PASS|FAIL|ABORT)(?:[_.-]|$)/i);
    if (statusFromFileName) metadata.status = statusFromFileName[1].toUpperCase();
  }

  const dateHeaderLine = lines.find((line) => /^@?\d{2}-[A-Za-z]{3}-\d{2}\s+\d{2}:\d{2}:\d{2}/.test(String(line).trim()));
  if (dateHeaderLine) {
    const dateMatch = String(dateHeaderLine).trim().match(/^@?(\d{2}-[A-Za-z]{3}-\d{2})\s+(\d{2}:\d{2}:\d{2})/);
    if (dateMatch) {
      metadata.dateCreation = parseFrenchDateToken(dateMatch[1], dateMatch[2]);
    }
  }

  if (!metadata.dateCreation) {
    metadata.dateCreation = parseDateFromFileName(fileName);
  }

  if (!metadata.dateCreation) metadata.dateCreation = new Date();

  return metadata;
}

function buildTestStepsPayload(lines) {
  const rawLines = [];
  const parsedMeasurements = [];

  for (let i = 0; i < lines.length; i++) {
    const originalLine = String(lines[i] || '');
    const trimmed = originalLine.trim();
    if (!trimmed) continue;

    rawLines.push(trimmed);

    const parsed = parseMeasurementLine(trimmed);
    if (!parsed) continue;

    parsedMeasurements.push({
      code: parsed.code,
      actualBase: parsed.actualBase,
      actualDisplay: parsed.actualDisplay,
      minBase: parsed.minBase,
      maxBase: parsed.maxBase,
      minDisplay: parsed.minDisplay,
      maxDisplay: parsed.maxDisplay,
      lineNumber: i + 1,
      lineText: trimmed
    });
  }

  return {
    rawLines,
    parsedMeasurements
  };
}

function toDateOnly(dateValue) {
  const date = dateValue instanceof Date ? dateValue : new Date(dateValue);
  if (Number.isNaN(date.getTime())) return null;

  return new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
}

function toDateKey(dateValue) {
  const date = toDateOnly(dateValue);
  if (!date) return null;

  const year = date.getUTCFullYear();
  const month = String(date.getUTCMonth() + 1).padStart(2, '0');
  const day = String(date.getUTCDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

function buildLogUniqueCode(family, dateValue) {
  const normalizedFamily = String(family || '').trim();
  const dateKey = toDateKey(dateValue);
  if (!normalizedFamily || !dateKey) return null;
  return `${normalizedFamily}_${dateKey}`;
}

module.exports = {
  extractLogCodeFromText,
  extractLogIndexFromFileName,
  buildLogUniqueCode,
  buildTestStepsPayload,
  extractRecordMetadata,
  parseFrenchDateToken,
  toDateKey,
  toDateOnly
};
