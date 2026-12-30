import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/brifing.dart';
import 'package:kafamdakiler/data/repositories/hatirlatici_bildirim_yoneticisi.dart';
import 'package:kafamdakiler/data/services/bildirim_servisi.dart';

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
      await ortam.brifing.ayarYaz(const BrifingAyari(saat: 7, dakika: 15));
      expect((await ortam.brifing.ayar()).saatMetni, '07:15');
      await ortam.brifing.ayarYaz(const BrifingAyari(acik: false));
      expect((await ortam.brifing.ayar()).acik, isFalse);
    });
  });

  test('signing out clears the setting', () async {
    await ortam.brifing.ayarYaz(const BrifingAyari(saat: 7, dakika: 0));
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

    test('changing the hour and planning again moves it; turning it off takes it out', () async {
      final yonetici = yoneticiOlustur();
      await yonetici.kur();
      expect(servis.son.single.an, DateTime.utc(2026, 11, 8, 3, 30));

      await ortam.brifing.ayarYaz(const BrifingAyari(saat: 8, dakika: 0));
      await yonetici.kur();
      expect(servis.son.single.an, DateTime.utc(2026, 11, 8, 5));

      await ortam.brifing.ayarYaz(const BrifingAyari(acik: false));
      await yonetici.kur();
      expect(servis.son, isEmpty);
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
