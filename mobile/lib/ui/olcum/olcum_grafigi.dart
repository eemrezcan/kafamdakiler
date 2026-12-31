import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../data/repositories/olcum_onbellek.dart';
import '../aliskanliklar/gun_cizimleri.dart';
import '../core/renkler.dart';
import 'olcum_ortak.dart';

/// The chart of a screen: the range that was picked and the server's (or the phone's last) answer for it.
class GrafikDurumu<G> extends ChangeNotifier {
  GrafikDurumu(this._getir);

  final Future<OlcumCevabi<G>> Function(String aralik) _getir;

  /// The screens open with one month.
  String aralik = '1a';
  OlcumCevabi<G>? cevap;
  String? hata;
  int _sira = 0;
  bool _atildi = false;

  Future<void> yukle() async {
    final sira = ++_sira;
    OlcumCevabi<G>? yeni;
    String? yeniHata;
    try {
      yeni = await _getir(aralik);
    } catch (e) {
      yeniHata = e is DioException && e.response == null ? 'Bağlantı yok; bu aralığın grafiği henüz alınmadı.' : olcumHataMetni(e);
    }
    // A later pick wins over a slower answer.
    if (_atildi || sira != _sira) return;
    cevap = yeni ?? cevap;
    hata = yeniHata;
    notifyListeners();
  }

  void sec(String yeni) {
    if (yeni == aralik) return;
    aralik = yeni;
    cevap = null;
    hata = null;
    notifyListeners();
    yukle();
  }

  @override
  void dispose() {
    _atildi = true;
    super.dispose();
  }
}

/// The chart's panel: the range chips, then loading, the failure or what [icerik] draws.
class GrafikBolumu<G> extends StatelessWidget {
  const GrafikBolumu({super.key, required this.durum, required this.icerik});

  final GrafikDurumu<G> durum;
  final List<Widget> Function(BuildContext context, G grafik) icerik;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: durum,
        builder: (context, _) {
          final cevap = durum.cevap;
          return Bolum(
            baslik: 'Grafik',
            children: [
              AralikSecici(secili: durum.aralik, onSecildi: durum.sec),
              const SizedBox(height: 8),
              if (cevap == null && durum.hata == null)
                const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()))
              else if (cevap == null) ...[
                HataNotu(durum.hata!),
                Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: durum.yukle, child: const Text('Tekrar dene'))),
              ] else ...[
                if (cevap.cevrimdisi) CevrimdisiNotu(okunma: cevap.okunma),
                ...icerik(context, cevap.veri),
              ],
            ],
          );
        },
      );
}

/// One chart of the workout or weight screens, drawn by the app's [GrafikCizici]. A screen reader gets [ozet] instead of
/// the drawing.
class OlcumGrafigi extends StatelessWidget {
  const OlcumGrafigi({
    super.key,
    required this.ozet,
    required this.degerler,
    required this.etiketler,
    this.noktalar,
    this.hedef,
    this.cizgiGrafik = false,
    this.sifirdan = true,
    this.tamSayi = false,
  });

  final String ozet;

  /// Null is a period without a value: no bar, a break in the line.
  final List<double?> degerler;
  final List<String> etiketler;
  final List<double?>? noktalar;
  final double? hedef;
  final bool cizgiGrafik;
  final bool sifirdan;
  final bool tamSayi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    // The web draws these pages in violet.
    final renk = aliskanlikRengi(context, 'violet');
    final olcek = MediaQuery.textScalerOf(context);
    return Semantics(
      container: true,
      image: true,
      label: ozet,
      child: SizedBox(
        // Large text takes room from the drawing, so it grows a little with it.
        height: 160 + (olcek.scale(11) - 11) * 4,
        width: double.infinity,
        child: CustomPaint(
          painter: GrafikCizici(
            miktarlar: degerler,
            etiketler: etiketler,
            noktalar: noktalar,
            hedef: hedef,
            renk: renk,
            cizgi: tema.colorScheme.outlineVariant,
            hedefRengi: soluk,
            stil: (tema.textTheme.bodySmall ?? const TextStyle()).copyWith(color: soluk, fontSize: 11),
            olcek: olcek,
            cizgiGrafik: cizgiGrafik,
            sifirdan: sifirdan,
            tamSayi: tamSayi,
            etiketAraligi: 1,
          ),
        ),
      ),
    );
  }
}

/// "Sayıları tablo olarak göster": the numbers of the charts, closed until asked for.
class SayiTablosu extends StatelessWidget {
  const SayiTablosu({super.key, required this.basliklar, required this.satirlar});

  final List<String> basliklar;
  final List<List<String>> satirlar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    Widget hucre(String metin, {bool baslik = false, bool saga = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Text(
            metin,
            textAlign: saga ? TextAlign.right : TextAlign.left,
            style: baslik ? tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant) : tema.textTheme.bodySmall,
          ),
        );
    return ExpansionTile(
      title: const Text('Sayıları tablo olarak göster'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        Table(
          border: TableBorder(horizontalInside: BorderSide(color: tema.colorScheme.outlineVariant)),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {0: FlexColumnWidth(1.4)},
          children: [
            TableRow(children: [for (final (i, b) in basliklar.indexed) hucre(b, baslik: true, saga: i > 0)]),
            for (final satir in satirlar) TableRow(children: [for (final (i, h) in satir.indexed) hucre(h, saga: i > 0)]),
          ],
        ),
      ],
    );
  }
}
