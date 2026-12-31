import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/ben.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/repositories/aliskanlik_repository.dart';
import 'package:kafamdakiler/data/repositories/auth_repository.dart';
import 'package:kafamdakiler/data/repositories/beyin_repository.dart';
import 'package:kafamdakiler/data/repositories/bildirim_izni.dart';
import 'package:kafamdakiler/data/repositories/bildirim_repository.dart';
import 'package:kafamdakiler/data/repositories/brifing_repository.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/gun_repository.dart';
import 'package:kafamdakiler/data/repositories/hatirlatici_bildirim_yoneticisi.dart';
import 'package:kafamdakiler/data/repositories/hatirlatici_repository.dart';
import 'package:kafamdakiler/data/repositories/isler_repository.dart';
import 'package:kafamdakiler/data/repositories/kilo_repository.dart';
import 'package:kafamdakiler/data/repositories/kronometre_repository.dart';
import 'package:kafamdakiler/data/repositories/kullanici_repository.dart';
import 'package:kafamdakiler/data/repositories/spor_repository.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/token_depo.dart';
import 'package:kafamdakiler/routing/router.dart';
import 'package:kafamdakiler/ui/core/widgets.dart';
import 'package:provider/provider.dart';

import '../data/kuyruk_destek.dart';
import '../test_destek.dart';

class _SahteDepo implements TokenDepo {
  @override
  Future<String?> accessToken() async => 'a';
  @override
  Future<String?> refreshToken() async => 'r';
  @override
  Future<void> kaydet({required String accessToken, required String refreshToken}) async {}
  @override
  Future<void> temizle() async {}
}

/// The real router and the real shell with in-memory data: the five tabs (K-0043), the screen that is not built yet, the
/// addresses of the screens that are gone, the bell and the profile sheet in the top bar and the pages above the tabs.
void main() {
  late TestOrtami ortam;
  late AuthRepository auth;
  late KullaniciRepository kullanici;
  late GoRouter router;

  setUpAll(() => initializeDateFormatting('tr'));

  setUp(() {
    ortam = TestOrtami();
    ortam.api.aliskanliklar = [ornekAliskanlik()];
  });

  tearDown(() async {
    router.dispose();
    await ortam.kapat();
  });

  /// Real time for drift, then a frame.
  Future<void> bekle(WidgetTester tester, [int ms = 150]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump();
    await tester.pump();
  }

  Future<void> uygulamayiAc(WidgetTester tester, {String rol = 'Sahip', List<String> izinler = const []}) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ortam.api.ben_ = Ben(id: 'u', email: 'x@y.z', roller: [rol], izinler: izinler);
    auth = AuthRepository(api: ortam.api, depo: _SahteDepo());
    kullanici = KullaniciRepository(api: ortam.api, db: ortam.db);
    await tester.runAsync(() async {
      await auth.baslat();
      await kullanici.yukle();
    });
    router = routerOlustur(auth, kullanici);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider<BildirimIzni>.value(value: BildirimIzni(servis: SahteBildirimServisi())),
          ChangeNotifierProvider.value(value: kullanici),
          Provider<ApiService>.value(value: ortam.api),
          ChangeNotifierProvider<Esitleyici>.value(value: ortam.esitleyici),
          ChangeNotifierProvider<AliskanlikRepository>.value(value: ortam.repo),
          ChangeNotifierProvider<HatirlaticiRepository>.value(value: ortam.hatirlaticilar),
          Provider<HatirlaticiBildirimYoneticisi>.value(
            value: HatirlaticiBildirimYoneticisi(
              repo: ortam.hatirlaticilar,
              esitleyici: ortam.esitleyici,
              servis: SahteBildirimServisi(),
              yazabilir: () => true,
            ),
          ),
          Provider<BrifingRepository>.value(value: ortam.brifing),
          Provider<BeyinRepository>.value(value: ortam.beyin),
          ChangeNotifierProvider<GunRepository>.value(value: ortam.gun),
          ChangeNotifierProvider<BildirimRepository>.value(value: ortam.bildirimMerkezi),
          ChangeNotifierProvider<IslerRepository>.value(value: ortam.isler),
          Provider<KronometreRepository>.value(value: KronometreRepository(db: ortam.db)),
          ChangeNotifierProvider<SporRepository>.value(value: SporRepository(api: ortam.api, db: ortam.db, esitleyici: ortam.esitleyici)),
          ChangeNotifierProvider<KiloRepository>.value(value: KiloRepository(api: ortam.api, db: ortam.db, esitleyici: ortam.esitleyici)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await bekle(tester);
  }

  Future<void> sekme(WidgetTester tester, String ad) async {
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(ad)));
    await bekle(tester);
  }

  int secili(WidgetTester tester) => tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  const sekmeAdlari = ['Bugün', 'Takvim', 'Yakala', 'İşler', 'Alışkanlıklar'];

  testWidgets('five tabs in the agreed order; Yakala is the round button in the middle, with no number on it', (tester) async {
    await uygulamayiAc(tester);

    final hedefler = tester.widgetList<NavigationDestination>(find.byType(NavigationDestination)).toList();
    expect(hedefler.map((d) => d.label), sekmeAdlari);
    expect(Rotalar.sekmeler, ['/', '/takvim', '/yakala', '/isler', '/aliskanliklar']);
    expect([for (final i in [0, 1, 3, 4]) (hedefler[i].icon as Icon).icon],
        [LucideIcons.calendarCheck, LucideIcons.calendarDays, LucideIcons.listTodo, LucideIcons.target]);
    expect(hedefler[2].icon, isNot(isA<Icon>()), reason: 'a round button, not a plain icon');
    final dugme = find.ancestor(
      of: find.descendant(of: find.byType(NavigationBar), matching: find.byIcon(LucideIcons.pencil)),
      matching: find.byType(Container),
    );
    expect(tester.getSize(dugme.first), const Size(44, 44));
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.byType(Badge)), findsNothing);
  });

  testWidgets('at 360 dp the five labels fit and no tab overflows', (tester) async {
    await uygulamayiAc(tester);
    tester.view.physicalSize = const Size(360, 800);
    await bekle(tester);

    for (final ad in sekmeAdlari) {
      await sekme(tester, ad);
      expect(tester.takeException(), isNull, reason: ad);
    }
  });

  testWidgets('tabs are switched in the order of the bar', (tester) async {
    await uygulamayiAc(tester);
    for (var i = 0; i < sekmeAdlari.length; i++) {
      await sekme(tester, sekmeAdlari[i]);
      expect(secili(tester), i);
      expect(router.state.matchedLocation, Rotalar.sekmeler[i]);
    }
  });

  testWidgets('back on another tab goes to Bugün first', (tester) async {
    await uygulamayiAc(tester);
    await sekme(tester, 'Alışkanlıklar');
    expect(secili(tester), 4);

    await tester.binding.handlePopRoute();
    await bekle(tester);

    expect(secili(tester), 0);
    expect(find.text('BUGÜN'), findsNothing);
    expect(find.byKey(const ValueKey('gun-bos')), findsOneWidget);
  });

  testWidgets('the addresses of the tabs open the tab', (tester) async {
    await uygulamayiAc(tester);

    for (var i = Rotalar.sekmeler.length - 1; i >= 0; i--) {
      router.go(Rotalar.sekmeler[i]);
      await bekle(tester);
      expect(secili(tester), i, reason: Rotalar.sekmeler[i]);
    }
  });

  group('the screens that are not built yet (K-0043/m04)', () {
    Future<void> bosEkran(WidgetTester tester, {required String ad, required String ustSatir, required IconData ikon, required String cumle}) async {
      await uygulamayiAc(tester);
      await sekme(tester, ad);

      expect(find.descendant(of: find.byType(AppBar), matching: find.text(ustSatir)), findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: find.text(ad)), findsOneWidget);
      expect(find.text('Henüz bir şey yok'), findsOneWidget);
      expect(find.text(cumle), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.descendant(of: find.byType(BosDurum), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton || w is InkWell)), findsNothing);
      expect(find.byTooltip('Bildirimler'), findsOneWidget);
      expect(find.byTooltip('Profil'), findsOneWidget);

      // Icon, title, sentence from top to bottom, in the middle and no wider than 352.
      final simge = find.descendant(of: find.byType(Center), matching: find.byIcon(ikon)).last;
      final baslik = find.text('Henüz bir şey yok');
      expect(tester.getCenter(simge).dy, lessThan(tester.getCenter(baslik).dy));
      expect(tester.getCenter(baslik).dy, lessThan(tester.getCenter(find.text(cumle)).dy));
      expect(tester.getCenter(baslik).dx, 200);
      expect(tester.getSize(find.text(cumle)).width, lessThanOrEqualTo(352));
    }

    testWidgets('Yakala says nothing is there yet, with its own sentence', (tester) async {
      await bosEkran(tester,
          ad: 'Yakala',
          ustSatir: 'AKLINDAKİLER',
          ikon: LucideIcons.pencil,
          cumle: 'Aklına geleni yazıyla, sesle ya da fotoğrafla buraya bırakacaksın. Bu ekran hazırlanıyor.');
    });

    testWidgets('the Asistan account opens it too: there is nothing on it to protect', (tester) async {
      await uygulamayiAc(tester, rol: 'Asistan');
      await sekme(tester, 'Yakala');
      expect(find.text('Henüz bir şey yok'), findsOneWidget);
    });
  });

  testWidgets('İşler is a tab with its own screen, for the Asistan too', (tester) async {
    await uygulamayiAc(tester, rol: 'Asistan');

    await sekme(tester, 'İşler');

    expect(find.descendant(of: find.byType(AppBar), matching: find.text('PROJELER VE GÖREVLER')), findsOneWidget);
    expect(find.byKey(const ValueKey('isler-bos')), findsOneWidget);
    expect(find.byTooltip('Bildirimler'), findsOneWidget);
    expect(find.byTooltip('Profil'), findsOneWidget);
  });

  testWidgets('İşler gives the Asistan only the buttons of its permissions', (tester) async {
    ortam.api.islerYaniti = ornekIsler();
    await uygulamayiAc(tester, rol: 'Asistan', izinler: ['beyin.oku', 'plan.yaz']);
    await sekme(tester, 'İşler');
    await tester.tap(find.byKey(const ValueKey('proje-baslik-kitap-kulubu')));
    await bekle(tester);

    expect(find.byKey(const ValueKey('bugune-al-uye-girisi')), findsOneWidget);
    expect(find.byKey(const ValueKey('gorev-ekle-kitap-kulubu')), findsNothing, reason: 'no gorev.yaz');
    expect(find.byKey(const ValueKey('gizle-kitap-kulubu')), findsNothing, reason: 'only the Sahip hides');
  });

  group('the addresses of the screens that are gone (K-0043/m05)', () {
    const eskiler = {
      '/asistan': '/',
      '/eylemler': '/',
      '/eylem/e1': '/',
      '/gelen': '/yakala',
      '/yakalamalar': '/yakala',
      '/yakalama/y1/duzenle': '/yakala',
      '/asistan/a1b2': '/isler',
      '/asistan/yeni': '/isler',
      '/isler/a1b2': '/isler',
      '/beyin': '/isler',
      '/projeler': '/isler',
      '/projeler/kitap-kulubu': '/isler',
      '/hatirlaticilar': '/takvim',
      '/daha-fazla': '/',
      '/ara': '/isler',
      '/ara?q=takvim': '/isler',
      '/not': '/isler',
      '/not?yol=projects%2Fa+b%2Fx.md': '/isler',
    };

    for (final MapEntry(key: eski, value: yeni) in eskiler.entries) {
      testWidgets('$eski leads to $yeni', (tester) async {
        await uygulamayiAc(tester);
        router.go(eski == '/daha-fazla' ? eski : '/aliskanliklar');
        await bekle(tester);

        router.go(eski);
        await bekle(tester);

        expect(router.state.uri.path, yeni);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(secili(tester), Rotalar.sekmeler.indexOf(yeni));
        expect(tester.takeException(), isNull);
      });

      // A tap on a notification (the list behind the bell, or one of the phone's): a tab is switched to, never stacked.
      testWidgets('a notification that names $eski opens $yeni', (tester) async {
        await uygulamayiAc(tester);
        router.push(Rotalar.bildirimler);
        await bekle(tester);

        rotayiAc(router, eski);
        await bekle(tester);
        await tester.pumpAndSettle();

        expect(router.state.uri.path, yeni);
        expect(secili(tester), Rotalar.sekmeler.indexOf(yeni));
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('Bugün shows the summary, the load and the rows of the day view', (tester) async {
    ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(
      ozet: 'Bugün 2 iş var; ilki 14:00\'te.',
      ogeler: [
        ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'E-kampüsü kontrol et', saat: '14:00', tahminDk: 15),
        ornekYapilacak(kimlik: 'm:cc22dd', baslik: 'Vize slaytlarını oku', tahminDk: 120),
      ],
    );
    await uygulamayiAc(tester);

    expect(find.text('Bugün 2 iş var; ilki 14:00\'te.'), findsOneWidget);
    expect(find.byKey(const ValueKey('gun-yuku')), findsOneWidget);
    expect(find.text('E-kampüsü kontrol et'), findsOneWidget);
    expect(find.text('Vize slaytlarını oku'), findsOneWidget);
    expect(find.text('Su iç'), findsOneWidget, reason: 'today\'s habit on the strip');
  });

  testWidgets('Takvim opens on today and shows its list', (tester) async {
    ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(ogeler: [ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'Takvimdeki iş', saat: '10:00')]);
    await uygulamayiAc(tester);

    await sekme(tester, 'Takvim');

    expect(find.text('Takvimdeki iş'), findsOneWidget);
    expect(find.byKey(const ValueKey('takvim-gorunum')), findsOneWidget);
  });

  testWidgets('a bottom sheet covers the bottom bar: the sheets open on the root navigator', (tester) async {
    await uygulamayiAc(tester);
    await sekme(tester, 'Takvim');
    expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('takvim-yeni')));
    await tester.pumpAndSettle();

    expect(find.text('Yeni yapılacak'), findsWidgets);
    expect(find.byType(NavigationBar).hitTestable(), findsNothing, reason: 'the sheet and its barrier are over the bar');
  });

  group('a day\'s address (E8)', () {
    testWidgets('/gun/{tarih} opens Takvim on that day and shows that day\'s list', (tester) async {
      ortam.api.gunGorunumleri['2026-11-11'] = ornekGun(ogeler: [ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'Yarının işi', saat: '09:00')]);
      await uygulamayiAc(tester);

      router.go('/gun/2026-11-11');
      await bekle(tester);

      expect(secili(tester), 1);
      expect(router.state.uri.path, '/takvim');
      expect(find.text('Yarının işi'), findsOneWidget);
    });

    testWidgets('from another tab: a notification lands on that day, and a second day moves it again', (tester) async {
      ortam.api.gunGorunumleri['2026-11-11'] = ornekGun(ogeler: [ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'Yarının işi')]);
      ortam.api.gunGorunumleri['2026-11-12'] = ornekGun(ogeler: [ornekYapilacak(kimlik: 'm:cc22dd', baslik: 'Öbür günün işi')]);
      await uygulamayiAc(tester);
      await sekme(tester, 'Yakala');

      rotayiAc(router, '/gun/2026-11-11');
      await bekle(tester);
      expect(find.text('Yarının işi'), findsOneWidget);

      await sekme(tester, 'Yakala');
      router.go('/gun/2026-11-12');
      await bekle(tester);
      expect(secili(tester), 1);
      expect(find.text('Öbür günün işi'), findsOneWidget);
      expect(find.text('Yarının işi'), findsNothing);
    });

    testWidgets('a date that is not a day opens Takvim on today', (tester) async {
      ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(ogeler: [ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'Bugünün işi')]);
      await uygulamayiAc(tester);

      router.go('/gun/2026-02-30');
      await bekle(tester);

      expect(secili(tester), 1);
      expect(router.state.uri.path, '/takvim');
      expect(find.text('Bugünün işi'), findsOneWidget);
    });
  });

  group('the top bar', () {
    testWidgets('every tab has the bell and the profile button; search is in the top bar of none', (tester) async {
      await uygulamayiAc(tester);

      for (final ad in sekmeAdlari) {
        await sekme(tester, ad);
        expect(find.byTooltip('Bildirimler'), findsOneWidget, reason: ad);
        expect(find.byTooltip('Profil'), findsOneWidget, reason: ad);
        expect(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('Ara')), findsNothing, reason: ad);
      }
    });

    testWidgets('the bell shows how many notifications are unread and opens the notification page', (tester) async {
      ortam.api.okunmamisBildirim = 3;
      await uygulamayiAc(tester);

      expect(find.text('3'), findsOneWidget);
      expect(find.byTooltip('Bildirimler, 3 okunmamış'), findsOneWidget);

      await tester.tap(find.byTooltip('Bildirimler, 3 okunmamış'));
      await bekle(tester);
      expect(router.state.matchedLocation, '/bildirimler');
      expect(find.byType(NavigationBar), findsNothing, reason: 'a page above the tabs');
    });

    testWidgets('no unread: no badge', (tester) async {
      await uygulamayiAc(tester);
      expect(find.byTooltip('Bildirimler'), findsOneWidget);
      final zil = find.descendant(of: find.byTooltip('Bildirimler'), matching: find.byType(Badge));
      expect(zil, findsOneWidget);
      expect(tester.widget<Badge>(zil).isLabelVisible, isFalse);
    });

    testWidgets('a big number is shown as 99+', (tester) async {
      ortam.api.okunmamisBildirim = 120;
      await uygulamayiAc(tester);

      expect(find.text('99+'), findsOneWidget);
    });
  });

  group('the profile sheet', () {
    /// Real time for drift, a frame, and the sheet's slide-in.
    Future<void> yerles(WidgetTester tester, [int ms = 150]) async {
      await bekle(tester, ms);
      await tester.pumpAndSettle();
    }

    Future<void> profilAc(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Profil'));
      await yerles(tester);
    }

    testWidgets('the account and the rows, in the order of the mock-up', (tester) async {
      await uygulamayiAc(tester);
      await profilAc(tester);

      expect(find.text('x@y.z'), findsOneWidget);
      final siralar = [for (final k in ['profil-yonetim', 'profil-kapasite', 'profil-bildirim', 'profil-sifre', 'profil-kuyruk', 'profil-cikis']) tester.getTopLeft(find.byKey(ValueKey(k))).dy];
      expect(siralar, orderedEquals([...siralar]..sort()));
      expect(find.text('0 bekleyen'), findsOneWidget);
    });

    testWidgets('the Asistan account has no management and no capacity row, but the password, the queue and sign-out', (tester) async {
      await uygulamayiAc(tester, rol: 'Asistan');
      await profilAc(tester);

      expect(find.byKey(const ValueKey('profil-yonetim')), findsNothing);
      expect(find.byKey(const ValueKey('profil-kapasite')), findsNothing);
      expect(find.byKey(const ValueKey('profil-sifre')), findsOneWidget);
      expect(find.byKey(const ValueKey('profil-kuyruk')), findsOneWidget);
      expect(find.byKey(const ValueKey('profil-cikis')), findsOneWidget);
      expect(find.text('Asistan hesabı'), findsOneWidget);
    });

    testWidgets('"Asistan izinleri ve yönetim" closes the sheet and opens the management page; back returns to the tab', (tester) async {
      await uygulamayiAc(tester);
      await sekme(tester, 'Takvim');
      await profilAc(tester);

      await tester.tap(find.byKey(const ValueKey('profil-yonetim')));
      await yerles(tester);

      expect(router.state.matchedLocation, '/yonetim');
      router.pop();
      await yerles(tester);
      expect(secili(tester), 1);
      expect(find.byKey(const ValueKey('profil-yonetim')), findsNothing, reason: 'the sheet closed');
    });

    testWidgets('the password row opens the password page', (tester) async {
      await uygulamayiAc(tester, rol: 'Asistan');
      await profilAc(tester);

      await tester.tap(find.byKey(const ValueKey('profil-sifre')));
      await yerles(tester);

      expect(router.state.matchedLocation, '/sifre');
    });

    testWidgets('the capacity row sets the weekday and weekend hours; the change is queued and sent', (tester) async {
      ortam.api.gunAyariYaniti = const GunAyari(haftaIciDk: 360, haftaSonuDk: 180);
      await uygulamayiAc(tester);
      await profilAc(tester);

      await tester.tap(find.byKey(const ValueKey('profil-kapasite')));
      await yerles(tester);
      expect(find.text('6 sa'), findsOneWidget);
      expect(find.text('3 sa'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('hafta-ici-arttir')));
      await tester.tap(find.byKey(const ValueKey('hafta-sonu-azalt')));
      await tester.pump();
      expect(find.text('6 sa 30 dk'), findsOneWidget);
      expect(find.text('2 sa 30 dk'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('kapasite-kaydet')));
      await yerles(tester, 300);

      expect(ortam.api.gunAyariYaniti.haftaIciDk, 390);
      expect(ortam.api.gunAyariYaniti.haftaSonuDk, 150);
    });

    testWidgets('the notification settings: the permission, and the morning notification can be turned off with its hour kept', (tester) async {
      await uygulamayiAc(tester);
      await profilAc(tester);

      await tester.tap(find.byKey(const ValueKey('profil-bildirim')));
      await yerles(tester);

      expect(find.byKey(const ValueKey('bildirim-izni-acik')), findsOneWidget);
      expect(find.text('Brifing hazır olunca haber verir'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('brifing-saat')), matching: find.text('06:30')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('brifing-bildirim')));
      await yerles(tester);
      expect(find.text('Kapalı'), findsOneWidget);
      expect(find.byKey(const ValueKey('brifing-saat')), findsNothing);
      expect((await tester.runAsync(ortam.brifing.ayar))!.acik, isFalse);
    });

    testWidgets('the sending queue lists what waits and what the server refused', (tester) async {
      ortam.api.cevrimdisi = true;
      await uygulamayiAc(tester);
      await tester.runAsync(() => ortam.esitleyici.gunYaptimKuyrugaAl(DateTime.utc(2026, 10, 31), 'm:aa11bb'));
      await tester.runAsync(() => ortam.esitleyici.dundenBirakKuyrugaAl(DateTime.utc(2026, 10, 31), 'ab12cd'));
      await profilAc(tester);

      expect(find.text('2 bekleyen'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profil-kuyruk')));
      await yerles(tester);
      expect(find.text('2 kayıt gönderilmeyi bekliyor'), findsOneWidget);
    });

    testWidgets('the writes of İşler and of the tick are named by what they do', (tester) async {
      final bugun = DateTime.utc(2026, 10, 31);
      // The names show on what the server refused.
      await tester.runAsync(() async {
        await ortam.esitleyici.gunBugunCekKuyrugaAl(bugun, const BugunCekYaz(gorevKimligi: 'uye-girisi', baslik: 'Üye girişi'));
        await ortam.esitleyici.gunBugundenCikarKuyrugaAl(bugun, 'uye-girisi', baslik: 'Üye girişi');
        await ortam.esitleyici.gorevEkleKuyrugaAl(baslik: 'Afiş', proje: 'kitap-kulubu');
        await ortam.esitleyici.gunYaptimKuyrugaAl(bugun, 'g:uye-girisi', secim: TikSecimi.bugunluk, baslik: 'Üye girişi');
        await ortam.esitleyici.gunYaptimKuyrugaAl(bugun, 'g:ozgecmis', secim: TikSecimi.tamamen, baslik: 'Özgeçmiş taslağı');
        ortam.api.gunYazmaHatasi = 409;
        ortam.api.beyinYazmaKodlari = [409];
        await ortam.esitleyici.gonder();
      });
      await uygulamayiAc(tester);
      await profilAc(tester);
      await tester.tap(find.byKey(const ValueKey('profil-kuyruk')));
      await yerles(tester);

      for (final ad in [
        'Bugüne alma: Üye girişi (2026-10-31)',
        'Bugün\'den çıkarma: Üye girişi (2026-10-31)',
        'Görev ekleme: Afiş',
        'Bugünlük kapatma: Üye girişi (2026-10-31)',
        'Görevi bitirme: Özgeçmiş taslağı (2026-10-31)',
      ]) {
        expect(find.text(ad, skipOffstage: false), findsOneWidget, reason: ad);
      }
    });

    testWidgets('a write the server took without a clear answer (202) waits in the queue as "Dikkat" until it is read and dismissed', (tester) async {
      await tester.runAsync(() async {
        await gorevEkleKoy(ortam.db, baslik: 'Belirsiz görev', proje: 'kitap-kulubu');
        ortam.api.beyinYazmaKodlari = [202];
        ortam.api.beyinYazmaGovdesi = {'belirsiz': true, 'ayrinti': 'Beyin zamanında cevap vermedi; yazılmış olabilir.'};
        await ortam.esitleyici.gonder();
      });
      await uygulamayiAc(tester);
      await profilAc(tester);

      expect(find.text('0 bekleyen, 1 uyarı'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profil-kuyruk')));
      await yerles(tester);
      expect(find.text('Dikkat: 1 kayıt'), findsOneWidget);
      expect(find.textContaining('yazılmış olabilir'), findsOneWidget);

      await tester.tap(find.textContaining('Tamam'));
      await yerles(tester);
      expect(find.text('Dikkat: 1 kayıt'), findsNothing);
      expect(await tester.runAsync(ortam.esitleyici.uyarilar), isEmpty);
    });

    testWidgets('sign-out asks first and says how many unsent entries would be lost', (tester) async {
      ortam.api.cevrimdisi = true;
      await uygulamayiAc(tester);
      await tester.runAsync(() => ortam.esitleyici.gunYaptimKuyrugaAl(DateTime.utc(2026, 10, 31), 'm:aa11bb'));
      await profilAc(tester);

      await tester.tap(find.byKey(const ValueKey('profil-cikis')));
      await yerles(tester);

      expect(find.text('Çıkış yapılsın mı?'), findsOneWidget);
      expect(find.textContaining('1 kayıt henüz gönderilmedi'), findsOneWidget);
      expect(auth.girisYapildi, isTrue, reason: 'nothing happens until the person confirms');
    });
  });

  testWidgets('Alışkanlıklar is a tab of its own: the list shows there with the top bar', (tester) async {
    await uygulamayiAc(tester);

    await sekme(tester, 'Alışkanlıklar');

    expect(find.text('Su iç'), findsOneWidget);
    expect(find.byTooltip('Profil'), findsOneWidget);
  });

  testWidgets('the + of Alışkanlıklar opens the new habit form as a bottom sheet; the old shelf address opens the habit', (tester) async {
    await uygulamayiAc(tester);
    await sekme(tester, 'Alışkanlıklar');

    await tester.tap(find.byTooltip('Yeni alışkanlık'));
    await tester.pumpAndSettle();
    expect(find.text('Yeni alışkanlık'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.byTooltip('Kapat'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    router.push('/aliskanlik/a1/raf');
    await bekle(tester);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Diğer işlemler'), findsOneWidget);
    expect(router.state.uri.path, '/aliskanlik/a1');
  });
}
