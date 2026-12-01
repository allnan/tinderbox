import 'dart:convert';

import 'package:endfield_resources_tools/resource_calculator.dart';
import 'package:endfield_resources_tools/resource_history.dart';
import 'package:flutter_test/flutter_test.dart';

ResourceRecord sample(int day, int amount, {bool included = true}) =>
    ResourceRecord(
      date: DateTime(2026, 10, day),
      savedAt: DateTime(2026, 10, day, 21),
      inventory: ResourceInventory(oroberyl: amount),
      includedInTrend: included,
    );

ResourceExpense expense(
  int day,
  int amount, {
  String? id,
  String title = '',
  String description = '',
  bool deleted = false,
  int hour = 20,
}) => ResourceExpense(
  id: id,
  date: DateTime(2026, 10, day),
  recordedAt: DateTime(2026, 10, day, hour),
  inventory: ResourceInventory(oroberyl: amount),
  title: title,
  description: description,
  deleted: deleted,
);

void main() {
  test('irregular records produce changes within the selected range', () {
    final ledger = ResourceLedger([
      sample(25, 5000),
      sample(28, 6500),
      sample(30, 6000),
    ]);
    final points = buildTrend(ledger, ResourceKind.oroberyl, TrendMode.both);
    expect(points.map((p) => p.value), [1500, -500]);
    expect(points.map((p) => p.intervalDays), [3, 2]);
    final today = DateTime(2026, 10, 30);
    final inRange = buildTrend(
      ledger,
      ResourceKind.oroberyl,
      TrendMode.both,
      today: today,
      rangeDays: 3,
    ).single;
    expect(inRange.previousDate, DateTime(2026, 10, 28));
    expect(inRange.value, -500);
    expect(inRange.intervalDays, 2);
    expect(
      buildTrend(
        ledger,
        ResourceKind.oroberyl,
        TrendMode.both,
        today: today,
        rangeDays: 2,
      ),
      isEmpty,
    );
  });

  test('excluded erroneous records are bypassed on both sides', () {
    final ledger = ResourceLedger([
      sample(25, 5000),
      sample(27, 999999, included: false),
      sample(30, 7000),
    ]);
    final points = buildTrend(ledger, ResourceKind.oroberyl, TrendMode.both);
    expect(points.length, 1);
    expect(points.single.value, 2000);
    expect(points.single.intervalDays, 5);
    expect(
      buildTrend(
        ledger,
        ResourceKind.oroberyl,
        TrendMode.balance,
      ).map((p) => p.value),
      [5000, 7000],
    );
  });

  test('first snapshot is a baseline with no fabricated earnings', () {
    final ledger = ResourceLedger([sample(30, 5000)]);
    expect(buildTrend(ledger, ResourceKind.oroberyl, TrendMode.both), isEmpty);
    expect(
      buildTrend(ledger, ResourceKind.oroberyl, TrendMode.balance).single.value,
      5000,
    );
  });

  test(
    'editing an existing ID replaces only that snapshot and keeps ordering',
    () {
      final ledger = ResourceLedger([
        sample(30, 5000),
        sample(25, 1000),
      ]).upsert(sample(30, 6000));
      expect(ledger.records.length, 2);
      expect(ledger.latest!.inventory.oroberyl, 6000);
      expect(ledger.records.first.date.day, 25);
      expect(
        ResourceLedger.fromJson(
          jsonDecode(jsonEncode(ledger.toJson())),
        ).latest!.inventory.oroberyl,
        6000,
      );
    },
  );

  test('malformed data is rejected instead of silently becoming zeros', () {
    final data = sample(30, 5000).toJson();
    data['inventory']['oroberyl'] = -1;
    expect(() => ResourceRecord.fromJson(data), throwsFormatException);
    final invalidDate = sample(30, 5000).toJson()..['date'] = '2026-02-31';
    expect(() => ResourceRecord.fromJson(invalidDate), throwsFormatException);
    expect(
      () => ResourceLedger([sample(30, 1), sample(30, 2)]),
      throwsFormatException,
    );
  });

  test('04:00 switches game days across midnight and month boundaries', () {
    expect(dateKey(gameDay(DateTime(2026, 10, 30, 0, 37))), '2026-10-29');
    expect(dateKey(gameDay(DateTime(2026, 10, 30, 3, 59, 59))), '2026-10-29');
    expect(dateKey(gameDay(DateTime(2026, 10, 30, 4))), '2026-10-30');
    expect(dateKey(gameDay(DateTime(2026, 11, 1, 2))), '2026-10-31');
  });

  test(
    'multiple snapshots survive and each game day uses its last valid one',
    () {
      final first = sample(29, 5000);
      final morning = ResourceRecord(
        date: DateTime(2026, 10, 30),
        savedAt: DateTime(2026, 10, 30, 10),
        inventory: const ResourceInventory(oroberyl: 5500),
      );
      final evening = ResourceRecord(
        date: morning.date,
        savedAt: DateTime(2026, 10, 30, 22),
        inventory: const ResourceInventory(oroberyl: 7000),
      );
      final lateNight = ResourceRecord(
        date: morning.date,
        savedAt: DateTime(2026, 10, 31, 1),
        inventory: const ResourceInventory(oroberyl: 7500),
      );
      final ledger = ResourceLedger([evening, first, lateNight, morning]);
      expect(ledger.records.length, 4);
      expect(ledger.days.length, 2);
      expect(ledger.dailyRecords.map((r) => r.inventory.oroberyl), [
        5000,
        7500,
      ]);
      expect(
        buildTrend(ledger, ResourceKind.oroberyl, TrendMode.both).single.value,
        2500,
      );
      final excluded = ledger.upsert(lateNight.withTrend(false));
      expect(excluded.records.length, 4);
      expect(excluded.dailyRecords.last.id, evening.id);
      expect(
        buildTrend(
          excluded,
          ResourceKind.oroberyl,
          TrendMode.both,
        ).single.value,
        2000,
      );
    },
  );

  test('new snapshots get independent IDs even with identical clock ticks', () {
    final now = DateTime(2026, 10, 30, 21);
    final first = ResourceRecord(
      id: ResourceLedger().nextRecordId(now),
      date: gameDay(now),
      savedAt: now,
      inventory: const ResourceInventory(oroberyl: 5000),
    );
    final ledger = ResourceLedger([first]);
    final second = ResourceRecord(
      id: ledger.nextRecordId(now),
      date: first.date,
      savedAt: now,
      inventory: const ResourceInventory(oroberyl: 6000),
    );
    final combined = ledger.upsert(second);
    expect(first.id, isNot(second.id));
    expect(combined.records.length, 2);
    expect(combined.dailyRecords.single.inventory.oroberyl, 6000);
  });

  test(
    'legacy midnight saves are reclassified and explicit backfills retain dates',
    () {
      final midnight = {
        'date': '2026-10-30',
        'savedAt': '2026-10-30T00:37:07.254515',
        'inventory': const ResourceInventory(oroberyl: 119565).toJson(),
        'originiumUse': 'character',
        'note': '',
        'includedInTrend': true,
      };
      final backfill = Map<String, dynamic>.from(midnight)
        ..['date'] = '2026-10-25';
      final migrated = ResourceLedger.fromJson({
        'schemaVersion': 1,
        'records': [midnight, backfill],
      });
      expect(migrated.records.length, 2);
      expect(dateKey(migrated.latest!.date), '2026-10-29');
      expect(migrated.latest!.recordedAt.hour, 0);
      expect(dateKey(migrated.records.first.date), '2026-10-25');
      expect(migrated.records.first.isBackfill, isTrue);
      final reopened = ResourceLedger.fromJson(
        jsonDecode(jsonEncode(migrated.toJson())),
      );
      expect(reopened.latest!.id, migrated.latest!.id);
      expect(dateKey(reopened.latest!.date), '2026-10-29');
    },
  );

  test('actual gain adds back expenses inside each interval', () {
    final ledger = ResourceLedger(
      [sample(25, 5000), sample(28, 6500), sample(30, 6000)],
      [
        expense(25, 100, id: 'before-start'),
        expense(26, 400, id: 'first-interval'),
        expense(29, 800, id: 'second-interval'),
      ],
    );
    final both = buildTrend(ledger, ResourceKind.oroberyl, TrendMode.both);
    expect(both.map((point) => point.value), [1900, 300]);
    expect(both.map((point) => point.expense), [400, 800]);
    // The start day belongs to the previous interval, not the next one.
    expect(
      ledger.expenseTotal(
        DateTime(2026, 10, 25),
        DateTime(2026, 10, 26),
        ResourceKind.oroberyl,
      ),
      400,
    );
    expect(
      buildTrend(
        ledger,
        ResourceKind.oroberyl,
        TrendMode.balance,
      ).map((point) => point.expense),
      [0, 0, 0],
    );
  });

  test(
    'expense date can be backfilled and keeps its original capture time',
    () {
      final backfilled = ResourceExpense(
        date: DateTime(2026, 10, 20),
        recordedAt: DateTime(2026, 10, 30, 21),
        inventory: const ResourceInventory(oroberyl: 400),
      );
      expect(dateKey(backfilled.date), '2026-10-20');
      expect(backfilled.isBackfill, isTrue);
      expect(backfilled.recordedAt.hour, 21);
      expect(expense(30, 400).isBackfill, isFalse);
    },
  );

  test('expenses round-trip and older schema files load without them', () {
    final ledger = ResourceLedger(
      [sample(30, 5000)],
      [expense(29, 400, title: '抽小刻', description: '限定池十连')],
    );
    final decoded = jsonDecode(jsonEncode(ledger.toJson()));
    expect(decoded['schemaVersion'], 4);
    final reopened = ResourceLedger.fromJson(decoded);
    expect(reopened.expenses.single.title, '抽小刻');
    expect(reopened.expenses.single.description, '限定池十连');
    expect(reopened.expenses.single.inventory.oroberyl, 400);
    expect(reopened.activeExpenses, hasLength(1));

    final legacy = Map<String, dynamic>.from(decoded)
      ..['schemaVersion'] = 2
      ..remove('expenses');
    final migrated = ResourceLedger.fromJson(legacy);
    expect(migrated.records.single.inventory.oroberyl, 5000);
    expect(migrated.expenses, isEmpty);
  });

  test('schema v3 expense notes migrate to the description field', () {
    final legacyExpense = expense(29, 400, id: 'legacy-note').toJson()
      ..remove('title')
      ..remove('description')
      ..['note'] = '旧版备注';
    final ledger = ResourceLedger.fromJson({
      'schemaVersion': 3,
      'records': <dynamic>[],
      'expenses': [legacyExpense],
    });
    expect(ledger.expenses.single.title, isEmpty);
    expect(ledger.expenses.single.description, '旧版备注');
  });

  test('malformed expenses are rejected instead of silently dropped', () {
    final negative = expense(29, 400).toJson();
    negative['spent']['oroberyl'] = -1;
    expect(() => ResourceExpense.fromJson(negative), throwsFormatException);
    final zero = expense(29, 400).toJson()
      ..['spent'] = const ResourceInventory().toJson();
    expect(() => ResourceExpense.fromJson(zero), throwsFormatException);
    final invalidDate = expense(29, 400).toJson()..['date'] = '2026-02-31';
    expect(() => ResourceExpense.fromJson(invalidDate), throwsFormatException);
    final longTitle = expense(29, 400).toJson()
      ..['title'] = List.filled(41, 'x').join();
    expect(() => ResourceExpense.fromJson(longTitle), throwsFormatException);
    final longDescription = expense(29, 400).toJson()
      ..['description'] = List.filled(201, 'x').join();
    expect(
      () => ResourceExpense.fromJson(longDescription),
      throwsFormatException,
    );
    expect(
      () => ResourceLedger([], [expense(29, 1), expense(29, 2)]),
      throwsFormatException,
    );
    expect(
      () => ResourceLedger.fromJson({
        'schemaVersion': 3,
        'records': <dynamic>[],
        'expenses': 'broken',
      }),
      throwsFormatException,
    );
  });

  test(
    'expense edits merge by latest save and deletions stay as tombstones',
    () {
      final original = expense(26, 400, id: 'expense-a');
      final edited = ResourceExpense(
        id: original.id,
        date: original.date,
        recordedAt: original.recordedAt,
        savedAt: DateTime(2026, 10, 27, 9),
        inventory: const ResourceInventory(oroberyl: 500),
      );
      final local = ResourceLedger([], [original]);
      expect(
        local
            .syncExpenses([edited])
            .expenseById(original.id)!
            .inventory
            .oroberyl,
        500,
      );
      expect(local.syncExpenses([original]), same(local));
      final merged = local.syncExpenses([edited]);
      expect(merged.syncExpenses([edited]), same(merged));

      final removed = local.removeExpense(
        original.id,
        DateTime(2026, 10, 28, 9),
      );
      expect(removed.activeExpenses, isEmpty);
      expect(removed.expenseById(original.id)!.deleted, isTrue);
      expect(
        removed.syncExpenses([original]).expenseById(original.id)!.deleted,
        isTrue,
      );
      final restored = removed.saveExpense(edited);
      expect(restored.activeExpenses.single.inventory.oroberyl, 500);
    },
  );
}
