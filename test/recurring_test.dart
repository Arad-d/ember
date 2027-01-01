import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ember/models.dart';
import 'package:ember/recurring.dart';
import 'package:ember/store.dart';

const templateId = '6f1c2a3e-1111-4a2b-8c3d-000000000001';
const otherId = '6f1c2a3e-1111-4a2b-8c3d-000000000002';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

RecurringTemplate template({
  String id = templateId,
  int day = 31,
  DateTime? start,
  String kind = 'bill',
  String accountId = 'bank',
  bool active = true,
  List<DateTime> skipped = const [],
}) => RecurringTemplate(
  id: id,
  title: 'Rent',
  category: 'Home',
  accountId: accountId,
  amount: 1000,
  kind: kind,
  dayOfMonth: day,
  startDate: start ?? d(2026, 1, 1),
  active: active,
  skipped: skipped,
);

DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

Future<LedgerStore> demoStore() async {
  final store = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
  addTearDown(store.dispose);
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('occurrences', () {
    test('clamps day 31 to Feb 28 in a common year', () {
      final dates = occurrences(
        template(start: d(2026, 12, 1)),
        d(2027, 1, 1),
      ).map((r) => r.dueDate);
      expect(dates, containsAll([d(2027, 1, 31), d(2027, 2, 28)]));
    });

    test('clamps day 31 to Feb 29 in a leap year', () {
      final dates = occurrences(
        template(start: d(2027, 12, 1)),
        d(2028, 1, 1),
      ).map((r) => r.dueDate);
      expect(dates, containsAll([d(2028, 1, 31), d(2028, 2, 29)]));
    });

    test('skips dates before today and before the start date', () {
      final past = occurrences(
        template(day: 10, start: d(2026, 1, 1)),
        d(2027, 1, 15),
      ).map((r) => r.dueDate);
      expect(past, isNot(contains(d(2027, 1, 10))));
      expect(past, contains(d(2027, 2, 10)));

      final early = occurrences(
        template(day: 5, start: d(2027, 3, 1)),
        d(2027, 1, 1),
        horizonDays: 90,
      ).map((r) => r.dueDate);
      expect(early, isNot(contains(d(2027, 2, 5))));
      expect(early, contains(d(2027, 3, 5)));
    });

    test('skipped dates are left out and survive JSON', () {
      final t = template(day: 10, start: d(2026, 1, 1), skipped: [d(2027, 2, 10)]);
      expect(RecurringTemplate.fromJson(t.toJson()).skipped, [d(2027, 2, 10)]);
      final dates = occurrences(t, d(2027, 1, 15)).map((r) => r.dueDate);
      expect(dates, isNot(contains(d(2027, 2, 10))));
      expect(dates, contains(d(2027, 3, 10)));
    });

    test('ids are stable across calls and differ by date', () {
      final t = template(day: 10, start: d(2026, 1, 1));
      final first = occurrences(t, d(2027, 1, 1));
      final again = occurrences(t, d(2027, 1, 1));
      expect(first.map((r) => r.id).toList(), again.map((r) => r.id).toList());
      final later = occurrences(t, d(2027, 1, 15));
      String idOn(List items, DateTime day) =>
          items.firstWhere((r) => r.dueDate == day).id;
      expect(idOn(first, d(2027, 2, 10)), idOn(later, d(2027, 2, 10)));
      expect(idOn(first, d(2027, 1, 10)), isNot(idOn(first, d(2027, 2, 10))));
    });
  });

  group('recurring store', () {
    // Holds the read_ledger reload open so the test sees the state between
    // the successful cloud write and the reload.
    Future<(LedgerStore, Completer<http.Response>, List<http.Request>)>
    connectedStore() async {
      final reload = Completer<http.Response>();
      final requests = <http.Request>[];
      final store = LedgerStore(
        await SharedPreferences.getInstance(),
        client: MockClient((r) {
          requests.add(r);
          if (r.url.path.endsWith('read_ledger')) return reload.future;
          return Future.value(http.Response('[]', 201));
        }),
      );
      addTearDown(store.dispose);
      store.loadDemo();
      store.url = 'https://example.supabase.co';
      store.key = 'public';
      store.userId = 'owner';
      store.access = 'access';
      store.expires = DateTime.now().add(const Duration(hours: 1));
      return (store, reload, requests);
    }

    Future<void> waitForReload(List<http.Request> requests) async {
      while (!requests.any((r) => r.url.path.endsWith('read_ledger'))) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    }

    test('connected stopTemplate updates the list as soon as the write succeeds', () async {
      final (store, reload, requests) = await connectedStore();
      store.templates = [template()];
      final stop = store.stopTemplate(templateId);
      await waitForReload(requests);
      expect(store.templates.single.active, isFalse);
      reload.complete(http.Response('{"accounts":[],"entries":[]}', 200));
      await stop;
    });

    test('connected saveTemplate updates the list as soon as the write succeeds', () async {
      final (store, reload, requests) = await connectedStore();
      final save = store.saveTemplate(template(day: 20));
      await waitForReload(requests);
      expect(store.templates.single.dayOfMonth, 20);
      reload.complete(http.Response('{"accounts":[],"entries":[]}', 200));
      await save;
    });

    test('removeAccount refuses an account used by an active template', () async {
      final store = await demoStore();
      store.accounts = [
        ...store.accounts,
        Account(id: 'side', name: 'Side', kind: 'Cash', opening: 0),
      ];
      store.templates = [template(accountId: 'side')];
      await expectLater(store.removeAccount('side'), throwsException);
      expect(store.accounts.any((a) => a.id == 'side'), isTrue);
    });

    test('removeAccount also refuses an account used by a stopped template', () async {
      final store = await demoStore();
      store.accounts = [
        ...store.accounts,
        Account(id: 'side', name: 'Side', kind: 'Cash', opening: 0),
      ];
      store.templates = [template(accountId: 'side', active: false)];
      await expectLater(store.removeAccount('side'), throwsException);
      expect(store.accounts.any((a) => a.id == 'side'), isTrue);
    });

    test('stopTemplate removes future unpaid rows only', () async {
      final store = await demoStore();
      // Day = today's day-of-month, so the first occurrence is today.
      final t = template(day: DateTime.now().day, start: d(2026, 1, 1));
      await store.saveTemplate(t);
      final mine = store.reminders.where(
        (r) => r.id == occurrenceId(t.id, r.dueDate),
      );
      expect(mine.length, greaterThan(1));
      await store.payReminder(mine.first.id, DateTime.now());

      await store.stopTemplate(t.id);

      expect(store.templates.single.active, isFalse);
      final left = store.reminders.where(
        (r) => r.id == occurrenceId(t.id, r.dueDate),
      );
      expect(left.map((r) => r.paid).toList(), [true]);
      expect(store.reminders.any((r) => r.id == 'demo-loan'), isTrue);
    });

    test(
      'sync adds each occurrence once and routes income separately',
      () async {
        final store = await demoStore();
        final t = template(id: otherId, day: 20, kind: 'income');
        await store.saveTemplate(t);
        final ids = occurrences(t, DateTime.now()).map((r) => r.id).toList();
        expect(store.expectedIncome.map((r) => r.id), containsAll(ids));
        expect(store.reminders.where((r) => ids.contains(r.id)), isEmpty);

        final count = store.expectedIncome.length;
        await store.syncTemplates();
        expect(store.expectedIncome.length, count);
      },
    );

    test('sign-in adds the generated items of active templates', () async {
      final requests = <http.Request>[];
      final store = LedgerStore(
        await SharedPreferences.getInstance(),
        client: MockClient((r) async {
          requests.add(r);
          if (r.url.path.contains('/auth/')) {
            return http.Response(
              jsonEncode({
                'access_token': 'access',
                'refresh_token': 'refresh',
                'expires_in': 3600,
                'user': {'id': 'owner', 'email': 'p@example.com'},
              }),
              200,
            );
          }
          if (r.url.path.endsWith('read_ledger')) {
            return http.Response(
              jsonEncode({
                'accounts': [],
                'entries': [],
                'templates': [template(day: today().day).toJson()],
              }),
              200,
            );
          }
          return http.Response('[]', 201);
        }),
      );
      store.url = 'https://example.supabase.co';
      store.key = 'public';
      await store.signIn('p@example.com', 'not-a-real-password');
      expect(
        requests.any((r) => r.url.path.endsWith('save_expense_reminder')),
        isTrue,
      );
      store.dispose();
    });

    test('skipOccurrence removes the generated row and records the date', () async {
      final store = await demoStore();
      final t = template(day: today().day, start: d(2026, 1, 1));
      await store.saveTemplate(t);
      final id = occurrenceId(t.id, today());
      expect(store.reminders.any((r) => r.id == id), isTrue);

      await store.skipOccurrence(t.id, today());

      expect(store.reminders.any((r) => r.id == id), isFalse);
      expect(store.templates.single.skipped, [today()]);
    });

    test('skipOccurrence refuses a paid row and changes nothing', () async {
      final store = await demoStore();
      final t = template(day: today().day, start: d(2026, 1, 1));
      await store.saveTemplate(t);
      final id = occurrenceId(t.id, today());
      await store.payReminder(id, DateTime.now());

      await expectLater(store.skipOccurrence(t.id, today()), throwsException);

      expect(store.templates.single.skipped, isEmpty);
      expect(store.reminders.any((r) => r.id == id), isTrue);
    });

    test('saveTemplate keeps the skipped dates', () async {
      final store = await demoStore();
      await store.saveTemplate(template(id: otherId, day: today().day));
      await store.skipOccurrence(otherId, today());

      await store.saveTemplate(template(id: otherId, day: today().day));

      expect(store.templates.single.skipped, [today()]);
      final id = occurrenceId(otherId, today());
      expect(store.reminders.any((r) => r.id == id), isFalse);
    });

    test('connected skipOccurrence writes the dates and deletes only the unpaid row', () async {
      final (store, reload, requests) = await connectedStore();
      final t = template(day: today().day, start: d(2026, 1, 1));
      store.templates = [t];
      store.reminders = occurrences(t, DateTime.now());
      final id = occurrenceId(t.id, today());

      final skip = store.skipOccurrence(t.id, today());
      await waitForReload(requests);

      final patch = requests.firstWhere((r) => r.method == 'PATCH');
      expect(jsonDecode(patch.body)['skipped'], [
        DateFormat('yyyy-MM-dd').format(today()),
      ]);
      final delete = requests.firstWhere((r) => r.method == 'DELETE');
      expect(delete.url.path, endsWith('/expense_reminders'));
      expect(delete.url.query, contains('id=eq.$id'));
      expect(delete.url.query, contains('paid_date=is.null'));
      expect(store.reminders.any((r) => r.id == id), isFalse);
      reload.complete(http.Response('{"accounts":[],"entries":[],"templates":[]}', 200));
      await skip;
    });

    test('demo JSON round trip keeps templates and their rows', () async {
      final store = await demoStore();
      final t = template(id: otherId, day: 20, kind: 'income');
      await store.saveTemplate(t);
      final rows = store.expectedIncome.where((r) => r.id != 'demo-payday');

      final reopened = LedgerStore(await SharedPreferences.getInstance())
        ..loadDemo();
      addTearDown(reopened.dispose);
      expect(reopened.templates.single.toJson(), t.toJson());
      expect(
        reopened.expectedIncome.where((r) => r.id != 'demo-payday').length,
        rows.length,
      );
    });
  });
}
