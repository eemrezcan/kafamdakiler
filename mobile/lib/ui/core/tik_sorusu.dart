import 'package:flutter/material.dart';

import '../../data/models/gun_gorunum.dart';

var _acik = false;

/// "Tamamen mi, bugünlük mü?" for a tick on something that hangs on a task (K-0046/m03), the one question of every tick in the app;
/// null when it is closed without an answer, then nothing is written. A second call while the question is up answers null.
Future<TikSecimi?> tikSorusu(BuildContext context, String baslik) async {
  if (_acik) return null;
  _acik = true;
  try {
    return await showDialog<TikSecimi>(context: context, builder: (_) => _TikSorusu(baslik: baslik));
  } finally {
    _acik = false;
  }
}

class _TikSorusu extends StatelessWidget {
  const _TikSorusu({required this.baslik});

  final String baslik;

  void _cevapla(BuildContext context, TikSecimi? secim) {
    // The dialog can be tapped again while it is closing; only the first tap may pop.
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context, secim);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // Room around a label that takes two lines on a narrow screen with large text.
    const bosluk = EdgeInsets.symmetric(horizontal: 12, vertical: 10);
    return AlertDialog(
      scrollable: true,
      title: const Text('Tamamen mi, bugünlük mü?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(baslik, style: tema.textTheme.bodyMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('tik-tamamen'),
            style: FilledButton.styleFrom(padding: bosluk),
            onPressed: () => _cevapla(context, TikSecimi.tamamen),
            child: const Text('Tamamen: görev de biter', textAlign: TextAlign.center),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const ValueKey('tik-bugunluk'),
            style: OutlinedButton.styleFrom(padding: bosluk),
            onPressed: () => _cevapla(context, TikSecimi.bugunluk),
            child: const Text('Bugünlük: görev açık kalır', textAlign: TextAlign.center),
          ),
          const SizedBox(height: 4),
          TextButton(key: const ValueKey('tik-vazgec'), onPressed: () => _cevapla(context, null), child: const Text('Vazgeç')),
        ],
      ),
    );
  }
}
