import 'preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models.dart';
import 'recurring.dart';
import 'amount_input.dart';
import 'store.dart';
import 'forecast.dart';
import 'forecast_explanation.dart';
import 'what_if.dart';
import 'what_if_page.dart';
import 'savings_goals_view.dart';

/// Confirms, then stops the template. Shared by the Plan tab and the bill card.
Future<void> confirmStopRecurring(
  BuildContext context,
  LedgerStore s,
  RecurringTemplate t,
) async {
  final stop =
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Stop ${t.title}?'),
          content: Text(
            'No new items will be added. Unpaid items from this entry dated today or later are removed. Paid and overdue items stay.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Stop'),
            ),
          ],
        ),
      ) ??
      false;
  if (stop) await s.stopTemplate(t.id);
}

/// Confirms, then skips one generated date. Shared by the Plan tab and the bill card.
Future<void> confirmSkipOccurrence(
  BuildContext context,
  LedgerStore s,
  RecurringTemplate t,
  DateTime dueDate,
) async {
  final skip =
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Skip ${t.title} on ${displayDate(context, dueDate)}?'),
          content: Text('Only this date is removed. The series continues.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Skip'),
            ),
          ],
        ),
      ) ??
      false;
  if (skip) await s.skipOccurrence(t.id, dueDate);
}

class PlanView extends StatefulWidget {
  const PlanView({
    super.key,
    required this.store,
    required this.currency,
    required this.bills,
    required this.addBill,
    required this.editBill,
    required this.openEntry,
    this.openAccounts,
  });
  final VoidCallback? openAccounts;
  final LedgerStore store;
  final String currency;
  final Widget bills;
  final VoidCallback addBill;
  final Future<void> Function(ExpenseReminder) editBill;
  final Future<void> Function(Entry) openEntry;
  @override
  State<PlanView> createState() => _PlanViewState();
}

CashForecast forecastFor(LedgerStore s, String currency) => CashForecast(
  accounts: s.accounts,
  entries: s.entries,
  bills: s.reminders,
  income: s.expectedIncome,
  currency: currency,
  settings: s.planSettings[currency] ?? PlanSettings(),
  now: DateTime.now(),
);

class ForecastSummary extends StatelessWidget {
  const ForecastSummary({
    super.key,
    required this.store,
    required this.currency,
    this.onOpen,
    this.onExplain,
  });
  final LedgerStore store;
  final String currency;
  final VoidCallback? onOpen;
  final VoidCallback? onExplain;
  @override
  Widget build(BuildContext context) {
    final f = forecastFor(store, currency);
    String money(int v) => '${currencyMoney(v, currency)} $currency';
    if (onOpen != null) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          contentPadding: EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          onTap: onOpen,
          title: Text(
            f.payday == null
                ? 'Plan the next 30 days'
                : 'Until payday · ${displayDate(context, f.end)}',
          ),
          subtitle: Text(
            '${f.accountIds.isEmpty ? "Choose forecast accounts" : "${money(f.available)} estimated available"}\n${store.syncError != null
                ? "Using last synced records"
                : f.lowest < f.reserve
                ? "Projected balance below your buffer"
                : "After planned bills and your buffer"}',
            style: TextStyle(fontSize: 14, height: 1.6),
          ),
          trailing: Icon(Icons.chevron_right),
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              f.payday == null
                  ? 'Next 30 days · add your payday'
                  : 'Until payday · ${displayDate(context, f.end)}',
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 16),
            Text(
              'Estimated available after bills',
              style: TextStyle(fontSize: 14),
            ),
            SizedBox(height: 6),
            Text(
              f.accountIds.isEmpty ? 'Choose accounts' : money(f.available),
              style: TextStyle(
                fontSize: onOpen == null ? 30 : 24,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 12),
            TextButton.icon(
              onPressed: onExplain,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              icon: Icon(Icons.info_outline, size: 18),
              label: Text(
                'Lowest balance: ${money(f.lowest)} · ${displayDate(context, f.lowestDate)}\nTap to see why',
                style: TextStyle(fontSize: 14, height: 1.5),
              ),
            ),
            if (f.lowest < f.reserve)
              Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Below your safety buffer by ${money(f.reserve - f.lowest)}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 14,
                  ),
                ),
              ),
            if (f.lateIncome > 0)
              Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  '${f.lateIncome} late income item(s) excluded. Update the date or record receipt.',
                  style: TextStyle(fontSize: 14),
                ),
              ),
            if (onOpen == null) ...[
              SizedBox(height: 10),
              Text(
                'Buffer: ${money(f.reserve)} · ${f.accountIds.length} accounts',
                style: TextStyle(fontSize: 14),
              ),
            ],
            SizedBox(height: 10),
            Text(
              'Estimate only. Unrecorded everyday spending is not included.',
              style: TextStyle(
                fontSize: 14,
                color: EmberPalette.of(context).muted,
                height: 1.5,
              ),
            ),
            if (store.syncError != null)
              Text(
                'Sync is unavailable. This estimate uses the last loaded records.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (onOpen != null)
              TextButton(onPressed: onOpen, child: Text('Open Plan →')),
          ],
        ),
      ),
    );
  }
}

class _PlanViewState extends State<PlanView> {
  LedgerStore get s => widget.store;
  Future<void> explain(DateTime day) async {
    // Generated rows are managed through their template, so the sheet may not edit them.
    final generated = {
      for (final i in [...s.reminders, ...s.expectedIncome])
        if (generatorOf(i) != null) i.id,
    };
    final result = await showModalBottomSheet<ForecastExplanationAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxWidth: 680,
        maxHeight: MediaQuery.sizeOf(context).height * .88,
      ),
      builder: (_) => AnimatedBuilder(
        animation: s,
        builder: (_, child) => ForecastExplanation(
          forecast: forecastFor(s, widget.currency),
          day: day,
          currency: widget.currency,
          accounts: s.accounts,
          bills: s.reminders,
          income: s.expectedIncome,
          generated: generated,
          stale: s.syncError != null,
        ),
      ),
    );
    if (!mounted || result == null) return;
    switch (result.kind) {
      case 'bill':
        final item = s.reminders
            .where((i) => i.id == result.id && !i.paid)
            .firstOrNull;
        // Generated rows are managed through their recurring template.
        if (item != null && generatorOf(item) == null) {
          await widget.editBill(item);
        }
      case 'income':
        final item = s.expectedIncome
            .where((i) => i.id == result.id && !i.paid)
            .firstOrNull;
        if (item != null && generatorOf(item) == null) await incomeForm(item);
      case 'entry':
        final item = s.entries.where((i) => i.id == result.id).firstOrNull;
        if (item != null) await widget.openEntry(item);
      case 'settings':
        await settings();
    }
  }

  String money(int v) =>
      '${currencyMoney(v, widget.currency)} ${widget.currency}';
  Future<void> dialog(
    String title,
    List<Widget> Function(StateSetter) fields,
    Future<void> Function() save, {
    String button = 'Save',
  }) async {
    String? error;
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...fields(set),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      set(() => saving = true);
                      try {
                        await save();
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          set(() {
                            saving = false;
                            error = e.toString().replaceFirst(
                              'Exception: ',
                              '',
                            );
                          });
                        }
                      }
                    },
              child: Text(saving ? 'Saving…' : button),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> incomeForm([ExpenseReminder? item]) async {
    final accounts = s.accounts
        .where((a) => a.currency == widget.currency)
        .toList();
    if (accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Add an account in this currency first.')),
      );
      return;
    }
    var account = item?.accountId ?? accounts.first.id;
    var date = item?.dueDate ?? DateTime.now().add(Duration(days: 7));
    var category = item?.category ?? 'Salary';
    final title = TextEditingController(text: item?.title ?? '');
    final amount = TextEditingController(
      text: item == null ? '' : currencyMoney(item.amount, widget.currency),
    );
    final id = item?.id ?? s.newId;
    await dialog(
      item == null ? 'Add expected income' : 'Edit expected income',
      (set) => [
        Text(
          'This is a plan. Record it as received only when the money arrives.',
        ),
        SizedBox(height: 16),
        TextField(
          controller: title,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: 'Income name',
            hintText: 'Next salary',
          ),
        ),
        SizedBox(height: 12),
        TextField(
          controller: amount,
          inputFormatters: [TomanAmountFormatter(() => widget.currency)],
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Amount (${widget.currency})'),
        ),
        SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: account,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Into account'),
          items: accounts
              .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
              .toList(),
          onChanged: (v) => set(() => account = v!),
        ),
        SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: category,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Category'),
          items: incomeCategories
              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
              .toList(),
          onChanged: (v) => set(() => category = v!),
        ),
        SizedBox(height: 12),
        OutlinedButton(
          onPressed: () async {
            final d = await pickAppDate(
              context: context,
              initialDate: date,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (d != null) set(() => date = d);
          },
          child: Text('Expected ${displayDate(context, date, year: true)}'),
        ),
      ],
      () async {
        final value = parseCurrencyAmount(amount.text, widget.currency);
        if (value == null || value <= 0) {
          throw Exception('Enter a positive amount.');
        }
        await s.saveExpectedIncome(
          ExpenseReminder(
            id: id,
            title: title.text.trim(),
            category: category,
            accountId: account,
            amount: value,
            dueDate: date,
          ),
        );
      },
    );
  }

  Future<void> settings() async {
    final f = forecastFor(s, widget.currency);
    final selected = f.accountIds.toSet();
    final reserve = TextEditingController(
      text: currencyMoney(f.reserve, widget.currency),
    );
    await dialog(
      'Forecast settings',
      (set) => [
        Text(
          'Choose money available for bills. Savings accounts are excluded by default.',
        ),
        SizedBox(height: 12),
        ...s.accounts
            .where((a) => a.currency == widget.currency)
            .map(
              (a) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(a.name),
                value: selected.contains(a.id),
                onChanged: (v) => set(() {
                  if (v == true) {
                    selected.add(a.id);
                  } else {
                    selected.remove(a.id);
                  }
                }),
              ),
            ),
        SizedBox(height: 12),
        TextField(
          controller: reserve,
          inputFormatters: [TomanAmountFormatter(() => widget.currency)],
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Safety buffer (${widget.currency})',
          ),
        ),
      ],
      () async {
        final value = parseCurrencyAmount(reserve.text, widget.currency);
        if (value == null || value < 0) {
          throw Exception('Enter zero or a positive buffer.');
        }
        await s.savePlanSettings(
          widget.currency,
          PlanSettings(accountIds: selected.toList(), reserve: value),
        );
      },
    );
  }

  List<RecurringTemplate> get recurringItems =>
      s.templates
          .where(
            (t) => s.accounts.any(
              (a) => a.id == t.accountId && a.currency == widget.currency,
            ),
          )
          .toList()
        ..sort((a, b) {
          if (a.active != b.active) return a.active ? -1 : 1;
          return a.title.compareTo(b.title);
        });

  Future<void> recurringForm([RecurringTemplate? item]) async {
    final accounts = s.accounts
        .where((a) => a.currency == widget.currency)
        .toList();
    if (accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Add an account in this currency first.')),
      );
      return;
    }
    var account = item?.accountId ?? accounts.first.id;
    var kind = item?.kind ?? 'bill';
    var category = item?.category ?? 'Bills';
    var date = item?.startDate ?? DateTime.now();
    final title = TextEditingController(text: item?.title ?? '');
    final amount = TextEditingController(
      text: item == null ? '' : currencyMoney(item.amount, widget.currency),
    );
    final day = TextEditingController(
      text: '${item?.dayOfMonth ?? DateTime.now().day}',
    );
    final id = item?.id ?? s.newId;
    await dialog(
      item == null ? 'Add recurring' : 'Edit recurring',
      (set) => [
        Text(
          'Set it up once. The app adds it to your plan when you open it.',
        ),
        SizedBox(height: 16),
        TextField(
          controller: title,
          maxLength: 120,
          decoration: InputDecoration(labelText: 'Name', hintText: 'Rent'),
        ),
        SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: kind,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Kind'),
          items: [
            DropdownMenuItem(value: 'bill', child: Text('Bill')),
            DropdownMenuItem(value: 'income', child: Text('Income')),
          ],
          onChanged: (v) => set(() {
            kind = v!;
            category = kind == 'income' ? incomeCategories.first : 'Bills';
          }),
        ),
        SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey(kind),
          initialValue: category,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Category'),
          items: (kind == 'income' ? incomeCategories : categories)
              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
              .toList(),
          onChanged: (v) => set(() => category = v!),
        ),
        SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: account,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: kind == 'income' ? 'Into account' : 'Pay from',
          ),
          items: accounts
              .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
              .toList(),
          onChanged: (v) => set(() => account = v!),
        ),
        SizedBox(height: 12),
        TextField(
          controller: amount,
          inputFormatters: [TomanAmountFormatter(() => widget.currency)],
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Amount (${widget.currency})'),
        ),
        SizedBox(height: 12),
        TextField(
          controller: day,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: 'Day of month (1–31)'),
        ),
        SizedBox(height: 12),
        OutlinedButton(
          onPressed: () async {
            final d = await pickAppDate(
              context: context,
              initialDate: date,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (d != null) set(() => date = d);
          },
          child: Text('Starts ${displayDate(context, date, year: true)}'),
        ),
      ],
      () async {
        final value = parseCurrencyAmount(amount.text, widget.currency);
        final dayValue = int.tryParse(day.text);
        if (title.text.trim().isEmpty) throw Exception('Enter a name.');
        if (value == null || value <= 0) {
          throw Exception('Enter a positive amount.');
        }
        if (dayValue == null || dayValue < 1 || dayValue > 31) {
          throw Exception('Enter a day of month from 1 to 31.');
        }
        await s.saveTemplate(
          RecurringTemplate(
            id: id,
            title: title.text.trim(),
            category: category,
            accountId: account,
            amount: value,
            kind: kind,
            dayOfMonth: dayValue,
            startDate: date,
            active: item?.active ?? true,
          ),
        );
      },
    );
  }

  Future<void> skipIncome(ExpenseReminder i) async {
    final t = generatorOf(i);
    if (t == null) return;
    try {
      await confirmSkipOccurrence(context, s, t, i.dueDate);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  /// Deletes a stopped item after confirming. Its paid and overdue rows stay.
  Future<void> removeRecurring(RecurringTemplate t) async {
    final delete =
        await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Delete ${t.title}?'),
            content: Text(
              'This removes the stopped item. Paid and overdue items stay.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
    if (!delete) return;
    try {
      await s.removeTemplate(t.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Future<void> stopRecurring(RecurringTemplate t) async {
    try {
      await confirmStopRecurring(context, s, t);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  /// The recurring template that generated this row, if any. Sync adds
  /// generated rows back, so Remove and Edit would not stick.
  RecurringTemplate? generatorOf(ExpenseReminder i) => s.templates
      .where((t) => occurrenceId(t.id, i.dueDate) == i.id)
      .firstOrNull;

  Future<void> incomeAction(ExpenseReminder i, String action) async {
    if (action == 'edit') {
      await incomeForm(i);
      return;
    }
    var date = DateTime.now();
    await dialog(
      action == 'receive' ? 'Record income received' : 'Delete expected income',
      (set) => [
        Text(
          action == 'receive'
              ? '${i.title} · ${money(i.amount)}\nCreates one income transaction. ${generatorOf(i) == null ? 'If you already entered it in Activity, cancel and delete this plan instead.' : 'If you already entered it in Activity, use Skip this one instead so it is not counted twice.'}'
              : 'Remove ${i.title} from your plan?',
        ),
        if (action == 'receive')
          TextButton(
            onPressed: () async {
              final d = await pickAppDate(
                context: context,
                initialDate: date,
                firstDate: DateTime(2000),
                lastDate: DateTime.now(),
              );
              if (d != null) set(() => date = d);
            },
            child: Text(displayDate(context, date, year: true)),
          ),
      ],
      () => action == 'receive'
          ? s.receiveIncome(i.id, date)
          : s.removeExpectedIncome(i.id),
      button: action == 'receive' ? 'Record income' : 'Delete',
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = forecastFor(s, widget.currency);
    final pending =
        s.expectedIncome
            .where(
              (i) =>
                  !i.paid &&
                  s.accounts.any(
                    (a) => a.id == i.accountId && a.currency == widget.currency,
                  ),
            )
            .toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ForecastSummary(
          store: s,
          currency: widget.currency,
          onExplain: () => explain(f.lowestDate),
        ),
        SavingsGoalsView(
          store: s,
          currency: widget.currency,
          openAccounts: widget.openAccounts ?? () {},
          openForecastSettings: () => settings(),
        ),
        SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () => incomeForm(),
              icon: Icon(Icons.south_west),
              label: Text('Add income'),
            ),
            OutlinedButton.icon(
              onPressed: widget.addBill,
              icon: Icon(Icons.add),
              label: Text('Add bill'),
            ),
            OutlinedButton.icon(
              onPressed: () => recurringForm(),
              icon: Icon(Icons.repeat),
              label: Text('Add recurring'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => WhatIfPage(
                    snapshot: WhatIfSnapshot(
                      accounts: s.accounts,
                      entries: s.entries,
                      bills: s.reminders,
                      income: s.expectedIncome,
                      currency: widget.currency,
                      settings:
                          s.planSettings[widget.currency] ?? PlanSettings(),
                      now: DateTime.now(),
                    ),
                    syncStale: s.syncError != null,
                  ),
                ),
              ),
              icon: Icon(Icons.alt_route),
              label: Text('What if?'),
            ),
            TextButton.icon(
              onPressed: settings,
              icon: Icon(Icons.tune),
              label: Text('Forecast settings'),
            ),
          ],
        ),
        SizedBox(height: 20),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('View forecast'),
          subtitle: Text('Today – ${displayDate(context, f.end)}'),
          children: [
            if (f.events.isEmpty)
              Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Add bills and expected income to see your timeline.',
                ),
              ),
            if (f.events.isNotEmpty) ...[
              Text(
                'Projected balance · ${money(f.lowest)} lowest',
                style: TextStyle(fontSize: 14),
              ),
              SizedBox(
                height: 150,
                width: double.infinity,
                child: CustomPaint(
                  painter: _ForecastPainter(
                    f,
                    Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(displayDate(context, f.today)),
                  Text(displayDate(context, f.end)),
                ],
              ),
              SizedBox(height: 12),
            ],
          ],
        ),
        SizedBox(height: 16),
        Text(
          f.payday == null ? 'Next 30 days' : 'Until payday timeline',
          style: TextStyle(fontSize: 20),
        ),
        SizedBox(height: 8),
        Text(
          'Overdue bills are reserved today. Bills come before income on the same day.',
          style: TextStyle(fontSize: 14, color: EmberPalette.of(context).muted),
        ),
        ...f.events.map(
          (e) => ListTile(
            onTap: () => explain(e.date),
            trailing: Icon(Icons.chevron_right, size: 20),
            contentPadding: EdgeInsets.zero,
            leading: Icon(e.amount < 0 ? Icons.north_east : Icons.south_west),
            title: Text(e.title),
            subtitle: Text(
              '${displayDate(context, e.date)} · ${e.kind == "entry"
                  ? "Recorded future transaction"
                  : e.kind == "bill"
                  ? "Bill"
                  : "Expected income"}\n${e.amount > 0 ? "+" : ""}${money(e.amount)}\nProjected balance: ${money(e.after)}',
              style: TextStyle(
                fontSize: 14,
                color: e.after < f.reserve
                    ? Theme.of(context).colorScheme.error
                    : null,
              ),
            ),
            isThreeLine: true,
          ),
        ),
        SizedBox(height: 24),
        Text('Expected income', style: TextStyle(fontSize: 20)),
        SizedBox(height: 8),
        if (pending.isEmpty)
          Text(
            'Add your next payday to plan around it.',
            style: TextStyle(fontSize: 14),
          ),
        ...pending.map(
          (i) => ListTile(
            key: ValueKey('income-${i.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(i.title),
            subtitle: Text(
              '${money(i.amount)} · ${displayDate(context, i.dueDate)}${i.daysUntil(DateTime.now()) < 0 ? " · Late, excluded" : ""}${f.accountIds.contains(i.accountId) ? "" : " · Account excluded"}',
              style: TextStyle(fontSize: 14),
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Income actions',
              onSelected: (a) => switch (a) {
                'stop' => stopRecurring(generatorOf(i)!),
                'skip' => skipIncome(i),
                _ => incomeAction(i, a),
              },
              itemBuilder: (_) {
                final gen = generatorOf(i);
                return [
                  PopupMenuItem(
                    value: 'receive',
                    child: Text('Record received'),
                  ),
                  if (gen == null) ...[
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                  if (gen != null)
                    PopupMenuItem(value: 'skip', child: Text('Skip this one')),
                  if (gen != null && gen.active)
                    PopupMenuItem(value: 'stop', child: Text('Stop recurring')),
                ];
              },
            ),
          ),
        ),
        SizedBox(height: 24),
        Text('Recurring', style: TextStyle(fontSize: 20)),
        SizedBox(height: 8),
        Text(
          'Items are added when you open the app, so open it at least once a month.',
          style: TextStyle(fontSize: 14, color: EmberPalette.of(context).muted),
        ),
        if (recurringItems.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'No recurring bills or income yet.',
              style: TextStyle(fontSize: 14),
            ),
          ),
        ...recurringItems.map(
          (t) => ListTile(
            key: ValueKey('recurring-${t.id}'),
            contentPadding: EdgeInsets.zero,
            isThreeLine: true,
            title: Text(t.title),
            subtitle: Text(
              '${t.kind == 'income' ? 'Income' : 'Bill'} · ${money(t.amount)} · Day ${t.dayOfMonth}\n${s.accounts.where((a) => a.id == t.accountId).firstOrNull?.name ?? 'Account'} · ${t.active ? 'Active' : 'Stopped'}',
              style: TextStyle(fontSize: 14),
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Recurring actions',
              onSelected: (a) => switch (a) {
                'edit' => recurringForm(t),
                'stop' => stopRecurring(t),
                _ => removeRecurring(t),
              },
              itemBuilder: (_) => t.active
                  ? [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'stop', child: Text('Stop')),
                    ]
                  : [PopupMenuItem(value: 'delete', child: Text('Delete'))],
            ),
          ),
        ),
        SizedBox(height: 24),
        Text('Bills & reminders', style: TextStyle(fontSize: 20)),
        SizedBox(height: 16),
        widget.bills,
      ],
    );
  }
}

class _ForecastPainter extends CustomPainter {
  _ForecastPainter(this.f, this.color);
  final CashForecast f;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final values = [f.opening, ...f.events.map((e) => e.after), f.reserve];
    final min = values.reduce((a, b) => a < b ? a : b),
        max = values.reduce((a, b) => a > b ? a : b);
    double y(int v) =>
        size.height -
        16 -
        (v - min) / (max == min ? 1 : max - min) * (size.height - 32);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(0, y(f.reserve)),
      Offset(size.width, y(f.reserve)),
      Paint()..color = color.withValues(alpha: .25),
    );
    final path = Path()..moveTo(0, y(f.opening));
    for (var i = 0; i < f.events.length; i++) {
      final days = f.end.difference(f.today).inDays;
      final x = days == 0
          ? size.width
          : f.events[i].date.difference(f.today).inDays / days * size.width;
      path.lineTo(x, y(i == 0 ? f.opening : f.events[i - 1].after));
      path.lineTo(x, y(f.events[i].after));
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ForecastPainter oldDelegate) => true;
}
