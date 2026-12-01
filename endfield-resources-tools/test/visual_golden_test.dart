import 'dart:io';

import 'package:endfield_resources_tools/main.dart';
import 'package:endfield_resources_tools/resource_calculator.dart';
import 'package:endfield_resources_tools/resource_history.dart';
import 'package:endfield_resources_tools/resource_store.dart';
import 'package:endfield_resources_tools/ui/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> loadFonts(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final font in {
      'Microsoft YaHei UI': r'C:\Windows\Fonts\msyh.ttc',
      'Segoe UI': r'C:\Windows\Fonts\segoeui.ttf',
    }.entries) {
      final loader = FontLoader(font.key)
        ..addFont(
          File(
            font.value,
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      await loader.load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
}

void useSurface(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

ResourceLedger fixtureLedger() => ResourceLedger(
  [
    for (final item in [
      (17, 109200),
      (20, 111600),
      (24, 111000),
      (27, 116600),
      (29, 118000),
      (30, 119565),
    ])
      ResourceRecord(
        date: DateTime(2026, 10, item.$1),
        savedAt: DateTime(2026, 10, item.$1, 21),
        inventory: ResourceInventory(
          oroberyl: item.$2,
          protoOriginium: 676,
          charteredPermits: 9,
          arsenalQuota: 43040,
        ),
        note: item.$1 == 30 ? '日常与探索奖励' : '',
      ),
    ResourceRecord(
      date: DateTime(2026, 10, 29),
      savedAt: DateTime(2026, 10, 30, 0, 37),
      inventory: const ResourceInventory(
        oroberyl: 118500,
        protoOriginium: 676,
        charteredPermits: 9,
        arsenalQuota: 43040,
      ),
      note: '睡前记录',
    ),
    ResourceRecord(
      date: DateTime(2026, 10, 30),
      savedAt: DateTime(2026, 10, 30, 10, 20),
      inventory: const ResourceInventory(
        oroberyl: 119000,
        protoOriginium: 676,
        charteredPermits: 9,
        arsenalQuota: 43040,
      ),
      note: '上午记录',
    ),
  ],
  [
    ResourceExpense(
      date: DateTime(2026, 10, 22),
      recordedAt: DateTime(2026, 10, 22, 21),
      inventory: const ResourceInventory(charteredPermits: 10, oroberyl: 2000),
      title: '抽小刻',
      description: '20 发角色 + 10 发武库，兑换出 11 张特许凭证',
    ),
    ResourceExpense(
      date: DateTime(2026, 10, 28),
      recordedAt: DateTime(2026, 10, 28, 21),
      inventory: const ResourceInventory(arsenalQuota: 1980),
      title: '武库补抽',
      description: '十连申领',
    ),
  ],
);

ResourceLedger outlierLedger() {
  final records = <ResourceRecord>[];
  var value = 5000;
  for (var day = 1; day <= 30; day++) {
    value += 120;
    if (day == 12) value += 24000;
    if (day == 25) value += 45000;
    records.add(
      ResourceRecord(
        date: DateTime(2026, 10, day),
        savedAt: DateTime(2026, 10, day, 21),
        inventory: ResourceInventory(oroberyl: value),
      ),
    );
  }
  return ResourceLedger(records);
}

ResourceLedger skewedLedger() {
  final records = <ResourceRecord>[];
  var value = 150000;
  for (var day = 1; day <= 29; day++) {
    value += day % 7 == 0 ? 3500 : 500;
    if (day == 22) value -= 8000;
    if (day == 28) value -= 53000;
    records.add(
      ResourceRecord(
        date: DateTime(2026, 10, day),
        savedAt: DateTime(2026, 10, day, 21),
        inventory: ResourceInventory(oroberyl: value),
      ),
    );
  }
  return ResourceLedger(records, [
    ResourceExpense(
      date: DateTime(2026, 10, 22),
      recordedAt: DateTime(2026, 10, 22, 21),
      inventory: const ResourceInventory(oroberyl: 9000),
      title: '抽洁哥',
    ),
    ResourceExpense(
      date: DateTime(2026, 10, 28),
      recordedAt: DateTime(2026, 10, 28, 21),
      inventory: const ResourceInventory(oroberyl: 54000),
      title: '抽小刻',
    ),
  ]);
}

Future<void> pumpDashboard(
  WidgetTester tester,
  Size size, {
  ResourceLedger? ledger,
}) async {
  await loadFonts(tester);
  useSurface(tester, size);
  await tester.pumpWidget(
    EndfieldResourceApp(
      store: MemoryResourceStore(ledger ?? fixtureLedger()),
      now: () => DateTime(2026, 10, 30, 21),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final dashboard = tester.element(find.byType(ResourceDashboard));
    final icons = tester.widgetList<Image>(
      find.descendant(
        of: find.byType(ResourceIcon),
        matching: find.byType(Image),
      ),
    );
    await Future.wait(
      icons.map((icon) => precacheImage(icon.image, dashboard)),
    );
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'desktop dashboard with real Chinese fonts and irregular history',
    (tester) async {
      await pumpDashboard(tester, const Size(1440, 1450));
      expect(find.byKey(const ValueKey('add-expense')), findsNothing);
      expect(find.byIcon(Icons.history_rounded), findsNothing);
      expect(find.text('记录'), findsNothing);
      await expectLater(
        find.byType(ResourceDashboard),
        matchesGoldenFile('goldens/dashboard_desktop.png'),
      );
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    'desktop trend clips extreme days and keeps them readable',
    (tester) async {
      await pumpDashboard(
        tester,
        const Size(1440, 1450),
        ledger: outlierLedger(),
      );
      await expectLater(
        find.byType(ResourceDashboard),
        matchesGoldenFile('goldens/trend_outliers_desktop.png'),
      );
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'desktop trend keeps small days visible with big expenses',
    (tester) async {
      await pumpDashboard(
        tester,
        const Size(1440, 1450),
        ledger: skewedLedger(),
      );
      await expectLater(
        find.byType(ResourceDashboard),
        matchesGoldenFile('goldens/trend_skew_desktop.png'),
      );
    },
    skip: !Platform.isWindows,
  );
  testWidgets('desktop expense page with recorded consumptions', (
    tester,
  ) async {
    await pumpDashboard(tester, const Size(1440, 900));
    await tester.tap(find.byKey(const ValueKey('nav-expenses')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-expense')), findsOneWidget);
    expect(find.text('资源支出'), findsWidgets);
    await expectLater(
      find.byType(ResourceDashboard),
      matchesGoldenFile('goldens/expenses_desktop.png'),
    );
  }, skip: !Platform.isWindows);
}
