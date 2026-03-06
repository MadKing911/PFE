library;

import 'package:flutter/foundation.dart';

class ParsedMeasurementLine {
  final String code;
  final double? actualValue;
  final double min;
  final double max;

  const ParsedMeasurementLine({
    required this.code,
    required this.actualValue,
    required this.min,
    required this.max,
  });
}

class MeasurementParsingUtils {
  static final List<RegExp> _defaultNonComponentCodePatterns = <RegExp>[
    RegExp(r'^SET_', caseSensitive: false),
    RegExp(r'^POWER_', caseSensitive: false),
    RegExp(r'^PS_', caseSensitive: false),
    RegExp(r'^VBAT', caseSensitive: false),
    RegExp(r'^FIN_', caseSensitive: false),
    RegExp(r'^\d+VREF', caseSensitive: false),
    RegExp(r'^VREF', caseSensitive: false),
    RegExp(r'_(ON|OFF)$', caseSensitive: false),
    RegExp(r'_(LO|HI)$', caseSensitive: false),
    RegExp(r'_OUT(?:_|$)', caseSensitive: false),
    RegExp(r'_LIN$', caseSensitive: false),
    RegExp(r'_DIF_', caseSensitive: false),
    RegExp(r'_SFTM', caseSensitive: false),
  ];

  static final Set<String> _loggedErrors = <String>{};

  static bool isComponentCode(
    String? code, {
    List<RegExp>? nonComponentCodePatterns,
    List<RegExp>? forceIncludeCodePatterns,
  }) {
    final normalized = (code ?? '').trim();
    if (normalized.isEmpty) return false;

    if (forceIncludeCodePatterns != null &&
        forceIncludeCodePatterns
            .any((pattern) => pattern.hasMatch(normalized))) {
      return true;
    }

    final patterns =
        nonComponentCodePatterns ?? _defaultNonComponentCodePatterns;
    return !patterns.any((pattern) => pattern.hasMatch(normalized));
  }

  static bool isPassFileName(String fileName) {
    final passPattern = RegExp(r'(^|[_-])PASS([_.-]|$)', caseSensitive: false);
    final failPattern = RegExp(r'(^|[_-])FAIL([_.-]|$)', caseSensitive: false);
    return passPattern.hasMatch(fileName) && !failPattern.hasMatch(fileName);
  }

  static String formatActualRange(Map<String, dynamic> map) {
    final actual = map['actual']?.toString();
    if (actual != null && actual.isNotEmpty) {
      return actual;
    }

    final actualMin = map['actualMin']?.toString();
    final actualMax = map['actualMax']?.toString();
    if (actualMin != null && actualMax != null) {
      return '($actualMin, $actualMax)';
    }
    return '?';
  }

  static List<String> formatExpectedRanges(Map<String, dynamic> map) {
    final values = <String>[];

    final expectedRanges = map['expectedRanges'];
    if (expectedRanges is List) {
      for (final item in expectedRanges) {
        if (item is Map) {
          final itemMap = Map<String, dynamic>.from(item);
          final min = itemMap['min']?.toString();
          final max = itemMap['max']?.toString();
          if (min != null && max != null) {
            values.add('($min, $max)');
          }
        } else if (item != null) {
          values.add(item.toString());
        }
      }
    }

    if (values.isNotEmpty) {
      return values.toSet().toList();
    }

    final fallback = map['expected'];
    if (fallback is List) {
      return fallback.map((e) => e.toString()).toSet().toList();
    }
    if (fallback != null) {
      return [fallback.toString()];
    }
    return const <String>[];
  }

  static double? parseNumericValue(
    dynamic value, {
    void Function(String message)? onError,
    String context = 'numeric value',
  }) {
    if (value is num) return value.toDouble();
    if (value == null) return null;

    final raw =
        value.toString().trim().replaceAll(RegExp(r'[\u00B5\u03BC]'), 'u');
    if (raw.isEmpty) return null;

    final normalized = raw.contains(',') && !raw.contains('.')
        ? raw.replaceAll(',', '.')
        : raw.replaceAll(',', '');
    final text = normalized.replaceAll(' ', '');

    final match = RegExp(
      r'^([-+]?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)([A-Za-z%]*)$',
    ).firstMatch(text);
    if (match == null) {
      final fallback = double.tryParse(text);
      if (fallback == null) {
        _logError('Unable to parse $context from "$value".', onError);
      }
      return fallback;
    }

    final number = double.tryParse(match.group(1) ?? '');
    if (number == null) {
      _logError(
          'Unable to parse number token in $context from "$value".', onError);
      return null;
    }

    final unit = (match.group(2) ?? '').toLowerCase();
    const multipliers = <String, double>{
      '': 1,
      '%': 1,
      'k': 1e3,
      'meg': 1e6,
      'g': 1e9,
      'm': 1e-3,
      'u': 1e-6,
      'n': 1e-9,
      'p': 1e-12,
    };
    return number * (multipliers[unit] ?? 1);
  }

  static Map<String, double>? parseRangeText(
    String text, {
    void Function(String message)? onError,
    String context = 'range',
  }) {
    final match =
        RegExp(r'\(\s*([^,()]+)\s*,\s*([^()]+)\s*\)').firstMatch(text);
    if (match == null) return null;

    final min = parseNumericValue(
      match.group(1),
      onError: onError,
      context: '$context min',
    );
    final max = parseNumericValue(
      match.group(2),
      onError: onError,
      context: '$context max',
    );
    if (min == null || max == null) return null;

    return <String, double>{'min': min, 'max': max};
  }

  static ParsedMeasurementLine? parseMeasurementLine(
    String line, {
    void Function(String message)? onError,
    bool componentOnly = false,
  }) {
    final text = line.trim();
    if (text.isEmpty) {
      _logError('Skipping empty measurement line.', onError);
      return null;
    }

    final match = RegExp(
      r'^([A-Za-z0-9][A-Za-z0-9_-]*)\s*=\s*([^()]*)\(\s*([^,()]+)\s*,\s*([^()]+)\s*\)\s*$',
    ).firstMatch(text);

    if (match == null) {
      _logError('Malformed measurement line skipped: "$text".', onError);
      return null;
    }

    final code = match.group(1)?.trim() ?? '';
    final valueToken = (match.group(2) ?? '').trim();
    final minToken = match.group(3) ?? '';
    final maxToken = match.group(4) ?? '';

    if (componentOnly && !isComponentCode(code)) {
      _logError('Non-component code skipped in component-only mode: "$code".',
          onError);
      return null;
    }

    final actualValue = valueToken.isEmpty
        ? null
        : parseNumericValue(
            valueToken,
            onError: onError,
            context: '$code actual value',
          );
    final minValue = parseNumericValue(
      minToken,
      onError: onError,
      context: '$code min value',
    );
    final maxValue = parseNumericValue(
      maxToken,
      onError: onError,
      context: '$code max value',
    );

    if (code.isEmpty || minValue == null || maxValue == null) {
      _logError('Invalid measurement data skipped: "$text".', onError);
      return null;
    }

    return ParsedMeasurementLine(
      code: code,
      actualValue: actualValue,
      min: minValue,
      max: maxValue,
    );
  }

  static double? extractActualValueFromLineText({
    required String lineText,
    String? expectedCode,
    void Function(String message)? onError,
    bool componentOnly = false,
  }) {
    if (componentOnly &&
        expectedCode != null &&
        expectedCode.isNotEmpty &&
        !isComponentCode(expectedCode)) {
      _logError(
        'Expected code "$expectedCode" is non-component in component-only mode.',
        onError,
      );
      return null;
    }

    final parsed = parseMeasurementLine(
      lineText,
      onError: onError,
      componentOnly: componentOnly,
    );
    if (parsed == null) return null;
    if (expectedCode != null &&
        expectedCode.isNotEmpty &&
        parsed.code != expectedCode) {
      _logError(
        'Measurement code mismatch. Expected "$expectedCode", got "${parsed.code}".',
        onError,
      );
      return null;
    }
    return parsed.actualValue;
  }

  static Map<String, double>? extractActualRange(
    Map<String, dynamic> map, {
    void Function(String message)? onError,
    bool componentOnly = false,
    String? expectedCode,
  }) {
    if (componentOnly &&
        expectedCode != null &&
        expectedCode.isNotEmpty &&
        !isComponentCode(expectedCode)) {
      _logError(
        'Expected code "$expectedCode" is non-component in component-only mode.',
        onError,
      );
      return null;
    }

    final directMin = parseNumericValue(
      map['actualMin'],
      onError: onError,
      context: 'actualMin',
    );
    final directMax = parseNumericValue(
      map['actualMax'],
      onError: onError,
      context: 'actualMax',
    );
    if (directMin != null && directMax != null) {
      return <String, double>{'min': directMin, 'max': directMax};
    }

    final actualText = map['actual']?.toString() ?? '';
    final fromActual = parseRangeText(
      actualText,
      onError: onError,
      context: 'actual',
    );
    if (fromActual != null) return fromActual;

    final lineText = map['lineText']?.toString() ?? '';
    final parsed = parseMeasurementLine(
      lineText,
      onError: onError,
      componentOnly: componentOnly,
    );
    if (parsed != null) {
      return <String, double>{'min': parsed.min, 'max': parsed.max};
    }
    return parseRangeText(
      lineText,
      onError: onError,
      context: 'lineText',
    );
  }

  static List<Map<String, double>> extractExpectedRangePairs(
    Map<String, dynamic> map, {
    void Function(String message)? onError,
  }) {
    final ranges = <Map<String, double>>[];

    final expectedRanges = map['expectedRanges'];
    if (expectedRanges is List) {
      for (final item in expectedRanges) {
        if (item is! Map) continue;
        final itemMap = Map<String, dynamic>.from(item);
        final min = parseNumericValue(
          itemMap['min'],
          onError: onError,
          context: 'expected min',
        );
        final max = parseNumericValue(
          itemMap['max'],
          onError: onError,
          context: 'expected max',
        );
        if (min == null || max == null) continue;
        ranges.add(<String, double>{'min': min, 'max': max});
      }
    }

    final expected = map['expected'];
    if (expected is List) {
      for (final item in expected) {
        final range = parseRangeText(
          item?.toString() ?? '',
          onError: onError,
          context: 'expected',
        );
        if (range != null) ranges.add(range);
      }
    } else if (expected != null) {
      final range = parseRangeText(
        expected.toString(),
        onError: onError,
        context: 'expected',
      );
      if (range != null) ranges.add(range);
    }

    return ranges;
  }

  static List<String> extractComponentCodesFromDiffs(
    Iterable<dynamic> diffs, {
    bool requireNumericRange = true,
    bool applyComponentNameFilter = false,
    List<RegExp>? nonComponentCodePatterns,
    List<RegExp>? forceIncludeCodePatterns,
  }) {
    final codes = <String>{};
    for (final diff in diffs) {
      if (diff is! Map) continue;
      final map = Map<String, dynamic>.from(diff);
      final code = map['code']?.toString();
      if (code == null || code.trim().isEmpty) continue;

      if (applyComponentNameFilter &&
          !isComponentCode(
            code,
            nonComponentCodePatterns: nonComponentCodePatterns,
            forceIncludeCodePatterns: forceIncludeCodePatterns,
          )) {
        continue;
      }

      if (requireNumericRange) {
        final actualRange = extractActualRange(map);
        if (actualRange == null) continue;
      }

      codes.add(code.trim());
    }

    final sorted = codes.toList()..sort();
    return sorted;
  }

  static void _logError(
    String message,
    void Function(String message)? onError,
  ) {
    if (_loggedErrors.add(message)) {
      debugPrint('[measurement-parser] $message');
    }
    onError?.call(message);
  }
}
