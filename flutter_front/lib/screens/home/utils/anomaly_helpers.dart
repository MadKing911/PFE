import 'package:anomaly_filter/models/analysis_result.dart';
import 'package:anomaly_filter/utils/measurement_parsing_utils.dart';

import '../models/index_stat.dart';

/// Convert "actual" mismatch values to display text.
///
/// Backend can send either:
/// - one value in `actual`, or
/// - a range in `actualMin` + `actualMax`.
String formatActualRange(Map<String, dynamic> map) {
  return MeasurementParsingUtils.formatActualRange(map);
}

/// Convert expected/reference ranges to a user-friendly list of strings.
///
/// Backend sometimes sends:
/// - `expectedRanges` list of maps, or
/// - `expected` as fallback.
List<String> formatExpectedRanges(Map<String, dynamic> map) {
  return MeasurementParsingUtils.formatExpectedRanges(map);
}

/// Check if filename represents a PASS file.
///
/// Important rule:
/// - Must contain PASS token
/// - Must NOT contain FAIL token
bool isPassFileName(String fileName) {
  return MeasurementParsingUtils.isPassFileName(fileName);
}

/// Exclude families that start with `9` from mismatch index UI.
bool isExcludedMismatchIndex(String family) => family.startsWith('9');

/// Build index stats for PASS files only.
List<IndexStat> buildIndexStats(AnalysisResult result) {
  final passSummaries = result.analyzedFiles
      .where((file) =>
          isPassFileName(file.fileName) &&
          !isExcludedMismatchIndex(file.family))
      .toList();

  final byIndex = <String, IndexStat>{};

  for (final file in passSummaries) {
    final current = byIndex[file.family] ??
        IndexStat(
          index: file.family,
          passFileCount: 0,
          passMismatchCount: 0,
          hasReferenceForFamily: true,
        );

    byIndex[file.family] = current.addFile(
      mismatchCount: file.refMismatchCount,
      hasReference: file.hasReferenceForFamily,
    );
  }

  // Sort to keep UI stable and predictable for users.
  final stats = byIndex.values.toList();
  stats.sort((a, b) => a.index.compareTo(b.index));
  return stats;
}

/// Return anomaly details only for the currently selected index.
List<AnomalousFile> buildSelectedIndexAnomalies({
  required AnalysisResult result,
  required String selectedIndexCode,
}) {
  return result.filesWithRefDifferences
      .where((file) =>
          isPassFileName(file.fileName) &&
          !isExcludedMismatchIndex(file.family) &&
          file.family == selectedIndexCode)
      .toList();
}
