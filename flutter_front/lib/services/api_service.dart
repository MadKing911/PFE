/// API Service
/// Handles all HTTP requests to the backend server.
library;

import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// API Service Class
/// Manages all communication with the backend server.
class ApiService {
  // Base URL of the backend server.
  static const String baseUrl = 'http://localhost:3000';

  // Timeout for each API request.
  static const Duration timeout = Duration(minutes: 10);

  // Initial chunk sizes; if server rejects with "Too many files",
  // chunks are split recursively until accepted.
  static const int analysisBatchSize = 50;
  static const int referenceBatchSize = 50;
  static const int testLogBatchSize = 50;

  /// Upload and analyze files in adaptive batches.
  ///
  /// Beginner note:
  /// - Large uploads are split into chunks.
  /// - If a chunk is still too large, it is split again recursively.
  /// - Results from all chunks are merged into one final JSON map.
  static Future<Map<String, dynamic>> analyzeBatch(
    List<PlatformFile> files, {
    void Function(int currentBatch, int totalBatches)? onBatchProgress,
  }) async {
    final readableFiles = _readableFiles(files);
    if (readableFiles.isEmpty) {
      throw Exception(
          'No readable files were selected. Please reselect your files.');
    }

    try {
      final merged = _emptyAnalysisResult();
      final chunks = _chunkFiles(readableFiles, analysisBatchSize);

      for (var i = 0; i < chunks.length; i++) {
        final chunk = chunks[i];
        onBatchProgress?.call(i + 1, chunks.length);
        final chunkResult = await _analyzeChunkWithAdaptiveSplit(chunk);
        _mergeAnalysisResults(merged, chunkResult);
      }

      final anomalousNames = <String>{};
      for (final file
          in List<dynamic>.from(merged['anomalousFiles'] ?? const [])) {
        if (file is Map && file['fileName'] != null) {
          anomalousNames.add(file['fileName'].toString());
        }
      }
      anomalousNames.addAll(
          List<dynamic>.from(merged['anomalousFileNames'] ?? const [])
              .map((e) => e.toString()));

      merged['anomalousFileNames'] = anomalousNames.toList();
      merged['anomalousFileCount'] =
          List<dynamic>.from(merged['anomalousFiles'] ?? const []).length;

      return merged;
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } catch (e) {
      throw Exception('Error analyzing files: $e');
    }
  }

  /// Analyze already-imported test logs directly from database.
  static Future<Map<String, dynamic>> analyzeImportedTestLogs({
    int? limit,
  }) async {
    try {
      final suffix = (limit != null && limit > 0) ? '?limit=$limit' : '';
      final response = await http
          .post(Uri.parse('$baseUrl/api/files/analyze-imported$suffix'))
          .timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error analyzing imported test logs: $e');
    }
  }

  /// Upload reference files in adaptive batches.
  ///
  /// This follows the same strategy as [analyzeBatch], but sends files to
  /// the reference endpoint that inserts/updates reference data in backend.
  static Future<Map<String, dynamic>> uploadReferenceFiles(
    List<PlatformFile> files, {
    void Function(int currentBatch, int totalBatches)? onBatchProgress,
  }) async {
    final readableFiles = _readableFiles(files);
    if (readableFiles.isEmpty) {
      throw Exception(
          'No readable reference files were selected. Please reselect your files.');
    }

    try {
      final merged = <String, dynamic>{
        'message': 'Reference files processed successfully',
        'insertedCount': 0,
        'insertedRecords': <dynamic>[],
        'updatedCount': 0,
        'updatedRecords': <dynamic>[],
        'skippedCount': 0,
        'skippedFiles': <dynamic>[],
        'savedCount': 0,
        'savedFiles': <dynamic>[],
        'fallbackToFilesystem': false,
        'databaseError': null,
      };

      final chunks = _chunkFiles(readableFiles, referenceBatchSize);

      for (var i = 0; i < chunks.length; i++) {
        final chunk = chunks[i];
        onBatchProgress?.call(i + 1, chunks.length);
        final chunkResult = await _uploadReferenceChunkWithAdaptiveSplit(chunk);
        _mergeReferenceUploadResults(merged, chunkResult);
      }

      final usedFallback = merged['fallbackToFilesystem'] == true;
      if (usedFallback) {
        merged['message'] =
            'Database fallback used for some batches. Files were saved to REF folder.';
      } else {
        merged['message'] = 'Reference files added to database successfully';
      }

      return merged;
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } catch (e) {
      throw Exception('Error uploading reference files: $e');
    }
  }

  /// Verify reference-upload password against active users in database.
  static Future<Map<String, dynamic>> verifyReferencePassword(
      String password) async {
    final normalizedPassword = password.trim();
    if (normalizedPassword.isEmpty) {
      throw Exception('Password is required.');
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/ref/verify-password'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'password': normalizedPassword}),
          )
          .timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error verifying password: $e');
    }
  }

  /// Upload test log files in adaptive batches to the TestLog table.
  ///
  /// Backend deduplicates by (code + date). If same pair already exists,
  /// that file is skipped and reported in `skippedFiles`.
  static Future<Map<String, dynamic>> uploadTestLogFiles(
    List<PlatformFile> files, {
    void Function(int currentBatch, int totalBatches)? onBatchProgress,
  }) async {
    final readableFiles = _readableFiles(files);
    if (readableFiles.isEmpty) {
      throw Exception(
          'No readable test files were selected. Please reselect your files.');
    }

    try {
      final merged = <String, dynamic>{
        'message': 'Log files added to database successfully',
        'insertedCount': 0,
        'insertedRecords': <dynamic>[],
        'skippedCount': 0,
        'skippedFiles': <dynamic>[],
      };

      final chunks = _chunkFiles(readableFiles, testLogBatchSize);

      for (var i = 0; i < chunks.length; i++) {
        final chunk = chunks[i];
        onBatchProgress?.call(i + 1, chunks.length);
        final chunkResult = await _uploadTestLogChunkWithAdaptiveSplit(chunk);
        _mergeTestLogUploadResults(merged, chunkResult);
      }

      return merged;
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } catch (e) {
      throw Exception('Error uploading test log files: $e');
    }
  }

  /// Fetch count of already imported reference files.
  ///
  /// The UI uses this to display "Imported files: X" under the reference area.
  static Future<Map<String, dynamic>> getReferenceImportStats() async {
    try {
      final response =
          await http.get(Uri.parse('$baseUrl/api/ref/stats')).timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error fetching reference import stats: $e');
    }
  }

  /// Fetch count of already imported test log files.
  ///
  /// Used on app launch to show how many test files were inserted in DB.
  static Future<Map<String, dynamic>> getTestLogImportStats() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/files/logs/stats'))
          .timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error fetching test log import stats: $e');
    }
  }

  /// Technician login for Part 2 using matricule + password.
  static Future<Map<String, dynamic>> technicianLogin({
    required String matricule,
    required String password,
  }) async {
    final normalizedMatricule = matricule.trim();
    final normalizedPassword = password.trim();
    if (normalizedMatricule.isEmpty || normalizedPassword.isEmpty) {
      throw Exception('Matricule and password are required.');
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/files/technician/login'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'matricule': normalizedMatricule,
              'password': normalizedPassword,
            }),
          )
          .timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error logging in technician: $e');
    }
  }

  /// Check if a logCode exists and return a "View Failure Logs" action state.
  static Future<Map<String, dynamic>> lookupFailureLogCode(
      String logCode) async {
    final normalized = logCode.trim();
    if (normalized.isEmpty) {
      throw Exception('logCode is required.');
    }

    try {
      final response = await http
          .get(Uri.parse(
              '$baseUrl/api/files/failure-logs/lookup?logCode=${Uri.encodeQueryComponent(normalized)}'))
          .timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error searching logCode: $e');
    }
  }

  /// List all logs sharing the same logCode (with different timestamps).
  static Future<Map<String, dynamic>> listFailureLogsByCode(
    String logCode, {
    int? limit,
  }) async {
    final normalized = logCode.trim();
    if (normalized.isEmpty) {
      throw Exception('logCode is required.');
    }

    final suffix = (limit != null && limit > 0) ? '&limit=$limit' : '';
    try {
      final response = await http
          .get(Uri.parse(
              '$baseUrl/api/files/failure-logs/by-code?logCode=${Uri.encodeQueryComponent(normalized)}$suffix'))
          .timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error listing logs by code: $e');
    }
  }

  /// Parse one selected log and return only failed components.
  static Future<Map<String, dynamic>> getFailureLogDetails(int logId) async {
    if (logId <= 0) {
      throw Exception('Invalid log id.');
    }

    try {
      final response = await http
          .get(Uri.parse(
              '$baseUrl/api/files/failure-logs/$logId/failed-components'))
          .timeout(timeout);
      final responseBody = response.body;

      if (response.statusCode == 200) {
        final decoded = json.decode(responseBody);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw Exception('Unexpected server response format.');
      }

      final errorMessage = _extractErrorMessage(responseBody) ??
          'Request failed with status ${response.statusCode}.';
      throw _ApiRequestException(response.statusCode, errorMessage);
    } on TimeoutException {
      throw Exception('Request timeout: server took too long to respond.');
    } on http.ClientException catch (e) {
      throw Exception('Network error: $e');
    } on _ApiRequestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Error loading failure log details: $e');
    }
  }

  /// Pick files from platform picker.
  ///
  /// Returns only readable files. On some platforms, a file might be selected
  /// but unreadable (missing bytes and missing path), so we filter those out.
  static Future<List<PlatformFile>> pickFiles(
      {bool allowMultiple = true}) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: allowMultiple,
        type: FileType.custom,
        // Web needs bytes in memory; desktop/mobile can use file paths.
        withData: kIsWeb,
        allowedExtensions: ['log', 'txt', 'csv'],
      );

      if (result == null) return [];
      return _readableFiles(result.files);
    } catch (e) {
      return [];
    }
  }

  /// Keep only files that can actually be uploaded.
  ///
  /// A file is considered readable if it has:
  /// - in-memory bytes (web), OR
  /// - a valid local path (desktop/mobile).
  static List<PlatformFile> _readableFiles(List<PlatformFile> files) {
    return files.where((file) {
      final hasBytes = file.bytes != null && file.bytes!.isNotEmpty;
      final hasPath = file.path != null && file.path!.isNotEmpty;
      return hasBytes || hasPath;
    }).toList();
  }

  /// Split a list into smaller pieces of fixed size.
  ///
  /// Example:
  /// - 120 files with size 50 => chunks [50, 50, 20]
  static List<List<PlatformFile>> _chunkFiles(
      List<PlatformFile> files, int chunkSize) {
    final chunks = <List<PlatformFile>>[];
    for (var i = 0; i < files.length; i += chunkSize) {
      final end = (i + chunkSize < files.length) ? i + chunkSize : files.length;
      chunks.add(files.sublist(i, end));
    }
    return chunks;
  }

  /// Send one analysis chunk.
  ///
  /// If backend says chunk is too large (or timeout), split the chunk into two
  /// smaller chunks and retry each half.
  static Future<Map<String, dynamic>> _analyzeChunkWithAdaptiveSplit(
      List<PlatformFile> files) async {
    try {
      return await _sendMultipartJsonRequest(
        endpoint: '/api/files/filter-batch',
        fieldName: 'files',
        files: files,
      );
    } catch (e) {
      if (_shouldSplitAndRetryChunk(e) && files.length > 1) {
        final mid = files.length ~/ 2;
        final left =
            await _analyzeChunkWithAdaptiveSplit(files.sublist(0, mid));
        final right = await _analyzeChunkWithAdaptiveSplit(files.sublist(mid));
        final merged = _emptyAnalysisResult();
        _mergeAnalysisResults(merged, left);
        _mergeAnalysisResults(merged, right);
        return merged;
      }
      rethrow;
    }
  }

  /// Send one reference-upload chunk.
  ///
  /// Uses the same adaptive split strategy as analysis chunks.
  static Future<Map<String, dynamic>> _uploadReferenceChunkWithAdaptiveSplit(
      List<PlatformFile> files) async {
    try {
      return await _sendMultipartJsonRequest(
        endpoint: '/api/ref/add-to-db',
        fieldName: 'refFiles',
        files: files,
      );
    } catch (e) {
      if (_shouldSplitAndRetryChunk(e) && files.length > 1) {
        final mid = files.length ~/ 2;
        final left =
            await _uploadReferenceChunkWithAdaptiveSplit(files.sublist(0, mid));
        final right =
            await _uploadReferenceChunkWithAdaptiveSplit(files.sublist(mid));
        final merged = <String, dynamic>{
          'insertedCount': 0,
          'insertedRecords': <dynamic>[],
          'updatedCount': 0,
          'updatedRecords': <dynamic>[],
          'skippedCount': 0,
          'skippedFiles': <dynamic>[],
          'savedCount': 0,
          'savedFiles': <dynamic>[],
          'fallbackToFilesystem': false,
          'databaseError': null,
        };
        _mergeReferenceUploadResults(merged, left);
        _mergeReferenceUploadResults(merged, right);
        return merged;
      }
      rethrow;
    }
  }

  /// Send one test-log upload chunk.
  ///
  /// Uses the same adaptive split strategy as analysis/reference chunks.
  static Future<Map<String, dynamic>> _uploadTestLogChunkWithAdaptiveSplit(
      List<PlatformFile> files) async {
    try {
      return await _sendMultipartJsonRequest(
        endpoint: '/api/files/add-to-db',
        fieldName: 'files',
        files: files,
      );
    } catch (e) {
      if (_shouldSplitAndRetryChunk(e) && files.length > 1) {
        final mid = files.length ~/ 2;
        final left =
            await _uploadTestLogChunkWithAdaptiveSplit(files.sublist(0, mid));
        final right =
            await _uploadTestLogChunkWithAdaptiveSplit(files.sublist(mid));
        final merged = <String, dynamic>{
          'insertedCount': 0,
          'insertedRecords': <dynamic>[],
          'skippedCount': 0,
          'skippedFiles': <dynamic>[],
        };
        _mergeTestLogUploadResults(merged, left);
        _mergeTestLogUploadResults(merged, right);
        return merged;
      }
      rethrow;
    }
  }

  /// Core multipart POST helper used by both analyze and reference upload.
  ///
  /// Steps:
  /// 1) Build request with endpoint
  /// 2) Attach files
  /// 3) Send request
  /// 4) Decode JSON response
  static Future<Map<String, dynamic>> _sendMultipartJsonRequest({
    required String endpoint,
    required String fieldName,
    required List<PlatformFile> files,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl$endpoint'),
    );

    final attachedCount = await _attachFiles(
        request: request, fieldName: fieldName, files: files);
    if (attachedCount == 0) {
      throw Exception('No readable files were selected for upload.');
    }

    final response = await request.send().timeout(timeout);
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode == 200) {
      final decoded = json.decode(responseBody);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      throw Exception('Unexpected server response format.');
    }

    final errorMessage = _extractErrorMessage(responseBody) ??
        'Request failed with status ${response.statusCode}.';
    throw _ApiRequestException(response.statusCode, errorMessage);
  }

  /// Try to extract a useful message from server response body.
  ///
  /// Handles:
  /// - JSON with "error"
  /// - JSON with "message"
  /// - plain text body fallback
  static String? _extractErrorMessage(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = json.decode(body);
      if (decoded is Map && decoded['error'] != null) {
        return decoded['error'].toString();
      }
      if (decoded is Map && decoded['message'] != null) {
        return decoded['message'].toString();
      }
    } catch (_) {
      // Ignore JSON parse errors and return the raw body.
    }
    return body.trim();
  }

  /// Detect backend error for too many files in one request.
  static bool _isTooManyFilesError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('too many files') || text.contains('limit_file_count');
  }

  /// Detect timeout-related errors.
  static bool _isTimeoutError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('timeout') || text.contains('timed out');
  }

  /// Decide if chunk should be split and retried.
  static bool _shouldSplitAndRetryChunk(Object error) {
    if (_isTooManyFilesError(error)) return true;
    if (_isTimeoutError(error)) return true;
    return false;
  }

  /// Attach selected files to a multipart request.
  ///
  /// Returns number of attached files, which helps detect invalid selections.
  static Future<int> _attachFiles({
    required http.MultipartRequest request,
    required String fieldName,
    required List<PlatformFile> files,
  }) async {
    var attachedCount = 0;

    for (final file in files) {
      final bytes = file.bytes;
      if (bytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            fieldName,
            bytes,
            filename: file.name,
          ),
        );
        attachedCount++;
        continue;
      }

      final filePath = file.path;
      if (filePath != null && filePath.isNotEmpty) {
        request.files.add(
          await http.MultipartFile.fromPath(
            fieldName,
            filePath,
            filename: file.name,
          ),
        );
        attachedCount++;
      }
    }

    return attachedCount;
  }

  /// Create the initial empty shape of analysis result.
  ///
  /// Keeping a stable shape makes UI/model parsing simpler.
  static Map<String, dynamic> _emptyAnalysisResult() {
    return <String, dynamic>{
      'message': 'Batch analyzed successfully',
      'referenceSource': 'database',
      'referenceFallbackReason': null,
      'totalFiles': 0,
      'anomalousFileCount': 0,
      'anomalousFileNames': <String>[],
      'codeStatsByFamily': <String, dynamic>{},
      'familyFileStats': <String, dynamic>{},
      'refMismatchMapByFamily': <String, dynamic>{},
      'analyzedFiles': <dynamic>[],
      'filesWithRefDifferences': <dynamic>[],
      'anomalousFiles': <dynamic>[],
    };
  }

  /// Merge one analysis chunk into accumulated result.
  ///
  /// This combines counters, lists, and nested stats maps.
  static void _mergeAnalysisResults(
      Map<String, dynamic> target, Map<String, dynamic> source) {
    target['totalFiles'] =
        _asInt(target['totalFiles']) + _asInt(source['totalFiles']);

    final sourceRef = source['referenceSource']?.toString();
    if (sourceRef != null && sourceRef.isNotEmpty) {
      final currentRef = target['referenceSource']?.toString();
      if (currentRef == null || currentRef.isEmpty) {
        target['referenceSource'] = sourceRef;
      } else if (currentRef != sourceRef) {
        target['referenceSource'] = 'mixed';
      }
    }

    final sourceFallbackReason = source['referenceFallbackReason']?.toString();
    if (sourceFallbackReason != null && sourceFallbackReason.isNotEmpty) {
      final currentReason = target['referenceFallbackReason']?.toString();
      if (currentReason == null || currentReason.isEmpty) {
        target['referenceFallbackReason'] = sourceFallbackReason;
      } else if (!currentReason.contains(sourceFallbackReason)) {
        target['referenceFallbackReason'] =
            '$currentReason; $sourceFallbackReason';
      }
    }

    final targetAnalyzed = target['analyzedFiles'] as List<dynamic>;
    targetAnalyzed
        .addAll(List<dynamic>.from(source['analyzedFiles'] ?? const []));

    final targetRefDiffs = target['filesWithRefDifferences'] as List<dynamic>;
    targetRefDiffs.addAll(
        List<dynamic>.from(source['filesWithRefDifferences'] ?? const []));

    final targetAnomalous = target['anomalousFiles'] as List<dynamic>;
    targetAnomalous
        .addAll(List<dynamic>.from(source['anomalousFiles'] ?? const []));

    final names = <String>{};
    names.addAll(List<dynamic>.from(target['anomalousFileNames'] ?? const [])
        .map((e) => e.toString()));
    names.addAll(List<dynamic>.from(source['anomalousFileNames'] ?? const [])
        .map((e) => e.toString()));
    target['anomalousFileNames'] = names.toList();

    _mergeCodeStatsByFamily(
      target['codeStatsByFamily'] as Map<String, dynamic>,
      Map<String, dynamic>.from(source['codeStatsByFamily'] ?? const {}),
    );

    _mergeFamilyFileStats(
      target['familyFileStats'] as Map<String, dynamic>,
      Map<String, dynamic>.from(source['familyFileStats'] ?? const {}),
    );

    _mergeRefMismatchMap(
      target['refMismatchMapByFamily'] as Map<String, dynamic>,
      Map<String, dynamic>.from(source['refMismatchMapByFamily'] ?? const {}),
    );
  }

  /// Merge nested code-level stats grouped by family.
  static void _mergeCodeStatsByFamily(
    Map<String, dynamic> target,
    Map<String, dynamic> source,
  ) {
    for (final familyEntry in source.entries) {
      if (familyEntry.value is! Map) continue;

      final familyKey = familyEntry.key.toString();
      final sourceCodes = Map<String, dynamic>.from(familyEntry.value as Map);
      final targetCodes = target.putIfAbsent(
          familyKey, () => <String, dynamic>{}) as Map<String, dynamic>;

      for (final codeEntry in sourceCodes.entries) {
        if (codeEntry.value is! Map) continue;

        final codeKey = codeEntry.key.toString();
        final sourceCodeStats =
            Map<String, dynamic>.from(codeEntry.value as Map);
        final targetCodeStats = targetCodes.putIfAbsent(
          codeKey,
          () => <String, dynamic>{'total': 0, 'failed': 0},
        ) as Map<String, dynamic>;

        targetCodeStats['total'] =
            _asInt(targetCodeStats['total']) + _asInt(sourceCodeStats['total']);
        targetCodeStats['failed'] = _asInt(targetCodeStats['failed']) +
            _asInt(sourceCodeStats['failed']);
      }
    }
  }

  /// Merge per-family summary counters.
  static void _mergeFamilyFileStats(
    Map<String, dynamic> target,
    Map<String, dynamic> source,
  ) {
    for (final familyEntry in source.entries) {
      if (familyEntry.value is! Map) continue;

      final familyKey = familyEntry.key.toString();
      final sourceStats = Map<String, dynamic>.from(familyEntry.value as Map);
      final targetStats = target.putIfAbsent(
          familyKey, () => <String, dynamic>{}) as Map<String, dynamic>;

      for (final statEntry in sourceStats.entries) {
        final statKey = statEntry.key.toString();
        targetStats[statKey] =
            _asInt(targetStats[statKey]) + _asInt(statEntry.value);
      }
    }
  }

  /// Merge detailed reference mismatch rows by family+code.
  static void _mergeRefMismatchMap(
    Map<String, dynamic> target,
    Map<String, dynamic> source,
  ) {
    for (final familyEntry in source.entries) {
      if (familyEntry.value is! Map) continue;

      final familyKey = familyEntry.key.toString();
      final sourceCodes = Map<String, dynamic>.from(familyEntry.value as Map);
      final targetCodes = target.putIfAbsent(
          familyKey, () => <String, dynamic>{}) as Map<String, dynamic>;

      for (final codeEntry in sourceCodes.entries) {
        final codeKey = codeEntry.key.toString();
        final sourceRows =
            List<dynamic>.from((codeEntry.value as List?) ?? const []);
        final targetRows = targetCodes.putIfAbsent(codeKey, () => <dynamic>[])
            as List<dynamic>;
        targetRows.addAll(sourceRows);
      }
    }
  }

  /// Merge one reference-upload chunk result into overall result.
  static void _mergeReferenceUploadResults(
      Map<String, dynamic> target, Map<String, dynamic> source) {
    target['insertedCount'] =
        _asInt(target['insertedCount']) + _asInt(source['insertedCount']);
    target['updatedCount'] =
        _asInt(target['updatedCount']) + _asInt(source['updatedCount']);
    target['skippedCount'] =
        _asInt(target['skippedCount']) + _asInt(source['skippedCount']);
    target['savedCount'] =
        _asInt(target['savedCount']) + _asInt(source['savedCount']);

    final targetInserted = target.putIfAbsent(
        'insertedRecords', () => <dynamic>[]) as List<dynamic>;
    targetInserted
        .addAll(List<dynamic>.from(source['insertedRecords'] ?? const []));

    final targetUpdated = target.putIfAbsent(
        'updatedRecords', () => <dynamic>[]) as List<dynamic>;
    targetUpdated
        .addAll(List<dynamic>.from(source['updatedRecords'] ?? const []));

    final targetSkipped =
        target.putIfAbsent('skippedFiles', () => <dynamic>[]) as List<dynamic>;
    targetSkipped
        .addAll(List<dynamic>.from(source['skippedFiles'] ?? const []));

    final targetSaved =
        target.putIfAbsent('savedFiles', () => <dynamic>[]) as List<dynamic>;
    targetSaved.addAll(List<dynamic>.from(source['savedFiles'] ?? const []));

    if (source['fallbackToFilesystem'] == true) {
      target['fallbackToFilesystem'] = true;
    }

    final dbError = source['databaseError']?.toString();
    if (dbError != null && dbError.isNotEmpty) {
      final current = target['databaseError']?.toString();
      if (current == null || current.isEmpty) {
        target['databaseError'] = dbError;
      } else if (!current.contains(dbError)) {
        target['databaseError'] = '$current; $dbError';
      }
    }
  }

  /// Merge one test-log upload chunk result into overall result.
  static void _mergeTestLogUploadResults(
      Map<String, dynamic> target, Map<String, dynamic> source) {
    target['insertedCount'] =
        _asInt(target['insertedCount']) + _asInt(source['insertedCount']);
    target['skippedCount'] =
        _asInt(target['skippedCount']) + _asInt(source['skippedCount']);

    final targetInserted = target.putIfAbsent(
        'insertedRecords', () => <dynamic>[]) as List<dynamic>;
    targetInserted
        .addAll(List<dynamic>.from(source['insertedRecords'] ?? const []));

    final targetSkipped =
        target.putIfAbsent('skippedFiles', () => <dynamic>[]) as List<dynamic>;
    targetSkipped
        .addAll(List<dynamic>.from(source['skippedFiles'] ?? const []));
  }

  /// Safe conversion helper used during merge.
  ///
  /// Converts int/num/string to int; returns 0 for invalid values.
  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}

class _ApiRequestException implements Exception {
  // HTTP status code from backend (example: 400, 500).
  final int statusCode;

  // Human-friendly error message extracted from backend response.
  final String message;

  const _ApiRequestException(this.statusCode, this.message);

  @override
  String toString() => 'HTTP $statusCode: $message';
}
