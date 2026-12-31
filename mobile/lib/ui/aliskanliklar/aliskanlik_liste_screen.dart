import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/models/aliskanlik.dart';
import '../../data/repositories/kullanici_repository.dart';
import '../../utils/metin.dart';
import '../bugun/sayi_giris_dialog.dart';
import '../core/widgets.dart';
import '../olcum/olcum_bolumu.dart';
import '../shell/ust_sag.dart';
import 'aliskanlik_form_screen.dart';
import 'aliskanlik_karti.dart';
import 'aliskanlik_liste_view_model.dart';

/// The Alışkanlıklar tab (K-0024), the same order as the web page: the date, today's habits, the ones not planned today, the
/// archive row and the + button. A card is held and dragged inside its section to reorder it. The archive is the same cards.
class AliskanlikListeScreen extends StatelessWidget {
  const AliskanlikListeScreen({super.key, required this.viewModel, this.olcum});

  final AliskanlikListeViewModel viewModel;

  /// The Spor and Kilo cards under the habits (K-0048).
  final OlcumOzetiViewModel? olcum;

  /// The words of the web; the button of the card itself takes the tick back, so the message carries no "Geri al".
  Future<void> _tik(BuildContext context, Aliskanlik a) async {
    final mesaj = ScaffoldMessenger.of(context);
    final onceki = await viewModel.tikDegistir(a);
    mesaj
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(onceki >= 1 ? 'Geri alındı' : 'İşaretlendi'),
        duration: const Duration(milliseconds: 2200),
      ));
  }

  Future<void> _sayiGir(BuildContext context, Aliskanlik a) async {
    final yeni = await sayiGirisDialogu(context, baslik: a.ad, mevcut: a.bugun?.miktar ?? 0, birim: a.birim);
    if (yeni != null) await viewModel.miktarYaz(a, yeni);
  }

  Future<void> _sirala(BuildContext context, bool planliBolum, int eski, int yeni) async {
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await viewModel.siraDegistir(planliBolum: planliBolum, eski: eski, yeni: yeni);
    if (hata != null) {
      mesaj
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(hata)));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only the Sahip role writes (M07).
    final sahip = context.watch<KullaniciRepository>().sahip;
    final tema = Theme.of(context);
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final arsiv = viewModel.arsiv;
        return PopScope(
          // Back from the archive returns to the habits, not out of the tab.
          canPop: !arsiv,
          onPopInvokedWithResult: (cikti, _) {
            if (!cikti) viewModel.arsivGoster(false);
          },
          child: Scaffold(
            appBar: AppBar(
              toolbarHeight: 64,
              leading: arsiv ? BackButton(onPressed: () => viewModel.arsivGoster(false)) : null,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trBuyuk(arsiv ? 'Alışkanlıklar' : DateFormat('EEEE, d MMMM', 'tr').format(viewModel.bugun)),
                    style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
                  ),
                  Text(arsiv ? 'Arşiv' : 'Alışkanlıklar'),
                ],
              ),
              actions: const [UstSagDugmeleri()],
            ),
            floatingActionButton: sahip && !arsiv
                ? KlavyedeGizlenen(
                    child: FloatingActionButton(
                      key: const ValueKey('aliskanlik-yeni'),
                      heroTag: 'aliskanlik-yeni',
                      tooltip: 'Yeni alışkanlık',
                      onPressed: () => aliskanlikFormuAc(context),
                      child: const Icon(LucideIcons.plus),
                    ),
                  )
                : null,
            body: _govde(context, sahip),
          ),
        );
      },
    );
  }

  Widget _govde(BuildContext context, bool sahip) {
    final liste = viewModel.liste;
    if (liste == null) {
      if (viewModel.yukleniyor) return const YuklemeIskeleti(yukseklik: 72);
      return BosDurum(metin: viewModel.hata ?? 'Liste alınamadı.', dugme: 'Tekrar dene', onPressed: viewModel.yukle);
    }
    final soluk = Theme.of(context).colorScheme.onSurfaceVariant;
    const kenar = EdgeInsets.symmetric(horizontal: 16);
    Widget kutu(Widget child) => SliverPadding(padding: kenar, sliver: SliverToBoxAdapter(child: child));

    return RefreshIndicator(
      onRefresh: () => Future.wait([viewModel.yukle(), ?olcum?.yukle()]),
      child: OrtaGenislik(
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            if (liste.isEmpty)
              kutu(Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Text(
                      viewModel.arsiv ? 'Arşivde alışkanlık yok.' : 'Henüz alışkanlık yok.',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    if (!viewModel.arsiv && sahip) ...[
                      const SizedBox(height: 8),
                      Text('Sağ alttaki + ile ekle.', style: TextStyle(color: soluk), textAlign: TextAlign.center),
                    ],
                  ],
                ),
              ))
            else if (viewModel.arsiv)
              _bolum(context, liste, sahip, soluk: false, planliBolum: null)
            else ...[
              if (viewModel.planli.isNotEmpty) ...[
                kutu(_Baslik('Bugün · ${viewModel.tamam} / ${viewModel.planli.length}')),
                _bolum(context, viewModel.planli, sahip, soluk: false, planliBolum: true),
              ],
              if (viewModel.digerleri.isNotEmpty) ...[
                kutu(const _Baslik('Bugün planlı değil')),
                _bolum(context, viewModel.digerleri, sahip, soluk: true, planliBolum: false),
              ],
            ],
            if (!viewModel.arsiv)
              kutu(Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: const ValueKey('arsiv-satiri'),
                    leading: const Icon(LucideIcons.archive, size: 20),
                    title: const Text('Arşiv'),
                    trailing: const Icon(LucideIcons.chevronRight, size: 20),
                    onTap: () => viewModel.arsivGoster(true),
                  ),
                ),
              )),
            if (!viewModel.arsiv && olcum != null) kutu(OlcumBolumu(viewModel: olcum!)),
            // Room under the last row, so the + button never covers it.
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
    );
  }

  /// The cards of one section; [planliBolum] null (the archive) or a reader turns dragging off.
  Widget _bolum(BuildContext context, List<Aliskanlik> bolum, bool sahip, {required bool soluk, required bool? planliBolum}) {
    final surukle = sahip && planliBolum != null;
    Widget kart(BuildContext context, int i) {
      final a = bolum[i];
      Widget icerik = AliskanlikKarti(
        aliskanlik: a,
        yazabilir: sahip,
        onTik: () => _tik(context, a),
        onMiktar: (a, yeni) => viewModel.miktarYaz(a, yeni),
        onSayiGir: () => _sayiGir(context, a),
      );
      if (soluk) icerik = Opacity(opacity: 0.75, child: icerik);
      icerik = Padding(padding: const EdgeInsets.only(bottom: 16), child: icerik);
      return surukle
          ? ReorderableDelayedDragStartListener(key: ValueKey(a.id), index: i, child: icerik)
          : KeyedSubtree(key: ValueKey(a.id), child: icerik);
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: surukle
          ? SliverReorderableList(
              itemCount: bolum.length,
              itemBuilder: kart,
              onReorderItem: (eski, yeni) => _sirala(context, planliBolum, eski, yeni),
              proxyDecorator: (child, _, _) => Material(color: Colors.transparent, child: child),
            )
          : SliverList.builder(itemCount: bolum.length, itemBuilder: kart),
    );
  }
}

/// A section's heading, like the ones of Bugün.
class _Baslik extends StatelessWidget {
  const _Baslik(this.metin);

  final String metin;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(
        trBuyuk(metin),
        style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600),
      ),
    );
  }
}
