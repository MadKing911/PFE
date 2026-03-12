const express = require('express');
const multer = require('multer');

const {
  upload,
  MAX_FILE_SIZE_BYTES,
  MAX_FILES_PER_REQUEST
} = require('../middleware/upload');
const { cleanupUploadedFiles } = require('../utils/filesUtils');
const { buildReferenceByFamily } = require('../services/referenceService');
const { buildReferenceByFamilyFromDatabase, mapPrismaError } = require('../services/refDatabaseService');
const {
  addTestLogsToDatabase,
  getTestLogStats,
  listTestLogs,
  getTestLogById,
  listTestLogsForAnalysisBatch,
  countTestLogsByCode,
  listTestLogsByCode,
  getTestLogForFailureView
} = require('../services/testLogDatabaseService');
const { verifyTechnicianCredentials } = require('../services/userPasswordService');
const { buildFailureView, formatDateTimeForLabel } = require('../services/failureLogParser');
const {
  analyzeUploadedFile,
  analyzeStoredLogRecord,
  buildCodeStatsByFamily,
  buildFamilyFileStats,
  buildRefMismatchMapByFamily
} = require('../services/analysisService');

const router = express.Router();

function mapMulterError(err) {
  if (!(err instanceof multer.MulterError)) return null;
  if (err.code === 'LIMIT_FILE_COUNT') {
    return `Too many files in one request. Maximum allowed per request is ${MAX_FILES_PER_REQUEST}.`;
  }
  if (err.code === 'LIMIT_FILE_SIZE') {
    return `A file exceeds the max allowed size of ${Math.floor(MAX_FILE_SIZE_BYTES / (1024 * 1024))} MB.`;
  }
  return err.message;
}

function mergeCodeStatsByFamily(target, source) {
  for (const [familyKey, codeStats] of Object.entries(source || {})) {
    if (!target[familyKey]) target[familyKey] = {};
    for (const [code, stats] of Object.entries(codeStats || {})) {
      if (!target[familyKey][code]) target[familyKey][code] = { total: 0, failed: 0 };
      target[familyKey][code].total += Number(stats?.total || 0);
      target[familyKey][code].failed += Number(stats?.failed || 0);
    }
  }
}

function mergeFamilyFileStats(target, source) {
  for (const [familyKey, stats] of Object.entries(source || {})) {
    if (!target[familyKey]) {
      target[familyKey] = {
        failedFiles: 0,
        totalFiles: 0,
        anomalousFileCount: 0,
        fileCount: 0
      };
    }
    target[familyKey].failedFiles += Number(stats?.failedFiles || 0);
    target[familyKey].totalFiles += Number(stats?.totalFiles || 0);
    target[familyKey].anomalousFileCount += Number(stats?.anomalousFileCount || 0);
    target[familyKey].fileCount += Number(stats?.fileCount || 0);
  }
}

function mergeRefMismatchMapByFamily(target, source, maxPerCode) {
  for (const [familyKey, codes] of Object.entries(source || {})) {
    if (!target[familyKey]) target[familyKey] = {};
    for (const [code, rows] of Object.entries(codes || {})) {
      if (!target[familyKey][code]) target[familyKey][code] = [];
      const currentRows = target[familyKey][code];
      const remaining = Math.max(0, maxPerCode - currentRows.length);
      if (remaining <= 0) continue;
      currentRows.push(...(Array.isArray(rows) ? rows.slice(0, remaining) : []));
    }
  }
}

function normalizeLogCode(value) {
  return String(value || '').trim();
}

router.post('/technician/login', async (req, res) => {
  try {
    const matricule = String(req.body?.matricule || '').trim();
    const password = String(req.body?.password || '');
    if (!matricule || !password.trim()) {
      return res.status(400).json({ error: 'Matricule and password are required' });
    }

    const verification = await verifyTechnicianCredentials(matricule, password);
    if (!verification.authorized) {
      return res.status(401).json({ error: 'Invalid matricule or password' });
    }

    return res.status(200).json({
      authorized: true,
      user: {
        id: verification.user.id,
        matricule: verification.user.username,
        email: verification.user.email,
        fullName: verification.user.fullName || verification.user.username,
        role: verification.user.role,
        department: verification.user.department
      }
    });
  } catch (e) {
    console.error('Technician login error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.get('/failure-logs/lookup', async (req, res) => {
  try {
    const logCode = normalizeLogCode(req.query.logCode);
    if (!logCode) {
      return res.status(400).json({ error: 'logCode is required' });
    }

    const totalLogs = await countTestLogsByCode(logCode, {
      onlyFailureLogs: true
    });
    return res.status(200).json({
      logCode,
      totalLogs,
      hasLogs: totalLogs > 0,
      buttonLabel: 'View Failure Logs'
    });
  } catch (e) {
    console.error('Failure log lookup error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.get('/failure-logs/by-code', async (req, res) => {
  try {
    const logCode = normalizeLogCode(req.query.logCode);
    if (!logCode) {
      return res.status(400).json({ error: 'logCode is required' });
    }

    const logs = await listTestLogsByCode(logCode, {
      limit: req.query.limit,
      onlyFailureLogs: true,
      includeRawContent: true
    });

    const logsWithFailureCount = logs.map((log) => ({
      log,
      failureCount: buildFailureView(log).failedComponents.length
    }));

    const parsedLogs = logsWithFailureCount.filter((row) => row.failureCount > 0);
    const finalLogs = (parsedLogs.length > 0 ? parsedLogs : logsWithFailureCount).map((row) => {
      const { rawContent, ...safeLog } = row.log;
      return {
        ...safeLog,
        failureCount: row.failureCount
      };
    });

    return res.status(200).json({
      logCode,
      totalLogs: finalLogs.length,
      logs: finalLogs.map((log) => ({
        ...log,
        createdAtLabel: formatDateTimeForLabel(log.createdAt)
      }))
    });
  } catch (e) {
    console.error('Failure log list-by-code error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.get('/failure-logs/:id/failed-components', async (req, res) => {
  try {
    const log = await getTestLogForFailureView(req.params.id);
    if (!log) return res.status(404).json({ error: 'Log not found' });

    const failureView = buildFailureView(log);
    return res.status(200).json({
      metadata: failureView.metadata,
      failureCount: failureView.failedComponents.length,
      failedComponents: failureView.failedComponents
    });
  } catch (e) {
    console.error('Failure log detail parsing error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.get('/logs', async (req, res) => {
  try {
    const { totalCount, logs } = await listTestLogs({
      limit: req.query.limit,
      offset: req.query.offset
    });
    return res.status(200).json({
      totalLogs: totalCount,
      logs
    });
  } catch (e) {
    console.error('Log list error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.get('/logs/stats', async (req, res) => {
  try {
    const { importedFiles } = await getTestLogStats();
    return res.status(200).json({
      source: 'database',
      importedFiles
    });
  } catch (e) {
    console.error('Log stats error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.get('/logs/:id', async (req, res) => {
  try {
    const log = await getTestLogById(req.params.id);
    if (!log) return res.status(404).json({ error: 'Log not found' });

    return res.status(200).json(log);
  } catch (e) {
    console.error('Log detail error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.post('/filter-batch', (req, res, next) => {
  upload.array('files')(req, res, (err) => {
    if (!err) return next();
    const mappedMulterError = mapMulterError(err);
    if (mappedMulterError) return res.status(400).json({ error: mappedMulterError });
    if (err.message === 'Unexpected end of form') {
      return res.status(400).json({ error: 'Incomplete multipart upload. Ensure full form data is sent.' });
    }
    return next(err);
  });
}, async (req, res) => {
  try {
    if (!req.files?.length) return res.status(400).json({ error: 'No files uploaded' });

    let referenceByFamily = {};
    let referenceSource = 'database';
    let referenceFallbackReason = null;

    try {
      const dbReferences = await buildReferenceByFamilyFromDatabase();
      if (Object.keys(dbReferences).length > 0) {
        referenceByFamily = dbReferences;
      } else {
        referenceSource = 'filesystem';
        referenceByFamily = buildReferenceByFamily();
      }
    } catch (referenceError) {
      const mapped = mapPrismaError(referenceError);
      if (mapped) {
        referenceSource = 'filesystem';
        referenceFallbackReason = mapped;
        referenceByFamily = buildReferenceByFamily();
      } else {
        throw referenceError;
      }
    }

    const analysis = req.files.map((file) => analyzeUploadedFile(file, referenceByFamily));

    const anomalousFiles = analysis.filter((item) => item.anomalyCount > 0);
    const filesWithRefDifferences = analysis.filter((item) => item.refMinMaxDifferences.length > 0);

    return res.status(200).json({
      message: 'Batch analyzed successfully',
      referenceSource,
      referenceFallbackReason,
      totalFiles: req.files.length,
      anomalousFileCount: anomalousFiles.length,
      anomalousFileNames: anomalousFiles.map((item) => item.fileName),
      codeStatsByFamily: buildCodeStatsByFamily(analysis),
      familyFileStats: buildFamilyFileStats(analysis),
      refMismatchMapByFamily: buildRefMismatchMapByFamily(analysis),
      analyzedFiles: analysis.map((f) => ({
        fileName: f.fileName,
        family: f.family,
        anomalyCount: f.anomalyCount,
        refMismatchCount: f.refMismatchCount,
        hasReferenceForFamily: f.hasReferenceForFamily
      })),
      filesWithRefDifferences: filesWithRefDifferences.map((f) => ({
        fileName: f.fileName,
        family: f.family,
        anomalyCount: f.anomalyCount,
        refMismatchCount: f.refMismatchCount,
        refMismatchDetailsTruncated: f.refMismatchDetailsTruncated,
        refMinMaxDifferences: f.refMinMaxDifferences
      })),
      anomalousFiles: anomalousFiles.map((f) => ({
        fileName: f.fileName,
        family: f.family,
        anomalyCount: f.anomalyCount,
        anomalies: f.anomalies
      }))
    });
  } catch (e) {
    console.error('Filter batch error:', e);
    return res.status(500).json({ error: 'Internal server error' });
  } finally {
    cleanupUploadedFiles(req.files || []);
  }
});

router.post('/analyze-imported', async (req, res) => {
  try {
    const requestedLimit = Number.parseInt(String(req.query.limit || req.body?.limit || ''), 10);
    const maxAnalyzeRows = Number.parseInt(process.env.MAX_ANALYZE_IMPORTED_ROWS || '20000', 10);
    const limit = Number.isFinite(requestedLimit) && requestedLimit > 0
      ? Math.min(requestedLimit, maxAnalyzeRows)
      : maxAnalyzeRows;
    const batchSize = Number.parseInt(process.env.ANALYZE_IMPORTED_BATCH_SIZE || '250', 10);
    const safeBatchSize = Number.isFinite(batchSize) && batchSize > 0
      ? Math.min(batchSize, 1000)
      : 250;
    const maxDetailedFiles = Number.parseInt(process.env.MAX_ANALYZE_IMPORTED_DETAILED_FILES || '1200', 10);
    const maxRefMismatchRowsPerCode = Number.parseInt(process.env.MAX_ANALYZE_IMPORTED_MISMATCH_ROWS_PER_CODE || '400', 10);

    let referenceByFamily = {};
    let referenceSource = 'database';
    let referenceFallbackReason = null;

    try {
      const dbReferences = await buildReferenceByFamilyFromDatabase();
      if (Object.keys(dbReferences).length > 0) {
        referenceByFamily = dbReferences;
      } else {
        referenceSource = 'filesystem';
        referenceByFamily = buildReferenceByFamily();
      }
    } catch (referenceError) {
      const mapped = mapPrismaError(referenceError);
      if (mapped) {
        referenceSource = 'filesystem';
        referenceFallbackReason = mapped;
        referenceByFamily = buildReferenceByFamily();
      } else {
        throw referenceError;
      }
    }

    const codeStatsByFamily = {};
    const familyFileStats = {};
    const refMismatchMapByFamily = {};
    const analyzedFiles = [];
    const filesWithRefDifferences = [];
    const anomalousFiles = [];
    const anomalousFileNames = new Set();
    let totalFiles = 0;
    let anomalousFileCount = 0;
    let lastId = 0;
    let analyzedDetailsTruncated = false;
    let mismatchDetailsTruncated = false;
    let anomaliesDetailsTruncated = false;

    while (totalFiles < limit) {
      const take = Math.min(safeBatchSize, limit - totalFiles);
      const logs = await listTestLogsForAnalysisBatch({
        afterId: lastId,
        take
      });
      if (!logs.length) break;

      lastId = logs[logs.length - 1].id;

      const analysis = logs.map((record) =>
        analyzeStoredLogRecord(record, referenceByFamily)
      );
      totalFiles += analysis.length;

      mergeCodeStatsByFamily(codeStatsByFamily, buildCodeStatsByFamily(analysis));
      mergeFamilyFileStats(familyFileStats, buildFamilyFileStats(analysis));
      mergeRefMismatchMapByFamily(
        refMismatchMapByFamily,
        buildRefMismatchMapByFamily(analysis),
        maxRefMismatchRowsPerCode
      );

      for (const f of analysis) {
        const analyzedSummary = {
          fileName: f.fileName,
          family: f.family,
          anomalyCount: f.anomalyCount,
          refMismatchCount: f.refMismatchCount,
          hasReferenceForFamily: f.hasReferenceForFamily
        };
        if (analyzedFiles.length < maxDetailedFiles) {
          analyzedFiles.push(analyzedSummary);
        } else {
          analyzedDetailsTruncated = true;
        }

        if (f.anomalyCount > 0) {
          anomalousFileCount++;
          anomalousFileNames.add(f.fileName);
          const anomalyDetail = {
            fileName: f.fileName,
            family: f.family,
            anomalyCount: f.anomalyCount,
            anomalies: f.anomalies,
            anomalyDetailsTruncated: f.anomalyDetailsTruncated
          };
          if (anomalousFiles.length < maxDetailedFiles) {
            anomalousFiles.push(anomalyDetail);
          } else {
            anomaliesDetailsTruncated = true;
          }
        }

        if (f.refMinMaxDifferences.length > 0) {
          const mismatchDetail = {
            fileName: f.fileName,
            family: f.family,
            anomalyCount: f.anomalyCount,
            refMismatchCount: f.refMismatchCount,
            refMismatchDetailsTruncated: f.refMismatchDetailsTruncated,
            refMinMaxDifferences: f.refMinMaxDifferences
          };
          if (filesWithRefDifferences.length < maxDetailedFiles) {
            filesWithRefDifferences.push(mismatchDetail);
          } else {
            mismatchDetailsTruncated = true;
          }
        }
      }
    }

    return res.status(200).json({
      message: 'Imported logs analyzed successfully',
      analysisSource: 'database',
      referenceSource,
      referenceFallbackReason,
      totalFiles,
      anomalousFileCount,
      anomalousFileNames: Array.from(anomalousFileNames),
      codeStatsByFamily,
      familyFileStats,
      refMismatchMapByFamily,
      analyzedFiles,
      filesWithRefDifferences,
      anomalousFiles,
      analyzedDetailsTruncated,
      mismatchDetailsTruncated,
      anomaliesDetailsTruncated
    });
  } catch (e) {
    console.error('Analyze imported logs error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

router.post('/add-to-db', (req, res, next) => {
  upload.array('files')(req, res, (err) => {
    if (!err) return next();
    const mappedMulterError = mapMulterError(err);
    if (mappedMulterError) return res.status(400).json({ error: mappedMulterError });
    if (err.message === 'Unexpected end of form') {
      return res.status(400).json({ error: 'Incomplete multipart upload. Ensure full form data is sent.' });
    }
    return next(err);
  });
}, async (req, res) => {
  try {
    if (!req.files?.length) return res.status(400).json({ error: 'No log files uploaded' });

    const { insertedRecords, skippedFiles } = await addTestLogsToDatabase(req.files);

    return res.status(200).json({
      message: 'Log files added to database successfully',
      insertedCount: insertedRecords.length,
      insertedRecords,
      skippedCount: skippedFiles.length,
      skippedFiles
    });
  } catch (e) {
    console.error('Log database insert error:', e);
    const mapped = mapPrismaError(e);
    if (mapped) {
      return res.status(500).json({ error: mapped });
    }
    return res.status(500).json({ error: 'Internal server error' });
  } finally {
    cleanupUploadedFiles(req.files || []);
  }
});

module.exports = router;
