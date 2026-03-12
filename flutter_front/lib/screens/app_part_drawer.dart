library;

import 'package:flutter/material.dart';

enum AppPart { part1, part2 }

class AppPartDrawer extends StatelessWidget {
  const AppPartDrawer({super.key, required this.currentPart});

  final AppPart currentPart;

  static const String part1Route = '/part1';
  static const String part2Route = '/part2';

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Colors.blueAccent),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                'Project Parts',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.looks_one),
            title: const Text('Part 1'),
            selected: currentPart == AppPart.part1,
            onTap: () => _openPart(context, AppPart.part1),
          ),
          ListTile(
            leading: const Icon(Icons.looks_two),
            title: const Text('Part 2'),
            selected: currentPart == AppPart.part2,
            onTap: () => _openPart(context, AppPart.part2),
          ),
        ],
      ),
    );
  }

  void _openPart(BuildContext context, AppPart part) {
    final targetRoute = part == AppPart.part1 ? part1Route : part2Route;
    final isCurrent = currentPart == part;

    Navigator.of(context).pop();
    if (isCurrent) return;

    Navigator.of(context).pushReplacementNamed(targetRoute);
  }
}
