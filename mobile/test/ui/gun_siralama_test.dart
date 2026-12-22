import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/bugun/bugun_screen.dart';
import 'package:kafamdakiler/ui/bugun/bugun_view_model.dart';
import 'package:kafamdakiler/ui/gun/gun_view_model.dart';

import '../test_destek.dart';

/// The order of the day's list (K-0040): the server's rule worked out on the phone, the priority stripe, and dragging a to-do without
/// an hour (a long press picks it up) with its order sent in one write.
void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Yapilacak m(String id, String baslik, {String? oncelik, String? saat, String durum = 'acik'}) =>
      ornekYapilacak(kimlik: 'm:$id', baslik: baslik, oncelik: oncelik, saat: saat, durum: durum);

  group('the order', () {
    test('by the clock first, then late rows, then the to-dos by priority (stable), reminders without an hour last', () {
      final sirali = gunSirala([
        ornekYapilacak(kimlik: 'h:r1', baslik: 'Hatırlatıcı'),
        m('a', 'Düşük', oncelik: 'dusuk'),
        m('b', 'Normal bir'),
        m('c', 'Yüksek', oncelik: 'yuksek'),
        m('d', 'Normal iki'),
        ornekYapilacak(kimlik: 'g:rapor', baslik: 'Geciken', gecikmeGun: 2),
        m('e', 'Saatli', saat: '15:00'),
        ornekYapilacak(kimlik: 'e:1', baslik: 'Ders', saat: '09:00'),
      ]);

      expect(sirali.map((o) => o.baslik), ['Ders', 'Saatli', 'Geciken', 'Yüksek', 'Normal bir', 'Normal iki', 'Düşük', 'Hatırlatıcı']);
    });

    test('an event comes before a to-do at the same minute; a later late row comes first', () {
      final sirali = gunSirala([
        m('a', 'İş', saat: '09:00'),
        ornekYapilacak(kimlik: 'e:1', baslik: 'Etkinlik', saat: '09:00'),
        ornekYapilacak(kimlik: 'g:a', baslik: 'Az geç', gecikmeGun: 1),
        ornekYapilacak(kimlik: 'g:b', baslik: 'Çok geç', gecikmeGun: 5),
      ]);

      expect(sirali.map((o) => o.baslik), ['Etkinlik', 'İş', 'Çok geç', 'Az geç']);
    });
  });

  group('siraHesapla (what a drop means)', () {
    final liste = [
      ornekYapilacak(kimlik: 'e:1', baslik: 'Ders', saat: '09:00'),
      m('y1', 'Yüksek bir', oncelik: 'yuksek'),
      m('y2', 'Yüksek iki', oncelik: 'yuksek'),
      m('n1', 'Normal bir'),
      m('n2', 'Normal iki'),
      m('n3', 'Normal üç'),
      m('s', 'Saatli', saat: '15:00'),
    ];
    // The list as shown: [Ders 09:00, Saatli 15:00 ...] is the server's order; build it the same way.
    final gosterilen = gunSirala(liste);

    test('moving a to-do inside its group gives the new order of all the to-dos without an hour', () {
      // [Ders, Saatli, Y1, Y2, N1, N2, N3]: N3 (6) goes to the place of N1 (4).
      final yeni = siraHesapla(gosterilen, 6, 4);
      expect(yeni, ['m:y1', 'm:y2', 'm:n3', 'm:n1', 'm:n2']);
    });

    test('dropped among another priority\'s rows it stays in its own group, next to its own kind', () {
      // N1 (4) dropped at the very top of the untimed ones (2): it still comes after the high priority.
      expect(siraHesapla(gosterilen, 4, 2), isNull, reason: 'the order does not change: nothing to send');
      // N2 (5) dropped at the place of N1 (4) swaps them.
      expect(siraHesapla(gosterilen, 5, 4), ['m:y1', 'm:y2', 'm:n2', 'm:n1', 'm:n3']);
    });

    test('the same order is no write; a timed row, an event, a done row and a row out of range do not move', () {
      expect(siraHesapla(gosterilen, 4, 4), isNull);
      expect(siraHesapla(gosterilen, 0, 3), isNull, reason: 'an event');
      expect(siraHesapla(gosterilen, 1, 3), isNull, reason: 'a timed to-do');
      expect(siraHesapla([m('x', 'Yapıldı', durum: 'yapildi'), m('z', 'Açık')], 0, 2), isNull);
      expect(siraHesapla(gosterilen, 99, 0), isNull);
    });

    test('a to-do dropped below the last row goes last of its group', () {
      final yeni = siraHesapla(gosterilen, 2, gosterilen.length);
      expect(yeni, ['m:y2', 'm:y1', 'm:n1', 'm:n2', 'm:n3'], reason: 'the high one stays above the normal ones: last of the high group');
    });
  });

  group('on the screen', () {
    Future<GunViewModel> goster(WidgetTester tester, GunGorunum gun, {String rol = 'Sahip'}) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      ortam.api.gunGorunumleri['2026-10-31'] = gun;
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam, rol: rol)))!;
      final bugun = BugunViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
      final gunVm = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
      addTearDown(bugun.dispose);
      addTearDown(gunVm.dispose);
      await tester.runAsync(() async {
        await bugun.yukle();
        await gunVm.yukle();
      });
      ortam.api.cevrimdisi = true;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (c, s) => BugunScreen(viewModel: bugun, gun: gunVm, yazabilir: kullanici.sahip)),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(testSarmalayici(ortam, kullanici, MaterialApp.router(routerConfig: router)));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump();
      await tester.pump();
      return gunVm;
    }

    Future<List<BekleyenIslemlerData>> kuyruk(WidgetTester tester) async =>
        (await tester.runAsync(() => ortam.db.select(ortam.db.bekleyenIslemler).get()))!;

    /// Long press on [baslik]'s row, move it down by [dy] and let go.
    Future<void> surukle(WidgetTester tester, String baslik, double dy) async {
      final hareket = await tester.startGesture(tester.getCenter(find.text(baslik)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await hareket.moveBy(Offset(0, dy / 2));
      await tester.pump(const Duration(milliseconds: 100));
      await hareket.moveBy(Offset(0, dy / 2));
      await tester.pump(const Duration(milliseconds: 100));
      await hareket.up();
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump();
    }

    double yTop(WidgetTester tester, String baslik) => tester.getTopLeft(find.text(baslik)).dy;

    testWidgets('a long press and a drag moves a to-do inside its priority; one write goes to the queue with the whole order', (tester) async {
      await goster(tester, ornekGun(ogeler: [m('a', 'Birinci'), m('b', 'İkinci'), m('c', 'Üçüncü')]));
      expect(yTop(tester, 'Birinci'), lessThan(yTop(tester, 'İkinci')));

      await surukle(tester, 'Birinci', 130);

      expect(yTop(tester, 'İkinci'), lessThan(yTop(tester, 'Birinci')), reason: 'it moved down');
      final satir = (await kuyruk(tester)).single;
      expect(satir.tur, BekleyenTur.gunSira);
      expect(satir.tarih, '2026-10-31');
      expect(satir.govde, '{"kimlikler":["m:b","m:a","m:c"]}', reason: '130 dp is one row and a half down: the first takes the second\'s place');
    });

    testWidgets('a timed to-do does not move on a long press', (tester) async {
      await goster(tester, ornekGun(ogeler: [m('s', 'Saatli', saat: '10:00'), m('a', 'Birinci'), m('b', 'İkinci')]));

      await surukle(tester, 'Saatli', 130);

      expect(await kuyruk(tester), isEmpty);
      expect(yTop(tester, 'Saatli'), lessThan(yTop(tester, 'Birinci')));
    });

    testWidgets('the Asistan account cannot drag', (tester) async {
      await goster(tester, ornekGun(ogeler: [m('a', 'Birinci'), m('b', 'İkinci')]), rol: 'Asistan');

      await surukle(tester, 'Birinci', 130);

      expect(await kuyruk(tester), isEmpty);
    });

    testWidgets('the priority stripe: red for high, the accent for normal, grey for low, none for an event', (tester) async {
      await goster(
        tester,
        ornekGun(ogeler: [
          m('y', 'Yüksek', oncelik: 'yuksek'),
          m('n', 'Normal'),
          m('d', 'Düşük', oncelik: 'dusuk'),
          ornekYapilacak(kimlik: 'e:1', baslik: 'Ders', saat: '09:00'),
        ]),
      );
      final tema = Theme.of(tester.element(find.text('Yüksek')));
      Color? renk(String kimlik) => ((tester.widget<Container>(find.byKey(ValueKey('oncelik-$kimlik'))).decoration) as BoxDecoration).color;

      expect(renk('m:y'), tema.colorScheme.error);
      expect(renk('m:n'), tema.colorScheme.primary);
      expect(renk('m:d'), tema.colorScheme.outline);
      expect(renk('e:1'), isNull);
    });

    testWidgets('a Claude estimate is marked; the person\'s own is plain', (tester) async {
      await goster(
        tester,
        ornekGun(ogeler: [
          ornekYapilacak(kimlik: 'm:a', baslik: 'Tahminli', tahminDk: 30, tahminKimden: 'claude'),
          ornekYapilacak(kimlik: 'm:b', baslik: 'Kendi', tahminDk: 45, tahminKimden: 'kisi'),
        ]),
      );

      expect(find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == 'Claude tahmini'), findsOneWidget);
      expect(find.textContaining('30 dk', findRichText: true), findsOneWidget);
      expect(find.text('45 dk'), findsOneWidget);
    });
  });
}
