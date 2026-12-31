import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/isler.dart';
import 'isler_view_model.dart';

/// "Görev ekle" of a project: a title and, if wanted, the day it ends.
Future<void> gorevEkleAc(BuildContext context, {required IslerViewModel viewModel, required IslerProje proje}) async {
  final mesaj = ScaffoldMessenger.of(context);
  final gorev = await showModalBottomSheet<({String baslik, DateTime? bitis})>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _GorevEkle(proje: proje.ad),
  );
  if (gorev == null) return;
  await viewModel.gorevEkle(proje: proje.kimlik!, baslik: gorev.baslik, bitis: gorev.bitis);
  mesaj
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Görev eklendi')));
}

class _GorevEkle extends StatefulWidget {
  const _GorevEkle({required this.proje});

  final String proje;

  @override
  State<_GorevEkle> createState() => _GorevEkleState();
}

class _GorevEkleState extends State<_GorevEkle> {
  final _baslik = TextEditingController();
  DateTime? _bitis;

  @override
  void dispose() {
    _baslik.dispose();
    super.dispose();
  }

  Future<void> _gunSec() async {
    final simdi = DateTime.now();
    final gun = await showDatePicker(
      context: context,
      initialDate: _bitis ?? simdi,
      firstDate: DateTime(simdi.year - 1),
      lastDate: DateTime(simdi.year + 5),
    );
    if (gun != null) setState(() => _bitis = DateTime.utc(gun.year, gun.month, gun.day));
  }

  void _ekle() {
    final baslik = _baslik.text.trim();
    // A second tap while the sheet is closing must not pop the screen under it.
    if (baslik.isEmpty || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    Navigator.pop(context, (baslik: baslik, bitis: _bitis));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.proje, style: tema.textTheme.bodyMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('gorev-baslik'),
              controller: _baslik,
              autofocus: true,
              maxLength: 200,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'Yeni görev'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _ekle(),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('gorev-bitis'),
                    onPressed: _gunSec,
                    icon: const Icon(LucideIcons.calendar, size: 18),
                    label: Text(_bitis == null ? 'Bitiş (isteğe bağlı)' : DateFormat('d MMMM yyyy', 'tr').format(_bitis!)),
                  ),
                ),
                if (_bitis != null)
                  IconButton(
                    tooltip: 'Bitişi kaldır',
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: const Icon(LucideIcons.x),
                    onPressed: () => setState(() => _bitis = null),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(key: const ValueKey('gorev-kaydet'), onPressed: _baslik.text.trim().isEmpty ? null : _ekle, child: const Text('Ekle')),
          ],
        ),
      ),
    );
  }
}
