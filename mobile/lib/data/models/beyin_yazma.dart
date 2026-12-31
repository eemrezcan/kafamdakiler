// The write side of the second brain (`/api/beyin`, backend/Beyin/BeyinYazma.cs): what a send answers.

/// How the server answered a task write that was accepted.
enum BeyinYazmaDurumu {
  /// 200: written.
  tamam,

  /// 202: the brain did not answer clearly after the command may have written. Never sent again by itself.
  belirsiz,
}

class BeyinYazmaSonucu {
  const BeyinYazmaSonucu({required this.durum, this.govde = const {}});

  factory BeyinYazmaSonucu.durumKodundan(int? kod, Object? govde) {
    final harita = govde is Map<String, dynamic> ? govde : const <String, dynamic>{};
    return BeyinYazmaSonucu(
      durum: switch (kod) {
        202 => BeyinYazmaDurumu.belirsiz,
        _ => BeyinYazmaDurumu.tamam,
      },
      govde: harita,
    );
  }

  final BeyinYazmaDurumu durum;
  final Map<String, dynamic> govde;

  /// What the user should read about this write, or null when it is simply done.
  /// The text is the server's own (`ayrinti`).
  String? get uyari {
    switch (durum) {
      case BeyinYazmaDurumu.tamam:
        // A new task that was written but could not be put on its day.
        return govde['bugunHatasi'] as String?;
      case BeyinYazmaDurumu.belirsiz:
        return (govde['ayrinti'] as String?) ?? 'Sonuç belli değil; yazılmış olabilir. Günün planına bak.';
    }
  }
}
