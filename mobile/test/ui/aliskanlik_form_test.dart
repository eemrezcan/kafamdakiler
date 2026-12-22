import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_form_screen.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_form_view_model.dart';

import '../test_destek.dart';

void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  testWidgets('Kaydet ends above the system navigation bar, not under it', (tester) async {
    const ekranYuksekligi = 800.0;
    const sistemCubugu = 48.0;
    tester.view.physicalSize = const Size(375, ekranYuksekligi);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = AliskanlikFormViewModel(repo: ortam.repo);
    addTearDown(vm.dispose);
    // The padding an edge-to-edge Android window reports for its navigation bar.
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: const EdgeInsets.only(bottom: sistemCubugu),
            viewPadding: const EdgeInsets.only(bottom: sistemCubugu),
          ),
          child: child!,
        ),
        home: AliskanlikFormScreen(viewModel: vm),
      ),
    );
    await tester.pump();

    await tester.scrollUntilVisible(find.text('Kaydet'), 200, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pump();

    expect(tester.getBottomLeft(find.widgetWithText(FilledButton, 'Kaydet')).dy, lessThanOrEqualTo(ekranYuksekligi - sistemCubugu));
  });

  testWidgets('the fields in the web order; yes/no hides the target direction; 360 dp with large text', (tester) async {
    tester.view.physicalSize = const Size(360, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = AliskanlikFormViewModel(repo: ortam.repo);
    addTearDown(vm.dispose);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
      home: AliskanlikFormScreen(viewModel: vm),
    ));
    await tester.pump();

    double y(String metin) => tester.getTopLeft(find.text(metin)).dy;
    final sira = ['TÜR', 'AD', 'İKON', 'RENK', 'ÖLÇÜ', 'HEDEF YÖNÜ', 'Günlük hedef', 'SIKLIK', 'Kaydet'].map(y).toList();
    expect(sira, [...sira]..sort());
    expect(find.text('Arşivle'), findsNothing);

    await tester.tap(find.text('Evet / hayır'));
    await tester.pump();
    expect(find.text('HEDEF YÖNÜ'), findsNothing);
    expect(find.text('Günlük hedef'), findsNothing);

    await tester.tap(find.text('Belirli günler'));
    await tester.pump();
    expect(find.text('Çar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new habit starts with the suggestions of its type; what was typed stays', (tester) async {
    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = AliskanlikFormViewModel(repo: ortam.repo);
    addTearDown(vm.dispose);
    await tester.pumpWidget(MaterialApp(home: AliskanlikFormScreen(viewModel: vm)));
    await tester.pump();
    expect(find.text('8'), findsOneWidget);
    expect(find.text('bardak'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Günlük hedef'), '12');
    await tester.tap(find.text('Raf'));
    await tester.pump();
    expect(find.text('12'), findsOneWidget);
    expect(find.text('sayfa'), findsOneWidget);
    expect(find.text('bardak'), findsNothing);
  });
}
