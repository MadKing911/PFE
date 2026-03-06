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
  analyzeUploadedFile,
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

module.exports = router;
