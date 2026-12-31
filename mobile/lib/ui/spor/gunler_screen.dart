import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/spor.dart';
import '../olcum/olcum_ortak.dart';
import 'gunler_view_model.dart';

class GunlerScreen extends StatelessWidget {
  const GunlerScreen({super.key, required this.viewModel, required this.yazabilir});

  final GunlerViewModel viewModel;
  final bool yazabilir;

  Future<void> _ac(BuildContext context, String id) async {
    await context.push('/spor/gun/$id');
    if (context.mounted) await viewModel.yukle();
  }

  Future<void> _ekle(BuildContext context) async {
    final ad = await metinSorusu(context, baslik: 'Gün ekle', etiket: 'Ad', dugme: 'Ekle');
    if (ad == null) return;
    final (gun, hata) = await viewModel.ekle(ad);
    if (!context.mounted) return;
    if (gun == null) {
      kisaMesaj(ScaffoldMessenger.of(context), hata!);
    } else {
      await _ac(context, gun.id);
    }
  }

  Future<void> _tasi(BuildContext context, int i, int yon) async {
    final hata = await viewModel.tasi(i, yon);
    if (hata != null && context.mounted) kisaMesaj(ScaffoldMessenger.of(context), hata);
  }

  Widget _gun(BuildContext context, AntrenmanGunu g, {Widget? sonda}) => ListTile(
        key: ValueKey('gun-${g.id}'),
        contentPadding: EdgeInsets.zero,
        title: Text(g.ad),
        subtitle: Text(g.hareketler.isEmpty ? 'Henüz hareket yok' : g.hareketler.map((h) => h.hareketAdi).join(', ')),
        trailing: sonda,
        onTap: () => _ac(context, g.id),
      );

  Widget _ok(BuildContext context, AntrenmanGunu g, int i, int yon, bool acik) => IconButton(
        tooltip: '${g.ad} gününü ${yon < 0 ? 'yukarı' : 'aşağı'} taşı',
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        // The row's own icon colour would hide that the first cannot go up.
        style: IconButton.styleFrom(disabledForegroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)),
        icon: Icon(yon < 0 ? LucideIcons.arrowUp : LucideIcons.arrowDown, size: 20),
        onPressed: acik ? () => _tasi(context, i, yon) : null,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Antrenman günleri')),
        body: OlcumGovdesi<Gunler>(
          viewModel: viewModel,
          govde: (context, veri) => [
            const Padding(padding: EdgeInsets.only(bottom: 12), child: Soluk('Günler bu sırayla döner.')),
            if (veri.cevrimdisi) const CevrimdisiNotu(),
            if (veri.gunler.isEmpty)
              const Bolum(children: [
                Text('Henüz gün yok.'),
                SizedBox(height: 8),
                Soluk('Ör. “İtiş”, “Çekiş”, “Bacak”. Her güne hareketlerini ve set sayılarını yazarsın.'),
              ])
            else
              Bolum(children: [
                for (final (i, g) in veri.gunler.indexed)
                  _gun(
                    context,
                    g,
                    sonda: yazabilir
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ok(context, g, i, -1, i > 0),
                              _ok(context, g, i, 1, i < veri.gunler.length - 1),
                            ],
                          )
                        : null,
                  ),
              ]),
            if (yazabilir)
              FilledButton.icon(
                onPressed: () => _ekle(context),
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Gün ekle'),
              ),
            if (veri.arsiv.isNotEmpty)
              ExpansionTile(
                title: Text('Arşiv (${veri.arsiv.length})'),
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                collapsedShape: const Border(),
                children: [for (final g in veri.arsiv) _gun(context, g)],
              ),
          ],
        ),
      );
}
