import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/repositories/hatirlatici_bildirim_yoneticisi.dart';
import 'package:kafamdakiler/data/services/bildirim_servisi.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

import '../test_destek.dart';

// The briefing on the phone (K2.7): the setting, and the notification joining the reminders' plan.

void main() {
  late TestOrtami ortam;

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  group('the setting', () {
    test('it starts as 06:30 on, and a written hour or "off" is read back', () async {
      expect((await ortam.brifing.ayar()).saatMetni, '06:30');
      await ortam.brifing.sunucuyaYaz(acik: true, saat: '07:15');
      expect((await ortam.brifing.ayar()).saatMetni, '07:15');
      await ortam.brifing.sunucuyaYaz(acik: false, saat: '07:15');
      expect((await ortam.brifing.ayar()).acik, isFalse);
    });

    test('an earlier version\'s hour stands until the server answers, and its "off" stays off', () async {
      Future<void> eski(String deger) => ortam.db
          .into(ortam.db.ayarKayitlari)
          .insertOnConflictUpdate(AyarKayitlariCompanion.insert(anahtar: 'brifing.saat', deger: deger));
      await eski('07:00');
      expect((await ortam.brifing.ayar()).saatMetni, '07:00');
      expect((await ortam.brifing.ayar()).bildirim, isTrue);

      await eski('kapali');
      expect((await ortam.brifing.ayar()).bildirim, isFalse);
      // The server's answer does not turn the notification back on.
      await ortam.brifing.sunucuyaYaz(acik: true, saat: '06:30');
      expect((await ortam.brifing.ayar()).bildirim, isFalse);
      await ortam.brifing.bildirimYaz(true);
      expect((await ortam.brifing.ayar()).bildirim, isTrue);
    });
  });

  test('signing out clears the setting', () async {
    await ortam.brifing.sunucuyaYaz(acik: true, saat: '07:00');
    await ortam.db.hepsiniTemizle();
    expect((await ortam.brifing.ayar()).saatMetni, '06:30');
  });

  group('the notification plan', () {
    late SahteBildirimServisi servis;
    var okuyabilir = true;

    HatirlaticiBildirimYoneticisi yoneticiOlustur({bool brifingli = true}) => HatirlaticiBildirimYoneticisi(
          repo: ortam.hatirlaticilar,
          esitleyici: ortam.esitleyici,
          servis: servis,
          yazabilir: () => true,
          brifing: brifingli ? ortam.brifing : null,
          brifingOkuyabilir: () => okuyabilir,
          // 2026-11-08 05:00 Istanbul.
          simdi: () => DateTime.utc(2026, 11, 8, 2),
        );

    setUp(() {
      servis = SahteBildirimServisi();
      okuyabilir = true;
    });

    test('the briefing joins the reminders in one plan, in time order', () async {
      ortam.api.hatirlaticilar = [ornekHatirlatici(id: 'a', baslik: 'Bir', sonrakiAn: DateTime.utc(2026, 11, 9, 6))];
      final yonetici = yoneticiOlustur();
      await yonetici.esitleVeKur();
      expect(servis.son.map((b) => b.baslik), ['Sabah brifingi', 'Bir']);
      expect(servis.son.first.an, DateTime.utc(2026, 11, 8, 3, 30));
    });

    test('changing the hour and planning again moves it; turning either switch off takes it out', () async {
      final yonetici = yoneticiOlustur();
      await yonetici.kur();
      expect(servis.son.single.an, DateTime.utc(2026, 11, 8, 3, 30));

      await ortam.brifing.sunucuyaYaz(acik: true, saat: '08:00');
      await yonetici.kur();
      expect(servis.son.single.an, DateTime.utc(2026, 11, 8, 5));

      await ortam.brifing.bildirimYaz(false);
      await yonetici.kur();
      expect(servis.son, isEmpty);

      await ortam.brifing.bildirimYaz(true);
      await ortam.brifing.sunucuyaYaz(acik: false, saat: '08:00');
      await yonetici.kur();
      expect(servis.son, isEmpty);
    });

    test('an hour changed on the web arrives with the next sync', () async {
      ortam.api.olcumCevaplari['/api/ayarlar/brifing'] = {'acik': true, 'saat': '09:15'};
      final yonetici = yoneticiOlustur();
      await yonetici.esitleVeKur();
      expect(servis.son.single.an, DateTime.utc(2026, 11, 8, 6, 15));
    });

    test('a user who may not read the briefing, or no briefing wired in, gets none', () async {
      okuyabilir = false;
      final yonetici = yoneticiOlustur();
      await yonetici.kur();
      expect(servis.son, isEmpty);

      final yalin = yoneticiOlustur(brifingli: false);
      okuyabilir = true;
      await yalin.kur();
      expect(servis.son, isEmpty);
    });

    test('a tap on the notification opens the briefing, not the reminders list', () async {
      final yonetici = yoneticiOlustur();
      var brifingAcildi = 0;
      var listeAcildi = 0;
      await yonetici.baslat(listeyiAc: () => listeAcildi++, brifingiAc: () => brifingAcildi++);
      servis.yanitla!(const BildirimYaniti(brifing: true));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(brifingAcildi, 1);
      expect(listeAcildi, 0);
      yonetici.durdur();
    });
  });
}
