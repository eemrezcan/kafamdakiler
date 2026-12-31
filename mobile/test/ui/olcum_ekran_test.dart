import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/models/ben.dart';
import 'package:kafamdakiler/data/models/spor.dart';
import 'package:kafamdakiler/data/repositories/aliskanlik_repository.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/kilo_repository.dart';
import 'package:kafamdakiler/data/repositories/kullanici_repository.dart';
import 'package:kafamdakiler/data/repositories/spor_repository.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/data/services/ekran_tutucu.dart';
import 'package:kafamdakiler/routing/router.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_liste_screen.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_liste_view_model.dart';
import 'package:kafamdakiler/ui/olcum/olcum_bolumu.dart';
import 'package:kafamdakiler/ui/olcum/olcum_ortak.dart';
import 'package:provider/provider.dart';

import '../data/sahte_olcum.dart';
import '../ekran_goruntusu.dart';
import '../test_destek.dart';

class _SahteEkran implements EkranTutucu {
  final List<bool> cagrilar = [];

  @override
  Future<void> tut(bool acik) async => cagrilar.add(acik);
}

/// The workout and weight screens with their real routes and repositories, against a small fake server.
void main() {
  late AppDatabase db;
  late SahteOlcum sunucu;
  late Esitleyici esitleyici;
  late SporRepository spor;
  late KiloRepository kilo;
  late KullaniciRepository kullanici;
  late _SahteEkran ekran;
  late GoRouter router;
  // Thursday 31 December 2026, 18:00 in Istanbul.
  var an = DateTime.utc(2026, 12, 31, 15);

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await ekranHazirla();
  });

  setUp(() {
    an = DateTime.utc(2026, 12, 31, 15);
    db = AppDatabase(NativeDatabase.memory());
    sunucu = SahteOlcum();
    final api = ApiService(Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = sunucu.adapter);
    DateTime simdi() => an = an.add(const Duration(seconds: 1));
    esitleyici = Esitleyici(api: api, db: db, simdi: simdi);
    spor = SporRepository(api: api, db: db, esitleyici: esitleyici, simdi: simdi);
    kilo = KiloRepository(api: api, db: db, esitleyici: esitleyici, simdi: simdi);
    ekran = _SahteEkran();
  });

  /// Real time for drift and the fake server, and frames for what they changed.
  Future<void> bekle(WidgetTester tester, [int tur = 25]) async {
    for (var i = 0; i < tur; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  /// Ends the screens and waits for the writes and sends they started before the database closes.
  Future<void> kapat(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await bekle(tester);
    router.dispose();
    await tester.runAsync(() async {
      await spor.yazilanlariBekle();
      await esitleyici.gonderVeBekle();
      await db.close();
    });
  }

  Future<void> ac(
    WidgetTester tester,
    String? yol, {
    Size boyut = const Size(360, 800),
    double yazi = 1,
    ThemeMode tema = ThemeMode.light,
    double klavye = 0,
    Ben? ben,
    Widget Function(BuildContext)? kok,
  }) async {
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    kullanici = KullaniciRepository(api: SahteApi(ben_: ben ?? const Ben(id: 'u', email: 'x@y.z', roller: ['Sahip'], izinler: [])), db: db);
    await tester.runAsync(() => kullanici.yukle());
    router = GoRouter(routes: [
      GoRoute(path: '/', builder: (c, _) => kok?.call(c) ?? const Scaffold(body: Text('kök'))),
      ...olcumRotalari(ekran: ekran),
    ]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<KullaniciRepository>.value(value: kullanici),
          ChangeNotifierProvider<Esitleyici>.value(value: esitleyici),
          ChangeNotifierProvider<SporRepository>.value(value: spor),
          ChangeNotifierProvider<KiloRepository>.value(value: kilo),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: tema,
          locale: const Locale('tr'),
          supportedLocales: const [Locale('tr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routerConfig: router,
          builder: (c, child) => EkranSarmalayici(
            child: MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), viewInsets: EdgeInsets.only(bottom: klavye)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await bekle(tester);
    if (yol != null) {
      router.push(yol);
      await bekle(tester);
    }
  }

  Future<void> bas(WidgetTester tester, Finder hedef) async {
    // A focused field scrolls itself into view with an animation; a list that moves takes no taps.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(hedef);
    await tester.pump(const Duration(milliseconds: 300));
    // An unfocused set field takes no pointers itself; its wrapper does.
    final alan = hedef.evaluate().first.widget;
    await tester.tap(hedef, warnIfMissed: alan is! TextField);
    await bekle(tester);
  }

  /// Scrolls a lazy list until [hedef] is built.
  Future<void> bul(WidgetTester tester, Finder hedef) async {
    await tester.scrollUntilVisible(hedef, 200, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 100));
  }

  Finder onay(String ad) => find.byTooltip(ad);

  /// A chart's sentence for a screen reader.
  Finder ozetli(String desen) =>
      find.byWidgetPredicate((w) => w is Semantics && RegExp(desen).hasMatch(w.properties.label ?? ''));

  String alan(WidgetTester tester, Finder f) => tester.widget<TextField>(f).controller!.text;

  Finder kiloAlani(int set) => find.byWidgetPredicate((w) => w is TextField && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('kilo-')).at(set);

  Finder sayiAlani(int set) => find.byWidgetPredicate((w) => w is TextField && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('sayi-')).at(set);

  Map<String, dynamic> kiloGrafigi(String aralik) => {
        'aralik': aralik,
        'baslangic': '2026-12-01',
        'bitis': '2026-12-31',
        'adim': aralik == '6a' || aralik == '1y' ? 'hafta' : 'olcum',
        'olcumSayisi': 3,
        'ilk': 83,
        'son': 82,
        'fark': -1,
        'enDusuk': 82,
        'enYuksek': 83,
        'hedefKg': 78,
        'noktalar': [
          {'tarih': '2026-12-01', 'bitis': '2026-12-01', 'kg': 83, 'ortalama': 83, 'olcumSayisi': 1},
          // A week nobody weighed in: a gap.
          {'tarih': '2026-12-08', 'bitis': '2026-12-14', 'kg': null, 'ortalama': null, 'olcumSayisi': 0},
          {'tarih': '2026-12-20', 'bitis': '2026-12-20', 'kg': 82.6, 'ortalama': 82.6, 'olcumSayisi': 1},
          {'tarih': '2026-12-31', 'bitis': '2026-12-31', 'kg': 82, 'ortalama': 82.3, 'olcumSayisi': 1},
        ],
      };

  Map<String, dynamic> sporGrafigi(String aralik) => {
        'aralik': aralik,
        'baslangic': '2026-12-01',
        'bitis': '2026-12-31',
        'adim': aralik == '1y' ? 'ay' : 'hafta',
        'antrenmanSayisi': 4,
        'setSayisi': 36,
        'hacim': 12500,
        'enAgir': 70,
        'noktalar': [
          {'baslangic': '2026-12-07', 'bitis': '2026-12-13', 'antrenmanSayisi': 2, 'setSayisi': 18, 'hacim': 6000, 'enAgir': 65},
          {'baslangic': '2026-12-14', 'bitis': '2026-12-20', 'antrenmanSayisi': 0, 'setSayisi': 0, 'hacim': 0, 'enAgir': null},
          {'baslangic': '2026-12-21', 'bitis': '2026-12-27', 'antrenmanSayisi': 2, 'setSayisi': 18, 'hacim': 6500, 'enAgir': 70},
        ],
        'kasGruplari': [
          {'kasGrubu': 'gogus', 'haftalikOrtalama': 4.5, 'buHafta': 3},
        ],
      };

  void gecmisKilolar() {
    sunucu.kilolar.addAll([
      {'id': 'k2', 'gun': '2026-12-30', 'kg': 82.0},
      {'id': 'k1', 'gun': '2026-12-20', 'kg': 82.6},
    ]);
  }

  group('kilo', () {
    testWidgets('quick entry takes a comma, asks about a number far off and explains a wrong one', (tester) async {
      gecmisKilolar();
      await ac(tester, '/kilo');
      final giris = find.byKey(const ValueKey('kilo-alani'));
      final kaydet = find.widgetWithText(FilledButton, 'Kaydet');

      await tester.enterText(giris, 'seksen');
      await bas(tester, kaydet);
      expect(find.text('Kiloyu sayı olarak yaz, ör. 82,5.'), findsOneWidget);

      await tester.enterText(giris, '500');
      await bas(tester, kaydet);
      await bas(tester, find.text('Evet, kaydet'));
      expect(find.text('Kilo 20 ile 400 arasında olmalı.'), findsOneWidget);
      expect(alan(tester, giris), '500', reason: 'a refused value stays in the field');

      await tester.enterText(giris, '92');
      await bas(tester, kaydet);
      expect(find.text('82 yerine 92 yazdın, doğru mu?'), findsOneWidget);
      await bas(tester, find.text('Düzelt'));
      expect(alan(tester, giris), '92');
      expect(sunucu.yazmalar, isEmpty);

      await tester.enterText(giris, '82,4');
      await bas(tester, kaydet);
      expect(find.text('Kilo kaydedildi'), findsOneWidget);
      expect(alan(tester, giris), isEmpty);
      expect(sunucu.govde('POST /api/kilo'), containsPair('kg', 82.4));
      await bul(tester, find.widgetWithText(ListTile, '82,4 kg'));

      await kapat(tester);
    });

    testWidgets('a measurement is corrected and deleted from the list', (tester) async {
      gecmisKilolar();
      await ac(tester, '/kilo');
      await bul(tester, find.widgetWithText(ListTile, '82,6 kg'));

      await bas(tester, find.descendant(of: find.widgetWithText(ListTile, '82,6 kg'), matching: find.byType(PopupMenuButton<bool>)));
      await bas(tester, find.text('Düzenle'));
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '82,9');
      await bas(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Kaydet')));
      expect(find.text('Ölçüm güncellendi'), findsOneWidget);
      await bul(tester, find.widgetWithText(ListTile, '82,9 kg'));

      await bas(tester, find.descendant(of: find.widgetWithText(ListTile, '82,9 kg'), matching: find.byType(PopupMenuButton<bool>)));
      await bas(tester, find.text('Sil'));
      expect(find.text('20 Aralık: 82,9 kg. Geri alınamaz.'), findsOneWidget);
      await bas(tester, find.widgetWithText(FilledButton, 'Sil'));
      expect(find.widgetWithText(ListTile, '82,9 kg'), findsNothing);
      expect(sunucu.yazmalar, ['PUT /api/kilo/k1', 'DELETE /api/kilo/k1']);

      await kapat(tester);
    });

    testWidgets('the four ranges, the picked one stays, an empty period says so', (tester) async {
      for (final a in ['1a', '3a', '6a']) {
        sunucu.kiloGrafikleri[a] = kiloGrafigi(a);
      }
      gecmisKilolar();
      await ac(tester, '/kilo');
      await bul(tester, find.byKey(const ValueKey('aralik-1a')));
      bool secili(String a) => tester.widget<ChoiceChip>(find.byKey(ValueKey('aralik-$a'))).selected;
      expect(secili('1a'), isTrue, reason: 'one month to start with');
      expect(ozetli('^Kilo grafiği, 1 Aralık – 31 Aralık: ilk 83 kg, son 82 kg.*hedef 78 kg'), findsOneWidget);
      expect(find.textContaining('Çizgi 7 günlük ortalama'), findsOneWidget);

      await bas(tester, find.byKey(const ValueKey('aralik-6a')));
      expect(secili('6a'), isTrue);
      expect(find.textContaining('haftalık ortalama'), findsWidgets);

      await bas(tester, find.byKey(const ValueKey('aralik-3a')));
      expect(secili('3a'), isTrue);

      await bas(tester, find.byKey(const ValueKey('aralik-1y')));
      expect(secili('1y'), isTrue);
      expect(find.text('Bu dönemde ölçüm yok.'), findsOneWidget);

      // A write refreshes the screen; the range picked stays.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await bekle(tester);
      await tester.enterText(find.byKey(const ValueKey('kilo-alani')), '82,1');
      await bas(tester, find.widgetWithText(FilledButton, 'Kaydet'));
      await bul(tester, find.byKey(const ValueKey('aralik-1y')));
      expect(secili('1y'), isTrue);

      await kapat(tester);
    });

    testWidgets('offline: the last chart shows and says so, and a weighing is kept', (tester) async {
      sunucu.kiloGrafikleri['1a'] = kiloGrafigi('1a');
      gecmisKilolar();
      await tester.runAsync(() async {
        await kilo.yenile();
        await kilo.grafik('1a');
      });
      sunucu.cevrimdisi = true;
      await ac(tester, '/kilo');

      expect(find.text('Çevrimdışı: telefonda kalan kayıtlar gösteriliyor.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('kilo-alani')), '82,2');
      await bas(tester, find.widgetWithText(FilledButton, 'Kaydet'));
      expect(find.text('Kilo kaydedildi'), findsOneWidget);
      await bul(tester, find.textContaining('tarihinde alınan kayıt gösteriliyor.'));
      await bul(tester, find.byKey(const ValueKey('aralik-3a')));
      await bas(tester, find.byKey(const ValueKey('aralik-3a')));
      expect(find.text('Bağlantı yok; bu aralığın grafiği henüz alınmadı.'), findsOneWidget);
      await bul(tester, find.widgetWithText(ListTile, '82,2 kg'));

      sunucu.cevrimdisi = false;
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.kilolar.first, containsPair('kg', 82.2));
      await kapat(tester);
    });
  });

  group('spor', () {
    testWidgets('start, confirm, change the weight, finish: only the confirmed sets are sent', (tester) async {
      await ac(tester, '/spor');
      expect(find.text('Sıradaki gün'.toUpperCase()), findsNothing, reason: 'Turkish capitals');
      expect(find.text('SIRADAKİ GÜN'), findsOneWidget);
      expect(find.text('Bench press 3 × 8-10'), findsOneWidget);

      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));
      expect(find.text('Geçen sefer (28 Aralık): 60 kg × 10 · 60 kg × 10 · 60 kg × 10'), findsOneWidget);
      expect(find.text('3 × 8-10'), findsOneWidget);
      expect(alan(tester, kiloAlani(0)), '60');
      expect(alan(tester, sayiAlani(0)), '10');
      expect(ekran.cagrilar, [true], reason: 'the screen stays on while the workout is open');

      // − / + by the step, and the later sets follow.
      await bas(tester, find.byTooltip('Bench press, set 1: kiloyu artır'));
      expect(alan(tester, kiloAlani(0)), '62,5');
      expect(alan(tester, kiloAlani(2)), '62,5');
      await bas(tester, find.byTooltip('Bench press, set 1: kiloyu azalt'));
      expect(alan(tester, kiloAlani(1)), '60');

      await tester.enterText(kiloAlani(0), '65');
      await bekle(tester);
      expect(alan(tester, kiloAlani(1)), '65');
      await bas(tester, onay('Bench press, set 1: yapıldı'));
      expect(find.text('65 kg × 10'), findsOneWidget);
      expect(find.byTooltip('Bench press, set 1: onayı geri al'), findsOneWidget);
      await tester.runAsync(esitleyici.gonderVeBekle);
      final id = sunucu.antrenmanlar.keys.single;
      expect(sunucu.setler(id), ['65.0×10']);

      await bas(tester, find.byTooltip('Bench press, set 1: onayı geri al'));
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.setler(id), isEmpty);
      await bas(tester, onay('Bench press, set 1: yapıldı'));

      await bul(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Antrenmanı bitir'));
      expect(find.text('2 set onaylanmadı.'), findsOneWidget);
      await bas(tester, find.text('Geri dön'));
      expect(find.text('Antrenmanı bitir'), findsOneWidget);
      await bas(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Yine de bitir'));
      expect(find.text('Antrenman bitti; 2 onaylanmamış set kaydedilmedi'), findsOneWidget);
      expect(ekran.cagrilar, [true, false]);
      expect(find.text('Sıradaki gün'), findsNothing);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await bekle(tester);
      expect(find.text('Bu hafta 2 antrenman'), findsOneWidget);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.antrenmanlar[id]!['bitti'], isTrue);
      await kapat(tester);
    });

    testWidgets('a half done workout is there after the app is closed, and "Devam et" opens it', (tester) async {
      sunucu.cevrimdisi = false;
      await tester.runAsync(spor.yenile);
      sunucu.cevrimdisi = true;
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));
      await bas(tester, onay('Bench press, set 1: yapıldı'));
      await tester.enterText(kiloAlani(0), '57,5');
      await bekle(tester);

      // Closed with a field open: a new screen reads the phone again.
      await tester.pumpWidget(const SizedBox());
      await bekle(tester);
      router.dispose();
      await ac(tester, '/spor');

      expect(find.text('YARIM KALAN ANTRENMAN'), findsOneWidget);
      expect(find.textContaining('1 set yapıldı'), findsOneWidget);
      await bas(tester, find.text('Devam et'));
      expect(find.text('60 kg × 10'), findsOneWidget);
      expect(alan(tester, kiloAlani(0)), '57,5');
      await kapat(tester);
    });

    testWidgets('a set is swiped away and brought back; a wrong value is explained and not confirmed', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));

      await tester.enterText(kiloAlani(0), '5000');
      await bekle(tester);
      await bas(tester, onay('Bench press, set 1: yapıldı'));
      expect(find.text('Kilo 0 ile 1000 arasında, en çok iki ondalıklı olmalı.'), findsOneWidget);
      expect(find.byTooltip('Bench press, set 1: onayı geri al'), findsNothing);
      // A tap focuses a field with its old value selected, so typing replaces it.
      await bas(tester, sayiAlani(1));
      final secim = tester.widget<TextField>(sayiAlani(1)).controller!.selection;
      expect((secim.start, secim.end), (0, 2));
      await tester.enterText(sayiAlani(0), '');
      await tester.enterText(kiloAlani(0), '60');
      await bekle(tester);
      await bas(tester, onay('Bench press, set 1: yapıldı'));
      expect(find.text('Tekrar sayısını yaz.'), findsOneWidget);

      // The swipe starts on the reps field: the fields take most of the row.
      // In small steps, as a finger moves. The unfocused field itself takes no
      // pointers on purpose, so the finder is only the starting point.
      await tester.timedDrag(sayiAlani(2), const Offset(-300, 0), const Duration(milliseconds: 300), warnIfMissed: false);
      await bekle(tester);
      expect(find.text('Set silindi'), findsOneWidget);
      expect(find.byTooltip('Bench press, set 3: yapıldı'), findsNothing);
      await bas(tester, find.text('Geri al'));
      expect(find.byTooltip('Bench press, set 3: yapıldı'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await kapat(tester);
    });

    testWidgets('a double tap on the check mark does not take the confirmation back', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));
      final dugme = onay('Bench press, set 1: yapıldı');
      await tester.ensureVisible(dugme);
      await tester.pump(const Duration(milliseconds: 300));
      final yer = tester.getCenter(dugme);
      await tester.tapAt(yer);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(yer);
      await bekle(tester);
      final geri = onay('Bench press, set 1: onayı geri al');
      expect(geri, findsOneWidget);
      // A tap a moment later does.
      await bas(tester, geri);
      expect(dugme, findsOneWidget);
      await kapat(tester);
    });

    testWidgets('a correction of a finished workout is kept when the screen is left mid typing', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));
      await bas(tester, onay('Bench press, set 1: yapıldı'));
      await bul(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Yine de bitir'));
      await tester.runAsync(esitleyici.gonderVeBekle);
      final id = sunucu.antrenmanlar.keys.single;

      router.push('/spor/antrenman/$id');
      await bekle(tester);
      await tester.enterText(sayiAlani(0), '7');
      await bekle(tester);
      await tester.tap(find.byType(BackButton).last);
      await bekle(tester);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.setler(id).single, endsWith('×7'));
      await kapat(tester);
    });

    testWidgets('a workout that is not there is explained, with and without a connection', (tester) async {
      await ac(tester, '/spor/antrenman/yok');
      expect(find.textContaining('Kayıt bulunamadı'), findsOneWidget);
      sunucu.cevrimdisi = true;
      router.push('/spor/antrenman/yok-iki');
      await bekle(tester);
      expect(find.textContaining('Sunucuya ulaşılamadı'), findsOneWidget);
      await kapat(tester);
    });

    testWidgets('without a confirmed set nothing is kept', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));
      await bul(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Antrenmanı bitir'));
      expect(find.text('Hiç set onaylanmadı.'), findsOneWidget);
      await bas(tester, find.text('Yine de bitir'));
      expect(find.text('Onaylanan set olmadığı için antrenman kaydedilmedi'), findsOneWidget);
      expect(find.text('SIRADAKİ GÜN'), findsOneWidget);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.antrenmanlar, isEmpty);
      await kapat(tester);
    });

    testWidgets('the exercise menu, adding and removing exercises, and updating the day on finishing', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));

      await bas(tester, find.byTooltip('Bench press seçenekleri'));
      await bas(tester, find.text('Isınma seti ekle'));
      expect(find.text('I'), findsOneWidget);
      await bas(tester, find.byTooltip('Bench press seçenekleri'));
      await bas(tester, find.text('Bugün atla'));
      expect(find.text('Bugün atlandı.'), findsOneWidget);
      await bas(tester, find.text('Atlamayı geri al'));

      await bul(tester, find.text('Hareket ekle'));
      await bas(tester, find.text('Hareket ekle'));
      await bas(tester, find.widgetWithText(ListTile, 'Barbell row'));
      await bul(tester, find.byTooltip('Barbell row seçenekleri'));
      await bas(tester, find.byTooltip('Barbell row seçenekleri'));
      expect(find.text('Bugünlük değiştir'), findsOneWidget);
      await bas(tester, find.text('Yukarı taşı'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await bekle(tester);
      await bas(tester, find.byTooltip('Barbell row seçenekleri'));
      expect(find.text('Yukarı taşı'), findsNothing, reason: 'it is the first now');
      await bas(tester, find.text('Geçmişi ve grafiği'));
      expect(find.text('Bu hareket henüz yapılmadı.'), findsWidgets);
      await tester.tap(find.byType(BackButton).last);
      await bekle(tester);

      await bas(tester, find.byTooltip('Barbell row seçenekleri'));
      await bas(tester, find.text('Hareketi çıkar'));
      expect(find.text('Barbell row bu antrenmandan çıkarılsın mı?'), findsOneWidget);
      await bas(tester, find.text('Çıkar'));
      expect(find.byTooltip('Barbell row seçenekleri'), findsNothing);

      await bas(tester, onay('Bench press, set 1: yapıldı'));
      await bul(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Antrenmanı bitir'));
      expect(find.text('Hareketler ya da set sayıları günden farklı.'), findsOneWidget);
      expect(tester.widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>)).groupValue, isFalse, reason: 'only today by default');
      await bas(tester, find.text('Günü de güncelle'));
      await bas(tester, find.text('Yine de bitir'));
      expect(find.textContaining('gün güncellendi'), findsOneWidget);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.govde('POST /api/spor/antrenmanlar'), isNotNull);
      await kapat(tester);
    });

    testWidgets('a finished workout is corrected in place', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));
      await bas(tester, onay('Bench press, set 1: yapıldı'));
      await bul(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Yine de bitir'));
      await tester.runAsync(esitleyici.gonderVeBekle);

      await bul(tester, find.text('İtiş · 31 Aralık'));
      await bas(tester, find.text('İtiş · 31 Aralık'));
      expect(find.text('Antrenmanı bitir'), findsNothing);
      expect(ekran.cagrilar, [true, false], reason: 'a finished workout does not keep the screen on');
      expect(alan(tester, kiloAlani(0)), '60');

      await tester.enterText(kiloAlani(0), '70');
      // Left with the field still open: the correction is not lost.
      await tester.tap(find.byType(BackButton).last);
      await bekle(tester);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.setler(sunucu.antrenmanlar.keys.single), ['70.0×10']);
      await kapat(tester);
    });

    testWidgets('days: add, edit targets, a wrong number is explained; exercises: add, range refused, archive', (tester) async {
      await ac(tester, '/spor/gunler');
      expect(find.text('Günler bu sırayla döner.'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'İtiş'), findsOneWidget);
      await bas(tester, find.widgetWithText(ListTile, 'İtiş'));
      await tester.enterText(find.byKey(const ValueKey('g1-1-Set')), '');
      await bul(tester, find.text('Günü kaydet'));
      await bas(tester, find.text('Günü kaydet'));
      expect(find.text('Bench press: sayıları tam sayı olarak yaz.'), findsOneWidget);
      await tester.tap(find.byType(BackButton).last);
      await bekle(tester);
      expect(find.text('Kaydedilmemiş değişiklik var'), findsOneWidget);
      await bas(tester, find.text('Çık'));
      expect(find.text('Günler bu sırayla döner.'), findsOneWidget);

      router.push('/spor/hareketler');
      await bekle(tester);
      await bas(tester, find.widgetWithText(FilledButton, 'Hareket ekle'));
      await bas(tester, find.widgetWithText(FilledButton, 'Ekle'));
      expect(find.text('Ad zorunlu.'), findsOneWidget);
      await bas(tester, find.text('Vazgeç'));
      await kapat(tester);
    });

    testWidgets('the workout chart: ranges, the empty sentence, the summary for a screen reader', (tester) async {
      sunucu.sporGrafikleri['1a'] = sporGrafigi('1a');
      sunucu.sporGrafikleri['1y'] = sporGrafigi('1y');
      await ac(tester, '/spor');
      await bul(tester, find.text('Kas grubu başına set'));
      expect(ozetli('^Antrenman sayısı grafiği, .*haftalık, en yüksek 2 antrenman'), findsOneWidget);
      expect(find.text('haftada ortalama 4,5 · bu hafta 3'), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await bekle(tester);
      await bul(tester, find.byKey(const ValueKey('aralik-3a')));
      await bas(tester, find.byKey(const ValueKey('aralik-3a')));
      expect(find.text('Bu dönemde antrenman yok.'), findsOneWidget);
      await bas(tester, find.byKey(const ValueKey('aralik-1y')));
      expect(find.textContaining('aylık'), findsWidgets);
      await bas(tester, find.byKey(const ValueKey('aralik-6a')));
      expect(find.text('Bu dönemde antrenman yok.'), findsOneWidget);
      await kapat(tester);
    });

    testWidgets('an assistant who may only read sees no write buttons, and one without the permission is not asked', (tester) async {
      await tester.runAsync(spor.yenile);
      await ac(tester, '/spor', ben: const Ben(id: 'a', email: 'a@b.c', roller: ['Asistan'], izinler: ['spor.oku']));
      expect(find.widgetWithText(FilledButton, 'Başlat'), findsNothing);
      expect(find.text('Geçmiş tarihli antrenman ekle'), findsNothing);
      expect(find.text('Antrenman günleri'), findsOneWidget);
      router.push('/spor/gun/g1');
      await bekle(tester);
      expect(find.text('Günü kaydet'), findsNothing);
      expect(find.text('3 × 8-10'), findsOneWidget);
      await kapat(tester);
    });
  });

  group('the Ölçüm section', () {
    late OlcumOzetiViewModel ozet;

    Widget bolum(BuildContext context) {
      ozet = OlcumOzetiViewModel(spor: spor, kilo: kilo, kullanici: kullanici)..yukle();
      return Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [OlcumBolumu(viewModel: ozet)]));
    }

    testWidgets('both cards, the quick entry and starting the day from the card', (tester) async {
      gecmisKilolar();
      await ac(tester, null, kok: bolum);

      expect(find.text('ÖLÇÜM'), findsOneWidget);
      expect(find.text('Son: İtiş · 28 Aralık · bu hafta 1'), findsOneWidget);
      expect(find.text('Son: 82 kg · 30 Aralık'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('hizli-kilo')), '82,3');
      await bas(tester, find.text('Kaydet'));
      expect(find.text('Son: 82,3 kg · 31 Aralık'), findsOneWidget);

      await bas(tester, find.text('İtiş başlat'));
      expect(find.byTooltip('Bench press, set 1: yapıldı'), findsOneWidget);
      await tester.tap(find.byType(BackButton).last);
      await bekle(tester);
      expect(find.text('Antrenmana devam et'), findsOneWidget);
      ozet.dispose();
      await kapat(tester);
    });

    testWidgets('records the phone never read are not called absent, and come when the connection does', (tester) async {
      gecmisKilolar();
      sunucu.cevrimdisi = true;
      await ac(tester, null, kok: (context) {
        ozet = OlcumOzetiViewModel(spor: spor, kilo: kilo, kullanici: kullanici, esitleyici: esitleyici)..yukle();
        return Scaffold(body: ListView(children: [OlcumBolumu(viewModel: ozet)]));
      });

      expect(find.text(olcumBilinmiyor), findsNWidgets(2));
      expect(find.textContaining('Henüz antrenman yok'), findsNothing);
      expect(find.textContaining('Henüz ölçüm yok'), findsNothing);

      sunucu.cevrimdisi = false;
      esitleyici.tazele();
      await bekle(tester);
      expect(find.text('Son: 82 kg · 30 Aralık'), findsOneWidget);
      expect(find.text(olcumBilinmiyor), findsNothing);
      ozet.dispose();
      await kapat(tester);
    });

    testWidgets('the Alışkanlıklar tab carries the section under its habits', (tester) async {
      gecmisKilolar();
      final aliskanliklar = AliskanlikRepository(
        api: SahteApi(aliskanliklar: [ornekAliskanlik()]),
        db: db,
        esitleyici: esitleyici,
        simdi: () => an,
      );
      final liste = AliskanlikListeViewModel(repo: aliskanliklar, esitleyici: esitleyici);
      await ac(tester, null, kok: (c) {
        ozet = OlcumOzetiViewModel(spor: spor, kilo: kilo, kullanici: kullanici)..yukle();
        liste.yukle();
        return AliskanlikListeScreen(viewModel: liste, olcum: ozet);
      });
      expect(tester.takeException(), isNull);
      await ekranGoruntusu(tester, 'aliskanliklar');
      await bul(tester, find.text('Grafik ve geçmiş'));
      expect(find.text('ÖLÇÜM'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Spor')).dy, greaterThan(tester.getTopLeft(find.text('Arşiv')).dy));
      await ekranGoruntusu(tester, 'aliskanliklar-olcum');
      ozet.dispose();
      liste.dispose();
      await kapat(tester);
    });

    testWidgets('an assistant sees only the card she has the permission for', (tester) async {
      await ac(tester, null, kok: bolum, ben: const Ben(id: 'a', email: 'a@b.c', roller: ['Asistan'], izinler: ['kilo.oku']));
      expect(find.text('Spor'), findsNothing);
      expect(find.text('Kilo'), findsOneWidget);
      expect(find.byKey(const ValueKey('hizli-kilo')), findsNothing);
      ozet.dispose();
      await kapat(tester);
    });
  });

  group('every other control', () {
    Finder dialogda(Finder f) => find.descendant(of: find.byType(AlertDialog), matching: f);

    testWidgets('kilo: another day, the target, the trend, a long list and a day that is taken', (tester) async {
      sunucu.kilolar.addAll([
        for (var i = 0; i < 35; i++)
          {'id': 'k$i', 'gun': DateTime.utc(2026, 12, 30 - i).toIso8601String().substring(0, 10), 'kg': 82 + (i % 3) / 10},
      ]);
      await ac(tester, '/kilo');

      await bas(tester, find.text('31 Aralık'));
      await bas(tester, find.text('15'));
      await bas(tester, find.text('Tamam'));
      expect(find.text('15 Aralık'), findsWidgets);
      await tester.enterText(find.byKey(const ValueKey('kilo-alani')), '82,1');
      await bas(tester, find.widgetWithText(FilledButton, 'Kaydet'));
      expect(find.textContaining('15 Aralık gününün ölçümü güncellendi'), findsOneWidget);

      await bul(tester, find.byKey(const ValueKey('hedef-alani')));
      await tester.enterText(find.byKey(const ValueKey('hedef-alani')), 'x');
      await bas(tester, find.text('Hedefi kaydet'));
      expect(find.text('Kiloyu sayı olarak yaz, ör. 82,5.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('hedef-alani')), '10');
      await bas(tester, find.text('Hedefi kaydet'));
      expect(find.text('Hedef 20 ile 400 arasında olmalı.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('hedef-alani')), '78,5');
      await bas(tester, find.text('Hedefi kaydet'));
      expect(find.text('Hedef kaydedildi'), findsOneWidget);
      expect(sunucu.hedefKg, 78.5);
      await tester.enterText(find.byKey(const ValueKey('hedef-alani')), '');
      await bas(tester, find.text('Hedefi kaydet'));
      expect(sunucu.hedefKg, isNull);
      await bul(tester, find.text('SON DÖRT HAFTA'));

      await bul(tester, find.text('Tümünü göster'));
      await bas(tester, find.text('Tümünü göster'));
      await bul(tester, find.widgetWithText(ListTile, '26 Kasım').first);
      expect(find.text('Tümünü göster'), findsNothing);

      // Moving a measurement onto a taken day is refused inside the dialog.
      await bas(tester, find.descendant(of: find.widgetWithText(ListTile, '26 Kasım').first, matching: find.byType(PopupMenuButton<bool>)));
      await bas(tester, find.text('Düzenle'));
      await bas(tester, dialogda(find.text('26 Kasım')));
      await bas(tester, find.descendant(of: find.byType(DatePickerDialog), matching: find.text('27')).first);
      await bas(tester, find.text('Tamam'));
      await bas(tester, dialogda(find.text('Kaydet')));
      expect(find.text('O günde başka bir ölçüm var; onu düzenle ya da sil.'), findsOneWidget);
      await bas(tester, dialogda(find.text('Vazgeç')));
      await kapat(tester);
    });

    testWidgets('spor: other days, an empty workout, a past one, no days at all', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.text('Başka gün ya da boş antrenman'));
      expect(find.text('Çekiş başlat'), findsOneWidget);
      await bas(tester, find.text('Boş antrenman başlat'));
      expect(find.text('Henüz hareket yok. Aşağıdan ekle.'), findsOneWidget);
      await bul(tester, find.text('Antrenmanı sil'));
      await bas(tester, find.text('Antrenmanı sil'));
      expect(find.textContaining('0 yapılan set. Geri alınamaz.'), findsOneWidget);
      await bas(tester, find.widgetWithText(FilledButton, 'Sil'));
      expect(find.text('Antrenman silindi'), findsOneWidget);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.antrenmanlar, isEmpty);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await bekle(tester);
      await bas(tester, find.text('Geçmiş tarihli antrenman ekle'));
      await bas(tester, dialogda(find.text('30 Aralık')));
      await bas(tester, find.text('29'));
      await bas(tester, find.text('Tamam'));
      await bas(tester, dialogda(find.byType(DropdownButtonFormField<String?>)));
      await bas(tester, find.text('Çekiş').last);
      await bas(tester, dialogda(find.text('Ekle')));
      expect(find.textContaining('29 Aralık · 0 set'), findsOneWidget);
      expect(find.byTooltip('Barbell row, set 1: yapıldı'), findsOneWidget);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.antrenmanlar, isEmpty, reason: 'a past workout is sent when finished');
      await tester.tap(find.byType(BackButton).last);
      await bekle(tester);
      expect(find.text('YARIM KALAN ANTRENMAN'), findsOneWidget);
      await kapat(tester);
    });

    testWidgets('spor without a single day offers to set one up', (tester) async {
      sunucu
        ..gunler = []
        ..durum = {'acik': null, 'siradakiGunId': null, 'son': null, 'buHafta': 0}
        ..ozetler = [];
      await ac(tester, '/spor');
      expect(find.textContaining('Henüz antrenman günü yok.'), findsOneWidget);
      await bul(tester, find.text('Henüz biten antrenman yok.'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await bekle(tester);
      await bas(tester, find.text('Gün kur'));
      expect(find.text('Henüz gün yok.'), findsOneWidget);
      await bas(tester, find.text('Gün ekle'));
      await tester.enterText(dialogda(find.byType(TextField)), 'Bacak');
      await bas(tester, dialogda(find.text('Ekle')));
      expect(find.text('Henüz hareket yok.'), findsOneWidget);
      await bas(tester, find.text('Hareket ekle'));
      await bas(tester, find.widgetWithText(ListTile, 'Bench press'));
      expect(find.text('Hareket eklendi'), findsOneWidget);
      await bas(tester, find.text('Hareket ekle'));
      await bas(tester, find.widgetWithText(ListTile, 'Barbell row'));
      await bas(tester, find.byTooltip('Barbell row yukarı'));
      expect([for (final h in sunucu.gunler.single['hareketler'] as List) (h as Map)['hareketId']], ['h2', 'h1']);
      await bas(tester, find.byTooltip('Barbell row aşağı'));
      await bul(tester, find.text('Günden çıkar').first);
      await bas(tester, find.text('Günden çıkar').first);
      expect(sunucu.gunler.single['hareketler'], hasLength(1));
      await bul(tester, find.text('Günü sil'));
      await bas(tester, find.text('Günü sil'));
      expect(find.text('Bacak silinsin mi?'), findsOneWidget);
      await bas(tester, find.widgetWithText(FilledButton, 'Sil'));
      expect(find.text('Gün silindi'), findsOneWidget);
      expect(sunucu.gunler, isEmpty);
      expect(find.text('Henüz gün yok.'), findsOneWidget);
      await kapat(tester);
    });

    testWidgets('days are reordered and archived', (tester) async {
      await ac(tester, '/spor/gunler');
      await bas(tester, find.byTooltip('Çekiş gününü yukarı taşı'));
      expect([for (final g in sunucu.gunler) g['ad']], ['Çekiş', 'İtiş']);
      await bas(tester, find.byTooltip('Çekiş gününü aşağı taşı'));
      expect([for (final g in sunucu.gunler) g['ad']], ['İtiş', 'Çekiş']);
      await bas(tester, find.widgetWithText(ListTile, 'Çekiş'));
      expect(find.text('Günü sil'), findsNothing);
      await bul(tester, find.text('Arşivle'));
      await bas(tester, find.text('Arşivle'));
      expect(find.text('Arşivlendi'), findsOneWidget);
      await bas(tester, find.text('Arşiv (1)'));
      await bas(tester, find.widgetWithText(ListTile, 'Çekiş'));
      expect(find.text('Arşivde: sırada önerilmez.'), findsOneWidget);
      await bul(tester, find.text('Arşivden çıkar'));
      await bas(tester, find.text('Arşivden çıkar'));
      expect(find.text('Arşiv (1)'), findsNothing);
      await kapat(tester);
    });

    testWidgets('exercises: add with details, a taken name, edit, archive, delete, the examples, offline', (tester) async {
      await ac(tester, '/spor/hareketler');
      await bas(tester, find.widgetWithText(FilledButton, 'Hareket ekle'));
      await tester.enterText(dialogda(find.widgetWithText(TextField, 'Ad')), 'Bench press');
      await bas(tester, dialogda(find.text('Ekle')));
      expect(find.text('Bu adda bir hareket var.'), findsOneWidget);
      await tester.enterText(dialogda(find.widgetWithText(TextField, 'Ad')), 'Plank');
      await bas(tester, dialogda(find.byType(DropdownButtonFormField<KasGrubu>)));
      await bas(tester, find.text('Karın').last);
      await bas(tester, dialogda(find.text('Ayrıntı')));
      await bas(tester, dialogda(find.byType(DropdownButtonFormField<HareketTuru>)));
      await bas(tester, find.text('Süre').last);
      await bas(tester, dialogda(find.byType(CheckboxListTile)));
      await tester.enterText(dialogda(find.widgetWithText(TextField, 'Artış adımı (kg)')), '30');
      await bas(tester, dialogda(find.text('Ekle')));
      expect(find.text('Artış adımı 0,5 ile 20 arasında olmalı.'), findsOneWidget);
      await tester.enterText(dialogda(find.widgetWithText(TextField, 'Artış adımı (kg)')), '1,25');
      await tester.enterText(dialogda(find.widgetWithText(TextField, 'Not (her antrenmanda görünür)')), 'Yerde');
      await bas(tester, dialogda(find.text('Ekle')));
      expect(find.text('Kaydedildi'), findsOneWidget);
      expect(
        sunucu.govde('POST /api/spor/hareketler'),
        allOf(containsPair('kasGrubu', 'karin'), containsPair('tur', 'sure'), containsPair('artisAdimi', 1.25), containsPair('not', 'Yerde')),
      );
      await bul(tester, find.text('Süre · tek dambıl · Yerde'));

      Future<void> secenek(String ad, String ne) async {
        await bul(tester, find.byTooltip('$ad seçenekleri'));
        await bas(tester, find.byTooltip('$ad seçenekleri'));
        await bas(tester, find.text(ne).last);
      }

      await secenek('Plank', 'Düzenle');
      await tester.enterText(dialogda(find.widgetWithText(TextField, 'Ad')), 'Yan plank');
      await bas(tester, dialogda(find.text('Kaydet')));
      await secenek('Yan plank', 'Arşivle');
      expect(find.text('Arşivlendi'), findsOneWidget);
      await bul(tester, find.text('Arşiv (1)'));
      await bas(tester, find.text('Arşiv (1)'));
      await secenek('Yan plank', 'Sil');
      await bas(tester, find.widgetWithText(FilledButton, 'Sil'));
      expect(find.text('Hareket silindi'), findsOneWidget);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await bekle(tester);
      await secenek('Bench press', 'Sil');
      await bas(tester, find.widgetWithText(FilledButton, 'Sil'));
      expect(find.text('Bu hareket kullanılıyor; silinemez, arşivleyebilirsin.'), findsOneWidget);

      sunucu.cevrimdisi = true;
      await secenek('Bench press', 'Arşivle');
      expect(find.textContaining('Bağlantı yok: bu değişiklik sunucuya yazılır.'), findsOneWidget);
      sunucu
        ..cevrimdisi = false
        ..hareketler = []
        ..gunler = [];
      await tester.runAsync(() async => spor.ornekleriEkle());
      await bekle(tester);
      expect(find.widgetWithText(ListTile, 'Squat'), findsOneWidget);
      await kapat(tester);
    });

    testWidgets('a workout: the suggestion, an exercise swapped, the note, the times, saving as a day, adding to a finished one', (tester) async {
      await ac(tester, '/spor');
      await bas(tester, find.widgetWithText(FilledButton, 'Başlat'));

      await bas(tester, find.text('62,5 kg dene'));
      expect(alan(tester, kiloAlani(0)), '62,5');
      expect(alan(tester, kiloAlani(2)), '62,5');

      await bas(tester, find.byTooltip('Bench press seçenekleri'));
      await bas(tester, find.text('Bugünlük değiştir'));
      await bas(tester, find.widgetWithText(ListTile, 'Barbell row'));
      expect(find.byTooltip('Barbell row, set 3: yapıldı'), findsOneWidget);
      expect(find.byTooltip('Bench press seçenekleri'), findsNothing);

      await bas(tester, find.byTooltip('Barbell row seçenekleri'));
      await bas(tester, find.text('Not'));
      await tester.enterText(dialogda(find.byType(TextField)), 'Kemer tak');
      await bas(tester, find.text('Notu kaydet'));
      expect(find.text('Not kaydedildi'), findsOneWidget);
      expect(find.text('Kemer tak'), findsOneWidget);
      expect(sunucu.govde('PUT /api/spor/hareketler/h2'), containsPair('not', 'Kemer tak'));

      // With the field still focused and empty the values are written by hand.
      await tester.enterText(kiloAlani(0), '50');
      await tester.enterText(sayiAlani(0), '8');
      await bekle(tester);
      await bas(tester, onay('Barbell row, set 1: yapıldı'));
      expect(find.text('50 kg × 8'), findsOneWidget);
      await bas(tester, find.byTooltip('Barbell row seçenekleri'));
      expect(find.text('Bugünlük değiştir'), findsNothing, reason: 'something of it is done');
      await tester.tapAt(const Offset(10, 10));
      await bekle(tester);

      await bul(tester, find.text('Gün, saat ve not'));
      await bas(tester, find.text('Gün, saat ve not'));
      await bas(tester, dialogda(find.text('18:00')));
      await bas(tester, find.text('Tamam'));
      await tester.enterText(dialogda(find.byType(TextField)), 'Kısa geçti');
      await bas(tester, dialogda(find.text('Kaydet')));
      expect(find.text('Kaydedildi'), findsOneWidget);

      await bul(tester, find.text('Gün olarak kaydet'));
      await bas(tester, find.text('Gün olarak kaydet'));
      await tester.enterText(dialogda(find.byType(TextField)), 'Yeni düzen');
      await bas(tester, dialogda(find.text('Kaydet')));
      expect(find.text('Gün olarak kaydedildi'), findsOneWidget);

      await bul(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Antrenmanı bitir'));
      await bas(tester, find.text('Yine de bitir'));
      await tester.runAsync(esitleyici.gonderVeBekle);
      final id = sunucu.antrenmanlar.keys.single;
      expect(sunucu.antrenmanlar[id]!['not'], 'Kısa geçti');

      await bul(tester, find.text('İtiş · 31 Aralık'));
      await bas(tester, find.text('İtiş · 31 Aralık'));
      await bul(tester, find.text('Set ekle'));
      await bas(tester, find.text('Set ekle'));
      expect(find.byTooltip('Barbell row, set 2: kaydet'), findsOneWidget);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.setler(id), ['50.0×8', '50.0×8']);
      expect(tester.takeException(), isNull);
      await kapat(tester);
    });

    testWidgets('two quick taps do not start or save twice', (tester) async {
      gecmisKilolar();
      await ac(tester, '/kilo');
      await tester.enterText(find.byKey(const ValueKey('kilo-alani')), '82,7');
      await tester.pump(const Duration(milliseconds: 500));
      final kaydet = find.widgetWithText(FilledButton, 'Kaydet');
      await tester.tap(kaydet);
      await tester.tap(kaydet);
      await bekle(tester);
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.yazmalar, ['POST /api/kilo']);

      router.push('/spor');
      await bekle(tester);
      final basla = find.widgetWithText(FilledButton, 'Başlat');
      await tester.tap(basla);
      await tester.tap(basla, warnIfMissed: false);
      await bekle(tester);
      await tester.tap(find.byType(BackButton).last);
      await bekle(tester);
      expect(find.text('SIRADAKİ GÜN'), findsNothing);
      expect(find.text('YARIM KALAN ANTRENMAN'), findsOneWidget, reason: 'one step back is the start page');
      await tester.runAsync(esitleyici.gonderVeBekle);
      expect(sunucu.yazmalar.where((y) => y == 'POST /api/spor/antrenmanlar'), hasLength(1));
      await kapat(tester);
    });
  });

  group('layout: no overflow and targets of at least 48', () {
    const durumlar = <(String, Size, double, ThemeMode, double)>[
      ('dar', Size(320, 640), 1, ThemeMode.light, 0),
      ('koyu', Size(360, 800), 1, ThemeMode.dark, 0),
      ('buyuk-yazi', Size(360, 800), 2, ThemeMode.light, 0),
      ('yatay', Size(800, 360), 1.3, ThemeMode.light, 0),
      ('tablet', Size(1024, 768), 1, ThemeMode.dark, 0),
      ('klavye', Size(360, 700), 1.3, ThemeMode.light, 320),
      ('dar-buyuk-yazi', Size(320, 640), 2, ThemeMode.light, 0),
    ];

    /// Every screen is scrolled to its end: an overflow below the fold counts too.
    Future<void> gez(WidgetTester tester, String durum, String ad) async {
      expect(tester.takeException(), isNull, reason: '$durum $ad');
      await ekranGoruntusu(tester, '$durum-$ad');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: '$durum $ad');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: '$durum $ad');
      final liste = find.byType(Scrollable).first;
      for (var i = 0; i < 8; i++) {
        await tester.drag(liste, const Offset(0, -350), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: '$durum $ad kaydırınca');
        if (i == 0 || i == 2) await ekranGoruntusu(tester, '$durum-$ad-$i');
      }
    }

    for (final (durum, boyut, yazi, tema, klavye) in durumlar) {
      testWidgets(durum, (tester) async {
        final semantik = tester.ensureSemantics();
        sunucu.kiloGrafikleri['1a'] = kiloGrafigi('1a');
        sunucu.sporGrafikleri['1a'] = sporGrafigi('1a');
        sunucu.hareketler = [
          ...sunucu.hareketler,
          {
            'id': 'h3',
            'ad': 'Tek kollu eğik sehpada dambıl ile çok uzun adlı hareket',
            'kasGrubu': 'omuz',
            'tur': 'sure',
            'tekDambil': true,
            'artisAdimi': 2.5,
            'not': 'Sehpa üçüncü delikte, bilek düz kalacak ve iniş yavaş olacak.',
            'arsivlendi': false,
          },
        ];
        gecmisKilolar();
        sunucu.hedefKg = 78;

        Future<void> goster(String? yol, String ad, {Widget Function(BuildContext)? kok}) async {
          await ac(tester, yol, boyut: boyut, yazi: yazi, tema: tema, klavye: klavye, kok: kok);
          await gez(tester, durum, ad);
          await tester.pumpWidget(const SizedBox());
          await bekle(tester, 8);
          router.dispose();
        }

        late OlcumOzetiViewModel ozet;
        await goster(null, 'bolum', kok: (c) {
          ozet = OlcumOzetiViewModel(spor: spor, kilo: kilo, kullanici: kullanici)..yukle();
          return Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [OlcumBolumu(viewModel: ozet)]));
        });
        ozet.dispose();
        await goster('/kilo', 'kilo');
        await goster('/spor', 'spor');
        final a = (await tester.runAsync(() => spor.basla('g1')))!;
        await tester.runAsync(() async => spor.hareketEkle(a, (await spor.hareketler()).veri.last));
        await goster('/spor/antrenman/${a.id}', 'antrenman');
        await goster('/spor/gunler', 'gunler');
        await goster('/spor/gun/g1', 'gun');
        await goster('/spor/hareketler', 'hareketler');
        await goster('/spor/hareket/h1', 'hareket');

        semantik.dispose();
        await ac(tester, null);
        await kapat(tester);
      });
    }
  });
}
