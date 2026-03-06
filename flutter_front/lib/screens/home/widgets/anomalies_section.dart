import 'package:flutter/material.dart';

import 'package:anomaly_filter/models/analysis_result.dart';

import '../models/index_stat.dart';
import '../utils/anomaly_helpers.dart';

/// Dedicated widget for the lower part of the page:
/// - index statistics buttons
/// - anomaly location details for selected index
///
/// Parent (`HomeScreen`) controls state, this widget focuses on rendering.
class AnomaliesSection extends StatelessWidget {
  // Full analysis result returned by backend.
  final AnalysisResult result;

  // Currently selected index code (null = none selected).
  final String? selectedIndexCode;

  // Callback when user taps one index button.
  final ValueChanged<String> onSelectIndex;

  const AnomaliesSection({
    super.key,
    required this.result,
    required this.selectedIndexCode,
    required this.onSelectIndex,
  });

  @override
  Widget build(BuildContext context) {
    // Precompute data first to keep widget tree simpler.
    final indexStats = buildIndexStats(result);
    final selectedIndexStat = _findSelectedIndexStat(indexStats);
    final selectedIndexAnomalies = selectedIndexCode == null
        ? <AnomalousFile>[]
        : buildSelectedIndexAnomalies(
            result: result,
            selectedIndexCode: selectedIndexCode!,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (indexStats.isNotEmpty) ...[
          _buildIndexStatsCard(indexStats),
          const SizedBox(height: 12),
        ],
        if (selectedIndexCode != null &&
            !isExcludedMismatchIndex(selectedIndexCode!)) ...[
          _buildDetailsCard(selectedIndexStat, selectedIndexAnomalies),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  /// Find stat row that matches currently selected index.
  IndexStat? _findSelectedIndexStat(List<IndexStat> indexStats) {
    if (selectedIndexCode == null) return null;

    for (final item in indexStats) {
      if (item.index == selectedIndexCode) return item;
    }

    return null;
  }

  /// Build top card with one button per index family.
  Widget _buildIndexStatsCard(List<IndexStat> indexStats) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Index Statistics',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: indexStats.map((item) {
                final isSelected = selectedIndexCode == item.index;

                // Color meaning:
                // - orange: no reference for this family
                // - red: has mismatches
                // - green: no mismatches
                final MaterialColor baseColor = !item.hasReferenceForFamily
                    ? Colors.orange
                    : (item.passMismatchCount > 0 ? Colors.red : Colors.green);

                final suffixLabel = !item.hasReferenceForFamily
                    ? 'no reference'
                    : (item.passMismatchCount > 0
                        ? '${item.passMismatchCount} mismatches'
                        : 'no mismatches');

                return ElevatedButton(
                  onPressed: () => onSelectIndex(item.index),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        isSelected ? baseColor.shade700 : baseColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  child: Text(
                    'Index ${item.index} - PASS files: ${item.passFileCount} ($suffixLabel)',
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  /// Build details card for selected index.
  Widget _buildDetailsCard(
    IndexStat? selectedIndexStat,
    List<AnomalousFile> selectedIndexAnomalies,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Anomaly Locations - Index $selectedIndexCode',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            _buildDetailsHeaderText(selectedIndexStat, selectedIndexAnomalies),
            ...selectedIndexAnomalies.map(_buildFileAnomalyBlock),
          ],
        ),
      ),
    );
  }

  /// Show one short status message above the detailed mismatch list.
  Widget _buildDetailsHeaderText(
    IndexStat? selectedIndexStat,
    List<AnomalousFile> selectedIndexAnomalies,
  ) {
    if (selectedIndexStat == null) {
      return Text(
        'No PASS files found for this index.',
        style: TextStyle(color: Colors.grey[700], fontSize: 12),
      );
    }

    if (!selectedIndexStat.hasReferenceForFamily) {
      return Text(
        'No reference files found for this index.',
        style: TextStyle(
          color: Colors.orange[800],
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    if (selectedIndexStat.passMismatchCount == 0) {
      return Text(
        'No mismatches for PASS files in this index.',
        style: TextStyle(
          color: Colors.green[700],
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    if (selectedIndexAnomalies.isEmpty) {
      return Text(
        'No anomalies for this index.',
        style: TextStyle(color: Colors.green[700], fontSize: 12),
      );
    }

    return const SizedBox.shrink();
  }

  /// Render one analyzed file and its mismatch entries.
  Widget _buildFileAnomalyBlock(AnomalousFile file) {
    final mismatchCount = file.refMinMaxDifferences.length;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${file.fileName} (Index ${file.family}) - '
            '$mismatchCount mismatch${mismatchCount == 1 ? '' : 'es'}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Mismatches: ${file.refMinMaxDifferences.length}',
            style: TextStyle(fontSize: 12, color: Colors.red[700]),
          ),
          const SizedBox(height: 6),
          ...file.refMinMaxDifferences.take(12).map(_buildMismatchLine),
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
    );
  }

  /// Render one mismatch line (code, line, actual, expected).
  Widget _buildMismatchLine(dynamic diff) {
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
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          Text(
            'Actual min/max: $actual',
            style: TextStyle(fontSize: 11, color: Colors.grey[700]),
          ),
          if (expectedRanges.isNotEmpty)
            Text(
              'Reference min/max: ${expectedRanges.join(' | ')}',
              style: TextStyle(fontSize: 11, color: Colors.blueGrey[700]),
            ),
          if (lineText.isNotEmpty)
            Text(
              lineText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: Colors.grey[600]),
            ),
        ],
      ),
    );
  }
}
