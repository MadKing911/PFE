library;

import 'package:anomaly_filter/screens/app_part_drawer.dart';
import 'package:anomaly_filter/screens/part2/part2_screen.dart';
import 'package:anomaly_filter/services/api_service.dart';
import 'package:flutter/material.dart';

class Part2FailureDetailScreen extends StatefulWidget {
  const Part2FailureDetailScreen({
    super.key,
    required this.logId,
    required this.user,
  });

  final int logId;
  final Map<String, dynamic> user;

  @override
  State<Part2FailureDetailScreen> createState() => _Part2FailureDetailScreenState();
}

class _Part2FailureDetailScreenState extends State<Part2FailureDetailScreen> {
  bool isLoading = true;
  String? errorMessage;
  Map<String, dynamic>? metadata;
  List<Map<String, dynamic>> failures = const [];

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
      final result = await ApiService.getFailureLogDetails(widget.logId);
      if (!mounted) return;

      final rawMetadata = Map<String, dynamic>.from(result['metadata'] as Map? ?? {});
      final rawFailures = List<dynamic>.from(result['failedComponents'] ?? const []);

      setState(() {
        metadata = rawMetadata;
        failures =
            rawFailures.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => errorMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  String _safe(dynamic value, {String fallback = '-'}) {
    final text = value?.toString() ?? '';
    return text.trim().isEmpty ? fallback : text;
  }

  Future<void> _logout() async {
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const Part2Screen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppPartDrawer(currentPart: AppPart.part2),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Failed Components'),
        backgroundColor: Colors.blueAccent,
        actions: [
          TextButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout, color: Colors.white),
            label: const Text('Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : errorMessage != null
                ? Center(
                    child:
                        Text(errorMessage!, style: const TextStyle(color: Colors.red)),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Log code: ${_safe(metadata?['logCode'])}'),
                              Text(
                                  'Test date: ${_safe(metadata?['testDateTimeLabel'], fallback: _safe(metadata?['testDateTime']))}'),
                              Text('Serial number: ${_safe(metadata?['serialNumber'])}'),
                              Text('Board name: ${_safe(metadata?['boardName'])}'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Failed components: ${failures.length}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: failures.isEmpty
                            ? const Center(
                                child: Text(
                                  'No failure block (~component) detected in this log.',
                                ),
                              )
                            : ListView.separated(
                                itemCount: failures.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final row = failures[index];
                                  final expectedValue = _safe(row['expectedValue']);
                                  final testExpectedValue =
                                      _safe(row['testExpectedValue'], fallback: '');
                                  final nominalValue =
                                      _safe(row['nominalValue'], fallback: '');
                                  return Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _safe(row['componentName']),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text('Expected: $expectedValue'),
                                          if (nominalValue.isNotEmpty &&
                                              nominalValue != '-' &&
                                              nominalValue != expectedValue)
                                            Text('Nominal value: $nominalValue'),
                                          if (testExpectedValue.isNotEmpty &&
                                              testExpectedValue != '-' &&
                                              testExpectedValue != expectedValue)
                                            Text(
                                                'Expected in test block: $testExpectedValue'),
                                          Text('Actual: ${_safe(row['actualValue'])}'),
                                          Text(
                                            'Limits: ${_safe(row['limitMin'])} to ${_safe(row['limitMax'])}',
                                          ),
                                          Text(
                                            'Board position: ${_safe(row['boardPosition'])}',
                                          ),
                                          Text(
                                            'Reference code: ${_safe(row['referenceCode'])}',
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
