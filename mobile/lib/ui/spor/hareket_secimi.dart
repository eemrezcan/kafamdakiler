import 'package:flutter/material.dart';

import '../../data/models/spor.dart';
import '../../utils/metin.dart';

/// A bottom sheet that picks an exercise; null when closed. With [kasaGore] they are listed under their muscle groups,
/// otherwise in the order given.
Future<Hareket?> hareketSec(
  BuildContext context, {
  required String baslik,
  required List<Hareket> hareketler,
  bool kasaGore = true,
}) =>
    showModalBottomSheet<Hareket>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final tema = Theme.of(context);
        Widget satir(Hareket h) => ListTile(
              title: Text(h.ad),
              subtitle: kasaGore ? null : Text(h.kasGrubu.ad),
              onTap: () => Navigator.pop(context, h),
            );
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Semantics(header: true, child: Text(baslik, style: tema.textTheme.titleMedium)),
              ),
              if (!kasaGore)
                for (final h in hareketler) satir(h)
              else
                for (final grup in KasGrubu.values)
                  if (hareketler.any((h) => h.kasGrubu == grup)) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        trBuyuk(grup.ad),
                        style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
                      ),
                    ),
                    for (final h in hareketler.where((h) => h.kasGrubu == grup)) satir(h),
                  ],
            ],
          ),
        );
      },
    );
