import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/beyin.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/gun/gun_view_model.dart';
import 'package:kafamdakiler/ui/gun/yapilacak_formu.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';

import '../test_destek.dart';

/// The "yapılacak" form (K-0040): a title, an hour, the estimate (buttons or by hand), a priority, a task to tie it to, the
/// reminder; the same rules on the phone as on the API (M05); and the form's other use, changing a to-do.
void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Future<void> bekle(WidgetTester tester, [int ms = 120]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump();
    await tester.pump();
  }

  /// A page with one button that opens the form (new, or changing [duzenle]).
  Future<GunViewModel> goster(WidgetTester tester, {Yapilacak? duzenle}) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
    final vm = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      testSarmalayici(
        ortam,
        kullanici,
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const ValueKey('ac'),
                  onPressed: () => yapilacakFormuAc(context, viewModel: vm, tarih: sabitBugun, bugun: sabitBugun, duzenle: duzenle),
                  child: const Text('aç'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('ac')));
    await tester.pumpAndSettle();
    return vm;
  }

  Future<void> dokun(WidgetTester tester, String anahtar) async {
    await tester.ensureVisible(find.byKey(ValueKey(anahtar)));
    await tester.tap(find.byKey(ValueKey(anahtar)));
    await tester.pump();
  }

  Future<List<BekleyenIslemlerData>> kuyruk(WidgetTester tester) async =>
      (await tester.runAsync(() => ortam.db.select(ortam.db.bekleyenIslemler).get()))!;

  group('validation (the same rules as the API)', () {
    test('the title: required, at most 200 characters', () {
      expect(yapilacakBasligiHatasi(''), isNotNull);
      expect(yapilacakBasligiHatasi('   '), isNotNull);
      expect(yapilacakBasligiHatasi('a' * 200), isNull);
      expect(yapilacakBasligiHatasi('a' * 201), 'En çok 200 karakter.');
    });

    test('the estimate: empty is fine; a whole number from 1 to 720', () {
      expect(tahminHatasi(''), isNull);
      expect(tahminHatasi('1'), isNull);
      expect(tahminHatasi('720'), isNull);
      expect(tahminHatasi('0'), isNotNull);
      expect(tahminHatasi('721'), isNotNull);
      expect(tahminHatasi('-5'), isNotNull);
      expect(tahminHatasi('1,5'), isNotNull);
      expect(tahminHatasi('abc'), isNotNull);
    });

    testWidgets('a bad title or estimate is said in the form and nothing is queued', (tester) async {
      await goster(tester);

      await dokun(tester, 'yeni-ekle');
      expect(find.text('Bir şey yaz.'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('yeni-baslik')), 'İş');
      await tester.enterText(find.byKey(const ValueKey('yeni-tahmin')), '900');
      await dokun(tester, 'yeni-ekle');
      expect(find.textContaining('1 ile 720 dakika'), findsOneWidget);
      expect(find.byKey(const ValueKey('yeni-baslik')), findsOneWidget, reason: 'the sheet stays open');
      expect(await kuyruk(tester), isEmpty);
    });
  });

  group('the estimate', () {
    testWidgets('a button fills the field and shows chosen; typing by hand lets go of the button; the number goes in the write', (tester) async {
      await goster(tester);

      await dokun(tester, 'tahmin-30');
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('tahmin-30'))).selected, isTrue);
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('yeni-tahmin'))).controller!.text, '30');

      await tester.enterText(find.byKey(const ValueKey('yeni-tahmin')), '45');
      await tester.pump();
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('tahmin-30'))).selected, isFalse);

      await tester.enterText(find.byKey(const ValueKey('yeni-baslik')), 'Rapor');
      await dokun(tester, 'yeni-ekle');
      await tester.pumpAndSettle();
      await bekle(tester);

      expect((await kuyruk(tester)).single.govde, contains('"tahminDk":45'));
    });
  });

  group('the priority', () {
    testWidgets('normal to start; the choice goes in the write', (tester) async {
      await goster(tester);

      expect(tester.widget<SegmentedButton<String>>(find.byKey(const ValueKey('yeni-oncelik'))).selected, {'normal'});
      await tester.tap(find.text('Yüksek'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('yeni-baslik')), 'Acil iş');
      await dokun(tester, 'yeni-ekle');
      await tester.pumpAndSettle();
      await bekle(tester);

      expect((await kuyruk(tester)).single.govde, contains('"oncelik":"yuksek"'));
    });
  });

  group('tying it to a task of the brain', () {
    setUp(() {
      ortam.api.acikGorevListesi = const [
        AcikGorev(kimlik: 'rapor-yaz', baslik: 'Raporu yaz', proje: 'okul', projeAdi: 'Okul', oncelik: 'yuksek'),
        AcikGorev(kimlik: 'odev-oku', baslik: 'Ödev oku', proje: 'okul', projeAdi: 'Okul', oncelik: 'orta'),
      ];
    });

    Future<void> gorevSec(WidgetTester tester, String kimlik) async {
      await dokun(tester, 'yeni-gorev');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('gorev-$kimlik')));
      await tester.pumpAndSettle();
    }

    testWidgets('a chosen task fills the title and shows its priority; its id and project go, the priority does not', (tester) async {
      await goster(tester);
      await bekle(tester);
      expect(find.byKey(const ValueKey('yeni-proje')), findsNothing, reason: 'no project field');
      expect(find.textContaining('Asistan'), findsNothing);

      await gorevSec(tester, 'rapor-yaz');

      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('yeni-baslik'))).controller!.text, 'Raporu yaz');
      expect(tester.widget<SegmentedButton<String>>(find.byKey(const ValueKey('yeni-oncelik'))).selected, {'yuksek'});
      await dokun(tester, 'yeni-ekle');
      await tester.pumpAndSettle();
      await bekle(tester);

      final govde = (await kuyruk(tester)).single.govde;
      expect(govde, contains('"gorevKimligi":"rapor-yaz"'));
      expect(govde, contains('"proje":"okul"'));
      expect(govde, contains('"projeAdi":"Okul"'), reason: "the phone's own copy of the row shows the name");
      expect(govde, isNot(contains('oncelik')), reason: "left out: the task's priority counts");
    });

    testWidgets('the list is searched by title and project, without minding the Turkish letters', (tester) async {
      await goster(tester);
      await bekle(tester);
      await dokun(tester, 'yeni-gorev');
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('gorev-ara')), 'ODEV');
      await tester.pump();
      expect(find.text('Ödev oku'), findsOneWidget);
      expect(find.text('Raporu yaz'), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('gorev-ara')), 'yok böyle');
      await tester.pump();
      expect(find.text('Eşleşen görev yok.'), findsOneWidget);
    });

    testWidgets("a priority chosen by hand is not overwritten by the task's, and goes in the write", (tester) async {
      await goster(tester);
      await bekle(tester);
      await tester.tap(find.text('Düşük'));
      await tester.pump();
      await gorevSec(tester, 'rapor-yaz');
      await dokun(tester, 'yeni-ekle');
      await tester.pumpAndSettle();
      await bekle(tester);

      expect((await kuyruk(tester)).single.govde, contains('"oncelik":"dusuk"'));
    });

    for (final (ad, ayarla) in <(String, void Function(SahteApi))>[
      ('an older server (404)', (api) => api.acikGorevHatasi = 404),
      ('no brain (503)', (api) => api.acikGorevHatasi = 503),
      ('offline', (api) => api.acikGorevCevrimdisi = true),
    ]) {
      testWidgets('$ad: said in the field; the new to-do has no task', (tester) async {
        ayarla(ortam.api);
        await goster(tester);
        await bekle(tester);

        expect(find.text('Görevler şu an okunamadı'), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('yeni-baslik')), 'Görevsiz');
        await dokun(tester, 'yeni-ekle');
        await tester.pumpAndSettle();
        await bekle(tester);

        final govde = (await kuyruk(tester)).single.govde;
        expect(govde, contains('"baslik":"Görevsiz"'));
        expect(govde, isNot(contains('gorevKimligi')));
      });
    }
  });

  group('changing a to-do', () {
    testWidgets('a project the row already has is kept, and the tasks are not asked for', (tester) async {
      await goster(tester, duzenle: ornekYapilacak(kimlik: 'm:cc22dd', baslik: 'x', proje: 'okul'));

      expect(find.byKey(const ValueKey('yeni-gorev')), findsNothing);
      await dokun(tester, 'yeni-ekle');
      await tester.pumpAndSettle();
      await bekle(tester);

      expect((await kuyruk(tester)).single.govde, contains('"proje":"okul"'));
      expect(ortam.api.cagrilar, isNot(contains('acikGorevler')));
    });

    final eski = ornekYapilacak(kimlik: 'm:cc22dd', baslik: 'Vize slaytlarını oku', saat: '10:00', tahminDk: 120, proje: 'okul', oncelik: 'yuksek', sureDk: 95);

    testWidgets('the fields start from the to-do; the day, the reminder and the task link are not in this form', (tester) async {
      await goster(tester, duzenle: eski);

      expect(find.text('Yapılacağı düzenle'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('yeni-baslik'))).controller!.text, 'Vize slaytlarını oku');
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('yeni-tahmin'))).controller!.text, '120');
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('tahmin-120'))).selected, isTrue);
      expect(tester.widget<SegmentedButton<String>>(find.byKey(const ValueKey('yeni-oncelik'))).selected, {'yuksek'});
      expect(find.text('10:00'), findsOneWidget);
      expect(find.byKey(const ValueKey('yeni-gun')), findsNothing);
      expect(find.byKey(const ValueKey('yeni-hatirlatici')), findsNothing);
      expect(find.byKey(const ValueKey('yeni-gorev')), findsNothing);
    });

    testWidgets('saving queues one edit with every field as it is now (nulls clear), the real time kept', (tester) async {
      await goster(tester, duzenle: eski);

      await tester.enterText(find.byKey(const ValueKey('yeni-baslik')), 'Vize slaytları');
      await tester.enterText(find.byKey(const ValueKey('yeni-tahmin')), '');
      await tester.tap(find.byTooltip('Saati kaldır'));
      await tester.pump();
      await tester.tap(find.text('Düşük'));
      await tester.pump();
      await dokun(tester, 'yeni-ekle');
      await tester.pumpAndSettle();
      await bekle(tester);

      final satir = (await kuyruk(tester)).single;
      expect(satir.tur, BekleyenTur.gunOgeDuzenle);
      expect(satir.hedefId, 'm:cc22dd');
      expect(satir.govde, '{"baslik":"Vize slaytları","saat":null,"tahminDk":null,"sureDk":95,"proje":"okul","oncelik":"dusuk"}');
    });
  });
}
