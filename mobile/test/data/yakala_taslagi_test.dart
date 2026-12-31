import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/models/yakala_girdisi.dart';
import 'package:kafamdakiler/data/repositories/yakala_taslagi.dart';
import 'package:kafamdakiler/data/services/fotograf_deposu.dart';

import '../test_destek.dart';

/// What is in the capture box (K-0047/m05): kept on the phone, and added to by the share menu, never written over.
void main() {
  late TestOrtami ortam;

  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  /// A new one is the app opened again: it has only what the phone kept.
  YakalaTaslagi ac() => YakalaTaslagi(db: ortam.db, fotograflar: FotografDeposu(klasor: () async => ortam.fotografKlasoru));

  File dosya(String ad, [int boyut = 4]) => File('${ortam.fotografKlasoru.path}/$ad')..writeAsBytesSync(List.filled(boyut, 1));

  test('the words, the switch and a copy of the photo come back after the app is closed', () async {
    final taslak = ac();
    final secilen = dosya('secilen.jpg');
    taslak
      ..metinYaz('yarım kal')
      ..metinYaz('yarım kalan')
      ..claudeYaz(false);
    expect(await taslak.fotografKoy(secilen.path), isNull);
    await taslak.yazildi();
    secilen.deleteSync(); // the picker's temporary file goes

    final sonra = ac();
    await sonra.yukle();

    expect((sonra.metin, sonra.claudeBaksin), ('yarım kalan', false));
    expect(File(sonra.fotografYolu!).existsSync(), isTrue);
  });

  test('a new box is empty with the switch on; after a save nothing is kept', () async {
    final taslak = ac();
    await taslak.yukle();
    expect((taslak.metin, taslak.claudeBaksin, taslak.fotografYolu), ('', true, null));

    taslak
      ..metinYaz('bir şey')
      ..claudeYaz(false);
    await taslak.temizle();

    expect((taslak.metin, taslak.claudeBaksin), ('', true));
    expect(await ortam.db.select(ortam.db.ayarKayitlari).get(), isEmpty);
  });

  test('what is typed before the kept box is read wins over it', () async {
    final once = ac()..metinYaz('eski');
    await once.yazildi();

    final sonra = ac();
    final okuma = sonra.yukle();
    sonra.metinYaz('yeni yazılan');
    await okuma;

    expect(sonra.metin, 'yeni yazılan');
  });

  test('shared words go after what is being written and the box is asked to take the keyboard', () async {
    final once = ac()..metinYaz('yarım  ');
    await once.yazildi();

    // Shared into a closed app: the kept words are read first.
    final taslak = ac();
    await taslak.paylasilan(const YakalaGirdisi(metin: 'https://ornek.example/yazi'));

    expect(taslak.metin, 'yarım\nhttps://ornek.example/yazi');
    expect(taslak.odakIstegi, 1);
    expect(taslak.uyariyiAl(), isNull);
  });

  test('the shortcut brings nothing and changes nothing', () async {
    final taslak = ac()..metinYaz('yarım');

    await taslak.paylasilan(const YakalaGirdisi());

    expect(taslak.metin, 'yarım');
    expect(taslak.odakIstegi, 1);
  });

  test('a shared photo goes only into an empty place; more than one is said', () async {
    final taslak = ac();
    await taslak.paylasilan(YakalaGirdisi(fotografYolu: dosya('bir.jpg').path, cokluGorsel: true));
    final ilk = taslak.fotografYolu;
    expect(ilk, isNotNull);
    expect(taslak.uyariyiAl(), 'Birden çok görsel paylaşıldı; yalnız ilki alındı.');
    expect(taslak.uyariyiAl(), isNull, reason: 'said once');

    await taslak.paylasilan(YakalaGirdisi(fotografYolu: dosya('iki.jpg').path));

    expect(taslak.fotografYolu, ilk);
    expect(taslak.uyariyiAl(), 'Kutuda zaten bir fotoğraf var; paylaşılan görsel alınmadı.');
  });

  test('a photo over 10 MB is not taken, and an unreadable shared one is said', () async {
    final taslak = ac();
    final buyuk = dosya('buyuk.jpg', YakalaTaslagi.enBuyukFotograf + 1);

    expect(await taslak.fotografKoy(buyuk.path), 'Fotoğraf en çok 10 MB olabilir.');
    await taslak.paylasilan(YakalaGirdisi(metin: 'not', fotografYolu: '${ortam.fotografKlasoru.path}/yok.jpg'));

    expect(taslak.fotografYolu, isNull);
    expect(taslak.metin, 'not', reason: 'the words are kept');
    expect(taslak.uyariyiAl(), 'Paylaşılan görsel okunamadı.');
  });
}
