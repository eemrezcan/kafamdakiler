import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:kafamdakiler/data/models/aliskanlik.dart';
import 'package:kafamdakiler/data/models/enums.dart';
import 'package:kafamdakiler/data/models/oge.dart';
import 'package:kafamdakiler/data/models/gun.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_karti.dart';

import '../test_destek.dart';

/// The habit card of the Alışkanlıklar list: header, progress, quick entry, the last seven days and the shelf card.
void main() {
  final yazilan = <double>[];

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(yazilan.clear);

  Future<void> goster(WidgetTester tester, Aliskanlik a, {Size boyut = const Size(360, 800), double olcek = 1, bool yazabilir = true}) async {
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(olcek)), child: child!),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [AliskanlikKarti(aliskanlik: a, onTik: () {}, onMiktar: (_, y) => yazilan.add(y), onSayiGir: () {}, yazabilir: yazabilir)],
        ),
      ),
    ));
    await tester.pump();
  }

  double cubuk(WidgetTester tester) => tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator).first).value!;

  Color? cubukRengi(WidgetTester tester) => tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator).first).color;

  testWidgets('header "Her gün · Seri 3", bar, amount and the buttons; no strength, no pencil', (tester) async {
    await goster(tester, ornekAliskanlik(ad: 'Çok uzun bir alışkanlık adı taşmamalı ekranda', miktar: 6), olcek: 1.3);

    expect(find.text('Her gün · Seri 3'), findsOneWidget);
    expect(find.textContaining('Güç'), findsNothing);
    expect(find.byIcon(LucideIcons.pencil), findsNothing);
    expect(find.text('6 / 8 bardak'), findsOneWidget);
    expect(cubuk(tester), 0.75);
    expect(find.byTooltip('Bir artır'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a limit habit fills by amount / goal: empty at 0, red once past it', (tester) async {
    await goster(tester, ornekAliskanlik(yon: HedefYonu.enCok, hedef: 2, birim: 'fincan'));
    expect(find.text('0 / en çok 2 fincan'), findsOneWidget);
    expect(cubuk(tester), 0);

    await goster(tester, ornekAliskanlik(yon: HedefYonu.enCok, hedef: 2, birim: 'fincan', miktar: 3));
    expect(cubuk(tester), 1);
    expect(cubukRengi(tester), ThemeData().colorScheme.error);
  });

  testWidgets('a fractional goal steps by 0,5; a whole one by 1', (tester) async {
    await goster(tester, ornekAliskanlik(hedef: 2.5, birim: 'km', miktar: 1));
    await tester.tap(find.byTooltip('0,5 artır'));
    await tester.tap(find.byTooltip('0,5 azalt'));
    expect(yazilan, [1.5, 0.5]);

    yazilan.clear();
    await goster(tester, ornekAliskanlik(miktar: 1));
    await tester.tap(find.byTooltip('Bir artır'));
    expect(yazilan, [2]);
  });

  testWidgets('chosen weekdays are written with "Çar"; a weekly streak counts weeks', (tester) async {
    await goster(tester, _sikligi(Siklik.belirliGunler, gunler: const [HaftaGunu.car, HaftaGunu.cum]));
    expect(find.text('Çar, Cum · Seri 3'), findsOneWidget);

    await goster(tester, _sikligi(Siklik.haftadaN, haftalik: 3));
    expect(find.text('Haftada 3 gün · Seri 3 hafta'), findsOneWidget);
  });

  testWidgets('the last seven days, today on the right, as dots', (tester) async {
    Gun gun(int once, double deger, {bool planli = true}) =>
        Gun(tarih: sabitBugun.subtract(Duration(days: once)), miktar: deger * 8, deger: deger, planli: planli, guc: 0);
    final a = ornekAliskanlik().copyWith(sonGunler: [gun(6, 1), gun(5, 0.5), gun(4, 0), gun(3, 0, planli: false), gun(2, 0), gun(1, 1), gun(0, 0)]);
    await goster(tester, a);

    // 2026-10-31 is a Saturday.
    final adlar = tester.widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('son-gunler-a1')), matching: find.byType(Text))).map((t) => t.data);
    expect(adlar, ['Paz', 'Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt']);
    expect(find.byKey(const ValueKey('nokta-25-tamam')), findsOneWidget);
    expect(find.byKey(const ValueKey('nokta-26-kismen')), findsOneWidget);
    expect(find.byKey(const ValueKey('nokta-27-yapilmadi')), findsOneWidget);
    expect(find.byKey(const ValueKey('nokta-28-planliDegil')), findsOneWidget);
  });

  testWidgets('a reader sees the card without the write controls', (tester) async {
    await goster(tester, ornekAliskanlik(miktar: 6), yazabilir: false);

    expect(find.text('6 / 8 bardak'), findsOneWidget);
    expect(find.byTooltip('Bir artır'), findsNothing);
    expect(find.byTooltip('Bir azalt'), findsNothing);
  });

  testWidgets('a yes/no habit has only the tick button: no bar, no amount', (tester) async {
    await goster(tester, ornekAliskanlik(ad: 'Yoga', olcu: Olcu.evetHayir));
    expect(find.byTooltip('Yapıldı olarak işaretle'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('a shelf card: the position with its share, and no overflow at 360 dp with large text', (tester) async {
    const oge = OgeOzet(id: 'k1', ad: 'Kürk Mantolu Madonna', altBaslik: 'Sabahattin Ali', guncelKonum: 100, toplam: 356, ilerleme: 0.28);
    await goster(
      tester,
      ornekAliskanlik(id: 'r', ad: 'Kitap oku', tur: AliskanlikTuru.raf, birim: 'sayfa', hedef: 30, devamEdenler: const [oge]),
      olcek: 1.3,
    );

    expect(find.text('100 / 356 sayfa · %28'), findsOneWidget);
    expect(find.text('Okudum'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shelf card with several books: covers pick the book, the first one opens selected', (tester) async {
    const ilk = OgeOzet(id: 'k1', ad: 'Kürk Mantolu Madonna', guncelKonum: 59, toplam: 356, ilerleme: 0.17);
    const ikinci = OgeOzet(id: 'k2', ad: 'Tutunamayanlar', guncelKonum: 120, toplam: 724, ilerleme: 0.17);
    await goster(
      tester,
      ornekAliskanlik(id: 'r', ad: 'Kitap oku', tur: AliskanlikTuru.raf, birim: 'sayfa', hedef: 30, devamEdenler: const [ilk, ikinci]),
    );

    // Only the chosen book's details are shown; the API sends the most recent one first.
    expect(find.text('Kürk Mantolu Madonna'), findsOneWidget);
    expect(find.text('Tutunamayanlar'), findsNothing);

    await tester.tap(find.byTooltip('Tutunamayanlar'));
    await tester.pump();
    expect(find.text('Tutunamayanlar'), findsOneWidget);
    expect(find.text('Kürk Mantolu Madonna'), findsNothing);
    expect(find.text('Okudum'), findsOneWidget);
    expect(find.byTooltip('Kronometre'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Aliskanlik _sikligi(Siklik siklik, {List<HaftaGunu>? gunler, int? haftalik}) => Aliskanlik(
      id: 'a1',
      ad: 'Su iç',
      tur: AliskanlikTuru.sayac,
      ikon: 'droplet',
      renk: 'violet',
      olcu: Olcu.sayili,
      hedefYonu: HedefYonu.enAz,
      gunlukHedef: 8,
      birim: 'bardak',
      siklik: siklik,
      haftalikSayi: haftalik,
      gunler: gunler,
      sira: 0,
      arsivlendi: false,
      olusturulma: DateTime.utc(2026, 10, 1),
      seri: 3,
    );
