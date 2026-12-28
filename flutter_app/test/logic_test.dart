// The cycle maths must match the Google Sheet.

import 'package:fin_app/src/logic.dart';
import 'package:fin_app/src/models.dart';
import 'package:fin_app/src/seed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a yearly bill falls once a year, counted from its first payment', () {
    const r = Recurring(id: 'seg', description: 'Seguro', category: 'Outros', cents: 36000, day: 5, every: 12, from: '2026-11');
    expect([r.fallsIn('2026-11'), r.fallsIn('2027-05'), r.fallsIn('2027-11'), r.fallsIn('2026-10')],
        [true, false, true, false]);
    expect(r.perMonth, 3000);
    final cycles = cycleRange('2026-11', '2028-10');
    final out = expandRecurring([r], cycles, const CycleRule(1));
    expect(out.map((m) => cycleIdOf(m.date, const CycleRule(1))), ['2026-11', '2027-11']);
    // and it survives a backup
    final back = Recurring.fromJson(r.toJson());
    expect((back.every, back.from), (12, '2026-11'));
    expect(Recurring.fromJson({...r.toJson()}..remove('every')).every, 1, reason: 'old backups are monthly');
  });

  group('fixed bills', recurringTests);
  group('dashboard numbers', dashStatsTests);

  test('cycle ids and bounds (start day 23)', () {
    expect(cycleIdOf('2026-10-23', const CycleRule(23)), '2026-11');
    expect(cycleIdOf('2026-11-22', const CycleRule(23)), '2026-11');
    expect(cycleIdOf('2026-11-23', const CycleRule(23)), '2026-12');
    expect(cycleIdOf('2026-10-16', const CycleRule(23)), '2026-10');
    expect(cycleBounds('2026-11', const CycleRule(23)), (start: '2026-10-23', end: '2026-11-22'));
    expect(cycleBounds('2027-01', const CycleRule(23)), (start: '2026-12-23', end: '2027-01-22'));
  });

  test('a cycle can start on the business day before a weekend payday', () {
    const r = CycleRule(25, DayShift.before);
    // 25 Oct 2026 is a Sunday: pay (and the new cycle) arrives Friday the 23rd
    expect(cycleIdOf('2026-10-22', r), '2026-10');
    expect(cycleIdOf('2026-10-23', r), '2026-11');
    expect(cycleBounds('2026-11', r), (start: '2026-10-23', end: '2026-11-24'));
    // 25 Dec is a holiday: the next cycle starts on the 24th
    expect(cycleBounds('2027-01', r), (start: '2026-12-24', end: '2027-01-24'));
  });

  test('calendar-month cycles when start day is 1', () {
    expect(cycleIdOf('2026-03-15', const CycleRule(1)), '2026-03');
    expect(cycleBounds('2026-02', const CycleRule(1)), (start: '2026-02-01', end: '2026-02-28'));
  });

  test('recurring occurrence lands inside its cycle', () {
    expect(occurrenceDate(25, '2026-12', const CycleRule(23)), '2026-11-25');
    expect(occurrenceDate(11, '2026-12', const CycleRule(23)), '2026-12-11');
    expect(occurrenceDate(27, '2026-12', const CycleRule(23)), '2026-11-27');
  });

  test('money formatting and parsing', () {
    expect(fmtCents(113757), '1.137,57');
    expect(fmtCents(-25000), '−250,00');
    expect(fmtCents(5, sign: true), '+0,05');
    expect(parseMoney('1.137,57'), 113757);
    expect(parseMoney('35'), 3500);
  });

  test('first cycle matches the sheet', () {
    final nov = computeCycles(seedState(), '2026-10-15').firstWhere((c) => c.id == '2026-11');
    expect(nov.receitas, 113757);
    expect(nov.despesas, 89851);
    expect(nov.sobra, 23906);
    expect(nov.porPagar, 89851);
    expect(nov.pago, 0);
    expect(nov.savingsRate, 21);
    expect(nov.lowest, 23906);
    expect(nov.lowestDate, '2026-11-13');
  });

  test('forecast matches the sheet', () {
    final by = {for (final c in computeCycles(seedState(), '2026-10-15')) c.id: c};
    expect(by['2026-12']!.receitas, 163057);
    expect(by['2026-12']!.despesas, 45606);
    expect(by['2026-12']!.sobra, 117451);
    expect(by['2026-12']!.endBalance, 141357);
    expect(by['2027-01']!.receitas, 106600);
    expect(by['2027-01']!.sobra, 60994);
    expect(by['2027-01']!.endBalance, 202351);
    expect(by['2027-06']!.endBalance, 789606);
  });

  test('cash in account only counts movements marked Pago', () {
    final s = seedState();
    expect(cashNow(s), 0);
    s.movements.firstWhere((m) => m.description == 'Salário').estado = 'Pago';
    expect(cashNow(s), 113757);
  });

  test('safe to spend = cash + planned income − planned payments, whatever is already paid', () {
    final s = seedState();
    final nov = computeCycles(s, '2026-11-01').firstWhere((c) => c.id == '2026-11');
    expect(safeToSpend(s, nov), 23906);
    s.movements.firstWhere((m) => m.description == 'Salário').estado = 'Pago';
    s.movements.firstWhere((m) => m.description == 'Renda').estado = 'Pago';
    final again = computeCycles(s, '2026-11-01').firstWhere((c) => c.id == '2026-11');
    expect(safeToSpend(s, again), 23906);
  });

  test('days left counts today and the last day', () {
    expect(daysLeftIn('2026-11-22', '2026-11-22'), 1);
    expect(daysLeftIn('2026-11-22', '2026-11-12'), 11);
    expect(daysLeftIn('2026-11-22', '2026-11-30'), 1);
  });

  test('spending by category adds up to the cycle expenses, biggest first', () {
    final s = seedState();
    final nov = computeCycles(s, '2026-11-01').firstWhere((c) => c.id == '2026-11');
    final by = spendByCategory(s, nov);
    expect(by.map((e) => e.key), ['Crédito', 'Moradia', 'Subscrição']);
    expect(by.map((e) => e.value), [44245, 40588, 5018]);
    expect(by.fold<int>(0, (a, e) => a + e.value), nov.despesas);
  });

  test('a category budget survives a backup round trip', () {
    final s = seedState();
    final i = s.categories.indexWhere((c) => c.name == 'Lazer');
    s.categories[i] = s.categories[i].withBudget(10000);
    final back = AppState.fromJson(s.toJson());
    expect(back.categories.firstWhere((c) => c.name == 'Lazer').budget, 10000);
    expect(back.categories.firstWhere((c) => c.name == 'Moradia').budget, isNull);
  });

  test("today's cycle is listed even before the plan starts", () {
    final cycles = computeCycles(seedState(), '2026-10-16');
    expect(cycles.first.id, '2026-10');
    expect(cycles.first.items, isEmpty);
  });
}

void dashStatsTests() {
  test('averages, runway and fixed-bill share from the latest cycles', () {
    Movement mv(String id, String date, String cat, int cents) =>
        Movement(id: id, date: date, description: id, category: cat, cents: cents, estado: 'Pago');
    final state = AppState(
      config: const Config(cycleStartDay: 1, openingBalance: 0),
      categories: [...categories],
      recurring: const [Recurring(id: 'r', description: 'Renda', category: 'Moradia', cents: 40000, day: 5)],
      movements: [
        mv('i1', '2026-09-02', 'Receita', 200000),
        mv('e1', '2026-09-10', 'Moradia', 100000),
        mv('i2', '2026-10-02', 'Receita', 200000),
        mv('e2', '2026-10-10', 'Moradia', 100000),
      ],
    );
    final s = dashStats(state, computeCycles(state, '2026-10-15'), '2026-10');
    expect(s.avgIncome, 200000);
    expect(s.avgSpend, 100000);
    expect(s.savingsRate, 50);
    expect(s.runwayMonths, 2.0); // 200 000 in cash / 100 000 a cycle
    expect(s.fixedShare, 20);
  });

  test('no history gives no numbers instead of dividing by zero', () {
    final state = AppState(
        config: const Config(cycleStartDay: 1, openingBalance: 0), categories: [...categories], recurring: [], movements: []);
    final s = dashStats(state, computeCycles(state, '2026-10-15'), '2026-10');
    expect(s.runwayMonths, isNull);
    expect(s.fixedShare, isNull);
    expect(s.savingsRate, isNull);
  });
}

void recurringTests() {
  Recurring bill({String id = 'b', int cents = 1000, int day = 5, String? from, String? to}) =>
      Recurring(id: id, description: 'Renda', category: 'Moradia', cents: cents, day: day, from: from, to: to);

  AppState blank(List<Recurring> rec) => AppState(
      config: const Config(cycleStartDay: 1, openingBalance: 0), categories: [...categories], recurring: rec, movements: []);

  test('the example data needs no changes (no duplicates of hand-entered bills)', () {
    expect(syncRecurring(seedState(), '2026-10-18'), isNull);
  });

  test('a bill fills the current cycle and the next ones', () {
    final s = blank([bill()]);
    final out = syncRecurring(s, '2026-11-10')!;
    expect(out, hasLength(recurringHorizon));
    expect(out.first.date, '2026-11-05');
    expect(out.last.date, '2027-10-05');
    expect(syncRecurring(s..movements = out, '2026-11-10'), isNull, reason: 'idempotent');
  });

  test('from / to limit the cycles', () {
    final out = syncRecurring(blank([bill(from: '2027-01', to: '2027-03')]), '2026-11-10')!;
    expect(out.map((m) => m.date), ['2027-01-05', '2027-02-05', '2027-03-05']);
  });

  test('editing regenerates future planned occurrences but keeps paid ones and past cycles', () {
    final s = blank([bill()]);
    s.movements = syncRecurring(s, '2026-11-10')!;
    s.movements.firstWhere((m) => m.date == '2026-12-05').estado = 'Pago';
    final edited = AppState(config: s.config, categories: s.categories, recurring: [bill(cents: 2000)], movements: s.movements);
    final out = syncRecurring(edited, '2026-11-10', regenerate: {'b'})!;
    expect(out.firstWhere((m) => m.date == '2026-12-05').cents, 1000, reason: 'paid stays');
    expect(out.firstWhere((m) => m.date == '2027-01-05').cents, 2000);
    expect(out, hasLength(recurringHorizon));
  });

  test('deleting a bill removes only its future planned movements', () {
    final s = blank([bill()]);
    s.movements = syncRecurring(s, '2026-11-10')!;
    s.movements.first.estado = 'Pago';
    final gone = AppState(config: s.config, categories: s.categories, recurring: [], movements: s.movements);
    expect(syncRecurring(gone, '2026-11-10', regenerate: {'b'})!.single.estado, 'Pago');
  });

  test('a movement typed in by hand is not duplicated by the bill', () {
    final s = blank([bill()]);
    s.movements = [Movement(id: 'm1', date: '2026-11-07', description: 'Renda', category: 'Moradia', cents: 990, estado: 'Pago')];
    final out = syncRecurring(s, '2026-11-10')!;
    expect(out.where((m) => cycleIdOf(m.date, const CycleRule(1)) == '2026-11'), hasLength(1));
  });
}
