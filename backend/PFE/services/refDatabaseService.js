const path = require('path');
const crypto = require('crypto');
const prisma = require('./prismaClient');
const { readUploadedFileText, sanitizeFileName } = require('../utils/filesUtils');
const { extractFamilyFromFileName, parseMeasurementLine, rangeKey } = require('../utils/measurementParser');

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
  const timeMatch = String(timeToken || '').trim().match(/^(\d{2}):(\d{2}):(\d{2})$/);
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

function extractRecordMetadata(fileName, text, lines) {
  const metadata = {
    fileName: sanitizeFileName(fileName),
    family: extractFamilyFromFileName(fileName),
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

function mapPrismaError(error) {
  const code = String(error?.code || '');
  const message = String(error?.message || '');
  if (/Environment variable not found:\s*DATABASE_URL/i.test(message)) {
    return 'DATABASE_URL is missing. Add it to your .env file.';
  }
  if (/P1000/i.test(code) || /authentication failed/i.test(message)) {
    return 'Database authentication failed. Verify DATABASE_URL credentials.';
  }
  if (/P1001|P1002|P1008|P1017/i.test(code) || /Can\'t reach database server|Connection (timed out|refused|terminated)|ECONNREFUSED|ECONNRESET/i.test(message)) {
    return 'Database connection failed. Ensure PostgreSQL is running and DATABASE_URL is correct.';
  }
  if (code === 'P2021' || /does not exist|relation .* does not exist/i.test(message)) {
    return 'Database table missing. Run Prisma migration first.';
  }
  return null;
}

function normalizeContentForHash(rawContent) {
  return String(rawContent || '')
    .replace(/^\uFEFF/, '')
    .replace(/\r\n/g, '\n');
}

function contentHash(rawContent) {
  return crypto
    .createHash('sha256')
    .update(normalizeContentForHash(rawContent), 'utf8')
    .digest('hex');
}

function toEpochMs(value) {
  if (!value) return 0;
  const date = value instanceof Date ? value : new Date(value);
  const ms = date.getTime();
  return Number.isFinite(ms) ? ms : 0;
}

function isCandidateNewer(candidate, current) {
  const candidateMs = toEpochMs(candidate.dateCreation);
  const currentMs = toEpochMs(current.dateCreation);
  if (candidateMs !== currentMs) return candidateMs > currentMs;
  return Number(candidate.id || 0) > Number(current.id || 0);
}

function isFamilyUniqueViolation(error) {
  return (
    String(error?.code || '') === 'P2002' &&
    Array.isArray(error?.meta?.target) &&
    error.meta.target.includes('family')
  );
}

const REFERENCE_CACHE_TTL_MS = Number(process.env.REFERENCE_CACHE_TTL_MS || 5 * 60 * 1000);
const CONTENT_HASH_CACHE_TTL_MS = Number(process.env.CONTENT_HASH_CACHE_TTL_MS || 5 * 60 * 1000);

let referenceByFamilyCache = null;
let referenceByFamilyCacheUpdatedAt = 0;
let referenceByFamilyLoadPromise = null;

let knownDuplicateLookupCache = null;
let knownDuplicateLookupCacheUpdatedAt = 0;
let knownDuplicateLookupLoadPromise = null;

function isCacheFresh(lastUpdatedAt, ttlMs) {
  return lastUpdatedAt > 0 && (Date.now() - lastUpdatedAt) < ttlMs;
}

function invalidateReferenceCache() {
  referenceByFamilyCache = null;
  referenceByFamilyCacheUpdatedAt = 0;
}

function invalidateKnownHashCache() {
  knownDuplicateLookupCache = null;
  knownDuplicateLookupCacheUpdatedAt = 0;
}

function getParsedMeasurementsFromTestSteps(testSteps) {
  const steps = testSteps || {};
  let parsedSteps = Array.isArray(steps.parsedMeasurements)
    ? steps.parsedMeasurements
    : [];

  if (!parsedSteps.length && Array.isArray(steps.rawLines)) {
    parsedSteps = steps.rawLines
      .map((line) => parseMeasurementLine(String(line || '')))
      .filter(Boolean);
  }

  return parsedSteps;
}

function buildReferenceSignature(family, parsedMeasurements) {
  const normalizedFamily = String(family || 'OTHER').trim() || 'OTHER';
  const entries = [];

  for (const parsed of parsedMeasurements || []) {
    const code = String(parsed?.code || '').trim();
    if (!code) continue;

    const minBase = Number(parsed?.minBase);
    const maxBase = Number(parsed?.maxBase);
    if (!Number.isFinite(minBase) || !Number.isFinite(maxBase)) continue;

    entries.push(`${code}|${rangeKey(minBase, maxBase)}`);
  }

  if (!entries.length) return null;

  const canonical = Array.from(new Set(entries)).sort().join('\n');
  const digest = crypto.createHash('sha256').update(canonical, 'utf8').digest('hex');
  return `${normalizedFamily}|${digest}`;
}

async function loadKnownDuplicateLookup() {
  const contentHashes = new Map();
  const referenceSignatures = new Map();

  const existingRecords = await prisma.testRecord.findMany({
    select: {
      id: true,
      fileName: true,
      family: true,
      rawContent: true,
      testSteps: true
    }
  });

  for (const record of existingRecords) {
    if (typeof record.rawContent === 'string' && record.rawContent.length) {
      const hash = contentHash(record.rawContent);
      if (!contentHashes.has(hash)) {
        contentHashes.set(hash, {
          source: 'database',
          fileName: record.fileName,
          recordId: record.id
        });
      }
    }

    const family = String(record.family || extractFamilyFromFileName(record.fileName || '') || '').trim();
    const parsedMeasurements = getParsedMeasurementsFromTestSteps(record.testSteps);
    const signature = buildReferenceSignature(family, parsedMeasurements);
    if (signature && !referenceSignatures.has(signature)) {
      referenceSignatures.set(signature, {
        source: 'database',
        fileName: record.fileName,
        recordId: record.id
      });
    }
  }

  return { contentHashes, referenceSignatures };
}

async function getKnownDuplicateLookup() {
  if (knownDuplicateLookupCache && isCacheFresh(knownDuplicateLookupCacheUpdatedAt, CONTENT_HASH_CACHE_TTL_MS)) {
    return knownDuplicateLookupCache;
  }

  if (knownDuplicateLookupLoadPromise) {
    return knownDuplicateLookupLoadPromise;
  }

  knownDuplicateLookupLoadPromise = loadKnownDuplicateLookup()
    .then((result) => {
      knownDuplicateLookupCache = result;
      knownDuplicateLookupCacheUpdatedAt = Date.now();
      return knownDuplicateLookupCache;
    })
    .finally(() => {
      knownDuplicateLookupLoadPromise = null;
    });

  return knownDuplicateLookupLoadPromise;
}

async function loadReferenceStateByFamily() {
  const referenceStateByFamily = new Map();

  const existingRecords = await prisma.testRecord.findMany({
    select: {
      id: true,
      fileName: true,
      family: true,
      rawContent: true,
      dateCreation: true
    }
  });

  for (const record of existingRecords) {
    const family = String(record.family || extractFamilyFromFileName(record.fileName || '') || '').trim();
    if (!family) continue;

    const state = {
      id: record.id,
      fileName: record.fileName,
      family,
      contentHash:
        typeof record.rawContent === 'string' && record.rawContent.length
          ? contentHash(record.rawContent)
          : null,
      dateCreation: record.dateCreation
    };

    const current = referenceStateByFamily.get(family);
    if (!current || isCandidateNewer(state, current)) {
      referenceStateByFamily.set(family, state);
    }
  }

  return referenceStateByFamily;
}

async function addReferenceFilesToDatabase(files) {
  const insertedRecords = [];
  const updatedRecords = [];
  const skippedFiles = [];

  const [duplicateLookup, referenceStateByFamily] = await Promise.all([
    getKnownDuplicateLookup(),
    loadReferenceStateByFamily()
  ]);

  const knownContentHashes = new Map(duplicateLookup.contentHashes);
  const knownReferenceSignatures = new Map(duplicateLookup.referenceSignatures);

  for (const file of files || []) {
    const fileName = sanitizeFileName(file.originalname || '');
    if (!fileName) continue;

    const fileText = readUploadedFileText(file);
    const lines = String(fileText || '').split(/\r?\n/);
    const metadata = extractRecordMetadata(fileName, fileText, lines);
    const testSteps = buildTestStepsPayload(lines);

    const hash = contentHash(fileText);
    const signature = buildReferenceSignature(metadata.family, testSteps.parsedMeasurements);

    const contentDuplicate = knownContentHashes.get(hash);
    if (contentDuplicate) {
      const reason = contentDuplicate.source === 'database'
        ? `Duplicate file content already exists (${contentDuplicate.fileName})`
        : `Duplicate file content already uploaded in this batch (${contentDuplicate.fileName})`;
      skippedFiles.push({
        fileName,
        reason
      });
      continue;
    }

    const referenceDuplicate = signature ? knownReferenceSignatures.get(signature) : null;
    if (referenceDuplicate) {
      const reason = referenceDuplicate.source === 'database'
        ? `Duplicate reference ranges already exist for family ${metadata.family} (${referenceDuplicate.fileName})`
        : `Duplicate reference ranges already uploaded in this batch (${referenceDuplicate.fileName})`;
      skippedFiles.push({
        fileName,
        reason
      });
      continue;
    }

    if (!metadata.sn) {
      skippedFiles.push({
        fileName,
        reason: 'Missing SN in file content and filename'
      });
      continue;
    }

    const family = String(metadata.family || '').trim();
    if (!family || family === 'OTHER') {
      skippedFiles.push({
        fileName,
        reason: 'Missing index family in filename (expected first 5 digits)'
      });
      continue;
    }

    const existingFamilyState = referenceStateByFamily.get(family);
    if (existingFamilyState && existingFamilyState.contentHash === hash) {
      skippedFiles.push({
        fileName,
        reason: `Same index ${family} already exists with identical content (${existingFamilyState.fileName})`
      });
      continue;
    }

    const recordPayload = {
      tester: metadata.tester,
      operator: metadata.operator,
      mode: metadata.mode,
      programName: metadata.programName,
      sn: metadata.sn,
      testType: 'ICT',
      fileName,
      family,
      status: metadata.status,
      dateCreation: metadata.dateCreation,
      rawContent: String(fileText || ''),
      testSteps
    };

    const storeRecordSummary = (record, mode) => {
      const summary = {
        id: record.id,
        fileName: record.fileName,
        sn: record.sn,
        family: record.family
      };

      if (mode === 'updated') {
        updatedRecords.push(summary);
      } else {
        insertedRecords.push(summary);
      }

      referenceStateByFamily.set(family, {
        id: record.id,
        fileName: record.fileName,
        family: record.family,
        contentHash: hash,
        dateCreation: record.dateCreation
      });

      knownContentHashes.set(hash, {
        source: 'batch',
        fileName: record.fileName,
        recordId: record.id
      });

      if (signature) {
        knownReferenceSignatures.set(signature, {
          source: 'batch',
          fileName: record.fileName,
          recordId: record.id
        });
      }
    };

    if (existingFamilyState) {
      const updated = await prisma.testRecord.update({
        where: { id: existingFamilyState.id },
        data: recordPayload
      });
      storeRecordSummary(updated, 'updated');
      continue;
    }

    try {
      const created = await prisma.testRecord.create({ data: recordPayload });
      storeRecordSummary(created, 'inserted');
    } catch (error) {
      if (!isFamilyUniqueViolation(error)) throw error;

      const latestRecord = await prisma.testRecord.findFirst({
        where: { family },
        orderBy: [
          { dateCreation: 'desc' },
          { id: 'desc' }
        ],
        select: { id: true }
      });

      if (!latestRecord) {
        throw error;
      }

      const updated = await prisma.testRecord.update({
        where: { id: latestRecord.id },
        data: recordPayload
      });
      storeRecordSummary(updated, 'updated');
    }
  }

  if (insertedRecords.length > 0 || updatedRecords.length > 0) {
    knownDuplicateLookupCache = {
      contentHashes: knownContentHashes,
      referenceSignatures: knownReferenceSignatures
    };
    knownDuplicateLookupCacheUpdatedAt = Date.now();
    invalidateReferenceCache();
  }

  return { insertedRecords, updatedRecords, skippedFiles };
}

async function loadReferenceByFamilyFromDatabase() {
  const byFamily = {};

  const records = await prisma.testRecord.findMany({
    select: {
      id: true,
      fileName: true,
      family: true,
      testSteps: true,
      dateCreation: true
    }
  });

  const latestRecordByFamily = new Map();
  for (const record of records) {
    const family = String(record.family || extractFamilyFromFileName(record.fileName || '') || '').trim();
    if (!family) continue;
    const current = latestRecordByFamily.get(family);
    if (!current || isCandidateNewer(record, current)) {
      latestRecordByFamily.set(family, record);
    }
  }

  for (const record of latestRecordByFamily.values()) {
    const family = record.family || extractFamilyFromFileName(record.fileName);
    if (!byFamily[family]) byFamily[family] = {};

    const parsedSteps = getParsedMeasurementsFromTestSteps(record.testSteps)
      .map((parsed, index) => ({
        ...parsed,
        lineNumber: parsed.lineNumber || index + 1,
        lineText: String(parsed.lineText || '').trim()
      }));

    for (const parsed of parsedSteps) {
      const code = parsed.code;
      if (!code) continue;

      if (!byFamily[family][code]) {
        byFamily[family][code] = {
          rangeKeys: new Set(),
          rangesDisplay: new Set(),
          rangesByKey: {}
        };
      }

      const minBase = Number(parsed.minBase);
      const maxBase = Number(parsed.maxBase);
      if (!Number.isFinite(minBase) || !Number.isFinite(maxBase)) continue;

      const minDisplay = String(parsed.minDisplay || minBase);
      const maxDisplay = String(parsed.maxDisplay || maxBase);
      const key = rangeKey(minBase, maxBase);

      byFamily[family][code].rangeKeys.add(key);
      byFamily[family][code].rangesDisplay.add(`(${minDisplay}, ${maxDisplay})`);

      if (!byFamily[family][code].rangesByKey[key]) {
        byFamily[family][code].rangesByKey[key] = {
          minDisplay,
          maxDisplay,
          minBase,
          maxBase,
          sources: []
        };
      }

      byFamily[family][code].rangesByKey[key].sources.push({
        fileName: record.fileName,
        lineNumber: parsed.lineNumber || null,
        recordId: record.id
      });
    }
  }

  return byFamily;
}

async function buildReferenceByFamilyFromDatabase(options = {}) {
  const forceRefresh = options.forceRefresh === true;

  if (!forceRefresh &&
      referenceByFamilyCache &&
      isCacheFresh(referenceByFamilyCacheUpdatedAt, REFERENCE_CACHE_TTL_MS)) {
    return referenceByFamilyCache;
  }

  if (!forceRefresh && referenceByFamilyLoadPromise) {
    return referenceByFamilyLoadPromise;
  }

  referenceByFamilyLoadPromise = loadReferenceByFamilyFromDatabase()
    .then((result) => {
      referenceByFamilyCache = result;
      referenceByFamilyCacheUpdatedAt = Date.now();
      return referenceByFamilyCache;
    })
    .finally(() => {
      referenceByFamilyLoadPromise = null;
    });

  return referenceByFamilyLoadPromise;
}

async function getReferenceImportStats() {
  const importedFiles = await prisma.testRecord.count();
  return { importedFiles };
}

module.exports = {
  addReferenceFilesToDatabase,
  buildReferenceByFamilyFromDatabase,
  getReferenceImportStats,
  invalidateReferenceCache,
  invalidateKnownHashCache,
  mapPrismaError
};
