import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/aliskanlik.dart';
import '../../data/models/gun.dart';
import '../../data/repositories/aliskanlik_repository.dart';
import '../../data/repositories/esitleyici.dart';
import '../core/hata_metni.dart';

/// The "Alışkanlıklar" tab: the habits in two sections (planned today or not), or the archive, each with its quick write, and the
/// drag that reorders a section.
///
/// Writes are optimistic, like on the strip of Bugün: they go to the phone queue first, the list is rebuilt from the cache with
/// the queue on top, and the sender runs in the background.
class AliskanlikListeViewModel extends ChangeNotifier {
  AliskanlikListeViewModel({required this._repo, required this._esitleyici}) : _gorulenGonderim = _esitleyici.gonderimSayisi {
    _repo.addListener(yukle);
    _esitleyici.addListener(_kuyrukDegisti);
  }

  final AliskanlikRepository _repo;
  final Esitleyici _esitleyici;
  int _gorulenGonderim;

  List<Aliskanlik>? _liste;
  List<Aliskanlik>? get liste => _liste;

  /// The archive as the server gave it; the archive is not cached, so the queue is laid over this.
  List<Aliskanlik> _arsivHam = const [];

  List<Aliskanlik> get planli => [for (final a in _liste ?? const <Aliskanlik>[]) if (a.bugunPlanli) a];
  List<Aliskanlik> get digerleri => [for (final a in _liste ?? const <Aliskanlik>[]) if (!a.bugunPlanli) a];

  /// How many of today's planned habits reached their goal or stayed under their limit (the "BUGÜN · 1 / 4").
  int get tamam => planli.where((a) => (a.bugun?.deger ?? 0) >= 1).length;

  bool _arsiv = false;
  bool get arsiv => _arsiv;

  bool _yukleniyor = false;
  bool get yukleniyor => _yukleniyor;
  bool _tekrar = false;
  bool _kapandi = false;

  String? _hata;
  String? get hata => _hata;

  /// Today, as the habit day.
  DateTime get bugun => _repo.bugun;

  Future<void> arsivGoster(bool deger) {
    _arsiv = deger;
    _liste = null;
    notifyListeners();
    return yukle();
  }

  Future<void> yukle() async {
    // A change that arrives during a load is read again, or the list would keep what was there before it.
    if (_yukleniyor) {
      _tekrar = true;
      return;
    }
    _yukleniyor = true;
    _hata = null;
    notifyListeners();
    try {
      do {
        _tekrar = false;
        final arsiv = _arsiv;
        if (arsiv) {
          _arsivHam = await _repo.arsivListesi();
          if (arsiv == _arsiv) _liste = await _repo.birlestir(_arsivHam);
        } else {
          final liste = (await _repo.listele()).liste;
          if (arsiv == _arsiv) _liste = liste;
        }
      } while (_tekrar);
    } on DioException catch (e) {
      _hata = e.response != null
          ? 'Liste alınamadı (sunucu hatası ${e.response!.statusCode}). Aşağı çekip tekrar dene.'
          : 'Liste alınamadı. İnternet bağlantını kontrol edip tekrar dene.';
    } finally {
      _yukleniyor = false;
      _bildir();
    }
  }

  /// Toggles a yes/no habit. Returns the previous amount (for "Geri al").
  Future<double> tikDegistir(Aliskanlik a) async {
    final onceki = a.bugun?.miktar ?? 0;
    await miktarYaz(a, onceki >= 1 ? 0 : 1);
    return onceki;
  }

  /// Writes the day's total for a counter (never below zero).
  Future<void> miktarYaz(Aliskanlik a, double miktar, {int? dakika}) async {
    final tarih = _repo.bugun;
    final yeni = miktar < 0 ? 0.0 : miktar;
    if (yeni == 0 && (dakika == null || dakika == 0)) {
      await _esitleyici.gunSilKuyrugaAl(a.id, tarih);
    } else {
      await _esitleyici.gunYazKuyrugaAl(a.id, tarih, GunYaz(miktar: yeni, dakika: dakika));
    }
    await _yerelYenile();
    unawaited(_esitleyici.gonder());
  }

  /// The card at [eski] of one section was dropped at [yeni]. The section's habits trade places among themselves and every other
  /// habit stays where it is, as on the web; the server takes the whole order. Returns a message when it could not be saved, and
  /// the cards go back.
  Future<String?> siraDegistir({required bool planliBolum, required int eski, required int yeni}) async {
    final once = _liste;
    if (once == null || _arsiv || eski == yeni) return null;
    final bolum = planliBolum ? planli : digerleri;
    bolum.insert(yeni, bolum.removeAt(eski));
    var sira = 0;
    final yeniListe = [for (final a in once) a.bugunPlanli == planliBolum ? bolum[sira++] : a];
    _liste = yeniListe;
    notifyListeners();
    try {
      await _repo.sirala(yeniListe);
      return null;
    } on DioException catch (e) {
      _liste = once;
      _bildir();
      if (cevrimdisiHata(e)) return 'Sıralamak için internet bağlantısı gerekir. Bağlanıp tekrar dene.';
      // The list changed elsewhere (a habit added or archived): read it again.
      if (e.response?.statusCode == 400) unawaited(yukle());
      return hataMetni(e, islem: 'Sıra kaydedilemedi');
    }
  }

  Future<void> _yerelYenile() async {
    final liste = _arsiv ? await _repo.birlestir(_arsivHam) : await _repo.yerelListe();
    if (_liste == null) return;
    _liste = liste;
    _bildir();
  }

  void _kuyrukDegisti() {
    if (_esitleyici.gonderimSayisi != _gorulenGonderim) {
      _gorulenGonderim = _esitleyici.gonderimSayisi;
      yukle();
    } else {
      // A write queued elsewhere (the reading entry): show it at once.
      unawaited(_yerelYenile());
    }
  }

  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  @override
  void dispose() {
    _kapandi = true;
    _repo.removeListener(yukle);
    _esitleyici.removeListener(_kuyrukDegisti);
    super.dispose();
  }
}
