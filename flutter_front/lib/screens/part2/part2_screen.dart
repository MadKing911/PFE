library;

import 'package:anomaly_filter/screens/app_part_drawer.dart';
import 'package:anomaly_filter/screens/part2/log_search_screen.dart';
import 'package:anomaly_filter/services/api_service.dart';
import 'package:flutter/material.dart';

class Part2Screen extends StatefulWidget {
  const Part2Screen({super.key});

  @override
  State<Part2Screen> createState() => _Part2ScreenState();
}

class _Part2ScreenState extends State<Part2Screen> {
  final TextEditingController matriculeController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool isLoading = false;
  String? errorMessage;

  @override
  void dispose() {
    matriculeController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final matricule = matriculeController.text.trim();
    final password = passwordController.text;
    if (matricule.isEmpty || password.trim().isEmpty) {
      setState(() => errorMessage = 'Please enter matricule and password.');
      return;
    }

    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });

      final result =
          await ApiService.technicianLogin(matricule: matricule, password: password);
      if (!mounted) return;

      final user = Map<String, dynamic>.from(result['user'] as Map? ?? {});
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => Part2LogSearchScreen(user: user),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => errorMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppPartDrawer(currentPart: AppPart.part2),
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Part 2 - Technician Login'),
        backgroundColor: Colors.blueAccent,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            margin: const EdgeInsets.all(20),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Technician Login',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: matriculeController,
                    decoration: const InputDecoration(
                      labelText: 'Matricule (ID)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    onSubmitted: (_) => _login(),
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      errorMessage!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: isLoading ? null : _login,
                    child: isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Login'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
