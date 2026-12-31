import 'package:flutter/material.dart';

import '../../data/models/gun_gorunum.dart';
import '../core/tik_sorusu.dart';
import 'gun_view_model.dart';

/// The "yaptım" box of a row on Bugün and Takvim: asks when the row hangs on a task, writes, and says what happened with "Geri al"
/// where the tick can be taken back.
Future<void> tikAt(BuildContext context, GunViewModel gun, Yapilacak oge) async {
  final mesaj = ScaffoldMessenger.of(context);
  TikSecimi? secim;
  if (tikSorulur(oge)) {
    secim = await tikSorusu(context, oge.baslik);
    if (secim == null) return;
  }
  final kayit = await gun.yaptim(oge, secim: secim);

  final String metin;
  VoidCallback? geriAl;
  if (kayit == null) {
    // Only a finished task row has no way back (an event and a row not sent yet have no box to press).
    if (!oge.yapildi) return;
    metin = 'Biten görev buradan yeniden açılamaz.';
  } else if (oge.yapildi) {
    metin = '${oge.baslik}: işaret kaldırıldı';
  } else if (secim == TikSecimi.bugunluk) {
    metin = '${oge.baslik}: bugünlük kapandı; görev açık';
    geriAl = () => gun.yaptimGeriAl(kayit);
  } else {
    metin = '${oge.baslik}: yapıldı';
    // A finished task cannot be reopened from here (the server answers 409 "gorev-geri-alinamaz").
    if (secim == null && oge.tur != YapilacakTuru.gorev) geriAl = () => gun.yaptim(oge.copyWith(durum: 'yapildi'));
  }
  mesaj
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(metin),
      action: geriAl == null ? null : SnackBarAction(label: 'Geri al', onPressed: geriAl),
      // With an action Flutter keeps the message until it is dismissed, over the + button.
      persist: false,
    ));
}
