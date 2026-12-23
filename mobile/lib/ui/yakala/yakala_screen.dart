import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../shell/bos_sekme.dart';

/// The Yakala tab, not built yet.
class YakalaScreen extends StatelessWidget {
  const YakalaScreen({super.key});

  @override
  Widget build(BuildContext context) => const BosSekme(
        ustSatir: 'Aklındakiler',
        ad: 'Yakala',
        ikon: LucideIcons.pencil,
        cumle: 'Aklına geleni yazıyla, sesle ya da fotoğrafla buraya bırakacaksın. Bu ekran hazırlanıyor.',
      );
}
