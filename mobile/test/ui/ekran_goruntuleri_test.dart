import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/models/enums.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/models/isler.dart';
import 'package:kafamdakiler/ui/bugun/bugun_screen.dart';
import 'package:kafamdakiler/ui/bugun/bugun_view_model.dart';
import 'package:kafamdakiler/ui/core/tik_sorusu.dart';
import 'package:kafamdakiler/ui/gun/gun_view_model.dart';
import 'package:kafamdakiler/ui/gun/yapilacak_formu.dart';
import 'package:kafamdakiler/ui/isler/isler_screen.dart';
import 'package:kafamdakiler/ui/isler/isler_view_model.dart';
import 'package:kafamdakiler/ui/takvim/takvim_screen.dart';
import 'package:kafamdakiler/ui/takvim/takvim_view_model.dart';

import '../ekran_goruntusu.dart';
import '../test_destek.dart';

/// The screens as pictures (`KD_EKRAN=<folder> flutter test test/ui/ekran_goruntuleri_test.dart` writes them; a normal run only
/// builds them): Bugün, the form, Takvim by week and by month. The hour-by-hour view has its own picture in its test.
void main() {
  late TestOrtami ortam;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await ekranHazirla();
  });
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  final isler = [
    ornekYapilacak(kimlik: 'e:1', baslik: 'BLM4581 dersi', saat: '09:00', bitisSaati: '10:30', tahminDk: 90),
    ornekYapilacak(
      kimlik: 'm:aa11bb',
      baslik: 'E-kampüsü kontrol et',
      saat: '14:00',
      tahminDk: 15,
      tahminKimden: 'kisi',
      hatirlatici: const HatirlaticiOzet(id: 'r1', saat: '14:00'),
    ),
    ornekYapilacak(kimlik: 'g:rapor', baslik: 'Dönem raporunu yaz', tahminDk: 60, gecikmeGun: 2, proje: 'Okul', oncelik: 'yuksek'),
    ornekYapilacak(kimlik: 'm:cc22dd', baslik: 'Vize slaytlarını oku', tahminDk: 120, tahminKimden: 'claude', proje: 'Okul', oncelik: 'yuksek'),
    ornekYapilacak(kimlik: 'm:ee33ff', baslik: 'Gösterim videosunu çek', tahminDk: 90, proje: 'Kafamdakiler'),
    ornekYapilacak(kimlik: 'm:ff44aa', baslik: 'Market alışverişi', oncelik: 'dusuk'),
    ornekYapilacak(kimlik: 'm:aa55bb', baslik: 'Kitap oku', tahminDk: 30, durum: 'yapildi', sureDk: 40),
  ];

  Future<void> sayfa(WidgetTester tester, Widget Function() ekran) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
    await tester.pumpWidget(testSarmalayici(
      ortam,
      kullanici,
      MaterialApp(theme: AppTheme.light, debugShowCheckedModeBanner: false, home: EkranSarmalayici(child: ekran())),
    ));
  }

  testWidgets('Bugün', (tester) async {
    ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(
      ozet: 'Bugün yoğun: vize hazırlığı ve rapor var.',
      ogeler: isler,
      etkinlikDk: 90,
      kapasiteDk: 360,
      dunden: const [DundenKalan(maddeId: 'ab12cd', baslik: 'Fatura öde', tahminDk: 10)],
    );
    ortam.api.aliskanliklar = [ornekAliskanlik(id: 's', ad: 'Su', miktar: 5), ornekAliskanlik(id: 'sp', ad: 'Spor', olcu: Olcu.evetHayir)];
    final bugun = BugunViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
    final gun = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
    addTearDown(bugun.dispose);
    addTearDown(gun.dispose);
    await tester.runAsync(() async {
      await bugun.yukle();
      await gun.yukle();
    });
    ortam.api.cevrimdisi = true;
    final router = GoRouter(routes: [GoRoute(path: '/', builder: (c, s) => BugunScreen(viewModel: bugun, gun: gun))]);
    addTearDown(router.dispose);
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
    await tester.pumpWidget(testSarmalayici(
      ortam,
      kullanici,
      MaterialApp.router(
        theme: AppTheme.light,
        debugShowCheckedModeBanner: false,
        routerConfig: router,
        builder: (c, child) => EkranSarmalayici(child: child!),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump();
    await tester.pump();

    expect(find.text('Günün özeti'), findsOneWidget);
    await ekranGoruntusu(tester, 'bugun');
  });

  testWidgets('the form', (tester) async {
    final vm = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
    addTearDown(vm.dispose);
    await sayfa(
      tester,
      () => Builder(
        builder: (context) => Scaffold(body: Center(child: TextButton(key: const ValueKey('ac'), onPressed: () => yapilacakFormuAc(context, viewModel: vm, tarih: sabitBugun, bugun: sabitBugun), child: const Text('aç')))),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('ac')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('yeni-baslik')), 'Vize slaytlarını oku');
    await tester.tap(find.byKey(const ValueKey('tahmin-60')));
    await tester.tap(find.text('Yüksek'));
    await tester.pumpAndSettle();

    await ekranGoruntusu(tester, 'form');
  });

  // K-0046: İşler and its two questions, light and dark, narrow and wide, at the normal and a larger text size. Each also checks
  // that nothing overflows and every tap target is at least 48 dp.
  group('İşler', () {
    const uzunBaslik = 'Veritabanı dersinin dönem sonu raporunu yazıp hocaya e-postayla gönder ve teslim tarihini takvime işle';

    Isler uzunlu() {
      final ornek = ornekIsler();
      return Isler(tarih: ornek.tarih, projeler: [
        ornek.projeler[0],
        const IslerProje(
          kimlik: 'staj-hazirligi',
          ad: 'Staj Hazırlığı',
          acikSayisi: 2,
          acik: [
            IslerGorev(kimlik: 'rapor', baslik: uzunBaslik, oncelik: 'yuksek'),
            IslerGorev(kimlik: 'ozgecmis', baslik: 'Özgeçmiş taslağı', bugunde: BugundeHali.yapilacak),
          ],
        ),
        ornek.projeler[2],
      ]);
    }

    Future<void> ciz(WidgetTester tester, {required ThemeData tema, required double en, required double yazi, required Widget Function() ekran}) async {
      tester.view.physicalSize = Size(en, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = yazi;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
      await tester.pumpWidget(testSarmalayici(
        ortam,
        kullanici,
        MaterialApp(
          theme: tema,
          debugShowCheckedModeBanner: false,
          builder: (c, child) => EkranSarmalayici(child: child!),
          home: ekran(),
        ),
      ));
    }

    Future<void> yerles(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> denetle(WidgetTester tester, String ad) async {
      expect(tester.takeException(), isNull, reason: ad);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: ad);
      await ekranGoruntusu(tester, ad);
    }

    for (final (temaAdi, tema) in [('acik', AppTheme.light), ('koyu', AppTheme.dark)]) {
      for (final (en, yazi) in [(360.0, 1.0), (360.0, 1.3), (412.0, 1.0), (412.0, 1.3)]) {
        final son = '$temaAdi-${en.round()}-${(yazi * 10).round()}';

        testWidgets('closed, open, the hide question and a long title ($son)', (tester) async {
          ortam.api.islerYaniti = uzunlu();
          ortam.api.gizliProjeler['eski-proje'] = 'Eski Proje';
          final vm = IslerViewModel(repo: ortam.isler, esitleyici: ortam.esitleyici, sahip: () => true);
          addTearDown(vm.dispose);
          await ciz(tester, tema: tema, en: en, yazi: yazi, ekran: () => IslerScreen(viewModel: vm));
          await tester.runAsync(vm.yukle);
          await yerles(tester);
          await denetle(tester, 'isler-kapali-$son');

          Future<void> bas(String k) async {
            await tester.ensureVisible(find.byKey(ValueKey(k)));
            await tester.pump();
            await tester.tap(find.byKey(ValueKey(k)));
            await yerles(tester);
          }

          await bas('proje-baslik-kitap-kulubu');
          await bas('gorev-uye-girisi');
          await bas('bolum-kitap-kulubu/bekleyen');
          await denetle(tester, 'isler-acik-$son');

          await bas('gizle-kitap-kulubu');
          await denetle(tester, 'isler-gizle-$son');
          await tester.tap(find.text('Vazgeç'));
          await yerles(tester);

          await bas('proje-baslik-kitap-kulubu');
          await bas('proje-baslik-staj-hazirligi');
          await denetle(tester, 'isler-uzun-$son');
        });

        testWidgets('empty ($son)', (tester) async {
          final vm = IslerViewModel(repo: ortam.isler, esitleyici: ortam.esitleyici, sahip: () => true);
          addTearDown(vm.dispose);
          await ciz(tester, tema: tema, en: en, yazi: yazi, ekran: () => IslerScreen(viewModel: vm));
          await tester.runAsync(vm.yukle);
          await yerles(tester);
          await denetle(tester, 'isler-bos-$son');
        });

        testWidgets('the tick question ($son)', (tester) async {
          await ciz(
            tester,
            tema: tema,
            en: en,
            yazi: yazi,
            ekran: () => Scaffold(
              body: Builder(
                builder: (context) => Center(child: TextButton(key: const ValueKey('ac'), onPressed: () => tikSorusu(context, uzunBaslik), child: const Text('aç'))),
              ),
            ),
          );
          await tester.tap(find.byKey(const ValueKey('ac')));
          await tester.pumpAndSettle();
          await denetle(tester, 'tik-sorusu-$son');
          await tester.tap(find.byKey(const ValueKey('tik-vazgec')));
          await tester.pumpAndSettle();
        });
      }
    }
  });

  group('Takvim', () {
    Future<TakvimViewModel> takvim(WidgetTester tester, {required TakvimGorunumu gorunum}) async {
      ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(ozet: null, ogeler: isler.where((o) => o.tur != YapilacakTuru.gorev).toList(), etkinlikDk: 90);
      ortam.api.takvimYaniti = TakvimAraligi(
        gunler: [
          for (var i = 0; i < 42; i++)
            if (i % 3 != 2)
              TakvimGunu(
                tarih: DateTime.utc(2026, 10, 26 + i),
                sayilar: TakvimSayilari(plan: i % 4, hatirlatici: i % 5 == 0 ? 1 : 0, etkinlik: i % 7 == 1 ? 2 : 0),
                yukAsimi: i == 5 || i == 12,
              ),
        ],
        yaklasan: [ornekYapilacak(kimlik: 'h:r1', baslik: 'Kira öde', tarih: DateTime.utc(2026, 11, 3))],
      );
      final vm = TakvimViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
      addTearDown(vm.dispose);
      if (gorunum == TakvimGorunumu.ay) await tester.runAsync(() => vm.gorunumDegistir(TakvimGorunumu.ay));
      await tester.runAsync(vm.yukle);
      ortam.api.cevrimdisi = true;
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
      await tester.pumpWidget(testSarmalayici(
        ortam,
        kullanici,
        MaterialApp(theme: AppTheme.light, debugShowCheckedModeBanner: false, home: EkranSarmalayici(child: TakvimScreen(viewModel: vm))),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      await tester.pump();
      return vm;
    }

    testWidgets('week', (tester) async {
      await takvim(tester, gorunum: TakvimGorunumu.hafta);
      await ekranGoruntusu(tester, 'takvim-hafta');
    });

    testWidgets('month', (tester) async {
      await takvim(tester, gorunum: TakvimGorunumu.ay);
      await ekranGoruntusu(tester, 'takvim-ay');
    });
  });
}
