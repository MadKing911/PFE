/**
 * Analysis Result Model
 * Represents the result of analyzing a batch of measurement files
 *
 * This model converts the JSON response from backend into a Dart object
 * Makes it easier to work with data in the UI (autocomplete, type safety)
 */

// Beginner tip:
// "Model" means a class that describes data structure used by the app.
// Here we convert raw JSON into typed Dart objects.

/// Analysis Result Class
/// Contains all statistics and anomalies from batch analysis
class AnalysisResult {
  // Message from backend
  final String message;

  // Total number of files analyzed
  final int totalFiles;

  // Number of files with anomalies
  final int anomalousFileCount;

  // List of filenames that have anomalies
  final List<String> anomalousFileNames;

  // Detailed statistics grouped by family code
  // Example: {'12345': {'totalCodes': 100, 'codesWithAnomalies': 5}}
  final Map<String, dynamic> codeStatsByFamily;

  // Count of files processed per family
  final Map<String, dynamic> familyFileStats;

  // Detailed mismatches organized by family and code
  final Map<String, dynamic> refMismatchMapByFamily;

  // List of files with reference value mismatches
  final List<AnomalousFile> filesWithRefDifferences;

  // List of files with general anomalies
  final List<AnomalousFile> anomalousFiles;

  // Summary for every analyzed file (including non-anomalous ones)
  final List<AnalyzedFileSummary> analyzedFiles;

  /// Constructor
  /// Initialize all fields
  AnalysisResult({
    required this.message,
    required this.totalFiles,
    required this.anomalousFileCount,
    required this.anomalousFileNames,
    required this.codeStatsByFamily,
    required this.familyFileStats,
    required this.refMismatchMapByFamily,
    required this.filesWithRefDifferences,
    required this.anomalousFiles,
    required this.analyzedFiles,
  });

  /// Factory Constructor: Create from JSON response
  /// Converts API response into AnalysisResult object
  /// This is called after the API returns data
  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
    // Convert anomalousFiles list from JSON to AnomalousFile objects
    List<AnomalousFile> files = [];
    if (json['anomalousFiles'] != null) {
      for (var item in json['anomalousFiles']) {
        files.add(AnomalousFile.fromJson(item));
      }
    }

    // Convert refDifferences list
    List<AnomalousFile> diffs = [];
    if (json['filesWithRefDifferences'] != null) {
      for (var item in json['filesWithRefDifferences']) {
        diffs.add(AnomalousFile.fromJson(item));
      }
    }

    // Convert all analyzed files (even if they have no anomaly).
    List<AnalyzedFileSummary> analyzed = [];
    if (json['analyzedFiles'] != null) {
      for (var item in json['analyzedFiles']) {
        analyzed.add(AnalyzedFileSummary.fromJson(item));
      }
    }

    // Create and return the AnalysisResult object
    return AnalysisResult(
      message: json['message'] ?? 'Analysis complete',
      totalFiles: json['totalFiles'] ?? 0,
      anomalousFileCount: json['anomalousFileCount'] ?? 0,
      anomalousFileNames: List<String>.from(json['anomalousFileNames'] ?? []),
      codeStatsByFamily: json['codeStatsByFamily'] ?? {},
      familyFileStats: json['familyFileStats'] ?? {},
      refMismatchMapByFamily: json['refMismatchMapByFamily'] ?? {},
      filesWithRefDifferences: diffs,
      anomalousFiles: files,
      analyzedFiles: analyzed,
    );
  }

  /// Calculate success percentage
  /// Returns percentage of files without anomalies
  double getSuccessPercentage() {
    if (totalFiles == 0) return 0;
    return ((totalFiles - anomalousFileCount) / totalFiles) * 100;
  }

  /// Get summary as string (useful for displaying in UI)
  String getSummary() {
    return 'Analyzed $totalFiles files: '
        '${totalFiles - anomalousFileCount} OK, '
        '$anomalousFileCount with anomalies';
  }
}

/// Anomalous File Class
/// Represents a single file that has anomalies
class AnomalousFile {
  // Name of the file
  final String fileName;

  // Family code (first 5 digits of filename)
  final String family;

  // Number of anomalies found
  final int anomalyCount;

  // List of specific anomalies
  final List<dynamic> anomalies;

  // Reference differences (if any)
  final List<dynamic> refMinMaxDifferences;

  // Total mismatch count for this file (can be greater than details list length)
  final int refMismatchCount;

  // Number of mismatch detail rows omitted from payload for safety
  final int refMismatchDetailsTruncated;

  /// Constructor
  AnomalousFile({
    required this.fileName,
    required this.family,
    required this.anomalyCount,
    required this.anomalies,
    this.refMinMaxDifferences = const [],
    this.refMismatchCount = 0,
    this.refMismatchDetailsTruncated = 0,
  });

  /// Factory Constructor: Create from JSON
  factory AnomalousFile.fromJson(Map<String, dynamic> json) {
    return AnomalousFile(
      fileName: json['fileName'] ?? 'Unknown',
      family: json['family'] ?? 'OTHER',
      anomalyCount: json['anomalyCount'] ?? 0,
      anomalies: json['anomalies'] ?? [],
      refMinMaxDifferences: json['refMinMaxDifferences'] ?? [],
      refMismatchCount: json['refMismatchCount'] ?? json['mismatchCount'] ?? 0,
      refMismatchDetailsTruncated: json['refMismatchDetailsTruncated'] ?? 0,
    );
  }

  /// Get anomaly summary for display
  String getSummary() {
    return '$fileName ($family) - $anomalyCount anomal${anomalyCount == 1 ? 'y' : 'ies'}';
  }
}

/// Upload Result Model
/// Response from uploading reference or analysis files
class UploadResult {
  // Success message
  final String message;

  // Number of files saved
  final int savedCount;

  // List of saved file names
  final List<String> savedFiles;

  /// Constructor
  UploadResult({
    required this.message,
    required this.savedCount,
    required this.savedFiles,
  });

  /// Factory Constructor: Create from JSON
  factory UploadResult.fromJson(Map<String, dynamic> json) {
    return UploadResult(
      message: json['message'] ?? 'Upload complete',
      savedCount: json['savedCount'] ?? 0,
      savedFiles: List<String>.from(json['savedFiles'] ?? []),
    );
  }
}

/// Per-file analysis summary returned for all uploaded files
class AnalyzedFileSummary {
  // Original file name.
  final String fileName;

  // Family/index code extracted from file naming rules.
  final String family;

  // Count of anomalies found by generic anomaly checks.
  final int anomalyCount;

  // Count of mismatches compared against reference ranges.
  final int refMismatchCount;

  // Whether backend found any reference rows for this family.
  final bool hasReferenceForFamily;

  AnalyzedFileSummary({
    required this.fileName,
    required this.family,
    required this.anomalyCount,
    required this.refMismatchCount,
    required this.hasReferenceForFamily,
  });

  factory AnalyzedFileSummary.fromJson(Map<String, dynamic> json) {
    return AnalyzedFileSummary(
      fileName: json['fileName'] ?? 'Unknown',
      family: json['family'] ?? 'OTHER',
      anomalyCount: json['anomalyCount'] ?? 0,
      refMismatchCount: json['refMismatchCount'] ?? 0,
      hasReferenceForFamily: json['hasReferenceForFamily'] ?? false,
    );
  }
}
