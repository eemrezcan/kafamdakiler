import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/bugun/bugun_screen.dart';
import 'package:kafamdakiler/ui/bugun/bugun_view_model.dart';
import 'package:kafamdakiler/ui/gun/gun_view_model.dart';
import 'package:kafamdakiler/ui/gun/saat_cizelgesi.dart';

import '../ekran_goruntusu.dart';
import '../test_destek.dart';

/// The hour-by-hour view (K-0040): blocks as long as the estimate, moved by a long press, stretched by the handle, and a to-do
/// without an hour dragged onto the hours; Google's events stay put.
void main() {
  late TestOrtami ortam;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await ekranHazirla();
  });
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  final ders = ornekYapilacak(kimlik: 'e:1', baslik: 'BLM4581 dersi', saat: '09:00', bitisSaati: '10:30');
  final is1 = ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'E-kampüs', saat: '13:00', tahminDk: 60, oncelik: 'yuksek');
  final is2 = ornekYapilacak(kimlik: 'm:cc22dd', baslik: 'Slaytlar', tahminDk: 90);

  group('what is drawn', () {
    test('an event by its end hour, a to-do by its estimate, 30 minutes without either, never under 15', () {
      expect(blokSuresi(ders), 90);
      expect(blokSuresi(is1), 60);
      expect(blokSuresi(ornekYapilacak(kimlik: 'm:a', baslik: 'x', saat: '10:00')), 30);
      expect(blokSuresi(ornekYapilacak(kimlik: 'm:a', baslik: 'x', saat: '10:00', tahminDk: 5)), 15);
    });

    test('blocks in the clock\'s order; rows without an hour and all-day events are not blocks', () {
      final bloklar = saatBloklari([
        is1,
        ders,
        is2,
        ornekYapilacak(kimlik: 'e:2', baslik: 'Tüm gün', tumGun: true, saat: '00:00'),
      ]);
      expect(bloklar.map((b) => b.oge.kimlik), ['e:1', 'm:aa11bb']);
      expect(bloklar.first.bas, 540);
      expect(bloklar.first.bit, 630);
    });

    test('the to-dos that wait for an hour: open ones without an hour', () {
      expect(saatsizYapilacaklar([is1, is2, ornekYapilacak(kimlik: 'm:z', baslik: 'Bitti', durum: 'yapildi'), ornekYapilacak(kimlik: 'g:r', baslik: 'Görev')]).map((o) => o.kimlik), ['m:cc22dd']);
    });
  });

  group('the widget', () {
    final olaylar = <String>[];

    Future<void> goster(WidgetTester tester, List<Yapilacak> ogeler, {bool yazabilir = true}) async {
      olaylar.clear();
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SaatCizelgesi(
              ogeler: ogeler,
              onAc: (o) => olaylar.add('ac ${o.kimlik}'),
              onSaat: yazabilir ? (o, dk) => olaylar.add('saat ${o.kimlik} ${dakikaSaat(dk)}') : null,
              onSure: yazabilir ? (o, dk) => olaylar.add('sure ${o.kimlik} $dk') : null,
            ),
          ),
        ),
      ));
    }

    Future<void> uzunBasSurukle(WidgetTester tester, Finder bul, Offset hareket) async {
      final jest = await tester.startGesture(tester.getCenter(bul));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await jest.moveBy(Offset(hareket.dx, hareket.dy / 2));
      await tester.pump(const Duration(milliseconds: 50));
      await jest.moveBy(Offset(hareket.dx, hareket.dy / 2));
      await tester.pump(const Duration(milliseconds: 50));
      await jest.up();
      await tester.pumpAndSettle();
    }

    testWidgets('a block is as tall as its length: 90 minutes is 84 dp at 56 dp an hour; the hours are written down the side', (tester) async {
      await goster(tester, [ders, is1]);

      expect(tester.getSize(find.byKey(const ValueKey('blok-e:1'))).height, 84);
      expect(tester.getSize(find.byKey(const ValueKey('blok-m:aa11bb'))).height, 56);
      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('13:00'), findsOneWidget);
      final fark = tester.getTopLeft(find.byKey(const ValueKey('blok-m:aa11bb'))).dy - tester.getTopLeft(find.byKey(const ValueKey('blok-e:1'))).dy;
      expect(fark, 4 * 56, reason: '09:00 to 13:00');
    });

    testWidgets('a long press and a move of an hour down changes the hour of a to-do by an hour', (tester) async {
      await goster(tester, [ders, is1]);

      await uzunBasSurukle(tester, find.byKey(const ValueKey('blok-m:aa11bb')), const Offset(0, 56));

      expect(olaylar, ['saat m:aa11bb 14:00']);
    });

    testWidgets('the hour snaps to 15 minutes and the block cannot leave the hours', (tester) async {
      await goster(tester, [ders, is1]);

      await uzunBasSurukle(tester, find.byKey(const ValueKey('blok-m:aa11bb')), const Offset(0, 20));
      expect(olaylar, ['saat m:aa11bb 13:15'], reason: '20 dp is 21.4 minutes: the nearest 15 is 15');

      olaylar.clear();
      await uzunBasSurukle(tester, find.byKey(const ValueKey('blok-m:aa11bb')), const Offset(0, -2000));
      expect(olaylar, ['saat m:aa11bb 07:00'], reason: 'stops at the first hour drawn');
    });

    testWidgets('a block that is moved shows the hour it will take while it is held', (tester) async {
      await goster(tester, [is1]);

      final jest = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('blok-m:aa11bb'))));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await jest.moveBy(const Offset(0, 28));
      await tester.pump();

      expect(find.textContaining('13:30–14:30'), findsOneWidget);
      await jest.up();
      await tester.pumpAndSettle();
    });

    testWidgets('the handle at the bottom of a block stretches it: 56 dp down is an hour longer', (tester) async {
      await goster(tester, [is1]);

      final tutamak = tester.getCenter(find.byKey(const ValueKey('boyut-m:aa11bb')));
      final jest = await tester.startGesture(tutamak);
      await jest.moveBy(const Offset(0, 28));
      await tester.pump();
      await jest.moveBy(const Offset(0, 28));
      await tester.pump();
      await jest.up();
      await tester.pumpAndSettle();

      expect(olaylar, ['sure m:aa11bb 120']);
    });

    testWidgets('an event, a done to-do and a reminder have no handle and do not move', (tester) async {
      await goster(tester, [ders, ornekYapilacak(kimlik: 'm:z', baslik: 'Bitti', saat: '15:00', tahminDk: 30, durum: 'yapildi')]);

      expect(find.byKey(const ValueKey('boyut-e:1')), findsNothing);
      expect(find.byKey(const ValueKey('boyut-m:z')), findsNothing);
      await uzunBasSurukle(tester, find.byKey(const ValueKey('blok-e:1')), const Offset(0, 56));
      await uzunBasSurukle(tester, find.byKey(const ValueKey('blok-m:z')), const Offset(0, 56));
      expect(olaylar, isEmpty);
    });

    testWidgets('a tap opens the row; read-only (no callbacks): no handle, no strip of waiting to-dos, no move', (tester) async {
      await goster(tester, [is1, is2], yazabilir: false);

      expect(find.byKey(const ValueKey('boyut-m:aa11bb')), findsNothing);
      expect(find.byKey(const ValueKey('cizelge-saatsiz')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('blok-m:aa11bb')));
      expect(olaylar, ['ac m:aa11bb']);
      await uzunBasSurukle(tester, find.byKey(const ValueKey('blok-m:aa11bb')), const Offset(0, 56));
      expect(olaylar, ['ac m:aa11bb']);
    });

    testWidgets('a to-do without an hour is dragged from the strip onto the hours and takes the hour it is dropped on', (tester) async {
      await goster(tester, [ders, is2]);

      final ustSatir = tester.getTopLeft(find.byKey(const ValueKey('blok-e:1'))).dy; // 09:00
      final hedef = Offset(tester.getCenter(find.byKey(const ValueKey('blok-e:1'))).dx, ustSatir + 2 * 56); // 11:00
      final jest = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('saatsiz-m:cc22dd'))));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await jest.moveTo(hedef);
      await tester.pump();
      expect(find.byKey(const ValueKey('cizelge-birakma')), findsOneWidget, reason: 'the place it would take is shown');
      await jest.up();
      await tester.pumpAndSettle();

      expect(olaylar, ['saat m:cc22dd 11:00']);
    });

    testWidgets('rows that overlap stand side by side instead of on top of each other', (tester) async {
      await goster(tester, [
        ornekYapilacak(kimlik: 'm:a', baslik: 'Birinci', saat: '10:00', tahminDk: 60),
        ornekYapilacak(kimlik: 'm:b', baslik: 'İkinci', saat: '10:30', tahminDk: 60),
        ornekYapilacak(kimlik: 'm:c', baslik: 'Sonra', saat: '12:00', tahminDk: 30),
      ]);

      final a = tester.getRect(find.byKey(const ValueKey('blok-m:a')));
      final b = tester.getRect(find.byKey(const ValueKey('blok-m:b')));
      final c = tester.getRect(find.byKey(const ValueKey('blok-m:c')));
      expect(a.right, lessThanOrEqualTo(b.left + 2));
      expect(c.width, closeTo(a.width * 2, 4), reason: 'alone again: the full width');
    });
  });

  group('on Bugün', () {
    testWidgets('"Saat saat" shows the day as blocks; a move is queued as an edit of the to-do with its other fields kept', (tester) async {
      ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(ogeler: [ders, is1, is2], etkinlikDk: 90);
      final bugun = BugunViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
      final gun = GunViewModel(repo: ortam.gun, esitleyici: ortam.esitleyici);
      addTearDown(bugun.dispose);
      addTearDown(gun.dispose);
      await tester.runAsync(() async {
        await bugun.yukle();
        await gun.yukle();
      });
      ortam.api.cevrimdisi = true;
      tester.view.physicalSize = const Size(390, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [GoRoute(path: '/', builder: (c, s) => BugunScreen(viewModel: bugun, gun: gun))]);
      addTearDown(router.dispose);
      final kullanici = (await tester.runAsync(() => testKullanicisi(ortam)))!;
      await tester.pumpWidget(testSarmalayici(
        ortam,
        kullanici,
        MaterialApp.router(theme: AppTheme.light, debugShowCheckedModeBanner: false, routerConfig: router, builder: (c, child) => EkranSarmalayici(child: child!)),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const ValueKey('blok-m:aa11bb')), findsNothing, reason: 'the list is the first look');
      await tester.tap(find.text('Saat saat'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('blok-m:aa11bb')), findsOneWidget);
      expect(find.byKey(const ValueKey('saatsiz-m:cc22dd')), findsOneWidget);
      await ekranGoruntusu(tester, 'saat-saat');

      // Move the 13:00 block an hour down, then stretch it by half an hour.
      final jest = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('blok-m:aa11bb'))));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await jest.moveBy(const Offset(0, 28));
      await tester.pump(const Duration(milliseconds: 50));
      await jest.moveBy(const Offset(0, 28));
      await tester.pump(const Duration(milliseconds: 50));
      await jest.up();
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      final sure = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('boyut-m:aa11bb'))));
      await sure.moveBy(const Offset(0, 14));
      await tester.pump();
      await sure.moveBy(const Offset(0, 14));
      await tester.pump();
      await sure.up();
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();

      final satirlar = (await tester.runAsync(() => ortam.db.select(ortam.db.bekleyenIslemler).get()))!;
      expect(satirlar.map((s) => s.tur), [BekleyenTur.gunOgeDuzenle, BekleyenTur.gunOgeDuzenle]);
      expect(satirlar[0].hedefId, 'm:aa11bb');
      expect(satirlar[0].govde, contains('"saat":"14:00"'));
      expect(satirlar[0].govde, contains('"tahminDk":60'));
      expect(satirlar[0].govde, contains('"baslik":"E-kampüs"'));
      expect(satirlar[0].govde, contains('"oncelik":"yuksek"'));
      expect(satirlar[1].govde, contains('"saat":"14:00"'));
      expect(satirlar[1].govde, contains('"tahminDk":90'));
      final yeniUst = tester.getTopLeft(find.byKey(const ValueKey('blok-m:aa11bb'))).dy - tester.getTopLeft(find.byKey(const ValueKey('blok-e:1'))).dy;
      expect(yeniUst, 5 * 56, reason: 'the block is at 14:00 at once, before the server answers');
      expect(tester.getSize(find.byKey(const ValueKey('blok-m:aa11bb'))).height, 84);
    });
  });
}
