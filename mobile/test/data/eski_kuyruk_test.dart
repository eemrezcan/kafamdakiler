import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/repositories/yakalama_repository.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/ui/profil/profil_view_model.dart';

import '../test_destek.dart';
import 'kuyruk_destek.dart';

// What an earlier version left in the phone's queue: it must neither hold up what comes after it nor crash the app.

void main() {
  late TestOrtami ortam;

  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Future<void> eskiKayitlar() async {
    await kuyrugaKoy(ortam.db, BekleyenTur.gelenIsle, 'kart', {'yol': 'x', 'baslik': 'x', 'etiketler': <String>[]});
    await kuyrugaKoy(ortam.db, BekleyenTur.gelenSil, 'kart', {});
    await kuyrugaKoy(ortam.db, BekleyenTur.eskiMaddeEkle, 'm1', {});
    await kuyrugaKoy(ortam.db, BekleyenTur.eskiAsistanGirdi, null, {
      'girdi': {'id': 'a1', 'metin': 'yarın fatura', 'kaynak': 'yazi'},
    });
    await kuyrugaKoy(ortam.db, BekleyenTur.eskiAsistanCevap, 'soru1', {'cevap': 'evet'});
    await gorevEkleKoy(ortam.db, baslik: 'Rapor', proje: 'okul');
  }

  test('entries with nowhere to go are passed over, the rest is sent', () async {
    await eskiKayitlar();
    final yakalamalar = YakalamaRepository(api: ortam.api, db: ortam.db, esitleyici: ortam.esitleyici);
    await yakalamalar.yakala(metin: 'sonra gelen');

    await ortam.esitleyici.gonder();

    expect(await ortam.esitleyici.bekleyenler(), isEmpty);
    expect(ortam.api.beyinYazimlari.single.yol, '/api/beyin/gorevler');
    expect(ortam.api.cagrilar.where((c) => c.contains('gelen') || c.contains('asistan')), isEmpty);
  });

  test('a note typed to the old assistant becomes a capture Claude does not read, and the person is told', () async {
    await eskiKayitlar();

    await ortam.esitleyici.gonder();

    final yakalama = ortam.api.yakalamalar.single;
    expect(yakalama.metin, 'yarın fatura');
    expect(yakalama.claudeBaksin, isFalse);
    final uyari = (await ortam.esitleyici.uyarilar()).single;
    expect(uyari.uyari, contains('Yakala\'ya kaydedildi: yarın fatura'));
    // The answer has no question to go to: it stays on the phone, with its words, until the person deletes it.
    final red = (await ortam.esitleyici.reddedilenler()).single;
    expect(red.tur, BekleyenTur.eskiAsistanCevap);
    expect(red.hata, contains('"evet"'));
  });

  test('its photo goes up with the capture and only then leaves the phone', () async {
    final klasor = Directory.systemTemp.createTempSync('eski_asistan');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final foto = File('${klasor.path}/a.jpg')..writeAsBytesSync([1, 2, 3]);
    await kuyrugaKoy(ortam.db, BekleyenTur.eskiAsistanGirdi, null, {
      'girdi': {'id': 'a2', 'kaynak': 'yazi'},
      'fotografYolu': foto.path,
    });

    await ortam.esitleyici.gonder();

    expect(ortam.api.yuklenenDosyalar, [foto.path]);
    expect(ortam.api.yakalamalar.single.fotografId, isNotNull);
    expect(foto.existsSync(), isFalse);
  });

  test('offline the note is moved at once and waits as a capture; the profile sheet names what waits', () async {
    await eskiKayitlar();
    ortam.api.cevrimdisi = true;
    await ortam.esitleyici.gonder();

    final turler = [for (final b in await ortam.esitleyici.bekleyenler()) b.tur];
    expect(turler, contains(BekleyenTur.yakalamaEkle));
    expect(turler, isNot(contains(BekleyenTur.eskiAsistanGirdi)));

    final vm = ProfilViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
    addTearDown(vm.dispose);
    await vm.yukle();
    expect(vm.uyarilar.single.baslik, 'Eski asistana yazdığın not');
  });
}
