import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/bildirim_repository.dart';
import 'bildirim_sayisi_view_model.dart';

/// Bottom navigation: Bugün · Takvim · Yakala (in the middle, a round button) · İşler · Alışkanlıklar (K-0043). The bell and
/// the profile button are in each tab's top bar ([UstSagDugmeleri]).
class AnaIskele extends StatelessWidget {
  const AnaIskele({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    // Back on any tab but Bugün goes to Bugün first; only from Bugün does it leave the app.
    return ChangeNotifierProvider(
      create: (c) => BildirimSayisiViewModel(repo: c.read<BildirimRepository>(), esitleyici: c.read<Esitleyici>())..yukle(),
      child: PopScope(
        canPop: navigationShell.currentIndex == 0,
        onPopInvokedWithResult: (popOldu, _) {
          if (!popOldu) navigationShell.goBranch(0);
        },
        child: Builder(builder: _iskele),
      ),
    );
  }

  Widget _iskele(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        labelTextStyle: WidgetStateProperty.resolveWith(
          (durumlar) => tema.textTheme.labelMedium?.copyWith(
            fontSize: 11,
            color: durumlar.contains(WidgetState.selected) ? tema.colorScheme.onSurface : tema.colorScheme.onSurfaceVariant,
            fontWeight: durumlar.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        selectedIndex: navigationShell.currentIndex,
        // Tapping the current tab goes back to its first screen.
        onDestinationSelected: (i) => navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(LucideIcons.calendarCheck), label: 'Bugün'),
          NavigationDestination(icon: Icon(LucideIcons.calendarDays), label: 'Takvim'),
          NavigationDestination(
            icon: _YakalaDugmesi(secili: false),
            selectedIcon: _YakalaDugmesi(secili: true),
            label: 'Yakala',
          ),
          NavigationDestination(icon: Icon(LucideIcons.listTodo), label: 'İşler'),
          NavigationDestination(icon: Icon(LucideIcons.target), label: 'Alışkanlıklar'),
        ],
      ),
    );
  }
}

/// The middle tab's icon: a filled round button in the theme's primary colour, so capturing stands out from the others.
class _YakalaDugmesi extends StatelessWidget {
  const _YakalaDugmesi({required this.secili});

  final bool secili;

  @override
  Widget build(BuildContext context) {
    final renk = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: renk.primary,
        border: secili ? Border.all(color: renk.primary.withValues(alpha: 0.3), width: 4) : null,
      ),
      child: Icon(LucideIcons.pencil, color: renk.onPrimary, size: 22),
    );
  }
}
