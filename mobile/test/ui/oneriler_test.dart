import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/models/ben.dart';
import 'package:kafamdakiler/data/models/bildirim_ogesi.dart';
import 'package:kafamdakiler/data/models/eylem.dart';
import 'package:kafamdakiler/data/repositories/kullanici_repository.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/bildirimler/bildirimler_screen.dart';
import 'package:kafamdakiler/ui/bildirimler/bildirimler_view_model.dart';
import 'package:kafamdakiler/ui/oneriler/oneri_view_model.dart';
import 'package:kafamdakiler/ui/shell/bildirim_sayisi_view_model.dart';
import 'package:kafamdakiler/ui/shell/ust_sag.dart';
import 'package:provider/provider.dart';

import '../ekran_goruntusu.dart';
import '../test_destek.dart';

/// "Öneriler (N)" on Bildirimler (K-0044/m02) and the number on the bell.
void main() {
  late SahteApi api;
  late TestOrtami ortam;
  late OneriViewModel oneriler;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await ekranHazirla();
  });
  setUp(() {
    api = SahteApi();
    ortam = TestOrtami(api: api);
  });
  tearDown(() async => ortam.kapat());

  Future<void> bekle(WidgetTester tester, [int ms = 120]) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms ~/ 3)));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> goster(
    WidgetTester tester, {
    String rol = 'Sahip',
    List<String> izinler = const [],
    Size boyut = const Size(400, 1400),
    double yaziOlcegi = 1,
    ThemeData? tema,
    int? sunucuHatasi,
  }) async {
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.ben_ = Ben(id: 'u', email: 'x@y.z', roller: [rol], izinler: izinler);
    final kullanici = KullaniciRepository(api: api, db: ortam.db);
    await tester.runAsync(kullanici.yukle);
    api.sunucuHatasi = sunucuHatasi;
    final bildirimler = BildirimlerViewModel(
      repo: ortam.bildirimMerkezi,
      hatirlaticilar: ortam.hatirlaticilar,
      esitleyici: ortam.esitleyici,
      simdi: () => sabitAn,
    );
    addTearDown(bildirimler.dispose);
    oneriler = OneriViewModel(
      repo: ortam.eylemler,
      esitleyici: ortam.esitleyici,
      okuyabilir: () => kullanici.izinVar('eylem.oku'),
      onaylayabilir: () => kullanici.izinVar('eylem.onayla'),
    );
    addTearDown(oneriler.dispose);
    await tester.runAsync(() => Future.wait([bildirimler.yukle(), oneriler.yukle()]));
    await tester.pumpWidget(testSarmalayici(
      ortam,
      kullanici,
      MaterialApp(
        theme: tema ?? AppTheme.light,
        debugShowCheckedModeBanner: false,
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(yaziOlcegi)),
          child: child!,
        ),
        home: EkranSarmalayici(
          child: BildirimlerScreen(
            viewModel: bildirimler,
            oneriler: oneriler,
            yakalamaOkuyabilir: kullanici.izinVar('yakalama.oku'),
            yazabilir: kullanici.sahip,
          ),
        ),
      ),
    ));
    await bekle(tester);
  }

  Finder anahtar(String k) => find.byKey(ValueKey(k));
  Finder iletideGeriAl() => find.widgetWithText(SnackBarAction, 'Geri al');

  Future<void> bas(WidgetTester tester, Finder ne) async {
    await tester.ensureVisible(ne);
    await tester.pump();
    await tester.tap(ne);
    await bekle(tester);
  }

  Future<List<BekleyenIslemlerData>> kuyruk(WidgetTester tester) async => (await tester.runAsync(ortam.esitleyici.bekleyenler))!;

  List<String> kararlar() => [
        for (final c in api.cagrilar)
          if (c.startsWith('eylemUygula:') || c.startsWith('eylemReddet:') || c.startsWith('eylemGeriAl:')) c,
      ];

  group('the section', () {
    testWidgets('counts the waiting ones and says where each came from', (tester) async {
      api.eylemler = [
        ornekEylem(id: 'a', ozet: 'Dişçi', kaynak: 'yakala', yakalamaId: 'y1', yakalamaMetni: 'yarın dişçi', guven: 0.4),
        ornekEylem(
          id: 'b',
          ozet: 'Ödev',
          kaynak: 'gmail',
          gerekce: 'Cuma teslim.\nhttps://mail.google.com/mail/u/0/#inbox/18f0abc',
          createdAt: DateTime.utc(2026, 11, 1, 9),
        ),
      ];
      api.bildirimler = [BildirimOgesi(id: 'n', baslik: 'Bir bildirim', metin: '', zaman: sabitAn)];
      await goster(tester);

      expect(find.text('ÖNERİLER (2)'), findsOneWidget);
      expect(find.text('«yarın dişçi»'), findsOneWidget);
      expect(find.text('Claude emin değil; kurmadan önce bak.'), findsOneWidget);
      expect(find.text('Gmail'), findsOneWidget);
      expect(find.text('Mailde aç'), findsOneWidget);
      expect(tester.getTopLeft(find.text('ÖNERİLER (2)')).dy, lessThan(tester.getTopLeft(find.text('Bir bildirim')).dy));
    });

    testWidgets('with nothing waiting it says so, and the notifications say their own', (tester) async {
      await goster(tester);

      expect(find.text('ÖNERİLER (0)'), findsOneWidget);
      expect(find.text('Bekleyen öneri yok.'), findsOneWidget);
      expect(find.text('Henüz bildirim yok.'), findsOneWidget);
    });

    testWidgets('a server error says why', (tester) async {
      await goster(tester, sunucuHatasi: 500);

      expect(find.textContaining('Sunucu hata verdi (500)'), findsOneWidget);
      expect(find.text('Bekleyen öneri yok.'), findsNothing);
    });

    testWidgets('the Asistan without "eylem.onayla" has no button; without "eylem.oku" there is no section', (tester) async {
      api.eylemler = [
        ornekEylem(id: 'a', ozet: 'Dişçi'),
        ornekEylem(id: 'h', ozet: 'Spor', durum: EylemDurumu.hatali, hataMesaji: 'Gün geçmişte.', yenidenDenenir: true),
        ornekEylem(id: 'u', ozet: 'Kurulan', durum: EylemDurumu.uygulandi),
      ];
      await goster(tester, rol: 'Asistan', izinler: ['eylem.oku']);

      expect(find.text('Dişçi'), findsOneWidget);
      await bas(tester, find.text('Son kurulanlar (1)'));
      for (final ad in ['Kur', 'Yoksay', 'Düzelt', 'Yeniden dene', 'Geri al']) {
        expect(find.text(ad), findsNothing, reason: ad);
      }
      expect(anahtar('oneri-diger-a'), findsNothing);
    });

    testWidgets('without "eylem.oku" the notifications stand alone', (tester) async {
      api.eylemler = [ornekEylem(id: 'a', ozet: 'Dişçi')];
      await goster(tester, rol: 'Asistan');

      expect(anahtar('oneriler-bolumu'), findsNothing);
      expect(find.text('Dişçi'), findsNothing);
    });
  });

  group('decisions', () {
    setUp(() => api.eylemler = [ornekEylem(id: 'a', ozet: 'Dişçi')]);

    testWidgets('"Kur" sets it up; it moves to "Son kurulanlar", where "Geri al" takes it back', (tester) async {
      await goster(tester);

      await bas(tester, anahtar('oneri-kur-a'));

      expect(kararlar(), ['eylemUygula:a']);
      expect(find.textContaining('Kuruldu: Dişçi'), findsOneWidget);
      expect(find.text('ÖNERİLER (0)'), findsOneWidget);

      await bas(tester, find.text('Son kurulanlar (1)'));
      await bas(tester, anahtar('geri-al-a'));

      expect(kararlar().last, 'eylemGeriAl:a');
      expect(find.text('Geri alındı'), findsOneWidget);
      expect(find.text('Son kurulanlar (1)'), findsNothing);
    });

    testWidgets('offline "Kur" waits in the queue and is sent once', (tester) async {
      await goster(tester);
      api.cevrimdisi = true;

      await bas(tester, anahtar('oneri-kur-a'));

      expect(find.textContaining('Gönderilecek: Dişçi'), findsOneWidget);
      expect(anahtar('oneri-kur-a'), findsNothing);
      expect((await kuyruk(tester)).single.tur, BekleyenTur.eylemUygula);

      api.cevrimdisi = false;
      api.cagrilar.clear();
      await tester.runAsync(ortam.esitleyici.gonder);
      await tester.runAsync(ortam.esitleyici.gonder);
      await bekle(tester);

      expect(kararlar(), ['eylemUygula:a']);
      expect(await kuyruk(tester), isEmpty);
    });

    testWidgets('offline "Geri al" waits in the queue', (tester) async {
      api.eylemler = [ornekEylem(id: 'a', ozet: 'Dişçi', durum: EylemDurumu.uygulandi)];
      await goster(tester);
      await bas(tester, find.text('Son kurulanlar (1)'));
      api.cevrimdisi = true;

      await bas(tester, anahtar('geri-al-a'));

      expect(find.text('Bağlantı gelince geri alınacak'), findsOneWidget);
      expect((await kuyruk(tester)).single.tur, BekleyenTur.eylemGeriAl);
    });

    testWidgets('"Yoksay" rejects it; "Bir daha önerme" asks first', (tester) async {
      api.eylemler = [ornekEylem(id: 'a', ozet: 'Dişçi'), ornekEylem(id: 'b', ozet: 'Ödev')];
      await goster(tester);

      await bas(tester, anahtar('oneri-yoksay-a'));
      expect(kararlar(), ['eylemReddet:a:false']);
      expect(find.text('Yoksayıldı'), findsOneWidget);

      await bas(tester, anahtar('oneri-diger-b'));
      await bas(tester, find.text('Bir daha önerme'));
      expect(find.text('Bir daha önerilmesin mi?'), findsOneWidget);
      await bas(tester, find.text('Vazgeç'));
      expect(kararlar(), hasLength(1));

      await bas(tester, anahtar('oneri-diger-b'));
      await bas(tester, find.text('Bir daha önerme'));
      await bas(tester, find.widgetWithText(FilledButton, 'Bir daha önerme'));

      expect(kararlar().last, 'eylemReddet:b:true');
      expect(find.text('Yoksayıldı; bu tür bir daha önerilmeyecek'), findsOneWidget);
    });

    testWidgets('what "Düzelt" holds goes with "Kur"; untouched it sends no payload', (tester) async {
      api.eylemler = [
        ornekEylem(id: 'a', ozet: 'Dişçi', yuk: {'baslik': 'Dişçi', 'gun': '2030-01-01', 'saat': '10:00:00'}),
        ornekEylem(id: 'b', ozet: 'Ödev'),
      ];
      await goster(tester);

      await bas(tester, anahtar('oneri-duzelt-b'));
      await bas(tester, anahtar('oneri-kur-b'));
      expect(kararlar(), ['eylemUygula:b']);

      await bas(tester, anahtar('oneri-duzelt-a'));
      await tester.enterText(anahtar('duzelt-baslik-a'), 'Diş hekimi');
      await bas(tester, anahtar('oneri-kur-a'));

      final yuk = jsonDecode(kararlar().last.split(':yuk=').last) as Map<String, dynamic>;
      expect(yuk, {'baslik': 'Diş hekimi', 'gun': '2030-01-01', 'saat': '10:00:00'});
      expect(find.textContaining('Kuruldu: Diş hekimi (2030-01-01 10:00)'), findsOneWidget);
    });

    testWidgets('a refused "Kur" says why and keeps what was typed', (tester) async {
      await goster(tester);
      await bas(tester, anahtar('oneri-duzelt-a'));
      await tester.enterText(anahtar('duzelt-baslik-a'), 'Diş hekimi');
      api.eylemKararHatasi = 400;

      await bas(tester, anahtar('oneri-kur-a'));

      expect(find.textContaining('Sunucu reddetti'), findsOneWidget);
      expect(tester.widget<TextField>(anahtar('duzelt-baslik-a')).controller!.text, 'Diş hekimi');
      expect(await kuyruk(tester), isEmpty, reason: 'said on the spot, not kept');
    });

    testWidgets('one that could not be set up says why; "Yeniden dene" only where it is safe', (tester) async {
      api.eylemler = [
        ornekEylem(id: 'h', ozet: 'Spor', durum: EylemDurumu.hatali, hataMesaji: 'Takvim bağlı değil.', yenidenDenenir: true),
        ornekEylem(id: 'k', ozet: 'Kitap', durum: EylemDurumu.hatali, hataMesaji: 'Yarıda kaldı.'),
      ];
      await goster(tester);

      expect(find.text('ÖNERİLER (0)'), findsOneWidget, reason: 'they are not waiting');
      expect(find.textContaining('Kurulamadı: ', findRichText: true), findsNWidgets(2));
      expect(find.text('Takvim bağlı değil.'), findsOneWidget);
      expect(anahtar('kurulamadi-dene-k'), findsNothing);

      await bas(tester, anahtar('kurulamadi-yoksay-k'));
      await bas(tester, anahtar('kurulamadi-dene-h'));

      expect(kararlar(), ['eylemReddet:k:false', 'eylemUygula:h']);
    });
  });

  group('the bell', () {
    testWidgets('counts the unread and the waiting suggestions, and follows a decision', (tester) async {
      api.okunmamisBildirim = 2;
      api.eylemler = [ornekEylem(id: 'a'), ornekEylem(id: 'h', durum: EylemDurumu.hatali)];
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
      final sayi = BildirimSayisiViewModel(
        repo: ortam.bildirimMerkezi,
        esitleyici: ortam.esitleyici,
        eylemler: ortam.eylemler,
        onerileriSay: () => kullanici.izinVar('eylem.oku'),
      );
      addTearDown(sayi.dispose);
      await tester.runAsync(sayi.yukle);
      await tester.pumpWidget(testSarmalayici(
        ortam,
        kullanici,
        ChangeNotifierProvider<BildirimSayisiViewModel?>.value(
          value: sayi,
          child: MaterialApp(theme: AppTheme.light, home: const Scaffold(body: UstSagDugmeleri())),
        ),
      ));

      expect(find.byTooltip('Bildirimler, 2 okunmamış, 1 öneri'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      api.cevrimdisi = true;
      await tester.runAsync(() => ortam.eylemler.reddet('a'));
      await bekle(tester);

      expect(find.byTooltip('Bildirimler, 2 okunmamış'), findsOneWidget);
    });

    test('a user who may not see suggestions has only the notifications counted', () async {
      api.okunmamisBildirim = 2;
      api.eylemler = [ornekEylem(id: 'a')];
      final sayi = BildirimSayisiViewModel(
        repo: ortam.bildirimMerkezi,
        esitleyici: ortam.esitleyici,
        eylemler: ortam.eylemler,
        onerileriSay: () => false,
      );
      addTearDown(sayi.dispose);

      await sayi.yukle();

      expect((sayi.okunmamis, sayi.oneri, sayi.toplam), (2, 0, 2));
    });
  });

  group('fits', () {
    void doldur() {
      api.eylemler = [
        ornekEylem(
          id: 'a',
          ozet: 'Dişçi randevusu için yarın sabah onda hatırlatıcı',
          kaynak: 'gmail',
          guven: 0.4,
          gerekce: 'Randevu onayı.\nhttps://mail.google.com/mail/u/0/#inbox/18f0abc',
        ),
        ornekEylem(id: 'h', ozet: 'Eczaneye uğra', durum: EylemDurumu.hatali, hataMesaji: 'Gün geçmişte.', yenidenDenenir: true),
        ornekEylem(id: 'u', ozet: 'Kütüphaneye kitabı geri götür', durum: EylemDurumu.uygulandi),
      ];
      api.bildirimler = [BildirimOgesi(id: 'n', baslik: 'Ödev teslimi cumaya kuruldu', metin: 'asistan', zaman: sabitAn)];
    }

    for (final ad in ['light', 'dark']) {
      // Built inside the test: the theme asks for its fonts.
      ThemeData temasi() => ad == 'dark' ? AppTheme.dark : AppTheme.light;

      testWidgets('a small screen with large text, $ad: nothing overflows', (tester) async {
        doldur();
        await goster(tester, boyut: const Size(320, 568), yaziOlcegi: 2, tema: temasi());
        await ekranGoruntusu(tester, 'oneriler-kucuk-$ad-1');
        await bas(tester, anahtar('oneri-duzelt-a'));
        await ekranGoruntusu(tester, 'oneriler-kucuk-$ad-2');
        await tester.scrollUntilVisible(find.text('Son kurulanlar (1)'), 200, scrollable: find.byType(Scrollable).first);
        await bas(tester, find.text('Son kurulanlar (1)'));
        await ekranGoruntusu(tester, 'oneriler-kucuk-$ad-3');

        // An overflow anywhere would have failed the test.
        expect(tester.takeException(), isNull);
      });

      testWidgets('every touch target is at least 48, $ad', (tester) async {
        final tutamac = tester.ensureSemantics();
        doldur();
        await goster(tester, boyut: const Size(390, 1300), tema: temasi());
        await ekranGoruntusu(tester, 'oneriler-$ad-kapali');
        await bas(tester, anahtar('oneri-duzelt-a'));
        await bas(tester, find.text('Son kurulanlar (1)'));
        await ekranGoruntusu(tester, 'oneriler-$ad-acik');
        await bas(tester, anahtar('oneri-kur-a'));
        await ekranGoruntusu(tester, 'oneriler-$ad-kuruldu');
        expect(iletideGeriAl(), findsOneWidget);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        tutamac.dispose();
      });
    }
  });
}
