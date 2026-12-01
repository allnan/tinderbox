import 'resource_calculator.dart';

DateTime calendarDate(DateTime date) =>
    DateTime(date.year, date.month, date.day);

/// A game day starts at 04:00 in the device's local time.
DateTime gameDay(DateTime timestamp) =>
    calendarDate(timestamp.toLocal().subtract(const Duration(hours: 4)));

String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

int daysBetween(DateTime start, DateTime end) => DateTime.utc(
  end.year,
  end.month,
  end.day,
).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

class ResourceRecord {
  ResourceRecord({
    String? id,
    required DateTime date,
    required DateTime savedAt,
    DateTime? recordedAt,
    required this.inventory,
    this.originiumUse = OriginiumUse.character,
    this.note = '',
    this.includedInTrend = true,
  }) : date = calendarDate(date),
       savedAt = savedAt.toLocal(),
       recordedAt = (recordedAt ?? savedAt).toLocal(),
       id =
           id ??
           'record-${(recordedAt ?? savedAt).microsecondsSinceEpoch}-${dateKey(date)}';

  final String id;

  /// The game day selected for this snapshot; independent of later edits.
  final DateTime date;

  /// Original capture time, retained when editing a historical snapshot.
  final DateTime recordedAt;
  final DateTime savedAt;
  final ResourceInventory inventory;
  final OriginiumUse originiumUse;
  final String note;
  final bool includedInTrend;
  bool get isBackfill => dateKey(gameDay(recordedAt)) != dateKey(date);

  ResourceRecord withTrend(bool included) => ResourceRecord(
    id: id,
    date: date,
    recordedAt: recordedAt,
    savedAt: savedAt,
    inventory: inventory,
    originiumUse: originiumUse,
    note: note,
    includedInTrend: included,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': dateKey(date),
    'recordedAt': recordedAt.toIso8601String(),
    'savedAt': savedAt.toIso8601String(),
    'inventory': inventory.toJson(),
    'originiumUse': originiumUse.name,
    'note': note,
    'includedInTrend': includedInTrend,
  };

  factory ResourceRecord.fromJson(
    Map<String, dynamic> json, {
    bool legacy = false,
  }) {
    final dateText = json['date'];
    final savedText = json['savedAt'];
    final recordedText = legacy ? savedText : json['recordedAt'];
    final inventory = json['inventory'];
    final use = json['originiumUse'];
    final note = json['note'];
    final included = json['includedInTrend'];
    final date = dateText is String ? DateTime.tryParse(dateText) : null;
    final savedAt = savedText is String
        ? DateTime.tryParse(savedText)?.toLocal()
        : null;
    final recordedAt = recordedText is String
        ? DateTime.tryParse(recordedText)?.toLocal()
        : null;
    if (date == null ||
        date.year < 2026 ||
        dateKey(date) != dateText ||
        savedAt == null ||
        recordedAt == null ||
        inventory is! Map<String, dynamic> ||
        note is! String ||
        note.length > 120 ||
        included is! bool ||
        !OriginiumUse.values.any((item) => item.name == use)) {
      throw const FormatException('记录格式无效');
    }
    final id = legacy
        ? 'legacy-$dateText-${savedAt.microsecondsSinceEpoch}'
        : json['id'];
    if (id is! String || id.isEmpty || id.length > 160) {
      throw const FormatException('记录编号无效');
    }
    // V1 defaulted to the calendar date. Reclassify ordinary saves by 04:00;
    // explicitly backdated V1 snapshots keep the date selected by the user.
    final assignedDay = legacy && dateKey(date) == dateKey(savedAt)
        ? gameDay(savedAt)
        : calendarDate(date);
    return ResourceRecord(
      id: id,
      date: assignedDay,
      recordedAt: recordedAt,
      savedAt: savedAt,
      inventory: ResourceInventory.fromJson(inventory),
      originiumUse: OriginiumUse.values.byName(use as String),
      note: note,
      includedInTrend: included,
    );
  }
}

/// A concentrated consumption such as a ten-pull or a shop exchange.
///
/// Income is not itemized: balance snapshots already capture it. Expenses are
/// itemized so the ledger can add them back when computing actual gains.
///
/// A record has two separate text fields: [title] is the short subject such as
/// “抽小刻”, while [description] explains what happened and what was exchanged.
class ResourceExpense {
  ResourceExpense({
    String? id,
    required DateTime date,
    required DateTime recordedAt,
    DateTime? savedAt,
    required this.inventory,
    this.title = '',
    this.description = '',
    this.deleted = false,
  }) : date = calendarDate(date),
       recordedAt = recordedAt.toLocal(),
       savedAt = (savedAt ?? recordedAt).toLocal(),
       id =
           id ??
           'expense-${(savedAt ?? recordedAt).microsecondsSinceEpoch}-${dateKey(date)}';

  final String id;

  /// The game day the resources were consumed on; can be backfilled later.
  final DateTime date;

  /// Original capture time, retained when editing a historical expense.
  final DateTime recordedAt;
  final DateTime savedAt;

  /// Amounts consumed. All four fields are spending, never balances.
  final ResourceInventory inventory;

  /// Short subject of the expense, for example “抽小刻”.
  final String title;

  /// Detail of what was spent or exchanged, for example “20 发角色 + 10 发武库”.
  final String description;

  /// Deleted entries are kept so a later synchronization can propagate the
  /// deletion instead of bringing the expense back from the other device.
  final bool deleted;

  bool get isBackfill => dateKey(gameDay(recordedAt)) != dateKey(date);

  ResourceExpense asDeleted(DateTime timestamp) => ResourceExpense(
    id: id,
    date: date,
    recordedAt: recordedAt,
    savedAt: timestamp,
    inventory: inventory,
    title: title,
    description: description,
    deleted: true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': dateKey(date),
    'recordedAt': recordedAt.toIso8601String(),
    'savedAt': savedAt.toIso8601String(),
    'spent': inventory.toJson(),
    'title': title,
    'description': description,
    'deleted': deleted,
  };

  factory ResourceExpense.fromJson(Map<String, dynamic> json) {
    final dateText = json['date'];
    final recordedText = json['recordedAt'];
    final savedText = json['savedAt'];
    final spent = json['spent'];
    // Schema v3 stored the detail as "note"; v4 splits it into title/description.
    final title = json['title'] ?? '';
    final description = json['description'] ?? json['note'] ?? '';
    final deleted = json['deleted'] ?? false;
    final date = dateText is String ? DateTime.tryParse(dateText) : null;
    final recordedAt = recordedText is String
        ? DateTime.tryParse(recordedText)?.toLocal()
        : null;
    final savedAt = savedText is String
        ? DateTime.tryParse(savedText)?.toLocal()
        : null;
    final id = json['id'];
    if (date == null ||
        date.year < 2026 ||
        dateKey(date) != dateText ||
        recordedAt == null ||
        savedAt == null ||
        spent is! Map<String, dynamic> ||
        title is! String ||
        title.length > 40 ||
        description is! String ||
        description.length > 200 ||
        deleted is! bool ||
        id is! String ||
        id.isEmpty ||
        id.length > 160) {
      throw const FormatException('支出记录格式无效');
    }
    final inventory = ResourceInventory.fromJson(spent);
    if (inventory == const ResourceInventory()) {
      throw const FormatException('支出记录格式无效');
    }
    return ResourceExpense(
      id: id,
      date: date,
      recordedAt: recordedAt,
      savedAt: savedAt,
      inventory: inventory,
      title: title,
      description: description,
      deleted: deleted,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ResourceExpense &&
      id == other.id &&
      date == other.date &&
      recordedAt == other.recordedAt &&
      savedAt == other.savedAt &&
      inventory == other.inventory &&
      title == other.title &&
      description == other.description &&
      deleted == other.deleted;

  @override
  int get hashCode => Object.hash(
    id,
    date,
    recordedAt,
    savedAt,
    inventory,
    title,
    description,
    deleted,
  );
}

class RecordDay {
  RecordDay(this.date, Iterable<ResourceRecord> records)
    : records = List.unmodifiable(records);
  final DateTime date;
  final List<ResourceRecord> records;
  ResourceRecord get latest => records.last;
  ResourceRecord? get latestValid {
    for (final record in records.reversed) {
      if (record.includedInTrend) return record;
    }
    return null;
  }
}

class ResourceLedger {
  ResourceLedger([
    Iterable<ResourceRecord> records = const [],
    Iterable<ResourceExpense> expenses = const [],
  ]) : this._(records, const [], expenses);

  ResourceLedger._(
    Iterable<ResourceRecord> records,
    Iterable<ResourceRecord> syncedTrend, [
    Iterable<ResourceExpense> expenses = const [],
  ]) : records = List.unmodifiable(records.toList()..sort(_compareRecords)),
       syncedTrend = List.unmodifiable(
         syncedTrend.toList()..sort(_compareRecords),
       ),
       expenses = List.unmodifiable(expenses.toList()..sort(_compareExpenses)) {
    if (this.records.map((item) => item.id).toSet().length !=
        this.records.length) {
      throw const FormatException('存在重复的记录编号');
    }
    if (this.expenses.map((item) => item.id).toSet().length !=
        this.expenses.length) {
      throw const FormatException('存在重复的支出编号');
    }
  }

  static const schemaVersion = 4;

  static int _compareRecords(ResourceRecord a, ResourceRecord b) {
    final day = a.date.compareTo(b.date);
    if (day != 0) return day;
    final time = a.recordedAt.compareTo(b.recordedAt);
    if (time != 0) return time;
    return a.id.compareTo(b.id);
  }

  static int _compareExpenses(ResourceExpense a, ResourceExpense b) {
    final day = a.date.compareTo(b.date);
    if (day != 0) return day;
    final time = a.recordedAt.compareTo(b.recordedAt);
    if (time != 0) return time;
    return a.id.compareTo(b.id);
  }

  final List<ResourceRecord> records;
  final List<ResourceRecord> syncedTrend;
  final List<ResourceExpense> expenses;
  ResourceRecord? get latest => records.isEmpty ? null : records.last;
  int get includedCount => records.where((r) => r.includedInTrend).length;

  /// Expenses still counted by statistics, oldest first.
  List<ResourceExpense> get activeExpenses => [
    for (final expense in expenses)
      if (!expense.deleted) expense,
  ];

  List<RecordDay> get days {
    final grouped = <String, List<ResourceRecord>>{};
    for (final record in records) {
      (grouped[dateKey(record.date)] ??= []).add(record);
    }
    return [
      for (final group in grouped.values) RecordDay(group.first.date, group),
    ];
  }

  List<ResourceRecord> get dailyRecords => [
    for (final day in days)
      if (day.latestValid != null) day.latestValid!,
  ];

  List<ResourceRecord> get trendDailyRecords {
    final excluded = {
      for (final item in records)
        if (!item.includedInTrend) item.id,
    };
    final days = {
      for (final item in syncedTrend)
        if (!excluded.contains(item.id)) dateKey(item.date): item,
    };
    for (final item in dailyRecords) {
      final key = dateKey(item.date);
      final remote = days[key];
      final order = remote == null ? 1 : _compareRecords(item, remote);
      if (order > 0 ||
          (order == 0 && !item.savedAt.isBefore(remote!.savedAt))) {
        days[key] = item;
      }
    }
    return days.values.toList()..sort(_compareRecords);
  }

  ResourceRecord? byId(String id) {
    for (final record in records) {
      if (record.id == id) return record;
    }
    return null;
  }

  ResourceExpense? expenseById(String id) {
    for (final expense in expenses) {
      if (expense.id == id) return expense;
    }
    return null;
  }

  ResourceRecord? onDate(DateTime date) {
    final key = dateKey(date);
    for (final record in records.reversed) {
      if (dateKey(record.date) == key) return record;
    }
    return null;
  }

  /// Expenses on game days after [startExclusive] through [endInclusive].
  List<ResourceExpense> expensesInInterval(
    DateTime startExclusive,
    DateTime endInclusive,
  ) {
    final start = calendarDate(startExclusive);
    final end = calendarDate(endInclusive);
    return [
      for (final expense in expenses)
        if (!expense.deleted &&
            expense.date.isAfter(start) &&
            !expense.date.isAfter(end))
          expense,
    ];
  }

  int expenseTotal(
    DateTime startExclusive,
    DateTime endInclusive,
    ResourceKind kind,
  ) {
    var total = 0;
    for (final expense in expensesInInterval(startExclusive, endInclusive)) {
      total += kind.valueOf(expense.inventory);
    }
    return total;
  }

  String nextRecordId(DateTime timestamp) {
    final prefix = 'record-${timestamp.microsecondsSinceEpoch}-';
    var sequence = 0;
    // Replacing a daily record can leave gaps in the sequence.
    for (final record in records) {
      if (!record.id.startsWith(prefix)) continue;
      final suffix = int.tryParse(record.id.substring(prefix.length));
      if (suffix != null && suffix >= sequence) sequence = suffix + 1;
    }
    return '$prefix${sequence.toString().padLeft(6, '0')}';
  }

  String nextExpenseId(DateTime timestamp) {
    final prefix = 'expense-${timestamp.microsecondsSinceEpoch}-';
    var sequence = 0;
    // Deleted expenses stay in the list so their sequence numbers are reused.
    for (final expense in expenses) {
      if (!expense.id.startsWith(prefix)) continue;
      final suffix = int.tryParse(expense.id.substring(prefix.length));
      if (suffix != null && suffix >= sequence) sequence = suffix + 1;
    }
    return '$prefix${sequence.toString().padLeft(6, '0')}';
  }

  ResourceLedger saveCapture(ResourceRecord record) {
    if (record.note.trim().isNotEmpty) return upsert(record);
    return ResourceLedger._(
      [
        for (final item in records)
          if (item.date != record.date || item.note.trim().isNotEmpty) item,
        record,
      ],
      syncedTrend,
      expenses,
    );
  }

  ResourceLedger upsert(ResourceRecord record) => ResourceLedger._(
    [
      for (final item in records)
        if (item.id != record.id) item,
      record,
    ],
    syncedTrend,
    expenses,
  );

  ResourceLedger saveExpense(ResourceExpense expense) =>
      ResourceLedger._(records, syncedTrend, [
        for (final item in expenses)
          if (item.id != expense.id) item,
        expense,
      ]);

  /// Marks an expense as deleted while keeping the tombstone for sync.
  ResourceLedger removeExpense(String id, DateTime timestamp) {
    final expense = expenseById(id);
    if (expense == null || expense.deleted) return this;
    return saveExpense(expense.asDeleted(timestamp));
  }

  ResourceLedger syncLatest(ResourceRecord? peer) {
    if (peer == null) return this;
    final local = latest;
    if (local != null) {
      final order = _compareRecords(peer, local);
      if (order < 0) return this;
      if (order == 0 && !peer.savedAt.isAfter(local.savedAt)) {
        if (peer.savedAt.isAtSameMomentAs(local.savedAt) &&
            (peer.inventory != local.inventory ||
                peer.note != local.note ||
                peer.originiumUse != local.originiumUse)) {
          throw StateError('两端同一笔记录的内容不同，请在要保留的一端重新保存后再同步。');
        }
        return this;
      }
    }
    return remove(peer.id).saveCapture(peer);
  }

  ResourceLedger withSyncedTrend(List<ResourceRecord>? peer) {
    if (peer == null) return this;
    final ordered = peer.toList()..sort(_compareRecords);
    if (ordered.length == syncedTrend.length) {
      var same = true;
      for (var i = 0; i < ordered.length; i++) {
        final previous = syncedTrend[i];
        final next = ordered[i];
        if (_compareRecords(previous, next) != 0 ||
            previous.savedAt != next.savedAt ||
            previous.inventory != next.inventory) {
          same = false;
          break;
        }
      }
      if (same) return this;
    }
    return ResourceLedger._(records, ordered, expenses);
  }

  /// Merges expenses by id. Older copies are kept; the most recently saved
  /// copy wins, and a delete is saved like any other edit so it can propagate.
  ResourceLedger syncExpenses(List<ResourceExpense>? peer) {
    if (peer == null || peer.isEmpty) return this;
    final merged = {for (final expense in expenses) expense.id: expense};
    var changed = false;
    for (final incoming in peer) {
      final current = merged[incoming.id];
      if (current == null) {
        merged[incoming.id] = incoming;
        changed = true;
        continue;
      }
      if (current == incoming) continue;
      if (incoming.savedAt.isAfter(current.savedAt)) {
        merged[incoming.id] = incoming;
        changed = true;
      } else if (incoming.savedAt.isAtSameMomentAs(current.savedAt)) {
        throw StateError('两端同一笔支出记录内容不同，请在要保留的一端重新保存后再同步。');
      }
    }
    if (!changed) return this;
    return ResourceLedger._(records, syncedTrend, merged.values);
  }

  ResourceLedger remove(String id) => ResourceLedger._(
    records.where((item) => item.id != id),
    syncedTrend,
    expenses,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'records': records.map((item) => item.toJson()).toList(),
    if (syncedTrend.isNotEmpty)
      'syncedTrend': syncedTrend.map((item) => item.toJson()).toList(),
    if (expenses.isNotEmpty)
      'expenses': expenses.map((item) => item.toJson()).toList(),
  };

  factory ResourceLedger.fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('数据版本或格式不受支持');
    }
    final version = json['schemaVersion'];
    if (version is! int ||
        version < 1 ||
        version > schemaVersion ||
        json['records'] is! List) {
      throw const FormatException('数据版本或格式不受支持');
    }
    final legacy = version == 1;
    final trend = json['syncedTrend'];
    final expenses = version >= 3 && json.containsKey('expenses')
        ? decodeExpenses(json['expenses'])
        : const <ResourceExpense>[];
    return ResourceLedger._(
      [
        for (final item in json['records'] as List)
          if (item is Map<String, dynamic>)
            ResourceRecord.fromJson(item, legacy: legacy)
          else
            throw const FormatException('记录格式无效'),
      ],
      trend == null ? const [] : decodeTrendSummaries(trend),
      expenses,
    );
  }
}

List<ResourceRecord> decodeTrendSummaries(dynamic data) {
  if (data is! List) throw const FormatException('日汇总格式无效');
  final records = <ResourceRecord>[];
  final dates = <String>{};
  for (final item in data) {
    if (item is! Map<String, dynamic>) throw const FormatException('日汇总格式无效');
    final record = ResourceRecord.fromJson(item);
    if (!record.includedInTrend ||
        record.note.isNotEmpty ||
        !dates.add(dateKey(record.date))) {
      throw const FormatException('日汇总格式无效');
    }
    records.add(record);
  }
  return records;
}

List<ResourceExpense> decodeExpenses(dynamic data) {
  if (data is! List) throw const FormatException('支出记录格式无效');
  final expenses = <ResourceExpense>[];
  final ids = <String>{};
  for (final item in data) {
    if (item is! Map<String, dynamic>) {
      throw const FormatException('支出记录格式无效');
    }
    final expense = ResourceExpense.fromJson(item);
    if (!ids.add(expense.id)) {
      throw const FormatException('存在重复的支出编号');
    }
    expenses.add(expense);
  }
  return expenses;
}

enum TrendMode {
  /// Actual gain and recorded expense shown side by side.
  both,

  /// Absolute balance per day.
  balance,
}

class TrendPoint {
  const TrendPoint({
    required this.date,
    required this.value,
    this.previousDate,
    this.expense = 0,
  });
  final DateTime date;
  final DateTime? previousDate;

  /// Actual gain (net change plus recorded expenses) for [TrendMode.both].
  final int value;

  /// Recorded expenses inside this interval.
  final int expense;
  int get intervalDays =>
      previousDate == null ? 0 : daysBetween(previousDate!, date);
}

List<TrendPoint> buildTrend(
  ResourceLedger ledger,
  ResourceKind kind,
  TrendMode mode, {
  DateTime? today,
  int rangeDays = 0,
}) {
  final daily = ledger.trendDailyRecords;
  final records = today == null
      ? daily
      : daily.where((record) {
          final age = daysBetween(record.date, today);
          return age >= 0 && (rangeDays == 0 || age < rangeDays);
        }).toList();
  if (mode == TrendMode.balance) {
    return [
      for (final record in records)
        TrendPoint(date: record.date, value: kind.valueOf(record.inventory)),
    ];
  }
  return [
    for (var i = 1; i < records.length; i++)
      TrendPoint(
        date: records[i].date,
        previousDate: records[i - 1].date,
        value:
            kind.valueOf(records[i].inventory) -
            kind.valueOf(records[i - 1].inventory) +
            ledger.expenseTotal(records[i - 1].date, records[i].date, kind),
        expense: ledger.expenseTotal(
          records[i - 1].date,
          records[i].date,
          kind,
        ),
      ),
  ];
}
