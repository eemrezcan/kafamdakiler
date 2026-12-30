import '../models/beyin.dart';
import '../services/api_service.dart';

/// The second brain, read only (K-0023): search, a note and the open tasks. All of them need the network and are not cached;
/// a read that fails (403, 503, offline) is thrown to the caller as a `DioException`.
class BeyinRepository {
  BeyinRepository({required this._api});

  final ApiService _api;

  Future<List<AramaSonucu>> ara(String q, {String? proje}) => _api.beyinAra(q, proje: proje);

  /// The open tasks a to-do can be tied to. Needs the network, errors are thrown.
  Future<List<AcikGorev>> acikGorevler() => _api.acikGorevler();

  Future<BeyinNotu> notuOku(String yol) => _api.beyinNot(yol);
}
