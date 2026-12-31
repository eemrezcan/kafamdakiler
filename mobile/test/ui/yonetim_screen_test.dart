import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/eylem.dart';
import 'package:kafamdakiler/data/models/yonetim.dart';
import 'package:kafamdakiler/ui/yonetim/izin_gruplari.dart';
import 'package:kafamdakiler/ui/yonetim/yonetim_screen.dart';
import 'package:kafamdakiler/ui/yonetim/yonetim_view_model.dart';

import '../test_destek.dart';

/// Every permission the server lists; only [acik] are open.
List<Izin> tumIzinler({Set<String> acik = const {}}) => [
      for (final k in izinGruplari.expand((g) => g.tumu)) Izin(izin: k, aciklama: '$k açıklaması', acik: acik.contains(k)),
    ];

void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));

  setUp(() {
    ortam = TestOrtami();
    // "takvim.oku" without "brifing.oku": the "Takvim ve brifing" group is half open ("Özel").
    ortam.api.izinler = tumIzinler(acik: {'yakalama.oku', 'takvim.oku'});
    ortam.api.eylemKipleri = const [
      EylemKipDurumu(tur: 'hatirlatici-kur', turAdi: 'Hatırlatıcı kur', kip: EylemKipi.sor),
      EylemKipDurumu(tur: 'plan-ekle', turAdi: 'Plana ekle', kip: EylemKipi.sor),
      EylemKipDurumu(tur: 'takvim-ekle', turAdi: 'Takvime ekle', kip: EylemKipi.yasak),
    ];
  });
  tearDown(() async => ortam.kapat());

  Future<void> gelismisAc(WidgetTester tester) async {
    await tester.tap(find.text('Gelişmiş'));
    await tester.pumpAndSettle();
  }

  Set<String> acikOlanlar() => {for (final i in ortam.api.izinler) if (i.acik) i.izin};

  Future<YonetimViewModel> goster(WidgetTester tester) async {
    // Tall enough that the list builds every row: a ListView only builds what is on screen.
    tester.view.physicalSize = const Size(375, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = YonetimViewModel(api: ortam.api);
    await tester.runAsync(vm.yukle);
    await tester.pumpWidget(MaterialApp(home: YonetimScreen(viewModel: vm)));
    await tester.pump();
    return vm;
  }

  testWidgets('shows the group cards and the suggestion kinds; the raw keys wait in "Gelişmiş"', (tester) async {
    await goster(tester);

    for (final grup in izinGruplari) {
      expect(find.byKey(ValueKey('grup-${grup.id}')), findsOneWidget);
    }
    expect(find.text('Asistan Claude\'u çağırabilsin'), findsNothing);
    // One kind of suggestion, two choices: it is offered or it is not.
    expect(find.text('Öneriler'), findsOneWidget);
    expect(find.byKey(const ValueKey('kip-plan-ekle')), findsOneWidget);
    expect(find.text('Öner'), findsNWidgets(3));
    expect(find.text('Önerme'), findsNWidgets(3));
    expect(find.text('Kendin yap'), findsNothing);
    // Collapsed: the keys are not built.
    expect(find.text('beyin.oku'), findsNothing);
    // Words an ordinary person does not need.
    expect(find.textContaining('403'), findsNothing);
    expect(find.textContaining('refresh token'), findsNothing);

    await gelismisAc(tester);

    expect(find.text('beyin.oku'), findsOneWidget);
    expect(find.text('yakalama.oku'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('izin-beyin.oku'))).value, isFalse);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('izin-yakalama.oku'))).value, isTrue);
  });

  testWidgets('"Önerme" turns a kind off and "Öner" turns it back on', (tester) async {
    await goster(tester);
    Finder dugme(String ad) => find.descendant(of: find.byKey(const ValueKey('kip-plan-ekle')), matching: find.text(ad));

    await tester.tap(dugme('Önerme'));
    await tester.pumpAndSettle();
    expect(ortam.api.cagrilar, contains('eylemKipiAyarla:plan-ekle:yasak'));
    expect(find.descendant(of: find.byKey(const ValueKey('kip-plan-ekle')), matching: find.text('Bu türde öneri hiç kaydedilmez.')), findsOneWidget);

    await tester.tap(dugme('Öner'));
    await tester.pumpAndSettle();
    expect(ortam.api.cagrilar, contains('eylemKipiAyarla:plan-ekle:sor'));
  });

  test('a mode this version does not know reads as "Öner" instead of crashing', () {
    final kayit = EylemKipDurumu.fromJson({'tur': 'x', 'turAdi': 'X', 'kip': 'kendinYap', 'ardArdaRed': 0});
    expect(kayit.kip, EylemKipi.sor);
  });

  testWidgets('shows the brain; there is no send queue any more', (tester) async {
    await goster(tester);

    expect(find.text('Beyin bağlı'), findsOneWidget);
    expect(find.text('Gönderim kuyruğu'), findsNothing);
    expect(find.text('Yeniden gönder'), findsNothing);
  });

  testWidgets('flipping a switch asks the server and keeps the new state', (tester) async {
    await goster(tester);
    await gelismisAc(tester);

    await tester.tap(find.byKey(const ValueKey('izin-beyin.oku')));
    await tester.pump();
    await tester.pump();

    expect(ortam.api.cagrilar, contains('izinAyarla:beyin.oku:true'));
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('izin-beyin.oku'))).value, isTrue);
  });

  testWidgets('a permission that could not be changed says so and stays as it was', (tester) async {
    await goster(tester);
    await gelismisAc(tester);
    ortam.api.sunucuHatasi = 500;

    await tester.tap(find.byKey(const ValueKey('izin-beyin.oku')));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Sunucu hata verdi'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('izin-beyin.oku'))).value, isFalse);
  });

  testWidgets('403 shows the reason and a retry button instead of the lists', (tester) async {
    ortam.api.sunucuHatasi = 403;
    tester.view.physicalSize = const Size(375, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = YonetimViewModel(api: ortam.api);
    await tester.runAsync(vm.yukle);
    await tester.pumpWidget(MaterialApp(home: YonetimScreen(viewModel: vm)));
    await tester.pump();

    expect(find.text('Bu işlem için yetkin yok.'), findsOneWidget);
    expect(find.text('Tekrar dene'), findsOneWidget);
  });

  group('permission cards', () {
    Finder dugme(String grup, String ad) =>
        find.descendant(of: find.byKey(ValueKey('grup-$grup')), matching: find.text(ad));

    Set<IzinSeviyesi> secili(WidgetTester tester, String grup) => tester
        .widget<SegmentedButton<IzinSeviyesi>>(find.descendant(of: find.byKey(ValueKey('grup-$grup')), matching: find.byType(SegmentedButton<IzinSeviyesi>)))
        .selected;

    List<String> izinCagrilari() => ortam.api.cagrilar.where((c) => c.startsWith('izinAyarla:')).toList();

    testWidgets('each card shows the level its permissions amount to', (tester) async {
      ortam.api.izinler = tumIzinler(acik: {'aliskanlik.oku', 'hatirlatici.oku', 'hatirlatici.yaz', 'takvim.oku'});
      await goster(tester);

      expect(secili(tester, 'aliskanlik'), {IzinSeviyesi.okur});
      expect(secili(tester, 'hatirlatici'), {IzinSeviyesi.okurYazar});
      expect(secili(tester, 'beyin'), {IzinSeviyesi.kapali});
      // Only one of the two reading permissions of the group is open: set by hand.
      expect(secili(tester, 'takvim'), isEmpty);
      expect(find.descendant(of: find.byKey(const ValueKey('grup-takvim')), matching: find.text('Özel')), findsOneWidget);
      expect(find.text('Özel'), findsOneWidget);
    });

    testWidgets('"Yazar" opens every permission of the card, one call each', (tester) async {
      await goster(tester);

      await tester.tap(dugme('takvim', 'Yazar'));
      await tester.pump();
      await tester.pump();

      // takvim.oku was open already: only the other two are sent.
      expect(izinCagrilari(), unorderedEquals(['izinAyarla:brifing.oku:true', 'izinAyarla:takvim.yaz:true']));
      expect(secili(tester, 'takvim'), {IzinSeviyesi.okurYazar});
      expect(acikOlanlar(), {'yakalama.oku', 'takvim.oku', 'brifing.oku', 'takvim.yaz'});
    });

    testWidgets('"Okur" closes only the writing permissions', (tester) async {
      ortam.api.izinler = tumIzinler(acik: {'beyin.oku', 'plan.yaz', 'gorev.yaz'});
      await goster(tester);

      await tester.tap(dugme('beyin', 'Okur'));
      await tester.pump();
      await tester.pump();

      expect(izinCagrilari(), ['izinAyarla:gorev.yaz:false', 'izinAyarla:plan.yaz:false']);
      expect(secili(tester, 'beyin'), {IzinSeviyesi.okur});
    });

    testWidgets('"Kapalı" closes the writing permissions first, then the reading ones', (tester) async {
      ortam.api.izinler = tumIzinler(acik: {'takvim.oku', 'brifing.oku', 'takvim.yaz', 'beyin.oku'});
      await goster(tester);

      await tester.tap(dugme('takvim', 'Kapalı'));
      await tester.pump();
      await tester.pump();

      expect(izinCagrilari(), ['izinAyarla:takvim.yaz:false', 'izinAyarla:brifing.oku:false', 'izinAyarla:takvim.oku:false']);
      expect(acikOlanlar(), {'beyin.oku'}, reason: 'other cards are not touched');
    });

    testWidgets('a level the card already has sends nothing', (tester) async {
      await goster(tester);

      await tester.tap(dugme('beyin', 'Kapalı'));
      await tester.pump();

      expect(izinCagrilari(), isEmpty);
    });

    testWidgets('a failure says so and the card shows what the server really holds', (tester) async {
      await goster(tester);
      ortam.api.sunucuHatasi = 500;

      await tester.tap(dugme('beyin', 'Yazar'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Sunucu hata verdi'), findsOneWidget);
      expect(izinCagrilari(), hasLength(1), reason: 'the rest are not sent after the first failure');
      expect(secili(tester, 'beyin'), {IzinSeviyesi.kapali});
    });
  });

  group('Google Takvim', () {
    testWidgets('not connected: one line that points to the web', (tester) async {
      await goster(tester);

      expect(find.text('Google Takvim bağlı değil'), findsOneWidget);
      expect(find.textContaining('web\'deki Yönetim sayfasını aç'), findsOneWidget);
      expect(find.text('Şimdi eşitle'), findsNothing);
    });

    testWidgets('not set up on the server: says so, no button', (tester) async {
      ortam.api.googleDurum = const GoogleDurum(durum: GoogleDurumu.kapali);
      await goster(tester);

      expect(find.text('Google Takvim ayarlanmamış'), findsOneWidget);
      expect(find.text('Şimdi eşitle'), findsNothing);
    });

    testWidgets('a link that must be made again points to the web too', (tester) async {
      ortam.api.googleDurum = const GoogleDurum(durum: GoogleDurumu.yenidenBaglan);
      await goster(tester);

      expect(find.text('Google Takvim yeniden bağlanmalı'), findsOneWidget);
      expect(find.textContaining('web\'deki Yönetim sayfasını aç'), findsOneWidget);
    });

    testWidgets('connected: shows the last sync and "Şimdi eşitle" syncs and refreshes the time', (tester) async {
      ortam.api.googleDurum = const GoogleDurum(durum: GoogleDurumu.bagli);
      await goster(tester);
      expect(find.textContaining('Henüz eşitlenmedi'), findsOneWidget);
      expect(find.textContaining('5 dakikada bir kendiliğinden'), findsOneWidget);
      await tester.tap(find.text('Şimdi eşitle'));
      await tester.pump();
      await tester.pump();

      expect(ortam.api.cagrilar, contains('googleEsitle'));
      expect(find.text('Takvim eşitlendi: 2 yeni, 1 silinen.'), findsOneWidget);
      expect(find.textContaining('Son eşitleme: 8 Kasım'), findsOneWidget);
    });

    testWidgets('a sync Google refuses says to connect again on the web', (tester) async {
      ortam.api.googleDurum = const GoogleDurum(durum: GoogleDurumu.bagli);
      await goster(tester);
      ortam.api.esitleHatasi = 409;

      await tester.tap(find.text('Şimdi eşitle'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('yeniden bağlamayı dene'), findsOneWidget);
    });

    testWidgets('if the status cannot be read the rest of the screen still shows', (tester) async {
      ortam.api.googleDurumuHatali = true;
      await goster(tester);

      expect(find.text('Google Takvim durumu okunamadı'), findsOneWidget);
      expect(find.byKey(const ValueKey('grup-beyin')), findsOneWidget);
      expect(find.text('Beyin bağlı'), findsOneWidget);
    });
  });

  group('Gmail', () {
    testWidgets('shows the last scan and the numbers, only those', (tester) async {
      ortam.api.gmail = GmailTarama.fromJson({
        'aralikDakika': 60,
        'secenekler': [15, 30, 60, 180, 0],
        'sonTarama': '2026-11-08T12:40:00Z',
        'sonSayilar': {'gelen': 9, 'elenen': 4, 'secmeyeGiden': 5, 'onemli': 2, 'cikarmayaGiden': 2},
        'okunanMail': 70,
        'eksikler': <String>[],
      });
      await goster(tester);

      expect(find.textContaining('8 Kasım'), findsOneWidget);
      for (final metin in ['Toplam okunan mail', '70', 'Son turda gelen', '9', 'Önemli bulunan', '2']) {
        expect(find.text(metin), findsOneWidget);
      }
      expect(find.text('4'), findsNothing, reason: 'the filtered count is not shown');
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('gmail-aralik-60'))).selected, isTrue);
      expect(find.text('3 sa'), findsOneWidget);
      expect(find.text('Kapalı'), findsWidgets);
      expect(tester.getSize(find.byKey(const ValueKey('gmail-aralik-15'))).height, greaterThanOrEqualTo(48));
    });

    testWidgets('choosing an interval and "Şimdi tara" ask the server; a running round offers no second start', (tester) async {
      await goster(tester);
      expect(find.text('Sunucu açıldığından beri taranmadı'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('gmail-aralik-0')));
      await tester.pumpAndSettle();
      expect(ortam.api.cagrilar, contains('gmailAraligiAyarla:0'));
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('gmail-aralik-0'))).selected, isTrue);

      await tester.tap(find.byKey(const ValueKey('gmail-tara')));
      await tester.pumpAndSettle();
      expect(ortam.api.cagrilar.where((c) => c == 'gmailTara'), hasLength(1));
      expect(find.text('Tarama sürüyor.'), findsOneWidget);
      expect(find.byKey(const ValueKey('gmail-tara')), findsNothing);
      expect(find.text('Durumu yenile'), findsOneWidget);
    });

    testWidgets('what is missing is said instead of the button', (tester) async {
      ortam.api.gmail = const GmailTarama(aralikDakika: 15, eksikler: ['Claude bağlı değil.'], yenidenBaglanmali: true);
      await goster(tester);

      expect(find.text('Tarama için eksik olan: Claude bağlı değil.'), findsOneWidget);
      expect(find.textContaining('Gmail için yeniden bağla'), findsOneWidget);
      expect(find.byKey(const ValueKey('gmail-tara')), findsNothing);
    });

    testWidgets('a refused "Şimdi tara" shows the server\'s sentence', (tester) async {
      await goster(tester);
      ortam.api.gmailEksik = 'Google hesabı bağlı değil.';

      await tester.tap(find.byKey(const ValueKey('gmail-tara')));
      await tester.pumpAndSettle();

      expect(find.text('Google hesabı bağlı değil.'), findsOneWidget);
    });
  });

  group('the Asistan\'s password', () {
    Future<void> diyalogAc(WidgetTester tester) async {
      await goster(tester);
      await tester.tap(find.text('Asistan\'ın şifresini yenile'));
      await tester.pumpAndSettle();
    }

    Future<void> doldur(WidgetTester tester, {String yeni = 'Yeni-Parola-2!', String? tekrar}) async {
      final alanlar = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
      await tester.enterText(alanlar.at(0), yeni);
      await tester.enterText(alanlar.at(1), tekrar ?? yeni);
    }

    Future<void> yenile(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Yenile'));
      await tester.pump();
      await tester.pump();
    }

    bool cagriVar() => ortam.api.cagrilar.any((c) => c.startsWith('asistaninSifresiniYenile'));

    testWidgets('the form stops a password that breaks the rules or does not match, before any request', (tester) async {
      await diyalogAc(tester);

      await doldur(tester, yeni: 'kisa');
      await yenile(tester);
      expect(find.text('Şifre en az 6 karakter olmalı.'), findsOneWidget);

      await doldur(tester, tekrar: 'Baska-Parola-3!');
      await yenile(tester);
      expect(find.text('Şifreler aynı değil.'), findsOneWidget);

      expect(cagriVar(), isFalse);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a good password goes to the server, the dialog closes and the message says the sessions are closed', (tester) async {
      await diyalogAc(tester);

      await doldur(tester);
      await yenile(tester);
      await tester.pumpAndSettle();

      expect(ortam.api.cagrilar, contains('asistaninSifresiniYenile:Yeni-Parola-2!'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Asistan\'ın şifresi değişti, oturumları kapatıldı.'), findsOneWidget);
    });

    testWidgets('a password the server refuses shows its message and the dialog stays open', (tester) async {
      await diyalogAc(tester);
      ortam.api.sifreHatasi = 400;

      await doldur(tester);
      await yenile(tester);

      expect(find.text('Mevcut şifre yanlış.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('without a connection nothing is sent and the dialog says so', (tester) async {
      await diyalogAc(tester);
      ortam.api.cevrimdisi = true;

      await doldur(tester);
      await yenile(tester);

      expect(find.textContaining('Çevrimdışısın'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });
}
