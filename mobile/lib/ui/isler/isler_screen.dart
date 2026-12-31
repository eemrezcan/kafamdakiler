import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/isler.dart';
import '../../utils/metin.dart';
import '../core/widgets.dart';
import '../shell/ust_sag.dart';
import 'gorev_ekle_sheet.dart';
import 'gorev_satiri.dart';
import 'isler_view_model.dart';

/// The İşler tab (K-0046, layout A): every project on one screen, late ones first as the server orders them. A tap opens a project's
/// tasks, with "Bekleyenler" and "Yapılanlar" closed under them.
class IslerScreen extends StatelessWidget {
  const IslerScreen({super.key, required this.viewModel, this.bugunAlabilir = true, this.ekleyebilir = true, this.sahip = true});

  final IslerViewModel viewModel;

  /// The `plan.yaz` permission: "Bugüne al".
  final bool bugunAlabilir;

  /// The `gorev.yaz` permission: "Görev ekle".
  final bool ekleyebilir;

  /// Hiding projects and the hidden list.
  final bool sahip;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trBuyuk('Projeler ve görevler'),
              style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
            ),
            const Text('İşler'),
          ],
        ),
        actions: const [UstSagDugmeleri()],
      ),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final isler = viewModel.isler;
          if (isler == null) {
            final sorun = viewModel.sorun;
            if (sorun == null || viewModel.yukleniyor) return const YuklemeIskeleti(yukseklik: 56);
            return BosDurum(baslik: sorun.baslik, metin: sorun.metin, dugme: 'Tekrar dene', onPressed: viewModel.yukle);
          }
          return RefreshIndicator(
            onRefresh: viewModel.yukle,
            child: OrtaGenislik(child: _liste(context, isler)),
          );
        },
      ),
    );
  }

  Widget _liste(BuildContext context, Isler isler) {
    final tema = Theme.of(context);
    final soluk = TextStyle(color: tema.colorScheme.onSurfaceVariant);
    final sorun = viewModel.sorun;
    final gizlenenler = viewModel.gizlenenler;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (viewModel.cevrimdisi)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Çevrimdışısın; son okunan işler gösteriliyor.', style: soluk)),
        if (sorun != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('${sorun.baslik} ${sorun.metin}', style: TextStyle(color: tema.colorScheme.error)),
          ),
        if (isler.projeler.isEmpty)
          BosKart(
            key: const ValueKey('isler-bos'),
            metin: (gizlenenler?.isNotEmpty ?? false)
                ? 'Görünen proje yok. Gizlediklerini aşağıdan geri açabilirsin.'
                : 'Henüz proje ya da görev yok. Beyne proje ya da görev eklenince burada görünür.',
          ),
        for (final p in isler.projeler) _ProjeKarti(ekran: this, proje: p, bugun: isler.tarih),
        if (sahip && gizlenenler == null && (viewModel.cevrimdisi || sorun != null))
          Padding(padding: const EdgeInsets.all(8), child: Text('Gizlenenleri görmek için internet gerekiyor.', style: soluk)),
        if (sahip && (gizlenenler?.isNotEmpty ?? false)) ...[
          _Acilir(
            key: const ValueKey('isler-gizlenenler'),
            acik: viewModel.acikMi('_gizlenenler'),
            ad: 'Gizlenenler · ${gizlenenler!.length} proje',
            onTap: () => viewModel.ac('_gizlenenler'),
          ),
          if (viewModel.acikMi('_gizlenenler'))
            for (final g in gizlenenler)
              ListTile(
                key: ValueKey('gizli-${g.kimlik}'),
                minTileHeight: 56,
                contentPadding: const EdgeInsets.only(left: islerGirintisi),
                title: Text(g.ad),
                trailing: Semantics(
                  label: 'Geri aç: ${g.ad}',
                  button: true,
                  excludeSemantics: true,
                  onTap: () => _geriAc(context, g),
                  child: OutlinedButton(key: ValueKey('geri-ac-${g.kimlik}'), onPressed: () => _geriAc(context, g), child: const Text('Geri aç')),
                ),
              ),
        ],
      ],
    );
  }

  Future<void> _geriAc(BuildContext context, GizliProje p) async {
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await viewModel.geriAc(p);
    mesaj
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(hata ?? 'Proje geri açıldı')));
  }

  Future<void> _gizle(BuildContext context, IslerProje p) async {
    final mesaj = ScaffoldMessenger.of(context);
    final onay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('${p.ad} gizlensin mi?'),
        content: const Text(
          'Adı, görevleri ve bu projeye bağlı yapılacaklar ile hatırlatıcılar hiçbir ekranda ve bildirimde görünmez. '
          'Hiçbir şey silinmez; aşağıdaki “Gizlenenler”den geri açarsın.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(key: const ValueKey('gizle-onay'), onPressed: () => Navigator.pop(context, true), child: const Text('Gizle')),
        ],
      ),
    );
    if (onay != true) return;
    final hata = await viewModel.gizle(p);
    mesaj
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(hata ?? 'Proje gizlendi')));
  }
}

/// One project: its name with "N gecikti · M açık", and when open its tasks, the two closed sections and the project's buttons.
/// The four are told apart by ground and indent, as on the web: the open project's name on a tint, its tasks on the card, a section
/// and the buttons on the page's own ground.
class _ProjeKarti extends StatelessWidget {
  const _ProjeKarti({required this.ekran, required this.proje, required this.bugun});

  final IslerScreen ekran;
  final IslerProje proje;
  final DateTime bugun;

  IslerViewModel get _vm => ekran.viewModel;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = proje;
    final anahtar = p.anahtar;
    final acik = _vm.acikMi(anahtar);
    final cizgi = Divider(height: 1, color: tema.colorScheme.outlineVariant);
    final ekle = ekran.ekleyebilir && p.kimlik != null;
    final gizle = ekran.sahip && p.kimlik != null;
    final zemin = tema.scaffoldBackgroundColor;
    final soluk = tema.colorScheme.onSurfaceVariant;

    List<Widget> satirlar(List<IslerGorev> gorevler) => [
          for (final g in gorevler) ...[
            cizgi,
            GorevSatiri(
              key: ValueKey('gorev-${g.kimlik}'),
              gorev: g,
              bugun: bugun,
              bugunAlabilir: ekran.bugunAlabilir,
              onBugunAl: () => _vm.bugunAl(g),
              onBugundenCikar: () => _vm.bugundenCikar(g),
            ),
          ],
        ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        key: ValueKey('proje-$anahtar'),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Acilir(
              key: ValueKey('proje-baslik-$anahtar'),
              acik: acik,
              ad: p.ad,
              baslik: true,
              zemin: acik ? tema.colorScheme.primary.withValues(alpha: 0.1) : null,
              sag: Text.rich(
                TextSpan(children: [
                  if (p.gecikenSayisi > 0) ...[
                    TextSpan(text: '${p.gecikenSayisi} gecikti', style: TextStyle(color: tema.colorScheme.error)),
                    const TextSpan(text: ' · '),
                  ],
                  TextSpan(text: p.acikSayisi > 0 ? '${p.acikSayisi} açık' : 'açık görev yok'),
                ]),
                textAlign: TextAlign.end,
                style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant),
              ),
              onTap: () => _vm.ac(anahtar),
            ),
            if (acik) ...[
              ...satirlar(p.acik),
              for (final (bolum, ad, gorevler) in [('bekleyen', 'Bekleyenler', p.bekleyen), ('yapilan', 'Yapılanlar', p.yapilan)])
                if (gorevler.isNotEmpty) ...[
                  cizgi,
                  _Acilir(
                    key: ValueKey('bolum-$anahtar/$bolum'),
                    acik: _vm.acikMi('$anahtar/$bolum'),
                    ad: ad,
                    zemin: zemin,
                    sag: _Sayi(gorevler.length),
                    onTap: () => _vm.ac('$anahtar/$bolum'),
                  ),
                  if (_vm.acikMi('$anahtar/$bolum'))
                    if (bolum == 'bekleyen')
                      ...satirlar(gorevler)
                    else
                      for (final g in gorevler)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(islerGirintisi, 10, 16, 10),
                          child: Text(g.baslik, style: TextStyle(color: tema.colorScheme.onSurfaceVariant)),
                        ),
                ],
              if (ekle || gizle) ...[
                cizgi,
                Container(
                  color: zemin,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      if (ekle)
                        TextButton.icon(
                          key: ValueKey('gorev-ekle-$anahtar'),
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                          onPressed: () => gorevEkleAc(context, viewModel: _vm, proje: p, bugunAlabilir: ekran.bugunAlabilir),
                          icon: const Icon(LucideIcons.plus, size: 18),
                          label: const Text('Görev ekle'),
                        ),
                      if (gizle)
                        TextButton.icon(
                          key: ValueKey('gizle-$anahtar'),
                          style: TextButton.styleFrom(foregroundColor: soluk, padding: const EdgeInsets.symmetric(horizontal: 12)),
                          onPressed: () => ekran._gizle(context, p),
                          icon: const Icon(LucideIcons.eyeOff, size: 16),
                          label: const Text('Bu projeyi gizle'),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// How many tasks a section holds, on a small round ground.
class _Sayi extends StatelessWidget {
  const _Sayi(this.sayi);

  final int sayi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 26),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: ShapeDecoration(color: tema.colorScheme.primary.withValues(alpha: 0.12), shape: const StadiumBorder()),
      child: Text('$sayi', textAlign: TextAlign.center, style: tema.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
    );
  }
}

/// A tappable line with a chevron: a project, one of its sections, or the hidden list.
class _Acilir extends StatelessWidget {
  const _Acilir({super.key, required this.acik, required this.ad, required this.onTap, this.sag, this.baslik = false, this.zemin});

  final bool acik;
  final String ad;
  final VoidCallback onTap;
  final Widget? sag;

  /// A project's name is drawn as a title, the rest quietly.
  final bool baslik;

  /// The ground of the line; the card's own when null.
  final Color? zemin;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    return Semantics(
      expanded: acik,
      child: Material(
        color: zemin ?? Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: zemin == null || baslik ? 56 : 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
              child: Row(
                children: [
                  Icon(acik ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 18, color: soluk),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Text(
                      ad,
                      style: baslik
                          ? tema.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)
                          : tema.textTheme.bodyMedium?.copyWith(color: soluk, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (sag != null) ...[const SizedBox(width: 8), Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: sag))],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
