import 'dart:convert';

import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:uuid/uuid.dart';

/// Puts a write into the queue as an earlier version of the app left it: nothing in the app makes these kinds any more.
Future<String> kuyrugaKoy(AppDatabase db, BekleyenTur tur, String? hedefId, Map<String, dynamic> govde, {String? id}) async {
  final kimlik = id ?? const Uuid().v7();
  _sira = _sira.add(const Duration(seconds: 1));
  await db.into(db.bekleyenIslemler).insert(BekleyenIslemlerCompanion.insert(
        id: kimlik,
        tur: tur,
        hedefId: hedefId ?? kimlik,
        govde: jsonEncode(govde),
        olusturulma: _sira,
      ));
  return kimlik;
}

/// Strictly increasing, so the queue order is the order of the calls.
var _sira = DateTime.utc(2026, 10, 1);

Future<String> gorevEkleKoy(AppDatabase db, {required String baslik, required String proje, String? bitis}) =>
    kuyrugaKoy(db, BekleyenTur.beyinGorevEkle, null, {
      'istek': {'baslik': baslik, 'proje': proje, 'bitis': ?bitis},
    });

Future<String> gorevBitirKoy(AppDatabase db, String gorev) =>
    kuyrugaKoy(db, BekleyenTur.beyinGorevBitir, gorev, {'istek': <String, dynamic>{}});
