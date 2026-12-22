import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/models/beyin.dart';
import 'package:kafamdakiler/data/models/enums.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/models/hatirlatici.dart';
import 'package:kafamdakiler/ui/bugun/aliskanlik_seridi.dart';
import 'package:kafamdakiler/ui/bugun/bugun_screen.dart';
import 'package:kafamdakiler/ui/bugun/bugun_view_model.dart';
import 'package:kafamdakiler/ui/gun/gun_view_model.dart';
import 'package:kafamdakiler/ui/gun/saat_cizelgesi.dart';
import 'package:kafamdakiler/ui/gun/yapilacak_formu.dart';
import 'package:kafamdakiler/ui/gun/yapilacak_satiri.dart';
import 'package:kafamdakiler/ui/takvim/takvim_screen.dart';
import 'package:kafamdakiler/ui/takvim/takvim_view_model.dart';

import '../test_destek.dart';

/// The shared Bugün / Takvim screen contract (web = mobile): the row, the dots and their legend, the schedule, the actions of
/// the row's sheet, the bottom bar, and no overflow at 360 and 412 dp with 1.3 text.
void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Future<void> bekle(WidgetTester tester, [int ms = 150]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump();
    await tester.pump();
  }

  void ekran(WidgetTester tester, double genislik, [double olcek = 1]) {
    tester.view.physicalSize = Size(genislik, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = olcek;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  const uzun = 'Çok uzun bir iş adı: e-kampüsteki duyuruları, ödevleri ve sınav tarihlerini tek tek kontrol et';

  final isler = [
    const Yapilacak(kimlik: 'e:1', tur: YapilacakTuru.etkinlik, baslik: 'BLM4581 dersi', saat: '15:30', bitisSaati: '17:15', yer: 'A-204 amfisi'),
    const Yapilacak(
      kimlik: 'g:rapor',
      tur: YapilacakTuru.gorev,
      baslik: uzun,
      proje: 'okul',
      projeAdi: 'Bitirme projesi ve dersler',
      gecikmeGun: 16,
      tahminDk: 30,
      oncelik: 'yuksek',
      hatirlatici: HatirlaticiOzet(id: 'r', tekrar: Tekrar.aylik),
      gorevKimligi: 'rapor',
    ),
    ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'Saatli iş', saat: '10:00', tahminDk: 15),
    ornekYapilacak(kimlik: 'm:cc22dd', baslik: 'Bitmiş iş', durum: 'yapildi', tahminDk: 30, sureDk: 25),
    ornekYapilacak(kimlik: 'm:ee33ff', baslik: 'Saatsiz iş', tahminDk: 450),
  ];

  Future<GunViewModel> bugunAc(WidgetTester tester, {double genislik = 360, double olcek = 1}) async {
    ekran(tester, genislik, olcek);
    ortam.api.aliskanliklar = [
      ornekAliskanlik(id: 'raf', ad: 'Kitap oku', tur: AliskanlikTuru.raf, birim: 'sayfa', hedef: 30),
      ornekAliskanlik(id: 's', ad: 'Çok uzun bir alışkanlık adı taşmamalı', miktar: 5),
    ];
    ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(
      ozet: 'Bugün 4 iş var.',
      ogeler: isler,
      dunden: const [DundenKalan(maddeId: 'ab12cd', baslik: uzun, tahminDk: 20)],
    );
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
    final bugun = BugunViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
    final gun = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
    addTearDown(bugun.dispose);
    addTearDown(gun.dispose);
    await tester.runAsync(() async {
      await bugun.yukle();
      await gun.yukle();
    });
    final router = GoRouter(routes: [GoRoute(path: '/', builder: (c, s) => BugunScreen(viewModel: bugun, gun: gun))]);
    addTearDown(router.dispose);
    await tester.pumpWidget(testSarmalayici(ortam, kullanici, MaterialApp.router(theme: AppTheme.light, routerConfig: router)));
    await bekle(tester);
    return gun;
  }

  Future<TakvimViewModel> takvimAc(WidgetTester tester, {double genislik = 360, double olcek = 1}) async {
    ekran(tester, genislik, olcek);
    ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(ogeler: isler);
    ortam.api.takvimYaniti = TakvimAraligi(
      gunler: [
        TakvimGunu(tarih: DateTime.utc(2026, 10, 31), sayilar: const TakvimSayilari(plan: 1, gorev: 1, hatirlatici: 1, etkinlik: 1), yukAsimi: true),
        TakvimGunu(tarih: DateTime.utc(2026, 10, 28), sayilar: const TakvimSayilari(gorev: 2)),
      ],
      yaklasan: [isler[1]],
    );
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
    final vm = TakvimViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
    addTearDown(vm.dispose);
    await tester.runAsync(vm.yukle);
    await tester.pumpWidget(testSarmalayici(ortam, kullanici, MaterialApp(theme: AppTheme.light, home: TakvimScreen(viewModel: vm))));
    await bekle(tester);
    return vm;
  }

  /// Scrolls the screen down (or back up), so every row is laid out.
  Future<void> kaydir(WidgetTester tester, {bool yukari = false}) async {
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(CustomScrollView), Offset(0, yukari ? 500 : -500), warnIfMissed: false);
      await tester.pump();
    }
  }

  group('the row', () {
    test('the detail line in the shared order, the project by name, lateness marked red', () {
      expect(yapilacakAyrintilari(isler[0]).map((p) => p.metin), ['15:30–17:15', 'A-204 amfisi']);
      final gorev = yapilacakAyrintilari(isler[1]);
      expect(gorev.map((p) => p.metin), ['Bitirme projesi ve dersler', '16 gün gecikti', 'her ay', '30 dk']);
      expect(gorev.where((p) => p.gecikme).map((p) => p.metin), ['16 gün gecikti']);
      expect(yapilacakAyrintilari(isler[3]).map((p) => p.metin), ['30 dk', 'gerçek 25 dk']);
      expect(yapilacakAyrintilari(ornekYapilacak(proje: 'okul')).single.metin, 'okul', reason: 'an older server sends no name');
    });

    testWidgets('lateness is red on screen', (tester) async {
      await bugunAc(tester);
      final metin = tester.widget<Text>(find.byKey(const ValueKey('ayrinti-g:rapor')));
      final parcalar = <TextSpan>[];
      metin.textSpan!.visitChildren((s) {
        if (s is TextSpan) parcalar.add(s);
        return true;
      });
      expect(parcalar.firstWhere((s) => s.text == '16 gün gecikti').style!.color, AppTheme.light.colorScheme.error);
    });
  });

  test('a shelf habit with a daily goal shows "0 / 30"; without one the share of the book', () {
    expect(seritEtiketi(ornekAliskanlik(tur: AliskanlikTuru.raf, hedef: 30)), '0 / 30');
    expect(seritEtiketi(ornekAliskanlik(tur: AliskanlikTuru.raf, hedef: null)), 'Oku');
  });

  testWidgets('"Dünden kaldı" may take two lines', (tester) async {
    await bugunAc(tester);
    expect(tester.widget<Text>(find.textContaining('Dünden kaldı: ')).maxLines, 2);
  });

  for (final genislik in [360.0, 412.0]) {
    testWidgets('$genislik dp at 1.3 text: Bugün fits, list and schedule', (tester) async {
      final gun = await bugunAc(tester, genislik: genislik, olcek: 1.3);
      expect(tester.takeException(), isNull);
      await kaydir(tester);
      expect(tester.takeException(), isNull);
      await kaydir(tester, yukari: true);
      gun.saatSaat = true;
      await tester.pump();
      await kaydir(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('$genislik dp at 1.3 text: Takvim fits, week, month and schedule', (tester) async {
      final vm = await takvimAc(tester, genislik: genislik, olcek: 1.3);
      expect(tester.takeException(), isNull);
      await kaydir(tester);
      expect(tester.takeException(), isNull);
      await kaydir(tester, yukari: true);
      await tester.runAsync(() => vm.gorunumDegistir(TakvimGorunumu.ay));
      vm.gun.saatSaat = true;
      await tester.pump();
      expect(tester.takeException(), isNull);
      await kaydir(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('$genislik dp at 1.3 text: the form and the task list fit', (tester) async {
      ortam.api.acikGorevListesi = const [AcikGorev(kimlik: 'a', baslik: uzun, projeAdi: uzun)];
      await bugunAc(tester, genislik: genislik, olcek: 1.3);
      await tester.tap(find.byKey(const ValueKey('bugun-yeni')));
      await tester.pumpAndSettle();
      await bekle(tester);
      expect(find.byType(YapilacakFormu), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('yeni-gorev')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('yeni-gorev')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('gorev-a')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('$genislik dp: the five actions of a to-do stand in even rows, none alone', (tester) async {
      await bugunAc(tester, genislik: genislik, olcek: 1.3);
      await tester.scrollUntilVisible(find.text('Saatli iş'), 200, scrollable: find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saatli iş'));
      await tester.pumpAndSettle();

      final ustler = <double, int>{};
      for (final a in ['oge-hatirlatici', 'oge-devret', 'oge-duzenle', 'oge-sure', 'oge-sil']) {
        final ust = tester.getTopLeft(find.byKey(ValueKey(a))).dy;
        ustler[ust] = (ustler[ust] ?? 0) + 1;
      }
      expect(ustler.values.toList(), [3, 2]);
      expect(tester.takeException(), isNull);
    });
  }

  group('the calendar', () {
    test('only as many weeks as the month needs', () {
      expect(ayHaftaSayisi(DateTime.utc(2027, 2, 10)), 4, reason: '1 Feb 2027 is a Monday, 28 days');
      expect(ayHaftaSayisi(DateTime.utc(2026, 12, 22)), 5);
      expect(ayHaftaSayisi(DateTime.utc(2026, 8, 1)), 6, reason: '1 Aug 2026 is a Saturday, 31 days');
    });

    testWidgets('a dot per kind in its colour; the legend only in the month view', (tester) async {
      final vm = await takvimAc(tester);
      final gun = find.byKey(const ValueKey('takvim-gun-31-10'));
      final renkler = <Color?>{};
      for (final ad in ['Yapılacak', 'Görev', 'Hatırlatıcı', 'Etkinlik', 'Sığmıyor']) {
        final nokta = find.descendant(of: gun, matching: find.byKey(ValueKey('nokta-$ad')));
        expect(nokta, findsOneWidget, reason: ad);
        renkler.add((tester.widget<Container>(nokta).decoration! as BoxDecoration).color);
      }
      expect(renkler, hasLength(5));
      expect(find.byKey(const ValueKey('takvim-aciklama')), findsNothing);

      await tester.runAsync(() => vm.gorunumDegistir(TakvimGorunumu.ay));
      await tester.pump();
      expect(find.byKey(const ValueKey('takvim-aciklama')), findsOneWidget);
    });
  });

  group('the schedule', () {
    Future<void> cizelge(WidgetTester tester, List<Yapilacak> ogeler, {DateTime Function()? simdi}) async {
      ekran(tester, 390);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: SingleChildScrollView(child: SaatCizelgesi(ogeler: ogeler, onAc: (_) {}, simdi: simdi))),
      ));
    }

    testWidgets('07:00 to 22:00, wider only for a row outside', (tester) async {
      await cizelge(tester, const []);
      expect(find.text('07:00'), findsOneWidget);
      expect(find.text('06:00'), findsNothing);
      expect(find.text('21:00'), findsOneWidget);
      expect(find.text('22:00'), findsNothing, reason: 'the grid ends there');

      await cizelge(tester, [ornekYapilacak(saat: '05:30', tahminDk: 30)]);
      expect(find.text('05:00'), findsOneWidget);
    });

    testWidgets('a block says its title and hours, short ones too; colours by kind', (tester) async {
      await cizelge(tester, [
        ornekYapilacak(kimlik: 'm:a', baslik: 'Kısa', saat: '10:00', tahminDk: 15),
        ornekYapilacak(kimlik: 'm:b', baslik: 'Uzunca', saat: '12:00', tahminDk: 60),
      ]);
      expect(find.text('10:00–10:15'), findsOneWidget);
      expect(find.text('12:00–13:00'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final context = tester.element(find.byType(SaatCizelgesi));
      final renk = AppTheme.light.colorScheme;
      Color r(Yapilacak o) => blokRengi(context, o);
      expect(r(ornekYapilacak(oncelik: 'yuksek')), renk.error);
      expect(r(ornekYapilacak(oncelik: 'dusuk')), renk.outline);
      expect(r(ornekYapilacak(kimlik: 'g:x')), renk.primary, reason: 'no priority counts as normal');
      expect({r(isler[0]), r(ornekYapilacak(kimlik: 'h:x')), renk.primary}, hasLength(3));
    });

    testWidgets('the "şu an" line only when a clock is given (today)', (tester) async {
      await cizelge(tester, const []);
      expect(find.byKey(const ValueKey('cizelge-simdi')), findsNothing);

      // 09:00Z is 12:00 in Istanbul: five hours under the top at 56 dp an hour.
      await cizelge(tester, const [], simdi: () => sabitAn);
      final cizgi = tester.getCenter(find.byKey(const ValueKey('cizelge-simdi'))).dy;
      final ust = tester.getTopLeft(find.byType(SaatCizelgesi)).dy;
      expect(cizgi - ust, closeTo(5 * 56, 1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Takvim draws the line on today only', (tester) async {
      final vm = await takvimAc(tester);
      vm.gun.saatSaat = true;
      await tester.pump();
      expect(find.byKey(const ValueKey('cizelge-simdi')), findsOneWidget);

      ortam.api.gunGorunumleri['2026-10-28'] = ornekGun(tarih: DateTime.utc(2026, 10, 28), bugun: false, ogeler: isler);
      await tester.runAsync(() => vm.sec(DateTime.utc(2026, 10, 28)));
      await bekle(tester);
      expect(find.byType(SaatCizelgesi), findsOneWidget);
      expect(find.byKey(const ValueKey('cizelge-simdi')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('the bottom bar\'s selected icon is the accent colour, light and dark', () {
    for (final tema in [AppTheme.light, AppTheme.dark]) {
      final ikon = tema.navigationBarTheme.iconTheme!;
      expect(ikon.resolve({WidgetState.selected})!.color, tema.colorScheme.primary);
      expect(ikon.resolve({})!.color, tema.colorScheme.onSurfaceVariant);
    }
  });

  test('the open tasks are read as the API writes them; the phone-only name is not sent', () {
    final g = AcikGorev.fromJson({'kimlik': 'a', 'baslik': 'A', 'proje': 'p', 'projeAdi': 'P', 'bitis': '2026-12-25', 'oncelik': null});
    expect((g.projeAdi, g.bitis), ('P', DateTime.utc(2026, 12, 25)));
    expect(const YeniOgeYaz(baslik: 'x', projeAdi: 'P').govde(), isNot(contains('projeAdi')));
  });
}
