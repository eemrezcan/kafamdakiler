import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/repositories/ozet_repository.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/bugun/bugun_kartlari_view_model.dart';
import 'package:kafamdakiler/ui/bugun/bugun_screen.dart';
import 'package:kafamdakiler/ui/bugun/bugun_view_model.dart';
import 'package:kafamdakiler/ui/gun/gun_view_model.dart';
import 'package:kafamdakiler/ui/ozet/ozet_screen.dart';
import 'package:kafamdakiler/ui/ozet/ozet_view_model.dart';
import 'package:kafamdakiler/ui/profil/brifing_ozet_sheet.dart';

import '../ekran_goruntusu.dart';
import '../test_destek.dart';

/// The weekly summary on the phone (K-0049): the screen, "Bugüne al", offline, the "Hafta bitti" card and the settings.
/// The test day is Saturday 31 October 2026 (week 44); week 43 is the latest ready one.

Map<String, dynamic> ornekOzet({String hafta = '2026-W43', bool hazir = true, String? sonraki = '2026-W44', bool bos = false, String isGunu = '2026-10-21'}) {
  final kimlik = int.parse(hafta.split('W').last);
  return {
    'hafta': hafta,
    'baslangic': '2026-10-19',
    'bitis': '2026-10-25',
    'hazir': hazir,
    'bos': bos,
    'oncekiHafta': '2026-W${kimlik - 1}',
    'sonrakiHafta': sonraki,
    'sayilar': bos
        ? <String, dynamic>{}
        : {'bitenIs': 1, 'toplamIs': 2, 'kitapGunu': 3, 'antrenman': 2, 'ortalamaKiloDegisimi': -0.5},
    'yapilmayanlar': bos
        ? {'isler': [], 'aliskanliklar': [], 'hatirlaticilar': []}
        : {
            'isler': [
              {'id': 'is1', 'baslik': 'Vize raporu', 'gun': isGunu, 'yapildi': false, 'ertelemeSayisi': 2},
            ],
            'aliskanliklar': [
              {'id': 'su', 'ad': 'Su', 'birim': 'bardak', 'yapilan': 2, 'hedef': 7, 'seri': 0, 'haftada': false, 'tutmadi': true},
            ],
            'hatirlaticilar': [
              {'id': 'h1', 'baslik': 'Fatura öde', 'an': '2026-10-21T06:00:00Z'},
            ],
          },
    'yapilanlar': bos
        ? {'aliskanliklar': [], 'kitaplar': [], 'spor': null, 'kilo': [], 'hatirlaticilar': null, 'isler': []}
        : {
            'aliskanliklar': [
              {'id': 'yur', 'ad': 'Yürüyüş', 'birim': 'km', 'yapilan': 5, 'hedef': 5, 'seri': 1, 'haftada': true, 'toplam': 12.5, 'tutmadi': false},
            ],
            'kitaplar': [
              {'id': 'oku', 'ad': 'Kitap', 'birim': 'sayfa', 'okunan': 84, 'bitenler': ['Örnek Roman']},
            ],
            'spor': {'antrenman': 2, 'set': 18, 'hacim': 4250},
            'kilo': [
              {'aliskanlikId': null, 'ad': 'Kilo', 'birim': 'kg', 'adet': 3, 'ilkGun': '2026-10-19', 'ilk': 80, 'sonGun': '2026-10-25', 'son': 79.5, 'fark': -0.5},
            ],
            'hatirlaticilar': {'zamaninda': 4, 'gec': 1, 'ertelenen': 2},
            'isler': [
              {'id': 'is2', 'baslik': 'Sunum hazırla', 'gun': '2026-10-20', 'yapildi': true, 'ertelemeSayisi': 0},
            ],
          },
  };
}

Map<String, dynamic> ornekKart = {'hafta': '2026-W43', 'baslangic': '2026-10-19', 'bitis': '2026-10-25'};

void main() {
  late TestOrtami ortam;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await ekranHazirla();
  });
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Future<void> bekle(WidgetTester tester, [int ms = 150]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Finder anahtar(String k) => find.byKey(ValueKey(k));

  Future<OzetViewModel> goster(
    WidgetTester tester, {
    String? hafta,
    Size boyut = const Size(390, 1600),
    double yazi = 1,
    ThemeData? tema,
  }) async {
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
    final vm = OzetViewModel(repo: ortam.ozet, gun: ortam.gun, esitleyici: ortam.esitleyici, hafta: hafta);
    addTearDown(vm.dispose);
    await tester.runAsync(vm.yukle);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (c, s) => OzetScreen(viewModel: vm)),
      GoRoute(path: '/aliskanlik/:id', builder: (c, s) => Scaffold(body: Text('alışkanlık ${s.pathParameters['id']}'))),
      GoRoute(path: '/hatirlatici/:id/duzenle', builder: (c, s) => Scaffold(body: Text('hatırlatıcı ${s.pathParameters['id']}'))),
      GoRoute(path: '/spor', builder: (c, s) => const Scaffold(body: Text('spor sayfası'))),
      GoRoute(path: '/kilo', builder: (c, s) => const Scaffold(body: Text('kilo sayfası'))),
      GoRoute(path: '/takvim', builder: (c, s) => const Scaffold(body: Text('takvim sayfası'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(testSarmalayici(
      ortam,
      kullanici,
      EkranSarmalayici(
        child: MaterialApp.router(
          theme: tema ?? AppTheme.light,
          debugShowCheckedModeBanner: false,
          routerConfig: router,
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(yazi)), child: child!),
        ),
      ),
    ));
    await bekle(tester);
    return vm;
  }

  testWidgets('what was left comes first, then what was done, with the four numbers; opening it is told', (tester) async {
    ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet();
    ortam.api.olcumCevaplari['POST /api/ozet/2026-W43/acildi'] = '';
    await goster(tester);

    expect(find.text('Haftalık özet'), findsOneWidget);
    expect(find.text('19 Ekim – 25 Ekim'), findsOneWidget);
    expect(find.text('43. hafta'), findsOneWidget);
    for (final m in ['Biten iş', '1 / 2', 'Kitap günü', 'Antrenman', 'Ortalama kilo', '-0,5 kg']) {
      expect(find.text(m), findsOneWidget);
    }
    expect(find.text('Çarşamba · 2 kez ertelendi'), findsOneWidget);
    expect(find.text('Alışkanlık · 2/7 gün'), findsOneWidget);
    expect(find.text('Kaçan hatırlatıcı · Çarşamba 09:00'), findsOneWidget);
    expect(find.text('5/5 gün · toplam 12,5 km'), findsOneWidget);
    expect(find.text('84 sayfa · biten: Örnek Roman'), findsOneWidget);
    expect(find.text('2 antrenman · 18 set · 4.250 kg'), findsOneWidget);
    expect(find.text('80 → 79,5 kg (-0,5 kg)'), findsOneWidget);
    expect(find.text('4 zamanında · 1 geç · 2 erteleme'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Yapılmayanlar')).dy, lessThan(tester.getTopLeft(find.text('Yapılanlar')).dy));
    expect(find.text('Sunum hazırla'), findsNothing);
    await tester.tap(find.text('Biten işler (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Sunum hazırla'), findsOneWidget);
    expect(ortam.api.cagrilar, contains('POST /api/ozet/2026-W43/acildi'));
    expect(tester.getSize(anahtar('bugune-al-is1')).height, greaterThanOrEqualTo(48));
    await ekranGoruntusu(tester, 'ozet');
  });

  for (final (satir, hedef) in [
    ('Su', 'alışkanlık su'),
    ('Fatura öde', 'hatırlatıcı h1'),
    ('Yürüyüş', 'alışkanlık yur'),
    ('Kitap', 'alışkanlık oku'),
    ('Spor', 'spor sayfası'),
    ('Kilo', 'kilo sayfası'),
    ('Hatırlatıcılar', 'takvim sayfası'),
  ]) {
    testWidgets('the row "$satir" leads to its page', (tester) async {
      ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet();
      await goster(tester);
      await tester.tap(find.widgetWithText(ListTile, satir));
      await tester.pumpAndSettle();
      expect(find.text(hedef), findsOneWidget);
    });
  }

  testWidgets('a week without a record shows no number and no section', (tester) async {
    ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet(bos: true);
    await goster(tester);

    expect(find.text('Bu hafta için kayıt yok.'), findsOneWidget);
    expect(find.text('Biten iş'), findsNothing);
    expect(find.text('Yapılmayanlar'), findsNothing);
    expect(find.text('Yapılanlar'), findsNothing);
  });

  testWidgets('the running week says so, has no next week and is not marked as opened', (tester) async {
    ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet();
    ortam.api.olcumCevaplari['/api/ozet/2026-W44'] = ornekOzet(hafta: '2026-W44', hazir: false, sonraki: null);
    await goster(tester);

    await tester.tap(anahtar('ozet-sonraki'));
    await bekle(tester);

    expect(find.text('Hafta sürüyor; sayılar şu ana kadar.'), findsOneWidget);
    expect(tester.widget<IconButton>(anahtar('ozet-sonraki')).onPressed, isNull);
    expect(ortam.api.cagrilar, isNot(contains('POST /api/ozet/2026-W44/acildi')));
  });

  testWidgets('offline: an opened week is read from the phone and says so; another one keeps the screen and says why', (tester) async {
    ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet();
    await goster(tester);
    ortam.api.olcumCevaplari.clear();

    // The latest week, under no name and under its own.
    for (final hafta in [null, '2026-W43']) {
      final cevap = await tester.runAsync(() => ortam.ozet.oku(hafta));
      expect(cevap!.cevrimdisi, isTrue);
    }
    await goster(tester);
    expect(anahtar('ozet-cevrimdisi'), findsOneWidget);

    await tester.tap(anahtar('ozet-onceki'));
    await bekle(tester);
    expect(find.text('Bu hafta telefonda kayıtlı değil; internet gelince açılır.'), findsOneWidget);
    expect(find.text('43. hafta'), findsOneWidget);
  });

  testWidgets('offline with nothing kept: the reason and a retry', (tester) async {
    await goster(tester);

    expect(find.text('Bu hafta telefonda kayıtlı değil; internet gelince açılır.'), findsOneWidget);
    ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet();
    await tester.tap(find.text('Tekrar dene'));
    await bekle(tester);
    expect(find.text('43. hafta'), findsOneWidget);
  });

  testWidgets('"Bugüne al" moves the to-do through the queue, once', (tester) async {
    ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet();
    await goster(tester);
    ortam.api.cevrimdisi = true;

    await tester.tap(anahtar('bugune-al-is1'));
    await tester.tap(anahtar('bugune-al-is1'), warnIfMissed: false); // a second press before the screen redraws
    await bekle(tester);

    expect(find.text('Bugüne alınacak'), findsOneWidget);
    expect(anahtar('bugune-al-is1'), findsNothing);
    final kuyruk = (await tester.runAsync(ortam.esitleyici.bekleyenler))!;
    expect(kuyruk.single.tur, BekleyenTur.gunDundenAl);
    expect(kuyruk.single.hedefId, 'is1');
    expect(kuyruk.single.tarih, '2026-10-31');

    ortam.api.cevrimdisi = false;
    // What the server answers after the move: the to-do is today's.
    ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet(isGunu: '2026-10-31');
    await tester.runAsync(ortam.esitleyici.gonder);
    await bekle(tester);

    expect((await tester.runAsync(ortam.esitleyici.bekleyenler))!, isEmpty);
    expect(find.text('Bugüne alınacak'), findsNothing);
    expect(anahtar('bugune-al-is1'), findsNothing);
    expect(find.text('Vize raporu'), findsOneWidget);
  });

  for (final (ad, boyut, yazi, koyu) in [
    ('kucuk-buyuk-yazi', const Size(320, 640), 2.0, false),
    ('yatay', const Size(740, 360), 1.0, false),
    ('tablet-koyu', const Size(1100, 1500), 1.0, true),
  ]) {
    testWidgets('the screen, $ad: nothing overflows', (tester) async {
      ortam.api.olcumCevaplari['/api/ozet'] = ornekOzet();
      await goster(tester, boyut: boyut, yazi: yazi, tema: koyu ? AppTheme.dark : null);
      expect(tester.takeException(), isNull);
      await ekranGoruntusu(tester, 'ozet-$ad');
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('"Hafta bitti"', () {
    Future<BugunKartlariViewModel> bugunu(WidgetTester tester, {String rol = 'Sahip'}) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      ortam.api.gunGorunumleri['2026-10-31'] = ornekGun();
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam, rol: rol)))!;
      final bugun = BugunViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
      final gun = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
      final kartlar = BugunKartlariViewModel(
          brifingRepo: ortam.brifing, ozetRepo: ortam.ozet, okuyabilir: () => true, sahip: () => kullanici.sahip);
      addTearDown(bugun.dispose);
      addTearDown(gun.dispose);
      addTearDown(kartlar.dispose);
      await tester.runAsync(() async {
        await bugun.yukle();
        await gun.yukle();
        await kartlar.yukle();
      });
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (c, s) => BugunScreen(viewModel: bugun, gun: gun, kartlar: kartlar, yazabilir: kullanici.sahip)),
        GoRoute(path: '/ozet', builder: (c, s) => Scaffold(body: Text('özet ${s.uri.queryParameters['hafta']}'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(testSarmalayici(
          ortam, kullanici, EkranSarmalayici(child: MaterialApp.router(theme: AppTheme.light, debugShowCheckedModeBanner: false, routerConfig: router))));
      await bekle(tester);
      return kartlar;
    }

    testWidgets('opens its week; it goes once that week was opened, also without a connection', (tester) async {
      ortam.api.olcumCevaplari['/api/ozet/kart'] = ornekKart;
      final kartlar = await bugunu(tester);
      expect(find.text('19 Ekim – 25 Ekim özeti hazır'), findsOneWidget);
      await ekranGoruntusu(tester, 'hafta-bitti');

      await tester.tap(anahtar('hafta-bitti'));
      await tester.pumpAndSettle();
      expect(find.text('özet 2026-W43'), findsOneWidget);

      // The week is read and opened without a connection to the "opened" call.
      ortam.api.olcumCevaplari['/api/ozet/2026-W43'] = ornekOzet();
      final ozet = OzetViewModel(repo: ortam.ozet, gun: ortam.gun, esitleyici: ortam.esitleyici, hafta: '2026-W43');
      addTearDown(ozet.dispose);
      await tester.runAsync(ozet.yukle);
      await bekle(tester);
      expect(kartlar.hafta, isNull);
      // The server is told at the next look at the card.
      ortam.api.cagrilar.clear();
      await tester.runAsync(kartlar.yukle);
      expect(ortam.api.cagrilar, contains('POST /api/ozet/2026-W43/acildi'));
    });

    testWidgets('offline the kept card stays until the Monday after its week ends', (tester) async {
      ortam.api.olcumCevaplari['/api/ozet/kart'] = ornekKart;
      await bugunu(tester);
      ortam.api.olcumCevaplari.clear();

      // Monday 26 October 2026 (the week's card day), then Tuesday.
      final pazartesi = OzetRepository(api: ortam.api, db: ortam.db, simdi: () => DateTime.utc(2026, 10, 26, 12));
      final sali = OzetRepository(api: ortam.api, db: ortam.db, simdi: () => DateTime.utc(2026, 10, 27, 12));
      expect((await tester.runAsync(pazartesi.kart))?.hafta, '2026-W43');
      expect(await tester.runAsync(sali.kart), isNull);
    });

    testWidgets('no card from the server (204) means none', (tester) async {
      ortam.api.olcumCevaplari['/api/ozet/kart'] = '';
      await bugunu(tester);
      expect(anahtar('hafta-bitti'), findsNothing);
    });

    testWidgets('the Asistan has none and asks for none', (tester) async {
      ortam.api.olcumCevaplari['/api/ozet/kart'] = ornekKart;
      await bugunu(tester, rol: 'Asistan');
      expect(anahtar('hafta-bitti'), findsNothing);
      expect(ortam.api.cagrilar, isNot(contains('/api/ozet/kart')));
    });
  });

  group('"Brifing ve haftalık özet"', () {
    Future<void> ac(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
      await tester.pumpWidget(testSarmalayici(
          ortam,
          kullanici,
          EkranSarmalayici(
              child: MaterialApp(theme: AppTheme.light, debugShowCheckedModeBanner: false, home: const Scaffold(body: BrifingOzetSayfasi())))));
      await bekle(tester);
    }

    testWidgets('reads and writes the server\'s settings', (tester) async {
      ortam.api.olcumCevaplari['/api/ayarlar/brifing'] = {'acik': true, 'saat': '07:00'};
      ortam.api.olcumCevaplari['/api/ayarlar/haftalik-ozet'] = {'bildirim': true};
      await ac(tester);
      expect(find.text('07:00'), findsOneWidget);
      await ekranGoruntusu(tester, 'ayarlar');

      await tester.tap(anahtar('brifing-acik'));
      await bekle(tester);
      expect(ortam.api.olcumCevaplari['/api/ayarlar/brifing'], {'acik': false, 'saat': '07:00'});
      expect(tester.widget<SwitchListTile>(anahtar('brifing-acik')).value, isFalse);
      expect(find.text('07:00'), findsOneWidget);

      await tester.tap(anahtar('ozet-bildirim'));
      await bekle(tester);
      expect(ortam.api.olcumCevaplari['/api/ayarlar/haftalik-ozet'], {'bildirim': false});
      expect(tester.widget<SwitchListTile>(anahtar('ozet-bildirim')).value, isFalse);
    });

    testWidgets('offline says so and offers a retry; a failed save leaves the switch as it was', (tester) async {
      await ac(tester);
      expect(find.textContaining('Sunucuya ulaşılamadı'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);

      ortam.api.olcumCevaplari['/api/ayarlar/brifing'] = {'acik': true, 'saat': '07:00'};
      ortam.api.olcumCevaplari['/api/ayarlar/haftalik-ozet'] = {'bildirim': true};
      await tester.tap(find.text('Tekrar dene'));
      await bekle(tester);
      ortam.api.cevrimdisi = true;
      await tester.tap(anahtar('brifing-acik'));
      await bekle(tester);
      expect(anahtar('ayar-hata'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(anahtar('brifing-acik')).value, isTrue);
    });
  });
}
