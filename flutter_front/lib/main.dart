/// Main Entry Point
/// This is where the Flutter app starts
///
/// For junior developers:
/// - Every Flutter app needs a main() function
/// - runApp() starts the application
/// - MyApp is the root widget (top-level widget)
library;

import 'package:flutter/material.dart';
import 'screens/app_part_drawer.dart';
import 'screens/part1/home_screen.dart';
import 'screens/part2/part2_screen.dart';

/// Main function - Entry point of the application
void main() {
  // Run the app
  // MyApp is the root widget that contains the entire app structure
  // `const` here helps Flutter optimize rebuild performance.
  runApp(const MyApp());
}

/// Root Widget
/// This wraps the entire application and provides shared configuration
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // App title (shown in system task manager)
      title: 'Anomaly Filter',

      // Theme configuration
      theme: ThemeData(
        // Use Material Design 3
        useMaterial3: true,

        // Primary color (used for buttons, app bar, etc.)
        primarySwatch: Colors.blue,

        // App bar styling
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.blue.shade700,
          titleTextStyle: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
          elevation: 4,
        ),

        // Button styling
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),

        // Card styling
        cardTheme: CardThemeData(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),

      initialRoute: AppPartDrawer.part1Route,
      routes: {
        AppPartDrawer.part1Route: (context) => const HomeScreen(),
        AppPartDrawer.part2Route: (context) => const Part2Screen(),
      },

      // Debug banner in top-right corner
      // Set to false in production
      debugShowCheckedModeBanner: false,
    );
  }
}

// APP STRUCTURE:
//
// MyApp (this file)
//   ↓
// HomeScreen (screens/part1/home_screen.dart)
//   ↓
// UI Widgets (buttons, cards, lists)
//   ↓
// ApiService (services/api_service.dart) - handles backend communication
//   ↓
// Backend Server (Node.js/Express)
//
// DATA FLOW:
// 1. User interacts with UI (HomeScreen)
// 2. HomeScreen calls ApiService methods
// 3. ApiService makes HTTP requests to backend
// 4. Backend processes and returns results
// 5. HomeScreen receives results and updates UI
// 6. UI rebuilds with new data (setState)
//
// JUNIOR DEVELOPER TIPS:
//
// 1. MaterialApp: Provides Material Design theme and navigation
// 2. ThemeData: Customize colors, fonts, styles for entire app
// 3. home: The initial screen shown when app launches
// 4. const: Declares constant values (performance optimization)
// 5. build(context): Required method that returns the widget UI
