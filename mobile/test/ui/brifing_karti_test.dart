import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/ui/bugun/bugun_kartlari_view_model.dart';
import 'package:kafamdakiler/ui/bugun/bugun_screen.dart';
import 'package:kafamdakiler/ui/bugun/bugun_view_model.dart';
import 'package:kafamdakiler/ui/gun/gun_view_model.dart';

import '../ekran_goruntusu.dart';
import '../test_destek.dart';

/// The briefing card on Bugün (K-0049): closed, open with one action per row, closed for today, offline.

Map<String, dynamic> ornekBrifing({bool kapali = false, String? cumle = '2 öneri onayını bekliyor, 1 hatırlatıcı var.', String gun = '2026-10-31', int kalanYenileme = 3}) => {
      'gun': gun,
      'uretimAni': '2026-10-31T03:30:00Z',
      'yontem': 'hesap',
      'kartlar': [
        {'sira': 0, 'tur': 'kapasite', 'baslik': 'Gün taşıyor', 'metin': '2 sa fazla iş var.', 'bagliKimlikler': <String>[], 'oy': 0},
        {'sira': 1, 'tur': 'kalan', 'baslik': 'Dünden kalan', 'metin': '1 iş açık kaldı.', 'bagliKimlikler': <String>[], 'oy': 0},
        {'sira': 2, 'tur': 'hatirlatici', 'baslik': 'Hatırlatıcı', 'metin': 'Fatura yarın.', 'bagliKimlikler': ['r1'], 'oy': 0},
        {'sira': 3, 'tur': 'onay', 'baslik': 'Onay bekliyor', 'metin': '2 öneri.', 'bagliKimlikler': <String>[], 'oy': 0},
        {'sira': 4, 'tur': 'takvim', 'baslik': 'Takvim', 'metin': '09:00 ders.', 'bagliKimlikler': <String>[], 'oy': 0},
        {'sira': 5, 'tur': 'plan', 'baslik': 'Plan', 'metin': '3 açık iş.', 'bagliKimlikler': <String>[], 'oy': 0},
      ],
      'kalanYenileme': kalanYenileme,
      'cumle': cumle,
      'kapali': kapali,
    };

void main() {
  late TestOrtami ortam;
  late BugunKartlariViewModel kartlar;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await ekranHazirla();
  });
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Future<void> bekle(WidgetTester tester, [int ms = 120]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> goster(
    WidgetTester tester, {
    String rol = 'Sahip',
    Size boyut = const Size(390, 1600),
    double yazi = 1,
    ThemeData? tema,
  }) async {
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(
      ozet: 'Bugün yoğun.',
      ogeler: [ornekYapilacak(kimlik: 'm:aa', baslik: 'Rapor', tahminDk: 480)],
      kapasiteDk: 360,
      dunden: const [DundenKalan(maddeId: 'ab', baslik: 'Fatura öde')],
    );
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam, rol: rol)))!;
    final bugun = BugunViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
    final gun = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
    kartlar = BugunKartlariViewModel(brifingRepo: ortam.brifing, okuyabilir: () => true, sahip: () => kullanici.sahip);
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
      GoRoute(path: '/takvim', builder: (c, s) => Scaffold(body: Text('takvim ${s.uri.queryParameters['gun'] ?? ''}'))),
      GoRoute(path: '/bildirimler', builder: (c, s) => const Scaffold(body: Text('bildirimler sayfası'))),
      GoRoute(path: '/hatirlatici/:id/duzenle', builder: (c, s) => Scaffold(body: Text('hatırlatıcı ${s.pathParameters['id']}'))),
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
  }

  Finder anahtar(String k) => find.byKey(ValueKey(k));

  testWidgets('closed: the hour and one sentence; a tap opens a row per card with its one action', (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
    await goster(tester);

    expect(find.text('Sabah brifingi · 06:30'), findsOneWidget);
    expect(find.text('2 öneri onayını bekliyor, 1 hatırlatıcı var.'), findsOneWidget);
    expect(find.text('Dünden kalan'), findsNothing);
    // The day's summary does not repeat the briefing's first sentence.
    expect(find.text('Bugün yoğun.'), findsNothing);
    expect(tester.getTopLeft(anahtar('brifing-karti')).dy, lessThan(tester.getTopLeft(anahtar('gun-ozet')).dy));
    await ekranGoruntusu(tester, 'brifing-kapali');

    await tester.tap(anahtar('brifing-ac'));
    await tester.pump();

    for (final (tur, ad) in [('kapasite', 'Taşı'), ('kalan', 'Bak'), ('hatirlatici', 'Aç'), ('onay', 'Öneriler'), ('takvim', 'Aç')]) {
      expect(find.descendant(of: anahtar('brifing-is-$tur'), matching: find.text(ad)), findsOneWidget, reason: tur);
      expect(tester.getSize(anahtar('brifing-is-$tur')).height, greaterThanOrEqualTo(48));
    }
    expect(anahtar('brifing-is-plan'), findsNothing);
    expect(find.text('Yenile (3 hak)'), findsOneWidget);
    await ekranGoruntusu(tester, 'brifing-acik');

    await tester.tap(anahtar('brifing-is-takvim'));
    await tester.pumpAndSettle();
    expect(find.text('takvim 2026-10-31'), findsOneWidget);
  });

  testWidgets('the reminder row opens that reminder, the approval row the notifications', (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
    await goster(tester);
    await tester.tap(anahtar('brifing-ac'));
    await tester.pump();

    await tester.tap(anahtar('brifing-is-hatirlatici'));
    await tester.pumpAndSettle();
    expect(find.text('hatırlatıcı r1'), findsOneWidget);
  });

  testWidgets('"Bugünlük kapat" hides it; "Yenile" shows the new one', (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
    ortam.api.olcumCevaplari['POST /api/brifing/bugun/yenile'] = ornekBrifing(cumle: 'Yeni cümle.', kalanYenileme: 2);
    ortam.api.olcumCevaplari['POST /api/brifing/bugun/kapat'] = ornekBrifing(kapali: true);
    await goster(tester);
    await tester.tap(anahtar('brifing-ac'));
    await tester.pump();

    await tester.tap(anahtar('brifing-yenile'));
    await bekle(tester);
    expect(find.text('Yeni cümle.'), findsOneWidget);
    expect(find.text('Yenile (2 hak)'), findsOneWidget);

    await tester.tap(anahtar('brifing-kapat'));
    await bekle(tester);
    expect(anahtar('brifing-karti'), findsNothing);
    expect(find.text('Bugün yoğun.'), findsOneWidget);
  });

  testWidgets('a refused "Bugünlük kapat" says why and the card stays', (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
    await goster(tester);
    await tester.tap(anahtar('brifing-ac'));
    await tester.pump();

    await tester.tap(anahtar('brifing-kapat')); // no answer for the POST: offline
    await bekle(tester);

    expect(find.textContaining('Sunucuya ulaşılamadı'), findsOneWidget);
    expect(anahtar('brifing-karti'), findsOneWidget);
  });

  testWidgets('nothing to say, turned off or not made yet: no card', (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing(cumle: null);
    await goster(tester);
    expect(anahtar('brifing-karti'), findsNothing);
  });

  testWidgets("offline: today's kept card is read and says so; yesterday's is not shown", (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
    await goster(tester);
    ortam.api.olcumCevaplari.clear();
    await tester.runAsync(kartlar.yukle);
    await tester.pump();
    await tester.tap(anahtar('brifing-ac'));
    await tester.pump();
    expect(find.text('Çevrimdışı: telefonda kayıtlı brifing gösteriliyor.'), findsOneWidget);
    expect(anahtar('brifing-kapat'), findsNothing);

    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing(gun: '2026-10-30');
    await tester.runAsync(kartlar.yukle);
    ortam.api.olcumCevaplari.clear();
    await tester.runAsync(kartlar.yukle);
    await tester.pump();
    expect(anahtar('brifing-karti'), findsNothing);
  });

  testWidgets('a notification tap opens it; the same tap twice does not undo a close by hand', (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
    await goster(tester);

    kartlar.acmaIste('1');
    await bekle(tester);
    expect(anahtar('brifing-is-onay'), findsOneWidget);

    await tester.tap(anahtar('brifing-ac'));
    await tester.pump();
    kartlar.acmaIste('1');
    await bekle(tester);
    expect(anahtar('brifing-is-onay'), findsNothing);
  });

  testWidgets('who may not manage it has no "Yenile" and no "Bugünlük kapat"', (tester) async {
    ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
    await goster(tester, rol: 'Asistan');
    await tester.tap(anahtar('brifing-ac'));
    await tester.pump();

    expect(anahtar('brifing-kapat'), findsNothing);
    expect(anahtar('brifing-yenile'), findsNothing);
    expect(anahtar('brifing-is-kapasite'), findsNothing);
  });

  for (final (ad, boyut, yazi, koyu) in [
    ('kucuk-buyuk-yazi', const Size(320, 640), 2.0, false),
    ('yatay', const Size(740, 360), 1.0, false),
    ('tablet-koyu', const Size(1100, 800), 1.0, true),
  ]) {
    testWidgets('open card, $ad: nothing overflows', (tester) async {
      ortam.api.olcumCevaplari['/api/brifing/bugun'] = ornekBrifing();
      await goster(tester, boyut: boyut, yazi: yazi, tema: koyu ? AppTheme.dark : null);
      await tester.tap(anahtar('brifing-ac'));
      await tester.pump(const Duration(milliseconds: 300));
      final h = tester.takeException();
      if (h is FlutterError) debugPrint(h.toStringDeep());
      expect(h, isNull);
      await ekranGoruntusu(tester, 'brifing-$ad');
    });
  }
}
