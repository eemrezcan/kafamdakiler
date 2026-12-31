import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/yakala_girdisi.dart';
import '../services/database/app_database.dart';
import '../services/fotograf_deposu.dart';
import 'esitleyici.dart' show yerelDosyaSil;

/// What is in the capture box: it stays when the tab changes and when the app is closed (K-0047/m05), and what comes from
/// outside (the share menu) is added to it, never written over it.
///
/// Kept in the settings table of the phone. The text field writes with [metinYaz] without a notification; everything that
/// changes the box from elsewhere moves [disDegisim], and the field then reads [metin] again.
class YakalaTaslagi extends ChangeNotifier {
  YakalaTaslagi({required this._db, FotografDeposu? fotograflar}) : _fotograflar = fotograflar ?? FotografDeposu();

  static const _anahtar = 'yakala.taslak';

  /// The server takes photos up to this size.
  static const enBuyukFotograf = 10 * 1024 * 1024;
  static const fotografBuyuk = 'Fotoğraf en çok 10 MB olabilir.';

  final AppDatabase _db;
  final FotografDeposu _fotograflar;

  String _metin = '';
  String get metin => _metin;

  /// "Claude baksın" starts on (K-0047/m03).
  bool _claudeBaksin = true;
  bool get claudeBaksin => _claudeBaksin;

  String? _fotografYolu;
  String? get fotografYolu => _fotografYolu;

  /// Something the box wants said once (a shared photo that was not taken).
  String? _uyari;
  String? uyariyiAl() {
    final u = _uyari;
    _uyari = null;
    return u;
  }

  int _disDegisim = 0;
  int get disDegisim => _disDegisim;

  /// Moves when the box should take the keyboard: the tab was tapped, or something was shared into it.
  int _odakIstegi = 0;
  int get odakIstegi => _odakIstegi;

  Future<void>? _okuma;
  bool _dokunuldu = false;
  Future<void> _yazma = Future.value();

  /// Reads the kept box once. What was typed before the read ended wins over it.
  Future<void> yukle() => _okuma ??= _oku();

  Future<void> _oku() async {
    final satir = await (_db.select(_db.ayarKayitlari)..where((t) => t.anahtar.equals(_anahtar))).getSingleOrNull();
    if (satir == null || _dokunuldu) return;
    final veri = jsonDecode(satir.deger) as Map<String, dynamic>;
    _metin = veri['metin'] as String? ?? '';
    _claudeBaksin = veri['claudeBaksin'] as bool? ?? true;
    final yol = veri['fotografYolu'] as String?;
    _fotografYolu = yol != null && File(yol).existsSync() ? yol : null;
    _disDegisim++;
    notifyListeners();
  }

  /// The text field's own change.
  void metinYaz(String metin) {
    if (metin == _metin) return;
    _dokunuldu = true;
    _metin = metin;
    _sakla();
  }

  /// Text put into the box by something other than the field (dictation).
  void metinKoy(String metin) {
    if (metin == _metin) return;
    _dokunuldu = true;
    _metin = metin;
    _disDegisim++;
    _sakla();
    notifyListeners();
  }

  void claudeYaz(bool acik) {
    _dokunuldu = true;
    _claudeBaksin = acik;
    _sakla();
    notifyListeners();
  }

  /// Takes a copy of the picked file. Returns why it was not taken, or null.
  Future<String?> fotografKoy(String kaynak) async {
    final dosya = File(kaynak);
    if (await dosya.exists() && await dosya.length() > enBuyukFotograf) return fotografBuyuk;
    final kopya = await _fotograflar.kopyala(kaynak);
    _dokunuldu = true;
    yerelDosyaSil(_fotografYolu);
    _fotografYolu = kopya;
    _sakla();
    notifyListeners();
    return null;
  }

  void fotografKaldir() {
    _dokunuldu = true;
    yerelDosyaSil(_fotografYolu);
    _fotografYolu = null;
    _sakla();
    notifyListeners();
  }

  /// A share or a shortcut: the words go after what is being written, the photo only into an empty place.
  Future<void> paylasilan(YakalaGirdisi girdi) async {
    await yukle();
    final uyarilar = <String>[];
    final gelen = girdi.metin;
    if (gelen != null && gelen.isNotEmpty) metinKoy(_metin.trim().isEmpty ? gelen : '${_metin.trimRight()}\n$gelen');
    final yol = girdi.fotografYolu;
    if (yol != null) {
      if (_fotografYolu != null) {
        uyarilar.add('Kutuda zaten bir fotoğraf var; paylaşılan görsel alınmadı.');
      } else {
        try {
          final neden = await fotografKoy(yol);
          if (neden != null) uyarilar.add(neden);
        } on FileSystemException {
          uyarilar.add('Paylaşılan görsel okunamadı.');
        }
      }
      if (girdi.cokluGorsel) uyarilar.add('Birden çok görsel paylaşıldı; yalnız ilki alındı.');
    }
    _uyari = uyarilar.isEmpty ? null : uyarilar.join('\n');
    odakIste();
  }

  void odakIste() {
    _odakIstegi++;
    notifyListeners();
  }

  /// The box after a save, and at sign-out: empty, the switch on again, the photo copy gone.
  Future<void> temizle() {
    _dokunuldu = true;
    _metin = '';
    _claudeBaksin = true;
    yerelDosyaSil(_fotografYolu);
    _fotografYolu = null;
    _uyari = null;
    _disDegisim++;
    _sakla();
    notifyListeners();
    return _yazma;
  }

  /// One write after the other, so an older keystroke never lands on a newer one.
  void _sakla() {
    final bos = _metin.isEmpty && _fotografYolu == null && _claudeBaksin;
    final deger = jsonEncode({'metin': _metin, 'claudeBaksin': _claudeBaksin, 'fotografYolu': ?_fotografYolu});
    _yazma = _yazma.then((_) async {
      if (bos) {
        await (_db.delete(_db.ayarKayitlari)..where((t) => t.anahtar.equals(_anahtar))).go();
      } else {
        await _db.into(_db.ayarKayitlari).insertOnConflictUpdate(AyarKayitlariCompanion.insert(anahtar: _anahtar, deger: deger));
      }
    }).catchError((Object e) {
      debugPrint('Yakala taslağı yazılamadı: $e');
    });
  }

  /// The writes so far are on the phone.
  Future<void> yazildi() => _yazma;
}
