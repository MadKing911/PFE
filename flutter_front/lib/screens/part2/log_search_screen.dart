library;

import 'package:anomaly_filter/screens/app_part_drawer.dart';
import 'package:anomaly_filter/screens/part2/logs_by_code_screen.dart';
import 'package:anomaly_filter/screens/part2/part2_screen.dart';
import 'package:anomaly_filter/services/api_service.dart';
import 'package:flutter/material.dart';

class Part2LogSearchScreen extends StatefulWidget {
  const Part2LogSearchScreen({super.key, required this.user});

  final Map<String, dynamic> user;

  @override
  State<Part2LogSearchScreen> createState() => _Part2LogSearchScreenState();
}

class _Part2LogSearchScreenState extends State<Part2LogSearchScreen> {
  final TextEditingController logCodeController = TextEditingController();
  bool isSearching = false;
  String? errorMessage;
  Map<String, dynamic>? lookup;

  @override
  void dispose() {
    logCodeController.dispose();
    super.dispose();
  }

  Future<void> _searchLogCode() async {
    final logCode = logCodeController.text.trim();
    if (logCode.isEmpty) {
      setState(() => errorMessage = 'Please enter a logCode.');
      return;
    }

    try {
      setState(() {
        isSearching = true;
        errorMessage = null;
        lookup = null;
      });
      final result = await ApiService.lookupFailureLogCode(logCode);
      if (!mounted) return;
      setState(() => lookup = result);
    } catch (e) {
      if (!mounted) return;
      setState(() => errorMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => isSearching = false);
    }
  }

  Future<void> _logout() async {
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const Part2Screen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fullName = widget.user['fullName']?.toString() ?? '';
    final matricule = widget.user['matricule']?.toString() ?? '';

    return Scaffold(
      drawer: const AppPartDrawer(currentPart: AppPart.part2),
      appBar: AppBar(
        title: const Text('Part 2 - Search Log Code'),
        backgroundColor: Colors.blueAccent,
        actions: [
          TextButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout, color: Colors.white),
            label: const Text('Logout', style: TextStyle(color: Colors.white)),
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      'Logged in as: ${fullName.isNotEmpty ? fullName : matricule} ($matricule)',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Search Failure Logs',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: logCodeController,
                          onSubmitted: (_) => _searchLogCode(),
                          decoration: const InputDecoration(
                            labelText: 'logCode',
                            hintText: 'Example: 26123560458625',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: isSearching ? null : _searchLogCode,
                          child: isSearching
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Search'),
                        ),
                        if (errorMessage != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            errorMessage!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ],
                        if (lookup != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            'LogCode: ${lookup!['logCode']}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text('Found logs: ${lookup!['totalLogs'] ?? 0}'),
                          const SizedBox(height: 10),
                          if (lookup!['hasLogs'] == true)
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => Part2LogsByCodeScreen(
                                      logCode: lookup!['logCode'].toString(),
                                      user: widget.user,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.warning_amber),
                              label: Text(
                                (lookup!['buttonLabel'] ?? 'View Failure Logs')
                                    .toString(),
                              ),
                            )
                          else
                            const Text('No logs found for this logCode.'),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
