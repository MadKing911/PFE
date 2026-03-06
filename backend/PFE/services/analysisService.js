const { readUploadedFileText } = require('../utils/filesUtils');
const { extractFamilyFromFileName, rangeKey, parseMeasurementLine } = require('../utils/measurementParser');

const DEFAULT_MAX_REF_MISMATCH_DETAILS_PER_FILE = 200;
const parsedDetailLimit = Number.parseInt(process.env.MAX_REF_MISMATCH_DETAILS_PER_FILE || '', 10);
const MAX_REF_MISMATCH_DETAILS_PER_FILE =
  Number.isFinite(parsedDetailLimit) && parsedDetailLimit > 0
    ? parsedDetailLimit
    : DEFAULT_MAX_REF_MISMATCH_DETAILS_PER_FILE;

function analyzeUploadedFile(file, referenceByFamily) {
  const family = extractFamilyFromFileName(file.originalname);
  const referenceForFamily = referenceByFamily[family] || {};
  const hasReferenceForFamily = Object.keys(referenceForFamily).length > 0;
  const fileContent = readUploadedFileText(file);
  const lines = String(fileContent || '').split(/\r?\n/);

  const result = {
    fileName: file.originalname,
    family,
    hasReferenceForFamily,
    totalLines: 0,
    parsedLines: 0,
    anomalyCount: 0,
    refMismatchCount: 0,
    anomalies: [],
    refMinMaxDifferences: [],
    refMismatchDetailsTruncated: 0,
    codeSummary: {}
  };

  for (let lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    const line = lines[lineIndex];
    const trimmed = String(line || '').trim();
    if (!trimmed) continue;

    result.totalLines++;
    const parsed = parseMeasurementLine(trimmed);
    if (!parsed) continue;

    result.parsedLines++;
    if (!result.codeSummary[parsed.code]) result.codeSummary[parsed.code] = { total: 0, failed: 0 };
    result.codeSummary[parsed.code].total++;

    const expectedRanges = referenceForFamily[parsed.code];
    if (!expectedRanges) {
      result.anomalyCount++;
      result.codeSummary[parsed.code].failed++;
      result.anomalies.push(`line ${lineIndex + 1}: ${trimmed}`);
      continue;
    }

    const actualRangeKey = rangeKey(parsed.minBase, parsed.maxBase);
    if (!expectedRanges.rangeKeys.has(actualRangeKey)) {
      const expectedRangesDisplay = Object.values(expectedRanges.rangesByKey || {}).map((range) => ({
        min: range.minDisplay,
        max: range.maxDisplay,
        sourceFiles: Array.from(new Set((range.sources || []).map((source) => source.fileName)))
      }));

      result.anomalyCount++;
      result.refMismatchCount++;
      result.codeSummary[parsed.code].failed++;
      if (result.refMinMaxDifferences.length < MAX_REF_MISMATCH_DETAILS_PER_FILE) {
        result.refMinMaxDifferences.push({
          code: parsed.code,
          actualMin: parsed.minDisplay,
          actualMax: parsed.maxDisplay,
          actual: `(${parsed.minDisplay}, ${parsed.maxDisplay})`,
          expected: expectedRangesDisplay.map((range) => `(${range.min}, ${range.max})`),
          expectedRanges: expectedRangesDisplay,
          lineNumber: lineIndex + 1,
          lineText: trimmed
        });
      } else {
        result.refMismatchDetailsTruncated++;
      }
    }
  }

  return result;
}

function buildCodeStatsByFamily(analysis) {
  const stats = {};

  for (const result of analysis) {
    const family = result.family;
    if (!stats[family]) stats[family] = {};

    for (const [code, codeStats] of Object.entries(result.codeSummary || {})) {
      if (!stats[family][code]) {
        stats[family][code] = { total: 0, failed: 0 };
      }
      stats[family][code].total += Number(codeStats.total || 0);
      stats[family][code].failed += Number(codeStats.failed || 0);
    }
  }

  return stats;
}

function buildFamilyFileStats(analysis) {
  const stats = {};

  for (const result of analysis) {
    const family = result.family;
    if (!stats[family]) {
      stats[family] = {
        failedFiles: 0,
        totalFiles: 0,
        anomalousFileCount: 0,
        fileCount: 0
      };
    }

    stats[family].totalFiles++;
    stats[family].fileCount++;
    if (result.anomalyCount > 0) {
      stats[family].failedFiles++;
      stats[family].anomalousFileCount++;
    }
  }

  return stats;
}

function buildRefMismatchMapByFamily(analysis) {
  const mismatchMap = {};

  for (const result of analysis) {
    const family = result.family;
    if (!mismatchMap[family]) mismatchMap[family] = {};

    for (const diff of result.refMinMaxDifferences || []) {
      if (!mismatchMap[family][diff.code]) mismatchMap[family][diff.code] = [];

      mismatchMap[family][diff.code].push({
        fileName: result.fileName,
        lineNumber: diff.lineNumber,
        actualRange: diff.actual,
        expectedRanges: diff.expected,
        lineText: diff.lineText
      });
    }
  }

  return mismatchMap;
}

module.exports = {
  analyzeUploadedFile,
  buildCodeStatsByFamily,
  buildFamilyFileStats,
  buildRefMismatchMapByFamily
};
