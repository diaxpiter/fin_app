import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../i18n.dart';
import '../layout.dart';
import '../logic.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'bills.dart';

class FixasScreen extends StatelessWidget {
  const FixasScreen({super.key, this.header});

  /// Shown above the title (the Plano tab's switcher).
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.s;
    final m = app.model;
    final rec = [...m.state.recurring]..sort((a, b) => a.day.compareTo(b.day));
    final now = cycleIdOf(m.today, m.state.config.cycle);
    final active = rec.where((r) => r.to == null || r.to!.compareTo(now) >= 0);
    // per month on average: a yearly bill counts as a twelfth
    final spending = active.where((r) => !m.isIncome(r.category) && !m.isTransferCategory(r.category));
    final out = spending.fold(0, (a, r) => a + r.perMonth);
    final inn = active.where((r) => m.isIncome(r.category)).fold(0, (a, r) => a + r.perMonth);
    final nonMonthly = spending.where((r) => r.every > 1).toList()..sort((a, b) => b.perMonth.compareTo(a.perMonth));

    Widget stat(String label, int cents, Color color) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Lbl(label),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(app.money.amount(cents), style: mono(size: 22, weight: FontWeight.w500, color: color)),
            ),
          ]),
        );

    final subs = active.where((r) => r.category == 'Subscrição').toList()..sort((a, b) => b.cents.compareTo(a.cents));
    final subsMonth = subs.fold(0, (a, r) => a + r.perMonth);

    return ScreenList(
      maxWidth: 760,
      bottom: 32,
      children: [
        if (header != null) header!,
        TopRow(children: [
          H1(s.billsTitle),
          FilledButton.icon(
            onPressed: () => showBillEditor(context),
            style: FilledButton.styleFrom(backgroundColor: Palette.accent, foregroundColor: Palette.bg),
            icon: const Icon(Icons.add, size: 18),
            label: Text(s.newShort),
          ),
        ]),
        TwoPane(
          leftFlex: 2,
          rightFlex: 3,
          left: [
        const SizedBox(height: 24),
        Container(
          decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Palette.line), bottom: BorderSide(color: Palette.line))),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: stat(s.outPerMonth, out, Palette.text)),
              const VerticalDivider(width: 1, thickness: 1, color: Palette.line),
              const SizedBox(width: 16),
              Expanded(child: stat(s.inPerMonth, inn, Palette.accent)),
            ]),
          ),
        ),
        if (subs.isNotEmpty) ...[
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Palette.surface, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Lbl(s.subscriptions),
              const SizedBox(height: 10),
              Text(s.perMonthYear(app.money.amount(subsMonth), app.money.amount(subsMonth * 12)),
                  style: mono(size: 15, weight: FontWeight.w500)),
              const SizedBox(height: 10),
              for (final r in subs)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(r.description, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
                    Text(s.perYear(app.money.amount(r.cents * 12 ~/ r.every)), style: mono(size: 12, color: Palette.muted)),
                  ]),
                ),
            ]),
          ),
        ],
        if (nonMonthly.isNotEmpty) _SinkingFund(nonMonthly),
          ],
          right: [
        const SizedBox(height: 24),
        if (rec.isEmpty) ...[
          Text(s.noBillsYet, style: const TextStyle(fontSize: 14, height: 1.45, color: Palette.muted)),
          const SizedBox(height: 14),
          const BillSuggestions(),
        ] else ...[
          Lbl(s.byDayOfMonth),
          const SizedBox(height: 6),
          for (final r in rec) BillRow(r),
        ],
          ],
        ),
        const SizedBox(height: 24),
        Text(s.billsNote(recurringHorizon), style: const TextStyle(fontSize: 12, height: 1.5, color: Palette.muted)),
      ],
    );
  }
}

/// Bills that come once a quarter or once a year, and how much to put aside each month so they
/// are already paid for when they arrive. One tap sets it up as a savings goal with an automatic
/// transfer on payday ("sinking fund").
class _SinkingFund extends StatelessWidget {
  const _SinkingFund(this.bills);
  final List<Recurring> bills;

  /// The goal this card created earlier, in either language.
  static Goal? existing(AppState state) {
    final names = {for (final l in languages.keys) S(l).sinkingFundName};
    return state.goals.where((g) => names.contains(g.name)).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.s;
    final state = app.store.state;
    final perMonth = bills.fold(0, (a, r) => a + r.perMonth);
    final goal = existing(state);
    final active = goal != null && goal.perCycle == perMonth;
    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Palette.surface, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Lbl(s.nonMonthlyTitle),
        const SizedBox(height: 10),
        Text(s.nonMonthlyBody(app.money.full(perMonth)), style: const TextStyle(fontSize: 14, height: 1.4)),
        const SizedBox(height: 10),
        for (final r in bills)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.description, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis),
                  Text('${s.frequency(r.every)} · ${s.perYear(app.money.amount(r.cents * 12 ~/ r.every))}',
                      style: const TextStyle(fontSize: 11, color: Palette.muted), overflow: TextOverflow.ellipsis),
                ]),
              ),
              const SizedBox(width: 8),
              Text(s.perMonthShort(app.money.amount(r.perMonth)), style: mono(size: 12, color: Palette.soft)),
            ]),
          ),
        const SizedBox(height: 12),
        if (active)
          Text('✓ ${s.setAsideActive(app.money.amount(perMonth))}',
              style: const TextStyle(fontSize: 13, color: Palette.accent))
        else
          FilledButton.tonal(
            key: const ValueKey('sinking-fund'),
            onPressed: () {
              app.store.saveGoal(
                id: goal?.id,
                name: goal?.name ?? s.sinkingFundName,
                target: bills.fold(0, (a, r) => a + r.cents * 12 ~/ r.every),
                perCycle: perMonth,
                account: goal?.account,
                today: app.today,
              );
              toast(context, s.setAsideStarted);
            },
            child: Text(s.setAsideButton(app.money.amount(perMonth))),
          ),
      ]),
    );
  }
}
