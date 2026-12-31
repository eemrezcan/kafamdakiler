import 'dart:convert';

import '../services/database/app_database.dart';

/// The hidden projects the phone knows of (K-0046/m04), each with the ids of its tasks as far as the phone ever read them. The
/// server leaves them out of every answer; this is for the phone's own copies and for the writes still waiting in the queue, which
/// are kept and sent but not shown.
const _anahtar = 'isler.gizli';

Future<Map<String, Set<String>>> gizlileriOku(AppDatabase db) async {
  final satir = await (db.select(db.ayarKayitlari)..where((t) => t.anahtar.equals(_anahtar))).getSingleOrNull();
  if (satir == null) return {};
  return {
    for (final e in (jsonDecode(satir.deger) as Map<String, dynamic>).entries) e.key: {for (final g in e.value as List) g as String},
  };
}

Future<void> gizlileriYaz(AppDatabase db, Map<String, Set<String>> gizliler) => db.into(db.ayarKayitlari).insertOnConflictUpdate(
      AyarKayitlariCompanion.insert(anahtar: _anahtar, deger: jsonEncode({for (final e in gizliler.entries) e.key: e.value.toList()})),
    );

/// Whether the queued write [b] is about one of [gizliler].
bool gizliKayit(BekleyenIslemlerData b, Map<String, Set<String>> gizliler) {
  if (gizliler.isEmpty) return false;
  final gorevler = {for (final g in gizliler.values) ...g};
  final govde = jsonDecode(b.govde) as Map<String, dynamic>;
  final istek = govde['istek'];
  final proje = govde['proje'] ?? (istek is Map ? istek['proje'] : null);
  final gorev = govde['gorevKimligi'] ?? govde['gorev'];
  return gizliler.containsKey(proje) ||
      gorevler.contains(gorev) ||
      (b.tur == BekleyenTur.gunBugundenCikar && gorevler.contains(b.hedefId)) ||
      (b.hedefId.startsWith('g:') && gorevler.contains(b.hedefId.substring(2)));
}

/// [bekleyenler] without the writes of hidden projects; only for showing them, the queue itself keeps everything.
Future<List<BekleyenIslemlerData>> gizliAyikla(AppDatabase db, List<BekleyenIslemlerData> bekleyenler) async {
  final gizliler = await gizlileriOku(db);
  return [for (final b in bekleyenler) if (!gizliKayit(b, gizliler)) b];
}
