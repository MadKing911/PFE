/// Home Screen
/// Main UI of the Flutter app
/// Allows users to:
/// 1. Upload and analyze measurement files
/// 2. Upload reference files
/// 3. View analysis results with anomalies
///
/// For junior developers:
/// - This demonstrates how to use ApiService in UI
/// - Shows error handling and loading states
/// - Uses widgets to organize UI components
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:anomaly_filter/services/api_service.dart';
import 'package:anomaly_filter/models/analysis_result.dart';
import 'package:anomaly_filter/screens/component_chart_screen.dart';
import 'package:anomaly_filter/screens/mismatch_details_screen.dart';
import 'package:anomaly_filter/utils/measurement_parsing_utils.dart';

/// Home Screen Widget
/// Main page of the application
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Home Screen State
/// Manages the state (data and UI updates) of the home screen
class _HomeScreenState extends State<HomeScreen> {
  static const int mismatchFilesPageSize = 20;

  // Track if currently loading (showing spinner)
  bool isAnalyzing = false;
  bool isImportingReferences = false;
  bool isLoadingReferenceStats = false;
  Timer? referenceStatsRetryTimer;
  int referenceStatsRetryAttempts = 0;

  // Store analysis results
  AnalysisResult? analysisResult;

  // Store error message if something goes wrong
  String? errorMessage;
  int? importedReferenceFilesCount;
  String referenceStatsSource = 'database';
  String? analysisBatchProgressText;
  String? referenceBatchProgressText;

  // Track selected files for analysis
  List<PlatformFile> selectedFiles = [];

  // Track selected reference files
  List<PlatformFile> selectedRefFiles = [];

  // Selected index for anomaly detail filtering
  String? selectedIndexCode;
  String? expandedMismatchIndexCode;
  int visibleMismatchFilesCount = mismatchFilesPageSize;
  bool showComponentChartOptions = false;
  bool isPreparingComponentChart = false;
  bool isOpeningMismatchPage = false;
  String? preparingComponentCode;

  // Helper getter: true when any long operation is running.
  // Used to disable buttons and prevent overlapping actions.
  bool get isBusy => isAnalyzing || isImportingReferences;

  @override
  void initState() {
    super.initState();
    _loadReferenceImportStats();
  }

  @override
  void dispose() {
    referenceStatsRetryTimer?.cancel();
    super.dispose();
  }

  /// Load imported reference stats from backend.
  ///
  /// If backend is temporarily unavailable, we retry a few times.
  Future<void> _loadReferenceImportStats() async {
    setState(() => isLoadingReferenceStats = true);

    try {
      final stats = await ApiService.getReferenceImportStats();
      if (!mounted) return;

      setState(() {
        importedReferenceFilesCount =
            (stats['importedFiles'] as num?)?.toInt() ?? 0;
        referenceStatsSource = (stats['source'] ?? 'database').toString();
        isLoadingReferenceStats = false;
      });
      referenceStatsRetryAttempts = 0;
      referenceStatsRetryTimer?.cancel();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        importedReferenceFilesCount = null;
        isLoadingReferenceStats = false;
      });
      _scheduleReferenceStatsRetry();
    }
  }

  /// Retry loader with delay, up to 5 attempts.
  void _scheduleReferenceStatsRetry() {
    if (referenceStatsRetryAttempts >= 5) return;
    referenceStatsRetryTimer?.cancel();
    referenceStatsRetryAttempts++;
    referenceStatsRetryTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      _loadReferenceImportStats();
    });
  }

  /// Handle file selection for analysis
  /// Called when user taps "Select Files" button
  Future<void> _pickAnalysisFiles() async {
    try {
      // Clear previous error message
      setState(() => errorMessage = null);

      // Use ApiService to open file picker
      // allowMultiple: true means user can select multiple files
      List<PlatformFile> files =
          await ApiService.pickFiles(allowMultiple: true);

      // Update UI with selected files
      setState(() {
        selectedFiles = files;
      });

      // Inform user how many files selected
      if (files.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Selected ${files.length} file(s) for analysis')),
        );
      }
    } catch (e) {
      // Show error if file picker fails
      setState(() => errorMessage = 'Error selecting files: $e');
    }
  }

  /// Handle file selection for reference files
  /// Called when user taps "Select Reference Files" button
  Future<void> _pickReferenceFiles() async {
    try {
      setState(() => errorMessage = null);

      // Open file picker for reference files
      List<PlatformFile> files =
          await ApiService.pickFiles(allowMultiple: true);

      if (files.isEmpty) return;
      if (!mounted) return;

      setState(() => selectedRefFiles = files);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Selected ${files.length} reference file(s)')),
      );
    } catch (e) {
      setState(() => errorMessage = 'Error selecting reference files: $e');
    }
  }

  /// Upload reference files to backend
  /// Called when user taps "Upload Reference" button
  Future<void> _uploadReferenceFiles() async {
    // Check if files selected
    if (selectedRefFiles.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select reference files first')),
        );
      }
      return;
    }

    try {
      // Show loading indicator
      setState(() {
        isImportingReferences = true;
        errorMessage = null;
        referenceBatchProgressText = null;
        analysisBatchProgressText = null;
        // Clear previous analysis view while references are being updated.
        analysisResult = null;
        selectedIndexCode = null;
        expandedMismatchIndexCode = null;
        visibleMismatchFilesCount = mismatchFilesPageSize;
        showComponentChartOptions = false;
        isPreparingComponentChart = false;
        isOpeningMismatchPage = false;
        preparingComponentCode = null;
      });
      await Future<void>.delayed(const Duration(milliseconds: 16));

      // Call API to upload reference files
      final result = await ApiService.uploadReferenceFiles(
        selectedRefFiles,
        onBatchProgress: (currentBatch, totalBatches) {
          if (!mounted) return;
          setState(() {
            referenceBatchProgressText =
                'Importing batch $currentBatch/$totalBatches...';
          });
        },
      );
      final insertedCount =
          result['insertedCount'] ?? result['savedCount'] ?? 0;
      final updatedCount = result['updatedCount'] ?? 0;
      final skippedCount = result['skippedCount'] ?? 0;
      final savedCount = result['savedCount'] ?? 0;
      final fallbackToFilesystem = result['fallbackToFilesystem'] == true;
      final databaseError = result['databaseError']?.toString();
      final parts = <String>['Inserted: $insertedCount'];
      if (updatedCount > 0) parts.add('updated: $updatedCount');
      if (skippedCount > 0) parts.add('skipped: $skippedCount');

      // Show success message only if widget is still mounted
      if (mounted) {
        final message = fallbackToFilesystem
            ? 'Database unavailable. Saved $savedCount file(s) to REF folder.'
            : parts.join(', ');
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }

      // Clear selected files
      setState(() {
        selectedRefFiles = [];
        isImportingReferences = false;
        referenceBatchProgressText = null;
        if (fallbackToFilesystem &&
            databaseError != null &&
            databaseError.isNotEmpty) {
          errorMessage = databaseError;
        }
      });

      await _loadReferenceImportStats();
    } catch (e) {
      // Show error message
      setState(() {
        errorMessage = e.toString();
        isImportingReferences = false;
        referenceBatchProgressText = null;
      });
    }
  }

  /// Analyze uploaded files
  /// Called when user taps "Analyze" button
  /// Sends files to backend and displays results
  Future<void> _analyzeFiles() async {
    // Check if files selected
    if (selectedFiles.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select files to analyze')),
        );
      }
      return;
    }

    try {
      // Show loading spinner
      setState(() {
        isAnalyzing = true;
        errorMessage = null;
        analysisBatchProgressText = null;
        analysisResult = null;
        selectedIndexCode = null;
        expandedMismatchIndexCode = null;
        visibleMismatchFilesCount = mismatchFilesPageSize;
        showComponentChartOptions = false;
        isPreparingComponentChart = false;
        isOpeningMismatchPage = false;
        preparingComponentCode = null;
      });
      await Future<void>.delayed(const Duration(milliseconds: 16));

      // Call API to analyze files
      final resultJson = await ApiService.analyzeBatch(
        selectedFiles,
        onBatchProgress: (currentBatch, totalBatches) {
          if (!mounted) return;
          setState(() {
            analysisBatchProgressText =
                'Analyzing batch $currentBatch/$totalBatches...';
          });
        },
      );
      final result = AnalysisResult.fromJson(resultJson);

      // Store analysis output for anomaly section rendering
      setState(() {
        analysisResult = result;
        isAnalyzing = false;
        analysisBatchProgressText = null;
        selectedIndexCode = null;
        expandedMismatchIndexCode = null;
        visibleMismatchFilesCount = mismatchFilesPageSize;
        showComponentChartOptions = false;
        isPreparingComponentChart = false;
        isOpeningMismatchPage = false;
        preparingComponentCode = null;
      });

      // Show success notification only if widget still mounted
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Analysis complete: ${result.getSummary()}'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      // Handle error
      setState(() {
        errorMessage = e.toString();
        isAnalyzing = false;
        analysisBatchProgressText = null;
      });

      // Show error notification
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Build the whole page.
    // Flutter may call this method many times after setState().
    return Scaffold(
      // App bar at top with title
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Anomaly Filter'),
            SizedBox(height: 4),
            Text(
              'Upload and analyze measurement files',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        elevation: 5,
        backgroundColor: Colors.blueAccent,
      ),
      // Main scrollable content
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ERROR MESSAGE CARD - Displays if something goes wrong
            if (errorMessage != null)
              Card(
                color: Colors.red[100],
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.error, color: Colors.red),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          errorMessage!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (errorMessage != null) const SizedBox(height: 16),

            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final isMobile = constraints.maxWidth < 600;

                final referenceSection = _buildSection(
                  title: 'Reference Files',
                  subtitle: 'Upload standard/expected measurement values',
                  button: ElevatedButton.icon(
                    onPressed: isBusy ? null : _pickReferenceFiles,
                    icon: const Icon(Icons.file_upload),
                    label: const Text('Select Reference Files'),
                  ),
                  secondaryButton: selectedRefFiles.isNotEmpty
                      ? ElevatedButton(
                          onPressed: isBusy ? null : _uploadReferenceFiles,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                          ),
                          child: isImportingReferences
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white),
                                  ),
                                )
                              : const Text('Upload Reference Files'),
                        )
                      : null,
                  footer: _buildReferenceFooter(),
                  isMobile: isMobile,
                );

                final analyzeSection = _buildSection(
                  title: 'Analyze Files',
                  subtitle: 'Select files to compare against reference',
                  button: ElevatedButton.icon(
                    onPressed: isBusy ? null : _pickAnalysisFiles,
                    icon: const Icon(Icons.file_upload),
                    label: const Text('Select Files to Analyze'),
                  ),
                  secondaryButton: selectedFiles.isNotEmpty
                      ? ElevatedButton(
                          onPressed: isBusy ? null : _analyzeFiles,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                          ),
                          child: isAnalyzing
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white),
                                  ),
                                )
                              : const Text('Analyze Files'),
                        )
                      : null,
                  footer: _buildAnalyzeBatchProgressInfo(),
                  isMobile: isMobile,
                );

                if (!isWide) {
                  return Column(
                    children: [
                      referenceSection,
                      const SizedBox(height: 20),
                      analyzeSection,
                    ],
                  );
                }

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: referenceSection),
                      const SizedBox(width: 16),
                      Expanded(child: analyzeSection),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 20),

            // Anomaly section (index buttons + mismatch locations)
            if (analysisResult != null) _buildAnomaliesSection(analysisResult!),
          ],
        ),
      ),
    );
  }

  /// Helper widget to build consistent section design
  /// Used for both reference files and analysis files sections
  Widget _buildSection({
    required String title,
    required String subtitle,
    required Widget button,
    Widget? secondaryButton,
    Widget? footer,
    bool isMobile = false,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
            const SizedBox(height: 16),
            button,
            if (secondaryButton != null) ...[
              const SizedBox(height: 10),
              secondaryButton,
            ],
            if (footer != null) ...[
              const SizedBox(height: 10),
              footer,
            ],
            if (isMobile) const SizedBox(height: 2),
          ],
        ),
      ),
    );
  }

  Widget _buildReferenceImportInfo() {
    // Show progressive status text depending on current load state.
    if (isLoadingReferenceStats) {
      return Text(
        'Imported files: loading...',
        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
      );
    }

    if (importedReferenceFilesCount == null) {
      return Text(
        'Imported files: unavailable.',
        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
      );
    }

    final count = importedReferenceFilesCount!;
    if (referenceStatsSource == 'filesystem') {
      return Text(
        'Imported files: $count',
        style: TextStyle(fontSize: 12, color: Colors.orange[800]),
      );
    }

    return Text(
      'Imported files: $count',
      style: TextStyle(fontSize: 12, color: Colors.grey[700]),
    );
  }

  Widget _buildReferenceFooter() {
    // Footer can show both import count + live batch progress.
    final progress = _buildReferenceBatchProgressInfo();
    if (progress == null) {
      return _buildReferenceImportInfo();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildReferenceImportInfo(),
        const SizedBox(height: 4),
        progress,
      ],
    );
  }

  Widget? _buildReferenceBatchProgressInfo() {
    // Hide widget when not currently importing.
    if (!isImportingReferences || referenceBatchProgressText == null) {
      return null;
    }

    return Text(
      referenceBatchProgressText!,
      style: TextStyle(fontSize: 12, color: Colors.blue[700]),
    );
  }

  Widget? _buildAnalyzeBatchProgressInfo() {
    // Hide widget when not currently analyzing.
    if (!isAnalyzing || analysisBatchProgressText == null) {
      return null;
    }

    return Text(
      analysisBatchProgressText!,
      style: TextStyle(fontSize: 12, color: Colors.blue[700]),
    );
  }

  String _formatActualRange(Map<String, dynamic> map) {
    return MeasurementParsingUtils.formatActualRange(map);
  }

  List<String> _formatExpectedRanges(Map<String, dynamic> map) {
    return MeasurementParsingUtils.formatExpectedRanges(map);
  }

  bool _isPassFileName(String fileName) {
    return MeasurementParsingUtils.isPassFileName(fileName);
  }

  int _monthNumber(String monthAbbreviation) {
    const months = {
      'JAN': 1,
      'FEB': 2,
      'MAR': 3,
      'APR': 4,
      'MAY': 5,
      'JUN': 6,
      'JUL': 7,
      'AUG': 8,
      'SEP': 9,
      'OCT': 10,
      'NOV': 11,
      'DEC': 12,
    };
    return months[monthAbbreviation.toUpperCase()] ?? 1;
  }

  DateTime? _extractTimestampFromFileName(String fileName) {
    final match =
        RegExp(r'_(\d{2})-([A-Za-z]{3})-(\d{2})_(\d{2})(\d{2})(\d{2})')
            .firstMatch(fileName);

    if (match == null) {
      return null;
    }

    final day = int.tryParse(match.group(1) ?? '') ?? 1;
    final month = _monthNumber(match.group(2) ?? 'JAN');
    final year = 2000 + (int.tryParse(match.group(3) ?? '') ?? 0);
    final hour = int.tryParse(match.group(4) ?? '') ?? 0;
    final minute = int.tryParse(match.group(5) ?? '') ?? 0;
    final second = int.tryParse(match.group(6) ?? '') ?? 0;

    return DateTime(year, month, day, hour, minute, second);
  }

  DateTime? _extractTimestampFromLineText(String lineText) {
    if (lineText.trim().isEmpty) return null;

    final isoMatch = RegExp(
      r'(\d{4})[-/](\d{2})[-/](\d{2})[T _](\d{2}):(\d{2}):(\d{2})',
      caseSensitive: false,
    ).firstMatch(lineText);
    if (isoMatch != null) {
      final year = int.tryParse(isoMatch.group(1) ?? '');
      final month = int.tryParse(isoMatch.group(2) ?? '');
      final day = int.tryParse(isoMatch.group(3) ?? '');
      final hour = int.tryParse(isoMatch.group(4) ?? '');
      final minute = int.tryParse(isoMatch.group(5) ?? '');
      final second = int.tryParse(isoMatch.group(6) ?? '');
      if ([year, month, day, hour, minute, second].every((v) => v != null)) {
        return DateTime(year!, month!, day!, hour!, minute!, second!);
      }
    }

    final textDateMatch = RegExp(
      r'(\d{2})-([A-Za-z]{3})-(\d{2})[_ T](\d{2})[:]?(\d{2})[:]?(\d{2})',
      caseSensitive: false,
    ).firstMatch(lineText);
    if (textDateMatch != null) {
      final day = int.tryParse(textDateMatch.group(1) ?? '');
      final month = _monthNumber(textDateMatch.group(2) ?? 'JAN');
      final yearPart = int.tryParse(textDateMatch.group(3) ?? '');
      final hour = int.tryParse(textDateMatch.group(4) ?? '');
      final minute = int.tryParse(textDateMatch.group(5) ?? '');
      final second = int.tryParse(textDateMatch.group(6) ?? '');
      if (day != null &&
          yearPart != null &&
          hour != null &&
          minute != null &&
          second != null) {
        return DateTime(2000 + yearPart, month, day, hour, minute, second);
      }
    }

    return null;
  }

  DateTime _resolveMeasurementTimestamp({
    required String fileName,
    required String lineText,
    required int fallbackOrder,
    required DateTime? previousTimestamp,
  }) {
    final fromFile = _extractTimestampFromFileName(fileName);
    final fromLine = _extractTimestampFromLineText(lineText);
    if (fromLine != null) return fromLine;
    if (fromFile != null) {
      return fromFile.add(Duration(milliseconds: fallbackOrder));
    }
    if (previousTimestamp != null) {
      return previousTimestamp.add(const Duration(milliseconds: 1));
    }
    return DateTime(2000, 1, 1).add(Duration(seconds: fallbackOrder));
  }

  double? _parseActualValueFromLineText(String lineText, String code) {
    return MeasurementParsingUtils.extractActualValueFromLineText(
      lineText: lineText,
      expectedCode: code,
    );
  }

  List<Map<String, double>> _extractExpectedRangePairs(
      Map<String, dynamic> map) {
    return MeasurementParsingUtils.extractExpectedRangePairs(map);
  }

  Map<String, double>? _extractActualRange(
    Map<String, dynamic> map, {
    String? expectedCode,
  }) {
    return MeasurementParsingUtils.extractActualRange(
      map,
      expectedCode: expectedCode,
    );
  }

  Map<String, double>? _chooseClosestReferenceRange(
    List<Map<String, double>> ranges,
    double actualMin,
    double actualMax,
  ) {
    if (ranges.isEmpty) return null;
    ranges.sort((a, b) {
      final scoreA =
          (a['min']! - actualMin).abs() + (a['max']! - actualMax).abs();
      final scoreB =
          (b['min']! - actualMin).abs() + (b['max']! - actualMax).abs();
      return scoreA.compareTo(scoreB);
    });
    return ranges.first;
  }

  Future<List<ComponentChartPoint>> _buildComponentChartPoints({
    required String componentCode,
    required List<AnomalousFile> anomalies,
  }) async {
    final points = <ComponentChartPoint>[];
    var sequence = 0;
    var processedDiffCount = 0;
    DateTime? previousTimestamp;

    for (final file in anomalies) {
      for (final diff in file.refMinMaxDifferences) {
        final map =
            diff is Map ? Map<String, dynamic>.from(diff) : <String, dynamic>{};
        if ((map['code']?.toString() ?? '') != componentCode) continue;
        final lineNumber =
            int.tryParse(map['lineNumber']?.toString() ?? '') ?? 0;
        final lineText = map['lineText']?.toString() ?? '';

        final parsedActualValue = _parseActualValueFromLineText(
          lineText,
          componentCode,
        );
        final actualRange =
            _extractActualRange(map, expectedCode: componentCode);
        final actualMin = actualRange?['min'] ?? parsedActualValue;
        final actualMax = actualRange?['max'] ?? parsedActualValue;
        if (actualMin == null || actualMax == null) {
          debugPrint(
            '[chart-parser] Skipping malformed entry for $componentCode in ${file.fileName}:$lineNumber',
          );
          continue;
        }

        final actualValue = parsedActualValue ?? ((actualMin + actualMax) / 2);
        if (!actualMin.isFinite ||
            !actualMax.isFinite ||
            !actualValue.isFinite) {
          continue;
        }

        final ranges = _extractExpectedRangePairs(map);
        final closestRange =
            _chooseClosestReferenceRange(ranges, actualMin, actualMax);
        final referenceRange =
            closestRange ?? {'min': actualMin, 'max': actualMax};
        final referenceMin = referenceRange['min']!;
        final referenceMax = referenceRange['max']!;
        if (!referenceMin.isFinite || !referenceMax.isFinite) {
          debugPrint(
            '[chart-parser] Skipping invalid reference range for $componentCode in ${file.fileName}:$lineNumber',
          );
          continue;
        }
        final timestamp = _resolveMeasurementTimestamp(
          fileName: file.fileName,
          lineText: lineText,
          fallbackOrder: sequence,
          previousTimestamp: previousTimestamp,
        );
        previousTimestamp = timestamp;

        points.add(
          ComponentChartPoint(
            time: timestamp,
            actualValue: actualValue,
            actualMin: actualMin,
            actualMax: actualMax,
            referenceMin: referenceMin,
            referenceMax: referenceMax,
            fileName: file.fileName,
            lineNumber: lineNumber,
          ),
        );
        sequence++;
        processedDiffCount++;

        if (processedDiffCount % 400 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }
    }

    points.sort((a, b) => a.time.compareTo(b.time));
    return points;
  }

  List<String> _extractMismatchComponents(List<AnomalousFile> files) {
    final diffs = <dynamic>[];
    for (final file in files) {
      diffs.addAll(file.refMinMaxDifferences);
    }
    return MeasurementParsingUtils.extractComponentCodesFromDiffs(diffs);
  }

  Widget _buildAnomaliesSection(AnalysisResult result) {
    final passSummaries = result.analyzedFiles
        .where((file) => _isPassFileName(file.fileName))
        .toList();

    final indexMap = <String, Map<String, dynamic>>{};
    for (final file in passSummaries) {
      final index = file.family;
      final current = indexMap[index] ??
          {
            'index': index,
            'passFileCount': 0,
            'passMismatchCount': 0,
            'hasReferenceForFamily': true,
          };

      current['passFileCount'] = (current['passFileCount'] as int) + 1;
      current['passMismatchCount'] =
          (current['passMismatchCount'] as int) + file.refMismatchCount;
      current['hasReferenceForFamily'] =
          (current['hasReferenceForFamily'] as bool) &&
              file.hasReferenceForFamily;
      indexMap[index] = current;
    }

    final indexStats = indexMap.values.toList()
      ..sort((a, b) => (a['index'] as String).compareTo(b['index'] as String));

    Map<String, dynamic>? selectedIndexStat;
    if (selectedIndexCode != null) {
      for (final item in indexStats) {
        if (item['index'] == selectedIndexCode) {
          selectedIndexStat = item;
          break;
        }
      }
    }

    Map<String, dynamic>? expandedIndexStat;
    if (expandedMismatchIndexCode != null) {
      for (final item in indexStats) {
        if (item['index'] == expandedMismatchIndexCode) {
          expandedIndexStat = item;
          break;
        }
      }
    }

    final expandedIndexAnomalies = expandedMismatchIndexCode == null
        ? <AnomalousFile>[]
        : result.filesWithRefDifferences
            .where((file) =>
                _isPassFileName(file.fileName) &&
                file.family == expandedMismatchIndexCode)
            .toList();
    final expandedIndexComponents =
        showComponentChartOptions && expandedMismatchIndexCode != null
            ? _extractMismatchComponents(expandedIndexAnomalies)
            : const <String>[];

    final selectedIndexAnomalies = selectedIndexCode == null
        ? <AnomalousFile>[]
        : result.filesWithRefDifferences
            .where((file) =>
                _isPassFileName(file.fileName) &&
                file.family == selectedIndexCode)
            .toList();
    final visibleSelectedIndexAnomalies =
        selectedIndexAnomalies.take(visibleMismatchFilesCount).toList();
    final remainingSelectedIndexAnomalies =
        selectedIndexAnomalies.length - visibleSelectedIndexAnomalies.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (indexStats.isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Index Statistics',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: indexStats.map((item) {
                      final index = item['index'] as String;
                      final passFiles = item['passFileCount'] as int;
                      final passMismatchCount =
                          item['passMismatchCount'] as int;
                      final hasReferenceForFamily =
                          item['hasReferenceForFamily'] as bool;
                      final hasMismatch =
                          hasReferenceForFamily && passMismatchCount > 0;
                      final isActionExpanded =
                          expandedMismatchIndexCode == index;
                      final isSelected = selectedIndexCode == index;
                      final MaterialColor baseColor = !hasReferenceForFamily
                          ? Colors.orange
                          : (passMismatchCount > 0 ? Colors.red : Colors.green);
                      final String suffixLabel = !hasReferenceForFamily
                          ? 'no reference'
                          : (passMismatchCount > 0
                              ? '$passMismatchCount mismatches'
                              : 'no mismatches');

                      return ElevatedButton(
                        onPressed: () {
                          setState(() {
                            if (hasMismatch) {
                              if (isActionExpanded) {
                                expandedMismatchIndexCode = null;
                                showComponentChartOptions = false;
                              } else {
                                expandedMismatchIndexCode = index;
                                showComponentChartOptions = false;
                                selectedIndexCode = null;
                                visibleMismatchFilesCount =
                                    mismatchFilesPageSize;
                              }
                            } else {
                              selectedIndexCode = index;
                              expandedMismatchIndexCode = null;
                              showComponentChartOptions = false;
                              visibleMismatchFilesCount = mismatchFilesPageSize;
                            }
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: (isSelected || isActionExpanded)
                              ? baseColor.shade700
                              : baseColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                        ),
                        child: Text(
                            'Index $index - PASS files: $passFiles ($suffixLabel)'),
                      );
                    }).toList(),
                  ),
                  if (expandedMismatchIndexCode != null) ...[
                    const SizedBox(height: 12),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Index $expandedMismatchIndexCode actions',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Colors.red[700],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ElevatedButton.icon(
                                onPressed: isOpeningMismatchPage
                                    ? null
                                    : () async {
                                        final indexCode =
                                            expandedMismatchIndexCode;
                                        if (indexCode == null) return;

                                        final hasReference =
                                            (expandedIndexStat?[
                                                        'hasReferenceForFamily']
                                                    as bool?) ??
                                                true;
                                        final mismatchCount =
                                            (expandedIndexStat?[
                                                        'passMismatchCount']
                                                    as int?) ??
                                                0;

                                        setState(() {
                                          isOpeningMismatchPage = true;
                                          selectedIndexCode = null;
                                          showComponentChartOptions = false;
                                        });

                                        await Future<void>.delayed(
                                            const Duration(milliseconds: 16));
                                        if (!mounted) return;

                                        try {
                                          await Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  MismatchDetailsScreen(
                                                result: result,
                                                indexCode: indexCode,
                                                hasReferenceForFamily:
                                                    hasReference,
                                                passMismatchCount:
                                                    mismatchCount,
                                              ),
                                            ),
                                          );
                                        } finally {
                                          if (mounted) {
                                            setState(() {
                                              isOpeningMismatchPage = false;
                                            });
                                          }
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white,
                                ),
                                icon: isOpeningMismatchPage
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                  Colors.white),
                                        ),
                                      )
                                    : const Icon(Icons.list_alt),
                                label: Text(isOpeningMismatchPage
                                    ? 'Loading...'
                                    : 'Mismatches'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    showComponentChartOptions = true;
                                    selectedIndexCode = null;
                                  });
                                },
                                icon: const Icon(Icons.show_chart),
                                label: const Text('Component Chart'),
                              ),
                            ],
                          ),
                          if (showComponentChartOptions) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Components with mismatches',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey[700]),
                            ),
                            const SizedBox(height: 8),
                            if (isPreparingComponentChart) ...[
                              Row(
                                children: [
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      preparingComponentCode == null
                                          ? 'Loading chart data...'
                                          : 'Loading chart data for $preparingComponentCode...',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.blue[700]),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (expandedIndexComponents.isEmpty)
                              Text(
                                'No mismatch component found for this index.',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey[600]),
                              )
                            else
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: expandedIndexComponents.map((code) {
                                  return ActionChip(
                                    label: Text(code),
                                    onPressed: isPreparingComponentChart
                                        ? null
                                        : () async {
                                            if (mounted) {
                                              setState(() {
                                                isPreparingComponentChart =
                                                    true;
                                                preparingComponentCode = code;
                                              });
                                            }
                                            await Future<void>.delayed(
                                                const Duration(
                                                    milliseconds: 16));

                                            List<ComponentChartPoint> points =
                                                const <ComponentChartPoint>[];
                                            try {
                                              points =
                                                  await _buildComponentChartPoints(
                                                componentCode: code,
                                                anomalies:
                                                    expandedIndexAnomalies,
                                              );
                                            } catch (e) {
                                              if (mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'Unable to prepare chart data: $e',
                                                    ),
                                                  ),
                                                );
                                              }
                                              return;
                                            } finally {
                                              if (mounted) {
                                                setState(() {
                                                  isPreparingComponentChart =
                                                      false;
                                                  preparingComponentCode = null;
                                                });
                                              }
                                            }
                                            if (!mounted) return;

                                            if (points.isEmpty) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'No chartable data found for this component.',
                                                  ),
                                                ),
                                              );
                                              return;
                                            }

                                            await Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ComponentChartScreen(
                                                  indexCode:
                                                      expandedMismatchIndexCode!,
                                                  componentCode: code,
                                                  points: points,
                                                ),
                                              ),
                                            );
                                          },
                                  );
                                }).toList(),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (selectedIndexCode != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Anomaly Locations - Index $selectedIndexCode',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(),
                  if (selectedIndexStat == null)
                    Text(
                      'No PASS files found for this index.',
                      style: TextStyle(color: Colors.grey[700], fontSize: 12),
                    )
                  else if (!(selectedIndexStat['hasReferenceForFamily']
                      as bool))
                    Text(
                      'No reference files found for this index.',
                      style: TextStyle(
                          color: Colors.orange[800],
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    )
                  else if ((selectedIndexStat['passMismatchCount'] as int) == 0)
                    Text(
                      'No mismatches for PASS files in this index.',
                      style: TextStyle(
                          color: Colors.green[700],
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    )
                  else if (selectedIndexAnomalies.isEmpty)
                    Text(
                      'No anomalies for this index.',
                      style: TextStyle(color: Colors.green[700], fontSize: 12),
                    ),
                  if (selectedIndexAnomalies.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Showing ${visibleSelectedIndexAnomalies.length} of ${selectedIndexAnomalies.length} files',
                        style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                      ),
                    ),
                  ...visibleSelectedIndexAnomalies.map((file) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Builder(builder: (context) {
                              final mismatchCount = file.refMismatchCount > 0
                                  ? file.refMismatchCount
                                  : file.refMinMaxDifferences.length;
                              return Text(
                                '${file.fileName} (Index ${file.family}) - $mismatchCount mismatch${mismatchCount == 1 ? '' : 'es'}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              );
                            }),
                            const SizedBox(height: 4),
                            Text(
                              'Mismatches: ${file.refMismatchCount > 0 ? file.refMismatchCount : file.refMinMaxDifferences.length}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.red[700],
                              ),
                            ),
                            if (file.refMismatchDetailsTruncated > 0)
                              Text(
                                'Showing first ${file.refMinMaxDifferences.length} mismatch locations (${file.refMismatchDetailsTruncated} more not shown).',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.orange[800],
                                ),
                              ),
                            const SizedBox(height: 6),
                            ...file.refMinMaxDifferences.take(12).map((diff) {
                              final map = diff is Map
                                  ? Map<String, dynamic>.from(diff)
                                  : <String, dynamic>{};
                              final code = map['code']?.toString() ?? 'Unknown';
                              final lineNumber =
                                  map['lineNumber']?.toString() ?? '?';
                              final actual = _formatActualRange(map);
                              final expectedRanges = _formatExpectedRanges(map);
                              final lineText =
                                  map['lineText']?.toString() ?? '';

                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Code $code at line $lineNumber',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      'Actual min/max: $actual',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey[700]),
                                    ),
                                    if (expectedRanges.isNotEmpty)
                                      Text(
                                        'Reference min/max: ${expectedRanges.join(' | ')}',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.blueGrey[700]),
                                      ),
                                    if (lineText.isNotEmpty)
                                      Text(
                                        lineText,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey[600]),
                                      ),
                                  ],
                                ),
                              );
                            }),
                            if (file.refMinMaxDifferences.length > 12)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '+ ${file.refMinMaxDifferences.length - 12} more mismatch locations',
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.grey[600]),
                                ),
                              ),
                          ],
                        ),
                      )),
                  if (remainingSelectedIndexAnomalies > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            visibleMismatchFilesCount += mismatchFilesPageSize;
                          });
                        },
                        icon: const Icon(Icons.expand_more),
                        label: Text(
                          'Load ${remainingSelectedIndexAnomalies > mismatchFilesPageSize ? mismatchFilesPageSize : remainingSelectedIndexAnomalies} more files',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

// JUNIOR DEVELOPER NOTES:
//
// 1. StatefulWidget: Has mutable state (isLoading, selectedFiles, etc)
// 2. setState(): Triggers UI rebuild when data changes
// 3. Future/async: Handles long operations without freezing UI
// 4. try/catch: Error handling for network issues
// 5. ScaffoldMessenger: Shows notifications (snackbars)
// 6. mounted check: Prevents errors when context is disposed
// 7. isLoading check: Disable buttons while loading (isLoading ? null : function)
//
// TYPICAL FLOW:
// 1. User taps button
// 2. _pick...() opens file picker
// 3. UI updates with selected files (setState)
// 4. User taps Analyze
// 5. _analyze...() calls ApiService
// 6. Shows loading spinner (isLoading = true)
// 7. Backend processes files
// 8. Completion is shown via snackbar and anomaly sections update
