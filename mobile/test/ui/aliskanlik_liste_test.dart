import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/aliskanlik.dart';
import 'package:kafamdakiler/data/models/enums.dart';
import 'package:kafamdakiler/data/models/gun.dart';
import 'package:kafamdakiler/data/models/oge.dart';
import 'package:kafamdakiler/data/models/oturum.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_detay_screen.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_detay_view_model.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_liste_screen.dart';
import 'package:kafamdakiler/ui/aliskanliklar/aliskanlik_liste_view_model.dart';

import '../test_destek.dart';

/// The Alışkanlıklar tab: the two sections, the quick writes, the drag that reorders them, the archive, the + button and the
/// habit's page with its menu, shelf and latest sessions.
void main() {
  late TestOrtami ortam;
  late GoRouter router;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Future<void> bekle(WidgetTester tester, [int ms = 150]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump();
    await tester.pump();
  }

  Aliskanlik tamamlanmis(Aliskanlik a) => a.copyWith(
        bugun: BugunDurumu(tarih: sabitBugun, miktar: a.gunlukHedef ?? 1, deger: 1, planli: true),
      );

  Future<AliskanlikListeViewModel> goster(WidgetTester tester, {String rol = 'Sahip', bool cevrimdisi = true, double olcek = 1, double boy = 1800}) async {
    tester.view.physicalSize = Size(360, boy);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam, rol: rol)))!;
    final vm = AliskanlikListeViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
    addTearDown(vm.dispose);
    await tester.runAsync(vm.yukle);
    if (cevrimdisi) ortam.api.cevrimdisi = true;
    router = GoRouter(routes: [
      GoRoute(path: '/', builder: (c, s) => AliskanlikListeScreen(viewModel: vm)),
      GoRoute(path: '/aliskanlik/yeni', builder: (c, s) => const Scaffold(body: Text('yeni form'))),
      GoRoute(path: '/aliskanlik/:id', builder: (c, s) => Scaffold(body: Text('detay ${s.pathParameters['id']}'))),
      GoRoute(path: '/oge/:id/oturum', builder: (c, s) => Scaffold(body: Text('kronometre ${s.pathParameters['id']}'))),
      GoRoute(path: '/raf/:id/oge-yeni', builder: (c, s) => Scaffold(body: Text('öğe formu ${s.pathParameters['id']}'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(testSarmalayici(
      ortam,
      kullanici,
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(olcek)), child: child!),
      ),
    ));
    await bekle(tester);
    return vm;
  }

  Future<List<BekleyenIslemlerData>> kuyruk(WidgetTester tester) async =>
      (await tester.runAsync(() => ortam.db.select(ortam.db.bekleyenIslemler).get()))!;

  group('the list', () {
    testWidgets('the date, the two sections with their count, and the archive row', (tester) async {
      ortam.api.aliskanliklar = [
        tamamlanmis(ornekAliskanlik(id: 'a', ad: 'Spor', olcu: Olcu.evetHayir)),
        ornekAliskanlik(id: 'b', ad: 'Su', miktar: 5, sira: 1),
        ornekAliskanlik(id: 'd', ad: 'Pazartesi koşusu', planli: false, sira: 2),
      ];
      await goster(tester);

      expect(find.text('CUMARTESİ, 31 EKİM'), findsOneWidget);
      expect(find.text('BUGÜN · 1 / 2'), findsOneWidget);
      expect(find.text('BUGÜN PLANLI DEĞİL'), findsOneWidget);
      double y(String metin) => tester.getTopLeft(find.text(metin)).dy;
      expect(y('Spor'), lessThan(y('Su')));
      expect(y('BUGÜN PLANLI DEĞİL'), greaterThan(y('Su')));
      expect(y('Pazartesi koşusu'), greaterThan(y('BUGÜN PLANLI DEĞİL')));
      expect(y('Arşiv'), greaterThan(y('Pazartesi koşusu')));
      expect(find.byTooltip('Bir artır'), findsNWidgets(2), reason: 'the unplanned habit takes writes too');
      expect(find.byTooltip('Arşivdekileri göster'), findsNothing, reason: 'no archive button in the top bar');
    });

    testWidgets('with every habit planned today there is no second heading', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su')];
      await goster(tester);

      expect(find.text('BUGÜN PLANLI DEĞİL'), findsNothing);
    });

    testWidgets('the + button opens the new habit form', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su')];
      await goster(tester);
      await tester.tap(find.byTooltip('Yeni alışkanlık'));
      await tester.pumpAndSettle();
      expect(find.text('yeni form'), findsOneWidget);
    });

    testWidgets('the Asistan has no + button, no write control and cannot drag', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su'), ornekAliskanlik(id: 'c', ad: 'Yoga', olcu: Olcu.evetHayir, sira: 1)];
      await goster(tester, rol: 'Asistan');

      expect(find.byTooltip('Yeni alışkanlık'), findsNothing);
      expect(find.byTooltip('Bir artır'), findsNothing);
      expect(find.byTooltip('Yapıldı olarak işaretle'), findsNothing);
      expect(find.byType(ReorderableDelayedDragStartListener), findsNothing);
    });

    testWidgets('a counter\'s plus writes the day through the queue and shows at once', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su', miktar: 5)];
      await goster(tester);

      await tester.tap(find.byTooltip('Bir artır'));
      await bekle(tester);

      final satir = (await kuyruk(tester)).single;
      expect(satir.tur, BekleyenTur.gunYaz);
      expect(satir.hedefId, 'b');
      expect(satir.govde, contains('"miktar":6.0'));
      expect(find.textContaining('6 / 8'), findsWidgets);
    });

    testWidgets('offline, the dot of today and the section count follow the queued write', (tester) async {
      Gun gun(int once) => Gun(tarih: sabitBugun.subtract(Duration(days: once)), miktar: 0, deger: 0, planli: true, guc: 0);
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su', miktar: 7).copyWith(sonGunler: [for (var i = 6; i >= 0; i--) gun(i)])];
      await goster(tester);
      expect(find.byKey(const ValueKey('nokta-31-yapilmadi')), findsOneWidget);

      await tester.tap(find.byTooltip('Bir artır'));
      await bekle(tester);

      expect(find.byKey(const ValueKey('nokta-31-tamam')), findsOneWidget);
      expect(find.byKey(const ValueKey('nokta-30-yapilmadi')), findsOneWidget);
      expect(find.text('BUGÜN · 1 / 1'), findsOneWidget);
    });

    testWidgets('a cache written before the last seven days were sent still opens', (tester) async {
      final eski = ornekAliskanlik(id: 'b', ad: 'Su').toJson()..remove('sonGunler');
      expect(Aliskanlik.fromJson(jsonDecode(jsonEncode(eski)) as Map<String, dynamic>).sonGunler, isEmpty);
    });

    testWidgets('a yes/no habit is ticked, and its own button takes it back', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'a', ad: 'Yoga', olcu: Olcu.evetHayir)];
      await goster(tester);

      await tester.tap(find.byTooltip('Yapıldı olarak işaretle'));
      await bekle(tester);
      expect((await kuyruk(tester)).single.tur, BekleyenTur.gunYaz);
      expect(find.text('İşaretlendi'), findsOneWidget);
      expect(find.text('Geri al'), findsNothing);

      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Yapıldı · geri al'));
      await bekle(tester);
      expect((await kuyruk(tester)).map((s) => s.tur), [BekleyenTur.gunYaz, BekleyenTur.gunSil]);
      // The first message leaves before the second one comes.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Geri alındı'), findsOneWidget);
    });

    testWidgets('the name opens the habit\'s page', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su')];
      await goster(tester);

      await tester.tap(find.text('Su'));
      await tester.pumpAndSettle();

      expect(find.text('detay b'), findsOneWidget);
    });

    testWidgets('empty list: the message, where the + is, and the archive row', (tester) async {
      await goster(tester);
      expect(find.text('Henüz alışkanlık yok.'), findsOneWidget);
      expect(find.text('Sağ alttaki + ile ekle.'), findsOneWidget);
      expect(find.text('Arşiv'), findsOneWidget);
    });

    testWidgets('a server error on the first load: the message and a retry button', (tester) async {
      ortam.api.sunucuHatasi = 500;
      await goster(tester, cevrimdisi: false);

      expect(find.textContaining('Liste alınamadı (sunucu hatası 500)'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
    });

    testWidgets('360 dp and text at 1,3: no overflow with a long name; the top bar has the bell and the profile', (tester) async {
      ortam.api.aliskanliklar = [
        ornekAliskanlik(id: 'b', ad: 'Çok uzun bir alışkanlık adı taşmamalı ekranda', miktar: 5),
        ornekAliskanlik(id: 'r', ad: 'Kitap okuma', tur: AliskanlikTuru.raf, birim: 'sayfa', hedef: 30, sira: 1),
      ];
      await goster(tester, olcek: 1.3);

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Profil'), findsOneWidget);
      expect(find.byTooltip('Bildirimler'), findsOneWidget);
    });
  });

  group('a shelf habit', () {
    const sapiens = OgeOzet(id: 'k1', ad: 'Sapiens', guncelKonum: 212, toplam: 412, ilerleme: 0.51);
    const atomic = OgeOzet(id: 'k2', ad: 'Atomic Habits', guncelKonum: 48, toplam: 320, ilerleme: 0.15);

    Aliskanlik kitap(List<OgeOzet> kitaplar) => ornekAliskanlik(
          id: 'r',
          ad: 'Kitap okuma',
          tur: AliskanlikTuru.raf,
          birim: 'sayfa',
          hedef: 30,
          devamEdenler: kitaplar,
        );

    testWidgets('the book in progress with "Okudum" and the stopwatch icon; "Okudum" opens the reading entry', (tester) async {
      ortam.api.aliskanliklar = [kitap(const [sapiens])];
      await goster(tester);

      expect(find.text('Sapiens'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('okudum-k1')));
      await tester.pumpAndSettle();

      expect(find.text('Okuma kaydı'), findsOneWidget);
      expect(find.text('Nereye kadar geldin? (212 / 412)'), findsOneWidget);
    });

    testWidgets('with several books the chosen cover\'s book is the one the entry opens on', (tester) async {
      ortam.api.aliskanliklar = [kitap(const [sapiens, atomic])];
      await goster(tester);

      await tester.tap(find.byTooltip('Atomic Habits'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('okudum-k2')));
      await tester.pumpAndSettle();

      expect(find.text('Nereye kadar geldin? (48 / 320)'), findsOneWidget);
    });

    testWidgets('"Kronometre" opens the stopwatch page of the book', (tester) async {
      ortam.api.aliskanliklar = [kitap(const [sapiens])];
      await goster(tester);

      await tester.tap(find.byKey(const ValueKey('kronometre-k1')));
      await tester.pumpAndSettle();

      expect(find.text('kronometre k1'), findsOneWidget);
    });

    testWidgets('no book in progress: "Kitap ekle"', (tester) async {
      ortam.api.aliskanliklar = [kitap(const [])];
      await goster(tester);

      expect(find.text('Devam eden kitap yok.'), findsOneWidget);
      await tester.tap(find.text('Kitap ekle'));
      await tester.pumpAndSettle();

      expect(find.text('öğe formu r'), findsOneWidget);
    });

    testWidgets('the Asistan account sees the book but not the reading buttons', (tester) async {
      ortam.api.aliskanliklar = [kitap(const [sapiens])];
      await goster(tester, rol: 'Asistan');

      expect(find.text('Sapiens'), findsOneWidget);
      expect(find.byKey(const ValueKey('okudum-k1')), findsNothing);
      expect(find.byKey(const ValueKey('kronometre-k1')), findsNothing);
    });
  });

  group('the archive', () {
    testWidgets('the archived habits as cards, with no + and no archive row; the back button returns', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Eski alışkanlık')];
      final vm = await goster(tester, cevrimdisi: false);

      await tester.tap(find.byKey(const ValueKey('arsiv-satiri')));
      await bekle(tester);
      await tester.pumpAndSettle();

      expect(vm.arsiv, isTrue);
      expect(find.text('Eski alışkanlık'), findsOneWidget);
      expect(find.byTooltip('Bir artır'), findsOneWidget);
      expect(find.byTooltip('Yeni alışkanlık'), findsNothing);
      expect(find.byKey(const ValueKey('arsiv-satiri')), findsNothing);

      await tester.tap(find.byType(BackButton));
      await bekle(tester);
      expect(vm.arsiv, isFalse);
    });

    testWidgets('an empty archive says so', (tester) async {
      await goster(tester, cevrimdisi: false);
      await tester.tap(find.byKey(const ValueKey('arsiv-satiri')));
      await bekle(tester);

      expect(find.text('Arşivde alışkanlık yok.'), findsOneWidget);
    });
  });

  group('reordering', () {
    // Server order: two planned habits with an unplanned one between them.
    List<Aliskanlik> uc() => [
          ornekAliskanlik(id: 'a', ad: 'Birinci'),
          ornekAliskanlik(id: 'x', ad: 'Planlı değil', planli: false, sira: 1),
          ornekAliskanlik(id: 'b', ad: 'İkinci', sira: 2),
        ];

    Future<void> surukle(WidgetTester tester) async {
      final bas = tester.getCenter(find.text('Birinci'));
      final hedef = tester.getCenter(find.byKey(const ValueKey('kart-b')));
      final parmak = await tester.startGesture(bas);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      for (var i = 0; i < 6; i++) {
        await parmak.moveBy(Offset(0, (hedef.dy - bas.dy + 40) / 6));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await parmak.up();
      await tester.pumpAndSettle();
      await bekle(tester);
    }

    testWidgets('a card moves inside its section; the server gets every habit and the other section keeps its place', (tester) async {
      ortam.api.aliskanliklar = uc();
      final vm = await goster(tester, cevrimdisi: false);

      await surukle(tester);

      expect(ortam.api.siralar, [
        ['b', 'x', 'a'],
      ]);
      expect((await tester.runAsync(ortam.repo.onbellektenOku))!.map((a) => a.id), ['a', 'x', 'b'],
          reason: 'the reload after saving reads the fake server, which keeps its order');
      expect(vm.liste, hasLength(3));
    });

    testWidgets('offline the cards go back and a message says why', (tester) async {
      ortam.api.aliskanliklar = uc();
      final vm = await goster(tester);

      await surukle(tester);

      expect(vm.liste!.map((a) => a.id), ['a', 'x', 'b']);
      expect(find.textContaining('internet bağlantısı gerekir'), findsOneWidget);
      expect((await tester.runAsync(ortam.repo.onbellektenOku))!.map((a) => a.id), ['a', 'x', 'b']);
    });

    testWidgets('a refused order goes back too', (tester) async {
      ortam.api.aliskanliklar = uc();
      ortam.api.siraHatasi = 500;
      final vm = await goster(tester, cevrimdisi: false);

      await surukle(tester);

      expect(vm.liste!.map((a) => a.id), ['a', 'x', 'b']);
      expect(find.textContaining('Sunucu hata verdi (500)'), findsOneWidget);
    });
  });

  group('the habit page', () {
    Future<AliskanlikDetayViewModel> detay(WidgetTester tester, String id, {String rol = 'Sahip', double olcek = 1}) async {
      tester.view.physicalSize = const Size(360, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam, rol: rol)))!;
      final vm = AliskanlikDetayViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici, id: id);
      addTearDown(vm.dispose);
      await tester.runAsync(vm.yukle);
      // The page is on top of another one: deleting the habit pops it.
      router = GoRouter(routes: [
        GoRoute(path: '/', builder: (c, s) => const Scaffold(body: Text('liste'))),
        GoRoute(path: '/detay', builder: (c, s) => AliskanlikDetayScreen(viewModel: vm)),
        GoRoute(path: '/aliskanlik/:id/duzenle', builder: (c, s) => Scaffold(body: Text('düzenle ${s.pathParameters['id']}'))),
        GoRoute(path: '/raf/:id/oge-yeni', builder: (c, s) => Scaffold(body: Text('öğe formu ${s.pathParameters['id']}'))),
        GoRoute(path: '/oge/:id', builder: (c, s) => Scaffold(body: Text('öğe ${s.pathParameters['id']}'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(testSarmalayici(
        ortam,
        kullanici,
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(olcek)), child: child!),
        ),
      ));
      router.push('/detay');
      await bekle(tester);
      return vm;
    }

    Oturum oturum(String id, String ogeAd, double bas, double bit, int gun, {int? dakika}) => Oturum(
          id: id,
          ogeId: 'k1',
          tarih: DateTime.utc(2026, 10, gun),
          baslangicKonum: bas,
          bitisKonum: bit,
          miktar: bit - bas,
          dakika: dakika,
          olusturulma: DateTime.utc(2026, 10, gun),
          son: false,
          ogeAd: ogeAd,
        );

    List<Gun> gunler() => [
          for (var i = 40; i >= 0; i--)
            Gun(tarih: sabitBugun.subtract(Duration(days: i)), miktar: i.isEven ? 8 : 0, deger: i.isEven ? 1 : 0, planli: true, guc: 0.5),
        ];

    Aliskanlik rafli() => ornekAliskanlik(
          id: 'r',
          ad: 'Kitap okuma',
          tur: AliskanlikTuru.raf,
          birim: 'sayfa',
          hedef: 30,
          devamEdenler: const [OgeOzet(id: 'k1', ad: 'Sapiens', guncelKonum: 212, toplam: 412, ilerleme: 0.51)],
        );

    testWidgets('a shelf habit: stats, the shelf with its items and year, the days and the latest sessions, in order', (tester) async {
      ortam.api.aliskanliklar = [rafli()];
      ortam.api.gunler = {'r': gunler()};
      ortam.api.ogeler = [
        ornekOge(id: 'k1', aliskanlikId: 'r'),
        Oge(
          id: 'k2',
          aliskanlikId: 'r',
          ad: 'Biten kitap',
          baslangicKonumu: 0,
          guncelKonum: 40,
          durum: OgeDurumu.bitti,
          bitisTarihi: DateTime.utc(2026, 9, 1),
          olusturulma: DateTime.utc(2026, 8, 1),
        ),
      ];
      ortam.api.sonOturumlar = [oturum('o2', 'Sapiens', 200, 212, 31, dakika: 18), oturum('o1', 'Biten kitap', 30, 40, 30)];
      await detay(tester, 'r', olcek: 1.3);

      expect(find.text('SERİ'), findsOneWidget);
      expect(find.text('Her gün · günde en az 30 sayfa'), findsOneWidget);
      expect(find.byKey(const ValueKey('detay-raf')), findsOneWidget);
      expect(find.text('DEVAM · 1'), findsOneWidget);
      expect(find.text('BİTTİ · 1'), findsOneWidget);
      expect(find.text('SIRADAKİ · 0'), findsNothing);
      expect(find.text('YIL ÖZETİ'), findsOneWidget);
      expect(find.text('Kitap ekle'), findsOneWidget);
      expect(find.text('GÜNLER'), findsOneWidget);
      expect(find.text('GÜNLÜK MİKTAR (SAYFA)'), findsOneWidget);
      expect(find.byKey(const ValueKey('miktar-grafigi')), findsOneWidget);
      expect(find.text('Rafa git'), findsNothing);
      final satirlar =
          tester.widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('detay-oturumlar')), matching: find.byType(Text))).map((t) => t.data).toList();
      expect(satirlar, containsAllInOrder(['Sapiens · 200 → 212', '31 Ekim · 18 dk', 'Biten kitap · 30 → 40', '30 Ekim']));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Okudum'));
      await tester.pumpAndSettle();
      expect(find.text('Okuma kaydı'), findsOneWidget);
    });

    testWidgets('the Asistan sees the shelf without "Kitap ekle" and "Okudum", and has no menu', (tester) async {
      ortam.api.aliskanliklar = [rafli()];
      ortam.api.ogeler = [ornekOge(id: 'k1', aliskanlikId: 'r')];
      await detay(tester, 'r', rol: 'Asistan');

      expect(find.byKey(const ValueKey('detay-raf')), findsOneWidget);
      expect(find.text('Kitap ekle'), findsNothing);
      expect(find.text('Okudum'), findsNothing);
      expect(find.byTooltip('Diğer işlemler'), findsNothing);
    });

    testWidgets('a counter: the day map of the last five weeks and the chart, no shelf and no sessions', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su')];
      ortam.api.gunler = {'b': gunler()};
      await detay(tester, 'b');

      // 2026-10-31 is a Saturday: the map starts on Monday 28 September.
      expect(find.byKey(const ValueKey('harita-10-31-tamam')), findsOneWidget);
      expect(find.byKey(const ValueKey('harita-10-30-yapilmadi')), findsOneWidget);
      expect(find.byKey(const ValueKey('harita-9-28-yoktu')), findsOneWidget);
      expect(find.byKey(const ValueKey('harita-9-27-yoktu')), findsNothing);
      expect(find.byKey(const ValueKey('miktar-grafigi')), findsOneWidget);
      expect(find.byKey(const ValueKey('detay-raf')), findsNothing);
      expect(find.byKey(const ValueKey('detay-oturumlar')), findsNothing);
    });

    testWidgets('a yes/no habit has no chart; without any record there is one sentence instead', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'a', ad: 'Yoga', olcu: Olcu.evetHayir), ornekAliskanlik(id: 'b', ad: 'Su', sira: 1)];
      ortam.api.gunler = {'a': gunler()};
      await detay(tester, 'a');
      expect(find.text('GÜNLER'), findsOneWidget);
      expect(find.byKey(const ValueKey('miktar-grafigi')), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await detay(tester, 'b');
      expect(find.text('Henüz kayıt yok.'), findsOneWidget);
      expect(find.text('GÜNLER'), findsNothing);
    });

    testWidgets('offline the sessions and the days are left out and the rest of the page shows', (tester) async {
      ortam.api.aliskanliklar = [rafli()];
      ortam.api.sonOturumlar = [oturum('o1', 'Sapiens', 200, 212, 31)];
      await tester.runAsync(() => ortam.repo.listele());
      ortam.api.cevrimdisi = true;
      await detay(tester, 'r');

      expect(find.text('Kitap okuma'), findsOneWidget);
      expect(find.byKey(const ValueKey('detay-oturumlar')), findsNothing);
      expect(find.text('GÜNLER'), findsNothing);
    });

    testWidgets('the menu: edit, archive and delete (the Sahip only)', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su')];
      await detay(tester, 'b');

      await tester.tap(find.byTooltip('Diğer işlemler'));
      await tester.pumpAndSettle();
      expect(find.text('Düzenle'), findsOneWidget);
      expect(find.text('Arşivle'), findsOneWidget);
      expect(find.text('Sil'), findsOneWidget);

      await tester.tap(find.text('Arşivle'));
      await bekle(tester);
      expect(ortam.api.aliskanlikYazimlari, ['guncelle:b:true']);
    });

    testWidgets('delete asks first', (tester) async {
      ortam.api.aliskanliklar = [ornekAliskanlik(id: 'b', ad: 'Su')];
      await detay(tester, 'b');

      await tester.tap(find.byTooltip('Diğer işlemler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sil'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bu geri alınamaz'), findsOneWidget);
      expect(ortam.api.aliskanlikYazimlari, isEmpty, reason: 'nothing is deleted before the person confirms');

      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Sil')));
      await bekle(tester);
      await tester.pumpAndSettle();
      expect(ortam.api.aliskanlikYazimlari, ['sil:b']);
      expect(find.text('liste'), findsOneWidget, reason: 'the page closed after the delete');
    });
  });
}
