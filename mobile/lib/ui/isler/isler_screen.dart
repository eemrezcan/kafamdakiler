import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../shell/bos_sekme.dart';

/// The İşler tab, not built yet.
class IslerScreen extends StatelessWidget {
  const IslerScreen({super.key});

  @override
  Widget build(BuildContext context) => const BosSekme(
        ustSatir: 'Projeler ve görevler',
        ad: 'İşler',
        ikon: LucideIcons.listTodo,
        cumle: 'Projelerin ve görevlerin burada duracak; istediğini bugüne alacaksın. Bu ekran hazırlanıyor.',
      );
}
