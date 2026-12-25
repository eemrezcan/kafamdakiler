// What is sent to the assistant's one input `POST /api/asistan/girdi` (K-0024 sözleşme §7). The phone has no assistant screen
// any more; the shape stays to read what an earlier version left in the send queue.

/// Where an input came from (`kaynak`).
abstract final class AsistanKaynagi {
  static const yazi = 'yazi';
  static const ses = 'ses';
  static const paylas = 'paylas';
  static const widget = 'widget';
}

/// `AsistanGirdisiDto`. [id] is made on the phone (a repeated send finds the same answer). Either [metin] or [fotografId].
class AsistanGirdisi {
  const AsistanGirdisi({required this.id, this.metin, this.fotografId, this.kaynak = AsistanKaynagi.yazi, this.bugun});

  static const enUzunMetin = 4000;

  final String id;
  final String? metin;
  final String? fotografId;
  final String kaynak;

  /// The day the phone thinks it is ("2026-11-10"), so "yarın" means the same on both sides.
  final String? bugun;

  factory AsistanGirdisi.fromJson(Map<String, dynamic> j) => AsistanGirdisi(
        id: j['id'] as String,
        metin: j['metin'] as String?,
        fotografId: j['fotografId'] as String?,
        kaynak: (j['kaynak'] as String?) ?? AsistanKaynagi.yazi,
        bugun: j['bugun'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'metin': ?metin,
        'fotografId': ?fotografId,
        'kaynak': kaynak,
        'bugun': ?bugun,
      };
}
