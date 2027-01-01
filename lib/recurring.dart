import 'dart:math' show min;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'forecast.dart';
import 'models.dart';

/// A monthly bill ('bill') or income ('income') that repeats on [dayOfMonth].
class RecurringTemplate {
  final String id, title, category, accountId, kind;
  final int amount, dayOfMonth;
  final DateTime startDate;
  final bool active;
  /// Due dates the user chose to skip; no row is generated for them.
  final List<DateTime> skipped;
  const RecurringTemplate({
    required this.id,
    required this.title,
    required this.category,
    required this.accountId,
    required this.amount,
    required this.kind,
    required this.dayOfMonth,
    required this.startDate,
    this.active = true,
    this.skipped = const [],
  });
  RecurringTemplate withSkipped(List<DateTime> dates) => RecurringTemplate(
    id: id,
    title: title,
    category: category,
    accountId: accountId,
    amount: amount,
    kind: kind,
    dayOfMonth: dayOfMonth,
    startDate: startDate,
    active: active,
    skipped: dates,
  );
  factory RecurringTemplate.fromJson(Map<String, dynamic> j) =>
      RecurringTemplate(
        id: j['id'],
        title: j['title'],
        category: j['category'],
        accountId: j['account_id'],
        amount: (j['amount'] as num).toInt(),
        kind: j['kind'],
        dayOfMonth: (j['day_of_month'] as num).toInt(),
        startDate: DateTime.parse(j['start_date']),
        active: j['active'] ?? true,
        skipped: [
          for (final s in (j['skipped'] as List? ?? [])) DateTime.parse(s),
        ],
      );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'account_id': accountId,
    'amount': amount,
    'kind': kind,
    'day_of_month': dayOfMonth,
    'start_date': DateFormat('yyyy-MM-dd').format(startDate),
    'active': active,
    'skipped': [for (final s in skipped) DateFormat('yyyy-MM-dd').format(s)],
  };
}

/// Dated items for [t] from [today] through [today] + [horizonDays].
/// Past dates and dates before the template's start are skipped; a day past
/// the end of a short month is clamped to that month's last day. The id is a
/// v5 uuid of the template id and the date, so the same occurrence keeps its id.
List<ExpenseReminder> occurrences(
  RecurringTemplate t,
  DateTime today, {
  int horizonDays = 60,
}) {
  final start = calendarDay(today);
  final end = DateTime(start.year, start.month, start.day + horizonDays);
  final from = calendarDay(t.startDate);
  final items = <ExpenseReminder>[];
  for (var k = 0; ; k++) {
    final firstOfMonth = DateTime(start.year, start.month + k, 1);
    if (firstOfMonth.isAfter(end)) break;
    final lastDay = DateTime(firstOfMonth.year, firstOfMonth.month + 1, 0).day;
    final due = DateTime(
      firstOfMonth.year,
      firstOfMonth.month,
      min(t.dayOfMonth, lastDay),
    );
    if (due.isBefore(start) || due.isAfter(end) || due.isBefore(from)) continue;
    if (t.skipped.any((s) => calendarDay(s) == due)) continue;
    items.add(
      ExpenseReminder(
        id: occurrenceId(t.id, due),
        title: t.title,
        category: t.category,
        accountId: t.accountId,
        amount: t.amount,
        dueDate: due,
      ),
    );
  }
  return items;
}

String occurrenceId(String templateId, DateTime due) =>
    const Uuid().v5(templateId, DateFormat('yyyy-MM-dd').format(due));
