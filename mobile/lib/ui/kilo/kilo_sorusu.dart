import 'package:flutter/material.dart';

import '../../utils/olcum_metinleri.dart';

const gecersizKilo = 'Kiloyu sayı olarak yaz, ör. 82,5.';

/// "82 yerine 92 yazdın, doğru mu?" for a number far from the one before; true to write it anyway.
Future<bool> kiloSorusu(BuildContext context, double onceki, double yeni) async {
  final evet = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text('${ondalik(onceki)} yerine ${ondalik(yeni)} yazdın, doğru mu?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Düzelt')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Evet, kaydet')),
      ],
    ),
  );
  return evet == true;
}
