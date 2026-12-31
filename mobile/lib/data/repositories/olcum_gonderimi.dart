/// How the queued workout and weight writes reach the server (K-0048). The queue itself, its order and what a refusal does
/// are [Esitleyici]'s; here is only what each kind sends.
library;

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';

import '../services/api_service.dart';
import '../services/database/app_database.dart';

bool olcumTuru(BekleyenTur t) => t.index >= BekleyenTur.antrenmanBaslat.index && t.index <= BekleyenTur.kiloSil.index;

/// The weighings of the phone's cache (`kilo.liste`), so the list shows a sent one offline too.
const kiloListeAnahtari = 'kilo.liste';

const _antrenmanlar = '/api/spor/antrenmanlar';

/// Sends the entry; returns a note for the user when the server took it but not all of it, else null.
///
/// An entry marked `ayna` only mirrors the open workout: finishing sends the whole workout again, so a refusal of it is
/// swallowed. A refused start is removed: marked as sent it would claim that the server has the workout.
Future<String?> olcumGonder(ApiService api, AppDatabase db, BekleyenIslemlerData islem) async {
  final govde = jsonDecode(islem.govde) as Map<String, dynamic>;
  try {
    return await _gonder(api, db, islem, govde);
  } on DioException catch (e) {
    final kod = e.response?.statusCode;
    final kalici = kod != null && kod >= 400 && kod < 500 && kod != 401 && kod != 408 && kod != 429;
    if (!kalici || govde['ayna'] != true) rethrow;
    if (islem.tur == BekleyenTur.antrenmanBaslat) {
      await (db.delete(db.bekleyenIslemler)..where((t) => t.id.equals(islem.id))).go();
    }
    return null;
  }
}

Future<String?> _gonder(ApiService api, AppDatabase db, BekleyenIslemlerData islem, Map<String, dynamic> govde) async {
  final antrenman = '$_antrenmanlar/${islem.hedefId}';
  switch (islem.tur) {
    case BekleyenTur.antrenmanBaslat:
      await api.olcumGonder(_antrenmanlar, _istek(govde));
    case BekleyenTur.antrenmanSet:
      await _setGonder(api, antrenman, govde);
    case BekleyenTur.antrenmanSetSil:
      await _sil(api, '/api/spor/setler/${govde['setId']}');
    case BekleyenTur.antrenmanHareketSil:
      await _sil(api, '$antrenman/hareketler/${govde['satirId']}');
    case BekleyenTur.antrenmanDuzenle:
      await api.olcumGuncelle(antrenman, _istek(govde));
    case BekleyenTur.antrenmanBitir:
      return _bitir(api, _istek(govde));
    case BekleyenTur.antrenmanSil:
      await _sil(api, antrenman);
    case BekleyenTur.kiloYaz:
      final yazilan = await api.olcumGonder('/api/kilo', {'id': islem.hedefId, 'gun': islem.tarih, 'kg': govde['kg']});
      await _kiloYazildi(db, islem.hedefId, Map<String, dynamic>.from(yazilan as Map));
    case BekleyenTur.kiloDuzenle:
      final yazilan = await api.olcumGuncelle('/api/kilo/${islem.hedefId}', {'gun': islem.tarih, 'kg': govde['kg']});
      await _kiloYazildi(db, islem.hedefId, Map<String, dynamic>.from(yazilan as Map));
    case BekleyenTur.kiloSil:
      await _sil(api, '/api/kilo/${islem.hedefId}');
      await _listeyiYaz(db, (liste) => liste..removeWhere((o) => o['id'] == islem.hedefId));
    default:
      throw StateError('Not a workout or weight entry: ${islem.tur}');
  }
  return null;
}

Map<String, dynamic> _istek(Map<String, dynamic> govde) => Map<String, dynamic>.from(govde['istek'] as Map);

/// Gone already is as good as deleted.
Future<void> _sil(ApiService api, String yol) async {
  try {
    await api.olcumSil(yol);
  } on DioException catch (e) {
    if (e.response?.statusCode != 404) rethrow;
  }
}

/// A set the server has is rewritten; a new one is added under its exercise. An exercise the server does not know yet (added
/// on the phone) is added with the set: a finished workout takes no exercise without its values.
Future<void> _setGonder(ApiService api, String antrenman, Map<String, dynamic> govde) async {
  final set = Map<String, dynamic>.from(govde['set'] as Map);
  final satir = Map<String, dynamic>.from(govde['satir'] as Map);
  final yol = '$antrenman/hareketler/${satir['id']}/setler';
  try {
    await api.olcumGuncelle('/api/spor/setler/${set['id']}', {...set}..remove('id'));
    return;
  } on DioException catch (e) {
    if (e.response?.statusCode != 404) rethrow;
  }
  try {
    await api.olcumGonder(yol, set);
  } on DioException catch (e) {
    if (e.response?.statusCode != 404) rethrow;
    await api.olcumGonder('$antrenman/hareketler', {...satir, 'setler': [set]});
  }
}

/// A workout finished without a connection, in one request. When its planned day was deleted meanwhile it is kept without
/// the day. An answer that lacks confirmed sets means the workout had been finished elsewhere: the user is told.
Future<String?> _bitir(ApiService api, Map<String, dynamic> istek) async {
  Object? yanit;
  try {
    yanit = await api.olcumGonder(_antrenmanlar, istek);
  } on DioException catch (e) {
    final veri = e.response?.data;
    final alanlar = veri is Map ? veri['errors'] : null;
    if (e.response?.statusCode != 400 || alanlar is! Map || !alanlar.containsKey('gunId')) rethrow;
    yanit = await api.olcumGonder(_antrenmanlar, {...istek, 'gunuGuncelle': false}..remove('gunId'));
  }

  Iterable<Object?> setler(Object? antrenman) => [
        for (final h in ((antrenman as Map)['hareketler'] as List? ?? const []))
          for (final s in ((h as Map)['setler'] as List? ?? const []))
            if ((s as Map)['onaylandi'] == true) s['id'],
      ];
  final sunucuda = setler(yanit).toSet();
  return setler(istek).every(sunucuda.contains)
      ? null
      : 'Bu antrenman başka yerde bitirilmiş; telefondaki bazı setler eklenmedi.';
}

/// The server's record of the day may carry another id than the phone's (the day already had one): queued edits and deletes
/// follow it, and so does the cached list.
Future<void> _kiloYazildi(AppDatabase db, String telefondaki, Map<String, dynamic> kayit) async {
  final id = kayit['id'] as String;
  if (id != telefondaki) {
    await (db.update(db.bekleyenIslemler)
          ..where((t) =>
              t.hedefId.equals(telefondaki) &
              t.gonderildi.equals(false) &
              t.tur.isInValues([BekleyenTur.kiloDuzenle, BekleyenTur.kiloSil])))
        .write(BekleyenIslemlerCompanion(hedefId: Value(id)));
  }
  await _listeyiYaz(db, (liste) {
    liste.removeWhere((o) => o['id'] == id || o['gun'] == kayit['gun']);
    liste.add({'id': id, 'gun': kayit['gun'], 'kg': kayit['kg']});
    // Newest first, as the server lists them.
    liste.sort((a, b) => (b['gun'] as String).compareTo(a['gun'] as String));
    return liste;
  });
}

/// Changes the cached weighings; nothing happens before the list was ever read.
Future<void> _listeyiYaz(
  AppDatabase db,
  List<Map<String, dynamic>> Function(List<Map<String, dynamic>>) degistir,
) async {
  final satir = await (db.select(db.olcumOnbellek)..where((t) => t.anahtar.equals(kiloListeAnahtari))).getSingleOrNull();
  if (satir == null) return;
  final liste = degistir([for (final o in jsonDecode(satir.govde) as List) Map<String, dynamic>.from(o as Map)]);
  await (db.update(db.olcumOnbellek)..where((t) => t.anahtar.equals(kiloListeAnahtari)))
      .write(OlcumOnbellekCompanion(govde: Value(jsonEncode(liste))));
}
