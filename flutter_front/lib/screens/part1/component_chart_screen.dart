library;

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ComponentChartPoint {
  final DateTime time;
  final double actualValue;
  final double actualMin;
  final double actualMax;
  final double referenceMin;
  final double referenceMax;
  final String fileName;
  final int lineNumber;

  const ComponentChartPoint({
    required this.time,
    required this.actualValue,
    required this.actualMin,
    required this.actualMax,
    required this.referenceMin,
    required this.referenceMax,
    required this.fileName,
    required this.lineNumber,
  });
}

enum _ScaleMode {
  linear,
  symlog,
}

class ComponentChartScreen extends StatefulWidget {
  final String indexCode;
  final String componentCode;
  final List<ComponentChartPoint> points;

  const ComponentChartScreen({
    super.key,
    required this.indexCode,
    required this.componentCode,
    required this.points,
  });

  @override
  State<ComponentChartScreen> createState() => _ComponentChartScreenState();
}

class _ComponentChartScreenState extends State<ComponentChartScreen> {
  _ScaleMode _scaleMode = _ScaleMode.symlog;
  final ScrollController _horizontalScrollController = ScrollController();
  double _zoomY = 1.0;
  double _zoomYCenterFactor = 0.5;
  static const double _minZoomY = 1.0;
  static const double _maxZoomY = 20.0;
  static const double _edgeHeadroomRatio = 0.04;
  static const double _seriesSeparationRatio = 0.006;
  double _lastChartHeight = 1.0;
  double _lastBaseMinPlotY = 0.0;
  double _lastBaseMaxPlotY = 1.0;
  double _lastVisibleMinPlotY = 0.0;
  double _lastVisibleMaxPlotY = 1.0;

  @override
  void dispose() {
    _horizontalScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...widget.points]..sort((a, b) => a.time.compareTo(b.time));
    final indexed = _indexedPoints(sorted);
    final spansMultipleDays = _spansMultipleDays(indexed);
    final symlogConfig = _computeSymlogConfig(indexed);

    final rawValues = _collectRawValues(indexed);
    final minRawY = rawValues.isEmpty ? 0.0 : rawValues.reduce(math.min);
    final maxRawY = rawValues.isEmpty ? 1.0 : rawValues.reduce(math.max);
    final rawSpan = (maxRawY - minRawY).abs();
    final rawPadding = _scaleMode == _ScaleMode.linear
        ? (rawSpan == 0 ? (maxRawY.abs() * 0.1 + 1.0) : rawSpan * 0.1)
        : (rawSpan == 0
            ? math.max(symlogConfig.scale * 0.5, 1.0)
            : math.max(rawSpan * 0.05, symlogConfig.scale * 0.8));

    var baseMinPlotY = _toPlotY(
      minRawY - rawPadding,
      mode: _scaleMode,
      symlogConfig: symlogConfig,
    );
    var baseMaxPlotY = _toPlotY(
      maxRawY + rawPadding,
      mode: _scaleMode,
      symlogConfig: symlogConfig,
    );
    if (baseMinPlotY > baseMaxPlotY) {
      final temp = baseMinPlotY;
      baseMinPlotY = baseMaxPlotY;
      baseMaxPlotY = temp;
    }
    if ((baseMaxPlotY - baseMinPlotY).abs() < 1e-9) {
      baseMinPlotY -= 0.5;
      baseMaxPlotY += 0.5;
    }
    final basePlotSpan = (baseMaxPlotY - baseMinPlotY).abs();
    final edgeHeadroom = math.max(basePlotSpan * _edgeHeadroomRatio, 1e-6);
    baseMinPlotY -= edgeHeadroom;
    baseMaxPlotY += edgeHeadroom;

    final seriesOffset =
        math.max((baseMaxPlotY - baseMinPlotY) * _seriesSeparationRatio, 1e-6);

    final actualValueSpots = _seriesSpots(
      indexed,
      (point) => point.actualValue,
      mode: _scaleMode,
      symlogConfig: symlogConfig,
      yOffset: 0,
    );
    final actualMinSpots = _seriesSpots(
      indexed,
      (point) => point.actualMin,
      mode: _scaleMode,
      symlogConfig: symlogConfig,
      yOffset: -seriesOffset,
    );
    final actualMaxSpots = _seriesSpots(
      indexed,
      (point) => point.actualMax,
      mode: _scaleMode,
      symlogConfig: symlogConfig,
      yOffset: -seriesOffset,
    );
    final referenceMinSpots = _seriesSpots(
      indexed,
      (point) => point.referenceMin,
      mode: _scaleMode,
      symlogConfig: symlogConfig,
      yOffset: seriesOffset,
    );
    final referenceMaxSpots = _seriesSpots(
      indexed,
      (point) => point.referenceMax,
      mode: _scaleMode,
      symlogConfig: symlogConfig,
      yOffset: seriesOffset,
    );

    final visibleYRange = _applyYZoomRange(
      baseMin: baseMinPlotY,
      baseMax: baseMaxPlotY,
      zoom: _zoomY,
      centerFactor: _zoomYCenterFactor,
    );
    final minPlotY = visibleYRange.minY;
    final maxPlotY = visibleYRange.maxY;

    _lastBaseMinPlotY = baseMinPlotY;
    _lastBaseMaxPlotY = baseMaxPlotY;
    _lastVisibleMinPlotY = minPlotY;
    _lastVisibleMaxPlotY = maxPlotY;

    final yInterval = _nicePlotInterval(maxPlotY - minPlotY, targetTicks: 8);

    final maxX = indexed.isEmpty ? 1.0 : (indexed.length - 1).toDouble();
    final dotStep = _dotStep(indexed.length);
    final dotRadius = _dotRadius(indexed.length);
    final pointSpacing = _pointSpacing(indexed.length);
    final mediaWidth = MediaQuery.of(context).size.width;
    final baseChartWidth =
        math.max(mediaWidth - 60, indexed.length * pointSpacing);
    final chartWidth = baseChartWidth;
    final labelStep = _labelStep(
      count: indexed.length,
      chartWidth: chartWidth,
      spansMultipleDays: spansMultipleDays,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
            'Component Chart - ${widget.componentCode} (Index ${widget.indexCode})'),
        backgroundColor: Colors.blueAccent,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: indexed.isEmpty
              ? const Center(
                  child: Text('No chart data available for this component.'),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Data points: ${indexed.length}',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Linear'),
                          selected: _scaleMode == _ScaleMode.linear,
                          onSelected: (selected) {
                            if (!selected) return;
                            setState(() => _scaleMode = _ScaleMode.linear);
                          },
                        ),
                        ChoiceChip(
                          label: const Text('Log (SymLog)'),
                          selected: _scaleMode == _ScaleMode.symlog,
                          onSelected: (selected) {
                            if (!selected) return;
                            setState(() => _scaleMode = _ScaleMode.symlog);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _scaleMode == _ScaleMode.symlog
                          ? 'Centered SymLog scale is active: it centers on the data median and compresses outliers while keeping all points visible.'
                          : 'Linear scale is active: values are shown without transformation.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blueGrey[700],
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          'Wheel: pan | Ctrl + wheel: Y zoom (${_zoomY.toStringAsFixed(2)}x)',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[700],
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: (_zoomY > _minZoomY + 1e-6 ||
                                  (_zoomYCenterFactor - 0.5).abs() > 1e-6)
                              ? _resetZoom
                              : null,
                          child: const Text('Reset Y Zoom'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: const [
                        _LegendItem(label: 'Actual Value', color: Colors.blue),
                        _LegendItem(
                            label: 'Actual Min', color: Colors.deepOrange),
                        _LegendItem(label: 'Actual Max', color: Colors.red),
                        _LegendItem(label: 'Reference Min', color: Colors.teal),
                        _LegendItem(
                            label: 'Reference Max', color: Colors.green),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Card(
                        elevation: 1,
                        clipBehavior: Clip.none,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              _lastChartHeight =
                                  math.max(1.0, constraints.maxHeight);
                              return Listener(
                                onPointerSignal: _handlePointerSignal,
                                child: SingleChildScrollView(
                                  controller: _horizontalScrollController,
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                    width: chartWidth,
                                    child: LineChart(
                                      LineChartData(
                                        minX: 0,
                                        maxX: maxX,
                                        minY: minPlotY,
                                        maxY: maxPlotY,
                                        clipData: const FlClipData.none(),
                                        lineTouchData: LineTouchData(
                                          touchSpotThreshold: 10,
                                          touchTooltipData:
                                              LineTouchTooltipData(
                                            maxContentWidth: 180,
                                            fitInsideHorizontally: true,
                                            fitInsideVertically: true,
                                            tooltipMargin: 12,
                                            getTooltipItems: (spots) {
                                              if (spots.isEmpty) {
                                                return const <LineTooltipItem?>[];
                                              }

                                              final primarySpot = spots.first;
                                              final idx = primarySpot.x
                                                  .round()
                                                  .clamp(0, indexed.length - 1);
                                              final point = indexed[idx];
                                              final seriesLabel = _seriesLabel(
                                                  primarySpot.barIndex);
                                              final rawValue = _rawSeriesValue(
                                                  point, primarySpot.barIndex);

                                              return spots
                                                  .asMap()
                                                  .entries
                                                  .map((entry) {
                                                if (entry.key != 0) return null;
                                                return LineTooltipItem(
                                                  '${_formatShortDateTime(point.time)}\n'
                                                  '$seriesLabel: ${_formatTooltipValue(rawValue)}',
                                                  const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 10,
                                                  ),
                                                );
                                              }).toList();
                                            },
                                          ),
                                        ),
                                        gridData: FlGridData(
                                          show: true,
                                          drawVerticalLine: true,
                                          horizontalInterval: yInterval,
                                          verticalInterval:
                                              _gridXInterval(labelStep),
                                        ),
                                        titlesData: FlTitlesData(
                                          leftTitles: AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: true,
                                              reservedSize: 80,
                                              interval: yInterval,
                                              getTitlesWidget: (value, _) {
                                                final raw = _fromPlotY(
                                                  value,
                                                  mode: _scaleMode,
                                                  symlogConfig: symlogConfig,
                                                );
                                                return Text(
                                                  _formatAxisNumber(raw),
                                                  style: const TextStyle(
                                                      fontSize: 10),
                                                );
                                              },
                                            ),
                                            axisNameWidget: Text(
                                              _scaleMode == _ScaleMode.symlog
                                                  ? 'Component Values (Centered SymLog)'
                                                  : 'Component Values',
                                              style:
                                                  const TextStyle(fontSize: 11),
                                            ),
                                          ),
                                          rightTitles: const AxisTitles(
                                            sideTitles:
                                                SideTitles(showTitles: false),
                                          ),
                                          topTitles: const AxisTitles(
                                            sideTitles:
                                                SideTitles(showTitles: false),
                                          ),
                                          bottomTitles: AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: true,
                                              reservedSize: 34,
                                              interval: 1,
                                              getTitlesWidget: (value, _) {
                                                final idx = value.round();
                                                if (idx < 0 ||
                                                    idx >= indexed.length) {
                                                  return const SizedBox
                                                      .shrink();
                                                }
                                                if (idx % labelStep != 0 &&
                                                    idx != indexed.length - 1) {
                                                  return const SizedBox
                                                      .shrink();
                                                }

                                                return Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 6),
                                                  child: Text(
                                                    _formatXAxisLabel(
                                                      indexed[idx].time,
                                                      spansMultipleDays:
                                                          spansMultipleDays,
                                                    ),
                                                    style: const TextStyle(
                                                        fontSize: 10),
                                                  ),
                                                );
                                              },
                                            ),
                                            axisNameWidget: const Text(
                                              'Time',
                                              style: TextStyle(fontSize: 11),
                                            ),
                                          ),
                                        ),
                                        borderData: FlBorderData(
                                          show: true,
                                          border: Border.all(
                                              color: Colors.grey.shade400),
                                        ),
                                        lineBarsData: [
                                          _pointSeries(
                                            actualValueSpots,
                                            color: Colors.blue.shade700,
                                            dotRadius: dotRadius + 0.2,
                                            dotStep: dotStep,
                                          ),
                                          _pointSeries(
                                            actualMinSpots,
                                            color: Colors.deepOrange.shade500,
                                            dotRadius: dotRadius,
                                            dotStep: dotStep,
                                          ),
                                          _pointSeries(
                                            actualMaxSpots,
                                            color: Colors.red.shade600,
                                            dotRadius: dotRadius,
                                            dotStep: dotStep,
                                          ),
                                          _pointSeries(
                                            referenceMinSpots,
                                            color: Colors.teal.shade600,
                                            dotRadius: dotRadius,
                                            dotStep: dotStep,
                                          ),
                                          _pointSeries(
                                            referenceMaxSpots,
                                            color: Colors.green.shade700,
                                            dotRadius: dotRadius,
                                            dotStep: dotStep,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  void _handlePointerSignal(PointerSignalEvent signal) {
    if (signal is! PointerScrollEvent) return;
    if (_isZoomModifierPressed()) {
      _handleWheelYZoom(signal);
      return;
    }
    _handleWheelPan(signal);
  }

  void _handleWheelPan(PointerScrollEvent event) {
    final controller = _horizontalScrollController;
    if (!controller.hasClients) return;

    final dx = event.scrollDelta.dx;
    final dy = event.scrollDelta.dy;
    final delta = dx.abs() > 0 ? dx : dy;
    if (delta == 0) return;

    final nextOffset = (controller.offset + delta)
        .clamp(0.0, controller.position.maxScrollExtent);
    if ((nextOffset - controller.offset).abs() < 0.1) return;
    controller.jumpTo(nextOffset.toDouble());
  }

  bool _isZoomModifierPressed() {
    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    return pressed.contains(LogicalKeyboardKey.controlLeft) ||
        pressed.contains(LogicalKeyboardKey.controlRight) ||
        pressed.contains(LogicalKeyboardKey.metaLeft) ||
        pressed.contains(LogicalKeyboardKey.metaRight);
  }

  void _handleWheelYZoom(PointerScrollEvent event) {
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;

    const zoomStep = 1.12;
    final oldZoom = _zoomY;
    final zoomMultiplier = dy < 0 ? zoomStep : (1 / zoomStep);
    final newZoom = (oldZoom * zoomMultiplier).clamp(_minZoomY, _maxZoomY);
    if ((newZoom - oldZoom).abs() < 1e-6) return;

    final baseMin = _lastBaseMinPlotY;
    final baseMax = _lastBaseMaxPlotY;
    final baseSpan = baseMax - baseMin;
    if (!baseSpan.isFinite || baseSpan <= 0) return;

    final currentMin = _lastVisibleMinPlotY;
    final currentMax = _lastVisibleMaxPlotY;
    final currentSpan = currentMax - currentMin;
    if (!currentSpan.isFinite || currentSpan <= 0) return;

    final chartHeight = _lastChartHeight <= 0 ? 1.0 : _lastChartHeight;
    final pointerY = event.localPosition.dy.clamp(0.0, chartHeight);
    final t = (1.0 - (pointerY / chartHeight)).clamp(0.0, 1.0);
    final anchorPlot = currentMin + (currentSpan * t);

    final newSpan = baseSpan / newZoom;
    var center = anchorPlot + ((0.5 - t) * newSpan);

    final minCenter = baseMin + (newSpan / 2);
    final maxCenter = baseMax - (newSpan / 2);
    if (minCenter <= maxCenter) {
      center = center.clamp(minCenter, maxCenter);
    } else {
      center = (baseMin + baseMax) / 2;
    }

    final centerFactor = ((center - baseMin) / baseSpan).clamp(0.0, 1.0);

    setState(() {
      _zoomY = newZoom;
      _zoomYCenterFactor = centerFactor.toDouble();
    });
  }

  void _resetZoom() {
    if (_zoomY == _minZoomY && (_zoomYCenterFactor - 0.5).abs() < 1e-6) return;
    setState(() {
      _zoomY = _minZoomY;
      _zoomYCenterFactor = 0.5;
    });
  }

  static _PlotRange _applyYZoomRange({
    required double baseMin,
    required double baseMax,
    required double zoom,
    required double centerFactor,
  }) {
    final baseSpan = baseMax - baseMin;
    if (!baseSpan.isFinite || baseSpan <= 0) {
      return _PlotRange(minY: baseMin, maxY: baseMax);
    }

    final safeZoom = zoom.clamp(_minZoomY, _maxZoomY);
    if (safeZoom <= 1.000001) {
      return _PlotRange(minY: baseMin, maxY: baseMax);
    }

    final visibleSpan = baseSpan / safeZoom;
    var center = baseMin + (baseSpan * centerFactor.clamp(0.0, 1.0));
    final minCenter = baseMin + (visibleSpan / 2);
    final maxCenter = baseMax - (visibleSpan / 2);
    if (minCenter <= maxCenter) {
      center = center.clamp(minCenter, maxCenter);
    } else {
      center = (baseMin + baseMax) / 2;
    }

    var minY = center - (visibleSpan / 2);
    var maxY = center + (visibleSpan / 2);

    if (minY < baseMin) {
      maxY += (baseMin - minY);
      minY = baseMin;
    }
    if (maxY > baseMax) {
      minY -= (maxY - baseMax);
      maxY = baseMax;
    }
    minY = minY.clamp(baseMin, baseMax);
    maxY = maxY.clamp(baseMin, baseMax);
    if ((maxY - minY).abs() < 1e-9) {
      minY = baseMin;
      maxY = baseMax;
    }

    return _PlotRange(minY: minY.toDouble(), maxY: maxY.toDouble());
  }

  static List<ComponentChartPoint> _indexedPoints(
      List<ComponentChartPoint> points) {
    return points;
  }

  static List<FlSpot> _seriesSpots(
    List<ComponentChartPoint> points,
    double Function(ComponentChartPoint point) selector, {
    required _ScaleMode mode,
    required _SymlogConfig symlogConfig,
    double yOffset = 0,
  }) {
    final spots = <FlSpot>[];
    for (var i = 0; i < points.length; i++) {
      final rawY = selector(points[i]);
      if (!rawY.isFinite) continue;
      final transformedY = _toPlotY(
        rawY,
        mode: mode,
        symlogConfig: symlogConfig,
      );
      if (!transformedY.isFinite) continue;
      spots.add(FlSpot(i.toDouble(), transformedY + yOffset));
    }
    return spots;
  }

  static LineChartBarData _pointSeries(
    List<FlSpot> spots, {
    required Color color,
    double dotRadius = 1.4,
    bool showLine = true,
    int dotStep = 1,
  }) {
    final safeDotStep = math.max(1, dotStep);
    return LineChartBarData(
      spots: spots,
      color:
          showLine ? color.withValues(alpha: 0.85) : color.withValues(alpha: 0),
      barWidth: showLine ? 1.8 : 0,
      isCurved: false,
      isStrokeCapRound: true,
      preventCurveOverShooting: false,
      dotData: FlDotData(
        show: true,
        checkToShowDot: (spot, barData) {
          if (safeDotStep <= 1) return true;
          final idx = spot.x.round();
          final lastIndex =
              barData.spots.isEmpty ? 0 : barData.spots.last.x.round();
          return idx % safeDotStep == 0 || idx == lastIndex;
        },
        getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
          radius: dotRadius,
          color: color,
          strokeWidth: 0.8,
          strokeColor: Colors.white,
        ),
      ),
      belowBarData: BarAreaData(show: false),
    );
  }

  static double _toPlotY(
    double rawValue, {
    required _ScaleMode mode,
    required _SymlogConfig symlogConfig,
  }) {
    if (!rawValue.isFinite) return double.nan;
    if (mode == _ScaleMode.linear) return rawValue;

    final centered = rawValue - symlogConfig.center;
    final safeScale = symlogConfig.scale <= 0 ? 1.0 : symlogConfig.scale;
    final sign = centered < 0 ? -1.0 : 1.0;
    return sign * math.log(1 + (centered.abs() / safeScale));
  }

  static double _fromPlotY(
    double plotValue, {
    required _ScaleMode mode,
    required _SymlogConfig symlogConfig,
  }) {
    if (!plotValue.isFinite) return double.nan;
    if (mode == _ScaleMode.linear) return plotValue;

    final safeScale = symlogConfig.scale <= 0 ? 1.0 : symlogConfig.scale;
    final sign = plotValue < 0 ? -1.0 : 1.0;
    final centered = sign * safeScale * (math.exp(plotValue.abs()) - 1);
    return symlogConfig.center + centered;
  }

  static _SymlogConfig _computeSymlogConfig(List<ComponentChartPoint> points) {
    final values = _collectRawValues(points)..sort();
    if (values.isEmpty) {
      return const _SymlogConfig(center: 0, scale: 1);
    }

    final center = _percentile(values, 0.50);
    final q1 = _percentile(values, 0.25);
    final q3 = _percentile(values, 0.75);
    final p10 = _percentile(values, 0.10);
    final p90 = _percentile(values, 0.90);

    final iqr = (q3 - q1).abs();
    final p10ToP90 = (p90 - p10).abs();
    final fullSpan = (values.last - values.first).abs();

    final absDeviations = values.map((v) => (v - center).abs()).toList()
      ..sort();
    final mad = _percentile(absDeviations, 0.50);

    final robustSpread = [
      iqr / 1.349,
      mad * 1.4826,
      p10ToP90 / 4.0,
      center.abs() * 0.005,
      1e-6,
    ].reduce(math.max);

    final minScale = math.max(fullSpan * 0.001, 1e-6);
    final maxScale = math.max(fullSpan * 0.25, minScale);
    final clampedScale = robustSpread.clamp(minScale, maxScale);

    return _SymlogConfig(
      center: center,
      scale: clampedScale,
    );
  }

  static double _percentile(List<double> sorted, double q) {
    if (sorted.isEmpty) return 0;
    if (sorted.length == 1) return sorted.first;

    final clampedQ = q.clamp(0, 1);
    final pos = clampedQ * (sorted.length - 1);
    final left = pos.floor();
    final right = pos.ceil();

    if (left == right) return sorted[left];

    final weight = pos - left;
    return sorted[left] * (1 - weight) + sorted[right] * weight;
  }

  static List<double> _collectRawValues(List<ComponentChartPoint> points) {
    final values = <double>[];

    void addValue(double value) {
      if (value.isFinite) values.add(value);
    }

    for (final point in points) {
      addValue(point.actualValue);
      addValue(point.actualMin);
      addValue(point.actualMax);
      addValue(point.referenceMin);
      addValue(point.referenceMax);
    }

    return values;
  }

  static String _seriesLabel(int barIndex) {
    switch (barIndex) {
      case 0:
        return 'Actual Value';
      case 1:
        return 'Actual Min';
      case 2:
        return 'Actual Max';
      case 3:
        return 'Reference Min';
      case 4:
        return 'Reference Max';
      default:
        return 'Value';
    }
  }

  static double _rawSeriesValue(ComponentChartPoint point, int barIndex) {
    switch (barIndex) {
      case 0:
        return point.actualValue;
      case 1:
        return point.actualMin;
      case 2:
        return point.actualMax;
      case 3:
        return point.referenceMin;
      case 4:
        return point.referenceMax;
      default:
        return point.actualValue;
    }
  }

  static bool _spansMultipleDays(List<ComponentChartPoint> points) {
    if (points.length < 2) return false;
    final first = points.first.time;
    for (var i = 1; i < points.length; i++) {
      final current = points[i].time;
      if (current.year != first.year ||
          current.month != first.month ||
          current.day != first.day) {
        return true;
      }
    }
    return false;
  }

  static int _labelStep({
    required int count,
    required double chartWidth,
    required bool spansMultipleDays,
  }) {
    if (count <= 1) return 1;

    final estimatedLabelWidth = spansMultipleDays ? 98.0 : 58.0;
    final usableWidth = math.max(120.0, chartWidth - 24);
    final maxLabels = math.max(2, (usableWidth / estimatedLabelWidth).floor());

    return math.max(1, (count / maxLabels).ceil());
  }

  static double _gridXInterval(int step) {
    return math.max(1, step / 2).toDouble();
  }

  static int _dotStep(int count) {
    if (count <= 120) return 1;
    const targetVisibleDots = 220.0;
    return math.max(1, (count / targetVisibleDots).ceil());
  }

  static double _dotRadius(int count) {
    if (count <= 60) return 2.8;
    if (count <= 120) return 2.3;
    if (count <= 500) return 1.8;
    if (count <= 1200) return 1.5;
    if (count <= 2500) return 1.2;
    return 1.0;
  }

  static double _pointSpacing(int count) {
    if (count <= 120) return 8.0;
    if (count <= 500) return 5.0;
    if (count <= 1200) return 3.8;
    if (count <= 2500) return 3.0;
    return 2.4;
  }

  static double _nicePlotInterval(double span, {int targetTicks = 8}) {
    if (span <= 0 || !span.isFinite) return 1;
    final rawInterval = span / targetTicks;
    final magnitude =
        math.pow(10, (math.log(rawInterval) / math.ln10).floor()).toDouble();
    final residual = rawInterval / magnitude;
    double niceInterval;
    if (residual <= 1.5) {
      niceInterval = magnitude;
    } else if (residual <= 3.5) {
      niceInterval = 2 * magnitude;
    } else if (residual <= 7.5) {
      niceInterval = 5 * magnitude;
    } else {
      niceInterval = 10 * magnitude;
    }
    return math.max(niceInterval, 1e-10);
  }

  static String _formatAxisNumber(double value) {
    final absValue = value.abs();
    if (absValue >= 1000) return value.toStringAsFixed(0);
    if (absValue >= 100) return value.toStringAsFixed(1);
    if (absValue >= 10) return value.toStringAsFixed(2);
    if (absValue >= 1) return value.toStringAsFixed(4);
    return value.toStringAsPrecision(4);
  }

  static String _formatTooltipValue(double value) {
    if (!value.isFinite) return 'N/A';
    final absValue = value.abs();
    if (absValue >= 1000) return value.toStringAsFixed(2);
    if (absValue >= 10) return value.toStringAsFixed(4);
    if (absValue >= 1) return value.toStringAsFixed(6);
    return value.toStringAsPrecision(6);
  }

  static String _formatTime(DateTime time, {bool includeSeconds = true}) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    if (!includeSeconds) return '$hh:$mm';
    final ss = time.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  static String _formatXAxisLabel(
    DateTime time, {
    required bool spansMultipleDays,
  }) {
    final timeLabel = _formatTime(time, includeSeconds: false);
    if (!spansMultipleDays) return timeLabel;
    final dd = time.day.toString().padLeft(2, '0');
    final mm = time.month.toString().padLeft(2, '0');
    return '$dd/$mm $timeLabel';
  }

  static String _formatShortDateTime(DateTime time) {
    final dd = time.day.toString().padLeft(2, '0');
    final mm = time.month.toString().padLeft(2, '0');
    final hh = time.hour.toString().padLeft(2, '0');
    final min = time.minute.toString().padLeft(2, '0');
    final ss = time.second.toString().padLeft(2, '0');
    return '$dd/$mm $hh:$min:$ss';
  }
}

class _SymlogConfig {
  final double center;
  final double scale;

  const _SymlogConfig({
    required this.center,
    required this.scale,
  });
}

class _PlotRange {
  final double minY;
  final double maxY;

  const _PlotRange({
    required this.minY,
    required this.maxY,
  });
}

class _LegendItem extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendItem({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 0.6),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
