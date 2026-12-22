import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/beyin.dart';
import '../../utils/metin.dart';

/// The searchable sheet of open tasks behind "Göreve bağla"; null when it is closed without a choice.
Future<AcikGorev?> gorevSeciciAc(BuildContext context, List<AcikGorev> gorevler) {
  return showModalBottomSheet<AcikGorev>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _GorevSecici(gorevler: gorevler),
  );
}

class _GorevSecici extends StatefulWidget {
  const _GorevSecici({required this.gorevler});

  final List<AcikGorev> gorevler;

  @override
  State<_GorevSecici> createState() => _GorevSeciciState();
}

class _GorevSeciciState extends State<_GorevSecici> {
  var _arama = '';

  String _altMetin(AcikGorev g) => [
        if ((g.projeAdi ?? g.proje) != null) (g.projeAdi ?? g.proje)!,
        if (g.bitis != null) DateFormat('d MMMM', 'tr').format(g.bitis!),
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final aranan = aramaMetni(_arama.trim());
    final liste = [
      for (final g in widget.gorevler)
        if (aramaMetni('${g.baslik} ${g.projeAdi ?? g.proje ?? ''}').contains(aranan)) g,
    ];
    final klavye = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: klavye),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const ValueKey('gorev-ara'),
                decoration: const InputDecoration(labelText: 'Görev ara', prefixIcon: Icon(LucideIcons.search, size: 18)),
                onChanged: (v) => setState(() => _arama = v),
              ),
            ),
            Expanded(
              child: liste.isEmpty
                  ? Center(child: Text(widget.gorevler.isEmpty ? 'Açık görev yok.' : 'Eşleşen görev yok.'))
                  : ListView.builder(
                      itemCount: liste.length,
                      itemBuilder: (context, i) {
                        final g = liste[i];
                        final alt = _altMetin(g);
                        return ListTile(
                          key: ValueKey('gorev-${g.kimlik}'),
                          title: Text(g.baslik),
                          subtitle: alt.isEmpty ? null : Text(alt),
                          onTap: () => Navigator.pop(context, g),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
