import '../models/brifing.dart';
import '../services/database/app_database.dart';

/// The phone's setting of the morning briefing notification (K2.7).
class BrifingRepository {
  BrifingRepository({required this._db});

  final AppDatabase _db;

  static const _ayarAnahtari = 'brifing.saat';

  Future<BrifingAyari> ayar() async {
    final satir = await (_db.select(_db.ayarKayitlari)..where((t) => t.anahtar.equals(_ayarAnahtari))).getSingleOrNull();
    return BrifingAyari.oku(satir?.deger);
  }

  Future<void> ayarYaz(BrifingAyari ayar) => _db.into(_db.ayarKayitlari).insertOnConflictUpdate(
        AyarKayitlariCompanion.insert(anahtar: _ayarAnahtari, deger: ayar.depolama),
      );
}
