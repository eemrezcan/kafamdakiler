import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/utils/oneri_duzeltme.dart';

import '../test_destek.dart';

/// "Düzelt" and the "set up" line: the web's `OneriDuzeltme` rules on the phone.
void main() {
  test('each kind has its own fields; an unknown one has none', () {
    (String?, String?, String?, String) alanlar(String tur, Map<String, dynamic> yuk) {
      final a = oneriAlanlari(ornekEylem(tur: tur, yuk: yuk));
      return (a.baslik, a.gun, a.saat, a.gunEtiketi);
    }

    expect(alanlar('hatirlatici-kur', {'baslik': 'A', 'gun': '2030-01-01', 'saat': '10:00:00'}), ('A', '2030-01-01', '10:00', 'Gün'));
    expect(alanlar('plan-ekle', {'metin': 'B'}), ('B', '', null, 'Gün'));
    expect(alanlar('gorev-ekle', {'baslik': 'C', 'bitis': '2030-02-01'}), ('C', '2030-02-01', null, 'Bitiş'));
    expect(alanlar('takvim-ekle', {'baslik': 'D', 'baslangic': '2030-01-01T09:30:00+03:00'}), ('D', '2030-01-01', '09:30', 'Gün'));
    expect(alanlar('takvim-tasi', {'tumGun': true, 'gun': '2030-01-01'}), (null, '2030-01-01', null, 'Gün'));
    expect(alanlar('gorev-kapat', {'gorev': 'x'}), (null, null, null, 'Gün'));
  });

  test('nothing changed sends no payload; a change is written under the kind\'s own name', () {
    final e = ornekEylem(yuk: {'baslik': 'A', 'gun': '2030-01-01', 'saat': '10:00:00'});
    expect(duzeltilmisYuk(e, baslik: 'A', gun: '2030-01-01', saat: '10:00'), isNull);
    expect(duzeltilmisYuk(e, baslik: ' Yeni ', saat: '11:15'), {'baslik': 'Yeni', 'gun': '2030-01-01', 'saat': '11:15:00'});
    expect(duzeltilmisYuk(e, saat: ''), {'baslik': 'A', 'gun': '2030-01-01'}, reason: 'an emptied field is taken out');

    expect(duzeltilmisYuk(ornekEylem(tur: 'plan-ekle', yuk: {'metin': 'B'}), baslik: 'C'), {'metin': 'C'});
    expect(duzeltilmisYuk(ornekEylem(tur: 'gorev-ekle', yuk: {'baslik': 'C'}), gun: '2030-03-01'), {'baslik': 'C', 'bitis': '2030-03-01'});
  });

  test('a moved event keeps its length and its offset', () {
    final e = ornekEylem(tur: 'takvim-ekle', yuk: {
      'baslik': 'D',
      'baslangic': '2030-01-01T23:30:00+03:00',
      'bitis': '2030-01-02T01:00:00+03:00',
    });
    final yeni = duzeltilmisYuk(e, gun: '2030-02-10', saat: '14:00')!;
    expect(yeni['baslangic'], '2030-02-10T14:00:00+03:00');
    expect(yeni['bitis'], '2030-02-10T15:30:00+03:00');

    final tumGun = ornekEylem(tur: 'takvim-tasi', yuk: {'tumGun': true, 'gun': '2030-01-30', 'bitisGunu': '2030-02-01'});
    expect(duzeltilmisYuk(tumGun, gun: '2030-03-01'), {'tumGun': true, 'gun': '2030-03-01', 'bitisGunu': '2030-03-03'});
  });

  test('an emptied time of an event goes as written, for the server to refuse', () {
    final e = ornekEylem(tur: 'takvim-ekle', yuk: {'baslik': 'D', 'baslangic': '2030-01-01T09:30:00+03:00'});
    expect(duzeltilmisYuk(e, saat: '')!['baslangic'], '2030-01-01T');
  });

  test('the "set up" line is the summary while it still holds, else it is made from the payload', () {
    final uyan = ornekEylem(ozet: 'A: 2030-01-01 10:00', yuk: {'baslik': 'A', 'gun': '2030-01-01', 'saat': '10:00:00'});
    expect(kurulanMetni(uyan), 'A: 1 Oca 2030 10:00');
    expect(kurulanMetni(uyan.copyWith(yuk: {'baslik': 'B', 'gun': '2030-01-02'})), 'B (2 Oca 2030)');
    expect(okunurMetin('kod 2030-13-45, son 2030-08-05'), 'kod 2030-13-45, son 5 Ağu 2030', reason: 'only a real day is rewritten');
    expect(kurulanMetni(ornekEylem(tur: 'gorev-kapat', ozet: 'Kapat', yuk: {})), 'Kapat');
  });
}
