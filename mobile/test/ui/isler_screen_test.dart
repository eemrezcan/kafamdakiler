import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/isler.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/isler/isler_screen.dart';
import 'package:kafamdakiler/ui/isler/isler_view_model.dart';
import 'package:kafamdakiler/utils/aliskanlik_gunu.dart';

import '../test_destek.dart';

/// The İşler tab (K-0046, layout A): the projects and their tasks, "Bugüne al", "Görev ekle", hiding and the states of the list.
void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() {
    ortam = TestOrtami();
    ortam.api.islerYaniti = ornekIsler();
  });
  tearDown(() async => ortam.kapat());

  Future<void> bekle(WidgetTester tester, [int ms = 150]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump();
    await tester.pump();
    // Sheets, dialogs and messages slide in.
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<IslerViewModel> goster(
    WidgetTester tester, {
    String rol = 'Sahip',
    bool bugunAlabilir = true,
    bool ekleyebilir = true,
    bool cevrimdisi = false,
  }) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam, rol: rol)))!;
    ortam.sahip = kullanici.sahip;
    // Only after the sign-in: the role is read from the server here.
    if (cevrimdisi) ortam.api.cevrimdisi = true;
    final vm = IslerViewModel(repo: ortam.isler, esitleyici: ortam.esitleyici, sahip: () => kullanici.sahip);
    addTearDown(vm.dispose);
    await tester.pumpWidget(testSarmalayici(
      ortam,
      kullanici,
      MaterialApp(home: IslerScreen(viewModel: vm, bugunAlabilir: bugunAlabilir, ekleyebilir: ekleyebilir, sahip: kullanici.sahip)),
    ));
    await tester.runAsync(vm.yukle);
    await bekle(tester);
    return vm;
  }

  Future<List<BekleyenIslemlerData>> kuyruk(WidgetTester tester) async =>
      (await tester.runAsync(() => ortam.db.select(ortam.db.bekleyenIslemler).get()))!;

  Finder anahtar(String k) => find.byKey(ValueKey(k));

  Future<void> bas(WidgetTester tester, String k) async {
    await tester.ensureVisible(anahtar(k));
    await tester.pump();
    await tester.tap(anahtar(k));
    await bekle(tester);
  }

  group('the list', () {
    testWidgets('projects come in the order of the server, closed, with what is late and open, Diğer last', (tester) async {
      await goster(tester);

      final yerler = [for (final k in ['kitap-kulubu', 'staj-hazirligi', '_diger']) tester.getTopLeft(anahtar('proje-$k')).dy];
      expect(yerler, orderedEquals([...yerler]..sort()));
      expect(find.textContaining('1 gecikti · 3 açık', findRichText: true), findsOneWidget);
      expect(find.textContaining('1 açık', findRichText: true), findsNWidgets(2));
      expect(find.text('Buluşma takvimi sayfası'), findsNothing);
    });

    testWidgets('a tap opens the tasks, the waiting and done ones stay closed; a tap on a task says what comes next and what it waits for', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');

      expect(find.text('Buluşma takvimi sayfası'), findsOneWidget);
      expect(find.text('2 gün gecikti'), findsOneWidget);
      expect(find.text('Mobil görünüm düzeltmeleri'), findsNothing);
      expect(find.text('Okuma listesi sayfası'), findsNothing);

      await bas(tester, 'gorev-uye-girisi');
      expect(find.text('Sonraki adım'), findsOneWidget);
      expect(find.text('Parola sıfırlama e-postası'), findsOneWidget);

      await bas(tester, 'bolum-kitap-kulubu/bekleyen');
      await bas(tester, 'gorev-mobil-gorunum');
      expect(find.text('Takvim sayfası bitince'), findsOneWidget);
      expect(find.text('Önce bitmesi gereken'), findsOneWidget);

      await bas(tester, 'bolum-kitap-kulubu/yapilan');
      expect(find.text('Okuma listesi sayfası'), findsOneWidget);
      expect(anahtar('bugune-al-okuma-listesi'), findsNothing);
    });

    testWidgets('what is open stays open when the app is opened again', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');
      await bas(tester, 'bolum-kitap-kulubu/bekleyen');

      await tester.pumpWidget(const SizedBox());
      await goster(tester);

      expect(find.text('Buluşma takvimi sayfası'), findsOneWidget);
      expect(find.text('Mobil görünüm düzeltmeleri'), findsOneWidget);
      expect(find.text('Özgeçmiş taslağı'), findsNothing);
    });

    testWidgets('pulling down reads the list again', (tester) async {
      await goster(tester);
      final once = ortam.api.cagrilar.where((c) => c == 'isler').length;

      await tester.fling(anahtar('proje-baslik-kitap-kulubu'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      await bekle(tester);

      expect(ortam.api.cagrilar.where((c) => c == 'isler').length, greaterThan(once));
    });

    testWidgets('the app comes back: the list is read again without pulling', (tester) async {
      await goster(tester);
      ortam.api.islerYaniti = Isler(tarih: sabitBugun, projeler: const [IslerProje(kimlik: 'yeni', ad: 'Yeni Proje')]);

      await tester.runAsync(ortam.isler.esitle);
      await bekle(tester);

      expect(find.text('Yeni Proje'), findsOneWidget);
    });

    testWidgets('no project and no task: it says so', (tester) async {
      ortam.api.islerYaniti = Isler(tarih: sabitBugun);
      await goster(tester);

      expect(anahtar('isler-bos'), findsOneWidget);
    });
  });

  group('"Bugüne al" (K-0046/m05)', () {
    testWidgets('the three states: take, take off, and only its day put it there', (tester) async {
      final tutamac = tester.ensureSemantics();
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');
      await bas(tester, 'proje-baslik-staj-hazirligi');

      expect(anahtar('bugune-al-uye-girisi'), findsOneWidget);
      expect(anahtar('bugunde-ozgecmis'), findsOneWidget);
      expect(anahtar('bugune-al-bulusma-takvimi'), findsNothing);
      expect(anahtar('bugunde-bulusma-takvimi'), findsNothing);
      expect(find.bySemanticsLabel('Vakti geldiği için Bugün\'de'), findsOneWidget);
      tutamac.dispose();
    });

    testWidgets('pressed: the row says it at once, also offline; pressed again: it comes off', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');
      ortam.api.cevrimdisi = true;

      await bas(tester, 'bugune-al-uye-girisi');
      expect(anahtar('bugunde-uye-girisi'), findsOneWidget);
      expect(find.text('Bugüne alındı'), findsOneWidget);
      expect((await kuyruk(tester)).single.tur, BekleyenTur.gunBugunCek);

      await bas(tester, 'bugunde-uye-girisi');
      expect(anahtar('bugune-al-uye-girisi'), findsOneWidget);
      expect((await kuyruk(tester)).map((b) => b.tur), [BekleyenTur.gunBugunCek, BekleyenTur.gunBugundenCikar]);
    });
  });

  group('"Görev ekle"', () {
    testWidgets('at the end of a project: a title, queued offline and shown as waiting; none under "Diğer"', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-_diger');
      expect(anahtar('gorev-ekle-_diger'), findsNothing);
      expect(anahtar('gizle-_diger'), findsNothing);

      await bas(tester, 'proje-baslik-staj-hazirligi');
      ortam.api.cevrimdisi = true;
      await bas(tester, 'gorev-ekle-staj-hazirligi');
      expect(tester.widget<FilledButton>(anahtar('gorev-kaydet')).onPressed, isNull);
      await tester.enterText(anahtar('gorev-baslik'), 'Deneme mülakatı ayarla');
      await tester.pump();
      await tester.tap(anahtar('gorev-kaydet'));
      await tester.tap(anahtar('gorev-kaydet'), warnIfMissed: false);
      await bekle(tester);

      final satir = (await kuyruk(tester)).single;
      expect(satir.tur, BekleyenTur.beyinGorevEkle);
      expect(jsonDecode(satir.govde), {
        'istek': {'baslik': 'Deneme mülakatı ayarla', 'proje': 'staj-hazirligi'},
      });
      expect(find.text('Deneme mülakatı ayarla'), findsOneWidget);
      expect(find.text('gönderilecek'), findsOneWidget);
    });

    testWidgets('a new task takes its next step, a high priority and a place on today', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-staj-hazirligi');
      ortam.api.cevrimdisi = true;
      await bas(tester, 'gorev-ekle-staj-hazirligi');
      await tester.enterText(anahtar('gorev-baslik'), 'Mülakat');
      expect(anahtar('gorev-adim'), findsNothing);
      for (final ad in ['gorev-bugun', 'gorev-yuksek', 'gorev-ayrinti']) {
        await tester.ensureVisible(anahtar(ad));
        await tester.tap(anahtar(ad));
        await tester.pump();
      }
      expect(tester.widget<TextField>(anahtar('gorev-adim')).focusNode!.hasFocus, isTrue, reason: 'typing goes on in the field just opened');
      await tester.enterText(anahtar('gorev-adim'), 'Tarih sor');
      await tester.ensureVisible(anahtar('gorev-kaydet'));
      await tester.tap(anahtar('gorev-kaydet'));
      await bekle(tester);

      expect((jsonDecode((await kuyruk(tester)).single.govde) as Map)['istek'], {
        'baslik': 'Mülakat',
        'proje': 'staj-hazirligi',
        'sonrakiAdim': 'Tarih sor',
        'oncelik': 'yuksek',
        'bugunAl': tarihMetni(ortam.gun.bugun),
      });
      expect(find.text("yüksek öncelik · gönderilecek, Bugün'e de alınacak"), findsOneWidget);
    });
  });

  group('the Asistan', () {
    testWidgets('sees no button it has no permission for, and no hiding', (tester) async {
      await goster(tester, rol: 'Asistan', bugunAlabilir: false, ekleyebilir: false);
      await bas(tester, 'proje-baslik-kitap-kulubu');
      await bas(tester, 'proje-baslik-staj-hazirligi');

      expect(find.text('Bugüne al'), findsNothing);
      expect(anahtar('bugunde-ozgecmis'), findsNothing);
      expect(find.text('Bugünde'), findsNWidgets(2), reason: 'what is on today is still said');
      expect(find.text('Görev ekle'), findsNothing);
      expect(find.text('Bu projeyi gizle'), findsNothing);
      expect(ortam.api.cagrilar, isNot(contains('gizlenenler')));
    });
  });

  group('hiding (K-0046/m04)', () {
    testWidgets('asks first and says what goes; "Vazgeç" hides nothing', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');

      await bas(tester, 'gizle-kitap-kulubu');
      expect(find.text('Kitap Kulübü Sitesi gizlensin mi?'), findsOneWidget);
      expect(find.textContaining('hiçbir ekranda ve bildirimde görünmez'), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await bekle(tester);

      expect(ortam.api.gizliProjeler, isEmpty);
      expect(anahtar('proje-kitap-kulubu'), findsOneWidget);
    });

    testWidgets('confirmed: the project goes under Gizlenenler and comes back from there', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');
      await bas(tester, 'gizle-kitap-kulubu');
      await bas(tester, 'gizle-onay');

      expect(anahtar('proje-kitap-kulubu'), findsNothing);
      expect(find.text('Proje gizlendi'), findsOneWidget);
      expect(find.text('Gizlenenler · 1 proje'), findsOneWidget);

      await bas(tester, 'isler-gizlenenler');
      await bas(tester, 'geri-ac-kitap-kulubu');

      expect(anahtar('proje-kitap-kulubu'), findsOneWidget);
      expect(anahtar('isler-gizlenenler'), findsNothing);
    });

    testWidgets('two quick presses on "Gizle" hide once and leave the screen', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');
      await bas(tester, 'gizle-kitap-kulubu');

      await tester.tap(anahtar('gizle-onay'));
      await tester.tap(anahtar('gizle-onay'), warnIfMissed: false);
      await bekle(tester);

      expect(ortam.api.cagrilar.where((c) => c == 'projeGizle:kitap-kulubu'), hasLength(1));
      expect(find.byType(IslerScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('offline it says its own sentence and hides nothing', (tester) async {
      await goster(tester);
      await bas(tester, 'proje-baslik-kitap-kulubu');
      ortam.api.cevrimdisi = true;

      await bas(tester, 'gizle-kitap-kulubu');
      await bas(tester, 'gizle-onay');

      expect(find.text('Çevrimdışısın; projeyi gizlemek için internet gerekiyor.'), findsOneWidget);
      expect(anahtar('proje-kitap-kulubu'), findsOneWidget);
    });
  });

  group('states', () {
    for (final (kod, baslik) in [
      (403, 'İşleri görme iznin yok.'),
      (503, 'İkinci beyin bu bilgisayara bağlı değil.'),
      (502, 'Projeler şu an okunamadı.'),
      (504, 'Projeler şu an okunamadı.'),
    ]) {
      testWidgets('$kod on the first load: its own words and a retry that loads', (tester) async {
        ortam.api.islerHatasi = kod;
        await goster(tester);
        expect(find.text(baslik), findsOneWidget);

        ortam.api.islerHatasi = null;
        await tester.tap(find.text('Tekrar dene'));
        await bekle(tester);
        expect(anahtar('proje-kitap-kulubu'), findsOneWidget);
      });
    }

    testWidgets('offline with nothing kept: says to check the connection', (tester) async {
      ortam.api.cevrimdisi = true;
      await goster(tester);

      expect(find.text('İşler alınamadı.'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
    });

    testWidgets('offline with a copy: the copy shows and says so', (tester) async {
      await goster(tester);
      await tester.pumpWidget(const SizedBox());
      await goster(tester, cevrimdisi: true);

      expect(find.text('Çevrimdışısın; son okunan işler gösteriliyor.'), findsOneWidget);
      expect(find.text('Gizlenenleri görmek için internet gerekiyor.'), findsOneWidget);
      expect(anahtar('proje-kitap-kulubu'), findsOneWidget);
    });
  });
}
