import 'package:flutter/material.dart';

/// Reusable card section used for both:
/// 1) Reference upload
/// 2) Analysis upload
///
/// This avoids duplicated UI code in `home_screen.dart`.
class HomeSectionCard extends StatelessWidget {
  // Large heading at the top of the card.
  final String title;

  // Small helper text under the title.
  final String subtitle;

  // Main action button (always visible).
  final Widget primaryButton;

  // Optional second button (for upload/analyze action).
  final Widget? secondaryButton;

  // Optional text/progress area at bottom.
  final Widget? footer;

  // Helps choose compact spacing on small screens.
  final bool isMobile;

  const HomeSectionCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.primaryButton,
    this.secondaryButton,
    this.footer,
    this.isMobile = false,
  });

  @override
  Widget build(BuildContext context) {
    // Card is a visual container with light elevation.
    return Card(
      elevation: 2,
      child: Padding(
        // Slightly smaller padding on mobile for better fit.
        padding: EdgeInsets.all(isMobile ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: primaryButton),
            if (secondaryButton != null) ...[
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: secondaryButton!),
            ],
            if (footer != null) ...[
              const SizedBox(height: 8),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}
