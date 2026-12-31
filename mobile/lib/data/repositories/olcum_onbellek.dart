/// The cache of the workout and weight screens (K-0048): one JSON answer per key, read back when there is no connection.
library;

import 'dart:convert';

import 'package:dio/dio.dart';

import '../services/api_service.dart';
import '../services/database/app_database.dart';

/// What was read and whether it came from the phone; [okunma] is when it was last taken from the server.
class OlcumCevabi<T> {
  const OlcumCevabi(this.veri, {this.cevrimdisi = false, this.okunma});

  final T veri;
  final bool cevrimdisi;
  final DateTime? okunma;
}

/// No answer at all is "offline"; a refusal of the server is not.
bool baglantiYok(DioException e) => e.response == null;

class OlcumOnbellegi {
  const OlcumOnbellegi(this._db, this._simdi);

  final AppDatabase _db;
  final DateTime Function() _simdi;

  Future<void> yaz(String anahtar, Object? veri) => _db.into(_db.olcumOnbellek).insertOnConflictUpdate(
        OlcumOnbellekCompanion.insert(anahtar: anahtar, govde: jsonEncode(veri), okunma: _simdi()),
      );

  Future<OlcumOnbellekData?> _satir(String anahtar) =>
      (_db.select(_db.olcumOnbellek)..where((t) => t.anahtar.equals(anahtar))).getSingleOrNull();

  /// The cached answer, or null when the key was never read.
  Future<Object?> oku(String anahtar) async {
    final satir = await _satir(anahtar);
    return satir == null ? null : jsonDecode(satir.govde);
  }

  Future<void> sil(String anahtar) => (_db.delete(_db.olcumOnbellek)..where((t) => t.anahtar.equals(anahtar))).go();

  /// Reads [yol] from the server and keeps the answer; without a connection the kept one. Rethrows when there is none,
  /// and on every refusal.
  Future<OlcumCevabi<T>> getir<T>(
    ApiService api,
    String anahtar,
    String yol,
    T Function(Object? json) cevir, {
    Map<String, dynamic>? sorgu,
  }) async {
    try {
      final veri = await api.olcumOku(yol, sorgu: sorgu);
      await yaz(anahtar, veri);
      return OlcumCevabi(cevir(veri), okunma: _simdi());
    } on DioException catch (e) {
      final satir = baglantiYok(e) ? await _satir(anahtar) : null;
      if (satir == null) rethrow;
      return OlcumCevabi(cevir(jsonDecode(satir.govde)), cevrimdisi: true, okunma: satir.okunma);
    }
  }
}

/// A JSON array as a list of [cevir]ed objects; an absent answer is empty.
List<T> olcumListesi<T>(Object? json, T Function(Map<String, dynamic>) cevir) =>
    [for (final o in (json as List?) ?? const []) cevir(Map<String, dynamic>.from(o as Map))];
