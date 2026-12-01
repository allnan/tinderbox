import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../resource_calculator.dart';
import '../resource_history.dart';
import 'app_theme.dart';

/// Dedicated page for recording concentrated consumptions.
///
/// Income stays snapshot-only; expenses are itemized on their own page because
/// they are few and large, and because they drive the "actual gain" chart.
class ExpensePage extends StatefulWidget {
  const ExpensePage({
    super.key,
    required this.ledger,
    required this.today,
    required this.enabled,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.compact,
    this.onBack,
  });

  final ResourceLedger ledger;
  final DateTime today;
  final bool enabled;
  final VoidCallback onAdd;
  final ValueChanged<ResourceExpense> onEdit;
  final ValueChanged<ResourceExpense> onDelete;
  final bool compact;

  /// Shown on narrow layouts that have no navigation rail.
  final VoidCallback? onBack;

  @override
  State<ExpensePage> createState() => _ExpensePageState();
}

class _ExpensePageState extends State<ExpensePage> {
  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  int _range = 30;
  ResourceKind _kind = ResourceKind.oroberyl;
  DateTime? _selectedDate;
  final _listScroll = ScrollController();

  @override
  void dispose() {
    _listScroll.dispose();
    super.dispose();
  }

  DateTime get _today => calendarDate(widget.today);

  DateTime? get _rangeStart =>
      _range == 0 ? null : _today.subtract(Duration(days: _range - 1));

  String get _rangeLabel => _range == 0 ? '全部' : '近 $_range 天';

  List<ResourceExpense> get _inRange => [
    for (final expense in widget.ledger.activeExpenses)
      if (!expense.date.isAfter(_today) &&
          (_rangeStart == null || !expense.date.isBefore(_rangeStart!)))
        expense,
  ];

  Map<String, List<ResourceExpense>> get _byDay {
    final map = <String, List<ResourceExpense>>{};
    for (final expense in widget.ledger.activeExpenses) {
      (map[dateKey(expense.date)] ??= []).add(expense);
    }
    return map;
  }

  int _rangeTotal(ResourceKind kind) => _inRange.fold(
    0,
    (total, expense) => total + kind.valueOf(expense.inventory),
  );

  int _rangeCount(ResourceKind kind) =>
      _inRange.where((expense) => kind.valueOf(expense.inventory) > 0).length;

  DateTime get _gridStart {
    final monday = _today.subtract(Duration(days: _today.weekday - 1));
    return monday.subtract(const Duration(days: 28));
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = _latestDayWithExpenses();
  }

  DateTime _latestDayWithExpenses() {
    DateTime? latest;
    for (final expense in widget.ledger.activeExpenses) {
      if (expense.date.isAfter(_today)) continue;
      if (latest == null || expense.date.isAfter(latest)) {
        latest = expense.date;
      }
    }
    return latest ?? _today;
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final byDay = _byDay;
    final gridDays = [
      for (var index = 0; index < 35; index++)
        _gridStart.add(Duration(days: index)),
    ];
    final dayValues = {
      for (final date in gridDays)
        dateKey(date): (byDay[dateKey(date)] ?? const <ResourceExpense>[]).fold(
          0,
          (total, expense) => total + _kind.valueOf(expense.inventory),
        ),
    };
    final maxValue = dayValues.values.fold(0, math.max);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 980;
        final bodyHeight = math.max(
          560.0,
          MediaQuery.sizeOf(context).height - 340,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(compact),
            SizedBox(height: compact ? 12 : 22),
            _summary(compact),
            SizedBox(height: compact ? 12 : 18),
            _rangeBar(),
            SizedBox(height: compact ? 10 : 16),
            if (wide)
              SizedBox(
                height: bodyHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 7,
                      child: _listPanel(compact, fillHeight: true),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      flex: 5,
                      child: _calendarPanel(
                        byDay: byDay,
                        days: gridDays,
                        values: dayValues,
                        maxValue: maxValue,
                        compact: compact,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              _calendarPanel(
                byDay: byDay,
                days: gridDays,
                values: dayValues,
                maxValue: maxValue,
                compact: compact,
              ),
              SizedBox(height: compact ? 12 : 16),
              _listPanel(compact),
            ],
          ],
        );
      },
    );
  }

  Widget _header(bool compact) {
    final add = FilledButton.icon(
      key: const ValueKey('add-expense'),
      onPressed: widget.enabled ? widget.onAdd : null,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textStyle: const TextStyle(
          fontFamily: 'Microsoft YaHei UI',
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: const Text('记录支出'),
    );
    if (compact) {
      return Row(
        children: [
          if (widget.onBack != null)
            IconButton(
              key: const ValueKey('back-overview'),
              tooltip: '返回总览',
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          const Expanded(
            child: Text(
              '资源支出',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
          ),
          add,
        ],
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'TALOS-II  /  EXPENSE LEDGER',
              style: TextStyle(
                fontFamily: 'Segoe UI',
                fontSize: 10,
                letterSpacing: 2,
                color: AppColors.orange,
              ),
            ),
            const SizedBox(height: 7),
            Text('资源支出', style: Theme.of(context).textTheme.headlineLarge),
          ],
        ),
        add,
      ],
    );
  }

  Widget _summary(bool compact) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 900 ? 4 : 2;
      final gap = compact ? 8.0 : 12.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final kind in ResourceKind.values)
            SizedBox(
              width: width,
              child: _statCard(kind, compact: compact),
            ),
        ],
      );
    },
  );

  Widget _statCard(ResourceKind kind, {required bool compact}) {
    final value = _rangeTotal(kind);
    final count = _rangeCount(kind);
    final accent = AppColors.resource(kind);
    return SurfacePanel(
      padding: EdgeInsets.all(compact ? 11 : 15),
      borderColor: value > 0 ? accent.withValues(alpha: .28) : AppColors.line,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ResourceIcon(kind: kind, size: compact ? 16 : 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  kind.shortLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  formatNumber(value, decimals: 0),
                  key: ValueKey('expense-total-${kind.name}'),
                  style: numberStyle.copyWith(
                    fontSize: compact ? 21 : 26,
                    letterSpacing: -.5,
                    color: value > 0 ? accent : AppColors.muted,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  kind.unit,
                  style: const TextStyle(fontSize: 10, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$_rangeLabel · $count 笔',
            style: const TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _rangeBar() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 10,
    runSpacing: 8,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.date_range_outlined,
            size: 16,
            color: AppColors.muted,
          ),
          const SizedBox(width: 6),
          Text(
            '统计范围 · 共 ${_inRange.length} 笔',
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
      SegmentedButton<int>(
        key: const ValueKey('expense-range'),
        segments: const [
          ButtonSegment(value: 7, label: Text('7 天')),
          ButtonSegment(value: 30, label: Text('30 天')),
          ButtonSegment(value: 0, label: Text('全部')),
        ],
        selected: {_range},
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          textStyle: WidgetStatePropertyAll(
            TextStyle(fontFamily: 'Microsoft YaHei UI', fontSize: 11),
          ),
        ),
        onSelectionChanged: (values) => setState(() => _range = values.first),
      ),
    ],
  );

  Widget _listPanel(bool compact, {bool fillHeight = false}) {
    final entries = _inRange.reversed.toList();
    final anyExpenses = widget.ledger.activeExpenses.isNotEmpty;
    final header = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 6,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.receipt_long_rounded,
              size: 20,
              color: AppColors.orange,
            ),
            const SizedBox(width: 10),
            Text(
              '支出明细',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontSize: compact ? 16 : null),
            ),
            const SizedBox(width: 8),
            StatusTag('${entries.length} 笔', color: AppColors.orange),
          ],
        ),
        Text(
          '$_rangeLabel · 按游戏日倒序',
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
      ],
    );
    final cards = <Widget>[
      for (final expense in entries) _expenseCard(expense),
    ];
    return SurfacePanel(
      padding: EdgeInsets.all(compact ? 14 : 18),
      child: fillHeight
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 10),
                Expanded(
                  child: entries.isEmpty
                      ? SingleChildScrollView(child: _emptyState(anyExpenses))
                      : Scrollbar(
                          controller: _listScroll,
                          thumbVisibility: entries.length > 4,
                          child: ListView(
                            controller: _listScroll,
                            padding: const EdgeInsets.only(right: 8),
                            children: cards,
                          ),
                        ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 8),
                if (entries.isEmpty) _emptyState(anyExpenses) else ...cards,
              ],
            ),
    );
  }

  Widget _emptyState(bool hasAnyExpenses) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 6),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: const BoxDecoration(
            color: AppColors.background,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.receipt_long_outlined,
            color: AppColors.muted,
            size: 26,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          hasAnyExpenses
              ? '所选范围内暂无支出记录，可切换“全部”查看。'
              : '还没有支出记录。抽卡或兑换后点「记录支出」，之后也能补记到过去的游戏日。',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    ),
  );

  String _heading(ResourceExpense expense) {
    final title = expense.title.trim();
    if (title.isNotEmpty) return title;
    final description = expense.description.trim();
    return description.isNotEmpty ? description : '未填写事项';
  }

  String _weekdayLabel(DateTime date) => '星期${_weekdays[date.weekday - 1]}';

  Widget _expenseCard(ResourceExpense expense) {
    final description = expense.description.trim();
    final hasDescription =
        expense.title.trim().isNotEmpty && description.isNotEmpty;
    final dateBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          displayDate(expense.date),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.orange,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _weekdayLabel(expense.date),
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
        if (expense.isBackfill) ...[const SizedBox(height: 6), _tag('补记')],
      ],
    );
    final dateLine = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.calendar_today_outlined,
          size: 13,
          color: AppColors.orange,
        ),
        const SizedBox(width: 5),
        Text(
          displayDate(expense.date),
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.orange,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          _weekdayLabel(expense.date),
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                _heading(expense),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
            _actions(expense),
          ],
        ),
        if (hasDescription) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _quotedDescription(description),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 4, children: _amountChips(expense)),
      ],
    );
    return Container(
      key: ValueKey('expense-${expense.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.raised.withValues(alpha: .38),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line.withValues(alpha: .55)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 460) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: dateLine),
                    if (expense.isBackfill) ...[
                      const SizedBox(width: 6),
                      _tag('补记'),
                    ],
                    _actions(expense),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  _heading(expense),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                if (hasDescription) ...[
                  const SizedBox(height: 5),
                  _quotedDescription(description),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: _amountChips(expense),
                ),
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 96,
                  padding: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(
                        color: AppColors.line.withValues(alpha: .5),
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: dateBlock,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: content),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _amountChips(ResourceExpense expense) => [
    for (final kind in ResourceKind.values)
      if (kind.valueOf(expense.inventory) > 0)
        _amountChip(kind, kind.valueOf(expense.inventory)),
  ];

  /// Renders the description as a quote block with a unified left bar.
  /// The text itself is stored and shown verbatim, including punctuation.
  Widget _quotedDescription(String text) => Container(
    padding: const EdgeInsets.only(left: 9),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: AppColors.orange.withValues(alpha: .45),
          width: 2,
        ),
      ),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        height: 1.6,
        color: AppColors.muted,
      ),
    ),
  );

  Widget _actions(ResourceExpense expense) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _actionButton(
        key: ValueKey('edit-expense-${expense.id}'),
        tooltip: '编辑支出',
        icon: Icons.edit_outlined,
        onPressed: widget.enabled ? () => widget.onEdit(expense) : null,
      ),
      _actionButton(
        key: ValueKey('delete-expense-${expense.id}'),
        tooltip: '删除支出',
        icon: Icons.delete_outline_rounded,
        onPressed: widget.enabled ? () => widget.onDelete(expense) : null,
      ),
    ],
  );

  Widget _actionButton({
    required Key key,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) => Tooltip(
    message: tooltip,
    child: InkWell(
      key: key,
      onTap: onPressed,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Icon(icon, size: 15, color: AppColors.muted),
      ),
    ),
  );

  Widget _amountChip(ResourceKind kind, int value) {
    final color = AppColors.resource(kind);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: .16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ResourceIcon(kind: kind, size: 14),
          const SizedBox(width: 4),
          Text(
            formatNumber(value, decimals: 0),
            style: numberStyle.copyWith(
              fontSize: 12.5,
              letterSpacing: 0,
              color: color,
            ),
          ),
          const SizedBox(width: 2),
          Text(
            kind.unit,
            style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _tag(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: AppColors.orange.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: AppColors.orange.withValues(alpha: .25)),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 9, color: AppColors.orange),
    ),
  );

  Widget _calendarPanel({
    required Map<String, List<ResourceExpense>> byDay,
    required List<DateTime> days,
    required Map<String, int> values,
    required int maxValue,
    required bool compact,
  }) {
    final selected = _selectedDate ?? _today;
    final selectedExpenses = byDay[dateKey(selected)] ?? const [];
    return SurfacePanel(
      padding: EdgeInsets.all(compact ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_month_rounded,
                    size: 20,
                    color: AppColors.orange,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '支出日历',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: compact ? 16 : null,
                    ),
                  ),
                ],
              ),
              const Text(
                '最近 5 周',
                style: TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '按${_kind.shortLabel}每日消耗着色，点选日期查看当天记录。',
            style: const TextStyle(fontSize: 10, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final kind in ResourceKind.values)
                ChoiceChip(
                  key: ValueKey('expense-kind-${kind.name}'),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ResourceIcon(kind: kind, size: 14),
                      const SizedBox(width: 3),
                      Text(kind.shortLabel),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                  selected: kind == _kind,
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    fontSize: 10,
                    color: kind == _kind
                        ? AppColors.resource(kind)
                        : AppColors.muted,
                  ),
                  selectedColor: AppColors.resource(
                    kind,
                  ).withValues(alpha: .15),
                  side: const BorderSide(color: AppColors.line),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final label in _weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 9,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var row = 0; row < 5; row++)
            Row(
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(
                    child: _dayCell(
                      days[row * 7 + column],
                      values[dateKey(days[row * 7 + column])] ?? 0,
                      maxValue,
                      compact: compact,
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                '少',
                style: TextStyle(fontSize: 9, color: AppColors.muted),
              ),
              const SizedBox(width: 5),
              for (final alpha in const [.16, .3, .46, .64])
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(
                    color: AppColors.orange.withValues(alpha: alpha),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              const SizedBox(width: 2),
              const Text(
                '多',
                style: TextStyle(fontSize: 9, color: AppColors.muted),
              ),
              const Spacer(),
              Text(
                '全部记录共 ${widget.ledger.activeExpenses.length} 笔',
                style: const TextStyle(fontSize: 9, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _dayDetail(selected, selectedExpenses),
        ],
      ),
    );
  }

  Widget _dayCell(
    DateTime date,
    int value,
    int maxValue, {
    required bool compact,
  }) {
    final future = date.isAfter(_today);
    final selected = dateKey(_selectedDate ?? _today) == dateKey(date);
    final intensity = maxValue == 0 ? 0.0 : value / maxValue;
    final background = value == 0 || future
        ? Colors.transparent
        : AppColors.orange.withValues(alpha: .14 + .52 * intensity);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: !future,
        label:
            '${displayDate(date)} ${_kind.shortLabel}支出 ${formatNumber(value, decimals: 0)} ${_kind.unit}',
        child: InkWell(
          key: ValueKey('calendar-day-${dateKey(date)}'),
          onTap: future ? null : () => setState(() => _selectedDate = date),
          borderRadius: BorderRadius.circular(7),
          child: Container(
            height: compact ? 28 : 30,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: selected
                    ? AppColors.orange.withValues(alpha: .85)
                    : Colors.transparent,
                width: 1.2,
              ),
            ),
            child: Center(
              child: Text(
                '${date.day}',
                style: TextStyle(
                  fontFamily: 'Segoe UI',
                  fontSize: 10,
                  color: future
                      ? AppColors.muted.withValues(alpha: .35)
                      : value > 0
                      ? AppColors.orange
                      : AppColors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayDetail(DateTime date, List<ResourceExpense> expenses) {
    final totals = <ResourceKind, int>{
      for (final kind in ResourceKind.values)
        kind: expenses.fold(0, (total, expense) {
          return total + kind.valueOf(expense.inventory);
        }),
    };
    return Container(
      key: const ValueKey('expense-day-detail'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                displayDate(date),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                expenses.isEmpty ? '无支出' : '共 ${expenses.length} 笔',
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 5),
          if (expenses.isEmpty)
            const Text(
              '该日没有支出记录',
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 5,
              children: [
                for (final kind in ResourceKind.values)
                  if (totals[kind]! > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ResourceIcon(kind: kind, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          '${formatNumber(totals[kind]!, decimals: 0)} ${kind.unit}',
                          style: numberStyle.copyWith(
                            fontSize: 11,
                            letterSpacing: 0,
                            color: AppColors.resource(kind),
                          ),
                        ),
                      ],
                    ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Creates or edits one expense. Returns the saved record through the dialog.
class ExpenseEditorDialog extends StatefulWidget {
  const ExpenseEditorDialog({
    super.key,
    required this.ledger,
    required this.now,
    this.initial,
  });

  final ResourceLedger ledger;
  final DateTime Function() now;
  final ResourceExpense? initial;

  @override
  State<ExpenseEditorDialog> createState() => _ExpenseEditorDialogState();
}

class _ExpenseEditorDialogState extends State<ExpenseEditorDialog> {
  late final Map<ResourceKind, TextEditingController> _controllers = {
    for (final kind in ResourceKind.values)
      kind: TextEditingController(
        text: kind
            .valueOf(widget.initial?.inventory ?? const ResourceInventory())
            .toString(),
      ),
  };
  late final TextEditingController _title = TextEditingController(
    text: widget.initial?.title ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.initial?.description ?? '',
  );
  late DateTime _date = widget.initial?.date ?? gameDay(widget.now());

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  bool get _parsed => _controllers.values.every(
    (controller) => ResourceInventory.parseAmount(controller.text) != null,
  );

  ResourceInventory get _inventory => ResourceInventory(
    charteredPermits:
        ResourceInventory.parseAmount(
          _controllers[ResourceKind.permits]!.text,
        ) ??
        0,
    protoOriginium:
        ResourceInventory.parseAmount(
          _controllers[ResourceKind.originium]!.text,
        ) ??
        0,
    oroberyl:
        ResourceInventory.parseAmount(
          _controllers[ResourceKind.oroberyl]!.text,
        ) ??
        0,
    arsenalQuota:
        ResourceInventory.parseAmount(_controllers[ResourceKind.quota]!.text) ??
        0,
  );

  bool get _valid =>
      _parsed &&
      _inventory != const ResourceInventory() &&
      _title.text.trim().isNotEmpty;

  String get _errorText {
    if (_title.text.trim().isEmpty) return '请填写事项，例如「抽小刻」';
    if (!_parsed) return '请输入 0～999999999 的整数';
    if (_inventory == const ResourceInventory()) return '请至少填写一项支出数量';
    return '';
  }

  Future<void> _pickDate() async {
    final today = gameDay(widget.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(2026, 1, 1),
      lastDate: today,
      helpText: '选择支出所属游戏日',
      fieldLabelText: '游戏日',
    );
    if (picked != null && mounted) {
      setState(() => _date = calendarDate(picked));
    }
  }

  void _submit() {
    if (!_valid) return;
    final now = widget.now();
    final initial = widget.initial;
    Navigator.pop(
      context,
      ResourceExpense(
        id: initial?.id ?? widget.ledger.nextExpenseId(now),
        date: _date,
        recordedAt: initial?.recordedAt ?? now,
        savedAt: now,
        inventory: _inventory,
        title: _title.text.trim(),
        description: _description.text.trim(),
      ),
    );
  }

  Widget _amountField(ResourceKind kind) => TextField(
    key: ValueKey('expense-amount-${kind.name}'),
    controller: _controllers[kind],
    keyboardType: TextInputType.number,
    maxLength: 18,
    onChanged: (_) => setState(() {}),
    style: numberStyle.copyWith(fontSize: 18, letterSpacing: 0),
    decoration: InputDecoration(
      labelText: kind.label,
      counterText: '',
      isDense: true,
      suffixText: kind.unit,
      suffixStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
    ),
  );

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('expense-dialog'),
    insetPadding: const EdgeInsets.all(20),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.initial == null ? '记录资源支出' : '编辑资源支出',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              '事项与描述分开填写：先写这次做了什么，再写具体消耗与兑换，最后录资源数量。',
              style: TextStyle(
                fontSize: 11,
                height: 1.6,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('expense-title'),
                      controller: _title,
                      maxLength: 40,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: '事项',
                        hintText: '例如：抽小刻',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('expense-description'),
                      controller: _description,
                      maxLength: 200,
                      maxLines: 3,
                      minLines: 2,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 13, height: 1.5),
                      decoration: const InputDecoration(
                        labelText: '描述（可选）',
                        hintText: '例如：20 发角色 + 10 发武库，兑换了 11 张特许凭证',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('expense-date'),
                        onPressed: _pickDate,
                        icon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                        ),
                        label: Text('${displayDate(_date)} 游戏日'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '每天 04:00 切换游戏日；凌晨补记请选前一个游戏日。',
                      style: TextStyle(fontSize: 10, color: AppColors.muted),
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = (constraints.maxWidth - 10) / 2;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final kind in ResourceKind.values)
                              SizedBox(width: width, child: _amountField(kind)),
                          ],
                        );
                      },
                    ),
                    if (_errorText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorText,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.orange,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('save-expense'),
                  onPressed: _valid ? _submit : null,
                  child: Text(widget.initial == null ? '保存支出' : '保存修改'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
