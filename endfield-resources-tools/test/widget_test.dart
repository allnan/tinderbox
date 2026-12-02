import 'dart:ui' show PointerDeviceKind;

import 'package:endfield_resources_tools/main.dart';
import 'package:endfield_resources_tools/resource_calculator.dart';
import 'package:endfield_resources_tools/resource_history.dart';
import 'package:endfield_resources_tools/resource_store.dart';
import 'package:endfield_resources_tools/ui/app_theme.dart';
import 'package:endfield_resources_tools/ui/trend_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 10, 30, 21);

Future<void> launch(
  WidgetTester tester,
  ResourceStore store, {
  Size size = const Size(1360, 1100),
  DateTime Function()? now,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    EndfieldResourceApp(store: store, now: now ?? () => today),
  );
  await tester.pumpAndSettle();
}

String total(WidgetTester tester, String name) => tester
    .widget<Text>(find.byKey(ValueKey('$name-total')))
    .textSpan!
    .toPlainText();

Future<void> enter(WidgetTester tester, ResourceKind kind, String value) async {
  await tester.enterText(find.byKey(ValueKey('amount-${kind.name}')), value);
  await tester.pump();
}

Future<void> save(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('save-record'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> openExpenses(WidgetTester tester) async {
  final rail = find.byKey(const ValueKey('nav-expenses'));
  if (rail.evaluate().isNotEmpty) {
    await tester.tap(rail);
  } else {
    final open = find.byKey(const ValueKey('open-expenses'));
    await tester.ensureVisible(open);
    await tester.tap(open);
  }
  await tester.pumpAndSettle();
}

Future<void> openOverview(WidgetTester tester) async {
  final rail = find.byKey(const ValueKey('nav-overview'));
  if (rail.evaluate().isNotEmpty) {
    await tester.tap(rail);
  } else {
    final back = find.byKey(const ValueKey('back-overview'));
    await tester.ensureVisible(back);
    await tester.tap(back);
  }
  await tester.pumpAndSettle();
}

ResourceRecord record(int day, int amount, {int hour = 20}) => ResourceRecord(
  date: DateTime(2026, 10, day),
  savedAt: DateTime(2026, 10, day, hour),
  inventory: ResourceInventory(oroberyl: amount),
);

ResourceExpense expense(
  int day,
  int amount, {
  String? id,
  String title = '',
  String description = '',
}) => ResourceExpense(
  id: id,
  date: DateTime(2026, 10, day),
  recordedAt: DateTime(2026, 10, day, 20),
  inventory: ResourceInventory(oroberyl: amount),
  title: title,
  description: description,
);

class FailingStore extends MemoryResourceStore {
  @override
  Future<void> save(ResourceLedger ledger) async => throw StateError('测试写入失败');
}

void main() {
  testWidgets('character and arsenal well estimates use their own rates', (
    tester,
  ) async {
    await launch(tester, MemoryResourceStore());
    await enter(tester, ResourceKind.permits, '11');
    await enter(tester, ResourceKind.originium, '692');
    await enter(tester, ResourceKind.oroberyl, '123160');
    await enter(tester, ResourceKind.quota, '43260');

    for (final (title, label) in [
      ('CHARACTER', '约 3.01 井'),
      ('ARSENAL', '约 2.73 井'),
    ]) {
      final badge = find.ancestor(
        of: find.text(label),
        matching: find.byType(StatusTag),
      );
      expect(
        tester.getRect(badge).right,
        closeTo(tester.getRect(find.text(title)).right, .01),
      );
    }
    expect(find.text('可用 21 次十连'), findsNothing);
    expect(total(tester, 'character'), '361.12');
    expect(total(tester, 'weapon'), '218.48');
  });

  testWidgets('bar selection keeps the selected range daily average', (
    tester,
  ) async {
    final ledger = ResourceLedger([
      record(15, 4000),
      record(25, 5000),
      record(26, 5800),
      record(27, 6500),
      record(30, 7450),
    ]);
    await launch(tester, MemoryResourceStore(ledger));
    final sevenDays = find.text('7 天');
    await tester.ensureVisible(sevenDays);
    await tester.tap(sevenDays);
    await tester.pumpAndSettle();
    final chart = find.byKey(const ValueKey('resource-trend-chart'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();

    final geometry =
        (tester.widget<CustomPaint>(chart).painter as ResourceChartPainter)
            .geometry;
    final origin = tester.getTopLeft(chart);
    final lastBar = geometry.barRect(geometry.points.last);
    final firstBar = geometry.barRect(geometry.points.first);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);

    await mouse.moveTo(origin + firstBar.center);
    await tester.pump();
    expect(find.text('+800 玉'), findsOneWidget);
    // Consecutive game days show only the day, not a one-day range.
    expect(find.text('10/26'), findsOneWidget);
    expect(find.textContaining('· 1 天'), findsNothing);

    await mouse.moveTo(
      origin + Offset(lastBar.left + lastBar.width / 4, lastBar.center.dy),
    );
    await tester.pump();
    expect(find.text('+950 玉'), findsOneWidget);
    expect(find.text('10/28 → 10/30 · 3 天'), findsOneWidget);

    await tester.tapAt(
      origin + Offset(firstBar.left + firstBar.width / 4, firstBar.center.dy),
    );
    await tester.pump();
    expect(find.text('+800 玉'), findsOneWidget);
  });

  testWidgets('extreme intervals are clipped so regular days stay visible', (
    tester,
  ) async {
    final ledger = ResourceLedger([
      for (var day = 10; day < 30; day++) record(day, 5000 + (day - 10) * 100),
      record(30, 95000),
    ]);
    await launch(tester, MemoryResourceStore(ledger));
    final chart = find.byKey(const ValueKey('resource-trend-chart'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    final geometry =
        (tester.widget<CustomPaint>(chart).painter as ResourceChartPainter)
            .geometry;
    expect(geometry.maxCapped, isTrue);
    expect(geometry.limitMax, lessThan(geometry.rawMax));
    // The clipped interval still reports its exact gain in the hover bubble.
    final origin = tester.getTopLeft(chart);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(origin + geometry.gainRect(geometry.points.last).center);
    await tester.pump();
    final bubbleValue = find.text('+8.81万 玉');
    expect(bubbleValue, findsOneWidget);
    expect(
      tester.getRect(bubbleValue).bottom,
      lessThanOrEqualTo(tester.getRect(chart).top),
    );
    expect(find.text('获取 / 支出'), findsOneWidget);
  });

  testWidgets('two huge expenses still trigger axis clipping', (tester) async {
    final values = <int, int>{};
    var value = 150000;
    for (var day = 1; day <= 29; day++) {
      value += 100;
      if (day == 22) value -= 8000;
      if (day == 28) value -= 53000;
      values[day] = value;
    }
    final ledger = ResourceLedger(
      [for (final entry in values.entries) record(entry.key, entry.value)],
      [
        ResourceExpense(
          date: DateTime(2026, 10, 22),
          recordedAt: DateTime(2026, 10, 22, 21),
          inventory: const ResourceInventory(oroberyl: 9000),
          title: '小王',
        ),
        ResourceExpense(
          date: DateTime(2026, 10, 28),
          recordedAt: DateTime(2026, 10, 28, 21),
          inventory: const ResourceInventory(oroberyl: 54000),
          title: '小刻',
        ),
      ],
    );
    await launch(tester, MemoryResourceStore(ledger));
    final chart = find.byKey(const ValueKey('resource-trend-chart'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    final geometry =
        (tester.widget<CustomPaint>(chart).painter as ResourceChartPainter)
            .geometry;
    expect(geometry.mode, TrendMode.both);
    expect(geometry.minCapped, isTrue);
    expect(geometry.limitMin, greaterThan(-20000));
  });
  testWidgets('decimal preview updates but persists only on save', (
    tester,
  ) async {
    final store = MemoryResourceStore();
    await launch(tester, store);
    await enter(tester, ResourceKind.permits, '8');
    await enter(tester, ResourceKind.originium, '32');
    await enter(tester, ResourceKind.oroberyl, '5000');
    await enter(tester, ResourceKind.quota, '6100');
    expect(total(tester, 'character'), '22.80');
    expect(total(tester, 'weapon'), '30.81');
    final headline = tester.widget<Text>(
      find.byKey(const ValueKey('character-total')),
    );
    final fractional =
        (headline.textSpan as TextSpan).children!.last as TextSpan;
    expect(fractional.text, '.80');
    expect(fractional.style!.fontSize, lessThan(headline.style!.fontSize!));
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('equivalent-oroberyl')))
          .data,
      '≈ 10 抽',
    );
    expect(store.saveCount, 0);
    await save(tester);
    expect(store.saveCount, 1);
    expect(store.ledger.latest!.inventory.oroberyl, 5000);
    await enter(tester, ResourceKind.oroberyl, '12000');
    await tester.pumpWidget(const SizedBox());
    expect(store.ledger.latest!.inventory.oroberyl, 5000);
    await tester.pumpWidget(
      EndfieldResourceApp(store: store, now: () => today),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('amount-oroberyl')))
          .controller!
          .text,
      '5000',
    );
  });

  testWidgets('source options change decimal totals without a save', (
    tester,
  ) async {
    final store = MemoryResourceStore();
    await launch(tester, store, size: const Size(384, 844));
    await enter(tester, ResourceKind.originium, '80');
    expect(find.text('输入预览'), findsNothing);
    expect(total(tester, 'character'), '12.00');
    final selector = find.byKey(const ValueKey('originium-use'));
    await tester.tap(find.descendant(of: selector, matching: find.text('武库')));
    await tester.pumpAndSettle();
    expect(find.text('武库 · ≈ 10.1 抽'), findsOneWidget);
    expect(total(tester, 'character'), '0.00');
    expect(total(tester, 'weapon'), '10.10');
    await tester.tap(find.descendant(of: selector, matching: find.text('保留')));
    await tester.pumpAndSettle();
    expect(total(tester, 'character'), '0.00');
    expect(total(tester, 'weapon'), '0.00');
    expect(store.saveCount, 0);
  });

  testWidgets('invalid input cannot be saved', (tester) async {
    final store = MemoryResourceStore();
    await launch(tester, store);
    await enter(tester, ResourceKind.oroberyl, '-50');
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('save-record')))
          .onPressed,
      isNull,
    );
    expect(find.text('请输入 0～999999999 的整数'), findsOneWidget);
    expect(store.saveCount, 0);
  });

  testWidgets('daily saves replace defaults and retain each noted snapshot', (
    tester,
  ) async {
    final previousDay = record(29, 6000);
    final store = MemoryResourceStore(ResourceLedger([previousDay]));
    await launch(tester, store);
    final note = find.byKey(const ValueKey('record-note'));
    await enter(tester, ResourceKind.oroberyl, '7100');
    await tester.enterText(note, '抽卡前');
    await save(tester);
    final morning = store.ledger.dailyRecords.last;
    expect(morning.note, '抽卡前');
    expect(morning.inventory.oroberyl, 7100);
    expect(tester.widget<TextField>(note).controller!.text, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await launch(tester, store);
    expect(tester.widget<TextField>(note).controller!.text, isEmpty);

    await enter(tester, ResourceKind.oroberyl, '2100');
    await save(tester);
    expect(find.byKey(const ValueKey('confirm-update')), findsNothing);
    expect(store.ledger.dailyRecords.last.inventory.oroberyl, 2100);
    expect(
      buildTrend(
        store.ledger,
        ResourceKind.oroberyl,
        TrendMode.both,
      ).single.value,
      -3900,
    );

    await tester.enterText(note, '抽卡前');
    await save(tester);
    await enter(tester, ResourceKind.oroberyl, '2000');
    await save(tester);
    await enter(tester, ResourceKind.oroberyl, '1900');
    await save(tester);
    final snapshots = store.ledger.days.last.records;
    expect(snapshots.map((r) => r.note), ['抽卡前', '抽卡前', '']);
    expect(store.ledger.byId(morning.id)!.inventory.oroberyl, 7100);
    expect(store.ledger.byId(previousDay.id), previousDay);
    expect(store.ledger.dailyRecords.last.inventory.oroberyl, 1900);
  });

  testWidgets('04:00 rollover is automatic while the window remains open', (
    tester,
  ) async {
    var now = DateTime(2026, 10, 30, 3, 59);
    final store = MemoryResourceStore();
    await launch(tester, store, now: () => now);
    await enter(tester, ResourceKind.oroberyl, '5000');
    await save(tester);
    expect(dateKey(store.ledger.latest!.date), '2026-10-29');
    now = DateTime(2026, 10, 30, 4);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('2026.10.30 游戏日'), findsWidgets);
    await save(tester);
    expect(store.ledger.records.length, 2);
    expect(dateKey(store.ledger.latest!.date), '2026-10-30');
    now = DateTime(2026, 10, 30, 16);
    await enter(tester, ResourceKind.oroberyl, '6500');
    await save(tester);
    expect(store.ledger.records.length, 2);
    expect(store.ledger.dailyRecords.length, 2);
    expect(store.ledger.dailyRecords.last.inventory.oroberyl, 6500);
  });

  testWidgets('write failure retains draft and never announces saved', (
    tester,
  ) async {
    final store = FailingStore();
    await launch(tester, store);
    await enter(tester, ResourceKind.oroberyl, '5000');
    await save(tester);
    expect(store.ledger.records, isEmpty);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('amount-oroberyl')))
          .controller!
          .text,
      '5000',
    );
    expect(find.textContaining('保存失败'), findsWidgets);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('save-record')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('phone charts synced days with no history page entry', (
    tester,
  ) async {
    final latest = record(30, 8000);
    final ledger = ResourceLedger([
      latest,
    ]).withSyncedTrend([record(28, 5000), latest]);
    await launch(
      tester,
      MemoryResourceStore(ledger),
      size: const Size(390, 820),
    );

    final chart = find.byKey(const ValueKey('resource-trend-chart'));
    await tester.ensureVisible(chart);
    expect(find.text('+3000'), findsWidgets);
    expect(find.text('最近记录'), findsNothing);
    expect(find.byIcon(Icons.history_rounded), findsNothing);
    final storage = find.byTooltip('数据位置');
    await tester.ensureVisible(storage);
    await tester.tap(storage);
    await tester.pumpAndSettle();
    expect(find.text('局域网同步'), findsOneWidget);
    expect(find.text('记录历史'), findsNothing);
    expect(find.byIcon(Icons.history_rounded), findsNothing);
  });

  testWidgets('phone shows all four inputs and save without scrolling', (
    tester,
  ) async {
    final store = MemoryResourceStore();
    tester.view.padding = const FakeViewPadding(top: 42, bottom: 24);
    addTearDown(tester.view.resetPadding);
    tester.platformDispatcher.textScaleFactorTestValue = .9;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester, store, size: const Size(384, 844));

    final character = find.byKey(const ValueKey('character-total'));
    final weapon = find.byKey(const ValueKey('weapon-total'));
    expect(tester.getTopLeft(character).dy, tester.getTopLeft(weapon).dy);
    expect(
      tester.getTopLeft(character).dx,
      lessThan(tester.getTopLeft(weapon).dx),
    );

    final inputs = [
      for (final kind in ResourceKind.values)
        find.byKey(ValueKey('amount-${kind.name}')),
    ];
    for (final input in inputs) {
      expect(input.hitTestable(), findsOneWidget);
      expect(tester.getSize(input).height, greaterThanOrEqualTo(48));
    }
    expect(tester.getTopLeft(inputs[0]).dy, tester.getTopLeft(inputs[1]).dy);
    expect(tester.getTopLeft(inputs[2]).dy, tester.getTopLeft(inputs[3]).dy);
    expect(
      tester.getTopLeft(inputs[0]).dy,
      lessThan(tester.getTopLeft(inputs[2]).dy),
    );
    expect(
      tester.getTopLeft(inputs[0]).dx,
      lessThan(tester.getTopLeft(inputs[1]).dx),
    );
    expect(
      tester.getTopLeft(inputs[2]).dx,
      lessThan(tester.getTopLeft(inputs[3]).dx),
    );

    final saveButton = find.byKey(const ValueKey('save-record'));
    final note = find.byKey(const ValueKey('record-note'));
    final date = find.byKey(const ValueKey('record-date'));
    final noteRect = tester.getRect(note);
    final noteContainer = InputDecorator.containerOf(
      tester.element(
        find.descendant(of: note, matching: find.byType(EditableText)),
      ),
    )!;
    final noteSurface =
        noteContainer.localToGlobal(Offset.zero) & noteContainer.size;
    final buttonSurface = tester.getRect(
      find.descendant(of: saveButton, matching: find.byType(Material)),
    );
    expect(note.hitTestable(), findsOneWidget);
    expect(saveButton.hitTestable(), findsOneWidget);
    expect(noteRect.width, greaterThan(220));
    expect(tester.getRect(date).bottom, lessThan(noteRect.top));
    expect(noteRect.right, lessThan(tester.getRect(saveButton).left));
    expect(buttonSurface.top, closeTo(noteSurface.top, .01));
    expect(buttonSurface.bottom, closeTo(noteSurface.bottom, .01));
    expect(buttonSurface.width, lessThan(85));
    expect(tester.getSize(saveButton).height, greaterThanOrEqualTo(48));
    expect(
      tester.getCenter(saveButton).dy,
      closeTo(tester.getCenter(note).dy, .01),
    );
    expect(tester.widget<Text>(date).data, '2026.10.30 游戏日');
    await enter(tester, ResourceKind.oroberyl, '5000');
    expect(total(tester, 'character'), '10.00');
    final noteField = tester.widget<TextField>(note);
    await tester.tap(note, kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(noteField.focusNode!.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(note, '测试备注');
    await tester.tapAt(tester.getCenter(date), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(noteField.focusNode!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(noteField.controller!.text, '测试备注');
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(store.ledger.records.single.inventory.oroberyl, 5000);
    expect(store.ledger.records.single.note, '测试备注');
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(320, 640),
    const Size(800, 900),
    const Size(1440, 1000),
  ]) {
    testWidgets(
      'layout remains usable at ${size.width.toInt()} logical pixels',
      (tester) async {
        await launch(tester, MemoryResourceStore(), size: size);
        expect(tester.takeException(), isNull);
        final note = find.byKey(const ValueKey('record-note'));
        final date = find.byKey(const ValueKey('record-date'));
        final saveButton = find.byKey(const ValueKey('save-record'));
        expect(tester.getRect(date).bottom, lessThan(tester.getRect(note).top));
        expect(
          tester.getRect(note).right,
          lessThan(tester.getRect(saveButton).left),
        );
        expect(
          tester.getCenter(saveButton).dy,
          closeTo(tester.getCenter(note).dy, .01),
        );
        expect(tester.widget<Text>(date).data, '2026.10.30 游戏日');
        await tester.ensureVisible(find.byKey(const ValueKey('save-record')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('expense dialog records consumption and gain adds it back', (
    tester,
  ) async {
    final store = MemoryResourceStore(
      ResourceLedger([record(28, 5000), record(30, 6500)]),
    );
    await launch(tester, store);
    expect(find.byKey(const ValueKey('add-expense')), findsNothing);
    await openExpenses(tester);
    final add = find.byKey(const ValueKey('add-expense'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('expense-dialog')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('save-expense')))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byKey(const ValueKey('expense-title')), '抽小刻');
    await enterExpense(tester, ResourceKind.oroberyl, '400');
    await tester.enterText(
      find.byKey(const ValueKey('expense-description')),
      '限定池十连',
    );
    await tester.tap(find.byKey(const ValueKey('save-expense')));
    await tester.pumpAndSettle();

    expect(store.ledger.expenses.single.inventory.oroberyl, 400);
    expect(store.ledger.expenses.single.title, '抽小刻');
    expect(store.ledger.expenses.single.description, '限定池十连');
    expect(dateKey(store.ledger.expenses.single.date), '2026-10-30');
    expect(find.text('400 玉'), findsWidgets);
    expect(find.text('抽小刻'), findsWidgets);
    expect(find.text('限定池十连'), findsOneWidget);

    await openOverview(tester);
    // The default "获取 / 支出" view shows both sides and the derived expense.
    expect(find.text('获取 / 支出'), findsOneWidget);
    expect(find.text('+1900'), findsOneWidget);
    expect(find.text('400'), findsOneWidget);
    expect(find.text('+1500'), findsOneWidget);
    final chart = find.byKey(const ValueKey('resource-trend-chart'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    final geometry =
        (tester.widget<CustomPaint>(chart).painter as ResourceChartPainter)
            .geometry;
    final origin = tester.getTopLeft(chart);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(origin + geometry.gainRect(geometry.points.last).center);
    await tester.pump();
    expect(find.text('+1900 玉'), findsWidgets);
    expect(find.text('400 玉'), findsWidgets);
    expect(find.textContaining('抽小刻'), findsWidgets);
    expect(find.textContaining('不足 1 抽'), findsWidgets);

    final balanceMode = find.byKey(const ValueKey('mode-balance'));
    await tester.ensureVisible(balanceMode);
    await tester.tap(balanceMode);
    await tester.pumpAndSettle();
    final balanceChart = find.byKey(const ValueKey('resource-trend-chart'));
    await tester.ensureVisible(balanceChart);
    await tester.pumpAndSettle();
    final balanceGeometry =
        (tester.widget<CustomPaint>(balanceChart).painter
                as ResourceChartPainter)
            .geometry;
    final balanceOrigin = tester.getTopLeft(balanceChart);
    await mouse.moveTo(
      balanceOrigin +
          Offset(
            balanceGeometry.x(balanceGeometry.points.last.date),
            balanceGeometry.y(balanceGeometry.points.last.value),
          ),
    );
    await tester.pump();
    expect(find.text('6500 玉'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('mode-both')));
    await tester.pumpAndSettle();
    expect(find.text('+1900'), findsOneWidget);
    expect(find.text('400'), findsOneWidget);
  });

  testWidgets('expense can be backfilled to a past game day', (tester) async {
    final store = MemoryResourceStore(
      ResourceLedger([record(20, 4000), record(30, 6500)]),
    );
    await launch(tester, store);
    await openExpenses(tester);
    final add = find.byKey(const ValueKey('add-expense'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('expense-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('22').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('expense-title')), '抽小刻');
    await enterExpense(tester, ResourceKind.oroberyl, '800');
    await tester.tap(find.byKey(const ValueKey('save-expense')));
    await tester.pumpAndSettle();

    final saved = store.ledger.expenses.single;
    expect(dateKey(saved.date), '2026-10-22');
    expect(saved.isBackfill, isTrue);
    expect(find.text('补记'), findsOneWidget);
    await openOverview(tester);
    expect(find.text('800'), findsWidgets);
  });

  testWidgets('expense can be edited and soft-deleted from its page', (
    tester,
  ) async {
    final spent = expense(
      29,
      400,
      id: 'expense-a',
      title: '抽小刻',
      description: '十连',
    );
    final store = MemoryResourceStore(
      ResourceLedger([record(30, 6500)], [spent]),
    );
    await launch(tester, store);
    await openExpenses(tester);

    final edit = find.byKey(const ValueKey('edit-expense-expense-a'));
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.text('编辑资源支出'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('expense-amount-oroberyl')),
          )
          .controller!
          .text,
      '400',
    );
    await enterExpense(tester, ResourceKind.oroberyl, '450');
    await tester.tap(find.byKey(const ValueKey('save-expense')));
    await tester.pumpAndSettle();
    expect(store.ledger.activeExpenses.single.inventory.oroberyl, 450);
    expect(store.ledger.expenses.single.id, 'expense-a');
    expect(store.ledger.expenses.single.title, '抽小刻');
    expect(store.ledger.expenses.single.description, '十连');

    final remove = find.byKey(const ValueKey('delete-expense-expense-a'));
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete-expense')));
    await tester.pumpAndSettle();
    expect(store.ledger.activeExpenses, isEmpty);
    expect(store.ledger.expenses.single.deleted, isTrue);
    expect(find.text('还没有支出记录。抽卡或兑换后点「记录支出」，之后也能补记到过去的游戏日。'), findsOneWidget);
  });

  testWidgets('expenses live on a separate page', (tester) async {
    final store = MemoryResourceStore(
      ResourceLedger([record(30, 6500)], [expense(29, 400, id: 'expense-a')]),
    );
    await launch(tester, store);
    expect(find.byKey(const ValueKey('add-expense')), findsNothing);
    expect(find.byKey(const ValueKey('save-record')), findsOneWidget);

    await openExpenses(tester);
    expect(find.byKey(const ValueKey('add-expense')), findsOneWidget);
    expect(find.byKey(const ValueKey('save-record')), findsNothing);
    expect(find.text('资源支出'), findsWidgets);

    await openOverview(tester);
    expect(find.byKey(const ValueKey('save-record')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-expense')), findsNothing);
  });

  testWidgets('expense page summarizes, filters and inspects days', (
    tester,
  ) async {
    final store = MemoryResourceStore(
      ResourceLedger(
        [record(30, 6500)],
        [
          ResourceExpense(
            id: 'older',
            date: DateTime(2026, 10, 20),
            recordedAt: DateTime(2026, 10, 20, 20),
            inventory: const ResourceInventory(oroberyl: 400),
          ),
          ResourceExpense(
            id: 'recent',
            date: DateTime(2026, 10, 29),
            recordedAt: DateTime(2026, 10, 29, 20),
            inventory: const ResourceInventory(
              oroberyl: 600,
              arsenalQuota: 1980,
            ),
            title: '抽小刻',
            description: '十连',
          ),
        ],
      ),
    );
    await launch(tester, store);
    await openExpenses(tester);

    String total(ResourceKind kind) => tester
        .widget<Text>(find.byKey(ValueKey('expense-total-${kind.name}')))
        .data!;
    expect(total(ResourceKind.oroberyl), '1000');
    expect(total(ResourceKind.quota), '1980');

    await tester.tap(find.text('7 天'));
    await tester.pumpAndSettle();
    expect(total(ResourceKind.oroberyl), '600');
    expect(find.text('统计范围 · 共 1 笔'), findsOneWidget);

    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(total(ResourceKind.oroberyl), '1000');

    final olderDay = find.byKey(const ValueKey('calendar-day-2026-10-20'));
    await tester.ensureVisible(olderDay);
    await tester.tap(olderDay);
    await tester.pumpAndSettle();
    final detail = find.byKey(const ValueKey('expense-day-detail'));
    expect(
      find.descendant(of: detail, matching: find.text('2026.10.20')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: detail, matching: find.text('400 玉')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('expense-kind-quota')));
    await tester.pumpAndSettle();
    final emptyDay = find.byKey(const ValueKey('calendar-day-2026-10-21'));
    await tester.ensureVisible(emptyDay);
    await tester.tap(emptyDay);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: detail, matching: find.text('该日没有支出记录')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone expense page and dialog stay usable', (tester) async {
    final spent = expense(
      29,
      400,
      id: 'expense-a',
      title: '抽小刻',
      description: '十连',
    );
    final store = MemoryResourceStore(
      ResourceLedger([record(28, 5000), record(30, 6500)], [spent]),
    );
    await launch(tester, store, size: const Size(384, 844));
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('open-expenses')).hitTestable(),
      findsOneWidget,
    );
    await openExpenses(tester);
    expect(find.byKey(const ValueKey('add-expense')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-record')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-expense')), findsNothing);
    await openExpenses(tester);
    final add = find.byKey(const ValueKey('add-expense'));
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('expense-dialog')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byKey(const ValueKey('expense-title')), '抽小刻');
    await enterExpense(tester, ResourceKind.oroberyl, '600');
    final saveExpense = find.byKey(const ValueKey('save-expense'));
    await tester.ensureVisible(saveExpense);
    await tester.pumpAndSettle();
    await tester.tap(saveExpense);
    await tester.pumpAndSettle();
    expect(store.ledger.activeExpenses, hasLength(2));
    expect(tester.takeException(), isNull);

    await openOverview(tester);
    expect(find.byKey(const ValueKey('save-record')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> enterExpense(
  WidgetTester tester,
  ResourceKind kind,
  String value,
) async {
  await tester.enterText(
    find.byKey(ValueKey('expense-amount-${kind.name}')),
    value,
  );
  await tester.pump();
}
