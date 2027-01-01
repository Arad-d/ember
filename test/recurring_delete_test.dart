import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ember/models.dart';
import 'package:ember/recurring.dart';
import 'package:ember/store.dart';

/// In-memory stand-in for the Supabase REST endpoints the store calls.
class FakeServer {
  FakeServer(this.state);
  final Map<String, List<dynamic>> state;
  final requests = <http.Request>[];
  String? failPath;
  int failStatus = 500;
  late final MockClient client = MockClient(_handle);

  Future<http.Response> _handle(http.Request r) async {
    requests.add(r);
    final path = r.url.path;
    if (failPath != null && path.endsWith(failPath!)) {
      return http.Response('{}', failStatus);
    }
    if (path.endsWith('rpc/read_ledger')) {
      return http.Response(jsonEncode(state), 200);
    }
    final body = r.body.isEmpty ? null : jsonDecode(r.body) as Map;
    final id = RegExp(r'id=eq\.([^&]+)').firstMatch(r.url.query)?.group(1);
    final last = path.split('/').last;
    void upsert(String list, Map row) {
      state[list] = [
        ...state[list]!.where((x) => x['id'] != row['id']),
        row,
      ];
    }

    if (last == 'save_recurring_template') {
      upsert('templates', body!['payload'] as Map);
    } else if (last == 'save_expense_reminder') {
      upsert('reminders', body!['payload'] as Map);
    } else if (last == 'save_expected_income') {
      upsert('expected_income', body!['payload'] as Map);
    } else if (r.method == 'POST' && last == 'accounts') {
      upsert('accounts', body!);
    } else if (r.method == 'PATCH') {
      final list = _table(last);
      state[list] = [
        for (final x in state[list]!)
          x['id'] == id ? {...x as Map, ...body!} : x,
      ];
    } else if (r.method == 'DELETE') {
      final list = _table(last);
      final ids = _ids(r.url.query);
      state[list] = state[list]!.where((x) => !ids.contains(x['id'])).toList();
    }
    return http.Response('', 204);
  }

  /// Ids named by an `id=eq.x` or `id=in.(x,y)` filter.
  static Set<String> _ids(String query) {
    final list = RegExp(r'id=in\.\(([^)]*)\)').firstMatch(query);
    if (list != null) return list.group(1)!.split(',').toSet();
    final one = RegExp(r'id=eq\.([^&]+)').firstMatch(query);
    return {if (one != null) one.group(1)!};
  }

  static String _table(String path) => switch (path) {
    'recurring_templates' => 'templates',
    'expense_reminders' => 'reminders',
    _ => path,
  };
}

RecurringTemplate _item(String accountId) => RecurringTemplate(
  id: '11111111-2222-4333-8444-555555555555',
  title: 'Gym delete test',
  category: 'Bills',
  accountId: accountId,
  amount: 120000,
  kind: 'bill',
  dayOfMonth: 5,
  startDate: DateTime.now().subtract(const Duration(days: 1)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Demo: stop, delete the stopped item, then delete its account', () async {
    final store = LedgerStore(await SharedPreferences.getInstance())
      ..loadDemo();
    addTearDown(store.dispose);
    await store.addAccount(
      const Account(id: 'gym-acct', name: 'Gym account', kind: 'Bank', opening: 0),
    );
    await store.saveTemplate(_item('gym-acct'));
    await store.stopTemplate(_item('gym-acct').id);
    await store.removeTemplate(_item('gym-acct').id);
    expect(store.templates.any((t) => t.id == _item('gym-acct').id), false);

    await store.removeAccount('gym-acct');
    expect(store.accounts.any((a) => a.id == 'gym-acct'), false);
  });

  test('Demo: an active item cannot be deleted', () async {
    final store = LedgerStore(await SharedPreferences.getInstance())
      ..loadDemo();
    addTearDown(store.dispose);
    await store.addAccount(
      const Account(id: 'gym-acct', name: 'Gym account', kind: 'Bank', opening: 0),
    );
    await store.saveTemplate(_item('gym-acct'));
    await expectLater(
      store.removeTemplate(_item('gym-acct').id),
      throwsA(isA<Exception>()),
    );
    expect(store.templates.any((t) => t.id == _item('gym-acct').id), true);
  });

  test('Connected: stop, delete and delete the account through the server', () async {
    final prefs = await SharedPreferences.getInstance();
    final demo = LedgerStore(prefs)..loadDemo();
    final server = FakeServer({
      'accounts': [
        const Account(id: 'gym-acct', name: 'Gym account', kind: 'Bank', opening: 0),
      ].map((a) => a.toJson()).toList(),
      'entries': <dynamic>[],
      'reminders': <dynamic>[],
      'expected_income': <dynamic>[],
      'savings_goals': <dynamic>[],
      'templates': <dynamic>[],
      'plan_settings': <dynamic>[],
    });
    final store = LedgerStore(prefs, client: server.client);
    addTearDown(() {
      store.dispose();
      demo.dispose();
    });
    store
      ..url = 'https://example.supabase.co'
      ..key = 'public'
      ..userId = 'owner'
      ..access = 'access'
      ..expires = DateTime.now().add(const Duration(hours: 1));
    await store.reload();

    await store.saveTemplate(_item('gym-acct'));
    await store.stopTemplate(_item('gym-acct').id);
    await store.removeTemplate(_item('gym-acct').id);
    expect(
      server.requests.any(
        (r) =>
            r.method == 'DELETE' &&
            r.url.path.endsWith('recurring_templates') &&
            r.url.query.contains('id=eq.${_item('gym-acct').id}') &&
            r.url.query.contains('user_id=eq.owner'),
      ),
      true,
    );
    expect(server.state['templates'], isEmpty);
    expect(store.templates, isEmpty);

    await store.removeAccount('gym-acct');
    expect(server.state['accounts'], isEmpty);
    expect(store.accounts.any((a) => a.id == 'gym-acct'), false);
  });

  test('Connected: a failed delete keeps the item locally', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = FakeServer({
      'accounts': [
        const Account(id: 'gym-acct', name: 'Gym account', kind: 'Bank', opening: 0).toJson(),
      ],
      'entries': <dynamic>[],
      'reminders': <dynamic>[],
      'expected_income': <dynamic>[],
      'savings_goals': <dynamic>[],
      'templates': <dynamic>[],
      'plan_settings': <dynamic>[],
    });
    final store = LedgerStore(prefs, client: server.client);
    addTearDown(store.dispose);
    store
      ..url = 'https://example.supabase.co'
      ..key = 'public'
      ..userId = 'owner'
      ..access = 'access'
      ..expires = DateTime.now().add(const Duration(hours: 1));
    await store.reload();
    await store.saveTemplate(_item('gym-acct'));
    await store.stopTemplate(_item('gym-acct').id);

    server.failPath = 'recurring_templates';
    server.failStatus = 500;
    await expectLater(
      store.removeTemplate(_item('gym-acct').id),
      throwsA(isA<Exception>()),
    );
    expect(store.templates.any((t) => t.id == _item('gym-acct').id), true);
  });

  test('Connected: a missing migration names the migration, not schema.sql', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = FakeServer({
      'accounts': [
        const Account(id: 'gym-acct', name: 'Gym account', kind: 'Bank', opening: 0).toJson(),
      ],
      'entries': <dynamic>[],
      'reminders': <dynamic>[],
      'expected_income': <dynamic>[],
      'savings_goals': <dynamic>[],
      'templates': <dynamic>[],
      'plan_settings': <dynamic>[],
    });
    final store = LedgerStore(prefs, client: server.client);
    addTearDown(store.dispose);
    store
      ..url = 'https://example.supabase.co'
      ..key = 'public'
      ..userId = 'owner'
      ..access = 'access'
      ..expires = DateTime.now().add(const Duration(hours: 1));
    await store.reload();

    server.failPath = 'save_recurring_template';
    server.failStatus = 404;
    await expectLater(
      store.saveTemplate(_item('gym-acct')),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          allOf(
            contains('20270101120000_recurring_templates.sql'),
            isNot(contains('schema.sql')),
          ),
        ),
      ),
    );
  });
}
