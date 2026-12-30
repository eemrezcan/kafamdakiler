import 'package:flutter/material.dart';

import '../../utils/metin.dart';
import '../core/widgets.dart';
import 'ust_sag.dart';

/// A tab whose content is not built yet (K-0043/m04): the same header as the other tabs and, in the middle, what it will be
/// for. No button and no way into an old screen.
class BosSekme extends StatelessWidget {
  const BosSekme({super.key, required this.ustSatir, required this.ad, required this.ikon, required this.cumle});

  final String ustSatir;
  final String ad;
  final IconData ikon;
  final String cumle;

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
              trBuyuk(ustSatir),
              style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
            ),
            Text(ad),
          ],
        ),
        actions: const [UstSagDugmeleri()],
      ),
      body: BosDurum(ikon: ikon, baslik: 'Henüz bir şey yok', metin: cumle),
    );
  }
}
