import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../resource_calculator.dart';
import '../resource_history.dart';
import 'app_theme.dart';

class TrendPanel extends StatefulWidget {
  const TrendPanel({super.key, required this.ledger, required this.today});
  final ResourceLedger ledger;
  final DateTime today;

  @override
  State<TrendPanel> createState() => _TrendPanelState();
}

class _TrendPanelState extends State<TrendPanel> {
  ResourceKind _kind = ResourceKind.oroberyl;
  TrendMode _mode = TrendMode.both;
  int _range = 30;
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final points = buildTrend(
      widget.ledger,
      _kind,
      _mode,
      today: widget.today,
      rangeDays: _range,
    );
    final accent = AppColors.resource(_kind);
    final compact = MediaQuery.sizeOf(context).width < 560;

    return SurfacePanel(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 22,
        vertical: compact ? 16 : 22,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final title = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.insights_rounded,
                    size: 20,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 10),
                  Text('资源波动', style: Theme.of(context).textTheme.titleLarge),
                ],
              );
              final controls = _combinedControls(
                small: constraints.maxWidth < 520,
              );
              final chips = _kindChips();
              if (constraints.maxWidth >= 860) {
                return Row(
                  children: [
                    title,
                    const SizedBox(width: 18),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: chips,
                      ),
                    ),
                    controls,
                  ],
                );
              }
              if (constraints.maxWidth >= 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [title, const Spacer(), controls]),
                    const SizedBox(height: 10),
                    chips,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      title,
                      const SizedBox(width: 6),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: controls,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  chips,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          if (points.isEmpty)
            SizedBox(
              height: 220,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: const BoxDecoration(
                        color: AppColors.raised,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.show_chart_rounded,
                        color: AppColors.muted,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 15),
                    Text(
                      _mode == TrendMode.balance
                          ? '这个时间范围还没有记录'
                          : '当前范围内至少需要两个游戏日的有效记录',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      '无需每天记录，按实际间隔计算',
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            if (_mode != TrendMode.balance) ...[
              _summary(points, accent, compact: compact),
              const SizedBox(height: 8),
            ],
            SizedBox(
              height: 195,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final geometry = ChartGeometry(
                    points,
                    _mode,
                    Size(constraints.maxWidth, 195),
                  );
                  void selectAt(Offset position) {
                    final index = geometry.indexAtX(position.dx);
                    if (_selected != index) {
                      setState(() => _selected = index);
                    }
                  }

                  final selectedPoint = _selected == null
                      ? null
                      : points[_selected!.clamp(0, points.length - 1)];
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Semantics(
                        label:
                            '${_kind.label}${_mode == TrendMode.both ? '获取与支出' : '余额'}图，${points.length}个已确认数据点',
                        child: MouseRegion(
                          onHover: (event) => selectAt(event.localPosition),
                          onExit: (_) => setState(() => _selected = null),
                          child: GestureDetector(
                            onTapDown: (details) =>
                                selectAt(details.localPosition),
                            child: CustomPaint(
                              key: const ValueKey('resource-trend-chart'),
                              size: Size(constraints.maxWidth, 195),
                              painter: ResourceChartPainter(
                                geometry: geometry,
                                accent: accent,
                                selectedIndex: (_selected ?? points.length - 1)
                                    .clamp(0, points.length - 1),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (selectedPoint != null)
                        _selectionBubble(
                          geometry,
                          selectedPoint,
                          constraints.maxWidth,
                          accent,
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _combinedControls({required bool small}) {
    final rangeSegments = <Widget>[
      for (final option in const [(7, '7 天'), (30, '30 天'), (0, '全部')])
        _controlSegment(
          key: ValueKey('range-${option.$1}'),
          label: option.$2,
          selected: _range == option.$1,
          small: small,
          onTap: () => setState(() {
            _range = option.$1;
            _selected = null;
          }),
        ),
    ];
    final modeSegments = <Widget>[
      for (final mode in TrendMode.values)
        _controlSegment(
          key: ValueKey('mode-${mode.name}'),
          label: mode == TrendMode.both ? '获取 / 支出' : '余额走势',
          selected: _mode == mode,
          small: small,
          onTap: () => setState(() {
            _mode = mode;
            _selected = null;
          }),
        ),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...rangeSegments,
        Container(
          width: 1,
          height: small ? 10 : 14,
          margin: EdgeInsets.symmetric(horizontal: small ? 2 : 3),
          color: AppColors.line,
        ),
        ...modeSegments,
      ],
    );
  }

  Widget _controlSegment({
    required Key key,
    required String label,
    required bool selected,
    required bool small,
    required VoidCallback onTap,
  }) => InkWell(
    key: key,
    borderRadius: BorderRadius.circular(7),
    onTap: onTap,
    child: Container(
      height: small ? 24 : 28,
      padding: EdgeInsets.symmetric(horizontal: small ? 4 : 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? AppColors.raised : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: selected ? AppColors.line : Colors.transparent,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: small ? 9.5 : 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: selected ? AppColors.text : AppColors.muted,
        ),
      ),
    ),
  );

  Widget _inlineMetric(
    String label,
    String value,
    Color color, {
    required bool compact,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
      const SizedBox(width: 5),
      Text(
        value,
        style: numberStyle.copyWith(
          fontSize: compact ? 14 : 15,
          letterSpacing: 0,
          color: color,
        ),
      ),
    ],
  );

  Widget _summary(
    List<TrendPoint> points,
    Color accent, {
    required bool compact,
  }) {
    final expense = points.fold<int>(
      0,
      (total, point) => total + point.expense,
    );
    final netChange = points.fold<int>(
      0,
      (total, point) => total + (point.value - point.expense),
    );
    final gain = netChange + expense;
    final muted = TextStyle(
      fontSize: 11,
      color: AppColors.muted.withValues(alpha: .8),
    );
    return Wrap(
      spacing: compact ? 8 : 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _inlineMetric(
          '获取',
          signedNumber(gain),
          gain < 0 ? AppColors.orange : accent,
          compact: compact,
        ),
        Text('−', style: muted),
        _inlineMetric(
          '支出',
          formatNumber(expense),
          AppColors.orange,
          compact: compact,
        ),
        Text('=', style: muted),
        _inlineMetric(
          '净变化',
          signedNumber(netChange),
          netChange < 0 ? AppColors.orange : accent,
          compact: compact,
        ),
        Text(_kind.unit, style: muted),
      ],
    );
  }

  Widget _kindChips() => Wrap(
    spacing: 7,
    runSpacing: 7,
    children: [
      for (final kind in ResourceKind.values)
        ChoiceChip(
          key: ValueKey('chart-${kind.name}'),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ResourceIcon(kind: kind, size: 16),
              const SizedBox(width: 4),
              Text(kind.shortLabel),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          selected: kind == _kind,
          showCheckmark: false,
          labelStyle: TextStyle(
            fontSize: 11,
            color: kind == _kind ? AppColors.resource(kind) : AppColors.muted,
          ),
          selectedColor: AppColors.resource(kind).withValues(alpha: .15),
          side: const BorderSide(color: AppColors.line),
          onSelected: (_) => setState(() {
            _kind = kind;
            _selected = null;
          }),
        ),
    ],
  );

  Widget _bubbleMetric(String label, String value, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 9.5, color: AppColors.muted),
      ),
      const SizedBox(width: 4),
      Text(
        value,
        style: numberStyle.copyWith(
          fontSize: 11.5,
          letterSpacing: 0,
          color: color,
        ),
      ),
    ],
  );

  Widget _selectionBubble(
    ChartGeometry geometry,
    TrendPoint selected,
    double chartWidth,
    Color accent,
  ) {
    final isBalance = _mode == TrendMode.balance;
    final breakdown = isBalance ? null : _breakdownLabel(selected);
    final bubbleWidth = math.min(chartWidth - 16, 210.0);
    final anchorX = isBalance
        ? geometry.x(selected.date)
        : geometry.gainRect(selected).center.dx;
    final left = (anchorX - bubbleWidth / 2)
        .clamp(4.0, math.max(4.0, chartWidth - bubbleWidth - 4))
        .toDouble();
    // Consecutive game days show the actual day; a real gap shows the days the
    // interval covers (the previous snapshot day itself is excluded).
    final coveredStart = selected.previousDate == null
        ? null
        : DateTime(
            selected.previousDate!.year,
            selected.previousDate!.month,
            selected.previousDate!.day + 1,
          );
    final dateLabel = coveredStart == null || selected.intervalDays <= 1
        ? shortDate(selected.date)
        : '${shortDate(coveredStart)} → ${shortDate(selected.date)} · ${selected.intervalDays} 天';
    return Positioned(
      left: left,
      // Anchor the bubble just above the plot, so bars stay fully readable.
      bottom: 195.0 + 8,
      child: IgnorePointer(
        child: Container(
          width: bubbleWidth,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.raised,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.line),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .35),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dateLabel,
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 10,
                runSpacing: 2,
                children: [
                  if (isBalance)
                    _bubbleMetric(
                      '余额',
                      '${formatNumber(selected.value)} ${_kind.unit}',
                      accent,
                    )
                  else ...[
                    _bubbleMetric(
                      '获取',
                      '${signedNumber(selected.value)} ${_kind.unit}',
                      selected.value < 0 ? AppColors.orange : accent,
                    ),
                    if (selected.expense > 0)
                      _bubbleMetric(
                        '支出',
                        '${formatNumber(selected.expense)} ${_kind.unit}',
                        AppColors.orange,
                      ),
                  ],
                ],
              ),
              if (breakdown != null) ...[
                const SizedBox(height: 3),
                Text(
                  '构成：$breakdown',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    height: 1.4,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String? _breakdownLabel(TrendPoint selected) {
    final previous = selected.previousDate;
    if (previous == null) return null;
    final items = [
      for (final expense in widget.ledger.expensesInInterval(
        previous,
        selected.date,
      ))
        if (_kind.valueOf(expense.inventory) > 0) expense,
    ];
    if (items.isEmpty) return null;
    final parts = [
      for (final expense in items.take(2))
        '${expense.title.trim().isEmpty ? '未填写事项' : expense.title.trim()}'
            '（${_expenseEquivalent(_kind, _kind.valueOf(expense.inventory))}）',
    ];
    final suffix = items.length > 2 ? ' 等 ${items.length} 笔' : '';
    return '${parts.join('、')}$suffix';
  }

  /// Rough pull equivalent for one recorded expense of [kind].
  String _expenseEquivalent(ResourceKind kind, int amount) {
    switch (kind) {
      case ResourceKind.permits:
        return '折合 $amount 抽角色';
      case ResourceKind.oroberyl:
        if (amount < ResourceInventory.oroberylPerPull) {
          return '不足 1 抽';
        }
        final pulls = amount ~/ ResourceInventory.oroberylPerPull;
        final rest = amount % ResourceInventory.oroberylPerPull;
        return rest == 0
            ? '折合 $pulls 抽角色'
            : '折合 $pulls 抽角色 + 余 ${formatNumber(rest)} 玉';
      case ResourceKind.originium:
        final oroberyl = amount * ResourceInventory.oroberylPerOriginium;
        final pulls =
            amount *
            ResourceInventory.oroberylPerOriginium /
            ResourceInventory.oroberylPerPull;
        return '折合约 ${formatNumber(oroberyl)} 玉'
            '（${formatNumber(pulls, decimals: pulls % 1 == 0 ? 0 : 1)} 抽角色）';
      case ResourceKind.quota:
        if (amount < ResourceInventory.arsenalQuotaPerTenPull ~/ 10) {
          return '不足 1 抽';
        }
        final tenPulls = amount ~/ ResourceInventory.arsenalQuotaPerTenPull;
        final rest = amount % ResourceInventory.arsenalQuotaPerTenPull;
        final pulls =
            amount ~/ (ResourceInventory.arsenalQuotaPerTenPull ~/ 10);
        return rest == 0
            ? '折合 $tenPulls 次十连（$pulls 抽）'
            : '折合 $pulls 抽 + 余 ${formatNumber(rest)} 配额';
    }
  }
}

class ChartGeometry {
  ChartGeometry(this.points, this.mode, this.size) {
    final gains = <double>[];
    final losses = <double>[];
    if (mode == TrendMode.both) {
      for (final point in points) {
        if (point.value > 0) gains.add(point.value.toDouble());
        if (point.expense > 0) losses.add(point.expense.toDouble());
      }
    } else {
      for (final point in points) {
        if (point.value > 0) {
          gains.add(point.value.toDouble());
        } else if (point.value < 0) {
          losses.add(point.value.abs().toDouble());
        }
      }
    }
    rawMax = gains.isEmpty ? 0 : gains.reduce(math.max);
    rawMin = losses.isEmpty ? 0 : -losses.reduce(math.max);
    final magnitudes = <double>[...gains, ...losses]..sort();
    final typical = magnitudes.isEmpty
        ? 0.0
        : magnitudes[magnitudes.length ~/ 2];
    final extreme =
        mode != TrendMode.balance &&
        gains.isNotEmpty &&
        losses.isNotEmpty &&
        magnitudes.length >= 3 &&
        magnitudes.last > math.max(typical * 4, 1);
    if (extreme) {
      // When gains and a few huge expenses share one axis, the small daily
      // changes become invisible. Use one symmetric, typical-magnitude scale
      // for both directions and clip everything far above it.
      final cap = math.max(typical * 2.5, 1.0);
      limitMax = cap;
      limitMin = -cap;
      maxCapped = rawMax > cap + .5;
      minCapped = -rawMin > cap + .5;
    } else {
      final gainCap = mode == TrendMode.balance ? null : _outlierCap(gains);
      final lossCap = mode == TrendMode.balance ? null : _outlierCap(losses);
      maxCapped = gainCap != null;
      minCapped = lossCap != null;
      limitMax = gainCap ?? rawMax;
      limitMin = -(lossCap ?? -rawMin);
    }
    minimum = limitMin;
    maximum = limitMax;
    if (minimum == maximum) maximum = minimum + 1;
    final margin = (maximum - minimum) * .12;
    if (minimum < 0) minimum -= margin;
    if (maximum > 0) maximum += margin;
    firstDate = mode != TrendMode.balance
        ? points.first.previousDate!
        : points.first.date;
    lastDate = points.last.date;
  }

  /// Caps a single side of the axis when one value dwarfs the rest, so the
  /// regular days stay readable. Returns the cap in data units.
  static double? _outlierCap(List<double> magnitudes) {
    if (magnitudes.length < 2) return null;
    final sorted = [...magnitudes]..sort();
    final maxValue = sorted.last;
    // With few samples (e.g. only two expenses) use the runner-up so a single
    // huge bar still gets clipped and the regular days stay readable.
    final reference = sorted.length >= 4
        ? sorted[(sorted.length * .9).ceil() - 1]
        : sorted[sorted.length - 2];
    if (maxValue <= 3 * math.max(reference, 1)) return null;
    return math.max(reference * 1.8, 1);
  }

  double clampValue(num value) => value.clamp(limitMin, limitMax).toDouble();

  final List<TrendPoint> points;
  final TrendMode mode;
  final Size size;
  late double minimum;
  late double maximum;
  bool maxCapped = false;
  bool minCapped = false;
  double limitMax = 0;
  double limitMin = 0;
  double rawMax = 0;
  double rawMin = 0;
  late final DateTime firstDate;
  late final DateTime lastDate;
  Rect get plot => Rect.fromLTRB(57, 12, size.width - 16, size.height - 28);
  double x(DateTime date) {
    final span = daysBetween(firstDate, lastDate);
    if (span == 0) return plot.center.dx;
    return plot.left + daysBetween(firstDate, date) / span * plot.width;
  }

  double y(num value) =>
      plot.bottom - (value - minimum) / (maximum - minimum) * plot.height;

  int indexAtX(double position) {
    if (mode != TrendMode.balance) {
      // Bars occupy date intervals. The next bar begins at this bar's end date.
      final index = points.indexWhere((point) => position < x(point.date));
      return index == -1 ? points.length - 1 : index;
    }
    var nearest = 0;
    var distance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final next = (x(points[i].date) - position).abs();
      if (next < distance) {
        nearest = i;
        distance = next;
      }
    }
    return nearest;
  }

  ({double left, double right}) _span(TrendPoint point) {
    final start = x(point.previousDate!);
    final end = x(point.date);
    final inset = math.min(4.0, (end - start) / 4);
    return (left: start + inset, right: end - inset);
  }

  Rect gainRect(TrendPoint point) {
    final span = _span(point);
    final width = math.max(2.0, span.right - span.left);
    final zero = y(0);
    final value = y(clampValue(point.value));
    final top = math.min(zero, value);
    // Negative gain would overlap the expense bar; keep it narrower and centered.
    final inset = point.value < 0 ? width * .3 : 0.0;
    return Rect.fromLTRB(
      span.left + inset,
      top,
      math.max(span.left + inset + 2, span.right - inset),
      math.max(top + 2, math.max(zero, value)),
    );
  }

  Rect expenseRect(TrendPoint point) {
    final span = _span(point);
    final zero = y(0);
    final value = y(clampValue(-point.expense.toDouble()));
    final top = math.min(zero, value);
    return Rect.fromLTRB(
      span.left,
      top,
      math.max(span.left + 2, span.right),
      math.max(top + 2, math.max(zero, value)),
    );
  }

  Rect barRect(TrendPoint point) {
    if (mode == TrendMode.both) {
      final span = _span(point);
      final zero = y(0);
      final gain = point.value > 0 ? y(clampValue(point.value)) : zero;
      final expense = point.expense > 0
          ? y(clampValue(-point.expense.toDouble()))
          : zero;
      final top = math.min(zero, math.min(gain, expense));
      final bottom = math.max(zero, math.max(gain, expense));
      return Rect.fromLTRB(
        span.left,
        top,
        span.right,
        math.max(top + 2, bottom),
      );
    }
    final start = x(point.previousDate!);
    final end = x(point.date);
    final inset = math.min(4.0, (end - start) / 4);
    final zero = y(0);
    final value = y(clampValue(point.value));
    final top = math.min(zero, value);
    return Rect.fromLTRB(
      start + inset,
      top,
      end - inset,
      math.max(top + 2, math.max(zero, value)),
    );
  }
}

class ResourceChartPainter extends CustomPainter {
  ResourceChartPainter({
    required this.geometry,
    required this.accent,
    required this.selectedIndex,
  });
  final ChartGeometry geometry;
  final Color accent;
  final int selectedIndex;

  void label(
    Canvas canvas,
    String text,
    Offset position, {
    bool centered = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontFamily: 'Segoe UI',
          fontSize: 10,
          color: AppColors.muted,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      position - Offset(centered ? painter.width / 2 : painter.width, 0),
    );
  }

  String compact(num value) =>
      formatNumber(value, decimals: value.abs() >= 10000 ? 2 : 0);

  void dashed(Canvas canvas, Offset start, Offset end, Paint paint) {
    final vector = end - start;
    final length = vector.distance;
    if (length == 0) return;
    for (double distance = 0; distance < length; distance += 9) {
      canvas.drawLine(
        start + vector * (distance / length),
        start + vector * (math.min(distance + 4, length) / length),
        paint,
      );
    }
  }

  double cappedMarker(
    Canvas canvas, {
    required double centerX,
    required double edgeY,
    required num rawValue,
    required Color color,
    required bool up,
    required bool showLabel,
    required double lastLabelRight,
  }) {
    final g = geometry;
    final path = Path();
    if (up) {
      path
        ..moveTo(centerX, edgeY - 7)
        ..lineTo(centerX - 4, edgeY - 1)
        ..lineTo(centerX + 4, edgeY - 1)
        ..close();
    } else {
      path
        ..moveTo(centerX, edgeY + 7)
        ..lineTo(centerX - 4, edgeY + 1)
        ..lineTo(centerX + 4, edgeY + 1)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = color);
    if (!showLabel) return lastLabelRight;
    final painter = TextPainter(
      text: TextSpan(
        text: compact(rawValue),
        style: const TextStyle(
          fontFamily: 'Segoe UI',
          fontSize: 9,
          color: AppColors.muted,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = (centerX - painter.width / 2).clamp(
      g.plot.left,
      g.plot.right - painter.width,
    );
    // Skip labels that would collide with the previous one; the triangle and
    // the selected detail card still carry the value.
    if (lastLabelRight >= 0 && x < lastLabelRight + 4) {
      return lastLabelRight;
    }
    final y = up
        ? math.max(g.plot.top - 6, edgeY - 19)
        : math.min(g.plot.bottom - 18, edgeY - 16);
    painter.paint(canvas, Offset(x, y));
    return x + painter.width;
  }

  RRect barShape(Rect rect, {required bool up}) => up
      ? RRect.fromRectAndCorners(
          rect,
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        )
      : RRect.fromRectAndCorners(
          rect,
          bottomLeft: const Radius.circular(3),
          bottomRight: const Radius.circular(3),
        );
  void drawCappedBar(
    Canvas canvas,
    Rect rect,
    Color color, {
    required bool up,
    required bool selected,
  }) {
    final alpha = selected ? .95 : .55;
    final base = color.withValues(alpha: alpha);
    final dark = Color.lerp(color, Colors.black, .6)!.withValues(alpha: alpha);
    // One single gradient pass over the whole bar: the body stays the normal
    // colour, then the head fades smoothly toward a darker end. Drawing body
    // and head separately caused a visible hard edge.
    final headFraction = math.min(.65, 90.0 / math.max(rect.height, 1));
    final shader = LinearGradient(
      begin: up ? Alignment.bottomCenter : Alignment.topCenter,
      end: up ? Alignment.topCenter : Alignment.bottomCenter,
      colors: [base, base, dark],
      stops: [0, 1 - headFraction, 1],
    ).createShader(rect);
    canvas.drawRRect(barShape(rect, up: up), Paint()..shader = shader);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final grid = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final value = g.minimum + (g.maximum - g.minimum) * i / 3;
      final y = g.y(value);
      dashed(canvas, Offset(g.plot.left, y), Offset(g.plot.right, y), grid);
      label(canvas, compact(value), Offset(g.plot.left - 9, y - 6));
    }
    canvas.drawLine(
      Offset(g.plot.left, g.y(0)),
      Offset(g.plot.right, g.y(0)),
      grid,
    );

    final selected = g.points[selectedIndex];
    final guideX = g.mode != TrendMode.balance
        ? g.barRect(selected).center.dx
        : g.x(selected.date);
    dashed(
      canvas,
      Offset(guideX, g.plot.top),
      Offset(guideX, g.plot.bottom),
      Paint()..color = AppColors.muted.withValues(alpha: .35),
    );

    var lastLabelRight = -1.0;
    final narrowChart = size.width < 520;

    if (g.mode == TrendMode.both) {
      for (var i = 0; i < g.points.length; i++) {
        final isSelected = i == selectedIndex;
        // lastLabelRight tracks collision across gain/expense markers.
        final point = g.points[i];
        final gainColor = point.value < 0 ? AppColors.orange : accent;
        final gainCapped =
            (g.maxCapped && point.value > g.limitMax) ||
            (g.minCapped && point.value < g.limitMin);
        final expenseCapped =
            point.expense > 0 && g.minCapped && point.expense > -g.limitMin;
        if (point.expense > 0) {
          final rect = g.expenseRect(point);
          if (expenseCapped) {
            drawCappedBar(
              canvas,
              rect,
              AppColors.orange,
              up: false,
              selected: isSelected,
            );
          } else {
            canvas.drawRRect(
              barShape(rect, up: false),
              Paint()
                ..color = AppColors.orange.withValues(
                  alpha: isSelected ? .95 : .55,
                ),
            );
          }
        }
        if (point.value != 0) {
          final rect = g.gainRect(point);
          if (gainCapped) {
            drawCappedBar(
              canvas,
              rect,
              gainColor,
              up: point.value >= 0,
              selected: isSelected,
            );
          } else {
            canvas.drawRRect(
              barShape(rect, up: point.value >= 0),
              Paint()
                ..color = gainColor.withValues(alpha: isSelected ? .95 : .55),
            );
          }
        }
        if (!narrowChart) {
          final gainRect = g.gainRect(point);
          if (g.maxCapped && point.value > g.limitMax) {
            lastLabelRight = cappedMarker(
              canvas,
              centerX: gainRect.center.dx,
              edgeY: gainRect.top,
              rawValue: point.value,
              color: gainColor,
              up: true,
              showLabel: true,
              lastLabelRight: lastLabelRight,
            );
          } else if (g.minCapped && point.value < g.limitMin) {
            lastLabelRight = cappedMarker(
              canvas,
              centerX: gainRect.center.dx,
              edgeY: gainRect.bottom,
              rawValue: point.value,
              color: gainColor,
              up: false,
              showLabel: true,
              lastLabelRight: lastLabelRight,
            );
          }
          if (expenseCapped) {
            final expenseRect = g.expenseRect(point);
            lastLabelRight = cappedMarker(
              canvas,
              centerX: expenseRect.center.dx,
              edgeY: expenseRect.bottom,
              rawValue: -point.expense.toDouble(),
              color: AppColors.orange,
              up: false,
              showLabel: true,
              lastLabelRight: lastLabelRight,
            );
          }
        }
      }
    } else {
      if (g.points.length > 1) {
        final area = Path()..moveTo(g.x(g.points.first.date), g.y(0));
        for (final point in g.points) {
          area.lineTo(g.x(point.date), g.y(point.value));
        }
        area
          ..lineTo(g.x(g.points.last.date), g.y(0))
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                accent.withValues(alpha: .17),
                accent.withValues(alpha: .01),
              ],
            ).createShader(g.plot),
        );
        for (var i = 1; i < g.points.length; i++) {
          final a = g.points[i - 1];
          final b = g.points[i];
          final paint = Paint()
            ..color = accent
            ..strokeWidth = 2;
          final start = Offset(g.x(a.date), g.y(a.value));
          final end = Offset(g.x(b.date), g.y(b.value));
          if (daysBetween(a.date, b.date) > 1) {
            dashed(canvas, start, end, paint);
          } else {
            canvas.drawLine(start, end, paint);
          }
        }
      }
      for (var i = 0; i < g.points.length; i++) {
        final point = g.points[i];
        final center = Offset(g.x(point.date), g.y(point.value));
        if (i == selectedIndex) {
          canvas.drawCircle(
            center,
            8,
            Paint()..color = accent.withValues(alpha: .16),
          );
        }
        canvas.drawCircle(
          center,
          i == selectedIndex ? 4 : 3,
          Paint()..color = accent,
        );
      }
    }

    final labelCount = math.min(5, math.max(2, (g.plot.width / 100).floor()));
    final days = daysBetween(g.firstDate, g.lastDate);
    final shown = <String>{};
    for (var i = 0; i < labelCount; i++) {
      final date = g.firstDate.add(
        Duration(days: (days * i / (labelCount - 1)).round()),
      );
      if (shown.add(dateKey(date))) {
        label(
          canvas,
          shortDate(date),
          Offset(g.x(date), g.plot.bottom + 10),
          centered: true,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant ResourceChartPainter oldDelegate) => true;
}
