import '../models/beyin.dart';
import '../services/api_service.dart';

/// What the app reads from the second brain (K-0023, K-0045): the open tasks. It needs the network and is not cached;
/// a read that fails (403, 503, offline) is thrown to the caller as a `DioException`.
class BeyinRepository {
  BeyinRepository({required this._api});

  final ApiService _api;

  /// The open tasks a to-do can be tied to. Needs the network, errors are thrown.
  Future<List<AcikGorev>> acikGorevler() => _api.acikGorevler();
}
