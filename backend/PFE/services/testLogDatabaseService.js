const prisma = require('./prismaClient');
const { readUploadedFileText } = require('../utils/filesUtils');
const {
  buildLogUniqueCode,
  buildTestStepsPayload,
  extractRecordMetadata,
  toDateKey,
  toDateOnly
} = require('./logRecordParser');

function summarizeRecord(record) {
  return {
    id: record.id,
    fileName: record.fileName,
    logCode: record.logCode,
    family: record.family,
    uniqueCode: record.uniqueCode,
    testDate: toDateKey(record.testDate),
    sn: record.sn
  };
}

function isUniqueConstraintError(error) {
  return String(error?.code || '') === 'P2002';
}

function normalizeLogCode(value) {
  return String(value || '').trim();
}

function buildFailureLikeWhere(logCode, onlyFailureLogs = true) {
  const baseWhere = { logCode };
  if (!onlyFailureLogs) return baseWhere;
  return {
    AND: [
      baseWhere,
      {
        OR: [
          { status: { contains: 'FAIL', mode: 'insensitive' } },
          { status: { contains: 'ABORT', mode: 'insensitive' } },
          { fileName: { contains: '_FAIL', mode: 'insensitive' } },
          { fileName: { contains: '_ABORT', mode: 'insensitive' } }
        ]
      }
    ]
  };
}

async function loadExistingLogsByUniqueCodes(uniqueCodes) {
  const sanitizedCodes = Array.from(new Set((uniqueCodes || []).filter(Boolean)));
  if (!sanitizedCodes.length) return new Map();

  const existingLogs = await prisma.testLog.findMany({
    where: {
      uniqueCode: {
        in: sanitizedCodes
      }
    },
    select: {
      id: true,
      fileName: true,
      logCode: true,
      family: true,
      testDate: true,
      uniqueCode: true,
      sn: true
    }
  });

  return new Map(existingLogs.map((record) => [record.uniqueCode, record]));
}

async function addTestLogsToDatabase(files) {
  const insertedRecords = [];
  const skippedFiles = [];
  const pendingCandidates = [];
  const batchByUniqueCode = new Map();

  for (const file of files || []) {
    const fileText = readUploadedFileText(file);
    const lines = String(fileText || '').split(/\r?\n/);
    const metadata = extractRecordMetadata(file.originalname || '', fileText, lines);
    const testSteps = buildTestStepsPayload(lines);
    const normalizedContent = String(fileText || '').trim();

    if (!normalizedContent) {
      skippedFiles.push({
        fileName: metadata.fileName,
        reason: 'Uploaded file is empty'
      });
      continue;
    }

    if (!Array.isArray(testSteps.rawLines) || testSteps.rawLines.length === 0) {
      skippedFiles.push({
        fileName: metadata.fileName,
        reason: 'Uploaded file does not contain usable log lines'
      });
      continue;
    }

    if (!Array.isArray(testSteps.parsedMeasurements) || testSteps.parsedMeasurements.length === 0) {
      skippedFiles.push({
        fileName: metadata.fileName,
        reason: 'No valid measurement data found (expected code=value(min,max) or code=(min,max))'
      });
      continue;
    }

    const logCode = String(metadata.logCode || '').trim();
    if (!logCode) {
      skippedFiles.push({
        fileName: metadata.fileName,
        reason: 'Missing full code in file content or filename'
      });
      continue;
    }

    const family = String(metadata.family || '').trim() || null;

    const testDate = toDateOnly(metadata.dateCreation);
    if (!testDate) {
      skippedFiles.push({
        fileName: metadata.fileName,
        reason: 'Missing valid test date in header or filename'
      });
      continue;
    }

    const uniqueCode = buildLogUniqueCode(logCode, testDate);
    if (!uniqueCode) {
      skippedFiles.push({
        fileName: metadata.fileName,
        reason: 'Unable to build unique log code from full code and date'
      });
      continue;
    }

    const batchRecord = batchByUniqueCode.get(uniqueCode);
    if (batchRecord) {
      skippedFiles.push({
        fileName: metadata.fileName,
        uniqueCode,
        reason: `Duplicate log in the same upload batch (${batchRecord.fileName})`
      });
      continue;
    }

    const candidate = {
      fileName: metadata.fileName,
      logCode,
      uniqueCode,
      testDate,
      recordPayload: {
      tester: metadata.tester,
      operator: metadata.operator,
      mode: metadata.mode,
      programName: metadata.programName,
      sn: metadata.sn,
      testType: 'ICT',
      fileName: metadata.fileName,
      logCode,
      family,
      testDate,
      uniqueCode,
      status: metadata.status,
      rawContent: String(fileText || ''),
      dateCreation: metadata.dateCreation,
      testSteps
      }
    };

    pendingCandidates.push(candidate);
    batchByUniqueCode.set(uniqueCode, candidate);
  }

  const existingByUniqueCode = await loadExistingLogsByUniqueCodes(
    pendingCandidates.map((candidate) => candidate.uniqueCode)
  );

  for (const candidate of pendingCandidates) {
    const existingRecord = existingByUniqueCode.get(candidate.uniqueCode);
    if (existingRecord) {
      skippedFiles.push({
        fileName: candidate.fileName,
        uniqueCode: candidate.uniqueCode,
        reason: `Log already exists for code ${candidate.logCode} on ${toDateKey(candidate.testDate)} (${existingRecord.fileName})`
      });
      continue;
    }

    try {
      const created = await prisma.testLog.create({ data: candidate.recordPayload });
      const summary = summarizeRecord(created);
      insertedRecords.push(summary);
      existingByUniqueCode.set(candidate.uniqueCode, created);
    } catch (error) {
      if (!isUniqueConstraintError(error)) throw error;

      const concurrentRecord = await prisma.testLog.findUnique({
        where: { uniqueCode: candidate.uniqueCode },
        select: {
          id: true,
          fileName: true,
          logCode: true,
          family: true,
          testDate: true,
          uniqueCode: true,
          sn: true
        }
      });

      skippedFiles.push({
        fileName: candidate.fileName,
        uniqueCode: candidate.uniqueCode,
        reason: concurrentRecord
          ? `Log already exists for code ${candidate.logCode} on ${toDateKey(candidate.testDate)} (${concurrentRecord.fileName})`
          : `Log already exists for code ${candidate.logCode} on ${toDateKey(candidate.testDate)}`
      });
    }
  }

  return { insertedRecords, skippedFiles };
}

async function getTestLogStats() {
  const importedFiles = await prisma.testLog.count();
  return { importedFiles };
}

async function listTestLogs(options = {}) {
  const requestedLimit = Number.parseInt(String(options.limit || ''), 10);
  const limit = Number.isFinite(requestedLimit) && requestedLimit > 0
    ? Math.min(requestedLimit, 500)
    : 200;
  const requestedOffset = Number.parseInt(String(options.offset || ''), 10);
  const offset = Number.isFinite(requestedOffset) && requestedOffset >= 0
    ? requestedOffset
    : 0;

  const [totalCount, logs] = await Promise.all([
    prisma.testLog.count(),
    prisma.testLog.findMany({
      orderBy: [
        { testDate: 'desc' },
        { dateCreation: 'desc' },
        { id: 'desc' }
      ],
      skip: offset,
      take: limit,
      select: {
        id: true,
        fileName: true,
        logCode: true,
        family: true,
        sn: true,
        testType: true,
        status: true,
        testDate: true,
        dateCreation: true,
        tester: true,
        operator: true,
        mode: true,
        programName: true,
        testSteps: true
      }
    })
  ]);

  return {
    totalCount,
    logs: logs.map((log) => ({
    id: log.id,
    fileName: log.fileName,
    logCode: log.logCode,
    family: log.family,
    sn: log.sn,
    testType: log.testType,
    status: log.status,
    testDate: log.testDate,
    dateCreation: log.dateCreation,
    tester: log.tester,
    operator: log.operator,
    mode: log.mode,
    programName: log.programName,
    measurementCount: Array.isArray(log.testSteps?.parsedMeasurements)
      ? log.testSteps.parsedMeasurements.length
      : 0
    }))
  };
}

async function getTestLogById(id) {
  const numericId = Number.parseInt(String(id || ''), 10);
  if (!Number.isFinite(numericId) || numericId <= 0) return null;

  const log = await prisma.testLog.findUnique({
    where: { id: numericId },
    select: {
      id: true,
      fileName: true,
      logCode: true,
      family: true,
      sn: true,
      testType: true,
      status: true,
      testDate: true,
      dateCreation: true,
      tester: true,
      operator: true,
      mode: true,
      programName: true,
      rawContent: true,
      testSteps: true
    }
  });

  if (!log) return null;

  return {
    id: log.id,
    fileName: log.fileName,
    logCode: log.logCode,
    family: log.family,
    sn: log.sn,
    testType: log.testType,
    status: log.status,
    testDate: log.testDate,
    dateCreation: log.dateCreation,
    tester: log.tester,
    operator: log.operator,
    mode: log.mode,
    programName: log.programName,
    rawContent: log.rawContent,
    rawLines: Array.isArray(log.testSteps?.rawLines) ? log.testSteps.rawLines : [],
    parsedMeasurements: Array.isArray(log.testSteps?.parsedMeasurements)
      ? log.testSteps.parsedMeasurements
      : []
  };
}

async function listTestLogsForAnalysisBatch(options = {}) {
  const requestedAfterId = Number.parseInt(String(options.afterId || ''), 10);
  const afterId = Number.isFinite(requestedAfterId) && requestedAfterId >= 0
    ? requestedAfterId
    : 0;
  const requestedTake = Number.parseInt(String(options.take || ''), 10);
  const take = Number.isFinite(requestedTake) && requestedTake > 0
    ? Math.min(requestedTake, 1000)
    : 250;

  return prisma.testLog.findMany({
    where: { id: { gt: afterId } },
    orderBy: { id: 'asc' },
    take,
    select: {
      id: true,
      fileName: true,
      family: true,
      rawContent: true,
      testSteps: true
    }
  });
}

async function countTestLogsByCode(logCode, options = {}) {
  const normalizedLogCode = normalizeLogCode(logCode);
  if (!normalizedLogCode) return 0;
  const onlyFailureLogs = options.onlyFailureLogs !== false;

  return prisma.testLog.count({
    where: buildFailureLikeWhere(normalizedLogCode, onlyFailureLogs)
  });
}

async function listTestLogsByCode(logCode, options = {}) {
  const normalizedLogCode = normalizeLogCode(logCode);
  if (!normalizedLogCode) return [];
  const onlyFailureLogs = options.onlyFailureLogs !== false;
  const includeRawContent = options.includeRawContent === true;

  const requestedLimit = Number.parseInt(String(options.limit || ''), 10);
  const limit = Number.isFinite(requestedLimit) && requestedLimit > 0
    ? Math.min(requestedLimit, 1000)
    : 500;

  const select = {
    id: true,
    logCode: true,
    fileName: true,
    createdAt: true,
    testDate: true,
    dateCreation: true,
    sn: true,
    status: true,
    family: true,
    programName: true,
    ...(includeRawContent ? { rawContent: true } : {})
  };

  const logs = await prisma.testLog.findMany({
    where: buildFailureLikeWhere(normalizedLogCode, onlyFailureLogs),
    orderBy: [
      { createdAt: 'desc' },
      { id: 'desc' }
    ],
    take: limit,
    select
  });

  return logs.map((log) => ({
    id: log.id,
    logCode: log.logCode,
    fileName: log.fileName,
    createdAt: log.createdAt,
    testDate: log.testDate,
    dateCreation: log.dateCreation,
    sn: log.sn,
    status: log.status,
    family: log.family,
    programName: log.programName,
    ...(includeRawContent ? { rawContent: log.rawContent } : {})
  }));
}

async function getTestLogForFailureView(id) {
  const numericId = Number.parseInt(String(id || ''), 10);
  if (!Number.isFinite(numericId) || numericId <= 0) return null;

  const log = await prisma.testLog.findUnique({
    where: { id: numericId },
    select: {
      id: true,
      logCode: true,
      fileName: true,
      createdAt: true,
      testDate: true,
      dateCreation: true,
      sn: true,
      status: true,
      family: true,
      programName: true,
      rawContent: true
    }
  });

  if (!log) return null;
  return log;
}

module.exports = {
  addTestLogsToDatabase,
  getTestLogStats,
  listTestLogs,
  getTestLogById,
  listTestLogsForAnalysisBatch,
  countTestLogsByCode,
  listTestLogsByCode,
  getTestLogForFailureView
};
