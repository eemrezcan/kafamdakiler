import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/eylem.dart';
import '../../data/models/yonetim.dart';
import '../../utils/eylem_gorunum.dart';
import '../core/widgets.dart';
import 'asistan_sifre_dialog.dart';
import 'izin_gruplari.dart';
import 'yonetim_view_model.dart';

/// The Sahip's management screen (M07): the Asistan's permissions (with their
/// keys) and the brain status.
class YonetimScreen extends StatelessWidget {
  const YonetimScreen({super.key, required this.viewModel});

  final YonetimViewModel viewModel;

  // Takes the messenger before the call is awaited, so no BuildContext crosses the wait.
  void _bildir(ScaffoldMessengerState messenger, String? mesaj) {
    if (mesaj == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mesaj)));
  }

  Future<void> _asistanSifresi(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final yenilendi = await showDialog<bool>(
      context: context,
      builder: (context) => AsistanSifreDialog(gonder: viewModel.asistanSifresiniYenile),
    );
    if (yenilendi == true) _bildir(messenger, 'Asistan\'ın şifresi değişti, oturumları kapatıldı.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yönetim')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          if (viewModel.beyin == null) {
            if (viewModel.hata != null) {
              return BosDurum(
                ikon: LucideIcons.triangleAlert,
                metin: viewModel.hata!,
                dugme: 'Tekrar dene',
                onPressed: viewModel.yukle,
              );
            }
            return const YuklemeIskeleti(yukseklik: 72);
          }
          return RefreshIndicator(
            onRefresh: viewModel.yukle,
            child: OrtaGenislik(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                // Room for the floating "Yakala" button under the last row.
                padding: listeKenarlari(ust: 8),
                children: [
                  _Baslik('Asistan\'ın izinleri', ipucu: 'Yazar, okumayı da kapsar. Değişiklik Asistan\'ın bir sonraki isteğinde geçerli olur.'),
                  for (final grup in izinGruplari)
                    _IzinKarti(
                      grup: grup,
                      seviye: viewModel.seviye(grup),
                      mesgul: viewModel.grupMesgulMu(grup),
                      onSec: (seviye) async {
                        final messenger = ScaffoldMessenger.of(context);
                        _bildir(messenger, await viewModel.grupAyarla(grup, seviye));
                      },
                    ),
                  const _Baslik(
                    'Öneriler',
                    ipucu: 'Hiçbir öneri kendiliğinden uygulanmaz. Bir türden öneri istemiyorsan "Önerme" seç; istediğin zaman buradan geri açarsın.',
                  ),
                  if (viewModel.eylemKipleri.isEmpty)
                    const Padding(padding: EdgeInsets.all(8), child: Text('Tanımlı eylem türü yok.')),
                  for (final k in viewModel.eylemKipleri)
                    _KipKarti(
                      kayit: k,
                      mesgul: viewModel.kipMesgulMu(k.tur),
                      onSec: (kip) async {
                        final messenger = ScaffoldMessenger.of(context);
                        _bildir(messenger, await viewModel.kipDegistir(k, kip));
                      },
                    ),
                  const _Baslik('Google'),
                  _GoogleKarti(
                    viewModel: viewModel,
                    onEsitle: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      _bildir(messenger, await viewModel.simdiEsitle());
                    },
                  ),
                  const _Baslik('Gmail', ipucu: 'Gelen maillerden öneri çıkar. Öneriler onayını bekler; sen onaylamadan hiçbir şey yapılmaz.'),
                  _GmailKarti(viewModel: viewModel),
                  const SizedBox(height: 8),
                  Card(
                    child: ExpansionTile(
                      key: const ValueKey('gelismis'),
                      title: const Text('Gelişmiş'),
                      subtitle: const Text('Tek tek izinler'),
                      shape: const Border(),
                      collapsedShape: const Border(),
                      childrenPadding: const EdgeInsets.only(bottom: 8),
                      children: [
                        for (final izin in viewModel.izinler)
                          SwitchListTile(
                            key: ValueKey('izin-${izin.izin}'),
                            title: Text(izin.izin),
                            subtitle: Text(izin.aciklama),
                            value: izin.acik,
                            onChanged: viewModel.izinMesgulMu(izin.izin)
                                ? null
                                : (acik) async {
                                    final messenger = ScaffoldMessenger.of(context);
                                    _bildir(messenger, await viewModel.izinDegistir(izin, acik));
                                  },
                          ),
                      ],
                    ),
                  ),
                  const _Baslik('Asistan\'ın şifresi'),
                  Card(
                    child: ListTile(
                      minTileHeight: 56,
                      leading: const Icon(LucideIcons.keyRound),
                      title: const Text('Asistan\'ın şifresini yenile'),
                      subtitle: const Text('Oturumları da kapanır'),
                      trailing: const Icon(LucideIcons.chevronRight),
                      onTap: () => _asistanSifresi(context),
                    ),
                  ),
                  const _Baslik('Beyin'),
                  _BeyinKarti(durum: viewModel.beyin!),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Baslik extends StatelessWidget {
  const _Baslik(this.metin, {this.ipucu});

  final String metin;
  final String? ipucu;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(metin, style: tema.textTheme.titleMedium),
          if (ipucu != null) Text(ipucu!, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// "8 Kasım 14:30" in the phone's time.
String tarihSaatMetni(DateTime an) => DateFormat('d MMMM HH:mm', 'tr').format(an.toLocal());

/// One area of the Asistan's permissions as a single choice: closed, reads, or reads and writes.
class _IzinKarti extends StatelessWidget {
  const _IzinKarti({required this.grup, required this.seviye, required this.mesgul, required this.onSec});

  final IzinGrubu grup;
  final IzinSeviyesi seviye;
  final bool mesgul;
  final Future<void> Function(IzinSeviyesi) onSec;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      key: ValueKey('grup-${grup.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(grup.ad, style: tema.textTheme.titleSmall)),
                if (seviye == IzinSeviyesi.ozel) Chip(label: Text(IzinSeviyesi.ozel.ad), visualDensity: VisualDensity.compact),
              ],
            ),
            const SizedBox(height: 8),
            SegmentedButton<IzinSeviyesi>(
              showSelectedIcon: false,
              emptySelectionAllowed: true,
              segments: [
                for (final s in [IzinSeviyesi.kapali, IzinSeviyesi.okur, IzinSeviyesi.okurYazar])
                  ButtonSegment(value: s, label: _tekSatir(s.ad)),
              ],
              selected: seviye == IzinSeviyesi.ozel ? const {} : {seviye},
              onSelectionChanged: mesgul
                  ? null
                  : (s) {
                      if (s.isNotEmpty) onSec(s.first);
                    },
            ),
            const SizedBox(height: 6),
            Text(grup.aciklama, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// The Google Calendar link. Connecting happens on the web; here the state and a "sync now" button.
class _GoogleKarti extends StatelessWidget {
  const _GoogleKarti({required this.viewModel, required this.onEsitle});

  final YonetimViewModel viewModel;
  final VoidCallback onEsitle;

  @override
  Widget build(BuildContext context) {
    final google = viewModel.google;
    final Widget satir;
    if (google == null) {
      satir = ListTile(
        leading: const Icon(LucideIcons.calendarX),
        title: Text(viewModel.googleOkunamadi ? 'Google Takvim durumu okunamadı' : 'Google Takvim durumu okunuyor'),
        subtitle: const Text('Ekranı aşağı çekip yenile.'),
      );
    } else if (google.bagli) {
      final son = google.sonEsitleme;
      satir = ListTile(
        leading: const Icon(LucideIcons.calendarCheck),
        title: const Text('Google Takvim bağlı'),
        // It syncs by itself; the button is only for "now".
        subtitle: Text(son == null ? 'Henüz eşitlenmedi · 5 dakikada bir kendiliğinden' : 'Son eşitleme: ${tarihSaatMetni(son)} · 5 dakikada bir kendiliğinden'),
        trailing: TextButton.icon(
          onPressed: viewModel.esitleniyor ? null : onEsitle,
          icon: viewModel.esitleniyor
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(LucideIcons.refreshCw),
          label: const Text('Şimdi eşitle'),
        ),
      );
    } else if (google.durum == GoogleDurumu.kapali) {
      satir = const ListTile(
        leading: Icon(LucideIcons.calendarX),
        title: Text('Google Takvim ayarlanmamış'),
        subtitle: Text('Sunucuda Google ayarları yapılınca burada görünür.'),
      );
    } else {
      satir = ListTile(
        leading: const Icon(LucideIcons.calendarX),
        title: Text(google.durum == GoogleDurumu.yenidenBaglan ? 'Google Takvim yeniden bağlanmalı' : 'Google Takvim bağlı değil'),
        subtitle: const Text('Bağlamak için web\'deki Yönetim sayfasını aç.'),
      );
    }
    return Card(child: satir);
  }
}

/// The mail scan (the web's "Gmail" section): how often, the last scan, what it read, and "Şimdi tara".
class _GmailKarti extends StatelessWidget {
  const _GmailKarti({required this.viewModel});

  final YonetimViewModel viewModel;

  static String _aralikAdi(int dakika) => switch (dakika) {
        0 => 'Kapalı',
        < 60 => '$dakika dk',
        _ => '${dakika ~/ 60} sa',
      };

  Future<void> _calistir(BuildContext context, Future<String?> Function() islem) async {
    final messenger = ScaffoldMessenger.of(context);
    final mesaj = await islem();
    if (mesaj == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mesaj)));
  }

  Widget _bilgi(TextTheme yazi, String ad, String deger) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(ad, style: yazi.bodyMedium)),
            const SizedBox(width: 12),
            Expanded(child: Text(deger, textAlign: TextAlign.end, style: yazi.titleSmall)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final gmail = viewModel.gmail;
    if (gmail == null) {
      return Card(
        child: ListTile(
          leading: const Icon(LucideIcons.mail),
          title: Text(viewModel.gmailOkunamadi ? 'Gmail durumu okunamadı' : 'Gmail durumu okunuyor'),
          subtitle: const Text('Ekranı aşağı çekip yenile.'),
        ),
      );
    }
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    return Card(
      key: const ValueKey('gmail-bolumu'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ne sıklıkla taransın?${gmail.secenekler.contains(gmail.aralikDakika) ? '' : ' (şu an ${gmail.aralikDakika} dakikada bir)'}', style: soluk),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final dakika in gmail.secenekler)
                  ChoiceChip(
                    key: ValueKey('gmail-aralik-$dakika'),
                    label: Text(_aralikAdi(dakika)),
                    selected: gmail.aralikDakika == dakika,
                    onSelected: viewModel.gmailMesgul ? null : (_) => _calistir(context, () => viewModel.gmailAraligiSec(dakika)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _bilgi(tema.textTheme, 'Son tarama', gmail.sonTarama == null ? 'Sunucu açıldığından beri taranmadı' : tarihSaatMetni(gmail.sonTarama!)),
            _bilgi(tema.textTheme, 'Toplam okunan mail', '${gmail.okunanMail}'),
            if (gmail.gelen != null) _bilgi(tema.textTheme, 'Son turda gelen', '${gmail.gelen}'),
            if (gmail.onemli != null) _bilgi(tema.textTheme, 'Önemli bulunan', '${gmail.onemli}'),
            if (gmail.uyari != null) Text(gmail.uyari!, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.error)),
            const SizedBox(height: 8),
            if (gmail.eksikler.isNotEmpty) ...[
              Text('Tarama için eksik olan: ${gmail.eksikler.join(' ')}', key: const ValueKey('gmail-eksik')),
              if (gmail.yenidenBaglanmali) Text('Web\'deki Yönetim sayfasından "Gmail için yeniden bağla" de.', style: soluk),
            ] else if (gmail.suruyor) ...[
              const Text('Tarama sürüyor.'),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: viewModel.gmailYenile,
                child: const Text('Durumu yenile'),
              ),
            ] else
              FilledButton(
                key: const ValueKey('gmail-tara'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: viewModel.gmailMesgul ? null : () => _calistir(context, viewModel.gmailSimdiTara),
                child: const Text('Şimdi tara'),
              ),
          ],
        ),
      ),
    );
  }
}

/// One kind of action with its two modes as a segmented choice, and what the chosen mode means.
class _KipKarti extends StatelessWidget {
  const _KipKarti({required this.kayit, required this.mesgul, required this.onSec});

  final EylemKipDurumu kayit;
  final bool mesgul;
  final Future<void> Function(EylemKipi) onSec;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      key: ValueKey('kip-${kayit.tur}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(kayit.turAdi, style: tema.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<EylemKipi>(
              showSelectedIcon: false,
              segments: [
                for (final kip in EylemKipi.values) ButtonSegment(value: kip, label: _tekSatir(eylemKipAdi(kip))),
              ],
              selected: {kayit.kip},
              onSelectionChanged: mesgul ? null : (s) => onSec(s.first),
            ),
            const SizedBox(height: 6),
            Text(eylemKipAciklamasi(kayit.kip), style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// A segment's word on one line: with very large text it gets smaller instead of breaking inside the word.
Widget _tekSatir(String metin) => FittedBox(fit: BoxFit.scaleDown, child: Text(metin, maxLines: 1, softWrap: false));

class _BeyinKarti extends StatelessWidget {
  const _BeyinKarti({required this.durum});

  final YonetimBeyinDurumu durum;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(durum.bagli ? LucideIcons.brain : LucideIcons.cloudOff),
            title: Text(durum.bagli ? 'Beyin bağlı' : 'Beyin bağlı değil'),
            subtitle: Text(durum.vault ?? 'Sunucuda beyin ayarlı değil'),
          ),
          ListTile(
            leading: const Icon(LucideIcons.inbox),
            title: Text('${durum.bekleyenYakalama} yakalama bekliyor'),
          ),
        ],
      ),
    );
  }
}
