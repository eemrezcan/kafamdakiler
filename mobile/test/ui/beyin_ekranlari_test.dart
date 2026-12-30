import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/beyin.dart';
import 'package:kafamdakiler/ui/ara/ara_screen.dart';
import 'package:kafamdakiler/ui/ara/ara_view_model.dart';
import 'package:kafamdakiler/ui/ara/not_screen.dart';

import '../test_destek.dart';

void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  void telefonBoyu(WidgetTester tester, {double boy = 900}) {
    tester.view.physicalSize = Size(375, boy);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('Ara', () {
    const sonuclar = [
      AramaSonucu(yol: 'gelen/kitap-onerisi.md', baslik: 'Kitap önerisi', alan: 'gelen', alinti: 'Ayşe "Simyacı"yı önerdi.'),
      AramaSonucu(yol: 'projects/kitap-kulubu/gunluk/2026-11.md', baslik: 'kitap-kulubu günlüğü', proje: 'kitap-kulubu', alinti: 'Liste sayfası bitti.'),
    ];

    Future<AraViewModel> goster(WidgetTester tester) async {
      telefonBoyu(tester);
      final vm = AraViewModel(repo: ortam.beyin);
      await tester.pumpWidget(MaterialApp(home: AraScreen(viewModel: vm)));
      await tester.pump();
      return vm;
    }

    Future<void> ara(WidgetTester tester, String q) async {
      await tester.enterText(find.byType(TextField), q);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('starts with a hint and makes no call', (tester) async {
      await goster(tester);

      expect(find.textContaining('Notlarda, görevlerde'), findsOneWidget);
      expect(ortam.api.cagrilar, isEmpty);
    });

    testWidgets('searches the trimmed query and lists the hits with where they are from', (tester) async {
      ortam.api.aramaSonuclari = sonuclar;
      await goster(tester);

      await ara(tester, '  kitap  ');

      expect(ortam.api.cagrilar, ['beyinAra:kitap']);
      expect(find.text('Kitap önerisi'), findsOneWidget);
      expect(find.text('Liste sayfası bitti.'), findsOneWidget);
      expect(find.text('kitap-kulubu'), findsOneWidget);
      expect(find.text('gelen'), findsOneWidget);
    });

    testWidgets('an empty query does nothing; no hits says so', (tester) async {
      await goster(tester);

      await ara(tester, '   ');
      expect(ortam.api.cagrilar, isEmpty);

      await ara(tester, 'zebra');
      expect(find.textContaining('için sonuç yok'), findsOneWidget);
    });

    testWidgets('503 and 403: a message with a retry that searches again', (tester) async {
      ortam.api.beyinHatasi = 503;
      await goster(tester);
      await ara(tester, 'kitap');
      expect(find.textContaining('Beyin bağlı değil'), findsOneWidget);

      ortam.api.beyinHatasi = 403;
      await tester.tap(find.text('Tekrar dene'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('iznin yok'), findsOneWidget);

      ortam.api.beyinHatasi = null;
      ortam.api.aramaSonuclari = sonuclar;
      await tester.tap(find.text('Tekrar dene'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Kitap önerisi'), findsOneWidget);
      expect(ortam.api.cagrilar, ['beyinAra:kitap', 'beyinAra:kitap', 'beyinAra:kitap']);
    });

    testWidgets('offline: says the screen needs the internet', (tester) async {
      ortam.api.beyinCevrimdisi = true;
      await goster(tester);

      await ara(tester, 'kitap');

      expect(find.textContaining('internet ister'), findsOneWidget);
    });

    test('a hit opens the note by its path, escaped', () {
      expect(notRotasi('projects/a b/ç.md'), '/not?yol=projects%2Fa+b%2F%C3%A7.md');
      expect(Uri.parse(notRotasi('projects/a b/ç.md')).queryParameters['yol'], 'projects/a b/ç.md');
    });
  });

  group('Not', () {
    const not = BeyinNotu(
      yol: 'projects/kitap-kulubu/notlar/takvim-kutuphanesi.md',
      baslik: 'Takvim için kütüphane seçimi',
      etiketler: ['mimari', 'yazılım'],
      govde: '# Karar\n\nHazır bir **takvim bileşeni** kullanılacak.\n\n- ay görünümü\n- tıklanabilir gün\n\n![şema](https://example.com/x.png)\n',
    );

    Future<NotViewModel> goster(WidgetTester tester) async {
      telefonBoyu(tester);
      final vm = NotViewModel(repo: ortam.beyin, yol: not.yol);
      await vm.yukle();
      await tester.pumpWidget(MaterialApp(home: NotScreen(viewModel: vm)));
      await tester.pump();
      return vm;
    }

    testWidgets('renders the Markdown: headings, bold, lists, tags; images become their alt text', (tester) async {
      ortam.api.notlar = {not.yol: not};
      await goster(tester);

      expect(find.text('Takvim için kütüphane seçimi'), findsOneWidget, reason: 'app bar title');
      expect(find.text(not.yol), findsOneWidget);
      expect(find.text('mimari'), findsOneWidget);
      expect(find.textContaining('Karar', findRichText: true), findsOneWidget);
      expect(find.textContaining('takvim bileşeni', findRichText: true), findsOneWidget);
      expect(find.textContaining('ay görünümü', findRichText: true), findsOneWidget);
      expect(find.textContaining('# Karar', findRichText: true), findsNothing, reason: 'the # is syntax, not text');
      expect(find.textContaining('**', findRichText: true), findsNothing);
      expect(find.text('şema'), findsOneWidget, reason: 'the image is not fetched; its alt text stands in');
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a note that is not there (or hidden): 404 message; 503: not connected', (tester) async {
      await goster(tester);
      expect(find.textContaining('Bulunamadı'), findsOneWidget);

      ortam.api.beyinHatasi = 503;
      await tester.tap(find.text('Tekrar dene'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Beyin bağlı değil'), findsOneWidget);
    });
  });
}
