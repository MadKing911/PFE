library;

import 'package:flutter/material.dart';

import 'package:anomaly_filter/models/analysis_result.dart';
import 'package:anomaly_filter/screens/home/utils/anomaly_helpers.dart';

class MismatchDetailsScreen extends StatefulWidget {
  final AnalysisResult result;
  final String indexCode;
  final bool hasReferenceForFamily;
  final int passMismatchCount;

  const MismatchDetailsScreen({
    super.key,
    required this.result,
    required this.indexCode,
    required this.hasReferenceForFamily,
    required this.passMismatchCount,
  });

  @override
  State<MismatchDetailsScreen> createState() => _MismatchDetailsScreenState();
}

class _MismatchDetailsScreenState extends State<MismatchDetailsScreen> {
  bool isLoading = true;
  String loadingText = 'Preparing mismatch data...';
  List<AnomalousFile> mismatchFiles = const <AnomalousFile>[];

  @override
  void initState() {
    super.initState();
    _prepareMismatchFiles();
  }

  Future<void> _prepareMismatchFiles() async {
    final source = widget.result.filesWithRefDifferences;
    final filtered = <AnomalousFile>[];
    var processed = 0;

    for (final file in source) {
      if (isPassFileName(file.fileName) && file.family == widget.indexCode) {
        filtered.add(file);
      }

      processed++;
      if (processed % 200 == 0) {
        if (!mounted) return;
        setState(() {
          loadingText = 'Loading mismatch data... $processed/${source.length}';
        });
        await Future<void>.delayed(Duration.zero);
      }
    }

    if (!mounted) return;
    setState(() {
      mismatchFiles = filtered;
      isLoading = false;
    });
  }

  Widget _buildStateMessage(String message, Color color) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: color, fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Mismatches - Index ${widget.indexCode}'),
        backgroundColor: Colors.red,
      ),
      body: isLoading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loadingText,
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                ],
              ),
            )
          : _buildContent(),
    );
  }

  Widget _buildContent() {
    if (!widget.hasReferenceForFamily) {
      return _buildStateMessage(
        'No reference files found for this index.',
        Colors.orange.shade800,
      );
    }

    if (widget.passMismatchCount == 0) {
      return _buildStateMessage(
        'No mismatches for PASS files in this index.',
        Colors.green.shade700,
      );
    }

    if (mismatchFiles.isEmpty) {
      return _buildStateMessage(
        'No anomalies for this index.',
        Colors.green.shade700,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: mismatchFiles.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Files with mismatches: ${mismatchFiles.length}',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
          );
        }

        final file = mismatchFiles[index - 1];
        final mismatchCount = file.refMismatchCount > 0
            ? file.refMismatchCount
            : file.refMinMaxDifferences.length;

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${file.fileName} (Index ${file.family}) - $mismatchCount mismatch${mismatchCount == 1 ? '' : 'es'}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Mismatches: ${file.refMismatchCount > 0 ? file.refMismatchCount : file.refMinMaxDifferences.length}',
                  style: TextStyle(fontSize: 12, color: Colors.red[700]),
                ),
                if (file.refMismatchDetailsTruncated > 0)
                  Text(
                    'Showing first ${file.refMinMaxDifferences.length} mismatch locations (${file.refMismatchDetailsTruncated} more not shown).',
                    style: TextStyle(fontSize: 11, color: Colors.orange[800]),
                  ),
                const SizedBox(height: 6),
                ...file.refMinMaxDifferences.take(12).map((diff) {
                  final map = diff is Map
                      ? Map<String, dynamic>.from(diff)
                      : <String, dynamic>{};
                  final code = map['code']?.toString() ?? 'Unknown';
                  final lineNumber = map['lineNumber']?.toString() ?? '?';
                  final actual = formatActualRange(map);
                  final expectedRanges = formatExpectedRanges(map);
                  final lineText = map['lineText']?.toString() ?? '';

                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Code $code at line $lineNumber',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Actual min/max: $actual',
                          style:
                              TextStyle(fontSize: 11, color: Colors.grey[700]),
                        ),
                        if (expectedRanges.isNotEmpty)
                          Text(
                            'Reference min/max: ${expectedRanges.join(' | ')}',
                            style: TextStyle(
                                fontSize: 11, color: Colors.blueGrey[700]),
                          ),
                        if (lineText.isNotEmpty)
                          Text(
                            lineText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey[600]),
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
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
