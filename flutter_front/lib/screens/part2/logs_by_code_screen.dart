library;

import 'package:anomaly_filter/screens/app_part_drawer.dart';
import 'package:anomaly_filter/screens/part2/log_failure_detail_screen.dart';
import 'package:anomaly_filter/screens/part2/part2_screen.dart';
import 'package:anomaly_filter/services/api_service.dart';
import 'package:flutter/material.dart';

class Part2LogsByCodeScreen extends StatefulWidget {
  const Part2LogsByCodeScreen({
    super.key,
    required this.logCode,
    required this.user,
  });

  final String logCode;
  final Map<String, dynamic> user;

  @override
  State<Part2LogsByCodeScreen> createState() => _Part2LogsByCodeScreenState();
}

class _Part2LogsByCodeScreenState extends State<Part2LogsByCodeScreen> {
  bool isLoading = true;
  String? errorMessage;
  List<Map<String, dynamic>> logs = const [];

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
      final result = await ApiService.listFailureLogsByCode(widget.logCode);
      if (!mounted) return;

      final rows = List<dynamic>.from(result['logs'] ?? const []);
      setState(() {
        logs = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => errorMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  String _logButtonLabel(Map<String, dynamic> row) {
    final fromApi = row['createdAtLabel']?.toString();
    final failureCount = (row['failureCount'] as num?)?.toInt();
    final suffix = failureCount != null
        ? ' - $failureCount failure${failureCount == 1 ? '' : 's'}'
        : '';
    if (fromApi != null && fromApi.trim().isNotEmpty) return '$fromApi$suffix';
    final fallback = row['createdAt']?.toString() ?? row['dateCreation']?.toString() ?? '';
    final base = fallback.isNotEmpty ? fallback : 'Unknown date';
    return '$base$suffix';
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
        title: Text('Logs for ${widget.logCode}'),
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
        padding: const EdgeInsets.all(20),
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : errorMessage != null
                ? Center(
                    child:
                        Text(errorMessage!, style: const TextStyle(color: Colors.red)),
                  )
                : logs.isEmpty
                    ? const Center(child: Text('No logs found for this code.'))
                    : ListView.separated(
                        itemCount: logs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final row = logs[index];
                          final logId = (row['id'] as num?)?.toInt() ?? 0;
                          final buttonLabel = _logButtonLabel(row);

                          return SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: logId <= 0
                                  ? null
                                  : () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => Part2FailureDetailScreen(
                                            logId: logId,
                                            user: widget.user,
                                          ),
                                        ),
                                      );
                                    },
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  child: Text(buttonLabel),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}
