// End-to-end checks of Nova despesa, played as a user would on real screen sizes:
// everything reachable without scrolling, amount and description typed separately
// (on-screen keypad and physical keyboard), and the calendar header on one line.

import 'dart:io';

import 'package:fin_app/src/models.dart';
import 'package:fin_app/src/screens/home.dart';
import 'package:fin_app/src/screens/movimentos.dart';
import 'package:fin_app/src/screens/nova.dart';
import 'package:fin_app/src/seed.dart';
import 'package:fin_app/src/theme.dart';
import 'package:fin_app/src/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show pumpAt;

Future<void> openNova(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Nova despesa'));
  await tester.pumpAndSettle();
}

/// The amount as shown, e.g. "12,50".
String amountText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('nova-amount')), matching: find.byType(Text)))
    .first
    .data!;

TextField descField(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField));

bool keypadShown() => find.byIcon(Icons.backspace_outlined).evaluate().isNotEmpty;

Finder get dateButton => find.byIcon(Icons.calendar_today_outlined);

/// The test font draws every glyph as a square, so "Alimentação" is twice as wide as on a
/// phone. Layout checks load the real Roboto that ships with the Flutter SDK.
/// File names differ in case between SDK installs (roboto-regular.ttf / Roboto-Regular.ttf).
List<File> _robotoFiles() {
  final dir = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return [];
  const wanted = {'roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf'};
  return dir
      .listSync()
      .whereType<File>()
      .where((f) => wanted.contains(f.uri.pathSegments.last.toLowerCase()))
      .toList();
}

Future<void> loadRoboto(List<File> files) async {
  final loader = FontLoader('Roboto');
  for (final f in files) {
    loader.addFont(f.readAsBytes().then(ByteData.sublistView));
  }
  await loader.load();
}

void main() {
  final roboto = _robotoFiles();
  final hasRoboto = roboto.length == 3; // otherwise the layout checks are skipped
  setUpAll(() async {
    if (hasRoboto) await loadRoboto(roboto);
  });

  // iPhone SE / 8, a common Android size, iPhone 15
  const phones = {'375x667': Size(375, 667), '360x740': Size(360, 740), '390x844': Size(390, 844)};

  for (final MapEntry(key: name, value: size) in phones.entries) {
    testWidgets('$name: categories, date and status fit without scrolling', skip: !hasRoboto, (tester) async {
      await pumpAt(tester, size);
      await openNova(tester);
      final list = find.descendant(of: find.byType(NovaScreen), matching: find.byType(Scrollable)).first;
      expect(tester.state<ScrollableState>(list).position.maxScrollExtent, 0, reason: 'the form scrolls');
      // every category chip is on screen and the keypad + save button below it
      for (final c in ['Moradia', 'Alimentação', 'Subscrição', 'Crédito', 'Lazer', 'Outros']) {
        expect(tester.getRect(find.text(c)).bottom, lessThan(tester.getTopLeft(find.text('1').last).dy), reason: c);
      }
      expect(tester.getRect(dateButton).bottom, lessThan(tester.getTopLeft(find.text('1').last).dy));
      expect(tester.getRect(find.text('Adicionar despesa')).bottom, lessThanOrEqualTo(size.height));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a full expense, as a user: keypad, description, category, date, planned', (tester) async {
    await pumpAt(tester, const Size(375, 667));
    await openNova(tester);
    for (final k in ['1', '2', '5', '0']) {
      await tester.tap(find.text(k).last);
    }
    await tester.pump();
    expect(amountText(tester), '12,50');

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(keypadShown(), isFalse, reason: 'the system keyboard replaces the keypad');
    await tester.enterText(find.byType(TextField), 'Cinema');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(keypadShown(), isTrue, reason: '"done" goes back to the amount');

    await tester.tap(find.text('Lazer'));
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(DatePickerDialog), matching: find.text('3')));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('3 nov'), findsOneWidget);
    await tester.tap(find.text('Previsto'));
    await tester.tap(find.text('Adicionar despesa'));
    await tester.pumpAndSettle();
    expect(find.text('Despesa adicionada'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.format_list_bulleted).first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cinema'), 200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    expect(find.text('Cinema'), findsOneWidget);
    expect(find.text('−12,50'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('date and Pago/Previsto stay on screen above the keypad with many categories', (tester) async {
    final state = seedState()
      ..categories.addAll([
        for (final n in ['Ginásio', 'Farmácia', 'Transportes', 'Educação', 'Viagens', 'Presentes', 'Animais', 'Casa', 'Roupa', 'Carro', 'Saúde', 'Café'])
          Category(name: n, type: 'Saída', color: '#888888'),
      ]);
    await pumpAt(tester, const Size(375, 667), state: state);
    await openNova(tester);
    final keypadTop = tester.getTopLeft(find.text('1').last).dy;
    expect(tester.getRect(dateButton).bottom, lessThan(keypadTop));
    expect(tester.getRect(find.text('Previsto')).bottom, lessThan(keypadTop));
    // and they are not inside the scrolling list: scrolling the categories leaves them where they are
    final before = tester.getTopLeft(dateButton);
    await tester.drag(find.descendant(of: find.byType(NovaScreen), matching: find.byType(ListView)), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(dateButton), before);
    await tester.tap(find.text('Previsto'));
    await tester.pump();
    expect(tester.widget<Text>(find.text('Previsto')).style!.color, Palette.text, reason: 'Previsto is selected');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a future date makes the expense planned until the user picks a status', (tester) async {
    await pumpAt(tester, const Size(390, 844)); // today is 1 Nov
    await openNova(tester);
    Color? colorOf(String label) => tester.widget<Text>(find.text(label)).style!.color;
    expect(colorOf('Pago'), Palette.text);
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(DatePickerDialog), matching: find.text('20')));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(colorOf('Previsto'), Palette.text, reason: '20 Nov is in the future');

    // once picked by hand, the status no longer follows the date
    await tester.tap(find.text('Pago'));
    await tester.pump();
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(DatePickerDialog), matching: find.text('25')));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(colorOf('Pago'), Palette.text);
  });

  testWidgets('adding from Movimentos stays on Movimentos', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await tester.tap(find.byIcon(Icons.format_list_bulleted).first);
    await tester.pumpAndSettle();
    await openNova(tester);
    await tester.tap(find.text('4').last);
    await tester.tap(find.text('2').last);
    await tester.tap(find.text('Adicionar despesa'));
    await tester.pumpAndSettle();
    expect(find.text('Despesa adicionada'), findsOneWidget);
    expect(find.byType(MovimentosScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Undo right after adding takes the expense back out', (tester) async {
    final app = await pumpAt(tester, const Size(390, 844));
    final before = app.store.state.movements.length;
    await openNova(tester);
    await tester.tap(find.text('7').last);
    await tester.tap(find.text('Adicionar despesa'));
    await tester.pumpAndSettle();
    expect(app.store.state.movements.length, before + 1);
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(app.store.state.movements.length, before);
    // the message still goes away by itself
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Desfazer'), findsNothing);
  });

  testWidgets('"Ontem" dates the expense yesterday in one tap', (tester) async {
    final app = await pumpAt(tester, const Size(375, 667)); // today is 1 Nov
    await openNova(tester);
    await tester.tap(find.text('Ontem'));
    await tester.pump();
    await tester.tap(find.text('3').last);
    await tester.tap(find.text('Adicionar despesa'));
    await tester.pumpAndSettle();
    final added = app.store.state.movements.last;
    expect((added.date, added.estado, added.cents), ('2026-10-31', 'Pago', 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the category follows the description until one is picked', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await openNova(tester);
    bool selected(String c) => tester.widget<PillChip>(find.widgetWithText(PillChip, c)).selected;
    expect(selected('Alimentação'), isTrue);
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Internet');
    await tester.pump();
    expect(selected('Moradia'), isTrue, reason: 'Internet was filed under Moradia before');

    // picked by hand: typing no longer changes it
    await tester.tap(find.widgetWithText(PillChip, 'Lazer'));
    await tester.enterText(find.byType(TextField), 'Internet móvel');
    await tester.pump();
    expect(selected('Lazer'), isTrue);
  });

  testWidgets('swipe a movement: right marks it paid/planned, left deletes it with Undo', (tester) async {
    final app = await pumpAt(tester, const Size(390, 844));
    await tester.tap(find.byIcon(Icons.format_list_bulleted).first);
    await tester.pumpAndSettle();
    Movement renda() => app.store.state.movements.firstWhere((m) => m.description == 'Renda' && m.date == '2026-10-23');
    final was = renda().estado;
    await tester.drag(find.text('Renda').first, const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(renda().estado, isNot(was));
    expect(find.text('Renda'), findsWidgets, reason: 'the row stays');

    final count = app.store.state.movements.length;
    await tester.drag(find.text('Renda').first, const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(app.store.state.movements.length, count - 1);
    expect(find.text('Movimento apagado'), findsOneWidget);
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(app.store.state.movements.length, count);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the derived model is worked out once and redone when the data changes', (tester) async {
    final app = await pumpAt(tester, const Size(390, 844));
    final first = app.model;
    expect(identical(app.model, first), isTrue);
    app.store.addMovement(date: '2026-11-01', description: 'x', category: 'Outros', cents: 1, estado: 'Pago');
    expect(identical(app.model, first), isFalse);
    app.pickCycle('2026-12');
    expect(app.model.cycle.id, '2026-12');
  });

  testWidgets('a yearly bill is shown per month and can be saved for with one tap', (tester) async {
    final state = seedState()
      ..recurring.add(const Recurring(
          id: 'seg', description: 'Seguro carro', category: 'Outros', cents: 36000, day: 5, every: 12, from: '2026-11'));
    final app = await pumpAt(tester, const Size(390, 844), state: state);
    await tester.tap(find.byIcon(Icons.event_note_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PillChip, 'Fixas'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('sinking-fund')), 200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    expect(find.text('CONTAS NÃO MENSAIS'), findsOneWidget);
    expect(find.text('ANUAL'), findsOneWidget, reason: 'the bill is marked yearly');
    expect(find.textContaining('30,00'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('sinking-fund')));
    await tester.pumpAndSettle();
    final goal = app.store.state.goals.single;
    expect((goal.name, goal.perCycle, goal.target), ('Reserva contas anuais', 3000, 36000));
    expect(find.textContaining('A guardar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('backspace in the description edits the description, not the amount', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    await openNova(tester);
    await tester.tap(find.text('4').last);
    await tester.tap(find.text('2').last);
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Cafe');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump();
    expect(descField(tester).controller!.text, 'Caf');
    expect(amountText(tester), '0,42', reason: 'keys typed in the description never reach the amount');
  });

  testWidgets('physical keyboard types the amount while it is selected; a letter starts the description',
      (tester) async {
    await pumpAt(tester, const Size(1440, 900));
    await openNova(tester);
    for (final k in [LogicalKeyboardKey.digit9, LogicalKeyboardKey.digit5, LogicalKeyboardKey.numpad0]) {
      await tester.sendKeyEvent(k);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(amountText(tester), '0,95');

    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(descField(tester).controller!.text, 'p');
    expect(descField(tester).focusNode!.hasFocus, isTrue);

    // tapping the amount selects it again and brings back the keypad
    await tester.tap(find.byKey(const ValueKey('nova-amount')));
    await tester.pumpAndSettle();
    expect(descField(tester).focusNode!.hasFocus, isFalse);
    expect(keypadShown(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(amountText(tester), '9,51');
    expect(descField(tester).controller!.text, 'p');
  });

  testWidgets('on-screen keypad works after typing a description and picking a category', (tester) async {
    await pumpAt(tester, const Size(375, 667));
    await openNova(tester);
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Pão');
    await tester.tap(find.text('Alimentação')); // a tap outside closes the system keyboard
    await tester.pumpAndSettle();
    expect(keypadShown(), isTrue);
    await tester.tap(find.text('8').last);
    await tester.tap(find.text('0').last);
    await tester.pump();
    expect(amountText(tester), '0,80');
    expect(descField(tester).controller!.text, 'Pão');
  });

  // The header reads "segunda, 2/11"; in landscape it gets a narrow column of its own.
  const pickerSizes = {
    'small phone': Size(320, 640),
    'phone': Size(375, 667),
    'phone landscape': Size(844, 390),
    'desktop': Size(1440, 900),
  };
  for (final MapEntry(key: name, value: size) in pickerSizes.entries) {
    testWidgets('calendar header keeps every word whole on $name', (tester) async {
      await pumpAt(tester, size, now: DateTime(2026, 11, 2)); // a Monday: "segunda"
      await openNova(tester);
      await tester.tap(dateButton);
      await tester.pumpAndSettle();
      final header = find.descendant(of: find.byType(DatePickerDialog), matching: find.textContaining('/11'));
      expect(header, findsOneWidget);
      final text = tester.widget<Text>(header).data!;
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: header, matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isFalse, reason: '"$text" was cut short');
      // each word sits on a single line
      var start = 0;
      for (final word in text.split(' ')) {
        final boxes = paragraph.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + word.length));
        expect(boxes.map((b) => b.top).toSet(), hasLength(1), reason: '"$word" breaks across lines');
        start += word.length + 1;
      }
      if (size.width < size.height) {
        final all = paragraph.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length));
        expect(all.map((b) => b.top).toSet(), hasLength(1), reason: 'portrait: weekday and date on one line');
      }
      expect(tester.takeException(), isNull);
    });
  }
}
