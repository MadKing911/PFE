/// Small typed model used by the anomaly UI.
///
/// Why this exists:
/// - Makes code easier to read than `Map<String, dynamic>`.
/// - Gives autocomplete and compile-time checks.
/// - Makes refactoring safer for beginners.
class IndexStat {
  // Family/index code displayed in UI (example: 12345).
  final String index;

  // Number of PASS files found for this index.
  final int passFileCount;

  // Total mismatch count across PASS files.
  final int passMismatchCount;

  // True only if every PASS file in this index had a matching reference family.
  final bool hasReferenceForFamily;

  const IndexStat({
    required this.index,
    required this.passFileCount,
    required this.passMismatchCount,
    required this.hasReferenceForFamily,
  });

  /// Return a NEW updated object after adding one file.
  ///
  /// This model is immutable, so we do not modify fields directly.
  IndexStat addFile({
    required int mismatchCount,
    required bool hasReference,
  }) {
    return IndexStat(
      index: index,
      passFileCount: passFileCount + 1,
      passMismatchCount: passMismatchCount + mismatchCount,
      hasReferenceForFamily: hasReferenceForFamily && hasReference,
    );
  }
}
