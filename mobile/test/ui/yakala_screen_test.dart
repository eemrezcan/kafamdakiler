import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/config/app_theme.dart';
import 'package:kafamdakiler/data/models/eylem.dart';
import 'package:kafamdakiler/data/models/ben.dart';
import 'package:kafamdakiler/data/models/yakala_girdisi.dart';
import 'package:kafamdakiler/data/models/yakalama.dart';
import 'package:kafamdakiler/data/repositories/kullanici_repository.dart';
import 'package:kafamdakiler/data/repositories/yakala_taslagi.dart';
import 'package:kafamdakiler/data/services/dikte_servisi.dart';
import 'package:kafamdakiler/data/services/fotograf_deposu.dart';
import 'package:kafamdakiler/ui/oneriler/oneri_view_model.dart';
import 'package:kafamdakiler/ui/yakala/yakala_screen.dart';
import 'package:kafamdakiler/ui/yakala/yakala_view_model.dart';
import 'package:provider/provider.dart';

import '../ekran_goruntusu.dart';
import '../test_destek.dart';

/// The microphone of the tests: says what the test tells it to.
class SahteDikte implements DikteServisi {
  DikteHazirlik hazirlik = DikteHazirlik.hazir;
  void Function(String, bool)? sonuc;
  void Function()? durdu;
  void Function(String)? hata;
  int durdurulma = 0;

  @override
  Future<DikteHazirlik> hazirla() async => hazirlik;

  @override
  Future<void> dinle({
    required void Function(String metin, bool son) onSonuc,
    required void Function() onDurdu,
    required void Function(String kod) onHata,
  }) async {
    sonuc = onSonuc;
    durdu = onDurdu;
    hata = onHata;
  }

  @override
  Future<void> durdur() async => durdurulma++;
}

Yakalama _kayit(
  String id, {
  String? metin,
  YakalamaDurumu durum = YakalamaDurumu.bekliyor,
  YakalamaOkumasi okuma = YakalamaOkumasi.okundu,
  bool claudeBaksin = true,
  String? fotografId,
  int once = 0,
}) =>
    Yakalama(
      id: id,
      metin: metin ?? id,
      fotografId: fotografId,
      durum: durum,
      okuma: okuma,
      claudeBaksin: claudeBaksin,
      yakalandiAt: sabitAn.subtract(Duration(minutes: once)),
      olusturulma: sabitAn,
      islendiAt: durum == YakalamaDurumu.islendi ? sabitAn : null,
    );

void main() {
  late SahteApi api;
  late TestOrtami ortam;
  late SahteDikte dikte;
  late YakalaTaslagi taslak;
  late YakalaViewModel vm;
  late KullaniciRepository kullanici;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await ekranHazirla();
  });
  setUp(() {
    api = SahteApi();
    ortam = TestOrtami(api: api);
    dikte = SahteDikte();
    taslak = YakalaTaslagi(db: ortam.db, fotograflar: FotografDeposu(klasor: () async => ortam.fotografKlasoru));
  });
  tearDown(() async => ortam.kapat());

  /// Real time for drift and the queue, then frames; messages and dialogs slide in.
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
    bool cevrimdisi = false,
    Size boyut = const Size(400, 900),
    double yaziOlcegi = 1,
    ThemeData? tema,
    double klavye = 0,
    Future<String?> Function(ImageSource)? fotografSecici,
    Duration tazeleme = const Duration(seconds: 8),
  }) async {
    tester.view.physicalSize = boyut;
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = FakeViewPadding(bottom: klavye);
    addTearDown(tester.view.reset);
    api.ben_ = Ben(id: 'u', email: 'x@y.z', roller: [rol], izinler: izinler);
    kullanici = KullaniciRepository(api: api, db: ortam.db);
    await tester.runAsync(kullanici.yukle);
    if (cevrimdisi) api.cevrimdisi = true;
    final oneriler = OneriViewModel(
      repo: ortam.eylemler,
      esitleyici: ortam.esitleyici,
      okuyabilir: () => kullanici.izinVar('eylem.oku'),
      onaylayabilir: () => kullanici.izinVar('eylem.onayla'),
    );
    vm = YakalaViewModel(
      repo: ortam.yakalamalar,
      esitleyici: ortam.esitleyici,
      taslak: taslak,
      oneriler: oneriler,
      okuyabilir: () => kullanici.izinVar('yakalama.oku'),
      yazabilir: () => kullanici.izinVar('yakalama.yaz'),
      dikte: dikte,
      tazelemeAraligi: tazeleme,
    );
    await tester.pumpWidget(testSarmalayici(
      ortam,
      kullanici,
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => oneriler, lazy: false),
          ChangeNotifierProvider(create: (_) => vm, lazy: false),
        ],
        child: MaterialApp(
          theme: tema ?? AppTheme.light,
          debugShowCheckedModeBanner: false,
          locale: const Locale('tr'),
          supportedLocales: const [Locale('tr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(yaziOlcegi)),
            child: child!,
          ),
          home: EkranSarmalayici(child: YakalaScreen(viewModel: vm, fotografSecici: fotografSecici ?? (_) async => null)),
        ),
      ),
    ));
    await bekle(tester);
  }

  Finder anahtar(String k) => find.byKey(ValueKey(k));
  TextField kutu(WidgetTester tester) => tester.widget<TextField>(anahtar('yakala-metin'));
  String kutudaki(WidgetTester tester) => kutu(tester).controller!.text;

  Future<void> bas(WidgetTester tester, Finder ne) async {
    await tester.ensureVisible(ne);
    await tester.pump();
    await tester.tap(ne);
    await bekle(tester);
  }

  Future<void> yaz(WidgetTester tester, String metin) async {
    await tester.enterText(anahtar('yakala-metin'), metin);
    await tester.pump();
  }

  Future<List<dynamic>> kuyruk(WidgetTester tester) async => (await tester.runAsync(ortam.esitleyici.bekleyenler))!;

  File fotografDosyasi([String ad = 'secilen.jpg']) => File('${ortam.fotografKlasoru.path}/$ad')
    ..writeAsBytesSync(base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));

  group('saving', () {
    testWidgets('offline it is kept on the phone, says "gönderilecek" and goes once when the connection is back', (tester) async {
      await goster(tester, cevrimdisi: true);
      await yaz(tester, 'süt al');

      await bas(tester, anahtar('yakala-kaydet'));

      expect(kutudaki(tester), '');
      expect(find.text('Kaydedildi'), findsOneWidget);
      expect(find.text('süt al'), findsOneWidget);
      expect(find.text('gönderilecek'), findsOneWidget);
      expect(await kuyruk(tester), hasLength(1));

      api.cevrimdisi = false;
      await tester.runAsync(ortam.esitleyici.gonder);
      await tester.runAsync(ortam.esitleyici.gonder);
      await bekle(tester);

      expect(api.yazilanYakalamalar.map((y) => (y.metin, y.claudeBaksin)), [('süt al', true)]);
      expect(find.text('süt al'), findsOneWidget);
      expect(find.text('gönderilecek'), findsNothing);
      expect(find.text('Claude okuyor'), findsOneWidget);
      vm.onde = false;
    });

    testWidgets('with "Claude baksın" off it is sent so, and the switch is on again afterwards', (tester) async {
      await goster(tester);
      await yaz(tester, 'kendime not');
      await bas(tester, anahtar('yakala-claude'));
      expect(taslak.claudeBaksin, isFalse);

      await bas(tester, anahtar('yakala-kaydet'));

      expect(api.yazilanYakalamalar.single.claudeBaksin, isFalse);
      expect(find.text('Claude\'a gitmedi'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    });

    testWidgets('an empty box and a text over 5000 characters are refused with a sentence', (tester) async {
      await goster(tester);

      await bas(tester, anahtar('yakala-kaydet'));
      expect(find.text('Yazı ya da fotoğraf ekle.'), findsOneWidget);

      await yaz(tester, 'a' * 5001);
      expect(find.text('5001 / 5000'), findsOneWidget);
      await bas(tester, anahtar('yakala-kaydet'));
      expect(find.text('Metin en çok 5000 karakter olabilir.'), findsOneWidget);
      expect(kutudaki(tester).length, 5001, reason: 'nothing typed is lost');
      expect(await kuyruk(tester), isEmpty);
    });

    testWidgets('two presses save one capture', (tester) async {
      await goster(tester, cevrimdisi: true);
      await yaz(tester, 'bir kez');

      await tester.tap(anahtar('yakala-kaydet'));
      await tester.tap(anahtar('yakala-kaydet'), warnIfMissed: false);
      await bekle(tester);

      expect(await kuyruk(tester), hasLength(1));
    });

    testWidgets('a photo from the gallery is shown, kept offline and uploaded once', (tester) async {
      final dosya = fotografDosyasi();
      ImageSource? istenen;
      await goster(tester, cevrimdisi: true, fotografSecici: (k) async {
        istenen = k;
        return dosya.path;
      });

      await bas(tester, anahtar('yakala-foto'));
      await bas(tester, anahtar('foto-galeri'));
      await bekle(tester);
      expect(istenen, ImageSource.gallery);
      expect(anahtar('kutu-foto'), findsOneWidget);

      await bas(tester, anahtar('yakala-kaydet'));
      expect(anahtar('kutu-foto'), findsNothing);
      expect(anahtar('yakalama-foto'), findsOneWidget);
      expect(api.yuklenenDosyalar, isEmpty);

      api.cevrimdisi = false;
      api.sunucuHatasi = 503;
      await tester.runAsync(ortam.esitleyici.gonder);
      api.sunucuHatasi = null;
      await tester.runAsync(ortam.esitleyici.gonder);
      await tester.runAsync(ortam.esitleyici.gonder);
      await bekle(tester);

      expect(api.yazilanYakalamalar.single.fotografId, 'f1');
      expect(api.yuklenenDosyalar, hasLength(1));
      vm.onde = false;
    });

    testWidgets('a refused camera permission is said and writing goes on', (tester) async {
      await goster(tester, fotografSecici: (_) async => throw PlatformException(code: 'camera_access_denied'));

      await bas(tester, anahtar('yakala-foto'));
      await bas(tester, anahtar('foto-kamera'));

      expect(find.textContaining('Kamera izni verilmedi.'), findsOneWidget);
      await yaz(tester, 'yine de yazdım');
      await bas(tester, anahtar('yakala-kaydet'));
      expect(api.yazilanYakalamalar.single.metin, 'yine de yazdım');
      vm.onde = false;
    });
  });

  group('dictation (K-0047/m04)', () {
    testWidgets('the words are added to what is written; typing stops the listening', (tester) async {
      await goster(tester);
      await yaz(tester, 'Yarın');

      await bas(tester, anahtar('yakala-dikte'));
      expect(find.text('Dinliyorum… konuşmayı bitirince durur.'), findsOneWidget);
      expect(find.text('Durdur'), findsOneWidget);

      dikte.sonuc!('rapor', false);
      dikte.sonuc!('raporu gönder', true);
      await tester.pump();
      expect(kutudaki(tester), 'Yarın raporu gönder');

      await yaz(tester, 'elle düzeltildi');
      dikte.sonuc!('geç gelen söz', true);
      await tester.pump();

      expect(kutudaki(tester), 'elle düzeltildi');
      expect(dikte.durdurulma, 1);
      expect(find.text('Dikte'), findsOneWidget);
    });

    testWidgets('a missing Turkish pack is said in words, not as a code, and goes when typing starts', (tester) async {
      await goster(tester);

      await bas(tester, anahtar('yakala-dikte'));
      dikte.hata!('error_language_unavailable');
      await tester.pump();

      expect(find.textContaining('ses tanıma Türkçe bilmiyor'), findsOneWidget);
      expect(find.textContaining('error_'), findsNothing);
      await yaz(tester, 'elle');
      await tester.pump();
      expect(find.textContaining('ses tanıma Türkçe bilmiyor'), findsNothing);
      await bas(tester, anahtar('yakala-kaydet'));
      expect(api.yazilanYakalamalar.single.metin, 'elle');
      vm.onde = false;
    });

    testWidgets('a refused microphone is said and the text can still be saved', (tester) async {
      dikte.hazirlik = DikteHazirlik.izinYok;
      await goster(tester);

      await bas(tester, anahtar('yakala-dikte'));

      expect(find.textContaining('Mikrofon izni verilmedi.'), findsOneWidget);
      await yaz(tester, 'elle');
      await bas(tester, anahtar('yakala-kaydet'));
      expect(api.yazilanYakalamalar.single.metin, 'elle');
      vm.onde = false;
    });
  });

  group('the list', () {
    setUp(() {
      api.yakalamalar = [
        _kayit('beyinde', durum: YakalamaDurumu.beyneGitti, once: 1),
        _kayit('okunmadi', okuma: YakalamaOkumasi.okunamadi, once: 2),
        _kayit('kapali', okuma: YakalamaOkumasi.kapali, claudeBaksin: false, once: 3),
        _kayit('bitti', durum: YakalamaDurumu.islendi, once: 4),
      ];
    });

    testWidgets('each row says where it is; one that went to the brain cannot be changed', (tester) async {
      await goster(tester, boyut: const Size(400, 1400));

      expect(find.text('Beyne gitti'), findsOneWidget);
      expect(find.text('Okunamadı'), findsOneWidget);
      expect(find.text('Claude\'a gitmedi'), findsOneWidget);
      expect(anahtar('duzenle-beyinde'), findsNothing);
      expect(anahtar('sil-beyinde'), findsNothing);
      expect(anahtar('duzenle-kapali'), findsOneWidget);
      expect(find.text('bitti'), findsNothing, reason: 'the finished ones are folded');
      expect(find.text('İşlenenler (1)'), findsOneWidget);
    });

    testWidgets('"Yeniden dene" asks for another reading', (tester) async {
      await goster(tester, boyut: const Size(400, 1400));

      await bas(tester, anahtar('yeniden-oku-okunmadi'));

      expect(api.cagrilar, contains('yakalamaYenidenOku:okunmadi'));
      expect(find.text('Claude okuyor'), findsOneWidget);
      vm.onde = false;
    });

    testWidgets('a finished one comes back with "Geri koy"', (tester) async {
      await goster(tester, boyut: const Size(400, 1400));

      await bas(tester, anahtar('islenenler'));
      await bas(tester, anahtar('geri-koy-bitti'));

      expect(api.cagrilar, contains('yakalamaGeriKoy:bitti'));
      expect(find.text('Geri kondu'), findsOneWidget);
      expect(find.text('İşlenenler (1)'), findsNothing);
      expect(anahtar('duzenle-bitti'), findsOneWidget);
    });

    testWidgets('"Düzenle" changes the words and the switch; an emptied one is refused', (tester) async {
      await goster(tester, boyut: const Size(400, 1400));

      await bas(tester, anahtar('duzenle-kapali'));
      // The field is a node of its own for a screen reader, not the whole card.
      final alan = tester.getSemantics(anahtar('duzenle-metin'));
      expect(alan.rect.height, lessThanOrEqualTo(tester.getSize(anahtar('duzenle-metin')).height + 1));
      await tester.enterText(anahtar('duzenle-metin'), '  ');
      await bas(tester, anahtar('duzenle-kaydet'));
      expect(find.text('Yazı ya da fotoğraf ekle.'), findsOneWidget);

      await tester.enterText(anahtar('duzenle-metin'), 'yeni hali');
      await bas(tester, anahtar('duzenle-kaydet'));

      expect((api.yazilanYakalamalar.single.metin, api.yazilanYakalamalar.single.claudeBaksin), ('yeni hali', false));
      expect(find.text('yeni hali'), findsOneWidget);
      expect(anahtar('duzenle-metin'), findsNothing);
    });

    testWidgets('"Sil" asks first', (tester) async {
      await goster(tester, boyut: const Size(400, 1400));

      await bas(tester, anahtar('sil-kapali'));
      expect(find.text('Bu yakalama silinsin mi?'), findsOneWidget);
      await bas(tester, find.text('Vazgeç'));
      expect(api.silinenYakalamalar, isEmpty);

      await bas(tester, anahtar('sil-kapali'));
      await bas(tester, anahtar('sil-onay'));

      expect(api.silinenYakalamalar, ['kapali']);
      expect(find.text('kapali'), findsNothing);
      expect(find.text('Silindi'), findsOneWidget);
    });

    testWidgets('offline, deleting one that never left takes it out of the queue', (tester) async {
      api.yakalamalar = [];
      await goster(tester, cevrimdisi: true);
      await yaz(tester, 'vazgeçeceğim');
      await bas(tester, anahtar('yakala-kaydet'));

      await bas(tester, find.widgetWithText(TextButton, 'Sil'));
      await bas(tester, anahtar('sil-onay'));

      expect(await kuyruk(tester), isEmpty);
      expect(find.text('vazgeçeceğim'), findsNothing);
    });

    testWidgets('the box is on top and the list under it, newest first', (tester) async {
      api.yakalamalar = [_kayit('yeni', once: 1), _kayit('eski', once: 2)];
      await goster(tester);
      double ust(Finder ne) => tester.getTopLeft(ne).dy;

      expect(ust(anahtar('yakala-metin')), lessThan(ust(find.text('yeni'))));
      expect(ust(find.text('yeni')), lessThan(ust(find.text('eski'))));
    });

    testWidgets('a long text is folded until "Tümünü gör"', (tester) async {
      api.yakalamalar = [_kayit('uzun', metin: List.filled(12, 'satır').join('\n'))];
      await goster(tester);
      Text metin() => tester.widget<Text>(find.textContaining('satır'));

      expect(metin().maxLines, 4);
      await bas(tester, find.text('Tümünü gör'));
      expect(metin().maxLines, isNull);
    });

    testWidgets('empty, offline and failed reads say which they are', (tester) async {
      api.yakalamalar = [];
      await goster(tester);
      expect(find.text('Burada bekleyen yakalama yok.'), findsOneWidget);
      expect(find.text('Aklına geleni yukarıya yaz ya da fotoğrafını ekle.'), findsOneWidget);

      api.cevrimdisi = true;
      await tester.runAsync(vm.yukle);
      await bekle(tester);
      expect(find.text('Çevrimdışısın; son okunan yakalamalar gösteriliyor.'), findsOneWidget);

      api
        ..cevrimdisi = false
        ..sunucuHatasi = 500;
      await tester.runAsync(vm.yukle);
      await bekle(tester);
      expect(find.textContaining('Sunucu hata verdi (500)'), findsWidgets);
      expect(find.text('Burada bekleyen yakalama yok.'), findsNothing);
    });

    testWidgets('while Claude reads the list is read again, and not once the screen is left', (tester) async {
      api.yakalamalar = [_kayit('yeni', okuma: YakalamaOkumasi.bekliyor)];
      await goster(tester, tazeleme: const Duration(seconds: 2));
      expect(find.text('Claude okuyor'), findsOneWidget);

      api.yakalamalar = [_kayit('yeni')];
      api.eylemler = [ornekEylem(id: 'o', yakalamaId: 'yeni')];
      await tester.pump(const Duration(seconds: 2));
      await bekle(tester);

      expect(find.text('Claude okuyor'), findsNothing);
      expect(find.text('1 öneri'), findsOneWidget);
      api.cagrilar.clear();
      await tester.pump(const Duration(seconds: 10));
      await bekle(tester);
      expect(api.cagrilar, isEmpty, reason: 'nothing left to wait for');
    });
  });

  group('suggestions under their capture', () {
    setUp(() {
      api.yakalamalar = [_kayit('y1', metin: 'yarın 10 da dişçi')];
      api.eylemler = [ornekEylem(id: 'o1', ozet: 'Dişçi', yakalamaId: 'y1')];
    });

    testWidgets('open with "1 öneri"; "Kur" sets it up and offers "Geri al"', (tester) async {
      await goster(tester, boyut: const Size(400, 1400));
      expect(anahtar('oneri-kur-o1'), findsNothing);

      await bas(tester, find.text('1 öneri'));
      await bas(tester, anahtar('oneri-kur-o1'));

      expect(api.cagrilar, contains('eylemUygula:o1'));
      expect(find.textContaining('Kuruldu: Dişçi'), findsOneWidget);
      expect(find.text('1 öneri'), findsNothing);

      await bas(tester, find.text('Geri al'));
      expect(api.cagrilar, contains('eylemGeriAl:o1'));
      expect(find.text('Geri alındı'), findsOneWidget);
    });

    testWidgets('offline "Yoksay" waits in the queue and the card goes at once', (tester) async {
      await goster(tester, boyut: const Size(400, 1400));
      await bas(tester, find.text('1 öneri'));
      api.cevrimdisi = true;

      await bas(tester, anahtar('oneri-yoksay-o1'));

      expect(find.text('Yoksayıldı'), findsOneWidget);
      expect(anahtar('oneri-yoksay-o1'), findsNothing);
      expect((await kuyruk(tester)).single.hedefId, 'o1');
    });

    testWidgets('one that could not be set up says why, on its row', (tester) async {
      api.eylemler = [
        ornekEylem(id: 'h', ozet: 'Dişçi', yakalamaId: 'y1', durum: EylemDurumu.hatali, hataMesaji: 'Takvim bağlı değil.', yenidenDenenir: true),
      ];
      await goster(tester, boyut: const Size(400, 1400));

      expect(find.textContaining('Kurulamadı: ', findRichText: true), findsOneWidget);
      expect(find.text('Takvim bağlı değil.'), findsOneWidget);
      expect(find.text('Metni düzenlersen yeniden okunur.'), findsOneWidget);

      await bas(tester, anahtar('kurulamadi-dene-h'));
      expect(api.cagrilar, contains('eylemUygula:h'));
    });

    testWidgets('the Asistan without "eylem.onayla" sees them with no button; without the write permission, no box', (tester) async {
      await goster(tester, rol: 'Asistan', izinler: ['yakalama.oku', 'eylem.oku'], boyut: const Size(400, 1400));

      expect(anahtar('yakala-metin'), findsNothing);
      expect(anahtar('duzenle-y1'), findsNothing);
      expect(anahtar('sil-y1'), findsNothing);
      await bas(tester, find.text('1 öneri'));
      expect(find.text('Dişçi'), findsOneWidget);
      expect(find.text('Kur'), findsNothing);
      expect(find.text('Yoksay'), findsNothing);
    });
  });

  group('from outside', () {
    testWidgets('what is shared is added after what is being written, and the box takes the keyboard', (tester) async {
      await goster(tester);
      await yaz(tester, 'yarım');

      await tester.runAsync(() => taslak.paylasilan(const YakalaGirdisi(metin: 'https://ornek.example/yazi')));
      await bekle(tester);

      expect(kutudaki(tester), 'yarım\nhttps://ornek.example/yazi');
      expect(kutu(tester).focusNode!.hasFocus, isTrue);
    });
  });

  testWidgets('pictures: the empty screen and a phone-sized one with a row waiting to be sent', (tester) async {
    await goster(tester, boyut: const Size(390, 844));
    await ekranGoruntusu(tester, 'yakala-bos');

    api.cevrimdisi = true;
    await yaz(tester, 'Pazartesi raporu teslim et');
    await bas(tester, anahtar('yakala-kaydet'));
    await yaz(tester, 'yarım kalan bir not');
    await ekranGoruntusu(tester, 'yakala-cevrimdisi');
  });

  group('fits', () {
    void doldur() {
      api.yakalamalar = [
        _kayit('y1', metin: 'Uzunca bir not: yarın saat onda dişçiye gidilecek, sonrasında eczaneye uğranacak.'),
        _kayit('y2', okuma: YakalamaOkumasi.okunamadi, once: 2),
        _kayit('bitti', durum: YakalamaDurumu.islendi, once: 4),
      ];
      api.eylemler = [
        ornekEylem(id: 'o1', ozet: 'Dişçi randevusu için yarın sabah hatırlatıcı', yakalamaId: 'y1', guven: 0.4),
        ornekEylem(id: 'h', ozet: 'Eczaneye uğra', yakalamaId: 'y1', durum: EylemDurumu.hatali, hataMesaji: 'Gün geçmişte.', yenidenDenenir: true),
      ];
    }

    for (final ad in ['light', 'dark']) {
      // Built inside the test: the theme asks for its fonts.
      ThemeData temasi() => ad == 'dark' ? AppTheme.dark : AppTheme.light;

      testWidgets('a small screen with large text and the keyboard open, $ad: nothing overflows', (tester) async {
        doldur();
        final dosya = fotografDosyasi();
        await goster(tester,
            boyut: const Size(320, 568), yaziOlcegi: 2, tema: temasi(), klavye: 250, fotografSecici: (_) async => dosya.path);
        await yaz(tester, 'Klavye açıkken yazılan birkaç satır\nikinci satır\nüçüncü satır');
        await tester.runAsync(() => taslak.fotografKoy(dosya.path));
        await bekle(tester);

        await ekranGoruntusu(tester, 'yakala-kucuk-$ad-1');
        await bas(tester, find.text('1 öneri'));
        await bas(tester, anahtar('oneri-duzelt-o1'));
        await ekranGoruntusu(tester, 'yakala-kucuk-$ad-2');
        await bas(tester, anahtar('duzenle-y2'));
        await ekranGoruntusu(tester, 'yakala-kucuk-$ad-3');
        await bas(tester, anahtar('islenenler'));
        await bas(tester, anahtar('geri-koy-bitti'));

        // An overflow anywhere would have failed the test.
        expect(tester.takeException(), isNull);
      });

      testWidgets('every touch target is at least 48, $ad', (tester) async {
        final tutamac = tester.ensureSemantics();
        doldur();
        // Tall enough that nothing is scrolled half under the app bar, where the guideline would measure what is left of it.
        await goster(tester, boyut: const Size(400, 2600), tema: temasi());
        await ekranGoruntusu(tester, 'yakala-$ad-kapali');
        await bas(tester, find.text('1 öneri'));
        await bas(tester, anahtar('oneri-duzelt-o1'));
        await bas(tester, anahtar('islenenler'));
        await ekranGoruntusu(tester, 'yakala-$ad-acik');

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        tutamac.dispose();
      });
    }
  });
}
