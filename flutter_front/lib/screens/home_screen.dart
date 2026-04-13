library;

import 'dart:async';

import 'package:anomaly_filter/models/analysis_result.dart';
import 'package:anomaly_filter/models/dashboard_models.dart';
import 'package:anomaly_filter/screens/component_chart_screen.dart';
import 'package:anomaly_filter/screens/home/utils/anomaly_helpers.dart';
import 'package:anomaly_filter/screens/home/utils/component_chart_data_builder.dart';
import 'package:anomaly_filter/screens/home/widgets/anomalies_section.dart';
import 'package:anomaly_filter/screens/home/widgets/cipi_actia_logo.dart';
import 'package:anomaly_filter/screens/home/widgets/home_section_card.dart';
import 'package:anomaly_filter/screens/part2/part2_screen.dart';
import 'package:anomaly_filter/services/api_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initialDrawerIndex = 0});

  final int initialDrawerIndex;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _referencePasswordController =
      TextEditingController();
  final TextEditingController _dbSfcSearchController =
      TextEditingController();
  final TextEditingController _interfaceAuthEmailController =
      TextEditingController();
  final TextEditingController _interfaceAuthPasswordController =
      TextEditingController();
  final TextEditingController _interfaceSearchController =
      TextEditingController();

  final DateFormat _headerDateFormat = DateFormat('dd MMM yyyy');
  final DateFormat _apiDateFormat = DateFormat('yyyy-MM-dd');

  bool isAnalyzing = false;
  bool isImportingReferences = false;
  bool isLoadingReferenceStats = false;
  bool isLoadingDashboard = false;
  bool isLoadingInterfaces = false;
  bool isHydratingLatestSavedAnalysis = false;
  bool isSearchingDatabase = false;
  bool isValidatingInterfaceResetAuth = false;
  bool isResettingInterfaceCounter = false;
  bool _obscureInterfaceAuthPassword = true;
  bool _isInterfaceResetAuthenticated = false;
  Timer? referenceStatsRetryTimer;
  Timer? _interfaceCountersAutoRefreshTimer;
  bool _isRefreshingInterfaceCounters = false;
  int referenceStatsRetryAttempts = 0;
  int _latestAnalysisRequestToken = 0;
  int? _selectedResetInterfaceId;
  String? _interfaceResetUserEmail;
  String? _interfaceResetAuthError;

  AnalysisResult? analysisResult;
  DashboardSummary dashboardSummary = const DashboardSummary.empty();
  List<InterfaceCounterSummary> interfaceCounters =
      const <InterfaceCounterSummary>[];

  String? errorMessage;
  int? importedReferenceFilesCount;
  String referenceStatsSource = 'database';
  String? analysisBatchProgressText;
  String? referenceBatchProgressText;

  List<PlatformFile> selectedFiles = [];
  List<PlatformFile> selectedRefFiles = [];

  String? expandedMismatchIndexCode;
  bool isPreparingComponentChart = false;
  String? preparingComponentCode;

  int _selectedDrawerIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  bool get isBusy => isAnalyzing || isImportingReferences;
  bool get isLoadingLatestSavedAnalysis =>
      isHydratingLatestSavedAnalysis || isSearchingDatabase;

  @override
  void initState() {
    super.initState();
    _selectedDrawerIndex = widget.initialDrawerIndex;
    _startInterfaceCountersAutoRefresh();
    unawaited(_initializeHomeData());
  }

  @override
  void dispose() {
    referenceStatsRetryTimer?.cancel();
    _interfaceCountersAutoRefreshTimer?.cancel();
    _referencePasswordController.dispose();
    _dbSfcSearchController.dispose();
    _interfaceAuthEmailController.dispose();
    _interfaceAuthPasswordController.dispose();
    _interfaceSearchController.dispose();
    super.dispose();
  }

  Future<void> _initializeHomeData() async {
    await Future.wait([
      _loadReferenceImportStats(),
      _loadDashboardSummary(),
      _loadInterfaceCounters(),
      _loadLatestSavedAnalysisOnStartup(),
    ]);
  }

  void _startInterfaceCountersAutoRefresh() {
    _interfaceCountersAutoRefreshTimer?.cancel();
    _interfaceCountersAutoRefreshTimer =
        Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      if (_selectedDrawerIndex != 1) return;
      if (isResettingInterfaceCounter) return;
      unawaited(_loadInterfaceCountersWithOptions(
        showLoading: false,
        clearOnError: false,
      ));
    });
  }

  void _applyCounterUpdateLocally({
    required int interfaceId,
    required int currentCounter,
    String? interfaceName,
    DateTime? updatedAt,
  }) {
    final updatedList = interfaceCounters.map((item) {
      if (item.interfaceId != interfaceId) return item;
      return InterfaceCounterSummary(
        interfaceId: item.interfaceId,
        interfaceName: (interfaceName ?? item.interfaceName).trim().isEmpty
            ? item.interfaceName
            : (interfaceName ?? item.interfaceName).trim(),
        counter: currentCounter,
        updatedAt: updatedAt ?? item.updatedAt,
      );
    }).toList(growable: false);

    updatedList.sort((a, b) {
      if (a.counter != b.counter) return b.counter.compareTo(a.counter);
      return a.interfaceName.toLowerCase().compareTo(b.interfaceName.toLowerCase());
    });

    setState(() {
      interfaceCounters = updatedList;
    });
  }

  Future<void> _loadInterfaceCounters() async {
    await _loadInterfaceCountersWithOptions(
      showLoading: true,
      clearOnError: true,
    );
  }

  Future<void> _loadInterfaceCountersWithOptions({
    required bool showLoading,
    required bool clearOnError,
  }) async {
    if (_isRefreshingInterfaceCounters) {
      return;
    }
    _isRefreshingInterfaceCounters = true;
    if (showLoading && mounted) {
      setState(() => isLoadingInterfaces = true);
    }
    try {
      final items = await ApiService.getInterfaceCounters();
      if (!mounted) return;
      setState(() {
        interfaceCounters = items;
        if (_selectedResetInterfaceId != null &&
            !items.any((row) => row.interfaceId == _selectedResetInterfaceId)) {
          _selectedResetInterfaceId = null;
        }
        if (showLoading) {
          isLoadingInterfaces = false;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (clearOnError) {
          interfaceCounters = const <InterfaceCounterSummary>[];
          errorMessage ??= e.toString();
        }
        if (showLoading) {
          isLoadingInterfaces = false;
        }
      });
    } finally {
      _isRefreshingInterfaceCounters = false;
    }
  }

  InterfaceCounterSummary? _findInterfaceById(int? interfaceId) {
    if (interfaceId == null) return null;
    for (final item in interfaceCounters) {
      if (item.interfaceId == interfaceId) {
        return item;
      }
    }
    return null;
  }

  List<InterfaceCounterSummary> _buildFilteredInterfaceCounters() {
    final query = _interfaceSearchController.text.trim().toLowerCase();
    if (query.isEmpty) return interfaceCounters;

    return interfaceCounters.where((item) {
      return item.interfaceName.toLowerCase().contains(query) ||
          '${item.interfaceId}'.contains(query);
    }).toList(growable: false);
  }

  void _resetInterfaceAuthSession() {
    setState(() {
      _isInterfaceResetAuthenticated = false;
      _interfaceResetUserEmail = null;
      _interfaceResetAuthError = null;
      _selectedResetInterfaceId = null;
      _interfaceAuthPasswordController.clear();
      _interfaceSearchController.clear();
    });
  }

  Future<void> _validateInterfaceResetAccess() async {
    final email = _interfaceAuthEmailController.text.trim();
    final password = _interfaceAuthPasswordController.text;

    if (email.isEmpty || password.trim().isEmpty) {
      setState(() {
        _interfaceResetAuthError = 'Email and password are required.';
      });
      return;
    }

    try {
      setState(() {
        isValidatingInterfaceResetAuth = true;
        _interfaceResetAuthError = null;
      });

      final payload = await ApiService.technicianLoginByEmail(
        email: email,
        password: password,
      );
      final user = Map<String, dynamic>.from(payload['user'] as Map? ?? {});
      final resolvedEmail =
          (user['email']?.toString().trim().toLowerCase() ?? '');

      if (!mounted) return;
      if (resolvedEmail.isEmpty) {
        setState(() {
          isValidatingInterfaceResetAuth = false;
          _isInterfaceResetAuthenticated = false;
          _interfaceResetUserEmail = null;
          _interfaceResetAuthError =
              'Authenticated user is missing an email address.';
        });
        return;
      }

      setState(() {
        isValidatingInterfaceResetAuth = false;
        _isInterfaceResetAuthenticated = true;
        _interfaceResetUserEmail = resolvedEmail;
        _interfaceResetAuthError = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Validated as $resolvedEmail.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isValidatingInterfaceResetAuth = false;
        _isInterfaceResetAuthenticated = false;
        _interfaceResetUserEmail = null;
        _interfaceResetAuthError =
            e.toString().replaceFirst('Exception: ', '').trim();
      });
    }
  }

  Future<void> _confirmAndResetSelectedInterfaceCounter() async {
    final selected = _findInterfaceById(_selectedResetInterfaceId);
    final userEmail = _interfaceResetUserEmail;

    if (selected == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an interface first.')),
      );
      return;
    }
    if (userEmail == null || userEmail.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please validate your login first.')),
      );
      return;
    }

    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Confirm Reset'),
          content: Text(
            'Reset counter for interface "${selected.interfaceName}" '
            '(ID ${selected.interfaceId})?\n\n'
            'Current value: ${selected.counter}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD92D20),
              ),
              child: const Text('Confirm Reset'),
            ),
          ],
        );
      },
    );

    if (shouldReset != true) {
      return;
    }

    try {
      setState(() => isResettingInterfaceCounter = true);
      final payload = await ApiService.resetInterfaceCounter(
        interfaceId: selected.interfaceId,
        userEmail: userEmail,
      );
      final item = Map<String, dynamic>.from(payload['item'] as Map? ?? {});
      final previousCounter = (item['previousCounter'] as num?)?.toInt() ?? 0;
      final currentCounter = (item['currentCounter'] as num?)?.toInt() ?? 0;
      final name = item['interfaceName']?.toString() ?? selected.interfaceName;
      final updatedAt = DateTime.tryParse(item['updatedAt']?.toString() ?? '');

      _applyCounterUpdateLocally(
        interfaceId: selected.interfaceId,
        currentCounter: currentCounter,
        interfaceName: name,
        updatedAt: updatedAt,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$name reset successfully: $previousCounter -> $currentCounter.',
          ),
        ),
      );
      await _loadInterfaceCountersWithOptions(
        showLoading: false,
        clearOnError: false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFD92D20),
          content: Text(
            e.toString().replaceFirst('Exception: ', '').trim(),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => isResettingInterfaceCounter = false);
      }
    }
  }

  Future<void> _loadLatestSavedAnalysisOnStartup() async {
    final requestToken = ++_latestAnalysisRequestToken;
    setState(() => isHydratingLatestSavedAnalysis = true);
    try {
      final payload = await ApiService.getLatestSavedAnalysis();
      if (!mounted || requestToken != _latestAnalysisRequestToken) return;

      final parsed = payload == null ? null : AnalysisResult.fromJson(payload);

      setState(() {
        analysisResult = parsed == null
            ? null
            : _filterAnalysisToAnomalousFiles(parsed);
        isHydratingLatestSavedAnalysis = false;
      });
    } catch (_) {
      if (!mounted || requestToken != _latestAnalysisRequestToken) return;
      setState(() => isHydratingLatestSavedAnalysis = false);
    }
  }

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

  Future<void> _searchAnalysisFromDatabase() async {
    if (isSearchingDatabase) return;

    final sfc = _dbSfcSearchController.text.trim();

    final requestToken = ++_latestAnalysisRequestToken;
    setState(() {
      isHydratingLatestSavedAnalysis = false;
      isSearchingDatabase = true;
      analysisResult = null;
      errorMessage = null;
      expandedMismatchIndexCode = null;
      isPreparingComponentChart = false;
      preparingComponentCode = null;
    });

    try {
      final dateFrom = _dbSearchDateFrom == null
          ? null
          : _apiDateFormat.format(_dbSearchDateFrom!);
      final dateTo = _dbSearchDateTo == null
          ? null
          : _apiDateFormat.format(_dbSearchDateTo!);
      final response = await ApiService.searchAnalysisSnapshot(
        indexCode: sfc,
        dateFrom: dateFrom,
        dateTo: dateTo,
      );

      if (!mounted || requestToken != _latestAnalysisRequestToken) return;

      final rawPayload = response['payload'];
      final parsed = rawPayload is Map
          ? AnalysisResult.fromJson(Map<String, dynamic>.from(rawPayload))
          : null;
      final reason = (response['reason'] ?? '').toString().trim();

      setState(() {
        analysisResult =
            parsed == null ? null : _filterAnalysisToAnomalousFiles(parsed);
        errorMessage = analysisResult == null && reason.isNotEmpty ? reason : null;
        isSearchingDatabase = false;
      });
    } catch (e) {
      if (!mounted || requestToken != _latestAnalysisRequestToken) return;
      setState(() {
        errorMessage = e.toString();
        isSearchingDatabase = false;
      });
    }
  }

  DateTime? _dbSearchDateFrom;
  DateTime? _dbSearchDateTo;

  Future<void> _pickDbSearchDate({required bool isStart}) async {
    final now = DateTime.now();
    final initialDate = isStart
        ? (_dbSearchDateFrom ?? now)
        : (_dbSearchDateTo ?? _dbSearchDateFrom ?? now);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null || !mounted) return;

    setState(() {
      if (isStart) {
        _dbSearchDateFrom = picked;
      } else {
        _dbSearchDateTo = picked;
      }
    });
  }

  String _dbDateLabel(DateTime? value) {
    if (value == null) return 'Any date';
    return DateFormat('dd MMM yyyy').format(value);
  }

  Widget _buildDbSearchFilters(ThemeData theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE4E7EC)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 220,
            child: TextField(
              controller: _dbSfcSearchController,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'SFC (index code)',
                prefixIcon: Icon(Icons.tag_rounded),
              ),
              onSubmitted: (_) {
                unawaited(_searchAnalysisFromDatabase());
              },
            ),
          ),
          OutlinedButton.icon(
            onPressed: () => _pickDbSearchDate(isStart: true),
            icon: const Icon(Icons.calendar_today_rounded),
            label: Text('Start: ${_dbDateLabel(_dbSearchDateFrom)}'),
          ),
          OutlinedButton.icon(
            onPressed: () => _pickDbSearchDate(isStart: false),
            icon: const Icon(Icons.event_rounded),
            label: Text('End: ${_dbDateLabel(_dbSearchDateTo)}'),
          ),
          FilledButton.icon(
            onPressed: isSearchingDatabase
                ? null
                : () {
                    unawaited(_searchAnalysisFromDatabase());
                  },
            icon: isSearchingDatabase
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.search_rounded),
            label: Text(isSearchingDatabase ? 'Searching...' : 'Search DB'),
          ),
          TextButton(
            onPressed: isSearchingDatabase
                ? null
                : () {
                    setState(() {
                      _latestAnalysisRequestToken++;
                      isHydratingLatestSavedAnalysis = false;
                      _dbSfcSearchController.clear();
                      _dbSearchDateFrom = null;
                      _dbSearchDateTo = null;
                      analysisResult = null;
                      errorMessage = null;
                    });
                  },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  static bool _isPassWithMismatchOrAnomaly({
    required String status,
    required int anomalyCount,
    required int refMismatchCount,
  }) {
    if (status.toUpperCase() != 'PASS') return false;
    return anomalyCount > 0 || refMismatchCount > 0;
  }

  AnalysisResult _filterAnalysisToAnomalousFiles(AnalysisResult source) {
    final anomalousFileNames = <String>{};
    final validatedDiffRowsByFileName = <String, List<Map<String, dynamic>>>{};
    final validatedMismatchCountsByFileName = <String, int>{};

    void absorbValidatedRows(AnomalousFile file) {
      final validatedRows = extractValidatedMismatchRows(
        file.refMinMaxDifferences,
      );
      if (validatedRows.length >
          (validatedDiffRowsByFileName[file.fileName]?.length ?? -1)) {
        validatedDiffRowsByFileName[file.fileName] = validatedRows;
      } else if (!validatedDiffRowsByFileName.containsKey(file.fileName) &&
          file.refMinMaxDifferences.isNotEmpty) {
        validatedDiffRowsByFileName[file.fileName] = validatedRows;
      }

      if (validatedRows.isNotEmpty ||
          file.refMinMaxDifferences.isNotEmpty ||
          validatedMismatchCountsByFileName.containsKey(file.fileName)) {
        validatedMismatchCountsByFileName[file.fileName] = validatedRows.length;
      }
    }

    for (final file in source.filesWithRefDifferences) {
      absorbValidatedRows(file);
    }
    for (final file in source.anomalousFiles) {
      absorbValidatedRows(file);
    }

    int effectiveMismatchCount(String fileName, int fallback) {
      if (validatedMismatchCountsByFileName.containsKey(fileName)) {
        return validatedMismatchCountsByFileName[fileName] ?? 0;
      }
      return fallback;
    }

    for (final file in source.anomalousFiles) {
      final mismatchCount = effectiveMismatchCount(
        file.fileName,
        file.refMismatchCount,
      );
      if (_isPassWithMismatchOrAnomaly(
        status: file.status,
        anomalyCount: file.anomalyCount,
        refMismatchCount: mismatchCount,
      )) {
        anomalousFileNames.add(file.fileName);
      }
    }

    for (final file in source.analyzedFiles) {
      final mismatchCount = effectiveMismatchCount(
        file.fileName,
        file.refMismatchCount,
      );
      if (_isPassWithMismatchOrAnomaly(
        status: file.status,
        anomalyCount: file.anomalyCount,
        refMismatchCount: mismatchCount,
      )) {
        anomalousFileNames.add(file.fileName);
      }
    }

    final filteredAnalyzed = source.analyzedFiles
      .where((file) =>
        anomalousFileNames.contains(file.fileName) &&
        _isPassWithMismatchOrAnomaly(
          status: file.status,
          anomalyCount: file.anomalyCount,
          refMismatchCount: effectiveMismatchCount(
            file.fileName,
            file.refMismatchCount,
          ),
        ))
        .toList(growable: false);

    final filteredRefDiff = source.filesWithRefDifferences
      .where((file) =>
        anomalousFileNames.contains(file.fileName) &&
        _isPassWithMismatchOrAnomaly(
          status: file.status,
          anomalyCount: file.anomalyCount,
          refMismatchCount: effectiveMismatchCount(
            file.fileName,
            file.refMismatchCount,
          ),
        ))
        .toList(growable: false);

    final filteredAnomalous = source.anomalousFiles
        .where((file) =>
            anomalousFileNames.contains(file.fileName) &&
        _isPassWithMismatchOrAnomaly(
          status: file.status,
          anomalyCount: file.anomalyCount,
          refMismatchCount: effectiveMismatchCount(
            file.fileName,
            file.refMismatchCount,
          ),
        ))
        .toList(growable: false);

    final mergedAnomalousNames = <String>{
      ...source.anomalousFileNames.where(anomalousFileNames.contains),
      ...filteredAnomalous.map((file) => file.fileName),
      ...filteredRefDiff.map((file) => file.fileName),
      ...filteredAnalyzed.map((file) => file.fileName),
    }.toList(growable: false);

    var pass = 0;
    var fail = 0;
    var abort = 0;
    var unknown = 0;
    Iterable<String> statuses = filteredAnalyzed.map((file) => file.status);
    if (filteredAnalyzed.isEmpty) {
      statuses = filteredAnomalous.map((file) => file.status);
    }
    for (final status in statuses) {
      final normalized = status.toUpperCase();
      if (normalized == 'PASS') {
        pass++;
      } else if (normalized == 'FAIL') {
        fail++;
      } else if (normalized == 'ABORT') {
        abort++;
      } else {
        unknown++;
      }
    }

    final visibleFileCount = filteredAnalyzed.isNotEmpty
        ? filteredAnalyzed.length
        : mergedAnomalousNames.length;

    final payload = <String, dynamic>{
      'message': source.message,
      'totalFiles': visibleFileCount,
      'anomalousFileCount': mergedAnomalousNames.length,
      'anomalousFileNames': mergedAnomalousNames,
      'codeStatsByFamily': source.codeStatsByFamily,
      'familyFileStats': source.familyFileStats,
      'refMismatchMapByFamily': source.refMismatchMapByFamily,
      'filesWithRefDifferences': filteredRefDiff
          .map((file) => <String, dynamic>{
                'fileName': file.fileName,
                'family': file.family,
                'status': file.status,
                'startedAt': file.startedAt?.toIso8601String(),
                'anomalyCount': file.anomalyCount,
                'refMismatchCount': effectiveMismatchCount(
                  file.fileName,
                  file.refMismatchCount,
                ),
                'refMismatchDetailsTruncated': file.refMismatchDetailsTruncated,
                'refMinMaxDifferences':
                    validatedDiffRowsByFileName[file.fileName] ??
                        file.refMinMaxDifferences,
              })
          .toList(growable: false),
      'anomalousFiles': filteredAnomalous
          .map((file) => <String, dynamic>{
                'fileName': file.fileName,
                'family': file.family,
                'status': file.status,
                'startedAt': file.startedAt?.toIso8601String(),
                'anomalyCount': file.anomalyCount,
                'anomalies': file.anomalies,
                'refMismatchCount': effectiveMismatchCount(
                  file.fileName,
                  file.refMismatchCount,
                ),
                'refMinMaxDifferences':
                    validatedDiffRowsByFileName[file.fileName] ??
                        file.refMinMaxDifferences,
                'refMismatchDetailsTruncated': file.refMismatchDetailsTruncated,
              })
          .toList(growable: false),
      'analyzedFiles': filteredAnalyzed
          .map((file) => <String, dynamic>{
                'fileName': file.fileName,
                'family': file.family,
                'status': file.status,
                'startedAt': file.startedAt?.toIso8601String(),
                'anomalyCount': file.anomalyCount,
                'refMismatchCount': effectiveMismatchCount(
                  file.fileName,
                  file.refMismatchCount,
                ),
                'hasReferenceForFamily': file.hasReferenceForFamily,
                'bloatFilteredCount': file.bloatFilteredCount,
              })
          .toList(growable: false),
      'skippedDuplicateCount': source.skippedDuplicateCount,
      'skippedDuplicateFiles': source.skippedDuplicateFiles
          .map((item) => <String, dynamic>{
                'fileName': item.fileName,
                'reason': item.reason,
              })
          .toList(growable: false),
      'requestedFileCount': visibleFileCount,
      'statusCounts': <String, dynamic>{
        'total': pass + fail + abort + unknown,
        'pass': pass,
        'fail': fail,
        'abort': abort,
        'unknown': unknown,
      },
    };

    return AnalysisResult.fromJson(payload);
  }

  Future<void> _loadDashboardSummary() async {
    setState(() => isLoadingDashboard = true);
    try {
      final summary = await ApiService.getDashboardSummary();
      if (!mounted) return;
      setState(() {
        dashboardSummary = summary;
        isLoadingDashboard = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoadingDashboard = false;
        errorMessage ??= e.toString();
      });
    }
  }

  Future<void> _refreshDashboardAndHistory() async {
    await _loadDashboardSummary();
  }

  void _scheduleReferenceStatsRetry() {
    if (referenceStatsRetryAttempts >= 5) return;
    referenceStatsRetryTimer?.cancel();
    referenceStatsRetryAttempts++;
    referenceStatsRetryTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      _loadReferenceImportStats();
    });
  }

  Future<void> _pickAnalysisFiles() async {
    try {
      setState(() => errorMessage = null);
      final files = await ApiService.pickFilesFromFolder();
      if (!mounted) return;
      setState(() => selectedFiles = files);
      if (files.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Selected 1 folder (${files.length} file(s)) for analysis.')),
        );
      }
    } catch (e) {
      setState(() => errorMessage = 'Error selecting files: $e');
    }
  }

  Future<void> _pickReferenceFiles() async {
    try {
      setState(() => errorMessage = null);
      final files = await ApiService.pickFilesFromFolder();
      if (files.isEmpty || !mounted) return;
      setState(() => selectedRefFiles = files);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Selected 1 folder (${files.length} reference file(s)).')),
      );
    } catch (e) {
      setState(() => errorMessage = 'Error selecting reference files: $e');
    }
  }

  Future<void> _uploadReferenceFiles() async {
    if (selectedRefFiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a reference folder first.')),
      );
      return;
    }
    if (_referencePasswordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reference password is required.')),
      );
      return;
    }

    try {
      setState(() {
        isImportingReferences = true;
        errorMessage = null;
        referenceBatchProgressText = null;
      });
      final result = await ApiService.uploadReferenceFiles(
        selectedRefFiles,
        referencePassword: _referencePasswordController.text.trim(),
        onBatchProgress: (currentBatch, totalBatches) {
          if (!mounted) return;
          setState(() {
            referenceBatchProgressText =
                'Importing batch $currentBatch of $totalBatches...';
          });
        },
      );
      if (!mounted) return;

      final insertedCount = (result['insertedCount'] as num?)?.toInt() ??
          (result['savedCount'] as num?)?.toInt() ??
          0;
      final updatedCount = (result['updatedCount'] as num?)?.toInt() ?? 0;
      final skippedCount = (result['skippedCount'] as num?)?.toInt() ?? 0;
      final fallbackToFilesystem = result['fallbackToFilesystem'] == true;
      final databaseError = result['databaseError']?.toString();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            fallbackToFilesystem
                ? 'Database unavailable. Files were saved to REF.'
                : 'Inserted $insertedCount, updated $updatedCount, skipped $skippedCount reference file(s).',
          ),
        ),
      );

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

      await Future.wait([
        _loadReferenceImportStats(),
        _refreshDashboardAndHistory(),
      ]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = e.toString();
        isImportingReferences = false;
        referenceBatchProgressText = null;
      });
    }
  }

  Future<void> _analyzeFiles() async {
    if (selectedFiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a folder to analyze.')),
      );
      return;
    }
    try {
      setState(() {
        isAnalyzing = true;
        errorMessage = null;
        analysisBatchProgressText = null;
        analysisResult = null;
        expandedMismatchIndexCode = null;
        isPreparingComponentChart = false;
        preparingComponentCode = null;
      });

      final resultJson = await ApiService.analyzeBatch(
        selectedFiles,
        onBatchProgress: (currentBatch, totalBatches) {
          if (!mounted) return;
          setState(() {
            analysisBatchProgressText =
                'Analyzing batch $currentBatch of $totalBatches...';
          });
        },
      );
      final result = AnalysisResult.fromJson(resultJson);
      final filteredResult = _filterAnalysisToAnomalousFiles(result);
      if (!mounted) return;

      setState(() {
        analysisResult = filteredResult;
        isAnalyzing = false;
        analysisBatchProgressText = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.skippedDuplicateCount > 0
                ? 'Analysis complete: ${result.totalFiles} new file(s), ${result.skippedDuplicateCount} duplicate file(s) skipped.'
                : 'Analysis complete: ${result.getSummary()}',
          ),
        ),
      );
      await _refreshDashboardAndHistory();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = e.toString();
        isAnalyzing = false;
        analysisBatchProgressText = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _handleIndexPressed(String indexCode, bool hasMismatch) {
    setState(() {
      expandedMismatchIndexCode = hasMismatch
          ? (expandedMismatchIndexCode == indexCode ? null : indexCode)
          : null;
    });
  }

  Future<List<ComponentChartPoint>> _loadComponentPointCloud({
    required String indexCode,
    required String componentCode,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    final payload = await ApiService.getComponentPointCloud(
      indexCode: indexCode,
      componentCode: componentCode,
      dateFrom: dateFrom == null ? null : _apiDateFormat.format(dateFrom),
      dateTo: dateTo == null ? null : _apiDateFormat.format(dateTo),
    );

    final rawPoints =
        List<dynamic>.from(payload['points'] ?? const <dynamic>[]);
    return rawPoints
        .whereType<Map>()
        .map((raw) =>
            ComponentChartPoint.fromJson(Map<String, dynamic>.from(raw)))
        .where((point) => point.actualValue.isFinite)
        .toList(growable: false);
  }

  List<AnomalousFile> _collectIndexAnomalies(String indexCode) {
    final result = analysisResult;
    if (result == null) return const <AnomalousFile>[];

    final files = <AnomalousFile>[];
    final seenFileNames = <String>{};

    void appendUnique(Iterable<AnomalousFile> source) {
      for (final file in source) {
        if (file.family != indexCode) continue;
        if (seenFileNames.add(file.fileName)) {
          files.add(file);
        }
      }
    }

    appendUnique(result.filesWithRefDifferences);
    appendUnique(result.anomalousFiles);
    return files;
  }

  Future<List<ComponentChartPoint>> _loadComponentPointCloudFallback({
    required String indexCode,
    required String componentCode,
  }) async {
    final anomalies = _collectIndexAnomalies(indexCode);
    if (anomalies.isEmpty) return const <ComponentChartPoint>[];

    final points = await ComponentChartDataBuilder.buildPoints(
      componentCode: componentCode,
      anomalies: anomalies,
    );

    return points
        .where((point) => point.actualValue.isFinite)
        .toList(growable: false);
  }

  Future<void> _openComponentChart(String componentCode) async {
    final expandedIndex = expandedMismatchIndexCode;
    if (expandedIndex == null) return;

    setState(() {
      isPreparingComponentChart = true;
      preparingComponentCode = componentCode;
    });
    List<ComponentChartPoint> points = const <ComponentChartPoint>[];
    try {
      points = await _loadComponentPointCloud(
        indexCode: expandedIndex,
        componentCode: componentCode,
      );
      if (points.isEmpty) {
        points = await _loadComponentPointCloudFallback(
          indexCode: expandedIndex,
          componentCode: componentCode,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Backend chart unavailable. Using local chart data.'),
          ),
        );
      }
      points = await _loadComponentPointCloudFallback(
        indexCode: expandedIndex,
        componentCode: componentCode,
      );
    } finally {
      if (mounted) {
        setState(() {
          isPreparingComponentChart = false;
          preparingComponentCode = null;
        });
      }
    }

    if (!mounted) return;
    if (points.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No chartable data found for this component.')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ComponentChartScreen(
          indexCode: expandedIndex,
          componentCode: componentCode,
          points: points,
        ),
      ),
    );
  }

  Widget? _buildReferenceBatchProgressInfo() {
    if (!isImportingReferences || referenceBatchProgressText == null) {
      return null;
    }
    return Text(referenceBatchProgressText!);
  }

  Widget? _buildAnalyzeBatchProgressInfo() {
    if (!isAnalyzing || analysisBatchProgressText == null) return null;
    return Text(analysisBatchProgressText!);
  }

  Widget _buildReferenceFooter(ThemeData theme) {
    final importedCount =
        importedReferenceFilesCount ?? dashboardSummary.importedReferenceFiles;
    final sourceSuffix = referenceStatsSource == 'filesystem'
        ? 'filesystem fallback'
        : 'database';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            'Reference library: $importedCount file(s) stored in $sourceSuffix.'),
        const SizedBox(height: 12),
        TextField(
          controller: _referencePasswordController,
          obscureText: true,
          decoration: const InputDecoration(
            hintText: 'Reference import password',
            prefixIcon: Icon(Icons.lock_outline_rounded),
          ),
        ),
        if (_buildReferenceBatchProgressInfo() != null) ...[
          const SizedBox(height: 10),
          _buildReferenceBatchProgressInfo()!,
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF0F2F4),
      drawer: _buildDrawer(theme),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF0F2F4), Color(0xFFF7F8FA), Color(0xFFECEFF2)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1380),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final sideBySideUploads = constraints.maxWidth >= 900;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(theme),
                        const SizedBox(height: 24),
                        if (errorMessage != null) ...[
                          _buildErrorBanner(theme),
                          const SizedBox(height: 18),
                        ],
                        if (_selectedDrawerIndex == 0) ...[
                          _buildMainDashboardSection(
                            theme,
                            constraints.maxWidth,
                          ),
                        ] else if (_selectedDrawerIndex == 1) ...[
                          _buildInterfacesSection(
                            theme,
                            constraints.maxWidth,
                          ),
                        ] else ...[
                          if (isLoadingLatestSavedAnalysis)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 16),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          _buildDbSearchFilters(theme),
                          const SizedBox(height: 16),
                          if (sideBySideUploads)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildReferenceCard(theme)),
                                const SizedBox(width: 18),
                                Expanded(child: _buildAnalysisCard(theme)),
                              ],
                            )
                          else
                            Column(
                              children: [
                                _buildReferenceCard(theme),
                                const SizedBox(height: 18),
                                _buildAnalysisCard(theme),
                              ],
                            ),
                          if (analysisResult == null &&
                              !isLoadingLatestSavedAnalysis) ...[
                            const SizedBox(height: 20),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border:
                                    Border.all(color: const Color(0xFFE4E7EC)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline_rounded,
                                    color: Color(0xFF475467),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'No analysis loaded yet. Run a new analysis, or search in database.',
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        color: const Color(0xFF475467),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (analysisResult != null) ...[
                            const SizedBox(height: 24),
                            if (analysisResult!
                                .skippedDuplicateFiles.isNotEmpty) ...[
                              _buildSkippedDuplicatesBanner(theme),
                              const SizedBox(height: 18),
                            ],
                            AnomaliesSection(
                              result: analysisResult!,
                              expandedMismatchIndexCode:
                                  expandedMismatchIndexCode,
                              isPreparingComponentChart:
                                  isPreparingComponentChart,
                              preparingComponentCode: preparingComponentCode,
                              onIndexPressed: _handleIndexPressed,
                              onOpenComponentChart: _openComponentChart,
                            ),
                          ],
                        ]
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawer(ThemeData theme) {
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: CipiActiaLogo(),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.dashboard_rounded),
              title: const Text('Dashboard'),
              selected: _selectedDrawerIndex == 0,
              selectedTileColor: const Color(0xFFF5F7FA),
              selectedColor: const Color(0xFF2563EB),
              onTap: () {
                setState(() => _selectedDrawerIndex = 0);
                if (Navigator.canPop(context)) {
                  Navigator.pop(context); // Close drawer
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.memory_rounded),
              title: const Text('Interfaces'),
              selected: _selectedDrawerIndex == 1,
              selectedTileColor: const Color(0xFFF5F7FA),
              selectedColor: const Color(0xFFF79009),
              onTap: () {
                setState(() => _selectedDrawerIndex = 1);
                if (Navigator.canPop(context)) {
                  Navigator.pop(context);
                }
                unawaited(_loadInterfaceCountersWithOptions(
                  showLoading: false,
                  clearOnError: false,
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.analytics_rounded),
              title: const Text('Logs & Analysis'),
              selected: _selectedDrawerIndex == 2,
              selectedTileColor: const Color(0xFFF5F7FA),
              selectedColor: const Color(0xFF139A55),
              onTap: () {
                setState(() => _selectedDrawerIndex = 2);
                if (Navigator.canPop(context)) {
                  Navigator.pop(context); // Close drawer
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.looks_two_rounded),
              title: const Text('Technician'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const Part2Screen()),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Wrap(
      spacing: 18,
      runSpacing: 18,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.menu_rounded, size: 28),
              onPressed: () {
                _scaffoldKey.currentState?.openDrawer();
              },
            ),
            const SizedBox(width: 8),
            const SizedBox(width: 250, child: CipiActiaLogo()),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x120A1324),
                blurRadius: 18,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_today_rounded, size: 18),
              const SizedBox(width: 10),
              Text(
                _headerDateFormat.format(DateTime.now()),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(width: 16),
              _StatusPill(
                label: isLoadingDashboard ? 'Refreshing' : 'Dashboard live',
                color: const Color(0xFF139A55),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFF4C1C7)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFD92D20)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              errorMessage!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF912018),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainDashboardSection(ThemeData theme, double maxWidth) {
    final analyzedCount = dashboardSummary.analyzedFileCount > 0
        ? dashboardSummary.analyzedFileCount
        : dashboardSummary.totalAnalysisFiles;
    final metricWidth = maxWidth >= 1180
        ? (maxWidth - 24) / 3
        : (maxWidth >= 760 ? (maxWidth - 12) / 2 : maxWidth);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140A1324),
            blurRadius: 28,
            offset: Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Main Dashboard',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: const Color(0xFF101828),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Live production overview.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF667085),
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: metricWidth,
                child: _DashboardMetricCard(
                  label: 'Analyzed files',
                  value: '$analyzedCount',
                  color: const Color(0xFF111827),
                ),
              ),
              SizedBox(
                width: metricWidth,
                child: _DashboardMetricCard(
                  label: 'Mismatch files',
                  value: '${dashboardSummary.mismatchFileCount}',
                  color: const Color(0xFFE04F5F),
                ),
              ),
              SizedBox(
                width: metricWidth,
                child: _DashboardMetricCard(
                  label: 'Mismatch rate',
                  value: '${dashboardSummary.mismatchRate.toStringAsFixed(1)}%',
                  color: const Color(0xFFB54708),
                ),
              ),
              SizedBox(
                width: metricWidth,
                child: _DashboardMetricCard(
                  label: 'Reference coverage',
                  value:
                      '${dashboardSummary.referenceCoverageRate.toStringAsFixed(1)}%',
                  color: const Color(0xFF2563EB),
                ),
              ),
              SizedBox(
                width: metricWidth,
                child: _DashboardMetricCard(
                  label: 'Total mismatches',
                  value: '${dashboardSummary.totalMismatchCount}',
                  color: const Color(0xFF344054),
                ),
              ),
              SizedBox(
                width: metricWidth,
                child: _DashboardMetricCard(
                  label: 'Imported references',
                  value: '${dashboardSummary.importedReferenceFiles}',
                  color: const Color(0xFF139A55),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInterfacesSection(ThemeData theme, double maxWidth) {
    const cardGap = 10.0;
    const minCardWidth = 240.0;
    const sectionPadding = 24.0;
    final contentWidth =
        maxWidth > sectionPadding * 2 ? maxWidth - (sectionPadding * 2) : maxWidth;
    final calculatedColumns = ((contentWidth + cardGap) / (minCardWidth + cardGap))
        .floor();
    final columns =
        calculatedColumns < 1 ? 1 : (calculatedColumns > 4 ? 4 : calculatedColumns);
    final cardWidth = (contentWidth - (columns - 1) * cardGap) / columns;
    final filteredInterfaceCounters = _buildFilteredInterfaceCounters();
    final selectedInterface = _findInterfaceById(_selectedResetInterfaceId);
    final selectedInterfaceVisible = selectedInterface != null &&
        filteredInterfaceCounters.any(
            (row) => row.interfaceId == selectedInterface.interfaceId);
    final selectedDropdownValue =
        selectedInterfaceVisible ? selectedInterface!.interfaceId : null;

    return Container(
      padding: const EdgeInsets.all(sectionPadding),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140A1324),
            blurRadius: 28,
            offset: Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Interfaces',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: const Color(0xFF101828),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Lifecycle counters grouped by interface name.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF667085),
            ),
          ),
          const SizedBox(height: 20),
          _buildInterfaceResetPanel(
            theme,
            filteredItems: filteredInterfaceCounters,
            selectedDropdownValue: selectedDropdownValue,
          ),
          const SizedBox(height: 20),
          if (isLoadingInterfaces)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (interfaceCounters.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE4E7EC)),
              ),
              child: Text(
                'No interface counters found in the database yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF475467),
                ),
              ),
            )
          else if (_isInterfaceResetAuthenticated &&
              filteredInterfaceCounters.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE4E7EC)),
              ),
              child: Text(
                'No interfaces match your search.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF475467),
                ),
              ),
            )
          else
            Wrap(
              spacing: cardGap,
              runSpacing: cardGap,
              children: filteredInterfaceCounters
                  .map(
                    (item) => SizedBox(
                      width: cardWidth,
                      child: _InterfaceCounterCard(summary: item),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildInterfaceResetPanel(
    ThemeData theme, {
    required List<InterfaceCounterSummary> filteredItems,
    required int? selectedDropdownValue,
  }) {
    InterfaceCounterSummary? selectedInterface;
    if (selectedDropdownValue != null) {
      for (final item in filteredItems) {
        if (item.interfaceId == selectedDropdownValue) {
          selectedInterface = item;
          break;
        }
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE4E7EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.lock_reset_rounded,
                  color: Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Counter Reset',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: const Color(0xFF101828),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _isInterfaceResetAuthenticated
                ? 'Search and select an interface, then confirm reset.'
                : 'Login with email and password to enable reset actions.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF667085),
            ),
          ),
          const SizedBox(height: 14),
          if (!_isInterfaceResetAuthenticated) ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _interfaceAuthEmailController,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                ),
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _interfaceAuthPasswordController,
                    obscureText: _obscureInterfaceAuthPassword,
                    onSubmitted: (_) => unawaited(_validateInterfaceResetAccess()),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() {
                            _obscureInterfaceAuthPassword =
                                !_obscureInterfaceAuthPassword;
                          });
                        },
                        icon: Icon(
                          _obscureInterfaceAuthPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: isValidatingInterfaceResetAuth
                        ? null
                        : _validateInterfaceResetAccess,
                    icon: isValidatingInterfaceResetAuth
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login_rounded),
                    label: Text(
                      isValidatingInterfaceResetAuth ? 'Validating...' : 'Validate',
                    ),
                  ),
                ),
              ],
            ),
            if (_interfaceResetAuthError != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECDCA)),
                ),
                child: Text(
                  _interfaceResetAuthError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFB42318),
                  ),
                ),
              ),
            ],
          ] else ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF3),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFABEFC6)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_user_rounded,
                        size: 16,
                        color: Color(0xFF027A48),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _interfaceResetUserEmail ?? 'Validated',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF027A48),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: isResettingInterfaceCounter
                      ? null
                      : _resetInterfaceAuthSession,
                  icon: const Icon(Icons.switch_account_rounded),
                  label: const Text('Change user'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 320,
                  child: TextField(
                    controller: _interfaceSearchController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Search interfaces',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ),
                SizedBox(
                  width: 360,
                  child: DropdownButtonFormField<int>(
                    value: selectedDropdownValue,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Select interface',
                      prefixIcon: Icon(Icons.memory_rounded),
                    ),
                    items: filteredItems
                        .map(
                          (item) => DropdownMenuItem<int>(
                            value: item.interfaceId,
                            child: Text(
                              item.interfaceName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: isResettingInterfaceCounter
                        ? null
                        : (value) {
                            setState(() => _selectedResetInterfaceId = value);
                          },
                  ),
                ),
              ],
            ),
            if (selectedInterface != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4F7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFD0D5DD)),
                ),
                child: Text(
                  'Selected: ${selectedInterface.interfaceName} '
                  '(ID ${selectedInterface.interfaceId}) - '
                  'Current counter: ${selectedInterface.counter}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF344054),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: isResettingInterfaceCounter
                    ? null
                    : _confirmAndResetSelectedInterfaceCounter,
                icon: isResettingInterfaceCounter
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.restart_alt_rounded),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD92D20),
                ),
                label: Text(
                  isResettingInterfaceCounter
                      ? 'Resetting...'
                      : 'Reset Counter',
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildReferenceCard(ThemeData theme) {
    return HomeSectionCard(
      title: 'Reference import',
      subtitle: 'Password required.',
      icon: Icons.lock_person_rounded,
      accentColor: const Color(0xFF2563EB),
      badge: selectedRefFiles.isEmpty
          ? 'No folder selected'
          : '${selectedRefFiles.length} files ready',
      primaryButton: FilledButton.icon(
        onPressed: isBusy ? null : _pickReferenceFiles,
        icon: const Icon(Icons.upload_file_rounded),
        label: const Text('Select reference folder'),
      ),
      secondaryButton: selectedRefFiles.isNotEmpty
          ? FilledButton.icon(
              onPressed: isBusy ? null : _uploadReferenceFiles,
              icon: isImportingReferences
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.lock_open_rounded),
              label: Text(
                isImportingReferences ? 'Importing...' : 'Import reference set',
              ),
            )
          : null,
      footer: _buildReferenceFooter(theme),
    );
  }

  Widget _buildAnalysisCard(ThemeData theme) {
    return HomeSectionCard(
      title: 'Incremental analysis',
      subtitle: 'Previously analyzed content is skipped automatically.',
      icon: Icons.auto_graph_rounded,
      accentColor: const Color(0xFF139A55),
      badge: selectedFiles.isEmpty
          ? 'Awaiting folder'
          : '${selectedFiles.length} files selected',
      primaryButton: FilledButton.icon(
        onPressed: isBusy ? null : _pickAnalysisFiles,
        icon: const Icon(Icons.file_open_rounded),
        label: const Text('Select folder to analyze'),
      ),
      secondaryButton: selectedFiles.isNotEmpty
          ? FilledButton.icon(
              onPressed: isBusy ? null : _analyzeFiles,
              icon: isAnalyzing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_circle_outline_rounded),
              label: Text(isAnalyzing ? 'Analyzing...' : 'Analyze new files'),
            )
          : null,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Latest batch only.',
            style: theme.textTheme.bodySmall,
          ),
          if (_buildAnalyzeBatchProgressInfo() != null) ...[
            const SizedBox(height: 10),
            _buildAnalyzeBatchProgressInfo()!,
          ],
        ],
      ),
    );
  }

  Widget _buildSkippedDuplicatesBanner(ThemeData theme) {
    final previewItems = analysisResult!.skippedDuplicateFiles.take(2).toList();
    final remaining = analysisResult!.skippedDuplicateFiles.length - previewItems.length;
    final preview = previewItems.map((item) => item.fileName).join(', ');
    final previewSuffix = remaining > 0 ? ' (+$remaining more)' : '';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFF4D58D)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.copy_all_rounded, color: Color(0xFFB54708)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Skipped ${analysisResult!.skippedDuplicateCount} duplicate file(s).${preview.isEmpty ? '' : ' $preview$previewSuffix'}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF8E4B10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _DashboardMetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE4E7EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: const Color(0xFF667085),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _InterfaceCounterCard extends StatelessWidget {
  const _InterfaceCounterCard({
    required this.summary,
  });

  final InterfaceCounterSummary summary;

  ({Color accent, Color background, String label}) _styleForCounter(int value) {
    if (value >= 25000) {
      return (
        accent: const Color(0xFFD92D20),
        background: const Color(0xFFFEE4E2),
        label: 'Danger zone',
      );
    }
    if (value >= 20000) {
      return (
        accent: const Color(0xFFF97316),
        background: const Color(0xFFFFEDD5),
        label: 'High wear',
      );
    }
    if (value >= 10000) {
      return (
        accent: const Color(0xFFEAAA08),
        background: const Color(0xFFFEF3C7),
        label: 'Watch zone',
      );
    }
    return (
      accent: const Color(0xFF16A34A),
      background: const Color(0xFFDCFCE7),
      label: 'Healthy',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = _styleForCounter(summary.counter);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: style.accent.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            summary.interfaceName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: const Color(0xFF101828),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${summary.counter}',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: style.accent,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          _StatusPill(
            label: style.label,
            color: style.accent,
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 13,
          height: 1.1,
        ),
      ),
    );
  }
}
