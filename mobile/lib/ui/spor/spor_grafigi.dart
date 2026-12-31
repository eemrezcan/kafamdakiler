/// What the workout charts show under the range chips, the same as the web's pages.
library;

import 'package:flutter/material.dart';

import '../../data/models/spor.dart';
import '../../utils/olcum_metinleri.dart';
import '../olcum/olcum_grafigi.dart';
import '../olcum/olcum_ortak.dart';

String _donem(SporGrafik g, DateTime bugun) =>
    '${tarihAdi(g.baslangic, bugun)} – ${tarihAdi(g.bitis, bugun)} · ${g.adim == 'ay' ? 'aylık' : 'haftalık'}';

List<String> _etiketler(SporGrafik g) => [for (final n in g.noktalar) g.adim == 'ay' ? ayAdi(n.baslangic) : kisaTarih(n.baslangic)];

/// The sentence a screen reader gets for a chart: the period and the largest of its slots.
String _ozet(String ad, SporGrafik g, DateTime bugun, List<double?> degerler, String Function(double) yaz) {
  final etiketler = _etiketler(g);
  var en = -1;
  for (var i = 0; i < degerler.length; i++) {
    final v = degerler[i];
    if (v != null && v > 0 && (en < 0 || v > degerler[en]!)) en = i;
  }
  final enCok = en < 0 ? '' : ', en yüksek ${yaz(degerler[en]!)} (${etiketler[en]})';
  return '$ad grafiği, ${_donem(g, bugun)}$enCok.';
}

Widget _baslik(BuildContext context, String metin) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(metin, style: Theme.of(context).textTheme.titleSmall),
    );

/// All workouts of the period: count, volume and sets per muscle group.
List<Widget> sporGrafigi(BuildContext context, SporGrafik g, DateTime bugun) {
  if (g.antrenmanSayisi == 0) {
    return [Soluk(_donem(g, bugun)), const SizedBox(height: 8), const Soluk('Bu dönemde antrenman yok.')];
  }
  final etiketler = _etiketler(g);
  final sayilar = [for (final n in g.noktalar) n.antrenmanSayisi.toDouble()];
  final hacimler = [for (final n in g.noktalar) n.hacim];
  return [
    Soluk(_donem(g, bugun)),
    const SizedBox(height: 12),
    Sayilar([('Antrenman', '${g.antrenmanSayisi}'), ('Set', '${g.setSayisi}'), ('Hacim', hacimMetni(g.hacim))]),
    _baslik(context, 'Antrenman sayısı'),
    OlcumGrafigi(
      ozet: _ozet('Antrenman sayısı', g, bugun, sayilar, (v) => '${v.round()} antrenman'),
      degerler: sayilar,
      etiketler: etiketler,
      tamSayi: true,
    ),
    _baslik(context, 'Hacim (kg)'),
    OlcumGrafigi(ozet: _ozet('Hacim', g, bugun, hacimler, hacimMetni), degerler: hacimler, etiketler: etiketler),
    SayiTablosu(
      basliklar: [g.adim == 'ay' ? 'Ay' : 'Hafta', 'Antrenman', 'Set', 'Hacim'],
      satirlar: [
        for (final (i, n) in g.noktalar.indexed) [etiketler[i], '${n.antrenmanSayisi}', '${n.setSayisi}', hacimMetni(n.hacim)],
      ],
    ),
    _baslik(context, 'Kas grubu başına set'),
    for (final k in g.kasGruplari)
      MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(k.kasGrubu.ad),
              Soluk('haftada ortalama ${ondalik(k.haftalikOrtalama)} · bu hafta ${k.buHafta}'),
            ],
          ),
        ),
      ),
  ];
}

/// One exercise: the heaviest set and the volume.
List<Widget> hareketGrafigi(BuildContext context, SporGrafik g, DateTime bugun, {required String ad}) {
  if (g.setSayisi == 0) {
    return [Soluk(_donem(g, bugun)), const SizedBox(height: 8), const Soluk('Bu dönemde bu hareket yapılmadı.')];
  }
  final etiketler = _etiketler(g);
  // A timed or bodyweight exercise may have no weight at all: then there is nothing to draw for it.
  final enAgir = g.enAgir;
  final agirlar = [for (final n in g.noktalar) n.enAgir];
  final hacimler = [for (final n in g.noktalar) n.hacim];
  return [
    Soluk(_donem(g, bugun)),
    const SizedBox(height: 12),
    Sayilar([
      ('Antrenman', '${g.antrenmanSayisi}'),
      ('Set', '${g.setSayisi}'),
      if (enAgir != null) ...[('En ağır set', kgMetni(enAgir)), ('Hacim', hacimMetni(g.hacim))],
    ]),
    if (enAgir != null) ...[
      _baslik(context, 'En ağır set (kg)'),
      OlcumGrafigi(
        ozet: _ozet('$ad en ağır set', g, bugun, agirlar, kgMetni),
        degerler: agirlar,
        etiketler: etiketler,
        cizgiGrafik: true,
        sifirdan: false,
      ),
      _baslik(context, 'Hacim (kg)'),
      OlcumGrafigi(ozet: _ozet('$ad hacim', g, bugun, hacimler, hacimMetni), degerler: hacimler, etiketler: etiketler),
    ],
    SayiTablosu(
      basliklar: [g.adim == 'ay' ? 'Ay' : 'Hafta', 'Set', 'En ağır', 'Hacim'],
      satirlar: [
        for (final (i, n) in g.noktalar.indexed)
          [etiketler[i], '${n.setSayisi}', n.enAgir == null ? 'yok' : kgMetni(n.enAgir!), hacimMetni(n.hacim)],
      ],
    ),
  ];
}
