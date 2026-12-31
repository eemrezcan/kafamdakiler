/// The queue as the workout and weight repositories use it (K-0048): besides adding entries they merge and drop the ones
/// that never left the phone, so a corrected value is sent once and a record the server never saw is not deleted there.
library;

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../services/database/app_database.dart';
import 'esitleyici.dart';

class OlcumKuyrugu {
  const OlcumKuyrugu(this._db, this._esitleyici, this._simdi);

  static const _uuid = Uuid();

  final AppDatabase _db;
  final Esitleyici _esitleyici;
  final DateTime Function() _simdi;

  /// Runs [is_] in one transaction, so the sender cannot take an entry away in the middle of it, then tells the listeners
  /// and starts a send.
  Future<T> islem<T>(Future<T> Function() is_) async {
    final sonuc = await _db.transaction(is_);
    _esitleyici.olcumDegisti();
    unawaited(_esitleyici.gonder());
    return sonuc;
  }

  Future<void> ekle(BekleyenTur tur, String hedefId, Map<String, dynamic> govde, {String? tarih}) =>
      _db.into(_db.bekleyenIslemler).insert(BekleyenIslemlerCompanion.insert(
            id: _uuid.v7(),
            tur: tur,
            hedefId: hedefId,
            tarih: Value(tarih),
            govde: jsonEncode(govde),
            olusturulma: _simdi(),
          ));

  /// Every entry of [turler], sent ones too, in the order they were made.
  Future<List<BekleyenIslemlerData>> kayitlar(List<BekleyenTur> turler, {String? hedefId, String? tarih}) {
    final sorgu = _db.select(_db.bekleyenIslemler)
      ..where((t) => t.tur.isInValues(turler))
      ..orderBy([(t) => OrderingTerm.asc(t.olusturulma), (t) => OrderingTerm.asc(t.id)]);
    if (hedefId != null) sorgu.where((t) => t.hedefId.equals(hedefId));
    if (tarih != null) sorgu.where((t) => t.tarih.equals(tarih));
    return sorgu.get();
  }

  static Map<String, dynamic> govde(BekleyenIslemlerData b) => jsonDecode(b.govde) as Map<String, dynamic>;

  /// Not sent and, as far as the phone knows, not arrived: it may be rewritten or dropped. A refused entry counts too.
  static bool degistirilebilir(BekleyenIslemlerData b) => !b.gonderildi && (govde(b)['denendi'] != true || b.hata != null);

  /// The server has it, or may have it (it was sent without an answer).
  static bool ulasmis(BekleyenIslemlerData b) => !degistirilebilir(b);

  /// Rewrites a [degistirilebilir] entry; its refusal is cleared, so it is tried again.
  Future<void> degistir(BekleyenIslemlerData b, Map<String, dynamic> yeni) =>
      (_db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(b.id)))
          .write(BekleyenIslemlerCompanion(govde: Value(jsonEncode(yeni)), hata: const Value(null)));

  Future<void> dus(Iterable<BekleyenIslemlerData> silinecek) =>
      (_db.delete(_db.bekleyenIslemler)..where((t) => t.id.isIn([for (final b in silinecek) b.id]))).go();
}
