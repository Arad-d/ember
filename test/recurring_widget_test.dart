import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ember/main.dart';
import 'package:ember/models.dart';
import 'package:ember/recurring.dart';
import 'package:ember/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('EmberSans')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final width in [320.0, 390.0, 1440.0]) {
    testWidgets('Recurring create, edit and stop fit $width', (tester) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final dialogFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      // Generated bills share the title, so rows are found by template id.
      var id = '';
      Finder row() => find.byKey(ValueKey('recurring-$id'));
      Finder rowMenu() => find.descendant(
        of: row(),
        matching: find.byType(PopupMenuButton<String>),
      );

      // Create: the form must lay out without overflow at this width.
      await tester.ensureVisible(find.text('Add recurring'));
      await tester.tap(find.text('Add recurring'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.enterText(dialogFields.at(0), 'Gym membership');
      await tester.enterText(dialogFields.at(1), '12000000');
      await tester.enterText(dialogFields.at(2), '5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      id = s.templates.firstWhere((x) => x.title == 'Gym membership').id;
      final created = s.templates.firstWhere((x) => x.id == id);
      expect(created.amount, 12000000);
      expect(created.dayOfMonth, 5);
      expect(created.kind, 'bill');
      expect(created.active, true);
      expect(row(), findsOneWidget);

      // Edit: change the name and day.
      await tester.ensureVisible(row());
      await tester.tap(rowMenu());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.enterText(dialogFields.at(0), 'Gym plus');
      await tester.enterText(dialogFields.at(2), '7');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final edited = s.templates.firstWhere((x) => x.id == id);
      expect(edited.title, 'Gym plus');
      expect(edited.dayOfMonth, 7);
      expect(row(), findsOneWidget);

      // Stop: the row stays, shows as stopped, and loses its actions.
      await tester.ensureVisible(row());
      await tester.tap(rowMenu());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Stop'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(s.templates.firstWhere((x) => x.id == id).active, false);
      expect(
        find.descendant(of: row(), matching: find.textContaining('Stopped')),
        findsOneWidget,
      );
      // A stopped item offers only Delete.
      expect(rowMenu(), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Generated recurring income keeps Edit and Delete hidden at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = '6f1d2c3e-4b5a-4c6d-8e9f-0a1b2c3d4e5f';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Side pay',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      // The generated row is keyed by its occurrence id, not its title.
      final gen = s.expectedIncome.firstWhere((i) => i.title == 'Side pay');
      final row = find.byKey(ValueKey('income-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Only Record received and Stop: Remove and Edit would not stick.
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(
          of: row,
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Record received'),
        findsOneWidget,
      );
      expect(find.widgetWithText(PopupMenuItem<String>, 'Edit'), findsNothing);
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Delete'),
        findsNothing,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
        findsOneWidget,
      );

      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Stop'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(s.templates.firstWhere((t) => t.id == id).active, false);

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Generated recurring bill offers only Stop at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = '1b2c3d4e-5f60-4a7b-8c9d-0e1f2a3b4c5d';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Generated bill test',
          category: 'Bills',
          accountId: s.accounts.first.id,
          amount: 90000,
          kind: 'bill',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.reminders.firstWhere(
        (r) => r.title == 'Generated bill test',
      );
      final row = find.byKey(ValueKey('bill-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Only Stop recurring: Edit, Postpone and Delete would not stick.
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(
          of: row,
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Add to calendar'),
        findsNothing,
      );
      expect(find.descendant(of: row, matching: find.text('Add to calendar')), findsNothing);
      expect(find.descendant(of: row, matching: find.text('Mark as paid')), findsOneWidget);
      expect(find.widgetWithText(PopupMenuItem<String>, 'Edit'), findsNothing);
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Postpone'),
        findsNothing,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Delete reminder'),
        findsNothing,
      );

      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Stop'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(s.templates.firstWhere((t) => t.id == id).active, false);
      // Stopped: nothing is left to offer, so the menu button is gone.
      expect(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Generated rows in the forecast sheet are not editable at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      // Due tomorrow, so both rows fall inside the forecast timeline.
      final day = DateTime.now().add(const Duration(days: 1)).day;
      for (final t in [
        (id: '2a3b4c5d-6e7f-4081-9293-a4b5c6d7e8f9', kind: 'bill'),
        (id: '3b4c5d6e-7f80-4192-a3b4-c5d6e7f8a9b0', kind: 'income'),
      ]) {
        await s.saveTemplate(
          RecurringTemplate(
            id: t.id,
            title: 'Tap test ${t.kind}',
            category: 'Work',
            accountId: s.accounts.first.id,
            amount: 50000,
            kind: t.kind,
            dayOfMonth: day,
            startDate: DateTime.now().subtract(const Duration(days: 1)),
          ),
        );
      }
      // A generated income that was due yesterday and never received is late.
      const lateId = '4c5d6e7f-8091-4a2b-b3c4-d5e6f7a8b9c0';
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      s.expectedIncome.add(
        ExpenseReminder(
          id: occurrenceId(lateId, yesterday),
          title: 'Tap test late',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          dueDate: yesterday,
        ),
      );
      await s.saveTemplate(
        RecurringTemplate(
          id: lateId,
          title: 'Tap test late',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: yesterday.day,
          startDate: yesterday.subtract(const Duration(days: 1)),
        ),
      );

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('View forecast'));
      await tester.tap(find.text('View forecast'));
      await tester.pumpAndSettle();
      // Sheet rows sit on top of the timeline, so the sheet's tile is the last match.
      Finder sheetTile(String title) => find
          .ancestor(of: find.text(title), matching: find.byType(ListTile))
          .last;
      for (final title in ['Tap test bill', 'Tap test income']) {
        final timeline = find.ancestor(
          of: find.text(title),
          matching: find.byWidgetPredicate(
            (w) => w is ListTile && w.onTap != null,
          ),
        );
        await tester.ensureVisible(timeline.first);
        await tester.tap(timeline.first);
        await tester.pumpAndSettle();
        expect(
          tester.widget<ListTile>(sheetTile(title)).onTap,
          isNull,
        );
        expect(
          find.descendant(
            of: sheetTile(title),
            matching: find.byIcon(Icons.edit_outlined),
          ),
          findsNothing,
        );
        Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
        await tester.pumpAndSettle();
      }
      // The late generated income is listed in the sheet, with no tap or pencil.
      final timelineBill = find.ancestor(
        of: find.text('Tap test bill'),
        matching: find.byWidgetPredicate(
          (w) => w is ListTile && w.onTap != null,
        ),
      );
      await tester.ensureVisible(timelineBill.first);
      await tester.tap(timelineBill.first);
      await tester.pumpAndSettle();
      final late = sheetTile('Tap test late');
      expect(late, findsOneWidget);
      expect(tester.widget<ListTile>(late).onTap, isNull);
      expect(
        find.descendant(of: late, matching: find.byIcon(Icons.edit_outlined)),
        findsNothing,
      );
      Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Recurring section says when items are added at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Recurring'));
      expect(
        find.text(
          'Items are added when you open the app, so open it at least once a month.',
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Generated income keeps Record received and Stop at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = '5d6e7f80-9102-4b3c-8d4e-f5a6b7c8d9e0';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Stipend test',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.expectedIncome.firstWhere((i) => i.title == 'Stipend test');
      final row = find.byKey(ValueKey('income-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsNWidgets(3));
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Record received'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
        findsOneWidget,
      );

      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No new items will be added. Unpaid items from this entry dated today or later are removed. Paid and overdue items stay.',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(s.templates.firstWhere((t) => t.id == id).active, true);

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Receiving generated income records one transaction at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = '6e7f8091-a213-4c4d-9e5f-a6b7c8d9e0f1';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Receipt test',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.expectedIncome.firstWhere((i) => i.title == 'Receipt test');
      final row = find.byKey(ValueKey('income-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Record received'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Record income'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(s.expectedIncome.where((i) => i.id == gen.id).single.paid, true);
      expect(s.entries.where((e) => e.id == gen.id), hasLength(1));
      // Sync must not generate the received occurrence again.
      await s.saveTemplate(s.templates.firstWhere((t) => t.id == id));
      expect(s.expectedIncome.where((i) => i.id == gen.id), hasLength(1));
      expect(s.entries.where((e) => e.id == gen.id), hasLength(1));

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Past-due generated income from a stopped template offers Record received at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = '7f8091a2-b324-4d5e-8f60-b7c8d9e0f1a2';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Overdue test',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 3)),
        ),
      );
      // Due yesterday and never received, so it is late.
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final late = ExpenseReminder(
        id: occurrenceId(id, yesterday),
        title: 'Overdue test',
        category: 'Work',
        accountId: s.accounts.first.id,
        amount: 50000,
        dueDate: yesterday,
      );
      s.expectedIncome.add(late);
      await s.stopTemplate(id);
      final row = find.byKey(ValueKey('income-${late.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsNWidgets(2));
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Record received'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Skip this one'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Generated bill offers Skip this one and Stop recurring at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = '8a9b0c1d-e2f3-4a5b-8c6d-e7f8a9b0c1d2';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Skip bill test',
          category: 'Bills',
          accountId: s.accounts.first.id,
          amount: 90000,
          kind: 'bill',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.reminders.firstWhere((r) => r.title == 'Skip bill test');
      final row = find.byKey(ValueKey('bill-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsNWidgets(2));
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Skip this one'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
        findsOneWidget,
      );
      expect(find.widgetWithText(PopupMenuItem<String>, 'Edit'), findsNothing);
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Delete reminder'),
        findsNothing,
      );

      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Skip this one'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Only this date is removed. The series continues.'),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(s.reminders.any((r) => r.id == gen.id), true);

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Skipping a generated bill removes only that date at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = '9b0c1d2e-f3a4-4b5c-9d7e-f8a9b0c1d2e3';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Skip run test',
          category: 'Bills',
          accountId: s.accounts.first.id,
          amount: 90000,
          kind: 'bill',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.reminders.firstWhere((r) => r.title == 'Skip run test');
      final row = find.byKey(ValueKey('bill-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Skip this one'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Skip'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(s.reminders.any((r) => r.id == gen.id), false);
      // Sync must not bring the skipped date back; later dates stay.
      await s.saveTemplate(s.templates.firstWhere((t) => t.id == id));
      expect(s.reminders.any((r) => r.id == gen.id), false);
      expect(
        s.reminders.where((r) => r.title == 'Skip run test'),
        isNotEmpty,
      );

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Stopped template offers only Skip this one for an unpaid past-due bill at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = 'ac1d2e3f-a4b5-4c6d-8e7f-a9b0c1d2e3f4';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Skip stopped test',
          category: 'Bills',
          accountId: s.accounts.first.id,
          amount: 90000,
          kind: 'bill',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 3)),
        ),
      );
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final late = ExpenseReminder(
        id: occurrenceId(id, yesterday),
        title: 'Skip stopped test',
        category: 'Bills',
        accountId: s.accounts.first.id,
        amount: 90000,
        dueDate: yesterday,
      );
      s.reminders.add(late);
      await s.stopTemplate(id);
      final row = find.byKey(ValueKey('bill-${late.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsOneWidget);
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Skip this one'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Generated income offers Record received, Skip this one and Stop recurring at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = 'bd2e3f4a-b5c6-4d7e-9f8a-b0c1d2e3f4a5';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Skip income test',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.expectedIncome.firstWhere((i) => i.title == 'Skip income test');
      final row = find.byKey(ValueKey('income-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsNWidgets(3));
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Record received'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Skip this one'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Stop recurring'),
        findsOneWidget,
      );
      expect(find.widgetWithText(PopupMenuItem<String>, 'Edit'), findsNothing);
      expect(find.widgetWithText(PopupMenuItem<String>, 'Delete'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Skipping generated income removes only that date at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = 'ce3f4a5b-c6d7-4e8f-8a9b-c1d2e3f4a5b6';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Skip pay test',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.expectedIncome.firstWhere((i) => i.title == 'Skip pay test');
      final row = find.byKey(ValueKey('income-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Skip this one'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Skip'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(s.expectedIncome.any((i) => i.id == gen.id), false);
      await s.saveTemplate(s.templates.firstWhere((t) => t.id == id));
      expect(s.expectedIncome.any((i) => i.id == gen.id), false);
      expect(
        s.expectedIncome.where((i) => i.title == 'Skip pay test'),
        isNotEmpty,
      );

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Receive dialog for generated income mentions Skip this one at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = 'df4a5b6c-d7e8-4f9a-9b0c-d2e3f4a5b6c7';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Receive hint test',
          category: 'Work',
          accountId: s.accounts.first.id,
          amount: 50000,
          kind: 'income',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final gen = s.expectedIncome.firstWhere((i) => i.title == 'Receive hint test');
      final row = find.byKey(ValueKey('income-${gen.id}'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Record received'),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('use Skip this one instead'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Stopped recurring item can be deleted at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final s = LedgerStore(await SharedPreferences.getInstance())..loadDemo();
      const id = 'b1c2d3e4-f5a6-4b7c-8d9e-0f1a2b3c4d5e';
      await s.saveTemplate(
        RecurringTemplate(
          id: id,
          title: 'Delete row test',
          category: 'Bills',
          accountId: s.accounts.first.id,
          amount: 90000,
          kind: 'bill',
          dayOfMonth: 28,
          startDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      await s.stopTemplate(id);
      final row = find.byKey(ValueKey('recurring-$id'));

      await tester.pumpWidget(EmberApp(store: s, initialPage: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      await tester.tap(
        find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
      );
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(PopupMenuItem<String>, 'Delete'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Delete'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Paid and overdue items stay.'),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(s.templates.any((t) => t.id == id), false);
      expect(row, findsNothing);

      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }
}
