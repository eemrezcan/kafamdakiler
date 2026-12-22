import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/aliskanlik.dart';
import '../../data/models/enums.dart';
import '../../data/models/gun.dart';
import '../../data/models/oge.dart';
import '../../data/models/oturum.dart';
import '../../data/repositories/aliskanlik_repository.dart';
import '../../data/repositories/esitleyici.dart';
import '../core/hata_metni.dart';

/// One habit's page: the habit, its days, and for a shelf habit its shelf and latest sessions.
class AliskanlikDetayViewModel extends ChangeNotifier {
  AliskanlikDetayViewModel({required this._repo, required this._esitleyici, required this.id}) {
    _repo.addListener(yukle);
    _esitleyici.addListener(_kuyrukDegisti);
  }

  final AliskanlikRepository _repo;
  final Esitleyici _esitleyici;
  final String id;

  /// The longest day map (about six months); the screen draws the last weeks of it.
  static const _haritaGunu = 183;

  Aliskanlik? _aliskanlik;
  Aliskanlik? get aliskanlik => _aliskanlik;

  /// The last days, oldest first; null while loading or when offline.
  List<Gun>? _gunler;
  List<Gun>? get gunler => _gunler;

  /// The items of a shelf habit (cached for offline); empty for a counter.
  List<Oge> _ogeler = const [];
  List<Oge> get ogeler => _ogeler;

  /// The latest sessions of a shelf habit, newest first, finished items included; empty for a counter, offline or when none.
  List<Oturum> _oturumlar = const [];
  List<Oturum> get oturumlar => _oturumlar;

  bool _yukleniyor = true;
  bool get yukleniyor => _yukleniyor;
  bool _okunuyor = false;
  bool _tekrar = false;
  bool _kapandi = false;

  String? _hata;
  String? get hata => _hata;

  DateTime get bugun => _repo.bugun;

  Future<void> yukle() async {
    if (_okunuyor) {
      _tekrar = true;
      return;
    }
    _okunuyor = true;
    try {
      do {
        _tekrar = false;
        await _oku();
      } while (_tekrar && !_kapandi);
    } finally {
      _okunuyor = false;
      _yukleniyor = false;
      if (!_kapandi) notifyListeners();
    }
  }

  Future<void> _oku() async {
    _hata = null;
    try {
      final a = await _repo.aliskanlikGetir(id);
      _aliskanlik = (await _repo.birlestir([a])).single;
      _gunler = await _cevrimiciyse(() => _repo.sonGunler(id, gunSayisi: _haritaGunu));
      if (a.tur == AliskanlikTuru.raf) {
        _ogeler = await _cevrimiciyse(() => _repo.ogeleriListele(id)) ?? const [];
        _oturumlar = await _cevrimiciyse(() => _repo.sonOturumlar(id)) ?? const [];
      }
    } on DioException catch (e) {
      // Offline: fall back to the cached list entry.
      final onbellek = cevrimdisiHata(e) ? (await _repo.yerelListe()).where((a) => a.id == id) : <Aliskanlik>[];
      if (onbellek.isEmpty) {
        _hata = hataMetni(e, islem: 'Alışkanlık yüklenemedi');
        return;
      }
      _aliskanlik = onbellek.first;
      _gunler = null;
      _oturumlar = const [];
      if (_aliskanlik!.tur == AliskanlikTuru.raf) {
        _ogeler = await _cevrimiciyse(() => _repo.ogeleriListele(id)) ?? const [];
      }
    }
  }

  /// A part of the page that may fail on its own: the rest still shows.
  Future<T?> _cevrimiciyse<T>(Future<T> Function() oku) async {
    try {
      return await oku();
    } on DioException {
      return null;
    }
  }

  void _kuyrukDegisti() {
    // A queued reading (the entry sheet) or a finished send: both change what the page shows.
    unawaited(yukle());
  }

  /// Archive / unarchive. Returns an error message, or null on success.
  Future<String?> arsivDegistir() async {
    final a = _aliskanlik!;
    try {
      await _repo.aliskanlikGuncelle(id, a.yazDto(arsivlendi: !a.arsivlendi));
      return null;
    } on DioException catch (e) {
      return hataMetni(e, islem: 'Arşivleme yapılamadı');
    }
  }

  /// Returns an error message, or null on success.
  Future<String?> sil() async {
    _repo.removeListener(yukle);
    try {
      await _repo.aliskanlikSil(id);
      return null;
    } on DioException catch (e) {
      _repo.addListener(yukle);
      return hataMetni(e, islem: 'Silinemedi');
    }
  }

  @override
  void dispose() {
    _kapandi = true;
    _repo.removeListener(yukle);
    _esitleyici.removeListener(_kuyrukDegisti);
    super.dispose();
  }
}
