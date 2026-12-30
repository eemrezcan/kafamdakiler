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
    await kuyrugaKoy(ortam.db, BekleyenTur.asistanGirdi, null, {
      'girdi': {'id': 'a1', 'metin': 'yarın fatura', 'kaynak': 'yazi'},
    });
    await kuyrugaKoy(ortam.db, BekleyenTur.asistanCevap, 'soru1', {'cevap': 'evet'});
    await gorevEkleKoy(ortam.db, baslik: 'Rapor', proje: 'okul');
  }

  test('entries with nowhere to go are passed over, the rest is sent and nothing is refused', () async {
    await eskiKayitlar();
    final yakalamalar = YakalamaRepository(api: ortam.api, db: ortam.db, esitleyici: ortam.esitleyici);
    await yakalamalar.yakala(metin: 'sonra gelen');

    expect(await ortam.esitleyici.gonder(), 7);

    expect(await ortam.esitleyici.bekleyenler(reddedilenler: true), isEmpty);
    // The inbox entries made no call; what has an address went out, in order.
    expect(ortam.api.asistanGirdileri.single.metin, 'yarın fatura');
    expect(ortam.api.asistanCevaplari, [('soru1', 'evet')]);
    expect(ortam.api.beyinYazimlari.single.yol, '/api/beyin/gorevler');
    expect(ortam.api.cagrilar.last, 'yakalamaOlustur');
    expect(ortam.api.cagrilar.where((c) => c.contains('gelen')), isEmpty);
  });

  test('offline they wait, and the profile sheet names each of them', () async {
    await eskiKayitlar();
    ortam.api.cevrimdisi = true;
    // The inbox and day plan entries need no network, so they leave the queue; the first that does stops the send.
    expect(await ortam.esitleyici.gonder(), 3);

    final vm = ProfilViewModel(repo: ortam.repo, esitleyici: ortam.esitleyici);
    addTearDown(vm.dispose);
    await vm.yukle();
    expect(vm.bekleyen, 3);
  });
}
