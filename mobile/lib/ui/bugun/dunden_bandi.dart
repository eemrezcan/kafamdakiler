import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/gun_gorunum.dart';
import '../core/dugme_stilleri.dart';

/// "Dünden kaldı: Market": an item yesterday's plan left open, with "Bugüne al" and "Bırak". Without [onAl] and [onBirak]
/// (someone who may not write) it is a plain line.
class DundenBandi extends StatelessWidget {
  const DundenBandi({super.key, required this.dunden, this.onAl, this.onBirak});

  final DundenKalan dunden;
  final VoidCallback? onAl;
  final VoidCallback? onBirak;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final zemin = Color.lerp(tema.colorScheme.surface, tema.colorScheme.secondary, tema.brightness == Brightness.dark ? 0.16 : 0.1)!;
    // One compact band: the title on the left (two lines at most), the two small buttons on the right.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        margin: EdgeInsets.zero,
        color: zemin,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
          child: Row(
            children: [
              Icon(LucideIcons.undo2, size: 16, color: tema.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Dünden kaldı: '),
                    TextSpan(text: dunden.baslik, style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (dunden.tahminDk != null) // The time stays in one piece at the end of a line.
                      TextSpan(text: ' ·\u00a0${sureMetni(dunden.tahminDk!).replaceAll(' ', '\u00a0')}'),
                  ]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.bodyMedium,
                ),
              ),
              if (onBirak != null)
                TextButton(key: ValueKey('dunden-birak-${dunden.maddeId}'), style: kompaktDugme(context), onPressed: onBirak, child: const Text('Bırak')),
              if (onAl != null)
                FilledButton.tonal(key: ValueKey('dunden-al-${dunden.maddeId}'), style: kompaktTonalDugme(context), onPressed: onAl, child: const Text('Bugüne al')),
            ],
          ),
        ),
      ),
    );
  }
}
