import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../routing/router.dart';

/// The magnifier that opens the search page; no screen shows it until search moves to İşler (K-0043/m03).
class AraDugmesi extends StatelessWidget {
  const AraDugmesi({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Ara',
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: const Icon(LucideIcons.search),
        onPressed: () => context.push(Rotalar.ara),
      );
}
