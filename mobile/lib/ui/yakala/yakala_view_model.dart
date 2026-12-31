import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/yakala_taslagi.dart';
import '../../data/repositories/yakalama_repository.dart';
import '../../data/models/yakalama.dart';
import '../../data/services/dikte_servisi.dart';
import '../core/hata_metni.dart';
import '../oneriler/oneri_view_model.dart';

const yakalamaBosMesaji = 'Yazı ya da fotoğraf ekle.';
const yakalamaUzunMesaji = 'Metin en çok 5000 karakter olabilir.';
const yakalamaMetinSiniri = 5000;

/// The capture screen (K-0047): the box on top ([taslak]), the list under it, and dictation into the box. Writes go to the
/// phone first and are sent after. While a capture says "Claude okuyor" and the screen is in front, the list is read again
/// now and then.
class YakalaViewModel extends ChangeNotifier {
  YakalaViewModel({
    required this._repo,
    required this._esitleyici,
    required this.taslak,
    required this.oneriler,
    required this.okuyabilir,
    required this.yazabilir,
    DikteServisi? dikte,
    this.tazelemeAraligi = const Duration(seconds: 8),
  })  : _dikte = dikte ?? SpeechDikteServisi(),
        _gorulenGonderim = _esitleyici.gonderimSayisi {
    _repo.addListener(_yerelYenile);
    _esitleyici.addListener(_kuyrukDegisti);
    unawaited(taslak.yukle());
  }

  /// How many of the finished captures are listed; the header says how many there are.
  static const islenenSiniri = 100;

  final YakalamaRepository _repo;
  final Esitleyici _esitleyici;
  final YakalaTaslagi taslak;
  final OneriViewModel oneriler;
  final DikteServisi _dikte;
  final Duration tazelemeAraligi;

  /// The `yakalama.oku` and `yakalama.yaz` permissions.
  final bool Function() okuyabilir;
  final bool Function() yazabilir;

  int _gorulenGonderim;
  int _istek = 0;
  bool _kapandi = false;

  List<YakalamaSatiri>? _satirlar;

  /// Null while the first read is on its way.
  bool get hazir => _satirlar != null;

  List<YakalamaSatiri> get acik => [for (final s in _satirlar ?? const <YakalamaSatiri>[]) if (!s.islendi) s];

  List<YakalamaSatiri> get _bitenler {
    DateTime an(YakalamaSatiri s) => s.islendiAt ?? s.yakalandiAt;
    return [for (final s in _satirlar ?? const <YakalamaSatiri>[]) if (s.islendi) s]..sort((a, b) => an(b).compareTo(an(a)));
  }

  int get islenenSayisi => _bitenler.length;
  List<YakalamaSatiri> get islenenler => _bitenler.take(islenenSiniri).toList();

  String? _hata;
  String? get hata => _hata;

  bool _cevrimdisi = false;
  bool get cevrimdisi => _cevrimdisi;

  Future<void> yukle() async {
    final istek = ++_istek;
    unawaited(oneriler.yukle());
    if (!okuyabilir()) {
      _satirlar = const [];
      _bildir();
      return;
    }
    // What the phone already has is shown at once; the server's answer replaces it.
    if (_satirlar == null) {
      final yerel = await _repo.yerelListe();
      if (istek != _istek || _kapandi) return;
      if (yerel.isNotEmpty) {
        _satirlar = yerel;
        _bildir();
      }
    }
    await _esitleyici.gonder();
    List<YakalamaSatiri> liste;
    var cevrimdisi = false;
    String? hata;
    try {
      final sonuc = await _repo.listele();
      liste = sonuc.liste;
      cevrimdisi = sonuc.cevrimdisi;
    } on DioException catch (e) {
      hata = hataMetni(e, islem: 'Yakalamalar alınamadı');
      liste = await _repo.yerelListe();
    }
    if (istek != _istek || _kapandi) return; // a newer read is on its way
    _satirlar = liste;
    _cevrimdisi = cevrimdisi;
    _hata = hata;
    _zamanla();
    _bildir();
  }

  Future<void> _yerelYenile() async {
    if (!okuyabilir() || _satirlar == null) return;
    final liste = await _repo.yerelListe();
    if (_kapandi) return;
    _satirlar = liste;
    _zamanla();
    _bildir();
  }

  void _kuyrukDegisti() {
    if (_esitleyici.gonderimSayisi != _gorulenGonderim) {
      _gorulenGonderim = _esitleyici.gonderimSayisi;
      // Something reached the server: it may have a status or an id to show now.
      yukle();
    } else {
      _yerelYenile();
    }
  }

  // ---- While Claude reads ----

  bool _onde = false;
  Timer? _zamanlayici;

  /// The screen is in front (its tab is chosen, nothing covers it and the app is open).
  set onde(bool deger) {
    if (deger == _onde) return;
    _onde = deger;
    if (deger) {
      yukle();
    } else {
      unawaited(dikteDurdur());
    }
    _zamanla();
  }

  void _zamanla() {
    if (_onde && acik.any((s) => s.okunuyor)) {
      _zamanlayici ??= Timer.periodic(tazelemeAraligi, (_) => yukle());
    } else {
      _zamanlayici?.cancel();
      _zamanlayici = null;
    }
  }

  // ---- Writes ----

  bool _kaydediliyor = false;
  bool get kaydediliyor => _kaydediliyor;

  /// Saves what is in the box. `hata` says why not; with neither the press was ignored (one is already being saved).
  Future<({bool kaydedildi, String? hata})> kaydet() async {
    if (_kaydediliyor || !yazabilir()) return (kaydedildi: false, hata: null);
    _kaydediliyor = true;
    _bildir();
    try {
      await dikteDurdur();
      final metin = taslak.metin.trim();
      final foto = taslak.fotografYolu;
      if (metin.isEmpty && foto == null) return (kaydedildi: false, hata: yakalamaBosMesaji);
      if (metin.length > yakalamaMetinSiniri) return (kaydedildi: false, hata: yakalamaUzunMesaji);
      try {
        await _repo.yakala(metin: metin, fotografKaynagi: foto, claudeBaksin: taslak.claudeBaksin);
      } on FileSystemException {
        return (kaydedildi: false, hata: 'Fotoğraf telefonda bulunamadı; kaldırıp yeniden seç.');
      }
      await taslak.temizle();
      unawaited(_esitleyici.gonder());
      return (kaydedildi: true, hata: null);
    } finally {
      _kaydediliyor = false;
      _bildir();
    }
  }

  /// Changes a capture that waits. Returns why not, or null. A null [claudeBaksin] leaves the switch as it is.
  Future<String?> duzenle(
    YakalamaSatiri satir, {
    required String metin,
    bool? claudeBaksin,
    String? yeniFotograf,
    bool fotografKaldir = false,
  }) async {
    final temiz = metin.trim();
    final fotografKalir = yeniFotograf != null || (!fotografKaldir && (satir.fotografId != null || satir.fotografYolu != null));
    if (temiz.isEmpty && !fotografKalir) return yakalamaBosMesaji;
    if (temiz.length > yakalamaMetinSiniri) return yakalamaUzunMesaji;
    if (yeniFotograf != null) {
      final dosya = File(yeniFotograf);
      if (await dosya.exists() && await dosya.length() > YakalaTaslagi.enBuyukFotograf) return YakalaTaslagi.fotografBuyuk;
    }
    try {
      await _repo.guncelle(satir,
          metin: temiz, claudeBaksin: claudeBaksin, yeniFotografKaynagi: yeniFotograf, fotografKaldir: fotografKaldir);
    } on FileSystemException {
      return 'Fotoğraf alınamadı. Yeniden seç.';
    }
    unawaited(_esitleyici.gonder());
    return null;
  }

  Future<void> sil(String id) async {
    await _repo.sil(id);
    unawaited(_esitleyici.gonder());
  }

  Future<void> geriKoy(String id) async {
    await _repo.geriKoy(id);
    unawaited(_esitleyici.gonder());
  }

  Future<void> yenidenOku(String id) async {
    await _repo.yenidenOku(id);
    unawaited(_esitleyici.gonder());
  }

  // ---- Dictation (K-0047/m04): the words go into the box, no sound is kept or sent ----

  static const izinYokMesaji =
      'Mikrofon izni verilmedi. Dikte için telefonun ayarlarından Kafamdakiler\'e mikrofon izni ver; yazarak devam edebilirsin.';

  static const turkceYokMesaji =
      'Telefondaki ses tanıma Türkçe bilmiyor. Telefon ayarlarından Türkçe ses tanımayı ekle; yazarak devam edebilirsin.';

  bool _hazirlaniyor = false;
  bool _dinliyor = false;
  bool get dinliyor => _dinliyor;

  String? _dikteMesaji;
  String? get dikteMesaji => _dikteMesaji;

  /// Results of an older listening are dropped.
  int _oturum = 0;
  String _onceki = '';

  static String _birlestir(String temel, String yeni) {
    if (yeni.isEmpty) return temel;
    if (temel.trim().isEmpty) return yeni;
    return '${temel.trimRight()} $yeni';
  }

  Future<void> dikteAc() async {
    if (_dinliyor) return dikteDurdur();
    if (_hazirlaniyor) return;
    _hazirlaniyor = true;
    _dikteMesaji = null;
    _bildir();
    try {
      final hazirlik = await _dikte.hazirla();
      if (_kapandi) return;
      _dikteMesaji = switch (hazirlik) {
        DikteHazirlik.izinYok => izinYokMesaji,
        DikteHazirlik.turkceYok => turkceYokMesaji,
        DikteHazirlik.kullanilamaz => 'Bu telefonda ses tanıma kullanılamıyor.',
        DikteHazirlik.hazir => null,
      };
      if (_dikteMesaji != null) return;
      final oturum = ++_oturum;
      _onceki = taslak.metin;
      _dinliyor = true;
      _bildir();
      await _dikte.dinle(
        onSonuc: (metin, son) {
          if (oturum != _oturum || _kapandi) return;
          final birlesik = _birlestir(_onceki, metin);
          taslak.metinKoy(birlesik);
          // A settled sentence becomes part of the text; a following one is added after it.
          if (son) _onceki = birlesik;
        },
        onDurdu: () {
          if (oturum != _oturum || !_dinliyor) return;
          _dinliyor = false;
          _bildir();
        },
        onHata: (kod) {
          // Nothing was said: the listening just ends.
          if (oturum != _oturum || kod == 'error_no_match' || kod == 'error_speech_timeout') return;
          _dikteMesaji = switch (kod) {
            'error_permission' => izinYokMesaji,
            'error_language_not_supported' || 'error_language_unavailable' => turkceYokMesaji,
            'error_network' || 'error_network_timeout' => 'Ses tanıma için bağlantı yok. Yazarak devam edebilirsin.',
            _ => 'Ses tanıma durdu. Tekrar dene.',
          };
          _dinliyor = false;
          _bildir();
        },
      );
    } on Object {
      _dinliyor = false;
      _dikteMesaji = 'Ses tanıma başlatılamadı. Tekrar dene.';
    } finally {
      _hazirlaniyor = false;
      _bildir();
    }
  }

  /// Also when the person types: what is still on its way from the recognizer must not overwrite it.
  Future<void> dikteDurdur() async {
    if (_dikteMesaji != null) {
      _dikteMesaji = null;
      _bildir();
    }
    if (!_dinliyor) return;
    _oturum++;
    _dinliyor = false;
    _bildir();
    try {
      await _dikte.durdur();
    } on Object {
      // The recognizer is gone already.
    }
  }

  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  @override
  void dispose() {
    unawaited(dikteDurdur());
    _kapandi = true;
    _zamanlayici?.cancel();
    _repo.removeListener(_yerelYenile);
    _esitleyici.removeListener(_kuyrukDegisti);
    super.dispose();
  }
}
